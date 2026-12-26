import SwiftUI

/// The plan's limits as one thin line, above the tabs.
struct UsageStrip: View {
    let usage: Usage

    var body: some View {
        let old = usage.isOld()
        HStack(spacing: 18) {
            ForEach(usage.windows) { window in
                HStack(spacing: 7) {
                    Text(window.name).foregroundStyle(.secondary)
                    bar(window, old: old)
                    Text("\(window.percent)%")
                        .fontWeight(.medium)
                        .monospacedDigit()
                        .foregroundStyle(old ? .secondary : .primary)
                }
                .contentShape(Rectangle())
                .help(explanation(window))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(explanation(window))
            }
            if old {
                Text("\(humanAge(Int(Date().timeIntervalSince(usage.read)))) ago")
                    .foregroundStyle(.secondary)
                    .help("No news from Claude Code since. Open /usage in it to get new numbers, or install seshka's plugin to have them with every answer.")
            }
        }
        .font(.system(size: 10.5))
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private func bar(_ window: Usage.Window, old: Bool) -> some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                if window.percent > 0 {
                    Capsule().fill(old ? Color.secondary.opacity(0.6) : tint(window.percent))
                        .frame(width: max(5, space.size.width * min(1, Double(window.percent) / 100)))
                }
            }
        }
        .frame(height: 5)
    }

    private func tint(_ percent: Int) -> Color {
        percent >= 90 ? .red : percent >= 70 ? .orange : Color(red: 0.45, green: 0.55, blue: 0.98)
    }

    private func explanation(_ window: Usage.Window) -> String {
        var text = "\(window.title): \(window.percent)% of your Claude plan's limit used."
        if let resets = window.resets {
            let today = Calendar.current.isDateInToday(resets)
            text += " Resets \(resets.formatted(today ? .dateTime.hour().minute() : .dateTime.weekday().hour().minute()))."
        }
        return text + " As of \(usage.read.formatted(.dateTime.hour().minute()))."
    }
}
