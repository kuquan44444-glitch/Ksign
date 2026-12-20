//
//  ServerView.swift
//  Feather
//
//  Created by samara on 6.05.2025.
//

import SwiftUI
import NimbleViews

struct ServerView: View {
    @AppStorage("Feather.ipFix") private var _ipFix = false

    var body: some View {
        Section {
            LabeledContent {
                Text(.localized("Semi Local"))
            } label: {
                Text(.localized("Installation Type"))
            }
            Toggle(.localized("Only use localhost address"), systemImage: "lifepreserver", isOn: $_ipFix)
        }
    }
}
