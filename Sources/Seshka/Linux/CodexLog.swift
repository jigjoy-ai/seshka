import Foundation

/// On a Mac the log of Codex's background server says which window asked for which thread. It is
/// not read here, so a Codex window is known only by the thread it started with.
enum CodexLog {
    struct Request {
        let time: Date
        let connection: Int
    }

    static func requests(_ kinds: [String], server: Int32, from: Date, to: Date) -> [Request] { [] }
}
