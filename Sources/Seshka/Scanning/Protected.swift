import Foundation

/// The processes the user said never to kill in bulk, by words their commands contain. The app keeps
/// the list in its settings; the command line reads the same one.
enum Protected {
    static let key = "protectedPatterns"

    static var words: [String] {
        (Platform.saved.stringArray(forKey: key) ?? ["limactl"]).map { $0.lowercased() }.filter { !$0.isEmpty }
    }

    static func covers(_ proc: Proc, words: [String] = words) -> Bool {
        let command = proc.command.lowercased()
        return words.contains { command.contains($0) }
    }
}
