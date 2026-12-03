import Foundation

/// Where things are on a Mac, and how it does what differs between systems.
enum Platform {
    /// Where Claude Code keeps each session's scratch files and command output.
    static let scratchRoot = "/private/tmp/claude-\(getuid())"

    /// Where seshka keeps what it writes down: its counts, its log, what the plugin tells it.
    static var dataFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Seshka")
    }

    /// Where small things are kept between runs: the app's own settings.
    static var saved: UserDefaults { .standard }

    /// Whether a record Claude Code keeps of one of its processes is about the process with this PID
    /// now, when the start it names does not read as `ps` writes one. On a Mac it always does.
    static func isRecord(_ record: [String: Any], of pid: Int32) -> Bool { false }

    /// Moves a folder to the Trash, where it can be taken back from.
    static func trash(_ path: String) throws {
        try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
    }
}
