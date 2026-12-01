//
//  StateBridge.swift
//  ClaudePulse — shared
//

import Foundation

/// The app → widget data channel.
///
/// WidgetKit runs the extension in its own process, so the two sides can't
/// share memory. The menu-bar app writes a small snapshot of the current
/// state to `PulsePaths.stateFile` on every change and asks
/// `WidgetCenter` to reload; the widget's timeline provider just reads that
/// file.
enum StateBridge {
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    static func write(_ state: PulseState) {
        let file = PulsePaths.stateFile
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try encoder.encode(state).write(to: file, options: .atomic)
        } catch {
            // The app has a UI, but a failing bridge is still best seen
            // next to the widget's own log lines (`log show --last 5m | grep StateBridge`).
            NSLog("StateBridge: write FAILED at \(file.path): \(error)")
        }
    }

    /// Returns the latest snapshot, or nil if the app has never written one
    /// (e.g. the widget is shown while the menu-bar app has never run).
    static func read() -> PulseState? {
        let file = PulsePaths.stateFile
        let data = try? Data(contentsOf: file)
        guard
            let data,
            let state = try? decoder.decode(PulseState.self, from: data),
            state.schemaVersion == PulseState.schemaVersion
        else {
            // The widget extension has no visible UI to complain with; the
            // unified log is the only place this failure shows up
            // (`log show --last 5m | grep StateBridge`).
            NSLog("StateBridge: no usable snapshot at \(file.path) (file \(data == nil ? "missing or unreadable" : "present but undecodable"))")
            return nil
        }
        // Logged on the happy path too: the extension otherwise has no
        // visible UI, so this is the only proof the bridge is connected.
        NSLog("StateBridge: read OK (\(state.sessions.count) sessions)")
        return state
    }
}
