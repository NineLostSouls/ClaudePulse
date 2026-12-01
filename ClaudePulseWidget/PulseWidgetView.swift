//
//  PulseWidgetView.swift
//  ClaudePulseWidget
//

import SwiftUI
import WidgetKit

struct PulseWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PulseEntry

    var body: some View {
        if let state = entry.state {
            if state.sessions.isEmpty {
                allQuiet
            } else {
                switch family {
                case .systemMedium:
                    mediumList
                default:
                    smallView
                }
            }
        } else {
            appNotRunning
        }
    }

    // MARK: - Families

    /// Small: the single most active session.
    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if let top = entry.state?.activeSessions.first {
                PulseRow(session: top, showsElapsed: false)
            }
            if let others = entry.state?.activeSessions.dropFirst().first {
                Text("plus \(entry.state!.activeSessions.count - 1) more session(s)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    /// Medium: up to three sessions — a two-line action won't fit five
    /// rows in the fixed ~170 pt height (wrapping beats truncation here).
    private var mediumList: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            ForEach(entry.state!.sessions.prefix(3)) { session in
                PulseRow(session: session, showsElapsed: true)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - States

    private var header: some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkles")
                .font(.caption)
                .foregroundStyle(.pink)
            Text("Claude")
                .font(.caption.weight(.semibold))
            if let count = entry.state?.activeSessions.count, count > 0 {
                Text("\(count) active")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private var allQuiet: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            Text("All quiet")
                .font(.callout)
            Text("No active Claude sessions.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }

    private var appNotRunning: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Plain "sparkles" only: on macOS 27 the widget's archived-view
            // renderer faults on decorated variants (e.g. "sparkles.circle").
            Image(systemName: "sparkles")
                .font(.title3)
                .foregroundStyle(.tertiary)
            Text("Claude Pulse isn't running")
                .font(.callout)
            Text("Open the ClaudePulse menu-bar app to start tracking.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Row

struct PulseRow: View {
    let session: PulseSession
    var showsElapsed: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(session.displayName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Text(session.project)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                // Wrap, don't truncate: small allows 3 lines of the
                // action, medium 2 (room for that in ~170 pt is three
                // rows, see mediumList).
                Text(rowAction)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(showsElapsed ? 2 : 3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 2)
            if showsElapsed {
                Text(elapsedText)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var dotColor: Color {
        if !session.isAlive { return .gray }
        if session.isStale { return .red }
        switch session.status {
        case .busy: return .green
        case .waiting: return .orange
        default: return .secondary
        }
    }

    private var rowAction: String {
        if session.isStale { return "Possibly stuck" }
        if let action = session.action, !action.isEmpty { return action }
        switch session.status {
        case .busy: return "Working…"
        case .waiting: return "Waiting…"
        default: return "Idle"
        }
    }

    private var elapsedText: String {
        guard let started = session.startedAt else { return "" }
        let seconds = max(0, Int(Date.now.timeIntervalSince(started)))
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        if h > 0 { return "\(h)h\(m)m" }
        if m > 0 { return "\(m)m" }
        return "\(seconds)s"
    }
}
