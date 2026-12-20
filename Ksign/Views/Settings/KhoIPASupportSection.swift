import SwiftUI

struct KhoIPASupportSection: View {
    let heading: Bool
    @AppStorage("KhoIPA.quickTunnelPilot") private var quickTunnelPilot = false

    var body: some View {
        Section {
            if heading {
                Toggle("Cài qua Quick Tunnel (thử nghiệm)", isOn: $quickTunnelPilot)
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
