//
//  MenuBarView.swift
//  ClaudePulse
//

import AppKit
import SwiftUI

// MARK: - Menu bar label

struct MenuBarLabel: View {
    var activeCount: Int
    /// 0…1 breathing-pulse phase from `AppState.pulsePhase`.
    var pulsePhase: Double = 0

    private var isActive: Bool { activeCount > 0 }

    var body: some View {
        Label {
            Text(isActive ? "\(activeCount) active" : "Pulse")
        } icon: {
            // The menu bar ignores SwiftUI tinting (it re-renders the label
            // as a system template image), so the pink state is produced by
            // hand-tinting an NSImage and marking it non-template.
            Image(nsImage: iconImage)
        }
    }

    private var iconImage: NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        let symbol = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Claude Pulse")?.withSymbolConfiguration(config)
        guard let base = symbol else { return NSImage() }
        guard isActive else {
            // Idle: plain template image — adapts to light/dark menu bar.
            base.isTemplate = true
            return base
        }
        // Active: the menu bar flattens SF Symbol animation to a static
        // image, so the "breathe" is emulated — redraw the symbol each
        // frame at a smoothly swelling scale (centered on a fixed canvas
        // so nothing clips and the icon doesn't wander) and fade its pink
        // between dim and full over the same wave. The fade is what makes
        // the pulse actually visible; the swell alone was lost at menu-bar
        // size. isTemplate = false keeps the color.
        let wave = 0.5 - 0.5 * cos(2 * .pi * pulsePhase)
        let swell = 1.0 + Self.maxSwell * wave
        let size = base.size
        let canvas = NSSize(width: ceil(size.width * (1 + Self.maxSwell)),
                           height: ceil(size.height * (1 + Self.maxSwell)))
        let tinted = NSImage(size: canvas)
        tinted.lockFocus()
        let w = size.width * swell
        let h = size.height * swell
        base.draw(in: NSRect(x: (canvas.width - w) / 2, y: (canvas.height - h) / 2, width: w, height: h))
        NSColor.systemPink.withAlphaComponent(0.35 + 0.6 * wave).set()
        NSRect(origin: .zero, size: canvas).fill(using: .sourceAtop)
        tinted.unlockFocus()
        tinted.isTemplate = false
        return tinted
    }

    /// How far the symbol swells at the peak of the pulse.
    private static let maxSwell: Double = 0.18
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
