import Foundation

enum Git {
    /// Where git is, or nil when it is not installed.
    static let path: String? = {
        let named = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map { String($0) + "/git" }
        return (named + ["/usr/bin/git", "/usr/local/bin/git", "/bin/git"]).first { FileManager.default.isExecutableFile(atPath: $0) }
    }()
}
