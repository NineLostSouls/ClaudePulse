//
//  PulseWidget.swift
//  ClaudePulseWidget
//

import WidgetKit
import SwiftUI

struct PulseEntry: TimelineEntry {
    let date: Date
    /// Nil means the menu-bar app has never written the bridge file
    /// (i.e. ClaudePulse has not run on this machine).
    let state: PulseState?
}

struct PulseProvider: TimelineProvider {
    func placeholder(in context: Context) -> PulseEntry {
        PulseEntry(date: .now, state: .samples)
    }

    func getSnapshot(in context: Context, completion: @escaping (PulseEntry) -> Void) {
        completion(PulseEntry(date: .now, state: StateBridge.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PulseEntry>) -> Void) {
        let entry = PulseEntry(date: .now, state: StateBridge.read())
        // Self-refresh as a backstop; the app also pushes reloads on change.
        let next = Calendar.current.date(byAdding: .second, value: 15, to: .now) ?? .now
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
