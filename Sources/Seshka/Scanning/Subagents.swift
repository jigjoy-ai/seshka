import Foundation

/// The subagents of a Claude Code session. Each writes a transcript of its own, line by line as it works.
enum Subagents {
    /// A transcript written to this lately belongs to one still at work, unless it says it is done.
    /// Thinking and long commands leave gaps between its lines.
    static let recent: TimeInterval = 300

    private static var folders: [String: String] = [:]
    private static let lock = NSLock()

    static func areWorking(in session: String, now: Date = Date()) -> Bool {
        guard let folder = folder(of: session) else { return false }
        let manager = FileManager.default
        for name in (try? manager.contentsOfDirectory(atPath: folder)) ?? [] where name.hasSuffix(".jsonl") {
            let path = "\(folder)/\(name)"
            guard let written = (try? manager.attributesOfItem(atPath: path))?[.modificationDate] as? Date,
                  now.timeIntervalSince(written) < recent, !isDone(lastLines(of: path)) else { continue }
            return true
        }
        return false
    }

    /// The last thing a finished one writes is an answer that asks for no tool, or its report being
    /// handed over: a call to SubagentHandback and the reply to it.
    static func isDone(_ lines: [Data]) -> Bool {
        let entries = lines.compactMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
        guard let last = entries.last, let message = last["message"] as? [String: Any] else { return false }
        if last["type"] as? String == "assistant", message["stop_reason"] as? String == "end_turn" { return true }
        guard let call = entries.last(where: { $0["type"] as? String == "assistant" })?["message"] as? [String: Any],
              let content = call["content"] as? [[String: Any]] else { return false }
        return content.contains { $0["name"] as? String == "SubagentHandback" }
    }

    private static func folder(of session: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        let manager = FileManager.default
        if let known = folders[session] { return known }
        let root = manager.homeDirectoryForCurrentUser.path + "/.claude/projects"
        for project in (try? manager.contentsOfDirectory(atPath: root)) ?? [] {
            let folder = "\(root)/\(project)/\(session)/subagents"
            if manager.fileExists(atPath: folder) {
                folders[session] = folder
                return folder
            }
        }
        return nil
    }

    /// A line can hold a whole file. One longer than this is no short last answer, and reads as nothing.
    private static func lastLines(of path: String) -> [Data] {
        guard let handle = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? handle.close() }
        let chunk: UInt64 = 256 * 1024
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > chunk ? size - chunk : 0)
        return ((try? handle.readToEnd()) ?? Data()).split(separator: UInt8(ascii: "\n")).suffix(2).map { Data($0) }
    }
}
