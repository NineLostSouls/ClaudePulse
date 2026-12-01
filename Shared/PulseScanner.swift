//
//  PulseScanner.swift
//  ClaudePulse — shared
//

import Darwin
import Foundation

/// Reads the Claude Code state files and merges them into `[PulseSession]`.
///
/// Defensive by design: every file read and decode can fail (the CLI is
/// writing concurrently, the daemon may be absent, formats may change) and
/// a failure simply means "no data for this file", never a crash.
enum PulseScanner {
    /// How long a "busy" session may go without activity before we flag it.
    static let staleThreshold: TimeInterval = 120

    static func scan(now: Date = Date()) -> [PulseSession] {
        var byId: [String: PulseSession] = [:]
        var displayOrder: [String] = []

        for session in registeredSessions() {
            let id = session.sessionId ?? "pid-\(session.pid ?? 0)"
            let merged = PulseSession(
                id: id,
                displayName: session.name ?? name(fallbackFor: session),
                project: projectName(cwd: session.cwd),
                cwd: session.cwd,
                kind: PulseSession.Kind(raw: session.kind),
                status: PulseSession.Status(raw: session.status),
                waitingFor: session.waitingFor,
                action: nil,
                tokens: nil,
                inFlightTasks: nil,
                inFlightQueued: nil,
                jobState: nil,
                jobDetail: nil,
                color: nil,
                transcriptPath: nil,
                startedAt: epochMillisToDate(session.startedAt),
                lastUpdate: maxMillis(session.updatedAt, session.statusUpdatedAt),
                isAlive: isAlive(session.pid),
                isStale: false
            )
            byId[id] = merged
            displayOrder.append(id)
        }

        for job in jobStates() {
            guard let sid = job.sessionId ?? job.name, !sid.isEmpty else {
                // A job without a session id can still be surfaced if it's running.
                if job.state == "running" { mergeOrphan(job, into: &byId, order: &displayOrder, now: now) }
                continue
            }
            guard let existing = byId[sid] else {
                // No live session file: only surface jobs that are still "running"
                // (a done job whose process is gone is dead weight on a widget).
                if job.state == "running" { mergeOrphan(job, into: &byId, order: &displayOrder, now: now) }
                continue
            }
            byId[sid] = merge(job: job, into: existing, now: now)
        }

        return displayOrder
            .compactMap { byId[$0] }
            .map { applyStaleness($0, now: now) }
            .sorted { a, b in
                let ka = sortKey(a), kb = sortKey(b)
                if ka.0 != kb.0 { return ka.0 < kb.0 }
                return ka.1 > kb.1
            }
    }

    // MARK: - Merging

    private static func merge(job: JobState, into session: PulseSession, now: Date) -> PulseSession {
        var s = session
        if session.kind == .other { s.kind = .background }
        if let name = job.name { s.displayName = name }
        s.jobState = job.state
        s.jobDetail = job.detail
        s.color = job.color
        s.tokens = job.tokens
        s.inFlightTasks = job.inFlight?.tasks
        s.inFlightQueued = job.inFlight?.queued
        if let path = job.linkScanPath { s.transcriptPath = path }
        if let updated = job.updatedAt {
            s.lastUpdate = max(existingDate(s.lastUpdate), updated)
        }
        // Background jobs carry a human summary; use it as the starting action
        // until the transcript tailer produces a fresher one.
        if s.action == nil, let detail = job.detail, !detail.isEmpty {
            s.action = detail
        }
        // A job marked done overrides an optimistic "busy" from the session file.
        if job.state == "done", s.status == .busy { s.status = .idle }
        return s
    }

    private static func mergeOrphan(_ job: JobState, into byId: inout [String: PulseSession], order: inout [String], now: Date) {
        let id = job.sessionId ?? "job-\(job.name ?? "unknown")"
        guard byId[id] == nil else { return }
        byId[id] = PulseSession(
            id: id,
            displayName: job.name ?? "background job",
            project: projectName(cwd: job.cwd),
            cwd: job.cwd,
            kind: .background,
            status: PulseSession.Status(raw: job.state),
            waitingFor: nil,
            action: job.detail,
            tokens: job.tokens,
            inFlightTasks: job.inFlight?.tasks,
            inFlightQueued: job.inFlight?.queued,
            jobState: job.state,
            jobDetail: job.detail,
            color: job.color,
            transcriptPath: job.linkScanPath,
            startedAt: job.createdAt,
            lastUpdate: job.updatedAt,
            isAlive: false,
            isStale: true
        )
        order.append(id)
    }

    private static func applyStaleness(_ session: PulseSession, now: Date) -> PulseSession {
        guard session.isAlive, session.status == .busy else { return session }
        // The transcript's mtime is the freshest activity signal:
        // `sessions/<pid>.json` is only rewritten when the status flips, so
        // mid-turn (often for minutes) the session file looks stale while the
        // session is happily appending to its transcript.
        var last = session.lastUpdate
        if let activity = activityDate(for: session) {
            last = max(existingDate(last), activity)
        }
        guard let last, now.timeIntervalSince(last) > staleThreshold else {
            var s = session
            s.lastUpdate = last
            return s
        }
        var s = session
        s.lastUpdate = last
        s.isStale = true
        return s
    }

    private static func activityDate(for session: PulseSession) -> Date? {
        guard let url = transcriptURL(for: session) else { return nil }
        return try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    private static func transcriptURL(for session: PulseSession) -> URL? {
        if let path = session.transcriptPath, !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        return transcriptPath(cwd: session.cwd, sessionId: session.id)
    }

    private static func sortKey(_ s: PulseSession) -> (rank: Int, recency: Date) {
        let rank: Int
        if !s.isAlive {
            rank = 4
        } else {
            switch s.status {
            case .busy where !s.isStale: rank = 0
            case .busy: rank = 1
            case .waiting: rank = 2
            default: rank = 3
            }
        }
        return (rank, s.lastUpdate ?? .distantPast)
    }

    // MARK: - File reading

    static func registeredSessions() -> [RegisteredSession] {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: PulsePaths.sessionsDir,
            includingPropertiesForKeys: nil
        ) else { return [] }

        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { url -> RegisteredSession? in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? JSONDecoder().decode(RegisteredSession.self, from: data)
            }
    }

    static func jobStates() -> [JobState] {
        guard let dirs = try? FileManager.default.contentsOfDirectory(
            at: PulsePaths.jobsDir,
            includingPropertiesForKeys: nil
        ) else { return [] }

        return dirs
            .compactMap { $0.appendingPathComponent("state.json") }
            .compactMap { url -> JobState? in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? JSONDecoder().decode(JobState.self, from: data)
            }
    }

    // MARK: - Helpers

    static func isAlive(_ pid: Int32?) -> Bool {
        guard let pid, pid > 0 else { return false }
        return kill(pid, 0) == 0
    }

    static func projectName(cwd: String?) -> String {
        guard let cwd, !cwd.isEmpty else { return "unknown" }
        let trimmed = cwd.hasSuffix("/") ? String(cwd.dropLast()) : cwd
        let parts = trimmed.split(separator: "/")
        return parts.last.map(String.init) ?? trimmed
    }

    static func name(fallbackFor session: RegisteredSession) -> String {
        if let cwd = session.cwd {
            return "\(projectName(cwd: cwd))-\(session.pid ?? 0)"
        }
        return "session-\(session.pid ?? 0)"
    }

    private static func epochMillisToDate(_ millis: Double?) -> Date? {
        guard let millis, millis > 0 else { return nil }
        // Values above ~1e12 are milliseconds; below that, seconds (defensive).
        let asSeconds = millis > 1_000_000_000_000 ? millis / 1000 : millis
        return Date(timeIntervalSince1970: asSeconds)
    }

    private static func maxMillis(_ a: Double?, _ b: Double?) -> Date? {
        let dates = [a, b].compactMap { epochMillisToDate($0) }
        return dates.max { $0.timeIntervalSince1970 < $1.timeIntervalSince1970 }
    }

    private static func existingDate(_ date: Date?) -> Date {
        date ?? .distantPast
    }

    /// Derives a transcript path the way the CLI does: `projects/<cwd with "/" → "-">/<sessionId>.jsonl`.
    static func transcriptPath(cwd: String?, sessionId: String) -> URL? {
        guard let cwd, !cwd.isEmpty else { return nil }
        let escaped = cwd.replacingOccurrences(of: "/", with: "-")
        let fm = FileManager.default
        let candidates = [
            PulsePaths.projectsDir.appendingPathComponent(escaped, isDirectory: true)
                .appendingPathComponent("\(sessionId).jsonl"),
        ]
        for url in candidates where fm.fileExists(atPath: url.path) {
            return url
        }
        // Fall back to a directory scan in case the escaping rule changes.
        guard let dirs = try? fm.contentsOfDirectory(at: PulsePaths.projectsDir, includingPropertiesForKeys: nil) else {
            return nil
        }
        for dir in dirs {
            let url = dir.appendingPathComponent("\(sessionId).jsonl")
            if fm.fileExists(atPath: url.path) { return url }
        }
        return nil
    }
}
