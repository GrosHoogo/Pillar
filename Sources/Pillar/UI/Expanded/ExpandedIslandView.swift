import PillarCore
import SwiftUI

enum IslandTab: String, CaseIterable, Identifiable {
    case home, music, activity, clipboard
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .music: "music.note"
        case .activity: "shippingbox.fill"
        case .clipboard: "doc.on.clipboard"
        }
    }
    var title: LocalizedStringKey {
        switch self {
        case .home: "Home"
        case .music: "Music"
        case .activity: "Activity"
        case .clipboard: "Clipboard"
        }
    }
}

/// Expanded island: tab bar and actions flank the notch, content below.
struct ExpandedIslandView: View {
    let viewModel: IslandViewModel

    var body: some View {
        let headerHeight = viewModel.notch?.height ?? IslandGeometry.virtualNotch.height
        let notchWidth = viewModel.notch?.width ?? IslandGeometry.virtualNotch.width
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
                            if selected { Text(tab.title).font(.system(size: 13, weight: .semibold)) }
                        }
                        .padding(.horizontal, selected ? 14 : 11).frame(height: 30)
                        .modifier(TabBackground(selected: selected))
                        .overlay(alignment: .bottomTrailing) {
                            if tab == .activity, viewModel.activities.count > 0 {
                                Text("\(viewModel.activities.count)").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.75))
                                    .offset(x: -2, y: 4)
                            }
                        }
                        .foregroundStyle(selected ? .white : .white.opacity(0.65))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(tab.title))
                }
                plainButton("gearshape.fill", "Settings") { viewModel.openSettings() }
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
                iconButton(viewModel.micMuted == true ? "mic.slash.fill" : "mic.fill", "Mute microphone",
                           tint: viewModel.micMuted == true ? .red : nil) { viewModel.toggleMicrophone() }
                iconButton(viewModel.outputMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", "Mute sound",
                           tint: viewModel.outputMuted ? .red : nil) { viewModel.toggleOutputMute() }
                iconButton("cup.and.saucer.fill", "Keep Mac awake",
                           tint: viewModel.keepAwake.isOn ? .orange : nil) { viewModel.toggleKeepAwake() }
                iconButton(viewModel.keepOpen ? "pin.fill" : "pin", "Keep open",
                           tint: viewModel.keepOpen ? .blue : nil) { viewModel.keepOpen.toggle() }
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
        case .activity: ActivityTab(viewModel: viewModel)
        case .clipboard: ClipboardTab(viewModel: viewModel)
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
                Card(title: "Now Playing", systemImage: "music.note") { NowPlayingCard(store: store, track: track, compact: true) }
                    .frame(width: 300)
                LyricsPanel(viewModel: viewModel, track: track)
            }
        } else {
            Card(title: "Music", systemImage: "music.note") {
                Text("Nothing is playing in Apple Music or Spotify.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
            }
        }
    }
}

/// Synced lyrics (opt-in; fetched from lrclib.net).
struct LyricsPanel: View {
    let viewModel: IslandViewModel
    let track: NowPlayingTrack

    var body: some View {
        Card(title: "Lyrics", systemImage: "quote.bubble") {
            if !viewModel.settingsStore.settings.showLyrics {
                Text("Show synced lyrics for the current track. This sends the artist, title, album and duration to lrclib.net.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                Button("Show lyrics") { viewModel.settingsStore.update { $0.showLyrics = true } }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 12).padding(.vertical, 6).glassCapsule()
            } else {
                switch viewModel.nowPlaying.lyrics.phase {
                case .off, .loading:
                    ProgressView().controlSize(.small)
                case .notFound:
                    Text("No synced lyrics found for this track.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                case .loaded(let lines):
                    lyricsList(lines)
                }
            }
        }
    }

    private func lyricsList(_ lines: [LyricLine]) -> some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            let position = track.currentPosition(at: ctx.date)
            let current = position.flatMap { LRCParser.currentIndex(in: lines, at: $0) }
            let center = current ?? 0
            let lower = max(center - 2, 0), upper = min(center + 4, lines.count - 1)
            VStack(alignment: .leading, spacing: 9) {
                ForEach(lower...upper, id: \.self) { i in
                    let isCurrent = i == current
                    Text(lines[i].text.isEmpty ? "♪" : lines[i].text)
                        .font(.system(size: isCurrent ? 18 : 15, weight: .bold))
                        .foregroundStyle(isCurrent ? Color.white : Color.white.opacity(0.35))
                        .lineLimit(1)
                        .animation(Motion.content, value: current)
                }
                if position == nil {
                    Text("Allow controls to sync lyrics with playback.").font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                }
            }
        }
    }
}

struct ActivityTab: View {
    let viewModel: IslandViewModel

    var body: some View {
        let items = viewModel.activities.activities.filter { $0.id != NowPlayingModule.activityID }
        Card(title: "Activity", systemImage: "bolt.fill") {
            if items.isEmpty {
                Text("Nothing running right now.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
            } else {
                ForEach(items.prefix(4)) { a in
                    ActivityRow(activity: a) { viewModel.activities.perform(actionID: $0.id, on: a.id) }
                }
            }
        }
    }
}

struct ClipboardTab: View {
    let viewModel: IslandViewModel

    var body: some View {
        Card(title: "Clipboard", systemImage: "doc.on.clipboard") {
            if !viewModel.clipboardEnabled() {
                Text("Clipboard history is off. Turn it on in Settings › Modules; Pillar then remembers what you copy (password managers are skipped).")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
            } else {
                let items = viewModel.clipboard.results().prefix(4)
                if items.isEmpty {
                    Text("Nothing copied yet.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                }
                ForEach(Array(items)) { item in
                    Button { viewModel.copyClipboardItem(item) } label: {
                        HStack {
                            Image(systemName: item.kind == .image ? "photo" : "text.alignleft").frame(width: 18)
                            Text(item.kind == .image ? item.text : String(item.text.prefix(90)).replacingOccurrences(of: "\n", with: " ⏎ "))
                                .lineLimit(1).font(.system(size: 12))
                            Spacer(minLength: 0)
                            Text("Copy").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                        }
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

/// Selected tab gets a glass capsule; unselected tabs stay flat.
private struct TabBackground: ViewModifier {
    let selected: Bool
    func body(content: Content) -> some View {
        if selected { content.glassCapsule(tint: .white.opacity(0.18), interactive: false) } else { content }
    }
}
