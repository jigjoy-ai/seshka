import Foundation

extension Scanner {
    /// Every open Codex session, with the background processes from `procs` that belong to it.
    static func codexSessions(procs: [Proc]) -> [RunningSession] {
        let uid = String(getuid())
        var codex: [(pid: Int32, ppid: Int32, age: Int)] = []
        for line in Shell.run("/bin/ps", ["-U", uid, "-o", "pid=,ppid=,etime=,comm="]).split(separator: "\n") {
            guard let f = fields(line, 4), let pid = Int32(f[0]), let ppid = Int32(f[1]),
                  (f[3] as NSString).lastPathComponent == "codex" else { continue }
            codex.append((pid, ppid, seconds(fromElapsed: f[2])))
        }
        guard !codex.isEmpty else { return [] }

        let list = codex.map { String($0.pid) }.joined(separator: ",")
        var commands: [Int32: String] = [:]
        for line in Shell.run("/bin/ps", ["ww", "-p", list, "-o", "pid=,command="]).split(separator: "\n") {
            guard let f = fields(line, 2), let pid = Int32(f[0]) else { continue }
            commands[pid] = f[1]
        }

        func process(_ pid: Int32, age: Int) -> CodexWindows.Process {
            CodexWindows.Process(pid: pid, started: ProcessStart.date(of: pid) ?? Date().addingTimeInterval(-Double(age)))
        }
        // The threads the background server holds, to be handed to the windows that show them.
        let servers = codex.filter { Codex.isServer(commands[$0.pid] ?? "") }.map { process($0.pid, age: $0.age) }
        let served = servers.flatMap { server in
            Codex.threads(of: server.pid).compactMap { thread in
                Codex.taken(thread).map { CodexWindows.Served(thread: thread, server: server, taken: $0) }
            }
        }
        // A codex process started by another one is part of that session, not a session of its own.
        let pids = Set(codex.map(\.pid))
        let sessions = codex.filter { !pids.contains($0.ppid) && Codex.isSession(commands[$0.pid] ?? "") }

        var threads: [Int32: [String]] = [:]
        var folders: [Int32: String] = [:]
        for entry in sessions {
            threads[entry.pid] = Codex.threads(of: entry.pid)
            folders[entry.pid] = OpenFiles.folder(of: entry.pid)
        }
        // A window holds no thread itself: the server does.
        let windows = sessions.filter { threads[$0.pid]?.isEmpty ?? true }.map { process($0.pid, age: $0.age) }
        for (pid, shown) in CodexWindows.threads(of: windows, served: served, servers: servers) {
            // In the order it took them up.
            threads[pid] = shown.sorted { (Codex.taken($0) ?? .distantFuture) < (Codex.taken($1) ?? .distantFuture) }
        }

        return sessions.map { entry in
            let mine = threads[entry.pid] ?? []
            let folder = folders[entry.pid] ?? ""
            // The session goes by the newest thread that has a name. Next to the one being talked to,
            // a window keeps short-lived ones Codex makes for itself, and those never get one.
            let known = mine.map { (thread: $0, info: Codex.info($0)) }
            let main = known.last { $0.info.title != nil } ?? known.first
            let info = main?.info
            let project: String
            if let info, info.project != SessionInfo.unknownProject {
                project = info.project
            } else {
                project = folder.isEmpty ? Harness.codex.name : (folder as NSString).lastPathComponent
            }
            let state = status(of: mine)

            var process = Proc(pid: entry.pid, ppid: entry.ppid, age: entry.age, sessionID: main?.thread ?? "no-session",
                               sessionAlive: true, command: commands[entry.pid] ?? "codex", harness: .codex)
            process.cwd = folder
            process.memory = Footprint.bytes(of: entry.pid)
            return RunningSession(
                process: process,
                sessionID: main?.thread,
                project: project,
                title: info?.title,
                status: state.status,
                statusSince: state.since,
                procs: procs.filter { $0.sessionAlive && $0.age >= 60 && $0.harness == .codex && mine.contains($0.sessionID) }
            )
        }
    }

    /// A session is working while any of its threads is, and has waited since the last of them stopped.
    /// Before its first message it has no thread yet, and so no status.
    private static func status(of threads: [String]) -> (status: RunningSession.Status, since: Date?) {
        let states = threads.map(Codex.status)
        if let working = states.first(where: { $0.status == .busy }) { return working }
        let waiting = states.filter { $0.status == .idle }
        guard !waiting.isEmpty else { return (.unknown, nil) }
        // Without a time it cannot be said how long it has waited, and it is never taken for idle.
        guard waiting.allSatisfy({ $0.since != nil }) else { return (.idle, nil) }
        return (.idle, waiting.compactMap(\.since).max())
    }
}
