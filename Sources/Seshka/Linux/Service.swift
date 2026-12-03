import Foundation

/// `seshka service`: keeps `seshka watch` running in the background, as a service of the user's own
/// that systemd starts at login. No root is asked for, and nothing is put outside the home folder.
enum Service {
    private static let name = "seshka.service"

    private static var file: URL {
        let named = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"].flatMap { $0.hasPrefix("/") ? $0 : nil }
        let base = named.map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
        return base.appendingPathComponent("systemd/user/\(name)")
    }

    static func run(_ arguments: [String]) {
        switch arguments.first {
        case "install": install(options: Array(arguments.dropFirst()))
        case "remove":
            _ = systemctl(["disable", "--now", name])
            try? FileManager.default.removeItem(at: file)
            _ = systemctl(["daemon-reload"])
            print("The seshka service is removed.")
        case "status", nil:
            let state = systemctl(["is-active", name]).trimmingCharacters(in: .whitespacesAndNewlines)
            print(FileManager.default.fileExists(atPath: file.path)
                ? "The seshka service is \(state.isEmpty ? "not known to systemd" : state). Its log: journalctl --user -u seshka"
                : "The seshka service is not installed. Install it: seshka service install [--clean-ended] [--end-idle <minutes>]")
        default:
            FileHandle.standardError.write(Data("seshka service: install, remove or status\n".utf8))
            exit(2)
        }
    }

    /// Writes the service with these options of `seshka watch`, and starts it.
    private static func install(options: [String]) {
        // Where this program is now, so that the service runs the copy that was asked.
        let program = FileManager.default.destinationOfSymbolicLinkOrSelf("/proc/self/exe")
        let command = ([program, "watch"] + options).map { $0.contains(" ") ? "\"\($0)\"" : $0 }.joined(separator: " ")
        let unit = """
            [Unit]
            Description=seshka: finds what closed Claude Code and Codex sessions left running

            [Service]
            ExecStart=\(command)
            Restart=on-failure

            [Install]
            WantedBy=default.target

            """
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try unit.write(to: file, atomically: true, encoding: .utf8)
        } catch {
            FileHandle.standardError.write(Data("seshka service: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
        _ = systemctl(["daemon-reload"])
        let complaint = systemctl(["enable", "--now", name], complaints: true)
        let state = systemctl(["is-active", name]).trimmingCharacters(in: .whitespacesAndNewlines)
        if state == "active" {
            print("The seshka service is running: \(command)")
            print("Its log: journalctl --user -u seshka      Remove it: seshka service remove")
        } else {
            // No systemd for the user: a container, or WSL without it.
            print("The service is written to \(file.path), but systemd did not start it\(complaint.isEmpty ? "" : ": \(complaint)").")
            print("Without systemd, run it yourself: nohup \(command) >/dev/null 2>&1 &")
        }
    }

    /// What `systemctl --user` printed, or what it complained about when that is asked for.
    private static func systemctl(_ arguments: [String], complaints: Bool = false) -> String {
        let all = ["systemctl", "--user"] + arguments
        return complaints ? (Shell.failure("/usr/bin/env", all) ?? "") : Shell.run("/usr/bin/env", all)
    }
}

private extension FileManager {
    func destinationOfSymbolicLinkOrSelf(_ path: String) -> String {
        (try? destinationOfSymbolicLink(atPath: path)) ?? CommandLine.arguments[0]
    }
}
