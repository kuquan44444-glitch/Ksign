import SwiftUI
import UniformTypeIdentifiers

struct KhoIPASupportSection: View {
    let heading: Bool
    @AppStorage("KhoIPA.freeHTTPSPilot") private var freeHTTPSPilot = false
    @AppStorage("KhoIPA.privatePilotOptOut") private var privatePilotOptOut = false
    @State private var choosingPilotFile = false
    @State private var pilotStatus = ""

    var body: some View {
        Section {
            if heading {
                if KhoIPAPilotAccess.hasEmbeddedProfile {
                    Toggle("Cài qua HTTPS (bản thử riêng)", isOn: Binding(
                        get: { !privatePilotOptOut },
                        set: { enabled in
                            privatePilotOptOut = !enabled
                            if !enabled { freeHTTPSPilot = false }
                        }
                    ))
                    Text("Đã cài sẵn quyền thử. IPA đã ký được gửi tới kho tạm khi bấm Cài đặt.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Button("Nạp tệp kích hoạt cài qua HTTPS") { choosingPilotFile = true }
                    // Some Files providers return a generic type for downloaded .json files.
                    // Validate the filename and the bounded activation payload after selection.
                    .fileImporter(isPresented: $choosingPilotFile, allowedContentTypes: [.item]) { outcome in
                        do {
                            let file = try outcome.get()
                            guard file.pathExtension.lowercased() == "json" else {
                                pilotStatus = "Hãy chọn tệp kích hoạt có đuôi .json. Chưa thay đổi cài đặt."
                                return
                            }
                            try KhoIPAPilotAccess.importFile(file)
                            freeHTTPSPilot = true
                            pilotStatus = "Đã bật cài qua HTTPS trên máy này."
                        } catch {
                            pilotStatus = "Không nạp được tệp kích hoạt. Kiểm tra tệp còn hạn."
                        }
                    }
                    Text("Nạp một lần để đồng ý gửi IPA đã ký qua kho thử khi bấm Cài đặt. Link tải hết hạn sau một giờ.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if freeHTTPSPilot {
                        Button("Tắt cài qua HTTPS", role: .destructive) {
                            KhoIPAPilotAccess.remove()
                            freeHTTPSPilot = false
                            pilotStatus = "Đã tắt cài qua HTTPS."
                        }
                    }
                    if !pilotStatus.isEmpty { Text(pilotStatus).font(.footnote) }
                }
                VStack(spacing: 10) {
                    if let icon = UIImage(named: Bundle.main.iconFileName ?? "") {
                        Image(uiImage: icon)
                            .appIconStyle(size: 70)
                            .accessibilityHidden(true)
                    }
                    Text("Kho IPA Sign")
                        .font(.title2.bold())
                    Text("Installation guides and certificate support")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }

            row("Kho IPA website", subtitle: "khoipa.pp.ua", symbol: "globe", url: "https://khoipa.pp.ua/")
            row("Kho IPA on Telegram", subtitle: "@khoipaviet_bot", symbol: "paperplane", url: "https://t.me/khoipaviet_bot")
        } header: {
            if !heading { Text("Contact") }
        }
    }

    private func row(_ title: LocalizedStringKey, subtitle: String, symbol: String, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 25)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).foregroundStyle(.primary)
                    Text(verbatim: subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
    }
}
