import Foundation
import IDeviceSwift
import SwiftUI
import UIKit

@MainActor
struct KhoIPAFreeHTTPSInstallView: View {
    let app: AppInfoPresentable
    @StateObject private var progress = InstallerStatusViewModel()
    @State private var attempted = false
    @State private var working = false
    @State private var result = ""

    var body: some View {
        Form {
            Section("Cài qua HTTPS") {
                if working {
                    ProgressView("Đang đóng gói hoặc truyền IPA…")
                }
                if !result.isEmpty {
                    Text(result)
                }
            }
        }
        .task {
            guard !attempted else { return }
            attempted = true
            await submit()
        }
    }

    private func submit() async {
        working = true
        defer { working = false }
        result = ""
        guard app.isSigned else {
            result = "Mục này chưa được ký. Hãy ký bằng chứng chỉ hợp lệ và hồ sơ cấp phép của thiết bị."
            return
        }
        guard let access = KhoIPAPilotAccess.load(),
              let base = URL(string: KhoIPAPilotAccess.installOrigin) else {
            result = KhoIPAPilotAccess.hasEmbeddedProfile ? "Quyền cài thử đã hết hạn hoặc bị thu hồi. Không chuyển sang Backloop." : "Vào Cài đặt Kho IPA để nạp tệp kích hoạt còn hạn."
            return
        }
        guard let directory = Storage.shared.getAppDirectory(for: app) else {
            result = "Ksign không tìm thấy gói trong Thư viện. Hãy nhập lại IPA gốc và ký lại."
            return
        }
        guard FileManager.default.fileExists(atPath: directory.appendingPathComponent("embedded.mobileprovision").path) else {
            result = "Gói do Ksign tạo thiếu hồ sơ cấp phép (embedded.mobileprovision). Kiểm tra hồ sơ và tùy chọn ký."
            return
        }
        guard FileManager.default.fileExists(atPath: directory.appendingPathComponent("_CodeSignature/CodeResources").path) else {
            result = "Gói do Ksign tạo thiếu dữ liệu chữ ký (CodeResources). Kiểm tra kết quả ký."
            return
        }
        guard let bundle = Bundle(url: directory), let identifier = bundle.bundleIdentifier else {
            result = "Ksign không đọc được mã ứng dụng trong Info.plist."
            return
        }
        guard identifier != Bundle.main.bundleIdentifier else {
            result = "Bản thử không dùng để tự cập nhật Ksign."
            return
        }
        guard let version = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
              !version.isEmpty else {
            result = "Ksign không đọc được số bản dựng (CFBundleVersion) trong Info.plist."
            return
        }
        guard let title = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? app.name)?
                  .addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              !title.isEmpty else {
            result = "Ksign không đọc được tên ứng dụng để tạo link cài."
            return
        }

        let archive = ArchiveHandler(app: app, viewModel: progress)
        defer { archive.cleanupTemporaryFiles() }
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForRequest = 45
        config.timeoutIntervalForResource = 180
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        do {
            try await archive.move()
            let file: URL = try await archive.archive()
            try Task.checkCancellation()
            guard let size = try file.resourceValues(forKeys: [URLResourceKey.fileSizeKey]).fileSize,
                  (4...20 * 1024 * 1024).contains(size) else {
                result = "Bản thử giới hạn mỗi IPA tối đa 20 MiB."
                return
            }
            var request = URLRequest(url: base.appendingPathComponent("pilot/upload"))
            request.httpMethod = "POST"
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            request.setValue(String(size), forHTTPHeaderField: "Content-Length")
            request.setValue("Bearer " + access.uploadCode, forHTTPHeaderField: "Authorization")
            request.setValue(identifier, forHTTPHeaderField: "X-Bundle-ID")
            request.setValue(version, forHTTPHeaderField: "X-Bundle-Version")
            request.setValue(title, forHTTPHeaderField: "X-App-Title")
            let (data, response) = try await session.upload(for: request, fromFile: file)
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse else {
                result = "Máy thử không trả về phản hồi HTTP hợp lệ."
                return
            }
            guard http.statusCode == 201 else {
                switch http.statusCode {
                case 401, 403, 404:
                    result = "Máy thử từ chối yêu cầu hoặc quyền tải lên không còn hiệu lực (HTTP \(http.statusCode))."
                case 413:
                    result = "Máy thử từ chối vì IPA vượt giới hạn dung lượng (HTTP 413)."
                case 422:
                    result = "Máy thử từ chối thông tin ứng dụng hoặc kích thước gói không khớp (HTTP 422)."
                default:
                    result = "Máy thử không nhận IPA (HTTP \(http.statusCode))."
                }
                return
            }
            let ticket = try JSONDecoder().decode(InstallTicket.self, from: data)
            guard let manifest = URLComponents(string: ticket.manifest),
                  manifest.scheme == "https", manifest.host == base.host,
                  manifest.port == nil, manifest.user == nil, manifest.password == nil,
                  manifest.query == nil, manifest.fragment == nil,
                  manifest.percentEncodedPath.range(of: #"^/pilot/[0-9a-f]{48}/manifest\.plist$"#, options: .regularExpression) != nil else {
                result = "Link cài không đúng máy thử. Ksign chưa mở link."
                return
            }
            var install = URLComponents()
            install.scheme = "itms-services"
            install.host = ""
            install.queryItems = [.init(name: "action", value: "download-manifest"), .init(name: "url", value: ticket.manifest)]
            guard let link = install.url else { return }
            let didOpen = await UIApplication.shared.open(link)
            result = didOpen ? "Đã chuyển cho iOS. Chờ cài xong và mở app để xác nhận." :
                "iOS không mở được yêu cầu cài. Không chuyển qua Safari."
        } catch is CancellationError {
            result = "Đã hủy bản thử."
        } catch {
            result = "Không hoàn tất được bản thử. Kiểm tra kết nối và tệp kích hoạt."
        }
    }

    private struct InstallTicket: Decodable {
        let manifest: String
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
}
