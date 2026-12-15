import PillarCore
import SwiftUI

/// Circular progress ring (or a plain icon when progress is indeterminate).
struct ActivityGlyph: View {
    let activity: Activity
    var size: CGFloat = 18

    var body: some View {
        ZStack {
            if let progress = activity.progress {
                Circle().stroke(.white.opacity(0.18), lineWidth: 2)
                Circle().trim(from: 0, to: progress)
                    .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(Motion.content, value: progress)
            }
            Image(systemName: activity.iconSystemName)
                .font(.system(size: size * (activity.progress == nil ? 0.8 : 0.5), weight: .semibold))
                .foregroundStyle(tint)
        }
        .frame(width: size, height: size)
        .accessibilityLabel(activity.title)
    }

    private var tint: Color {
        switch activity.state {
        case .failed: .red
        case .completed: .green
        case .paused: .yellow
        case .active: .white
        }
    }
}

/// Compact layout: indicators flank the notch (leading = top activity, trailing = others).
/// A playing track shows its artwork on the left and an animated waveform on the right.
struct CompactActivityView: View {
    let activities: [Activity]
    let notch: CGSize?
    let nowPlaying: NowPlayingStore

    private var isMusicFirst: Bool { activities.first?.id == NowPlayingModule.activityID }

    var body: some View {
        HStack(spacing: 0) {
            if let first = activities.first {
                if isMusicFirst { ArtworkThumb(store: nowPlaying, size: 22) } else { ActivityGlyph(activity: first) }
            }
            Spacer(minLength: (notch?.width ?? 0))
            HStack(spacing: 6) {
                if isMusicFirst {
                    Image(systemName: "waveform")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                        .symbolEffect(.variableColor.iterative, isActive: nowPlaying.track?.isPlaying == true)
                }
                ForEach(activities.dropFirst().prefix(3)) { ActivityGlyph(activity: $0, size: 16) }
                if activities.count == 1, !isMusicFirst, let p = activities.first?.progress {
                    Text(p, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.8))
                } else if activities.count > 4 {
                    Text("+\(activities.count - 4)").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity)
    }
}

struct ArtworkThumb: View {
    let store: NowPlayingStore
    var size: CGFloat

    var body: some View {
        Group {
            if let image = store.artwork {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                ZStack { Color.white.opacity(0.15); Image(systemName: "music.note").font(.system(size: size * 0.5)).foregroundStyle(.white.opacity(0.7)) }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }
}

/// Small media card: shown briefly when the track changes and while hovering the island during playback.
struct MediaBannerView: View {
    let store: NowPlayingStore
    let notch: CGSize?

    var body: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: (notch?.height ?? 32) + 4)
            if let track = store.track {
                VStack(spacing: 9) {
                    HStack(alignment: .top, spacing: 12) {
                        ArtworkThumb(store: store, size: 50)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                            Text(track.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                        }
                        .padding(.top, 5)
                        Spacer(minLength: 0)
                        Image(systemName: "waveform")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                            .symbolEffect(.variableColor.iterative, isActive: track.isPlaying)
                            .padding(.top, 6)
                    }
                    progress(track)
                    ZStack {
                        HStack(spacing: 30) {
                            control("backward.fill", "Previous", .previous, size: 20)
                            control(track.isPlaying ? "pause.fill" : "play.fill", track.isPlaying ? "Pause" : "Play", .playPause, size: 28)
                            control("forward.fill", "Next", .next, size: 20)
                        }
                        HStack {
                            if store.controlsBlocked {
                                Button("Allow control") { store.openAutomationSettings() }
                                    .buttonStyle(.plain).font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.orange)
                            }
                            Spacer()
                            Button { Self.openSoundSettings() } label: {
                                Image(systemName: OutputVolume.deviceSymbol())
                                    .font(.system(size: 14)).foregroundStyle(.white.opacity(0.55))
                            }
                            .buttonStyle(.plain).accessibilityLabel(Text("Audio output"))
                        }
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .padding(.bottom, 14)
            }
        }
    }

    private static func openSoundSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension") { NSWorkspace.shared.open(url) }
    }

    @ViewBuilder
    private func progress(_ track: NowPlayingTrack) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            if let p = track.progress(at: ctx.date), let d = track.duration {
                let elapsed = d * p
                HStack(spacing: 8) {
                    Text(format(elapsed))
                    ThinProgress(level: p)
                    Text(format(max(d - elapsed, 0)))
                }
                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.5))
            } else {
                Color.clear.frame(height: 10)
            }
        }
    }

    private func format(_ t: TimeInterval) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }

    private func control(_ symbol: String, _ label: String, _ command: PlayerCommand, size: CGFloat) -> some View {
        Button { store.send(command) } label: {
            Image(systemName: symbol).font(.system(size: size, weight: .bold))
                .frame(width: 44, height: 34).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

/// Slim progress bar: light fill on a dim track.
struct ThinProgress: View {
    let level: Double
    @Environment(\.themePalette) private var palette

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.22))
                Capsule().fill(palette.accent.opacity(0.9)).frame(width: max(geo.size.width * level, 4))
            }
        }
        .frame(height: 4)
    }
}

struct NoticeView: View {
    let notice: IslandNotice
    let notch: CGSize?

    var body: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: notch?.height ?? 32)
            HStack(spacing: 12) {
                Image(systemName: notice.systemImage).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 34, height: 34).glassCircle()
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.tr(notice.title)).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    if let level = notice.level {
                        GaugeBar(level: level)
                    } else if let s = notice.subtitle {
                        Text(L10n.tr(s)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if let level = notice.level {
                    Text(level, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .padding(.horizontal, 18)
            .frame(maxHeight: .infinity)
        }
    }
}

/// Horizontal gauge used by HUD notices.
struct GaugeBar: View {
    let level: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Color.clear.glassCapsule(interactive: false)
                Capsule()
                    .fill(LinearGradient(colors: [.white, .white.opacity(0.8)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(geo.size.width * level, 8))
                    .padding(2)
                    .animation(Motion.content, value: level)
            }
        }
        .frame(height: 10)
        .accessibilityValue(Text(level, format: .percent.precision(.fractionLength(0))))
    }
}

struct ActivityRow: View {
    let activity: Activity
    var onAction: ((ActivityAction) -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            ActivityGlyph(activity: activity, size: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.tr(activity.title)).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                if let s = activity.subtitle {
                    Text(L10n.tr(s)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if let p = activity.progress, activity.actions.isEmpty {
                Text(p, format: .percent.precision(.fractionLength(0)))
                    .font(.system(size: 12, weight: .medium).monospacedDigit()).foregroundStyle(.white.opacity(0.75))
            }
            ForEach(activity.actions) { action in
                Button { onAction?(action) } label: {
                    Image(systemName: action.systemImage ?? "circle")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .glassCircle()
                        .foregroundStyle(action.isDestructive ? Color.red : .white)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr(action.title))
            }
        }
    }
}

