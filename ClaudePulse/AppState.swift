//
//  AppState.swift
//  ClaudePulse
//

import Foundation
import WidgetKit
import SwiftUI

/// Root observable model. Owns the scan loop:
///
/// - A 5-second timer picks up in-file updates (status flips edit the same
///   `sessions/<pid>.json` file and produce no directory events).
/// - `DispatchSource` filesystem watches on `~/.claude/sessions` and
///   `~/.claude/jobs` make session start/stop near-instant.
///
/// On every refresh it tails busy sessions' transcripts for the live
/// "what it's doing" line, then publishes the merged state to the menu bar
/// and (when it changed) writes the widget bridge file and reloads the
/// widget.
@MainActor
@Observable
final class AppState {
    private(set) var sessions: [PulseSession] = []
    private(set) var lastScanAt: Date?

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var dirSources: [DispatchSourceFileSystemObject] = []
    /// sessionId → transcript byte offset consumed so far.
    @ObservationIgnored private var transcriptOffsets: [String: Int] = [:]
    /// sessionId → last action line, so the UI keeps showing it while the
    /// transcript is quiet.
    @ObservationIgnored private var lastActions: [String: String?] = [:]
    @ObservationIgnored private var lastPublished: [PulseSession] = []
    /// Timestamp of the last `reloadTimelines` call. macOS 27's chronod
    /// defers reloads it considers too frequent, so pushing on every 5 s
    /// state change mostly queues deferred no-ops; 15 s is the floor.
    @ObservationIgnored private var lastReloadAt: Date?

    /// Phase (0…1) of the menu-bar icon's breathing pulse, driven at ~30 fps
    /// while at least one session is active. The menu bar flattens SwiftUI
    /// and SF Symbol effects to a static image, so the "breathe" is emulated
    /// by redrawing the symbol at an animated scale each frame.
    private(set) var pulsePhase: Double = 0

    @ObservationIgnored private var pulseTask: Task<Void, Never>?

    var activeCount: Int { sessions.filter { $0.isActive }.count }

    // MARK: - Start/stop

    func start() {
        guard timer == nil else { return }
        watchDirectories()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refresh() }
        }
        refresh()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        pulseTask?.cancel()
        pulseTask = nil
        pulsePhase = 0
        dirSources.forEach { $0.cancel() }
        dirSources.removeAll()
    }

    /// Start or stop the pulse driver. The phase is derived from the wall
    /// clock, so the breathing never drifts and a session starting or
    /// ending mid-cycle is invisible.
    private func setPulse(_ active: Bool) {
        if active {
            guard pulseTask == nil else { return }
            pulseTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(33))
                    guard let self, !Task.isCancelled else { return }
                    self.pulsePhase = (Date.now.timeIntervalSinceReferenceDate / 1.6)
                        .truncatingRemainder(dividingBy: 1)
                }
            }
        } else {
            pulseTask?.cancel()
            pulseTask = nil
            pulsePhase = 0
        }
    }

    private func watchDirectories() {
        let fm = FileManager.default
        for dir in [PulsePaths.sessionsDir, PulsePaths.jobsDir]
        where fm.fileExists(atPath: dir.path) {
            let fd = open(dir.path, O_EVTONLY)
            guard fd >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.write, .rename, .delete],
                queue: .main
            )
            source.setEventHandler { [weak self] in
                Task { @MainActor [weak self] in self?.refresh() }
            }
            source.setCancelHandler { close(fd) }
            source.resume()
            dirSources.append(source)
        }
    }

    // MARK: - Refresh

    func refresh() {
        let scanned = PulseScanner.scan()

        var enriched = scanned
        for index in enriched.indices where enriched[index].isAlive && enriched[index].status == .busy {
            let session = enriched[index]
            guard let transcript = transcriptURL(for: session) else { continue }
            let offset = transcriptOffsets[session.id] ?? 0
            let tail = TranscriptTailer.tail(transcript, fromOffset: offset)
            transcriptOffsets[session.id] = tail.offset
            if let action = tail.action {
                enriched[index].action = action
            }
            // No new activity: keep the last known line.
            if enriched[index].action == nil, let last = lastActions[session.id] {
                enriched[index].action = last
            }
            lastActions[session.id] = enriched[index].action
        }

        // Drop bookkeeping for sessions that are gone.
        let liveIds = Set(enriched.map(\.id))
        for key in transcriptOffsets.keys where !liveIds.contains(key) {
            transcriptOffsets.removeValue(forKey: key)
        }
        for key in lastActions.keys where !liveIds.contains(key) {
            lastActions.removeValue(forKey: key)
        }

        let changed = enriched != lastPublished
        sessions = enriched
        lastPublished = enriched
        lastScanAt = Date()

        // The menu-bar icon pulses while anything is active.
        setPulse(activeCount > 0)

        if changed {
            StateBridge.write(PulseState(generatedAt: Date(), sessions: enriched))
            // The bridge file is the source of truth and is now current;
            // throttle the reload ask so chronod's refresh budget isn't
            // burned on changes it would only defer anyway.
            let now = Date()
            if let last = lastReloadAt, now.timeIntervalSince(last) < 15 {
                // Skipped: the widget's 60 s backstop (or the next
                // un-throttled change) will pick the file up.
            } else {
                lastReloadAt = now
                WidgetCenter.shared.reloadTimelines(ofKind: PulseWidgetKind.id)
            }
        }
    }

    private func transcriptURL(for session: PulseSession) -> URL? {
        if let path = session.transcriptPath, !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        return PulseScanner.transcriptPath(cwd: session.cwd, sessionId: session.id)
    }
}
