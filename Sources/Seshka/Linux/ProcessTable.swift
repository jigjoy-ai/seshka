import Foundation

/// What is running, read from /proc.
///
/// The rest of seshka was written against `ps` on a Mac, and reads what it prints. So this answers in
/// the same words, column for column, and one reading serves both systems. Nothing else is started
/// for it: a container often has no `ps` at all.
enum ProcessTable {
    /// `ps` with these arguments, as a Mac would print it. Only what seshka asks is understood:
    /// who (-A, -U <user>, -p <pids>), which columns (-o), and the environment after the command (e).
    static func ps(_ arguments: [String], environment: [String: String] = [:]) -> String {
        var everyone = false
        var user: UInt32?
        var listed: [Int32]?
        var columns: [String] = []
        var withEnvironment = false
        var at = 0
        while at < arguments.count {
            let word = arguments[at]
            switch word {
            case "-A": everyone = true
            case "-U": at += 1; user = at < arguments.count ? UInt32(arguments[at]) : nil
            case "-p": at += 1; listed = at < arguments.count ? arguments[at].split(separator: ",").compactMap { Int32($0) } : []
            case "-o": at += 1; columns = at < arguments.count ? arguments[at].split(separator: ",").map { String($0.prefix { $0 != "=" }) } : []
            // "ww", "eww": how wide to print, which is always in full here.
            default: if !word.hasPrefix("-") { withEnvironment = word.contains("e") }
            }
            at += 1
        }
        let pids = listed ?? all()
        let now = Date().timeIntervalSince1970
        var lines: [String] = []
        for pid in pids {
            guard let process = Entry(pid) else { continue }
            if listed == nil, !everyone, let user, process.user != user { continue }
            let cells = columns.map { column -> String in
                switch column {
                case "pid": return String(pid)
                case "ppid": return String(process.parent)
                case "pgid": return String(process.group)
                case "etime": return elapsed(Int(max(0, now - process.started)))
                case "lstart": return started(process.started)
                case "tty": return process.terminal ? "tty" : "??"
                case "comm": return process.name
                case "command":
                    guard withEnvironment, let variables = process.environment, !variables.isEmpty else { return process.command }
                    return process.command + " " + variables
                default: return "-"
                }
            }
            lines.append(cells.joined(separator: " "))
        }
        return lines.joined(separator: "\n")
    }

    /// The folder each of these processes works in.
    static func folders(of pids: [Int32]) -> [Int32: String] {
        var folders: [Int32: String] = [:]
        for pid in pids {
            if let folder = link("/proc/\(pid)/cwd") { folders[pid] = folder }
        }
        return folders
    }

    /// The TCP ports each of these processes listens on: the listening sockets the system lists,
    /// matched to the processes that hold them.
    static func listening(of pids: [Int32]) -> [Int32: [String]] {
        var portOfSocket: [String: String] = [:]
        for table in ["/proc/net/tcp", "/proc/net/tcp6"] {
            guard let sockets = text(table) else { continue }
            for line in sockets.split(separator: "\n").dropFirst() {
                let cells = line.split(separator: " ", omittingEmptySubsequences: true)
                // 0A is a socket that listens.
                guard cells.count > 9, cells[3] == "0A", let colon = cells[1].lastIndex(of: ":"),
                      let port = UInt16(cells[1][cells[1].index(after: colon)...], radix: 16) else { continue }
                portOfSocket[String(cells[9])] = String(port)
            }
        }
        guard !portOfSocket.isEmpty else { return [:] }
        var ports: [Int32: [String]] = [:]
        for pid in pids {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: "/proc/\(pid)/fd")) ?? [] {
                // "socket:[12345]"
                guard let target = link("/proc/\(pid)/fd/\(name)"), target.hasPrefix("socket:["),
                      let port = portOfSocket[String(target.dropFirst(8).dropLast())],
                      !(ports[pid] ?? []).contains(port) else { continue }
                ports[pid, default: []].append(port)
            }
        }
        return ports
    }

    /// Whether a process has ended and only waits for its parent to take note. Where nothing does
    /// (a container with no init), it stays that way, and must not count as still running.
    static func hasEnded(_ pid: Int32) -> Bool {
        guard let stat = text("/proc/\(pid)/stat"), let close = stat.lastIndex(of: ")") else { return false }
        return stat[stat.index(after: close)...].split(separator: " ").first == "Z"
    }

    /// The processes this one started that are still running.
    static func children(of pid: Int32) -> [Int32] {
        all().filter { Entry($0)?.parent == pid }
    }

    // MARK: - Reading /proc

    /// Every process there is.
    static func all() -> [Int32] {
        ((try? FileManager.default.contentsOfDirectory(atPath: "/proc")) ?? []).compactMap { Int32($0) }.sorted()
    }

    /// A file of /proc. Each says it is empty, so it is read to its end and not by its size.
    static func contents(_ path: String) -> Data? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        return try? handle.readToEnd() ?? Data()
    }

    static func text(_ path: String) -> String? {
        contents(path).map { String(decoding: $0, as: UTF8.self) }
    }

    /// Where a link in /proc points. A file that is gone is still named, with " (deleted)" after it.
    static func link(_ path: String) -> String? {
        guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: path), !target.isEmpty else { return nil }
        return target.hasSuffix(" (deleted)") ? String(target.dropLast(10)) : target
    }

    /// When the system started, in seconds since 1970. Processes say when they started counting from then.
    static let boot: Double = {
        let stat = text("/proc/stat") ?? ""
        for line in stat.split(separator: "\n") where line.hasPrefix("btime ") {
            return Double(line.dropFirst(6).trimmingCharacters(in: .whitespaces)) ?? 0
        }
        return 0
    }()

    static let ticksPerSecond: Double = {
        let ticks = sysconf(Int32(_SC_CLK_TCK))
        return ticks > 0 ? Double(ticks) : 100
    }()

    /// `[[dd-]hh:]mm:ss`, as `ps -o etime` prints it.
    private static func elapsed(_ seconds: Int) -> String {
        let days = seconds / 86400, hours = seconds % 86400 / 3600, minutes = seconds % 3600 / 60, rest = seconds % 60
        let clock = String(format: "%02d:%02d", minutes, rest)
        if days > 0 { return String(format: "%d-%02d:", days, hours) + clock }
        return hours > 0 ? String(format: "%02d:", hours) + clock : clock
    }

    /// "Mon Nov 30 19:59:23 2026", in UTC and in English: what `ps -o lstart` prints when asked that way,
    /// and what Claude Code writes down about each of its processes.
    private static func started(_ time: Double) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "UTC")
        format.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return format.string(from: Date(timeIntervalSince1970: time.rounded(.down)))
    }
}

extension ProcessTable {
    /// One process, as /proc describes it.
    struct Entry {
        let parent: Int32
        let group: Int32
        /// Clock ticks from the system's start to this process's, as the system counts them.
        let ticks: String
        let user: UInt32
        let terminal: Bool
        /// Seconds since 1970.
        let started: Double
        /// What it was started as: the first word of its command line, or the short name the system
        /// keeps for it. Claude Code started through Node is named `claude` here as it is on a Mac.
        let name: String
        let command: String
        /// Its environment as `ps e` prints it, with spaces between the variables, or nil when the
        /// system will not show it.
        let environment: String?

        init?(_ pid: Int32) {
            // "<pid> (<name>) <state> <parent> <group> <session> <terminal> ..." The name may hold
            // spaces and brackets itself, so the rest is read from its last bracket on.
            guard let stat = ProcessTable.text("/proc/\(pid)/stat"),
                  let open = stat.firstIndex(of: "("), let close = stat.lastIndex(of: ")") else { return nil }
            let short = String(stat[stat.index(after: open)..<close])
            let rest = stat[stat.index(after: close)...].split(separator: " ")
            // Z: it has ended, and only waits for its parent to take note. Nothing of it is left to list.
            guard rest.count > 19, rest[0] != "Z", let parent = Int32(rest[1]), let group = Int32(rest[2]) else { return nil }
            self.parent = parent
            self.group = group
            ticks = String(rest[19])
            terminal = (Int(rest[4]) ?? 0) != 0
            // The 22nd field of the whole line: clock ticks from the system's start to the process's.
            started = ProcessTable.boot + (Double(rest[19]) ?? 0) / ProcessTable.ticksPerSecond
            let about = try? FileManager.default.attributesOfItem(atPath: "/proc/\(pid)")
            user = (about?[.ownerAccountID] as? NSNumber)?.uint32Value ?? UInt32.max

            var words = Entry.words(of: "/proc/\(pid)/cmdline") ?? []
            // A program for another kind of processor runs inside an emulator, which puts itself and the
            // program's path before the command: "qemu-x86_64 /usr/bin/node node server.js".
            if words.count > 2, ((words[0] as NSString).lastPathComponent).hasPrefix("qemu-") { words.removeFirst(2) }
            // A process of the system itself has no command line. `ps` shows its name in brackets.
            command = words.isEmpty ? "[\(short)]" : words.joined(separator: " ")
            let first = words.first.flatMap { $0.isEmpty ? nil : $0 } ?? short
            let program = (first as NSString).lastPathComponent
            if ["node", "bun"].contains(program), command.contains("@anthropic-ai/claude-code") {
                name = "claude"
            } else {
                // Only the name, never a path with spaces in it: the column is read up to the first space.
                name = first.contains(" ") ? program.replacingOccurrences(of: " ", with: "_") : first
            }
            environment = Entry.words(of: "/proc/\(pid)/environ")?.joined(separator: " ")
        }

        /// A file of /proc whose words are separated by zero bytes. Nil when it may not be read.
        private static func words(of path: String) -> [String]? {
            guard let data = ProcessTable.contents(path) else { return nil }
            // A line break inside a word would end the line it is printed on. `ps` writes it this way.
            return data.split(separator: 0).map { String(decoding: $0, as: UTF8.self).replacingOccurrences(of: "\n", with: "\\012") }
        }
    }
}

/// On a Mac this says when a process starts another one. Linux tells that only to root, so here it
/// says nothing, and what a session started is found by reading environments, which Linux shows.
final class ForkWatch {
    init(pid: Int32, queue: DispatchQueue, started: @escaping () -> Void) {}
    func start() {}
    func stop() {}
}
