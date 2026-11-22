import Foundation

/// The coding agents whose sessions seshka knows how to read.
enum Harness: String, Codable, Hashable, CaseIterable {
    case claude
    case codex

    var name: String {
        switch self {
        case .claude: return "Claude Code"
        case .codex: return "Codex"
        }
    }

    /// What brings an ended session back.
    var resume: String {
        switch self {
        case .claude: return "claude --resume"
        case .codex: return "codex resume"
        }
    }
}
