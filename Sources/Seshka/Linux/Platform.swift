import Foundation

/// Where things are on Linux, and how it does what differs between systems.
enum Platform {
    /// Where Claude Code keeps each session's scratch files and command output.
    static let scratchRoot = "/tmp/claude-\(getuid())"

    /// Where seshka keeps what it writes down: its counts, its log, what the plugin tells it.
    static var dataFolder: URL {
        let named = ProcessInfo.processInfo.environment["XDG_DATA_HOME"].flatMap { $0.hasPrefix("/") ? $0 : nil }
        let base = named.map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/share")
        return base.appendingPathComponent("seshka")
    }

    /// Where small things are kept between runs: a file of seshka's own.
    static let saved = Saved()

    /// Moves a folder to the desktop's trash, where it can be taken back from: the folder and a note
    /// of where it came from, as every Linux desktop keeps them.
    static func trash(_ path: String) throws {
        let fm = FileManager.default
        let trash = dataFolder.deletingLastPathComponent().appendingPathComponent("Trash")
        let files = trash.appendingPathComponent("files"), notes = trash.appendingPathComponent("info")
        try fm.createDirectory(at: files, withIntermediateDirectories: true)
        try fm.createDirectory(at: notes, withIntermediateDirectories: true)
        // A name taken by something already in the trash gets a number after it.
        let wanted = (path as NSString).lastPathComponent
        var name = wanted
        var count = 1
        while fm.fileExists(atPath: files.appendingPathComponent(name).path) || fm.fileExists(atPath: notes.appendingPathComponent(name + ".trashinfo").path) {
            count += 1
            name = "\(wanted).\(count)"
        }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let from = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        let note = "[Trash Info]\nPath=\(from)\nDeletionDate=\(format.string(from: Date()))\n"
        try note.write(to: notes.appendingPathComponent(name + ".trashinfo"), atomically: true, encoding: .utf8)
        do {
            try fm.moveItem(atPath: path, toPath: files.appendingPathComponent(name).path)
        } catch {
            try? fm.removeItem(at: notes.appendingPathComponent(name + ".trashinfo"))
            throw error
        }
    }

    /// Whether a record Claude Code keeps of one of its processes is about the process with this PID
    /// now, when the start it names is not written the way `ps` writes one. On Linux it may be the
    /// system's own count of clock ticks. Failing that, the session must have started within moments
    /// of the process.
    static func isRecord(_ record: [String: Any], of pid: Int32) -> Bool {
        guard let process = ProcessTable.Entry(pid) else { return false }
        let named = (record["procStart"] as? String)?.trimmingCharacters(in: .whitespaces) ?? (record["procStart"] as? NSNumber)?.stringValue
        if named == process.ticks { return true }
        let session = (record["startedAt"] as? NSNumber)?.doubleValue ?? (record["startedAt"] as? String).flatMap(Double.init)
        guard let session else { return false }
        return abs(session / 1000 - process.started) < 10
    }
}
