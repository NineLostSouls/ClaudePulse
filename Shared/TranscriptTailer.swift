//
//  TranscriptTailer.swift
//  ClaudePulse — shared
//

import Foundation

/// Incrementally tails a session transcript (`.jsonl`) to derive the latest
/// "what it's doing" line.
///
/// Only bytes appended since `fromOffset` are read, so steady-state cost is
/// the size of new activity since the last tick (usually a few KB), even for
/// multi-megabyte transcripts.
enum TranscriptTailer {
    struct Tail {
        /// Byte offset to pass back next time (points just past the last
        /// complete line consumed).
        var offset: Int
        var action: String?
    }

    /// Reads up to `maxBytes` from `fromOffset` and returns the latest action
    /// found in the complete lines, plus the next offset.
    static func tail(_ url: URL, fromOffset offset: Int, maxBytes: Int = 256 * 1024) -> Tail {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
              let fileSize = values.fileSize
        else {
            return Tail(offset: offset, action: nil)
        }
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return Tail(offset: offset, action: nil)
        }
        defer { try? handle.close() }

        let size = fileSize
        var start = offset
        if size < start {
            // Transcript shrank (compaction or rewrite): rescan from the top.
            start = 0
        }
        guard size > start else {
            return Tail(offset: start, action: nil)
        }

        let toRead = min(size - start, maxBytes)
        do {
            try handle.seek(toOffset: UInt64(start))
        } catch {
            return Tail(offset: offset, action: nil)
        }
        guard let data = try? handle.read(upToCount: toRead), !data.isEmpty else {
            return Tail(offset: start, action: nil)
        }

        // Consume only complete lines; leave a trailing partial line for next tick.
        guard let lastNewline = data.lastIndex(of: 0x0A) else {
            return Tail(offset: start, action: nil)
        }
        let consumed = lastNewline - data.startIndex + 1
        let nextOffset = start + consumed
        let complete = data.prefix(consumed)

        var lineAction: String? = nil
        for line in complete.split(separator: 0x0A, omittingEmptySubsequences: true).reversed() {
            if let found = TranscriptTailer.action(fromJSONLine: line) {
                lineAction = found
                break
            }
        }
        return Tail(offset: nextOffset, action: lineAction)
    }

    // MARK: - Line parsing

    /// Extracts an action line from one transcript event line.
    /// Returns nil for events that don't describe an action (user turns,
    /// tool results, housekeeping).
    static func action(fromJSONLine line: Data) -> String? {
        guard
            let obj = try? JSONSerialization.jsonObject(with: line),
            let record = obj as? [String: Any],
            let type = record["type"] as? String
        else { return nil }

        switch type {
        case "assistant":
            guard
                let message = record["message"] as? [String: Any],
                let content = message["content"] as? [[String: Any]]
            else { return nil }
            // Prefer the last tool_use (the action actually being taken);
            // fall back to the last text block.
            var textFallback: String? = nil
            for block in content.reversed() {
                switch block["type"] as? String {
                case "tool_use":
                    if let name = block["name"] as? String {
                        return ActionFormatter.toolLine(name: name, input: block["input"] as? [String: Any])
                    }
                case "text":
                    if let text = block["text"] as? String, !text.isEmpty, textFallback == nil {
                        textFallback = ActionFormatter.summarize(text)
                    }
                default:
                    break
                }
            }
            return textFallback
        default:
            return nil
        }
    }
}
