import SwiftUI

/// The mark of an agent: the sign each of them shows in the terminal.
struct HarnessIcon: View {
    let harness: Harness
    var size: CGFloat = 17

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(tint.opacity(0.16))
            switch harness {
            case .claude:
                Text("✻").font(.system(size: size * 0.76, weight: .bold)).foregroundStyle(tint)
            case .codex:
                Text(">_").font(.system(size: size * 0.5, weight: .heavy, design: .monospaced)).foregroundStyle(tint)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var tint: Color {
        switch harness {
        case .claude: return Color(red: 0.85, green: 0.47, blue: 0.34)
        case .codex: return Color.primary.opacity(0.8)
        }
    }
}

/// Lists what belongs to each agent under that agent's name, Claude Code first, each of them
/// foldable. The names only show when there is more than Claude Code to tell apart, or when
/// something is folded away.
struct HarnessSections<Content: View>: View {
    /// What to say next to the name of each agent that has something to list.
    let details: [Harness: String]
    @ViewBuilder let content: (Harness) -> Content
    /// The agents folded away, by name, separated by commas.
    @AppStorage("foldedAgents") private var folded = ""

    var body: some View {
        let present = Harness.allCases.filter { details[$0] != nil }
        let hidden = Set(folded.split(separator: ",").map(String.init))
        let titled = present != [.claude] || present.contains { hidden.contains($0.rawValue) }
        ForEach(present, id: \.self) { harness in
            let isFolded = titled && hidden.contains(harness.rawValue)
            if titled {
                Button {
                    var now = hidden
                    if isFolded { now.remove(harness.rawValue) } else { now.insert(harness.rawValue) }
                    withAnimation(.easeInOut(duration: 0.25)) { folded = now.sorted().joined(separator: ",") }
                } label: {
                    HStack(spacing: 7) {
                        HarnessIcon(harness: harness)
                        Text(harness.name).font(.system(size: 12, weight: .semibold))
                        Text(details[harness] ?? "")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isFolded ? -90 : 0))
                    }
                    .padding(.horizontal, 3)
                    .padding(.top, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(isFolded ? "Show \(harness.name)'s" : "Hide \(harness.name)'s")
            }
            if !isFolded { content(harness) }
        }
    }
}
