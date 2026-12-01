//
//  ClaudePulseApp.swift
//  ClaudePulse
//

import AppKit
import SwiftUI

@main
struct ClaudePulseApp: App {
    @State private var appState = AppState()

    init() {
        // Menu-bar app: one icon is enough. If another instance is already
        // running (double-launch from Finder or Xcode), exit quietly.
        let bundleID = Bundle.main.bundleIdentifier ?? ""
        let others = NSRunningApplication
            .runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        if !others.isEmpty {
            DispatchQueue.main.async { NSApplication.shared.terminate(nil) }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environment(appState)
        } label: {
            MenuBarLabel(
                activeCount: appState.sessions.filter { $0.isActive }.count,
                pulsePhase: appState.pulsePhase
            )
            // The label is always visible, so this fires at launch —
            // the window content only appears when the icon is clicked.
            .task { appState.start() }
        }
        .menuBarExtraStyle(.window)
    }
}
