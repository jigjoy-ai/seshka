import Foundation

/// What seshka keeps between runs on Linux: the protected words, the sessions it ended, what open
/// sessions started. On a Mac the app's settings hold these; here it is one file in seshka's data
/// folder, read and written through the same few calls.
final class Saved {
    private let file = Platform.dataFolder.appendingPathComponent("saved.plist")
    private let lock = NSLock()

    func data(forKey key: String) -> Data? { read()[key] as? Data }
    func stringArray(forKey key: String) -> [String]? { read()[key] as? [String] }
    func dictionary(forKey key: String) -> [String: Any]? { read()[key] as? [String: Any] }

    /// The command and its service both write here, so the file is read again before each change.
    func set(_ value: Any?, forKey key: String) {
        lock.lock()
        defer { lock.unlock() }
        var all = read()
        all[key] = value
        guard let data = try? PropertyListSerialization.data(fromPropertyList: all, format: .binary, options: 0) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    private func read() -> [String: Any] {
        guard let data = try? Data(contentsOf: file),
              let all = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return [:] }
        return all
    }
}
