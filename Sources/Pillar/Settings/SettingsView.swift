import AppKit
import PillarCore
import SwiftUI

struct SettingsView: View {
    let store: SettingsStore

    var body: some View {
        TabView {
            generalTab.tabItem { Label("General", systemImage: "gearshape") }
            islandTab.tabItem { Label("Island", systemImage: "capsule.tophalf.filled") }
        }
        .frame(width: 460, height: 300)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<PillarSettings, T>) -> Binding<T> {
        Binding(get: { store.settings[keyPath: keyPath] },
                set: { value in store.update { $0[keyPath: keyPath] = value } })
    }

    private var generalTab: some View {
        Form {
            Toggle("Expand when hovering the island", isOn: binding(\.hoverToExpand))
            LabeledContent("Collapse delay") {
                HStack {
                    Slider(value: binding(\.autoCollapseDelay), in: 0...3, step: 0.1)
                    Text(store.settings.autoCollapseDelay, format: .number.precision(.fractionLength(1))) + Text(" s")
                }
            }
            Button("Reset all settings", role: .destructive) { store.reset() }
        }
        .formStyle(.grouped)
    }

    private var islandTab: some View {
        Form {
            Picker("Display", selection: binding(\.display)) {
                Text("Automatic (notched display first)").tag(DisplayPreference.automatic)
                Text("Main display").tag(DisplayPreference.main)
                ForEach(NSScreen.screens, id: \.self) { screen in
                    if let id = DisplayResolver.displayID(of: screen) {
                        Text(screen.localizedName).tag(DisplayPreference.specific(id))
                    }
                }
            }
            LabeledContent("Size") {
                Slider(value: binding(\.sizeScale), in: 0.7...1.5, step: 0.05)
            }
            LabeledContent("Horizontal offset") {
                Slider(value: binding(\.horizontalOffset), in: -200...200, step: 5)
            }
        }
        .formStyle(.grouped)
    }
}
