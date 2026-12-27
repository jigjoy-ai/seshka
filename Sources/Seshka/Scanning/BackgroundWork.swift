import Foundation

/// Whether a session whose turn is over still has work going on.
///
/// Claude Code calls a session "busy" while Claude answers or a subagent works, and "shell" when it only
/// waits for a command it left running in the background. That command can be a test suite, or a server
/// that will run until someone stops it. The first should keep the Mac awake, the second should not:
///
///   - a command that uses the processor, runs another agent, or belongs to a subagent is work;
///   - a command that listens on a port and does little is a server;
///   - a quiet one without a port may be waiting for the network. It gets an hour, no more.
///
/// Nothing counts forever: a command stuck in a loop would keep a closed Mac running until its battery is low.
enum BackgroundWork {
    static let longest: TimeInterval = 8 * 3600
    static let longestQuiet: TimeInterval = 3600
    /// A tenth of one processor core. Idle servers and watchers measure well under it, a build well over.
    static let share = 0.1
    /// Work pauses for a moment now and then. It still counts this long after it was last seen.
    static let pause: TimeInterval = 120

    struct Signs {
        /// Claude Code says a command is running in the background.
        var hasCommand = false
        /// Every command found listens on a port.
        var onlyServers = false
        var usesProcessor = false
        /// Another Claude Code or Codex runs inside the session.
        var hasAgent = false
        var hasSubagent = false
    }

    /// `waited` is the time since the session's own last turn.
    static func isWork(_ signs: Signs, waited: TimeInterval) -> Bool {
        if signs.usesProcessor || signs.hasAgent || signs.hasSubagent { return waited < longest }
        return signs.hasCommand && !signs.onlyServers && waited < longestQuiet
    }

    /// Looks at a session that is not busy. `procs` is everything the session started.
    static func isGoingOn(session: String, status: String?, since: Date?, procs: [Proc], hasAgent: Bool, now: Date = Date()) -> Bool {
        guard status == "shell" || status == "idle" else { return false }
        // Claude Code runs each command in a process group of its own, led by a shell. The rest is the
        // session's own helpers, its MCP servers, which say nothing about work.
        let groups = Set(procs.filter(isCommand).map(\.group))
        let commands = procs.filter { groups.contains($0.group) }
        let serving = Set(commands.filter { !$0.ports.isEmpty }.map(\.group))
        var signs = Signs()
        signs.hasCommand = status == "shell"
        signs.onlyServers = !groups.isEmpty && serving == groups
        signs.usesProcessor = usesProcessor(session, pids: commands.flatMap { [$0.pid] + $0.helpers.map(\.pid) }, now: now)
        signs.hasAgent = hasAgent
        signs.hasSubagent = Subagents.areWorking(in: session, now: now)
        return isWork(signs, waited: since.map { now.timeIntervalSince($0) } ?? 0)
    }

    private static func isCommand(_ proc: Proc) -> Bool {
        proc.wrapped != nil || proc.helpers.contains { $0.command.contains("sh -c ") && $0.command.contains(" eval '") }
    }

    // MARK: - Processor time

    private struct Sample {
        var at: Date
        var used: Double
        var lastActive: Date?
    }

    private static var samples: [String: Sample] = [:]
    private static let lock = NSLock()

    /// Compares with the look before. The first look at a session has nothing to compare with.
    private static func usesProcessor(_ session: String, pids: [Int32], now: Date) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !pids.isEmpty else {
            samples[session] = nil
            return false
        }
        let used = pids.reduce(0) { $0 + ProcessorTime.seconds(of: $1) }
        guard var sample = samples[session] else {
            samples[session] = Sample(at: now, used: used)
            return false
        }
        let passed = now.timeIntervalSince(sample.at)
        // Two looks right after each other say little.
        if passed >= 5 {
            if (used - sample.used) / passed >= share { sample.lastActive = now }
            sample.at = now
            sample.used = used
            samples[session] = sample
        }
        return sample.lastActive.map { now.timeIntervalSince($0) < pause } ?? false
    }
}
