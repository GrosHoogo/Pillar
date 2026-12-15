import AppKit
import PillarCore
import SwiftUI

struct SettingsView: View {
    let store: SettingsStore
    let modules: [ModuleDescriptor]
    let usage: ClaudeUsageLoader

    var body: some View {
        TabView {
            generalTab.tabItem { Label("General", systemImage: "gearshape") }
            islandTab.tabItem { Label("Island", systemImage: "capsule.tophalf.filled") }
            modulesTab.tabItem { Label("Modules", systemImage: "square.grid.2x2") }
            AIUsageView(loader: usage).tabItem { Label("AI Usage", systemImage: "chart.bar") }
        }
        .frame(width: 500, height: 380)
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

    private var modulesTab: some View {
        Form {
            ForEach(modules) { module in
                Toggle(isOn: Binding(
                    get: { store.settings.moduleOverrides[module.id] ?? module.defaultEnabled },
                    set: { value in store.update { $0.moduleOverrides[module.id] = value } })
                ) {
                    Label {
                        VStack(alignment: .leading) {
                            Text(module.name)
                            Text(module.summary).font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: { Image(systemName: module.systemImage) }
                }
            }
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
