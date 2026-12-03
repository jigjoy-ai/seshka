import Foundation

/// `seshka watch`: what the Mac app does while it sits in the menu bar, as a service with no window.
/// It keeps the list the plugin reads up to date and, only when told to, cleans up after a session
/// that has ended and ends the ones that have waited too long.
enum Watch {
    static func run(_ arguments: [String]) {
        var cleansEnded = false
        var idleLimit: Int?
        var every = 5.0
        var at = 0
        while at < arguments.count {
            switch arguments[at] {
            case "--clean-ended": cleansEnded = true
            case "--end-idle": at += 1; idleLimit = at < arguments.count ? Int(arguments[at]) : nil
            case "--every": at += 1; every = at < arguments.count ? max(1, Double(arguments[at]) ?? 5) : 5
            default:
                FileHandle.standardError.write(Data("seshka watch: no such option: \(arguments[at])\n".utf8))
                exit(2)
            }
            at += 1
        }
        // Printed as it happens, for whoever reads the service's log.
        setvbuf(stdout, nil, _IOLBF, 0)
        print("seshka \(Version.current) is watching, every \(Int(every)) s."
            + (cleansEnded ? " Cleans up when a session ends." : "")
            + (idleLimit.map { " Ends sessions idle for more than \(formatLimit($0))." } ?? ""))
        // What open sessions start is remembered from one look to the next, and across restarts.
        CommandWatch.shared.keeps = true
        while true {
            look(cleansEnded: cleansEnded, idleLimit: idleLimit)
            Thread.sleep(forTimeInterval: every)
        }
    }

    private static func look(cleansEnded: Bool, idleLimit: Int?) {
        let procs = Scanner.scan()
        let left = Scanner.group(procs.filter { !$0.sessionAlive })
        // The plugin reads this as a session starts, to tell Claude what is still running in its folder.
        Leftovers.write(left)

        for (session, announced) in Ended.pending() {
            // Two minutes is long enough for whatever the session left to have shown up.
            if !cleansEnded || Date().timeIntervalSince(announced) > 120 {
                Ended.settle(session)
                continue
            }
            // Only what has lost its session: one that goes on in the same Claude Code process keeps what it runs.
            let groups = left.filter { $0.sessionID == session }
            let targets = groups.flatMap(\.procs).filter { !Protected.covers($0) }
            guard !targets.isEmpty else { continue }
            let place = groups.first.map { $0.title ?? $0.project } ?? "a session"
            let gone = Act.kill(targets, reason: .sessionEnded, place: place)
            if !gone.isEmpty { print("\(place) ended: killed \(gone.count) process\(gone.count == 1 ? "" : "es") it left running.") }
        }

        guard let idleLimit else { return }
        // Only the ones that can be brought back: an app's agent that keeps no conversation is the app's to end.
        for session in Scanner.sessions(procs: procs) where session.resumes && (session.idleSeconds() ?? -1) >= idleLimit * 60 {
            let idle = humanAge(session.idleSeconds() ?? 0)
            guard let ended = Act.end(session, among: procs, reason: .idleAutomatic) else { continue }
            print("Ended \(session.name), idle for \(idle)." + (ended.back.map { " Resume it: \($0.command)" } ?? ""))
        }
    }
}
