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
              let base = URL(string: access.origin) else {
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
            let maxMiB = access.usesB2 ? 64 : 20
            guard let size = try file.resourceValues(forKeys: [URLResourceKey.fileSizeKey]).fileSize,
                  (4...maxMiB * 1024 * 1024).contains(size) else {
                result = "Bản thử giới hạn mỗi IPA tối đa \(maxMiB) MiB."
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
            let transfer: (Data, URLResponse)
            if access.usesB2 {
                transfer = try await Self.uploadDirect(
                    file: file, size: size, base: base, metadata: request, session: session
                )
            } else {
                transfer = try await session.upload(for: request, fromFile: file)
            }
            let (data, response) = transfer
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
        } catch let error as DirectUploadError {
            result = error.localizedDescription
        } catch {
            result = "Không hoàn tất được bản thử. Kiểm tra kết nối và tệp kích hoạt."
        }
    }

    private struct DirectUploadPlan: Decodable {
        let uploadURL: String
        let completeURL: String
    }

    private enum DirectUploadError: LocalizedError {
        case prepare(Int), invalidURL, upload(Int), complete(Int)
        var errorDescription: String? {
            switch self {
            case .prepare(let code): return "Worker chưa cấp link tải lên B2 (HTTP \(code))."
            case .invalidURL: return "Link B2 không đúng cấu hình. Chưa gửi IPA."
            case .upload(let code): return "B2 không nhận IPA (HTTP \(code))."
            case .complete(let code): return "Worker chưa xác nhận được IPA trên B2 (HTTP \(code))."
            }
        }
    }

    private static func uploadDirect(
        file: URL, size: Int, base: URL, metadata: URLRequest, session: URLSession
    ) async throws -> (Data, URLResponse) {
        let credential = metadata.value(forHTTPHeaderField: "Authorization")
        var prepare = URLRequest(url: base.appendingPathComponent("pilot/prepare"))
        prepare.httpMethod = "POST"
        for name in ["Authorization", "X-Bundle-ID", "X-Bundle-Version", "X-App-Title"] {
            prepare.setValue(metadata.value(forHTTPHeaderField: name), forHTTPHeaderField: name)
        }
        prepare.setValue(String(size), forHTTPHeaderField: "X-IPA-Size")
        let (data, response) = try await session.data(for: prepare)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 201 else { throw DirectUploadError.prepare(code) }
        let plan = try JSONDecoder().decode(DirectUploadPlan.self, from: data)
        guard let put = URLComponents(string: plan.uploadURL),
              put.scheme == "https", put.host == "s3.us-east-005.backblazeb2.com",
              put.port == nil, put.user == nil, put.password == nil, put.fragment == nil,
              put.percentEncodedPath.range(of: #"^/khoipa/pilot/[0-9a-f]{48}\.ipa$"#, options: .regularExpression) != nil,
              put.queryItems?.contains(where: { $0.name == "X-Amz-Signature" }) == true,
              let putURL = put.url,
              let finish = URLComponents(string: plan.completeURL),
              finish.scheme == "https", finish.host == base.host,
              finish.port == nil, finish.user == nil, finish.password == nil,
              finish.query == nil, finish.fragment == nil,
              finish.percentEncodedPath.range(of: #"^/pilot/[0-9a-f]{48}/complete$"#, options: .regularExpression) != nil,
              let finishURL = finish.url else { throw DirectUploadError.invalidURL }

        var upload = URLRequest(url: putURL)
        upload.httpMethod = "PUT"
        upload.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        upload.setValue(String(size), forHTTPHeaderField: "Content-Length")
        let (_, uploaded) = try await session.upload(for: upload, fromFile: file)
        let uploadedCode = (uploaded as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(uploadedCode) else { throw DirectUploadError.upload(uploadedCode) }
        try Task.checkCancellation()

        var ready = URLRequest(url: finishURL)
        ready.httpMethod = "POST"
        ready.setValue(credential, forHTTPHeaderField: "Authorization")
        let completion = try await session.data(for: ready)
        let completeCode = (completion.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard completeCode == 201 else { throw DirectUploadError.complete(completeCode) }
        return completion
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
