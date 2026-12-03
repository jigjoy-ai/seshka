import Foundation

/// seshka on Linux: a command, and a service that runs it on its own (`seshka watch`). There is no
/// menu bar to live in, and much of Linux is reached over ssh, where there is no screen either.
@main
enum Main {
    /// What a person types, and the flag the Mac app and the plugin use for the same thing.
    private static let flags = [
        "list": "--list", "kill": "--kill", "disk": "--disk", "remove": "--remove",
        "leftovers": "--leftovers", "clean": "--clean",
    ]

    static func main() {
        var arguments = Array(CommandLine.arguments.dropFirst())
        guard let first = arguments.first else {
            Report.print()
            return
        }
        switch first {
        case "help", "--help", "-h":
            print(usage)
        case "version", "--version":
            print("seshka \(Version.current)")
        case "status":
            Report.print()
        case "end":
            Report.end(Array(arguments.dropFirst()))
        case "recap":
            Recap.print()
        case "ended":
            Report.printEnded()
        case "protect", "unprotect":
            Report.protect(Array(arguments.dropFirst()), removing: first == "unprotect")
        case "watch":
            Watch.run(Array(arguments.dropFirst()))
        case "service":
            Service.run(Array(arguments.dropFirst()))
        default:
            arguments[0] = flags[first] ?? first
            guard flags.values.contains(arguments[0]) || ["--list-after", "--kill-session"].contains(arguments[0]) else {
                FileHandle.standardError.write(Data("seshka: no such command: \(first)\n\n\(usage)\n".utf8))
                exit(2)
            }
            CLI.run(arguments)
        }
    }

    static let usage = """
        seshka finds what closed Claude Code and Codex sessions left running, and kills it.

          seshka                 what is left running, and the sessions that are open
          seshka clean           kill everything left running, except protected processes
          seshka clean --here    only what was left in this folder (or: --in <folder>)
          seshka kill <pid>      kill one process
          seshka end <pid>       end an open session and what it has running; it can be resumed
          seshka ended           the sessions seshka ended, and the command that brings each back
          seshka recap           what seshka cleaned up in the last week: memory, processes, sessions, disk
          seshka disk            what sessions left on disk: worktrees, scratch files, caches
          seshka remove <id>     remove a worktree or scratch item that `seshka disk` listed
          seshka protect [word]  never kill in bulk a process whose command has this word; alone, lists them
          seshka unprotect <word>
          seshka watch           keep watching, as a service. With:
              --clean-ended        kill what a session leaves running the moment it ends (needs the plugin)
              --clean-leftovers <min>  kill whatever closed sessions left running, once it has been left this long
              --end-idle <min>     end sessions that have waited longer than this
              --every <seconds>    how often to look (5 unless said)
          seshka service install [the same options]   run `seshka watch` in the background, from login on
          seshka service remove | status
          seshka version

        Nothing is killed unless you say so here: the three options of watch are the only way seshka kills
        on its own. https://seshka.dev
        """
}
