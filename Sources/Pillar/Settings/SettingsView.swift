import AppKit
import PillarCore
import SwiftUI

struct SettingsView: View {
    let store: SettingsStore
    let modules: [ModuleDescriptor]
    let usage: ClaudeUsageLoader

    private enum Tab: String, CaseIterable, Identifiable {
        case general = "General", island = "Island", modules = "Modules", usage = "AI Usage"
        var id: String { rawValue }
    }

    @State private var tab: Tab = .general

    static let size = CGSize(width: 560, height: 440)

    var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $tab) {
                ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(12)
            Divider()
            Group {
                switch tab {
                case .general: generalTab
                case .island: islandTab
                case .modules: modulesTab
                case .usage: AIUsageView(loader: usage)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<PillarSettings, T>) -> Binding<T> {
        Binding(get: { store.settings[keyPath: keyPath] },
                set: { value in store.update { $0[keyPath: keyPath] = value } })
    }

    private var generalTab: some View {
        Form {
            Toggle("Also expand when hovering (otherwise double-click)", isOn: binding(\.hoverToExpand))
            LabeledContent("Collapse delay") {
                HStack {
                    Slider(value: binding(\.autoCollapseDelay), in: 0...3, step: 0.1)
                    Text(store.settings.autoCollapseDelay, format: .number.precision(.fractionLength(1))) + Text(" s")
                }
            }
            Toggle("Show weather (uses your approximate location and open-meteo.com)", isOn: binding(\.weatherEnabled))
            Toggle("Show synced lyrics (fetched from lrclib.net)", isOn: binding(\.showLyrics))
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
