import SwiftUI

/// Visual state change when playback pauses or resumes: the artwork shrinks, loses color and dims while
/// paused, then springs back (with a small overshoot) on resume. Honors Reduce Motion.
struct PlaybackLook: ViewModifier {
    let isPlaying: Bool
    /// How far the artwork shrinks while paused.
    var pausedScale: CGFloat = 0.86

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPlaying ? 1 : pausedScale)
            .saturation(isPlaying ? 1 : 0.25)
            .brightness(isPlaying ? 0 : -0.12)
            .animation(Self.animation(playing: isPlaying), value: isPlaying)
    }

    private static func animation(playing: Bool) -> Animation {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { return .easeInOut(duration: 0.15) }
        // Resume pops back with a little bounce; pausing settles smoothly.
        return playing ? .spring(response: 0.5, dampingFraction: 0.52) : .spring(response: 0.42, dampingFraction: 0.85)
    }
}

extension View {
    func playbackLook(isPlaying: Bool, pausedScale: CGFloat = 0.86) -> some View {
        modifier(PlaybackLook(isPlaying: isPlaying, pausedScale: pausedScale))
    }
}

/// Play/pause glyph that morphs between the two symbols and bounces when it changes.
struct PlayPauseGlyph: View {
    let isPlaying: Bool
    var size: CGFloat

    var body: some View {
        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
            .font(.system(size: size, weight: .bold))
            .contentTransition(.symbolEffect(.replace.downUp))
            .symbolEffect(.bounce, value: isPlaying)
    }
}
