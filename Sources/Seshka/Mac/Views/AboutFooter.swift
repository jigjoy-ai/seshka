import SwiftUI

/// What the end of Settings says about seshka: its version, and where it lives outside the menu bar.
struct AboutFooter: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var updater: Updater

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text("seshka \(version)").font(.system(size: 11.5, weight: .medium))
                Spacer()
                Button("Show the tour") { Welcome.show(store: store) }
                    .buttonStyle(PillButtonStyle(tint: .secondary))
                // An update that is ready has a banner of its own on top of every tab.
                Button("Check for updates") { updater.check() }
                    .buttonStyle(PillButtonStyle(tint: .secondary))
                    .disabled(!updater.canCheck)
            }
            HStack(spacing: 14) {
                link("GitHub", Links.source)
                link("seshka.dev", Links.site)
                link(Links.lotusHandle, Links.lotusOnX)
                Spacer()
                Text("By lotus from the JigJoy team").foregroundStyle(.tertiary)
            }
            .font(.system(size: 10.5))
        }
        .padding(.horizontal, 4)
    }

    private func link(_ title: String, _ address: URL) -> some View {
        Link(title, destination: address)
            .foregroundStyle(.secondary)
            .pointsOnHover()
            .help(address.absoluteString)
    }
}
