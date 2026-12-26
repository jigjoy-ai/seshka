import Foundation

/// How much of the Claude plan is used, as Claude Code last saw it.
///
/// It comes from two places, and the newer one counts. seshka's plugin writes the numbers down with
/// every answer Claude gives (LiveLimits). Without the plugin there is the copy Claude Code keeps of its
/// /usage screen in ~/.claude.json, which can be old. seshka never asks Anthropic, and never touches
/// the sign-in. That file is not a documented interface, so anything missing or changed means no
/// numbers, not wrong ones.
struct Usage: Equatable, Sendable {
    struct Window: Equatable, Sendable, Identifiable {
        /// "5h" or "Week".
        let name: String
        /// The name /usage gives it.
        let title: String
        /// 0 to 100, and above when the plan allows going over.
        let percent: Int
        let resets: Date?
        var id: String { name }
    }

    let windows: [Window]
    /// When Claude Code asked for these numbers.
    let read: Date

    /// Older than this, the numbers are shown as old.
    static let freshFor: TimeInterval = 3600

    func isOld(now: Date = Date()) -> Bool { now.timeIntervalSince(read) > Self.freshFor }

    static func current() -> Usage? {
        [LiveLimits.read(), saved()].compactMap { $0 }.max { $0.read < $1.read }
    }

    private static func saved() -> Usage? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        guard let data = FileManager.default.contents(atPath: "\(home)/.claude.json") else { return nil }
        return parse(data)
    }

    static func parse(_ data: Data, now: Date = Date()) -> Usage? {
        guard let file = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let saved = file["cachedUsageUtilization"] as? [String: Any],
              let fetched = (saved["fetchedAtMs"] as? NSNumber)?.doubleValue,
              let limits = saved["utilization"] as? [String: Any] else { return nil }
        // Left from another account the user has since signed out of.
        if let owner = saved["accountUuid"] as? String,
           let account = (file["oauthAccount"] as? [String: Any])?["accountUuid"] as? String, owner != account { return nil }
        return make(read: fetched, now: now) { key in
            guard let limit = limits[key] as? [String: Any] else { return nil }
            return (limit["utilization"], limit["resets_at"])
        }
    }

    /// Both sources name the windows the same way and differ in how they write them.
    static func make(read: Double, now: Date, _ limit: (String) -> (used: Any?, resets: Any?)?) -> Usage? {
        let windows = [("five_hour", "5h", "Current session"), ("seven_day", "Week", "Current week")].compactMap { key, name, title -> Window? in
            guard let found = limit(key), let used = (found.used as? NSNumber)?.doubleValue,
                  used.isFinite, used >= 0, used < 10_000 else { return nil }
            let resets = (found.resets as? String).flatMap(date)
            // It has started over since, and what is used now is not known.
            if let resets, resets <= now { return nil }
            // Up, as /usage does it: 3.1 is shown as 4.
            return Window(name: name, title: title, percent: Int(used.rounded(.up)), resets: resets)
        }
        return windows.isEmpty ? nil : Usage(windows: windows, read: Date(timeIntervalSince1970: read / 1000))
    }

    /// "2026-12-31T08:00:00+00:00", with or without fractions of a second.
    private static func date(_ text: String) -> Date? {
        ISO8601DateFormatter().date(from: text.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression))
    }
}

extension Usage {
    /// Made up, for drawing.
    static func sample(minutesOld: Double = 1) -> Usage {
        Usage(windows: [Window(name: "5h", title: "Current session", percent: 62, resets: Date().addingTimeInterval(2.4 * 3600)),
                        Window(name: "Week", title: "Current week", percent: 81, resets: Date().addingTimeInterval(2.2 * 86400))],
              read: Date().addingTimeInterval(-minutesOld * 60))
    }
}
