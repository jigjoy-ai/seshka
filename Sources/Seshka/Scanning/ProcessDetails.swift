import Foundation

/// Where a process sends its output.
enum Output {
    /// ".../claude-<user>/<project>/<session>/tasks/<command>.output"
    private static let pattern = #//claude-\d+/[^/]+/([0-9a-fA-F]{8}-[0-9a-fA-F-]{27})/tasks/[^/]+$/#

    /// The session whose command output this process still writes, or nil.
    static func session(of pid: Int32) -> String? {
        for descriptor in [Int32(1), 2] {
            var info = vnode_fdinfowithpath()
            let size = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
            guard proc_pidfdinfo(pid, descriptor, PROC_PIDFDVNODEPATHINFO, &info, size) == size else { continue }
            let path = withUnsafeBytes(of: &info.pvip.vip_path) { raw in
                String(cString: raw.bindMemory(to: CChar.self).baseAddress!)
            }
            if let match = path.firstMatch(of: pattern) { return String(match.1) }
        }
        return nil
    }
}

enum Footprint {
    /// Physical memory footprint of a process in bytes, or 0 if it cannot be read.
    /// Unlike the RSS column of `ps`, this counts compressed and VM-backed memory,
    /// which is most of what an emulator or a virtual machine uses.
    static func bytes(of pid: Int32) -> UInt64 {
        var info = rusage_info_v4()
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        return status == 0 ? info.ri_phys_footprint : 0
    }
}

/// What a process has open, asked of the system directly: no other program is started for it.
enum OpenFiles {
    /// The paths of the files a process holds open.
    static func paths(of pid: Int32) -> [String] {
        let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard size > 0 else { return [] }
        let stride = MemoryLayout<proc_fdinfo>.stride
        // Room for a few more: files may be opened between the two calls.
        var list = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / stride + 16)
        let filled = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &list, Int32(list.count * stride))
        guard filled > 0 else { return [] }
        var paths: [String] = []
        for entry in list.prefix(Int(filled) / stride) where entry.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) {
            var info = vnode_fdinfowithpath()
            let wanted = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
            guard proc_pidfdinfo(pid, entry.proc_fd, PROC_PIDFDVNODEPATHINFO, &info, wanted) == wanted else { continue }
            let path = withUnsafeBytes(of: &info.pvip.vip_path) { raw in
                String(cString: raw.bindMemory(to: CChar.self).baseAddress!)
            }
            if !path.isEmpty { paths.append(path) }
        }
        return paths
    }

    /// The folder a process works in, or "" when it cannot be read.
    static func folder(of pid: Int32) -> String {
        var info = proc_vnodepathinfo()
        let wanted = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, wanted) == wanted else { return "" }
        return withUnsafeBytes(of: &info.pvi_cdir.vip_path) { raw in
            String(cString: raw.bindMemory(to: CChar.self).baseAddress!)
        }
    }
}

enum ProcessStart {
    /// When a process started, to the microsecond. `ps` only says it to the second.
    static func date(of pid: Int32) -> Date? {
        var info = proc_bsdinfo()
        let wanted = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, wanted) == wanted else { return nil }
        return Date(timeIntervalSince1970: Double(info.pbi_start_tvsec) + Double(info.pbi_start_tvusec) / 1_000_000)
    }
}
