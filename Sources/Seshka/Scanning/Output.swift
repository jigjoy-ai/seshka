import Foundation

/// Where a process sends its output.
enum Output {
    /// ".../claude-<user>/<project>/<session>/tasks/<command>.output"
    private static let pattern = #//claude-\d+/[^/]+/([0-9a-fA-F]{8}-[0-9a-fA-F-]{27})/tasks/[^/]+$/#

    /// The session whose command output this process still writes, or nil.
    static func session(of pid: Int32) -> String? {
        for descriptor in [Int32(1), 2] {
            guard let path = OpenFiles.path(of: pid, descriptor: descriptor) else { continue }
            if let match = path.firstMatch(of: pattern) { return String(match.1) }
        }
        return nil
    }
}
