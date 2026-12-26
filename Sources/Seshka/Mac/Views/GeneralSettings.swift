import SwiftUI

/// The settings that are about seshka itself: when it starts, how often it looks, and its updates.
struct GeneralSettings: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var updater: Updater
    @State private var loginError: String?

    var body: some View {
        row("Launch at login") {
            toggle(Binding(get: { store.launchesAtLogin }, set: { loginError = store.setLaunchAtLogin($0) }))
        }
        if let loginError {
            Text(loginError).font(.system(size: 10.5)).foregroundStyle(.red)
        }
        row("Update automatically") {
            toggle(Binding(get: { updater.checksAutomatically }, set: { updater.checksAutomatically = $0 }))
        }
        row("Look for processes every") {
            Picker("", selection: $store.interval) {
                Text("10 s").tag(10)
                Text("30 s").tag(30)
                Text("1 min").tag(60)
                Text("5 min").tag(300)
            }
            .labelsHidden()
            .frame(width: 90)
        }
    }

    private func row<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            Text(title).font(.system(size: 12))
            Spacer()
            control()
        }
    }

    private func toggle(_ isOn: Binding<Bool>) -> some View {
        Toggle("", isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
    }
}
