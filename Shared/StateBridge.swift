//
//  StateBridge.swift
//  ClaudePulse — shared
//

import Foundation
import os

/// The app → widget data channel.
///
/// WidgetKit runs the extension in its own process, so the two sides can't
/// share memory. The menu-bar app writes a small snapshot of the current
/// state to `PulsePaths.stateFile` on every change and asks
/// `WidgetCenter` to reload; the widget's timeline provider just reads that
/// file.
///
/// Diagnostics go through `os.Logger`, not `NSLog`: on macOS 27 NSLog no
/// longer reaches the unified log (the ASL bridge is gone), while os_log
/// messages do — and the extension has no other way to speak.
enum StateBridge {
    private static let log = os.Logger(
        subsystem: "com.claudepulse.ClaudePulse",
        category: "StateBridge"
    )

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
            log.info("write OK at \(file.path, privacy: .public)")
        } catch {
            log.error("write FAILED at \(file.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Returns the latest snapshot, or nil if the app has never written
    /// one (e.g. the widget is shown before ClaudePulse has ever run).
    ///
    /// Reads `PulsePaths.stateFile`, which in this (extension) context is
    /// the container home itself — see `PulsePaths` for why the on-disk
    /// spelling would double-map and not resolve here.
    static func read() -> PulseState? {
        let file = PulsePaths.stateFile
        do {
            let data = try Data(contentsOf: file)
            if let state = try? decoder.decode(PulseState.self, from: data),
               state.schemaVersion == PulseState.schemaVersion {
                log.info("read OK at \(file.path, privacy: .public) (\(state.sessions.count) sessions)")
                return state
            }
            log.error("read: \(data.count) bytes at \(file.path, privacy: .public) — undecodable or stale schema")
        } catch {
            log.error("read FAILED at \(file.path, privacy: .public): \(error.localizedDescription, privacy: .public) (NSHomeDirectory = \(NSHomeDirectory(), privacy: .public))")
        }
        return nil
    }
}
