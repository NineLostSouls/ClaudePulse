//
//  ClaudePulseApp.swift
//  ClaudePulse
//

import SwiftUI

@main
struct ClaudePulseApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environment(appState)
        } label: {
            MenuBarLabel(
                activeCount: appState.sessions.filter { $0.isActive }.count,
                hasState: !appState.sessions.isEmpty
            )
            // The label is always visible, so this fires at launch —
            // the window content only appears when the icon is clicked.
            .task { appState.start() }
        }
        .menuBarExtraStyle(.window)
    }
}
