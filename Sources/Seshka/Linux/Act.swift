import Foundation

/// Killing, with the bookkeeping the Mac app does around it: what went is counted, written down
/// with the reason, and an ended session is kept so that it can be brought back.
enum Act {
    /// Kills, and returns what is gone. `session` is the one among them that is the agent's own
    /// process of an open session.
    @discardableResult
    static func kill(_ procs: [Proc], reason: Cleanup.Reason, detail: String? = nil, place: String, session: Int32? = nil) -> [Proc] {
        Killer.terminate(procs)
        let gone = procs.filter { !Killer.isRunning($0.pid) }
        guard !gone.isEmpty else { return [] }
        let ended = gone.filter { $0.pid == session }.count
        var history = History.load()
        history.add(History.Tally(processes: gone.count - ended, sessions: ended, automatic: reason.automatic ? ended : 0,
                                  memory: gone.reduce(UInt64(0)) { $0 + $1.memory }))
        history.save()
        CleanupLog.note(Cleanup(reason: reason, detail: detail, items: gone.map { Cleanup.Item($0, place: place, session: $0.pid == session) }))
        return gone
    }

    /// Ends an open session: the agent's process and what it has running, except protected processes.
    /// Nil when the agent's process would not go. `back` is how to resume it, when it can be.
    /// `all` is the scan the session came from: a command it started only a moment ago is not yet
    /// counted among what it has in the background, and would otherwise be left behind.
    static func end(_ session: RunningSession, among all: [Proc], reason: Cleanup.Reason) -> (freed: UInt64, back: Resumable?)? {
        // Asked while it still runs: afterwards its folder can no longer be read.
        let back = Resumable(session)
        let known = Set(session.procs.map(\.pid))
        let recent = all.filter { $0.sessionAlive && $0.harness == session.harness && $0.sessionID == session.sessionID && !known.contains($0.pid) }
        let gone = kill([session.process] + (session.procs + recent).filter { !Protected.covers($0) }, reason: reason,
                        place: session.name, session: session.process.pid)
        guard gone.contains(where: { $0.pid == session.process.pid }) else { return nil }
        if let back { Resumable.save(Resumable.trimmed([back] + Resumable.load())) }
        return (gone.reduce(UInt64(0)) { $0 + $1.memory }, back)
    }
}
