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
    /// The file lives inside the *widget extension's* own container
    /// (`~/Library/Containers/<extension-bundle-id>/Data/`): the extension's
    /// sandbox lets it read its own home freely, and the non-sandboxed host
    /// writes there with no restrictions. An App Group would be the
    /// textbook fix but forces Xcode to register the group against a
    /// developer account — a dependency this local-only tool doesn't want.
    ///
    /// Building the path is the subtle part:
    /// - The extension is sandboxed, so the OS redirects `$HOME`-based
    ///   resolution *into its own container*. From inside the extension,
    ///   `NSHomeDirectory()` (and `homeDirectoryForCurrentUser`) resolve
    ///   to the container's `Data` directory —
    ///   `~/Library/Containers/<id>/Data` — even though the `HOME`
    ///   *environment variable* is still the real home. So the file sits
    ///   directly at the home root: `NSHomeDirectory()/state.json`.
    ///   Appending `Data` (or the full `Library/Containers/<id>/Data`
    ///   suffix) double-maps the path to a directory that does not
    ///   exist, and the file is silently never found. (Verified on
    ///   macOS 27 by logging the resolved candidate paths in-process:
    ///   both spellings landed two levels too deep.)
    /// - The host app is not sandboxed, so it uses the file's real
    ///   path: `<home>/Library/Containers/<id>/Data/state.json`.
    /// Both resolve to the same on-disk file.
    static let widgetBundleID = "com.claudepulse.ClaudePulse.ClaudePulseWidget"

    /// True when this code is running inside the widget extension.
    static var isWidgetExtension: Bool {
        Bundle.main.bundleIdentifier == widgetBundleID
    }

    static var stateFile: URL {
        if isWidgetExtension {
            // NSHomeDirectory() here already *is*
            // …/Containers/<id>/Data — the file lives at the home root.
            return URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("state.json")
        }
        return home
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Containers", isDirectory: true)
            .appendingPathComponent(widgetBundleID, isDirectory: true)
            .appendingPathComponent("Data", isDirectory: true)
            .appendingPathComponent("state.json")
    }
}
