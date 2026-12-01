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
    /// Lives inside the *widget extension's* own container, not the host
    /// app's: the sandboxed extension runs out of this directory, so its
    /// sandbox lets it read its own home freely, while the non-sandboxed
    /// host app has no file restrictions at all and can write straight
    /// into it (same user, plain directory). The textbook fix is an App
    /// Group, but that forces Xcode to register the group against a
    /// developer account/provisioning profile — a dependency this
    /// local-only tool doesn't want.
    static let widgetBundleID = "com.claudepulse.ClaudePulse.ClaudePulseWidget"

    static var stateFile: URL {
        home
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Containers", isDirectory: true)
            .appendingPathComponent(widgetBundleID, isDirectory: true)
            .appendingPathComponent("Data", isDirectory: true)
            .appendingPathComponent("state.json")
    }
}
