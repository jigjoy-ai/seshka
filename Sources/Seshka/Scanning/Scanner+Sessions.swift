import Foundation

extension Scanner {
    /// Every open session of every agent seshka knows, with the background processes from `procs`
    /// that belong to each.
    static func sessions(procs: [Proc]) -> [RunningSession] {
        claudeSessions(procs: procs) + codexSessions(procs: procs)
    }

    /// Every open Claude Code session.
    ///
    /// Claude Code keeps a small record per running process in ~/.claude/sessions/<pid>.json, with the
    /// session's ID and whether it is busy or idle. That file is not a documented interface, so every
    /// field is optional here: without it a session still shows, just without a status.
    private static func claudeSessions(procs: [Proc]) -> [RunningSession] {
        let uid = String(getuid())
        var claude: [(pid: Int32, ppid: Int32, age: Int, terminal: Bool)] = []
        // Every process of the user's, to see what is above each Claude Code process.
        var parent: [Int32: Int32] = [:]
        var paths: [Int32: String] = [:]
        for line in ProcessTable.ps(["-U", uid, "-o", "pid=,ppid=,etime=,tty=,comm="]).split(separator: "\n") {
            guard let f = fields(line, 5), let pid = Int32(f[0]), let ppid = Int32(f[1]) else { continue }
            parent[pid] = ppid
            paths[pid] = f[4]
            guard (f[4] as NSString).lastPathComponent == "claude" else { continue }
            // ps prints ?? for a process with no terminal.
            claude.append((pid, ppid, seconds(fromElapsed: f[2]), !f[3].hasPrefix("?")))
        }
        // A claude process started by another one is part of that session, not a session of its own.
        let pids = Set(claude.map(\.pid))
        claude.removeAll { pids.contains($0.ppid) }
        guard !claude.isEmpty else { return [] }

        let list = claude.map { String($0.pid) }.joined(separator: ",")
        var commands: [Int32: String] = [:]
        for line in ProcessTable.ps(["ww", "-p", list, "-o", "pid=,command="]).split(separator: "\n") {
            guard let f = fields(line, 2), let pid = Int32(f[0]) else { continue }
            commands[pid] = f[1]
        }
        let records = records(of: claude.map(\.pid))
        // Sessions with another agent running somewhere below them: a script that runs `claude -p`, say.
        // It mostly waits for answers, so its processor time would not show that it works.
        // Only runs with a job to do: `codex mcp-server`, a helper, stays for as long as the session does.
        var withAgent = Set<Int32>()
        for pid in jobs(among: paths.filter { ["claude", "codex"].contains(($0.value as NSString).lastPathComponent) }.map(\.key)) {
            var at = pid
            var seen = Set<Int32>()
            while let up = parent[at], up > 1, seen.insert(at).inserted {
                if pids.contains(up) { withAgent.insert(up) }
                at = up
            }
        }

        return claude.map { entry in
            let record = records[entry.pid] ?? [:]
            let sessionID = record["sessionId"] as? String
            let cwd = record["cwd"] as? String ?? ""
            let info = sessionID.map(SessionInfo.lookup)
            let command = commands[entry.pid] ?? "claude"
            let start = Host.Start(command: command)
            // In a terminal it is the person's own, whatever app the terminal is.
            let hostBundle = entry.terminal ? nil : Host.bundle(above: entry.pid, parent: parent, paths: paths)
            let host = hostBundle.map(Host.name(ofBundle:))
            let project: String
            if let info, info.project != SessionInfo.unknownProject {
                project = info.project
            } else if start.headless, let host {
                // An app's agent runs in a throwaway folder and keeps no conversation: the app is its name.
                project = Host.agentName(host)
            } else {
                project = cwd.isEmpty ? "Claude Code" : (cwd as NSString).lastPathComponent
            }

            let status: RunningSession.Status
            switch record["status"] as? String {
            case "busy": status = .busy
            case "idle": status = .idle
            case let other?: status = .other(other)
            case nil: status = .unknown
            }
            let since = milliseconds(record["statusUpdatedAt"]).map { Date(timeIntervalSince1970: $0 / 1000) }

            var process = Proc(pid: entry.pid, ppid: entry.ppid, age: entry.age, sessionID: sessionID ?? "no-session",
                               sessionAlive: true, command: command)
            process.cwd = cwd
            process.memory = Footprint.bytes(of: entry.pid)
            let mine = procs.filter { $0.sessionAlive && $0.harness == .claude && $0.sessionID == sessionID }
            return RunningSession(
                process: process,
                sessionID: sessionID,
                project: project,
                title: info?.title,
                status: status,
                statusSince: since,
                procs: mine.filter { $0.age >= 60 },
                host: host,
                hostBundle: hostBundle,
                headless: start.headless,
                resumes: start.resumes,
                worksInBackground: sessionID.map {
                    BackgroundWork.isGoingOn(session: $0, status: record["status"] as? String, since: since,
                                             procs: mine, hasAgent: withAgent.contains(entry.pid))
                } ?? false
            )
        }
    }

    /// The agents among these that were started to do one thing and exit: `claude -p`, `codex exec`.
    private static func jobs(among pids: [Int32]) -> [Int32] {
        guard !pids.isEmpty else { return [] }
        return ProcessTable.ps(["ww", "-p", pids.map(String.init).joined(separator: ","), "-o", "pid=,command="]).split(separator: "\n").compactMap { line in
            guard let f = fields(line, 2), let pid = Int32(f[0]) else { return nil }
            let words = f[1].split(separator: " ")
            return Host.Start(command: f[1]).headless || words.contains("exec") ? pid : nil
        }
    }

    /// Claude Code's own record of each of these processes, for the ones that have one.
    static func records(of pids: [Int32]) -> [Int32: [String: Any]] {
        guard !pids.isEmpty else { return [:] }
        // Claude Code records each process's start time in UTC and in English, so ask ps for the same.
        var started: [Int32: String] = [:]
        let utc = ["TZ": "UTC", "LC_ALL": "C"]
        let list = pids.map(String.init).joined(separator: ",")
        for line in ProcessTable.ps(["-p", list, "-o", "pid=,lstart="], environment: utc).split(separator: "\n") {
            guard let f = fields(line, 2), let pid = Int32(f[0]) else { continue }
            started[pid] = squeeze(f[1])
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var records: [Int32: [String: Any]] = [:]
        for pid in pids {
            guard let data = FileManager.default.contents(atPath: "\(home)/.claude/sessions/\(pid).json"),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  // PIDs get reused: the record must be about the process that is running now.
                  (json["procStart"] as? String).map({ squeeze($0) == started[pid] }) ?? false || Platform.isRecord(json, of: pid) else { continue }
            records[pid] = json
        }
        return records
    }

    private static func squeeze(_ text: String) -> String {
        text.split(separator: " ").joined(separator: " ")
    }

    private static func milliseconds(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text) }
        return nil
    }
}
