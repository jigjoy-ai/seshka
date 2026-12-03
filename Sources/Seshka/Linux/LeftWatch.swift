import Foundation

/// How long each leftover process has been one, as far as the service has seen. A process's age says
/// when it started, not when its session closed, so the count starts when it first shows up as left
/// behind. After the service restarts it starts again, which errs towards leaving things alone.
struct LeftWatch {
    private var seen: [Int32: (command: String, since: Date)] = [:]

    /// The processes left for `minutes` or more, by the session that left them, protected ones aside.
    mutating func due(in groups: [SessionGroup], after minutes: Int, now: Date = Date()) -> [(group: SessionGroup, procs: [Proc])] {
        var current: [Int32: (command: String, since: Date)] = [:]
        var due: [(group: SessionGroup, procs: [Proc])] = []
        for group in groups {
            let ready = group.procs.filter { proc in
                // PIDs get reused: the same number with another command is another process.
                let since = seen[proc.pid].flatMap { $0.command == proc.command ? $0.since : nil } ?? now
                current[proc.pid] = (proc.command, since)
                return now.timeIntervalSince(since) >= Double(minutes) * 60 && !Protected.covers(proc)
            }
            if !ready.isEmpty { due.append((group, ready)) }
        }
        seen = current
        return due
    }
}
