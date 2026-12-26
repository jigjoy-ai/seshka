import SwiftUI

extension Store {
    /// Moves the bars as soon as the plugin writes, without waiting for the next scan.
    func watchLimits() {
        limitsWatch = LiveLimits.watch { [weak self] event in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.readLimits()
                guard event.contains(.delete) || event.contains(.rename) else { return }
                // The file being watched is gone. Watch the one in its place, a moment later, so a file
                // that keeps disappearing cannot keep the app busy.
                self.limitsWatch?.cancel()
                self.limitsWatch = nil
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(1))
                    self?.watchLimits()
                }
            }
        }
    }

    func readLimits() {
        // Half written reads as nothing: the other half brings another event.
        guard !usagePretended, let live = LiveLimits.read() else { return }
        let merged = Usage.merge(live: live, saved: usage)
        if merged != usage { withAnimation(.easeOut(duration: 0.4)) { usage = merged } }
    }

    /// Shows made-up limits, for drawing.
    func pretend(usage: Usage?) {
        usagePretended = true
        self.usage = usage
    }
}
