import Foundation

enum Footprint {
    /// The memory a process holds, in bytes, or 0 if it cannot be read: its own pages plus its share
    /// of the ones it has in common with others, and what of it was swapped out.
    static func bytes(of pid: Int32) -> UInt64 {
        if let rollup = ProcessTable.text("/proc/\(pid)/smaps_rollup") {
            let held = kilobytes("Pss:", in: rollup) + kilobytes("SwapPss:", in: rollup)
            if held > 0 { return held * 1024 }
        }
        return kilobytes("VmRSS:", in: ProcessTable.text("/proc/\(pid)/status") ?? "") * 1024
    }

    /// "Pss:               1234 kB"
    private static func kilobytes(_ name: String, in text: String) -> UInt64 {
        for line in text.split(separator: "\n") where line.hasPrefix(name) {
            return line.dropFirst(name.count).split(separator: " ").first.flatMap { UInt64($0) } ?? 0
        }
        return 0
    }
}

enum ProcessorTime {
    /// Processor time a process has used, in seconds, with that of the children it has seen end.
    static func seconds(of pid: Int32) -> Double {
        guard let stat = ProcessTable.text("/proc/\(pid)/stat"), let close = stat.lastIndex(of: ")") else { return 0 }
        // From the state on: the 14th to the 17th field of the whole line.
        let rest = stat[stat.index(after: close)...].split(separator: " ")
        guard rest.count > 14 else { return 0 }
        return rest[11...14].reduce(0) { $0 + (Double($1) ?? 0) } / ProcessTable.ticksPerSecond
    }
}

/// What a process has open: the links in /proc/<pid>/fd.
enum OpenFiles {
    /// The paths of the files a process holds open.
    static func paths(of pid: Int32) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: "/proc/\(pid)/fd")) ?? []).compactMap { name in
            ProcessTable.link("/proc/\(pid)/fd/\(name)").flatMap { $0.hasPrefix("/") ? $0 : nil }
        }
    }

    /// The file behind one descriptor of a process (1 is its output), or nil when it is not a file.
    static func path(of pid: Int32, descriptor: Int32) -> String? {
        ProcessTable.link("/proc/\(pid)/fd/\(descriptor)").flatMap { $0.hasPrefix("/") ? $0 : nil }
    }

    /// The folder a process works in, or "" when it cannot be read.
    static func folder(of pid: Int32) -> String {
        ProcessTable.link("/proc/\(pid)/cwd") ?? ""
    }
}

enum ProcessStart {
    /// When a process started, as closely as the system says: to a hundredth of a second.
    static func date(of pid: Int32) -> Date? {
        ProcessTable.Entry(pid).map { Date(timeIntervalSince1970: $0.started) }
    }
}
