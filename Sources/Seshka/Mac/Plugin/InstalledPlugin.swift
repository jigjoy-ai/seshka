import Foundation

/// The seshka plugin as Claude Code has it on this Mac. Claude Code does not update it by itself:
/// that is off for every marketplace but its own, until the user turns it on.
enum InstalledPlugin {
    /// The first version that writes the limits down.
    static let writesLimits = "0.8.5"

    /// Typed in a terminal. Sessions already open keep the old one until /reload-plugins.
    static let update = "claude plugin marketplace update seshka && claude plugin update seshka@seshka"

    static var isOld: Bool {
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/plugins/installed_plugins.json")
        return (try? Data(contentsOf: file)).flatMap(version).map(isOld) ?? false
    }

    static func version(_ data: Data) -> String? {
        let record = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let installs = (record?["plugins"] as? [String: Any])?["seshka@seshka"] as? [[String: Any]]
        return installs?.compactMap { $0["version"] as? String }.max { $0.compare($1, options: .numeric) == .orderedAscending }
    }

    static func isOld(_ version: String) -> Bool {
        version.compare(writesLimits, options: .numeric) == .orderedAscending
    }
}
