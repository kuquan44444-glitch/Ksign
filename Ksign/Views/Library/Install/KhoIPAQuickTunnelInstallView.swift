import Foundation
import SwiftUI
import UIKit

@MainActor
struct KhoIPAQuickTunnelInstallView: View {
    let app: AppInfoPresentable
    @StateObject private var progress = InstallerStatusViewModel()
    @AppStorage("KhoIPA.quickTunnelOrigin") private var origin = ""
    @State private var uploadCode = ""
    @State private var accepted = false
    @State private var uploading: Task<Void, Never>?
    @State private var result = ""

    var body: some View {
        Form {
            Section("Quick Tunnel thử nghiệm") {
                Text("Dùng máy tính của anh đang chạy bản thử. Chỉ cài trên iPhone thuộc hồ sơ cấp phép.")
                TextField("https://…trycloudflare.com", text: $origin)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Mã tải lên của phiên thử", text: $uploadCode)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Toggle("Đồng ý gửi IPA đã ký tới máy tính qua Cloudflare", isOn: $accepted)
                Text("Không gửi P12 hay mật khẩu. IPA chứa hồ sơ cấp phép của bản đã ký.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section {
                Button("Cài đặt") {
                    guard uploading == nil else { return }
                    uploading = Task { await submit() }
                }
                .disabled(!accepted || uploading != nil)
                if uploading != nil {
                    ProgressView("Đang đóng gói hoặc truyền IPA…")
                }
                if !result.isEmpty {
                    Text(result)
                }
            }
        }
        .onDisappear {
            uploading?.cancel()
            uploadCode = ""
        }
    }

    private func submit() async {
        defer { uploading = nil }
        result = ""
        let host = origin.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = uploadCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard accepted, app.isSigned,
              host.range(of: #"^https://[a-z0-9-]+\.trycloudflare\.com$"#, options: .regularExpression) != nil,
              let base = URL(string: host),
              code.range(of: #"^[0-9a-f]{64}$"#, options: .regularExpression) != nil else {
            result = "Kiểm tra lại link HTTPS và mã tải lên của phiên thử."
            return
        }
        guard let directory = Storage.shared.getAppDirectory(for: app),
              FileManager.default.fileExists(atPath: directory.appendingPathComponent("embedded.mobileprovision").path),
              FileManager.default.fileExists(atPath: directory.appendingPathComponent("_CodeSignature/CodeResources").path),
              let bundle = Bundle(url: directory),
              let identifier = bundle.bundleIdentifier, identifier != Bundle.main.bundleIdentifier,
              let version = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
              let title = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? app.name)?
                  .addingPercentEncoding(withAllowedCharacters: .alphanumerics) else {
            result = "Cần gói đã ký với hồ sơ cấp phép. Bản thử không dùng để tự cập nhật Ksign."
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
            let file = try await archive.archive()
            try Task.checkCancellation()
            guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  (4...64 * 1024 * 1024).contains(size) else {
                result = "Bản thử giới hạn mỗi IPA tối đa 64 MiB."
                return
            }
            var request = URLRequest(url: base.appendingPathComponent("pilot/upload"))
            request.httpMethod = "POST"
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            request.setValue(String(size), forHTTPHeaderField: "Content-Length")
            request.setValue("Bearer " + code, forHTTPHeaderField: "Authorization")
            request.setValue(identifier, forHTTPHeaderField: "X-Bundle-ID")
            request.setValue(version, forHTTPHeaderField: "X-Bundle-Version")
            request.setValue(title, forHTTPHeaderField: "X-App-Title")
            let (data, response) = try await session.upload(for: request, fromFile: file)
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse, http.statusCode == 201 else {
                result = "Máy thử không nhận IPA. Kiểm tra mã phiên, kết nối và giới hạn dung lượng."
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
            result = "Không hoàn tất được bản thử. Kiểm tra máy tính và Quick Tunnel đang chạy."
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
