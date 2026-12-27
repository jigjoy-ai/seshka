import Foundation

/// A process that was started by a session of a coding agent.
struct Proc: Identifiable, Hashable {
    let pid: Int32
    let ppid: Int32
    /// Seconds since the process started.
    let age: Int
    let sessionID: String
    /// True while the agent's process that started it is still running.
    let sessionAlive: Bool
    /// Full command line, without the environment.
    let command: String
    /// The agent whose session started it.
    var harness: Harness = .claude
    var cwd: String = ""
    var ports: [String] = []
    /// Real memory use in bytes, the same number Activity Monitor shows as "Memory".
    var memory: UInt64 = 0

    /// Path of the executable. Unlike the command line it is unambiguous when the path has spaces.
    var path: String = ""
    /// Helper processes of the same app, folded into this row. Their memory and ports are counted here.
    var helpers: [Helper] = []
    /// The process group. Claude Code starts every command in a group of its own, and whatever that
    /// command starts stays in it, even after losing its parent.
    var group: Int32 = 0
    /// For the shell Claude Code wraps a command in: the command itself, shown instead of the wrapping.
    var wrapped: String?
    /// The git worktree the process runs in, when that is not the repository's main folder.
    var worktree: Worktree?

    struct Helper: Hashable {
        let pid: Int32
        let command: String
    }

    var id: Int32 { pid }

    /// The arguments, when the command line starts with the executable's path.
    private var arguments: Substring? {
        guard !path.isEmpty, command.hasPrefix(path) else { return nil }
        let rest = command.dropFirst(path.count)
        return rest.isEmpty || rest.hasPrefix(" ") ? rest : nil
    }

    var executable: String {
        let first = arguments != nil ? path : command.split(separator: " ", maxSplits: 1).first.map(String.init) ?? command
        let name = (first as NSString).lastPathComponent
        return name == "Python" ? "python" : name
    }

    var shortCommand: String {
        if let wrapped { return wrapped }
        let text: String
        if let arguments {
            text = executable + arguments
        } else {
            let parts = command.split(separator: " ", maxSplits: 1).map(String.init)
            text = parts.count > 1 ? executable + " " + parts[1] : executable
        }
        // ps prints newlines inside arguments as the octal escape \012
        return text.replacingOccurrences(of: "\\012", with: " ")
    }

    /// The Claude Code plugin this process runs from, when it runs from one: as a rule an MCP server
    /// that the session started for itself, not something it was asked to run.
    var plugin: String? {
        guard let folder = command.range(of: "/.claude/plugins/") else { return nil }
        // ~/.claude/plugins/cache/<marketplace>/<plugin>/<version>/...
        let parts = command[folder.upperBound...].split(separator: " ", maxSplits: 1).first?.split(separator: "/") ?? []
        return parts.count >= 3 && parts[0] == "cache" ? String(parts[2]) : "plugin"
    }

    /// The app bundle this process is the main executable of, e.g. "/Applications/Google Chrome.app/".
    var bundleRoot: String? {
        guard let marker = path.range(of: ".app/Contents/MacOS/") else { return nil }
        return String(path[..<marker.lowerBound]) + ".app/"
    }
}

/// What one session has running in one place: a card in the list. A session that worked in several
/// git worktrees gets a group for each, so it is plain which task left what behind.
struct SessionGroup: Identifiable {
    let id: String
    let sessionID: String
    let harness: Harness
    let project: String
    let title: String?
    let worktree: Worktree?
    var procs: [Proc]

    var shortID: String { String(sessionID.prefix(8)) }
    var memory: UInt64 { procs.reduce(0) { $0 + $1.memory } }
    var oldest: Int { procs.map(\.age).max() ?? 0 }
}

/// A session that is still open: the agent's own process and what it has running.
struct RunningSession: Identifiable {
    enum Status: Equatable {
        case busy
        case idle
        /// A status this version of seshka does not know.
        case other(String)
        /// The agent left no record of what this process is doing.
        case unknown
    }

    /// The agent's process itself: `claude` or `codex`.
    let process: Proc
    let sessionID: String?
    let project: String
    let title: String?
    let status: Status
    /// When the session entered its current status.
    let statusSince: Date?
    /// Its background processes, older than a minute.
    var procs: [Proc]
    /// The app that runs it for itself (JigJoy, an editor), when it was not started in a terminal.
    var host: String?
    /// That app's bundle, to open it with.
    var hostBundle: String?
    /// Started to do one job and exit, or driven by another program: nobody types into it.
    var headless = false
    /// False when it keeps no conversation: once ended, there is nothing to bring back.
    var resumes = true
    /// Its turn is over, and a command or a subagent of its is still at work.
    var worksInBackground = false

    var isWorking: Bool { status == .busy || worksInBackground }

    /// What it is doing, in words.
    var state: String {
        if worksInBackground { return "working in the background" }
        switch status {
        case .busy: return "working"
        case .idle: return idleSeconds().map { "idle \(humanAge($0))" } ?? "idle"
        // Claude Code's word for a session that has only a command running.
        case .other("shell"): return "idle, a command is running"
        case .other(let name): return name
        case .unknown: return "status unknown"
        }
    }

    var id: Int32 { process.pid }
    var harness: Harness { process.harness }
    var memory: UInt64 { process.memory + procs.reduce(0) { $0 + $1.memory } }

    /// What it goes by: its conversation's title or, until it has one, what it is. A conversation
    /// inside an app is named after the app, since its folder alone ("~") says little.
    var name: String {
        if let title { return title }
        if let host, headless, resumes { return Host.conversationName(host, harness) }
        return project
    }

    /// Who runs it, when that is not a person at a terminal and the name does not say so already.
    var origin: String? {
        guard headless else { return nil }
        guard let host else { return "headless run" }
        guard name != Host.conversationName(host, harness), name != Host.agentName(host) else { return nil }
        // A conversation lives in the app; a run without one is only started by it.
        return resumes ? "in \(host)" : "run by \(host)"
    }

    /// How long the session has been waiting for input, or nil while it or something it started is working.
    func idleSeconds(now: Date = Date()) -> Int? {
        guard status == .idle, !worksInBackground, let since = statusSince else { return nil }
        return max(0, Int(now.timeIntervalSince(since)))
    }
}
