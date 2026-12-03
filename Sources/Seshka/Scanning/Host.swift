import Foundation

/// An agent that somebody else runs. An app can start `claude` or `codex` for itself, with nobody
/// typing into it: JigJoy does for its agents and its tabs, an editor does for its side panel. Such a
/// run is not a session in a terminal, and treating it as one gives it a wrong name and a way back
/// that does not exist.
enum Host {
    /// The app above this process, as its bundle ("/Applications/JigJoy.app"), or nil when no app is.
    /// `parent` and `paths` cover the user's own processes, which is as far as this needs to look.
    static func bundle(above pid: Int32, parent: [Int32: Int32], paths: [Int32: String]) -> String? {
        var at = pid
        var seen = Set<Int32>()
        while let up = parent[at], up > 1, seen.insert(at).inserted {
            if let path = paths[up], let bundle = bundle(ofExecutable: path) { return bundle }
            at = up
        }
        return nil
    }

    /// "/Applications/JigJoy.app" for /Applications/JigJoy.app/Contents/MacOS/JigJoy, and for its
    /// helpers too: the app is the outermost bundle on the path.
    static func bundle(ofExecutable path: String) -> String? {
        guard let marker = path.range(of: ".app/Contents/") else { return nil }
        let bundle = String(path[..<marker.lowerBound]) + ".app"
        return name(ofBundle: bundle).isEmpty ? nil : bundle
    }

    /// "JigJoy" for /Applications/JigJoy.app.
    static func name(ofBundle bundle: String) -> String {
        ((bundle as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    /// What a session without a conversation of its own is called.
    static func agentName(_ host: String) -> String { "\(host) agent" }

    /// What a conversation inside an app is called until it has a title.
    static func conversationName(_ host: String, _ harness: Harness = .claude) -> String { "\(harness.name) in \(host)" }

    /// How `claude` was started, read from its command line.
    struct Start {
        /// Started to do one job and exit, or to be driven by another program.
        let headless: Bool
        /// False with --no-session-persistence: nothing is kept that `claude --resume` could open.
        let resumes: Bool

        init(command: String) {
            let words = Set(command.split(separator: " ").map(String.init))
            headless = !words.isDisjoint(with: ["-p", "--print", "--output-format", "--input-format"])
            resumes = !words.contains("--no-session-persistence")
        }
    }
}
