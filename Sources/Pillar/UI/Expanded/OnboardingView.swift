import AppKit
import PillarCore
import SwiftUI

/// First-launch tour shown inside the expanded island: welcome → look & language → features & permissions → tips.
struct OnboardingView: View {
    let viewModel: IslandViewModel
    private static let stepCount = 4

    private var store: SettingsStore { viewModel.settingsStore }
    private var step: Int { viewModel.onboardingStep }

    var body: some View {
        let layout = viewModel.layoutNotch
        let headerHeight = layout?.height ?? IslandGeometry.virtualNotch.height
        let notchWidth = viewModel.isPill ? 16 : (layout?.width ?? IslandGeometry.virtualNotch.width)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                dots.frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: notchWidth)
                Button("Skip") { viewModel.finishOnboarding() }
                    .buttonStyle(.plain).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 22)
            .frame(height: headerHeight + 2)

            Group {
                switch step {
                case 0: welcome
                case 1: look
                case 2: features
                default: tips
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 24)
            .id(step)
            .transition(.opacity)

            footer.padding(.horizontal, 24).padding(.bottom, 14).padding(.top, 6)
        }
        .animation(Motion.content, value: step)
    }

    // MARK: Chrome

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(0..<Self.stepCount, id: \.self) { i in
                Capsule().fill(.white.opacity(i == step ? 0.9 : 0.25)).frame(width: i == step ? 18 : 6, height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Step \(step + 1) of \(Self.stepCount)"))
    }

    private var footer: some View {
        HStack {
            if step > 0 {
                Button { viewModel.onboardingStep -= 1 } label: { Text("Back").frame(width: 84, height: 34) }
                    .buttonStyle(.plain).glassCapsule()
            }
            Spacer()
            Button {
                if step == Self.stepCount - 1 { viewModel.finishOnboarding() } else { viewModel.onboardingStep += 1 }
            } label: {
                Text(step == 0 ? "Get Started" : (step == Self.stepCount - 1 ? "Start Using Pillar" : "Continue"))
                    .font(.system(size: 14, weight: .semibold)).padding(.horizontal, 20).frame(height: 36)
            }
            .buttonStyle(.plain).glassCapsule(tint: viewModel.theme == .midnight ? .blue.opacity(0.6) : ThemePalette(viewModel.theme).accent.opacity(0.5))
        }
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(.white)
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(spacing: 10) {
            if let icon = NSApp.applicationIconImage {
                Image(nsImage: icon).resizable().frame(width: 84, height: 84)
            }
            Text("Welcome to Pillar").font(.system(size: 28, weight: .bold))
            Text("Everything, in one little space.").font(.system(size: 15)).foregroundStyle(.white.opacity(0.65))
            Text("Pillar turns the top of your screen into a live space for music, timers, clipboard, system stats and more. It is native, runs on your Mac, and needs no account.")
                .font(.system(size: 13)).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.center)
                .frame(maxWidth: 520).padding(.top, 6)
        }
        .foregroundStyle(.white)
    }

    private var look: some View {
        VStack(spacing: 14) {
            Text("Make it yours").font(.system(size: 22, weight: .bold))
            VStack(spacing: 0) {
                optionRow("globe", .green, "Language") {
                    segmented(AppLanguage.allCases, selected: store.settings.language,
                              label: { Self.languageName($0) }) { v in store.update { $0.language = v } }
                }
                Divider().padding(.leading, 52).opacity(0.4)
                optionRow("capsule.portrait.tophalf.filled", .cyan, "Island Shape") {
                    segmented(IslandStyle.allCases, selected: store.settings.islandStyle,
                              label: { Self.shapeName($0) }) { v in store.update { $0.islandStyle = v } }
                }
                Divider().padding(.leading, 52).opacity(0.4)
                optionRow("paintpalette.fill", .orange, "Theme") { themeSwatches }
            }
            .glassCard(cornerRadius: 16)
            .frame(maxWidth: 560)
            Text("You can change all of this later in Settings.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
        }
        .foregroundStyle(.white)
    }

    private var features: some View {
        VStack(spacing: 6) {
            Text("Choose what Pillar does").font(.system(size: 22, weight: .bold))
            Text("Each feature is a separate module. Pillar only asks for a permission when a module needs it.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 8) {
                ForEach(viewModel.modules, id: \.id) { module in
                    let on = store.settings.moduleOverrides[module.id] ?? module.defaultEnabled
                    moduleRow(module, on: on)
                }
            }
        }
        .foregroundStyle(.white)
    }

    private var tips: some View {
        VStack(spacing: 16) {
            Text("You're all set").font(.system(size: 24, weight: .bold))
            VStack(alignment: .leading, spacing: 12) {
                tip("cursorarrow.click.2", store.settings.expandTrigger == .click
                    ? "Click the island to open the dashboard." : "Double-click the island to open the dashboard.")
                tip("square.grid.2x2", "Press ⌃⌥K anywhere for the command palette.")
                tip("hand.draw", "Swipe with two fingers to move between tabs.")
                tip("music.note", "Play a song in Spotify or Apple Music, then hover the island.")
                tip("gearshape", "Open Settings from the menu bar icon at any time.")
            }
            .frame(maxWidth: 480, alignment: .leading)
        }
        .foregroundStyle(.white)
    }

    // MARK: Pieces

    private func tip(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).frame(width: 34, height: 34).glassCircle()
            Text(text).font(.system(size: 14))
        }
    }

    private func moduleRow(_ module: ModuleDescriptor, on: Bool) -> some View {
        Button { store.update { $0.moduleOverrides[module.id] = !on } } label: {
            HStack(spacing: 10) {
                Image(systemName: module.systemImage).font(.system(size: 14, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .background(on ? Color.accentColor : .white.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(LocalizedStringKey(module.name)).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(Self.firstSentence(L10n.tr(module.summary))).font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if let permission = Self.permissionNote[module.id] {
                        Label(permission, systemImage: "lock.shield").font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.orange.opacity(0.9))
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(on ? Color.green : .white.opacity(0.3))
            }
            .padding(.horizontal, 10).frame(height: 58)
            .background(.white.opacity(on ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(on ? "On" : "Off"))
    }

    private func optionRow<Control: View>(_ symbol: String, _ color: Color, _ title: LocalizedStringKey,
                                          @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(color)
                .frame(width: 32, height: 32).background(color.opacity(0.2), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            Text(title).font(.system(size: 14, weight: .medium))
            Spacer()
            control()
        }
        .padding(.horizontal, 12).frame(height: 52)
    }

    private func segmented<T: Hashable>(_ values: [T], selected: T, label: @escaping (T) -> LocalizedStringKey,
                                        pick: @escaping (T) -> Void) -> some View {
        HStack(spacing: 4) {
            ForEach(values, id: \.self) { v in
                Button { pick(v) } label: {
                    Text(label(v)).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 12).frame(height: 26)
                        .background(.white.opacity(v == selected ? 0.22 : 0.06), in: Capsule())
                }.buttonStyle(.plain)
            }
        }
    }

    private var themeSwatches: some View {
        HStack(spacing: 10) {
            ForEach(IslandTheme.allCases, id: \.self) { theme in
                let palette = ThemePalette(theme)
                Button { store.update { $0.theme = theme } } label: {
                    Circle().fill(LinearGradient(colors: [palette.accent, palette.bottom], startPoint: .top, endPoint: .bottom))
                        .frame(width: 24, height: 24)
                        .overlay(Circle().stroke(.white.opacity(store.settings.theme == theme ? 0.95 : 0.2),
                                                 lineWidth: store.settings.theme == theme ? 2 : 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(LocalizedStringKey(palette.name)))
            }
        }
    }

    /// What each module asks macOS for, shown before the user switches it on.
    static let permissionNote: [String: LocalizedStringKey] = [
        "nowplaying": "Asks for Automation to control players",
        "volumekeys": "Asks for Accessibility",
        "downloads": "Asks for access to Downloads",
        "localapi": "Uses a token stored in your Keychain",
    ]

    /// The first sentence of a module summary, so each row stays short.
    static func firstSentence(_ text: String) -> String {
        guard let r = text.range(of: ". ") else { return text }
        return String(text[..<r.lowerBound]) + "."
    }

    static func languageName(_ l: AppLanguage) -> LocalizedStringKey {
        switch l { case .system: "System"; case .english: "English"; case .french: "Français" }
    }

    static func shapeName(_ s: IslandStyle) -> LocalizedStringKey {
        switch s { case .automatic: "Automatic"; case .notch: "Notch"; case .pill: "Pill" }
    }
}
