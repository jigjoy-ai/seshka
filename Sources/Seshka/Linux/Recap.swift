import Foundation

/// `seshka recap`: what seshka cleaned up over the last seven days, and since the beginning. The
/// numbers the Mac app shows as "the week in numbers", in words. Only counts are kept, so there is
/// nothing here that says what anyone works on.
enum Recap {
    static func print() {
        let history = History.load()
        let week = history.week()
        guard !history.total.isEmpty else {
            Swift.print("seshka has cleaned up nothing yet. `seshka` shows what there is to clean.")
            return
        }
        if week.isEmpty {
            Swift.print("seshka cleaned up nothing in the last 7 days.")
        } else {
            Swift.print("seshka, \(history.period()):")
            for (amount, what) in lines(week) { Swift.print("  \(pad(amount, 9))  \(what)") }
        }
        // Said only when it says more than the week did.
        if history.total != week {
            Swift.print("")
            Swift.print("Since the beginning: " + lines(history.total).map { "\($0.amount) \($0.what)" }.joined(separator: ", ") + ".")
        }
    }

    /// One line for each number that is not zero.
    private static func lines(_ tally: History.Tally) -> [(amount: String, what: String)] {
        var lines: [(String, String)] = []
        if tally.memory > 0 { lines.append((formatBytes(tally.memory), "of memory freed")) }
        if tally.processes > 0 { lines.append((String(tally.processes), "process\(tally.processes == 1 ? "" : "es") killed")) }
        if tally.sessions > 0 {
            let automatic = tally.automatic > 0 ? " (\(tally.automatic) automatically)" : ""
            lines.append((String(tally.sessions), "session\(tally.sessions == 1 ? "" : "s") ended\(automatic)"))
        }
        if tally.disk > 0 { lines.append((formatBytes(tally.disk), "of disk cleaned")) }
        return lines
    }

    private static func pad(_ text: String, _ width: Int) -> String {
        text.count >= width ? text : String(repeating: " ", count: width - text.count) + text
    }
}
