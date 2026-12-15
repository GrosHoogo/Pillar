import AppKit
import PillarCore
import SwiftUI

/// In-island settings: quick toggles, module switches and appearance controls.
struct SettingsTab: View {
    let viewModel: IslandViewModel

    @State private var resetArmed = false
    @State private var tokenMessage: String?

    private var store: SettingsStore { viewModel.settingsStore }

    private func confirmReset() {
        if resetArmed {
            store.reset()
            resetArmed = false
        } else {
            resetArmed = true
            Task { try? await Task.sleep(for: .seconds(3)); resetArmed = false }
        }
    }

    /// Cycles Automatic → Main display → each connected display.
    private var displayLabel: String {
        switch store.settings.display {
        case .automatic: "Automatic"
        case .main: "Main display"
        case .specific(let id): NSScreen.screens.first { Self.displayID($0) == id }?.localizedName ?? "Display"
        }
    }

    private func cycleDisplay() {
        var options: [DisplayPreference] = [.automatic, .main]
        options += NSScreen.screens.compactMap { Self.displayID($0) }.map { .specific($0) }
        let next = (options.firstIndex(of: store.settings.display).map { ($0 + 1) % options.count }) ?? 0
        store.update { $0.display = options[next] }
    }

    private static func displayID(_ screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                section("Quick Settings")
                grid {
                    tile("Swipe Between Tabs", "arrow.left.arrow.right", .indigo, store.settings.swipeBetweenTabs) {
                        store.update { $0.swipeBetweenTabs.toggle() }
                    }
                    tile("Swipe to Open", "hand.draw.fill", .pink, store.settings.swipeToOpen) {
                        store.update { $0.swipeToOpen.toggle() }
                    }
                    tile("Weather", "cloud.sun.fill", .cyan, store.settings.weatherEnabled) {
                        if store.settings.weatherEnabled { store.update { $0.weatherEnabled = false } } else { viewModel.weather.enable() }
                    }
                    tile("Synced Lyrics", "quote.bubble.fill", .red, store.settings.showLyrics) {
                        store.update { $0.showLyrics.toggle() }
                    }
                    tile("Live Claude Limits", "sparkles", .orange, store.settings.claudeLiveLimits) {
                        if store.settings.claudeLiveLimits { viewModel.claudeUsage.disconnectLive() } else { viewModel.claudeUsage.connectLive() }
                    }
                }

                section("Claude")
                claudeTokenRow

                section("Modules")
                grid {
                    ForEach(viewModel.modules, id: \.id) { module in
                        let on = store.settings.moduleOverrides[module.id] ?? module.defaultEnabled
                        tile(LocalizedStringKey(module.name), module.systemImage, Self.tint(module.id), on) {
                            store.update { $0.moduleOverrides[module.id] = !on }
                        }
                    }
                }

                section("Appearance")
                VStack(spacing: 0) {
                    row("paintpalette.fill", .orange, "Theme") { themePicker }
                    Divider().padding(.leading, 52).opacity(0.4)
                    row("capsule.portrait.tophalf.filled", .cyan, "Island Shape") {
                        cycleButton(shapeLabel) { store.update { $0.islandStyle = $0.islandStyle.next } }
                    }
                    Divider().padding(.leading, 52).opacity(0.4)
                    row("globe", .green, "Language") {
                        cycleButton(languageLabel) { store.update { $0.language = $0.language.next } }
                    }
                    Divider().padding(.leading, 52).opacity(0.4)
                    row("hand.point.up.left.fill", .indigo, "Gesture Sensitivity") {
                        cycleButton(sensitivityLabel) { store.update { $0.gestureSensitivity = $0.gestureSensitivity.next } }
                    }
                    Divider().padding(.leading, 52).opacity(0.4)
                    row("arrow.left.and.right", .blue, "Island Size") {
                        stepper(value: Binding(get: { store.settings.sizeScale },
                                               set: { v in store.update { $0.sizeScale = min(max(v, 0.7), 1.5) } }),
                                step: 0.05, range: 0.7...1.5, format: { "\(Int(($0 * 100).rounded()))%" })
                    }
                    Divider().padding(.leading, 52).opacity(0.4)
                    row("arrow.left.arrow.right", .purple, "Horizontal Offset") {
                        stepper(value: Binding(get: { store.settings.horizontalOffset },
                                               set: { v in store.update { $0.horizontalOffset = min(max(v, -300), 300) } }),
                                step: 10, range: -300...300, format: { "\(Int($0)) pt" })
                    }
                    Divider().padding(.leading, 52).opacity(0.4)
                    row("display", .pink, "Display") {
                        Button(action: cycleDisplay) {
                            Text(LocalizedStringKey(displayLabel)).font(.system(size: 13, weight: .medium)).padding(.horizontal, 12).frame(height: 26)
                                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }.buttonStyle(.plain)
                    }
                    Divider().padding(.leading, 52).opacity(0.4)
                    row("timer", .green, "Collapse Delay") {
                        stepper(value: Binding(get: { store.settings.autoCollapseDelay },
                                               set: { v in store.update { $0.autoCollapseDelay = min(max(v, 0), 3) } }),
                                step: 0.1, range: 0...3, format: { String(format: "%.1f s", $0) })
                    }
                }
                .glassCard(cornerRadius: 16)

                Button { confirmReset() } label: {
                    HStack {
                        Label(resetArmed ? "Tap again to reset everything" : "Reset All Settings",
                              systemImage: "arrow.counterclockwise").font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(resetArmed ? Color.red : .white.opacity(0.75))
                        Spacer()
                    }
                    .padding(.horizontal, 14).frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .glassCard(cornerRadius: 14)
                Text("Pillar — Everything, in one little space.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.35))
                    .frame(maxWidth: .infinity).padding(.top, 2)
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 4)
        }
        .scrollIndicators(.never)
        .foregroundStyle(.white)
    }

    /// Optional token from `claude setup-token`, stored in Pillar's own Keychain item.
    private var claudeTokenRow: some View {
        let usage = viewModel.claudeUsage
        return VStack(alignment: .leading, spacing: 6) {
            row("key.fill", .orange, usage.tokenSaved ? "Claude token saved" : "Claude token") {
                HStack(spacing: 8) {
                    cycleButton("Paste from Clipboard") {
                        let text = NSPasteboard.general.string(forType: .string) ?? ""
                        tokenMessage = usage.useToken(text) ? nil : "That does not look like a token."
                    }
                    if usage.tokenSaved {
                        cycleButton("Remove") { usage.removeToken(); tokenMessage = nil }
                    }
                }
            }
            Text(tokenMessage.map { LocalizedStringKey($0) }
                 ?? "Optional. Run “claude setup-token” in Terminal, copy the token, then paste it here. It is stored in your Keychain and only sent to Anthropic to read your limits.")
                .font(.system(size: 10.5)).foregroundStyle(tokenMessage == nil ? Color.white.opacity(0.45) : .orange)
                .padding(.horizontal, 14).padding(.bottom, 8)
        }
        .glassCard(cornerRadius: 14)
    }

    private var shapeLabel: LocalizedStringKey {
        switch store.settings.islandStyle {
        case .automatic: "Automatic"
        case .notch: "Notch"
        case .pill: "Pill"
        }
    }

    private var languageLabel: LocalizedStringKey {
        switch store.settings.language {
        case .system: "System"
        case .english: "English"
        case .french: "Français"
        }
    }

    private var sensitivityLabel: LocalizedStringKey {
        switch store.settings.gestureSensitivity {
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }

    private func cycleButton(_ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.system(size: 13, weight: .medium)).padding(.horizontal, 12).frame(height: 26)
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }.buttonStyle(.plain)
    }

    /// One swatch per theme; the selected one gets a ring.
    private var themePicker: some View {
        HStack(spacing: 8) {
            ForEach(IslandTheme.allCases, id: \.self) { theme in
                let palette = ThemePalette(theme)
                Button { store.update { $0.theme = theme } } label: {
                    Circle()
                        .fill(LinearGradient(colors: [palette.accent, palette.bottom], startPoint: .top, endPoint: .bottom))
                        .frame(width: 20, height: 20)
                        .overlay(Circle().stroke(.white.opacity(store.settings.theme == theme ? 0.95 : 0.2), lineWidth: store.settings.theme == theme ? 2 : 1))
                }
                .buttonStyle(.plain)
                .help(Text(LocalizedStringKey(palette.name)))
                .accessibilityLabel(Text(LocalizedStringKey(palette.name)))
            }
        }
    }

    private func section(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.55)).padding(.top, 2)
    }

    private func grid<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) { content() }
    }

    private func tile(_ title: LocalizedStringKey, _ symbol: String, _ color: Color, _ on: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(on ? color : Color.white.opacity(0.12))
                    Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(on ? .white : .white.opacity(0.65))
                }
                .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text(on ? "On" : "Off").font(.system(size: 12)).foregroundStyle(.white.opacity(on ? 0.7 : 0.45))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(height: 56)
            .background(.white.opacity(on ? 0.12 : 0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(on ? "On" : "Off"))
    }

    private func row<Control: View>(_ symbol: String, _ color: Color, _ title: LocalizedStringKey,
                                    @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(color)
                .frame(width: 32, height: 32).background(color.opacity(0.2), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            Text(title).font(.system(size: 14, weight: .medium))
            Spacer()
            control()
        }
        .padding(.horizontal, 12).frame(height: 50)
    }

    private func stepper(value: Binding<Double>, step: Double, range: ClosedRange<Double>,
                         format: @escaping (Double) -> String) -> some View {
        HStack(spacing: 10) {
            stepButton("minus") { value.wrappedValue = max(value.wrappedValue - step, range.lowerBound) }
            Text(format(value.wrappedValue)).font(.system(size: 13, weight: .medium).monospacedDigit())
                .frame(minWidth: 56)
            stepButton("plus") { value.wrappedValue = min(value.wrappedValue + step, range.upperBound) }
        }
    }

    private func stepButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).frame(width: 28, height: 26)
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private static func tint(_ id: String) -> Color {
        switch id {
        case "nowplaying": .red
        case "battery": .green
        case "clipboard": .indigo
        case "timers": .orange
        case "downloads": .teal
        case "localapi": .gray
        default: .purple
        }
    }
}
