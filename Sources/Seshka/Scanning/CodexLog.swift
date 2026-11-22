import Foundation
import SQLite3

/// What the log of Codex's background server says about who asked it for what.
///
/// Every window that connects to the server gets a connection number, and the log notes each
/// request with the number it came in on:
///
///     app-server request: thread/start connection_id=ConnectionId(18) request_id=...
///
/// It says neither which process a connection is, nor which thread a request made. The time tells
/// both: a window connects the moment it starts, and a thread is taken up the moment it is asked for.
///
/// Codex keeps only the last thousand or so of these lines, an hour's worth on a busy day. So what
/// is read here has to be remembered by whoever reads it.
enum CodexLog {
    struct Request {
        let time: Date
        let connection: Int
    }

    private static let number = #/ConnectionId\((\d+)\)/#

    /// The requests of these kinds ("initialize", "thread/start") the server noted between two moments.
    static func requests(_ kinds: [String], server: Int32, from: Date, to: Date) -> [Request] {
        guard let file = newest() else { return [] }
        var database: OpaquePointer?
        guard sqlite3_open_v2(file, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            sqlite3_close(database)
            return []
        }
        defer { sqlite3_close(database) }
        // Codex writes here all the time. Never wait on it for long.
        sqlite3_busy_timeout(database, 150)

        let wanted = kinds.map { _ in "feedback_log_body LIKE ?" }.joined(separator: " OR ")
        let sql = "SELECT ts, ts_nanos, feedback_log_body FROM logs WHERE thread_id IS NULL AND process_uuid LIKE ? "
            + "AND ts BETWEEN ? AND ? AND (\(wanted)) ORDER BY ts, ts_nanos"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        // SQLite must copy the text: the Swift strings do not outlive the call.
        let copied = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(statement, 1, "pid:\(server):%", -1, copied)
        sqlite3_bind_int64(statement, 2, Int64(from.timeIntervalSince1970.rounded(.down)))
        sqlite3_bind_int64(statement, 3, Int64(to.timeIntervalSince1970.rounded(.up)))
        for (i, kind) in kinds.enumerated() {
            sqlite3_bind_text(statement, Int32(4 + i), "app-server request: \(kind) connection_id=%", -1, copied)
        }

        var found: [Request] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let time = Date(timeIntervalSince1970: Double(sqlite3_column_int64(statement, 0)) + Double(sqlite3_column_int64(statement, 1)) / 1e9)
            guard time >= from, time <= to, let text = sqlite3_column_text(statement, 2),
                  let match = String(cString: text).firstMatch(of: number), let connection = Int(match.1) else { continue }
            found.append(Request(time: time, connection: connection))
        }
        return found
    }

    /// The log's name carries the number of its layout, which grows with Codex: logs_2.sqlite today.
    private static func newest() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path + "/.codex"
        let names = (try? FileManager.default.contentsOfDirectory(atPath: home)) ?? []
        let logs = names.compactMap { name -> (Int, String)? in
            guard name.hasPrefix("logs_"), name.hasSuffix(".sqlite"), let layout = Int(name.dropFirst(5).dropLast(7)) else { return nil }
            return (layout, name)
        }
        return logs.max { $0.0 < $1.0 }.map { home + "/" + $0.1 }
    }
}
