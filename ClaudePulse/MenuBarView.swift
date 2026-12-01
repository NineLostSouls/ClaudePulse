//
//  MenuBarView.swift
//  ClaudePulse
//

import AppKit
import SwiftUI

// MARK: - Menu bar label

struct MenuBarLabel: View {
    var activeCount: Int

    var body: some View {
        Label {
            Text(activeCount > 0 ? "\(activeCount) active" : "Pulse")
        } icon: {
            // One symbol, always visible — color + fill carry the state:
            // dim gray when idle, pink fill when something is running.
            Image(systemName: "sparkles")
                .symbolVariant(activeCount > 0 ? .fill : .none)
                .foregroundStyle(activeCount > 0 ? .pink : .secondary)
        }
    }
}

// MARK: - Menu bar window

struct MenuBarView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            content
            Divider()
            footer
        }
        .frame(width: 360)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .foregroundStyle(.pink)
            VStack(alignment: .leading, spacing: 1) {
                Text("Claude Pulse")
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var subtitle: String {
        let busy = state.sessions.filter { $0.status == .busy && $0.isAlive }.count
        let waiting = state.sessions.filter { $0.status == .waiting && $0.isAlive }.count
        let idle = state.sessions.filter { $0.isAlive && $0.status != .busy && $0.status != .waiting }.count
        var parts: [String] = []
        if busy > 0 { parts.append("\(busy) working") }
        if waiting > 0 { parts.append("\(waiting) waiting") }
        if idle > 0 { parts.append("\(idle) idle") }
        return parts.isEmpty ? "No active sessions" : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var content: some View {
        if state.sessions.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "moon.zzz")
                    .font(.title2)
                    .foregroundStyle(.tertiary)
                Text("No active Claude sessions")
                    .font(.callout)
                Text("Start a session in the terminal and it will appear here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(state.sessions) { session in
                        MenuBarRow(session: session)
                        if session.id != state.sessions.last?.id {
                            Divider().padding(.leading, 32)
                        }
                    }
                }
            }
            .frame(maxHeight: 380)
        }
    }

    private var footer: some View {
        HStack {
            if let scan = state.lastScanAt {
                Text("Updated \(scan.formatted(.relative(presentation: .named)))")
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .controlSize(.small)
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - Row

struct MenuBarRow: View {
    let session: PulseSession

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            statusDot
                .padding(.top, 4)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(session.displayName)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    Text(session.project)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(actionText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Text(metaLine)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(elapsedText)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.top, 2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private var statusDot: some View {
        Circle()
            .fill(dotColor)
            .frame(width: 9, height: 9)
    }

    private var dotColor: Color {
        if !session.isAlive { return .gray }
        if session.isStale { return .red }
        switch session.status {
        case .busy: return .green
        case .waiting: return .orange
        case .idle: return .secondary
        default: return .gray
        }
    }

    private var actionText: String {
        if session.isStale { return "Possibly stuck — no updates in a while" }
        if let action = session.action, !action.isEmpty { return action }
        switch session.status {
        case .busy: return "Working…"
        case .waiting: return session.waitingFor.map { "Waiting for \($0)" } ?? "Waiting…"
        case .idle: return "Idle"
        default: return ""
        }
    }

    private var metaLine: String {
        var parts: [String] = []
        switch session.kind {
        case .background: parts.append("background")
        case .interactive: parts.append("interactive")
        case .other: break
        }
        if let tasks = session.inFlightTasks, tasks > 0 {
            parts.append("\(tasks) in flight")
        }
        if let tokens = session.tokens {
            parts.append("\(tokens / 1000)k tokens")
        }
        return parts.joined(separator: " · ")
    }

    private var elapsedText: String {
        guard let started = session.startedAt else { return "" }
        let seconds = max(0, Int(Date.now.timeIntervalSince(started)))
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        if h > 0 { return "\(h)h \(m)m" }
        if m > 0 { return "\(m)m" }
        return "\(seconds)s"
    }
}
