//
//  AboutNyaView.swift
//  Ksign
//
//  Created by Nagata Asami on 23/5/25.
//

import SwiftUI
import NimbleViews

struct AboutNyaView: View {
    var body: some View {
        NBList(.localized("About")) {
            Section {
                VStack(spacing: 8) {
                    Image(uiImage: UIImage(named: Bundle.main.iconFileName ?? "") ?? UIImage(systemName: "checkmark.shield") ?? UIImage())
                        .appIconStyle(size: 72)
                        .accessibilityHidden(true)

                    Text("Kho IPA Sign")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.accent)

                    HStack(spacing: 4) {
                        Text("Version")
                        Text(verbatim: Bundle.main.version)
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
            .listRowBackground(EmptyView())

            Section {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Release 1.9 changes")
                            .font(.subheadline.bold())
                        Text("The installation ring now reflects the installation stage rather than packaging.")
                        Text("Sign-only mode now confirms when the signed app is saved.")
                        Text("Filter the app catalog by category without changing its sort order.")

                        Text("Also included")
                            .font(.subheadline.bold())
                            .padding(.top, 4)
                        Text("IPA preparation during signing and selectable compression.")
                        Text("Semi-local installation keeps the IPA on your device.")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
                } label: {
                    Label("What's New", systemImage: "sparkles")
                }
            }

            KhoIPASupportSection(heading: false)

            Section {
                NavigationLink(destination: AboutView()) {
                    Label("Source code & license", systemImage: "doc.text")
                }
            } footer: {
                Text(verbatim: Bundle.main.bundleIdentifier ?? "")
            }
        }
    }
}
