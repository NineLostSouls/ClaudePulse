//
//  PulseWidget.swift
//  ClaudePulseWidget
//

import WidgetKit
import SwiftUI
import os

struct PulseEntry: TimelineEntry {
    let date: Date
    /// Nil means the menu-bar app has never written the bridge file
    /// (i.e. ClaudePulse has not run on this machine).
    let state: PulseState?
}

struct PulseProvider: TimelineProvider {
    private let log = os.Logger(
        subsystem: "com.claudepulse.ClaudePulse",
        category: "PulseProvider"
    )

    func placeholder(in context: Context) -> PulseEntry {
        PulseEntry(date: .now, state: .samples)
    }

    func getSnapshot(in context: Context, completion: @escaping (PulseEntry) -> Void) {
        // Marker: the extension has no visible UI, so these logs are the
        // only proof the provider is being asked for data at all.
        log.info("getSnapshot")
        completion(PulseEntry(date: .now, state: StateBridge.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PulseEntry>) -> Void) {
        log.info("getTimeline")
        let entry = PulseEntry(date: .now, state: StateBridge.read())
        // Self-refresh as a backstop; the app also pushes reloads on change.
        // 60 s, not 15: macOS 27's chronod budget throttles high-frequency
        // refreshes, so a greedy deadline just gets deferred — the app's
        // throttled pushes are the primary update channel.
        let next = Calendar.current.date(byAdding: .second, value: 60, to: .now) ?? .now
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct PulseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: PulseWidgetKind.id, provider: PulseProvider()) { entry in
            PulseWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Claude Pulse")
        .description("Shows what your Claude Code sessions are doing in the background.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
