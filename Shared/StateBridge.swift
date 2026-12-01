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
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        guard let data = try? encoder.encode(state) else { return }
        try? data.write(to: file, options: .atomic)
    }

    /// Returns the latest snapshot, or nil if the app has never written one
    /// (e.g. the widget is shown while the menu-bar app has never run).
    static func read() -> PulseState? {
        guard
            let data = try? Data(contentsOf: PulsePaths.stateFile),
            let state = try? decoder.decode(PulseState.self, from: data),
            state.schemaVersion == PulseState.schemaVersion
        else { return nil }
        return state
    }
}
