//
//  ActionFormatter.swift
//  ClaudePulse — shared
//

import Foundation

/// Turns a transcript `tool_use` block (or a text block) into a short,
/// human-readable "what it's doing" line for the UI.
enum ActionFormatter {
    static func toolLine(name: String, input: [String: Any]?) -> String {
        func str(_ key: String) -> String? { input?[key] as? String }

        switch name {
        case "Bash":
            let cmd = (str("command") ?? "").replacingOccurrences(of: "\\\n", with: " ")
            let first = firstLine(cmd)
            return "Running \(truncate(first, 80))"
        case "Edit":
            return "Editing \(basename(str("file_path")))"
        case "Write":
            return "Writing \(basename(str("file_path")))"
        case "Read":
            return "Reading \(basename(str("file_path")))"
        case "Glob":
            return "Finding files"
        case "Grep":
            return "Searching \(truncate(str("pattern") ?? "", 40))"
        case "WebFetch":
            return "Fetching \(truncate(str("url") ?? "web", 60))"
        case "WebSearch":
            return "Searching the web"
        case "Agent":
            return "Spawning a subagent"
        case "Workflow":
            return "Running a workflow"
        case "TaskCreate":
            return "Creating a task"
        case "TaskUpdate":
            return "Updating a task"
        case "TaskOutput":
            return "Awaiting a task"
        case "TaskStop":
            return "Stopping a task"
        case "AskUserQuestion":
            return "Waiting for your input"
        case "ToolSearch":
            return "Loading tools"
        case "SendMessage":
            return "Messaging another session"
        default:
            return name
        }
    }

    static func summarize(_ text: String) -> String {
        let line = firstLine(text.replacingOccurrences(of: "\n", with: " "))
        return truncate(line, 90)
    }

    // MARK: - Small string helpers

    static func firstLine(_ s: String) -> String {
        let split = s.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: true)
        return split.first.map(String.init) ?? s
    }

    static func truncate(_ s: String, _ max: Int) -> String {
        let trimmed = s.trimmingCharacters(in: .whitespaces)
        guard trimmed.count > max else { return trimmed }
        return String(trimmed.prefix(max)).trimmingCharacters(in: .whitespaces) + "…"
    }

    static func basename(_ path: String?) -> String {
        guard let path, !path.isEmpty else { return "a file" }
        return (path as NSString).lastPathComponent
    }
}
