import Foundation

/// How much of the Claude plan is used, as Claude Code last saw it.
///
/// It comes from two places. seshka's plugin writes the plan's two limits down with every answer Claude
/// gives (LiveLimits). And Claude Code keeps a copy of its /usage screen in ~/.claude.json, which can be
/// old, and is the only place with the limits of a single model. seshka never asks Anthropic, and never
/// touches the sign-in. That file is not a documented interface, so anything missing or changed means no
/// numbers, not wrong ones.
struct Usage: Equatable, Sendable {
    struct Window: Equatable, Sendable, Identifiable {
        /// "5h", "Week", or the model a limit is for.
        let name: String
        /// The name /usage gives it.
        let title: String
        /// 0 to 100, and above when the plan allows going over.
        let percent: Int
        let resets: Date?
        /// When Claude Code learned this number.
        let read: Date
        var id: String { title }

        /// Older than an hour, a number is shown as old.
        func isOld(now: Date = Date()) -> Bool { now.timeIntervalSince(read) > 3600 }
    }

    /// The 5-hour and the weekly limit.
    var plan: [Window]
    /// Weekly limits of a single model.
    var models: [Window] = []

    var windows: [Window] { plan + models }

    static func current() -> Usage? {
        merge(live: LiveLimits.read(), saved: saved())
    }

    /// The plan's limits from whichever is newer; the models' are only in the saved copy.
    static func merge(live: Usage?, saved: Usage?) -> Usage? {
        guard let live, let new = live.plan.first else { return saved }
        guard let saved else { return live }
        if let old = saved.plan.first, old.read > new.read { return saved }
        return Usage(plan: live.plan, models: saved.models)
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
        let plan = self.plan(read: fetched, now: now) { key in
            guard let limit = limits[key] as? [String: Any] else { return nil }
            return (limit["utilization"], limit["resets_at"])
        }
        let models = (limits["limits"] as? [[String: Any]] ?? []).compactMap { limit -> Window? in
            guard limit["kind"] as? String == "weekly_scoped",
                  let model = (limit["scope"] as? [String: Any])?["model"] as? [String: Any],
                  let name = model["display_name"] as? String, !name.isEmpty else { return nil }
            return window(name, "Current week (\(name))", used: limit["percent"], resets: limit["resets_at"], read: fetched, now: now)
        }
        // One line has room for two of them.
        let usage = Usage(plan: plan, models: Array(models.prefix(2)))
        return usage.windows.isEmpty ? nil : usage
    }

    /// Both sources name the plan's limits the same way and differ in how they write them.
    static func plan(read: Double, now: Date, _ limit: (String) -> (used: Any?, resets: Any?)?) -> [Window] {
        [("five_hour", "5h", "Current session"), ("seven_day", "Week", "Current week")].compactMap { key, name, title in
            limit(key).flatMap { window(name, title, used: $0.used, resets: $0.resets, read: read, now: now) }
        }
    }

    private static func window(_ name: String, _ title: String, used: Any?, resets: Any?, read: Double, now: Date) -> Window? {
        guard let used = (used as? NSNumber)?.doubleValue, used.isFinite, used >= 0, used < 10_000 else { return nil }
        let resets = (resets as? String).flatMap(date)
        // It has started over since, and what is used now is not known.
        if let resets, resets <= now { return nil }
        // Up, as /usage does it: 3.1 is shown as 4.
        return Window(name: name, title: title, percent: Int(used.rounded(.up)), resets: resets, read: Date(timeIntervalSince1970: read / 1000))
    }

    /// "2026-12-31T08:00:00+00:00", with or without fractions of a second.
    private static func date(_ text: String) -> Date? {
        ISO8601DateFormatter().date(from: text.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression))
    }
}

extension Usage {
    /// Made up, for drawing.
    static func sample(minutesOld: Double = 1, model: Double? = nil) -> Usage {
        func window(_ name: String, _ title: String, _ percent: Int, hours: Double, age: Double) -> Window {
            Window(name: name, title: title, percent: percent, resets: Date().addingTimeInterval(hours * 3600), read: Date().addingTimeInterval(-age * 60))
        }
        return Usage(plan: [window("5h", "Current session", 62, hours: 2.4, age: minutesOld), window("Week", "Current week", 81, hours: 53, age: minutesOld)],
                     models: model.map { [window("Fable", "Current week (Fable)", 34, hours: 53, age: $0)] } ?? [])
    }
}
