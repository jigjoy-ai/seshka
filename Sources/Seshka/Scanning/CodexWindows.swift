import Foundation

/// Works out which Codex window shows which of the threads its background server holds.
///
/// Codex writes that down nowhere. What its server does log is the connection each request came in
/// on (see CodexLog). So a window is known by the connections made as it started, a thread by the
/// connection that asked for it, and the two are put together. Where the log no longer reaches,
/// only the thread a window started with can still be told, by the time alone. Anything else is
/// left unplaced: a session shown without a status is better than one shown with another's.
enum CodexWindows {
    struct Process {
        let pid: Int32
        let started: Date
    }

    struct Served {
        let thread: String
        let server: Process
        /// When the server took the thread up.
        let taken: Date
    }

    /// What was read from the log, kept because the log forgets within the hour.
    private struct Memory: Codable {
        /// By window, as "pid@start": the connections it made.
        var windows: [String: [String]] = [:]
        /// By thread: the connection that asked for it.
        var threads: [String: String] = [:]
    }

    private static let key = "codexConnections"
    private static let lock = NSLock()
    private static var memory: Memory = {
        guard let saved = UserDefaults.standard.data(forKey: key),
              let memory = try? JSONDecoder().decode(Memory.self, from: saved) else { return Memory() }
        return memory
    }()

    /// A window starts its first thread within moments of opening.
    private static let startup: TimeInterval = 5

    /// The threads each window shows, by the window's process.
    static func threads(of windows: [Process], served: [Served], servers: [Process]) -> [Int32: [String]] {
        lock.lock()
        defer { lock.unlock() }
        let before = memory
        let windows = windows.sorted { $0.started < $1.started }

        // The connections each window made: whatever connected between its start and the next window's.
        for (i, window) in windows.enumerated() where memory.windows[name(window)] == nil {
            let next = i + 1 < windows.count ? windows[i + 1].started : .distantFuture
            let until = min(window.started.addingTimeInterval(startup), next)
            let made = servers.flatMap { server in
                CodexLog.requests(["initialize"], server: server.pid, from: window.started.addingTimeInterval(-0.3), to: until)
                    .map { connection($0.connection, of: server) }
            }
            if !made.isEmpty { memory.windows[name(window)] = made }
        }
        // The connection that asked for each thread: the last such request before the thread was taken up.
        for entry in served where memory.threads[entry.thread] == nil {
            let asked = CodexLog.requests(["thread/start", "thread/resume", "thread/fork"], server: entry.server.pid,
                                          from: entry.taken.addingTimeInterval(-5), to: entry.taken.addingTimeInterval(0.3))
            guard let last = asked.last else { continue }
            // Two windows asking in the same instant cannot be told apart.
            if asked.contains(where: { $0.connection != last.connection && last.time.timeIntervalSince($0.time) < 0.2 }) { continue }
            memory.threads[entry.thread] = connection(last.connection, of: entry.server)
        }

        var shown: [Int32: [String]] = [:]
        for entry in served {
            if let asked = memory.threads[entry.thread],
               let window = windows.first(where: { memory.windows[name($0)]?.contains(asked) ?? false }) {
                shown[window.pid, default: []].append(entry.thread)
                continue
            }
            // Without the log: the thread a window started with, taken up right after it opened,
            // with no other window opened in between.
            let fitting = windows.filter { $0.started <= entry.taken && entry.taken.timeIntervalSince($0.started) <= startup }
            if let window = fitting.last {
                shown[window.pid, default: []].append(entry.thread)
            }
        }

        // Forget the windows that are gone, and the threads no longer served once there are many.
        let open = Set(windows.map(name))
        memory.windows = memory.windows.filter { open.contains($0.key) }
        if memory.threads.count > 300 {
            let held = Set(served.map(\.thread))
            memory.threads = memory.threads.filter { held.contains($0.key) }
        }
        if memory.windows != before.windows || memory.threads != before.threads,
           let saved = try? JSONEncoder().encode(memory) {
            UserDefaults.standard.set(saved, forKey: key)
        }
        return shown
    }

    /// A process's PID may be handed out again; with its start it names one process only.
    private static func name(_ process: Process) -> String {
        "\(process.pid)@\(Int(process.started.timeIntervalSince1970))"
    }

    /// Connection numbers start over when the server does, so the server is part of the name.
    private static func connection(_ number: Int, of server: Process) -> String {
        "\(name(server)):\(number)"
    }
}
