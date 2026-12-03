import Foundation

/// What is running, asked of the Mac's own tools. On Linux the same questions are answered from /proc
/// (Linux/ProcessTable.swift), in the same words, so that one reading of the answers serves both.
enum ProcessTable {
    /// `ps` with these arguments, as it prints.
    static func ps(_ arguments: [String], environment: [String: String] = [:]) -> String {
        Shell.run("/bin/ps", arguments, environment: environment)
    }

    /// The folder each of these processes works in.
    static func folders(of pids: [Int32]) -> [Int32: String] {
        guard !pids.isEmpty else { return [:] }
        var folders: [Int32: String] = [:]
        var current: Int32?
        let list = pids.map(String.init).joined(separator: ",")
        for line in Shell.run("/usr/sbin/lsof", ["-a", "-d", "cwd", "-p", list, "-Fpn"]).split(separator: "\n") {
            if line.hasPrefix("p") {
                current = Int32(line.dropFirst())
            } else if line.hasPrefix("n"), let current {
                folders[current] = String(line.dropFirst())
            }
        }
        return folders
    }

    /// The TCP ports each of these processes listens on.
    static func listening(of pids: [Int32]) -> [Int32: [String]] {
        guard !pids.isEmpty else { return [:] }
        var ports: [Int32: [String]] = [:]
        var current: Int32?
        let list = pids.map(String.init).joined(separator: ",")
        for line in Shell.run("/usr/sbin/lsof", ["-nP", "-iTCP", "-sTCP:LISTEN", "-a", "-p", list, "-Fpn"]).split(separator: "\n") {
            if line.hasPrefix("p") {
                current = Int32(line.dropFirst())
            } else if line.hasPrefix("n"), let current, let port = line.split(separator: ":").last.map(String.init),
                      !(ports[current] ?? []).contains(port) {
                ports[current, default: []].append(port)
            }
        }
        return ports
    }

    /// The processes this one started that are still running.
    /// Whether a process has ended and only waits for its parent to take note. A Mac clears those away itself.
    static func hasEnded(_ pid: Int32) -> Bool { false }

    static func children(of pid: Int32) -> [Int32] {
        var children = [pid_t](repeating: 0, count: 1024)
        _ = proc_listchildpids(pid, &children, Int32(MemoryLayout<pid_t>.size * children.count))
        return children.filter { $0 > 0 }
    }
}

/// Says when a process starts another one.
final class ForkWatch {
    private let source: DispatchSourceProcess

    init(pid: Int32, queue: DispatchQueue, started: @escaping () -> Void) {
        source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .fork, queue: queue)
        source.setEventHandler(handler: started)
    }

    func start() { source.resume() }
    func stop() { source.cancel() }
}
