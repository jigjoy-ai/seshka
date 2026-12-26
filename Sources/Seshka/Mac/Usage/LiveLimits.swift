import Foundation

/// The limits seshka's plugin writes down while Claude works (claude-plugin/hooks/limits.js).
///
/// The file is seshka's: it is made empty when the app starts, and the plugin writes only where it finds
/// one. It is written in place, so a reader can come across half of it. That reads as nothing.
enum LiveLimits {
    static let file = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Seshka/limits.json")

    static func read() -> Usage? {
        (try? Data(contentsOf: file)).flatMap { parse($0) }
    }

    static func parse(_ data: Data, now: Date = Date()) -> Usage? {
        guard let written = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let at = (written["at"] as? NSNumber)?.doubleValue,
              let limits = written["limits"] as? [[String: Any]] else { return nil }
        let plan = Usage.plan(read: at, now: now) { key in
            guard let limit = limits.first(where: { $0["kind"] as? String == key }) else { return nil }
            return (limit["percentUsed"], limit["resetsAt"])
        }
        return plan.isEmpty ? nil : Usage(plan: plan)
    }

    /// Calls back on the main queue whenever the file is written, removed or replaced.
    static func watch(_ changed: @escaping (DispatchSource.FileSystemEvent) -> Void) -> DispatchSourceFileSystemObject? {
        let manager = FileManager.default
        if !manager.fileExists(atPath: file.path) {
            try? manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            manager.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        let descriptor = open(file.path, O_EVTONLY)
        guard descriptor >= 0 else { return nil }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .delete, .rename], queue: .main)
        source.setEventHandler { [unowned source] in changed(source.data) }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        return source
    }
}
