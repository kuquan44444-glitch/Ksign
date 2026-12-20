//
//  AboutView.swift
//  Feather
//
//  Created by samara on 30.04.2025.
//

import SwiftUI
import NimbleViews

struct AboutView: View {
    var body: some View {
        NBList(.localized("Source code & license")) {
            NBSection(.localized("Credits")) {
                Text("Kho IPA Sign is a modified distribution of Ksign, which is based on Feather.")
                LabeledContent {
                    Text(verbatim: "Nagata Asami (Nyasami)")
                } label: {
                    Text(verbatim: "Ksign")
                }
                LabeledContent {
                    Text(verbatim: "samara, C (claration), Lakhan Lothiyi")
                } label: {
                    Text(verbatim: "Feather")
                }
            }

            Section {
                Link(destination: URL(string: "https://github.com/kuquan44444-glitch/Ksign/tree/khoipa-sign-semi-local")!) {
                    Text("View source code")
                }
                Link(destination: URL(string: "https://github.com/kuquan44444-glitch/Ksign/blob/khoipa-sign-semi-local/LICENSE")!) {
                    Text(verbatim: "GNU GPL v3.0")
                }
            } footer: {
                Text("Third-party notices are available in the app’s acknowledgements in iOS Settings and in the source repository.")
            }
        }
    }
}
