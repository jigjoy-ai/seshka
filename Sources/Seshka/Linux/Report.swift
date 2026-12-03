import Foundation

/// What `seshka` prints when asked how things stand: the list the Mac app shows in its menu, in words.
enum Report {
    static func print() {
        let procs = Scanner.scan()
        let left = Scanner.group(procs.filter { !$0.sessionAlive })
        let sessions = Scanner.sessions(procs: procs)

        if left.isEmpty {
            Swift.print("Nothing is left running by closed sessions.")
        } else {
            let count = left.reduce(0) { $0 + $1.procs.count }
            let memory = left.reduce(UInt64(0)) { $0 + $1.memory }
            Swift.print("Left running by closed sessions: \(count) process\(count == 1 ? "" : "es"), \(formatBytes(memory))")
            for group in left {
                let place = group.worktree.map { ", worktree \($0.label)" } ?? ""
                Swift.print("  \(group.title ?? group.project)  (\(group.harness.name)\(group.title == nil ? "" : ", " + group.project)\(place))")
                for proc in group.procs {
                    let ports = proc.ports.map { ":" + $0 }.joined(separator: " ")
                    let marks = [ports, formatBytes(proc.memory), humanAge(proc.age), Protected.covers(proc) ? "protected" : ""]
                        .filter { !$0.isEmpty }.joined(separator: "  ")
                    Swift.print("    \(pad(String(proc.pid), 7))  \(pad(String(proc.shortCommand.prefix(56)), 56))  \(marks)")
                }
            }
            Swift.print("  Kill them: seshka clean      One of them: seshka kill <pid>")
        }

        guard !sessions.isEmpty else { return }
        Swift.print("")
        Swift.print("Open sessions: \(sessions.count)")
        for session in sessions {
            let state: String
            switch session.status {
            case .busy: state = "working"
            case .idle: state = "idle \(session.idleSeconds().map(humanAge) ?? "")"
            case .other(let name): state = name
            case .unknown: state = "-"
            }
            let running = session.procs.isEmpty ? "" : "  \(session.procs.count) in background"
            Swift.print("    \(pad(String(session.process.pid), 7))  \(pad(session.harness.name, 11))  \(pad(state, 10))  open \(pad(humanAge(session.process.age), 4))  \(pad(formatBytes(session.memory), 7))  \(session.name)\(running)")
        }
        Swift.print("  End one: seshka end <pid>      Its conversation is kept, and `seshka ended` says how to resume it.")
    }

    /// The sessions seshka ended in the last days, each with the command that brings it back.
    static func printEnded() {
        let ended = Resumable.load()
        guard !ended.isEmpty else {
            Swift.print("seshka has ended no session lately.")
            return
        }
        for session in ended {
            Swift.print("\(session.title)  (\(session.agent.name), ended \(humanAge(max(0, Int(Date().timeIntervalSince(session.ended))))) ago)")
            Swift.print("    \(session.command)")
        }
    }

    /// `seshka end <pid>`: ends an open session and says how to bring it back.
    static func end(_ arguments: [String]) {
        let procs = Scanner.scan()
        guard arguments.count == 1, let pid = Int32(arguments[0]),
              let session = Scanner.sessions(procs: procs).first(where: { $0.process.pid == pid }) else {
            Swift.print("Not an open session: \(arguments.joined(separator: " ")). `seshka` lists them, each with its PID.")
            exit(1)
        }
        guard let ended = Act.end(session, among: procs, reason: .ended) else {
            Swift.print("\(session.name) (\(pid)) is still running.")
            exit(1)
        }
        Swift.print("Ended \(session.name), \(formatBytes(ended.freed)) of memory back.")
        if let back = ended.back { Swift.print("Resume it: \(back.command)") }
    }

    /// Adds words to the list of protected commands or takes them off it, and prints the list.
    static func protect(_ words: [String], removing: Bool = false) {
        var list = Platform.saved.stringArray(forKey: Protected.key) ?? ["limactl"]
        if removing {
            list.removeAll { words.contains($0) }
        } else {
            for word in words where !word.isEmpty && !list.contains(word) { list.append(word) }
        }
        if !words.isEmpty { Platform.saved.set(list, forKey: Protected.key) }
        Swift.print(list.isEmpty ? "No process is protected." : "Never killed in bulk: a process whose command has " + list.map { "\"\($0)\"" }.joined(separator: ", "))
    }

    private static func pad(_ text: String, _ width: Int) -> String {
        text.count >= width ? text : text + String(repeating: " ", count: width - text.count)
    }
}
