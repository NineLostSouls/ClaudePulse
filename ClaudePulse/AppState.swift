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
        dirSources.forEach { $0.cancel() }
        dirSources.removeAll()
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

        if changed {
            StateBridge.write(PulseState(generatedAt: Date(), sessions: enriched))
            WidgetCenter.shared.reloadTimelines(ofKind: PulseWidgetKind.id)
        }
    }

    private func transcriptURL(for session: PulseSession) -> URL? {
        if let path = session.transcriptPath, !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        return PulseScanner.transcriptPath(cwd: session.cwd, sessionId: session.id)
    }
}
