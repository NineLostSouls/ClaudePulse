//
//  PulsePaths.swift
//  ClaudePulse — shared
//

import Foundation

/// Filesystem locations of Claude Code state.
///
/// These are *undocumented* internal paths of the native `claude` CLI
/// (verified against 2.1.331). If Claude Code reorganizes them, this is
/// the single place to update.
enum PulsePaths {
    static var home: URL {
        FileManager.default.homeDirectoryForCurrentUser
    }

    static var claudeDir: URL { home.appendingPathComponent(".claude", isDirectory: true) }

    /// One `<pid>.json` per live session process; removed when the session ends.
    static var sessionsDir: URL { claudeDir.appendingPathComponent("sessions", isDirectory: true) }

    /// One `<short>/state.json` per background job.
    static var jobsDir: URL { claudeDir.appendingPathComponent("jobs", isDirectory: true) }

    /// Session transcripts: `projects/<escaped-cwd>/<sessionId>.jsonl`.
    static var projectsDir: URL { claudeDir.appendingPathComponent("projects", isDirectory: true) }

    /// App → widget bridge file, written by the menu-bar app on every state change.
    ///
    /// The widget extension is sandboxed (macOS 27 requires the app-sandbox
    /// entitlement for PlugInKit to register a widget at all), so it can only
    /// see files inside the host app's container. The container is shared:
    /// the non-sandboxed menu-bar app writes snapshots there — it has no file
    /// restrictions — and the sandboxed widget, which runs in that same
    /// container, reads them back.
    static let hostBundleID = "com.claudepulse.ClaudePulse"

    static var stateFile: URL {
        home
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Containers", isDirectory: true)
            .appendingPathComponent(hostBundleID, isDirectory: true)
            .appendingPathComponent("Data", isDirectory: true)
            .appendingPathComponent("state.json")
    }
}
