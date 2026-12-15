import PillarCore
import SwiftUI

/// Media card shown in the expanded island: artwork (swipe to skip), metadata, controls, scrubber.
struct NowPlayingCard: View {
    let store: NowPlayingStore
    let track: NowPlayingTrack
    enum Layout { case wide, compact, large }
    var layout: Layout = .wide

    @State private var scrubValue: Double?

    var body: some View {
        Group {
            switch layout {
            case .wide: wideLayout
            case .compact: compactLayout
            case .large: largeLayout
            }
        }
        .foregroundStyle(.white)
    }

    /// Tall player: big square artwork on top, then title, progress and large controls.
    private var largeLayout: some View {
        VStack(spacing: 10) {
            artwork(size: nil)
            VStack(spacing: 2) {
                Text(track.title).font(.system(size: 17, weight: .bold)).lineLimit(1)
                Text(track.artist).font(.system(size: 13)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            progressSection
            controls(spacing: 30, playSize: 30, sideSize: 20)
        }
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(track.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
            Text(track.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
        }
    }

    private var wideLayout: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                artwork(size: 52)
                titles
                Spacer(minLength: 0)
                controls
            }
            progressSection
        }
    }

    private var compactLayout: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) { artwork(size: 52); titles }
            HStack { Spacer(minLength: 0); controls; Spacer(minLength: 0) }
            progressSection
        }
    }

    /// Album art. `size == nil` fills the available space as a square (large layout).
    @ViewBuilder
    private func artwork(size: CGFloat?) -> some View {
        let radius: CGFloat = size == nil ? 16 : 10
        let art = Group {
            if let image = store.artwork {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                ZStack { Color.white.opacity(0.1); Image(systemName: "music.note").font(.system(size: size == nil ? 40 : 18)).foregroundStyle(.white.opacity(0.5)) }
            }
        }
        Group {
            if let size {
                art.frame(width: size, height: size)
            } else {
                // A square that takes the largest size the space allows.
                Color.clear.aspectRatio(1, contentMode: .fit)
                    .overlay(art)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .shadow(color: .black.opacity(size == nil ? 0.35 : 0), radius: 12, y: 6)
        .playbackLook(isPlaying: track.isPlaying, pausedScale: size == nil ? 0.82 : 0.9)
        .gesture(DragGesture(minimumDistance: 20).onEnded { value in
            if value.translation.width < -40 { store.send(.next) }
            else if value.translation.width > 40 { store.send(.previous) }
        })
        .accessibilityLabel("Album artwork. Swipe to change track.")
    }

    private var controls: some View { controls(spacing: 14, playSize: 20, sideSize: 15) }

    private func controls(spacing: CGFloat, playSize: CGFloat, sideSize: CGFloat) -> some View {
        HStack(spacing: spacing) {
            button("backward.fill", "Previous", size: sideSize) { store.send(.previous) }
            button(track.isPlaying ? "pause.fill" : "play.fill", track.isPlaying ? "Pause" : "Play", size: playSize) { store.send(.playPause) }
            button("forward.fill", "Next", size: sideSize) { store.send(.next) }
        }
        .disabled(store.automation == .denied)
    }

    private func button(_ symbol: String, _ label: String, size: CGFloat = 15, action: @escaping () -> Void) -> some View {
        Button { ensureControl(action) } label: {
            if symbol == "pause.fill" || symbol == "play.fill" {
                PlayPauseGlyph(isPlaying: symbol == "pause.fill", size: size)
            } else {
                Image(systemName: symbol).font(.system(size: size))
            }
        }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }

    /// First control tap asks macOS for Automation permission, then performs the action.
    private func ensureControl(_ action: () -> Void) {
        if store.automation != .granted { store.requestControlPermission() }
        if store.automation == .granted { action() }
    }

    /// Progress is shown whenever the player reports a position (Spotify does); scrubbing needs Automation.
    @ViewBuilder
    private var progressSection: some View {
        if store.automation == .granted || track.position != nil { scrubber }
        if store.automation != .granted { permissionHint }
    }

    private var scrubber: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let duration = track.duration ?? 0
            let live = track.progress(at: context.date) ?? 0
            HStack(spacing: 8) {
                Text(format(track.currentPosition(at: context.date) ?? 0)).font(.system(size: 10).monospacedDigit())
                if GlassRendering.flat {
                    ThinProgress(level: live)   // offscreen README renders cannot draw Slider
                } else {
                    Slider(value: Binding(get: { scrubValue ?? live }, set: { scrubValue = $0 }), in: 0...1) { editing in
                        if !editing, let v = scrubValue { store.send(.seek(v * duration)); scrubValue = nil }
                    }
                    .controlSize(.mini)
                    .disabled(duration == 0 || store.automation != .granted)
                }
                Text(format(duration)).font(.system(size: 10).monospacedDigit())
            }
            .foregroundStyle(.white.opacity(0.7))
        }
    }

    @ViewBuilder
    private var permissionHint: some View {
        if store.automation == .denied {
            Text("Controls are off. Allow Pillar to control \(track.source.appName) in System Settings › Privacy & Security › Automation.")
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
        } else {
            Button("Enable controls & progress…") { store.requestControlPermission() }
                .buttonStyle(.plain).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.7))
        }
    }

    private func format(_ t: TimeInterval) -> String {
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
