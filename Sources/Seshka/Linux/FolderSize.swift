import Foundation

/// How much disk removing folders would give back. `du` counts a file with several names once, which
/// is right for the folders measured together here.
enum FolderSize {
    static func measure(_ paths: [String]) -> UInt64 {
        guard !paths.isEmpty else { return 0 }
        // The last line of `du -c` is the total of everything named.
        let total = Shell.run("/usr/bin/env", ["du", "-sck"] + paths).split(separator: "\n").last
        return (total?.split(separator: "\t").first.flatMap { UInt64($0.trimmingCharacters(in: .whitespaces)) } ?? 0) * 1024
    }
}
