import Foundation

/// `seshka watch`: what the Mac app does while it sits in the menu bar, as a service with no window.
/// It keeps the list the plugin reads up to date. Only when told to, it also cleans up after a session
/// that has ended, kills what has been left running for too long, and ends sessions that have waited
/// too long.
enum Watch {
    struct Options {
        /// Kill what a session left running when the plugin says the session ended.
        var cleansEnded = false
        /// Kill whatever a closed session left running, once it has been left for this many minutes.
        var leftLimit: Int?
        /// End sessions that have waited for this many minutes.
        var idleLimit: Int?
        var every = 5.0

        init(_ arguments: [String]) {
            var rest = arguments[...]
            /// The number after an option. An option that kills must not be guessed at.
            func minutes(after option: String) -> Int {
                guard let word = rest.popFirst(), let minutes = Int(word), minutes >= 0 else {
                    Watch.refuse("\(option) needs a number of minutes after it")
                }
                return minutes
            }
            while let word = rest.popFirst() {
                switch word {
                case "--clean-ended": cleansEnded = true
                case "--clean-leftovers": leftLimit = minutes(after: word)
                case "--end-idle": idleLimit = minutes(after: word)
                case "--every": every = max(1, Double(rest.popFirst() ?? "") ?? 5)
                default: Watch.refuse("no such option: \(word)")
                }
            }
        }

        var inWords: String {
            (cleansEnded ? " Cleans up when a session ends." : "")
                + (leftLimit.map { " Kills what closed sessions left running\($0 == 0 ? "" : " for more than " + formatLimit($0))." } ?? "")
                + (idleLimit.map { " Ends sessions idle for more than \(formatLimit($0))." } ?? "")
        }
    }

    static func run(_ arguments: [String]) {
        let options = Options(arguments)
        // Printed as it happens, for whoever reads the service's log.
        setvbuf(stdout, nil, _IOLBF, 0)
        print("seshka \(Version.current) is watching, every \(Int(options.every)) s.\(options.inWords)")
        // What open sessions start is remembered from one look to the next, and across restarts.
        CommandWatch.shared.keeps = true
        var left = LeftWatch()
        while true {
            look(options, &left)
            Thread.sleep(forTimeInterval: options.every)
        }
    }

    private static func look(_ options: Options, _ waiting: inout LeftWatch) {
        let procs = Scanner.scan()
        var left = Scanner.group(procs.filter { !$0.sessionAlive })
        // The plugin reads this as a session starts, to tell Claude what is still running in its folder.
        Leftovers.write(left)

        for (session, announced) in Ended.pending() {
            // Two minutes is long enough for whatever the session left to have shown up.
            if !options.cleansEnded || Date().timeIntervalSince(announced) > 120 {
                Ended.settle(session)
                continue
            }
            // Only what has lost its session: one that goes on in the same Claude Code process keeps what it runs.
            let groups = left.filter { $0.sessionID == session }
            let targets = groups.flatMap(\.procs).filter { !Protected.covers($0) }
            guard !targets.isEmpty else { continue }
            let place = groups.first.map { $0.title ?? $0.project } ?? "a session"
            let gone = Act.kill(targets, reason: .sessionEnded, place: place)
            if !gone.isEmpty { print("\(place) ended: killed \(count(gone)) it left running.") }
            let pids = Set(gone.map(\.pid))
            for i in left.indices { left[i].procs.removeAll { pids.contains($0.pid) } }
        }

        if let limit = options.leftLimit {
            for (group, due) in waiting.due(in: left, after: limit) {
                let place = group.title ?? group.project
                let gone = Act.kill(due, reason: .leftAutomatic, detail: limit == 0 ? nil : formatLimit(limit), place: place)
                if !gone.isEmpty { print("\(place) is closed: killed \(count(gone)) it left running.") }
            }
        }

        guard let idleLimit = options.idleLimit else { return }
        // Only the ones that can be brought back: an app's agent that keeps no conversation is the app's to end.
        for session in Scanner.sessions(procs: procs) where session.resumes && (session.idleSeconds() ?? -1) >= idleLimit * 60 {
            let idle = humanAge(session.idleSeconds() ?? 0)
            guard let ended = Act.end(session, among: procs, reason: .idleAutomatic) else { continue }
            print("Ended \(session.name), idle for \(idle)." + (ended.back.map { " Resume it: \($0.command)" } ?? ""))
        }
    }

    private static func count(_ procs: [Proc]) -> String {
        "\(procs.count) process\(procs.count == 1 ? "" : "es")"
    }

    fileprivate static func refuse(_ complaint: String) -> Never {
        FileHandle.standardError.write(Data("seshka watch: \(complaint)\n".utf8))
        exit(2)
    }
}
