//
//  AboutNyaView.swift
//  Ksign
//
//  Created by Nagata Asami on 23/5/25.
//

import SwiftUI
import NimbleViews
import NimbleJSON

// MARK: - View
struct AboutNyaView: View {
	private let _dataService = NBFetchService()
	
	@State private var shouldShowPatchNotes = false
	
	// MARK: Body
	var body: some View {
		NBList(.localized("About")) {
            Section {
                VStack {
                    Image(uiImage: UIImage(named: Bundle.main.iconFileName ?? "") ?? UIImage(systemName: "checkmark.shield") ?? UIImage())
                        .appIconStyle(size: 72)
                    
                    Text("Kho IPA Sign")
                        .font(.largeTitle)
                        .bold()
                        .foregroundStyle(.accent)
                    
                    Text("Based on KSign 1.6")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 4) {
                        Text("Version")
                        Text(Bundle.main.version)
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    
                    Button {
                        _showPatchNotes()
                    } label: {
                        Text("Show patch notes").bg()
                    }
                    .font(.footnote)
                    .padding(.top, 4)
                    .tint(.accent)
                }
            }
            .frame(maxWidth: .infinity)
            .listRowBackground(EmptyView())
			
			KhoIPASupportSection(heading: false)

			NBSection(.localized("Credits")) {
				_credit(name: "Nyasami", desc: "Developer", github: "nyasami")
			}
			
			NBSection("Special thanks!") {
				Group {
					Text(.localized("This couldn't have been done without the original Feather devs! ❤️"))
						.foregroundStyle(.secondary)
						.padding(.vertical, 2)
				}
				.transition(.slide)
			}
            
            NBSection("Acknowledgements") {
                NavigationLink(destination: AboutView()) {
                    Text("About the original Feather")
                }
                Link("Source code & license", destination: URL(string: "https://github.com/kuquan44444-glitch/Ksign/tree/khoipa-sign-codemagic")!)
                Link("Original KSign project", destination: URL(string: "https://github.com/Nyasami/Ksign")!)
                Link("Support the KSign author", destination: URL(string: "https://github.com/sponsors/nyasami")!)
            } footer: {
                Text(Bundle.main.bundleIdentifier ?? "")
            }
		}
		.onAppear {
			// Show patch notes when navigating to this view if they haven't been shown before
			if !UserDefaults.standard.bool(forKey: "patchNotesShown") {
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
					_showPatchNotes()
					UserDefaults.standard.set(true, forKey: "patchNotesShown")
				}
			}
		}
	}
	
	private func _showPatchNotes() {
		UIAlertController.showAlertWithOk(
			title: .localized("Kho IPA Sign"),
			message: .localized("Kho IPA Sign is based on KSign 1.6. This edition adds the Kho IPA name and icon. Use only certificates and apps you are authorized to install."),
			isCancel: true,
			thankYou: true
		)
	}
}

// MARK: - Extension: view
extension AboutNyaView {
	@ViewBuilder
	private func _credit(
		name: String?,
		desc: String?,
		github: String
	) -> some View {
		FRIconCellView(
			title: name ?? github,
			subtitle: desc ?? "",
			iconUrl: URL(string: "https://github.com/\(github).png")!,
			trailing: AnyView(
				Image(systemName: "arrow.up.right")
					.foregroundStyle(.secondary)
			)
		)
		.onTapGesture {
			if let url = URL(string: "https://github.com/\(github)") {
				UIApplication.shared.open(url)
			}
		}
	}
}
