import PillarCore
import SwiftUI

/// Media card shown in the expanded island: artwork (swipe to skip), metadata, controls, scrubber.
struct NowPlayingCard: View {
    let store: NowPlayingStore
    let track: NowPlayingTrack
    var compact = false

    @State private var scrubValue: Double?

    var body: some View {
        Group {
            if compact { compactLayout } else { wideLayout }
        }
        .foregroundStyle(.white)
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
                artwork
                titles
                Spacer(minLength: 0)
                controls
            }
            progressSection
        }
    }

    private var compactLayout: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) { artwork; titles }
            HStack { Spacer(minLength: 0); controls; Spacer(minLength: 0) }
            progressSection
        }
    }

    private var artwork: some View {
        Group {
            if let image = store.artwork {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                ZStack { Color.white.opacity(0.1); Image(systemName: "music.note").foregroundStyle(.white.opacity(0.5)) }
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .scaleEffect(track.isPlaying ? 1 : 0.92)
        .animation(Motion.content, value: track.isPlaying)
        .gesture(DragGesture(minimumDistance: 20).onEnded { value in
            if value.translation.width < -40 { store.send(.next) }
            else if value.translation.width > 40 { store.send(.previous) }
        })
        .accessibilityLabel("Album artwork. Swipe to change track.")
    }

    private var controls: some View {
        HStack(spacing: 14) {
            button("backward.fill", "Previous") { store.send(.previous) }
            button(track.isPlaying ? "pause.fill" : "play.fill", track.isPlaying ? "Pause" : "Play", size: 20) { store.send(.playPause) }
            button("forward.fill", "Next") { store.send(.next) }
        }
        .disabled(store.automation == .denied)
    }

    private func button(_ symbol: String, _ label: String, size: CGFloat = 15, action: @escaping () -> Void) -> some View {
        Button { ensureControl(action) } label: { Image(systemName: symbol).font(.system(size: size)) }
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
                Slider(value: Binding(get: { scrubValue ?? live }, set: { scrubValue = $0 }), in: 0...1) { editing in
                    if !editing, let v = scrubValue { store.send(.seek(v * duration)); scrubValue = nil }
                }
                .controlSize(.mini)
                .disabled(duration == 0 || store.automation != .granted)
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
