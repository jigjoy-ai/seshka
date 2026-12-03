import Foundation

/// What Codex writes down about its sessions, and how to read it.
///
/// Codex calls a session a thread. It puts the thread's ID in the environment of every command it
/// runs (CODEX_THREAD_ID), keeps the conversation in
/// ~/.codex/sessions/<year>/<month>/<day>/rollout-<time>-<thread>.jsonl, and holds
/// ~/.codex/thread-writer-locks/<thread>.lock open for as long as it has the thread open.
///
/// Which process holds it depends on how Codex was started. `codex exec` holds its own thread and
/// runs its own commands. The Codex you type into in a terminal does neither: it is a window onto a
/// server Codex keeps in the background, which holds the thread and runs the commands. Close the
/// window and the server gives the thread up about a minute later, and ends what it was running.
///
/// None of that is a documented interface, so every reading here is optional: without it a session
/// still shows, just with less said about it.
enum Codex {
    static let threadPattern = #/\bCODEX_THREAD_ID=([0-9a-fA-F-]{36})\b/#

    private static var home: String { FileManager.default.homeDirectoryForCurrentUser.path + "/.codex" }

    /// Whether a `codex` process with this command line is a session of its own. The server in the
    /// background is not: it holds many threads at once. Neither is Codex running as a tool of
    /// another agent.
    static func isSession(_ command: String) -> Bool {
        !isServer(command) && !command.contains("codex mcp-server")
    }

    /// The server Codex keeps in the background for its terminal window, its app and the editors.
    static func isServer(_ command: String) -> Bool {
        command.contains("codex app-server")
    }

    /// A server started to be talked to over a pipe by whoever started it, an app for one. It listens
    /// nowhere, so it serves nobody else.
    static func isOwnServer(_ command: String) -> Bool {
        isServer(command) && !command.contains("--listen") && !command.contains("app-server daemon")
    }

    // MARK: - Which thread

    private static let lock = NSLock()
    /// The conversation file of each thread seen so far.
    private static var files: [String: String] = [:]
    private static var listed = Date.distantPast

    /// The threads a Codex process has open right now.
    static func threads(of pid: Int32) -> [String] {
        var threads: [String] = []
        for path in OpenFiles.paths(of: pid) {
            if path.contains("/thread-writer-locks/"), let thread = thread(inName: path, ending: ".lock") {
                threads.append(thread)
            } else if path.contains("/sessions/"), let thread = thread(inName: path, ending: ".jsonl") {
                // The conversation is open too, which saves looking for it.
                lock.lock()
                files[thread] = path
                lock.unlock()
            }
        }
        return threads
    }

    /// The ID a file is named after: the 36 characters before its ending.
    private static func thread(inName path: String, ending: String) -> String? {
        let name = (path as NSString).lastPathComponent
        guard name.hasSuffix(ending), name.count >= 36 + ending.count else { return nil }
        return String(name.dropLast(ending.count).suffix(36))
    }

    /// The file a thread's conversation is kept in.
    private static func file(of thread: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        if let hit = files[thread] { return hit }
        // Looking means walking every day's folder, so not more than once a minute.
        guard Date().timeIntervalSince(listed) > 60 else { return nil }
        listed = Date()
        let root = home + "/sessions"
        guard let walker = FileManager.default.enumerator(atPath: root) else { return nil }
        for case let name as String in walker {
            guard let id = Self.thread(inName: name, ending: ".jsonl") else { continue }
            files[id] = root + "/" + name
        }
        return files[thread]
    }

    // MARK: - What it is about

    private static var folders: [String: String] = [:]

    /// The folder a thread was started in.
    static func folder(of thread: String) -> String? {
        lock.lock()
        let known = folders[thread]
        lock.unlock()
        if let known { return known }
        guard let path = file(of: thread), let folder = firstLine(ofFile: path)?["cwd"] as? String, !folder.isEmpty else { return nil }
        lock.lock()
        folders[thread] = folder
        lock.unlock()
        return folder
    }

    /// When a thread was last taken up: Codex makes its lock then, and removes it when it lets go.
    static func taken(_ thread: String) -> Date? {
        let about = try? FileManager.default.attributesOfItem(atPath: home + "/thread-writer-locks/\(thread).lock")
        return [about?[.creationDate] as? Date, about?[.modificationDate] as? Date].compactMap { $0 }.max()
    }

    /// Project name and title of a thread.
    static func info(_ thread: String) -> (project: String, title: String?) {
        guard let folder = folder(of: thread) else { return (SessionInfo.unknownProject, nil) }
        // Under the home folder, named the way Claude Code's projects are, so the same folder reads
        // the same in both. Elsewhere the folder's own name says more than its whole path would.
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let project = folder == home || folder.hasPrefix(home + "/")
            ? SessionInfo.projectName(ofFolder: SessionInfo.folderName(ofPath: folder))
            : (folder as NSString).lastPathComponent
        return (project, title(of: thread))
    }

    /// The first line of a conversation says where it was started. It also carries the instructions
    /// the session began with, so it can be long.
    private static func firstLine(ofFile path: String) -> [String: Any]? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        var line = Data()
        while line.count < 8 * 1024 * 1024, let chunk = try? handle.read(upToCount: 64 * 1024), !chunk.isEmpty {
            if let end = chunk.firstIndex(of: 0x0A) {
                line.append(chunk[..<end])
                break
            }
            line.append(chunk)
        }
        let json = try? JSONSerialization.jsonObject(with: line) as? [String: Any]
        return json?["payload"] as? [String: Any]
    }

    /// The name Codex gave the thread, from its list of them. The last entry for a thread counts.
    private static func title(of thread: String) -> String? {
        guard let data = FileManager.default.contents(atPath: home + "/session_index.jsonl") else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        for line in text.split(separator: "\n").reversed() where line.contains(thread) {
            guard let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  json["id"] as? String == thread, let name = json["thread_name"] as? String, !name.isEmpty else { continue }
            return name
        }
        return nil
    }

    // MARK: - Working or waiting

    /// Whether a thread is working or waiting, and since when: the last turn that started or ended
    /// in its conversation. Only the tail is read.
    static func status(of thread: String) -> (status: RunningSession.Status, since: Date?) {
        guard let path = file(of: thread), let handle = FileHandle(forReadingAtPath: path) else { return (.unknown, nil) }
        defer { try? handle.close() }
        let chunk: UInt64 = 1024 * 1024
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > chunk ? size - chunk : 0)
        guard let data = try? handle.readToEnd() else { return (.unknown, nil) }
        let text = String(decoding: data, as: UTF8.self)
        for line in text.split(separator: "\n").reversed()
        where line.contains("task_started") || line.contains("task_complete") || line.contains("turn_aborted") {
            // The words also turn up inside what was said. Only an event of the session itself counts.
            guard let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  json["type"] as? String == "event_msg",
                  let event = (json["payload"] as? [String: Any])?["type"] as? String else { continue }
            let status: RunningSession.Status
            switch event {
            case "task_started": status = .busy
            case "task_complete", "turn_aborted": status = .idle
            default: continue
            }
            let since = (json["timestamp"] as? String).flatMap(date)
            // A session counts as waiting from the last thing written to its conversation, whatever
            // that was. Anything written after the turn ended means something was still going on.
            if status == .idle, let since, let written = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date,
               written > since {
                return (status, written)
            }
            return (status, since)
        }
        return (.unknown, nil)
    }

    private static func date(_ text: String) -> Date? {
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = format.date(from: text) { return date }
        format.formatOptions = [.withInternetDateTime]
        return format.date(from: text)
    }
}
