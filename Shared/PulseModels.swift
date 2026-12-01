//
//  PulseModels.swift
//  ClaudePulse — shared
//

import Foundation

// MARK: - Raw file shapes

/// `~/.claude/sessions/<pid>.json` — one per live session process.
///
/// The format is undocumented, so every field is optional: parsing must
/// never fail because the CLI added, renamed, or dropped a field.
struct RegisteredSession: Decodable {
    let pid: Int32?
    let sessionId: String?
    let cwd: String?
    let startedAt: Double?      // epoch milliseconds
    let kind: String?           // "interactive" | "background" | ...
    let entrypoint: String?
    let status: String?         // "busy" | "idle" | "waiting" | ...
    let waitingFor: String?     // e.g. "permission"
    let updatedAt: Double?      // epoch milliseconds
    let statusUpdatedAt: Double?
    let name: String?
    let nameSource: String?
}

/// `~/.claude/jobs/<short>/state.json` — background-job bookkeeping.
struct JobState: Decodable {
    let state: String?          // "running" | "done" | ...
    let detail: String?         // human summary of the last state change
    let tempo: String?
    let name: String?
    let intent: String?
    let color: String?
    let sessionId: String?
    let cwd: String?
    let tokens: Int?
    let inFlight: InFlight?
    let linkScanPath: String?   // absolute path of the session transcript
    let linkScanOffset: Int?
    let createdAt: Date?
    let updatedAt: Date?
    let output: JobOutput?

    struct InFlight: Decodable {
        let tasks: Int?
        let queued: Int?
        let kinds: [String]?
    }

    struct JobOutput: Decodable {
        let result: String?
    }

    private enum CodingKeys: String, CodingKey {
        case state, detail, tempo, name, intent, color, sessionId, cwd,
             tokens, inFlight, linkScanPath, linkScanOffset, createdAt, updatedAt, output
    }

    // Custom decoding: dates are ISO-8601 strings (with fractional seconds),
    // and the synthesized decoder would reject missing keys.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        state = try c.decodeIfPresent(String.self, forKey: .state)
        detail = try c.decodeIfPresent(String.self, forKey: .detail)
        tempo = try c.decodeIfPresent(String.self, forKey: .tempo)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        intent = try c.decodeIfPresent(String.self, forKey: .intent)
        color = try c.decodeIfPresent(String.self, forKey: .color)
        sessionId = try c.decodeIfPresent(String.self, forKey: .sessionId)
        cwd = try c.decodeIfPresent(String.self, forKey: .cwd)
        tokens = try c.decodeIfPresent(Int.self, forKey: .tokens)
        inFlight = try c.decodeIfPresent(InFlight.self, forKey: .inFlight)
        linkScanPath = try c.decodeIfPresent(String.self, forKey: .linkScanPath)
        linkScanOffset = try c.decodeIfPresent(Int.self, forKey: .linkScanOffset)
        createdAt = PulseDate.parse(try c.decodeIfPresent(String.self, forKey: .createdAt))
        updatedAt = PulseDate.parse(try c.decodeIfPresent(String.self, forKey: .updatedAt))
        output = try c.decodeIfPresent(JobOutput.self, forKey: .output)
    }
}

/// ISO-8601 with optional fractional seconds (as emitted by the CLI).
enum PulseDate {
    private static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parse(_ string: String?) -> Date? {
        guard let string else { return nil }
        return fractional.date(from: string) ?? plain.date(from: string)
    }
}

// MARK: - Merged view

/// Merged per-session view that UIs render. `Codable` so the app can ship a
/// snapshot to the widget through the state file.
struct PulseSession: Codable, Identifiable, Hashable, Sendable {
    var id: String              // sessionId (falls back to pid)
    var displayName: String
    var project: String         // basename of cwd
    var cwd: String?
    var kind: Kind
    var status: Status
    var waitingFor: String?
    /// Live "what it's doing" line (transcript tail or job detail).
    var action: String?
    var tokens: Int?
    var inFlightTasks: Int?
    var inFlightQueued: Int?
    var jobState: String?
    var jobDetail: String?
    var color: String?
    var transcriptPath: String? // absolute transcript path, if known
    var startedAt: Date?
    var lastUpdate: Date?
    var isAlive: Bool
    var isStale: Bool

    enum Kind: String, Codable, Sendable {
        case interactive, background, other

        init(raw: String?) {
            switch raw {
            case "interactive": self = .interactive
            case "background": self = .background
            default: self = .other
            }
        }
    }

    enum Status: String, Codable, Sendable {
        case busy, idle, waiting, paused, done, failed, other

        init(raw: String?) {
            switch raw {
            case "busy": self = .busy
            case "idle": self = .idle
            case "waiting": self = .waiting
            case "paused": self = .paused
            case "done": self = .done
            case "failed": self = .failed
            default: self = .other
            }
        }
    }

    /// Actively working (or blocked on input) and still running.
    var isActive: Bool {
        isAlive && (status == .busy || status == .waiting || status == .other)
    }
}

/// Snapshot the app writes for the widget to read.
struct PulseState: Codable, Sendable {
    static let schemaVersion = 1

    var schemaVersion: Int = PulseState.schemaVersion
    var generatedAt: Date
    var sessions: [PulseSession]

    var activeSessions: [PulseSession] { sessions.filter { $0.isActive } }

    /// Sample data for widget gallery placeholders.
    static var samples: PulseState {
        let now = Date()
        return PulseState(generatedAt: now, sessions: [
            PulseSession(
                id: "sample-1", displayName: "DaggerheartEvents", project: "DaggerheartEvents",
                cwd: "~/Development/DaggerheartEvents", kind: .background, status: .busy,
                waitingFor: nil, action: "Running xcodebuild -scheme DaggerheartEvents_macOS",
                tokens: 42_000, inFlightTasks: 1, inFlightQueued: 0, jobState: "running",
                jobDetail: nil, color: "purple", transcriptPath: nil,
                startedAt: now.addingTimeInterval(-540), lastUpdate: now.addingTimeInterval(-2),
                isAlive: true, isStale: false
            ),
            PulseSession(
                id: "sample-2", displayName: "website-9", project: "website",
                cwd: "~/Sites/website", kind: .interactive, status: .waiting,
                waitingFor: "permission", action: "Waiting for input",
                tokens: nil, inFlightTasks: nil, inFlightQueued: nil, jobState: nil,
                jobDetail: nil, color: nil, transcriptPath: nil,
                startedAt: now.addingTimeInterval(-1800), lastUpdate: now.addingTimeInterval(-40),
                isAlive: true, isStale: false
            ),
            PulseSession(
                id: "sample-3", displayName: "campaign-bible-4", project: "Rhodans Legacy",
                cwd: "~/Campaign Notes/Rhodans Legacy", kind: .background, status: .idle,
                waitingFor: nil, action: "Done: wrote COMBINED_NOTES.txt",
                tokens: 100_425, inFlightTasks: 0, inFlightQueued: 0, jobState: "done",
                jobDetail: "session paused; recap provided", color: "green", transcriptPath: nil,
                startedAt: now.addingTimeInterval(-7200), lastUpdate: now.addingTimeInterval(-300),
                isAlive: true, isStale: false
            ),
        ])
    }
}
