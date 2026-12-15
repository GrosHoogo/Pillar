import PillarCore
import SwiftUI

enum IslandTab: String, CaseIterable, Identifiable {
    case home, music, clipboard, settings
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .music: "music.note"
        case .clipboard: "doc.on.clipboard"
        case .settings: "gearshape.fill"
        }
    }
    var title: LocalizedStringKey {
        switch self {
        case .home: "Home"
        case .music: "Music"
        case .clipboard: "Clipboard"
        case .settings: "Settings"
        }
    }
}

/// Expanded island: tab bar and actions flank the notch, content below.
struct ExpandedIslandView: View {
    let viewModel: IslandViewModel

    var body: some View {
        if viewModel.onboardingActive {
            OnboardingView(viewModel: viewModel)
        } else {
            dashboard
        }
    }

    @ViewBuilder
    private var dashboard: some View {
        let layout = viewModel.layoutNotch
        let headerHeight = layout?.height ?? IslandGeometry.virtualNotch.height
        let notchWidth = viewModel.isPill ? 16 : (layout?.width ?? IslandGeometry.virtualNotch.width)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                tabBar.frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: notchWidth)
                actions.frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 14)
            .frame(height: headerHeight + 12)

            content
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
                .padding(.top, 6)
        }
    }

    private var tabBar: some View {
        GlassGroup(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(IslandTab.allCases) { tab in
                    let selected = viewModel.tab == tab
                    Button { withAnimation(Motion.content) { viewModel.tab = tab } } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tab.symbol).font(.system(size: 13, weight: .semibold))
                            if selected { Text(tab.title).font(.system(size: 13, weight: .semibold)).lineLimit(1).fixedSize() }
                        }
                        .padding(.horizontal, selected ? 14 : 11).frame(height: 30)
                        .modifier(TabBackground(selected: selected))
                        .foregroundStyle(selected ? .white : .white.opacity(0.65))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(tab.title))
                }
                plainButton("square.grid.2x2", "Command palette") { viewModel.openPalette() }
            }
            .padding(3)
            .glassCapsule(interactive: false)
        }
    }

    private func plainButton(_ symbol: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                .frame(width: 34, height: 30).foregroundStyle(.white.opacity(0.65)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    private var actions: some View {
        GlassGroup(spacing: 8) {
            HStack(spacing: 8) {
                iconButton("timer", "Start a focus session") { viewModel.startFocus() }
                let micMuted = viewModel.micMuted == true && !GlassRendering.flat       // README renders show neutral buttons
                let outputMuted = viewModel.outputMuted && !GlassRendering.flat
                iconButton(micMuted ? "mic.slash.fill" : "mic.fill", "Mute microphone",
                           tint: micMuted ? .red : nil) { viewModel.toggleMicrophone() }
                iconButton(outputMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", "Mute sound",
                           tint: outputMuted ? .red : nil) { viewModel.toggleOutputMute() }
                iconButton("chevron.up", "Collapse") { viewModel.forceCollapse() }
            }
        }
    }

    private func iconButton(_ symbol: String, _ label: LocalizedStringKey, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                .frame(width: 34, height: 34).glass(in: Circle(), tint: tint?.opacity(0.55), interactive: true)
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.tab {
        case .home: HomeTab(viewModel: viewModel)
        case .music: MusicTab(viewModel: viewModel)
        case .clipboard: ClipboardTab(viewModel: viewModel)
        case .settings: SettingsTab(viewModel: viewModel)
        }
    }
}

struct HomeTab: View {
    let viewModel: IslandViewModel

    var body: some View {
        HStack(spacing: 10) {
            WeatherCard(store: viewModel.weather)
            VStack(spacing: 10) {
                CalendarCard(store: viewModel.calendar)
                TimerCard(engine: viewModel.timers, start: viewModel.startTimer, startFocus: viewModel.startFocus)
            }
            VStack(spacing: 10) {
                SystemCard(sampler: viewModel.system)
                ClaudeUsageCard(loader: viewModel.claudeUsage)
            }
        }
    }
}

struct MusicTab: View {
    let viewModel: IslandViewModel

    var body: some View {
        let store = viewModel.nowPlaying
        if let track = store.track {
            HStack(spacing: 10) {
                NowPlayingCard(store: store, track: track, layout: .large)
                    .padding(16)
                    .frame(width: 310)
                    .frame(maxHeight: .infinity)
                    .glassCard(cornerRadius: 20)
                LyricsPanel(viewModel: viewModel, track: track)
            }
        } else {
            Card(title: "Music", systemImage: "music.note") {
                Text("Nothing is playing in Apple Music or Spotify.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
            }
        }
    }
}

/// Synced lyrics (opt-in; fetched from lrclib.net). The current line sits in the vertical and horizontal
/// center, with the lines around it fading out symmetrically.
struct LyricsPanel: View {
    let viewModel: IslandViewModel
    let track: NowPlayingTrack

    /// Lines shown on each side of the current one.
    private static let reach = 3

    var body: some View {
        Group {
            if !viewModel.settingsStore.settings.showLyrics {
                message("Show synced lyrics for the current track. This sends the artist, title, album and duration to lrclib.net.") {
                    Button("Show lyrics") { viewModel.settingsStore.update { $0.showLyrics = true } }
                        .buttonStyle(.plain).font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 16).padding(.vertical, 8).glassCapsule()
                }
            } else {
                switch viewModel.nowPlaying.lyrics.phase {
                case .off, .loading:
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                case .notFound:
                    message("No synced lyrics found for this track.") { EmptyView() }
                case .loaded(let lines):
                    lyricsList(lines)
                }
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(track.isPlaying ? 1 : 0.55)
        .animation(Motion.content, value: track.isPlaying)
        .glassCard(cornerRadius: 20)
        .foregroundStyle(.white)
    }

    private func message<Action: View>(_ text: LocalizedStringKey, @ViewBuilder action: () -> Action) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "quote.bubble").font(.system(size: 26)).foregroundStyle(.white.opacity(0.4))
            Text(text).font(.system(size: 13)).foregroundStyle(.white.opacity(0.65)).multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            action()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func lyricsList(_ lines: [LyricLine]) -> some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            let position = track.currentPosition(at: ctx.date)
            let current = position.flatMap { LRCParser.currentIndex(in: lines, at: $0) }
            let center = current ?? 0
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ForEach(-Self.reach...Self.reach, id: \.self) { offset in
                    slot(lines, index: center + offset, offset: offset, isCurrent: current != nil && offset == 0)
                }
                Spacer(minLength: 0)
                if position == nil {
                    Text("Allow controls to sync lyrics with playback.").font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45)).padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// One fixed-height row, so the current line stays centered even near the start or end of the song.
    @ViewBuilder
    private func slot(_ lines: [LyricLine], index: Int, offset: Int, isCurrent: Bool) -> some View {
        let height: CGFloat = offset == 0 ? 60 : 42
        Group {
            if lines.indices.contains(index) {
                Text(lines[index].text.isEmpty ? "♪" : lines[index].text)
                    .font(.system(size: isCurrent ? 22 : 16, weight: .bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(.white.opacity(isCurrent ? 1 : max(0.5 - 0.15 * Double(abs(offset) - 1), 0.12)))
                    .animation(Motion.content, value: isCurrent)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
    }
}

/// Selected tab gets a glass capsule; unselected tabs stay flat.
private struct TabBackground: ViewModifier {
    let selected: Bool
    @Environment(\.themePalette) private var palette
    func body(content: Content) -> some View {
        if selected { content.glassCapsule(tint: palette.accent.opacity(0.22), interactive: false) } else { content }
    }
}
