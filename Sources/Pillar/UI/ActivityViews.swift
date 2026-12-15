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
struct CompactActivityView: View {
    let activities: [Activity]
    let notch: CGSize?

    var body: some View {
        HStack(spacing: 0) {
            if let first = activities.first { ActivityGlyph(activity: first) }
            Spacer(minLength: (notch?.width ?? 0))
            HStack(spacing: 6) {
                ForEach(activities.dropFirst().prefix(3)) { ActivityGlyph(activity: $0, size: 16) }
                if activities.count == 1, let p = activities.first?.progress {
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

struct NoticeView: View {
    let notice: IslandNotice
    let notch: CGSize?

    var body: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: notch?.height ?? 32)
            HStack(spacing: 12) {
                Image(systemName: notice.systemImage).font(.title3).foregroundStyle(.white)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 4) {
                    Text(notice.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    if let level = notice.level {
                        GaugeBar(level: level)
                    } else if let s = notice.subtitle {
                        Text(s).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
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
                Capsule().fill(.white.opacity(0.18))
                Capsule().fill(.white).frame(width: max(geo.size.width * level, 4))
                    .animation(Motion.content, value: level)
            }
        }
        .frame(height: 5)
        .accessibilityValue(Text(level, format: .percent.precision(.fractionLength(0))))
    }
}

struct ExpandedView: View {
    let activities: [Activity]
    let nowPlaying: NowPlayingStore
    let onAction: (Activity, ActivityAction) -> Void
    let quickActions: [QuickAction]
    let topInset: CGFloat

    var body: some View {
        let others = activities.filter { $0.id != NowPlayingModule.activityID }
        VStack(alignment: .leading, spacing: 10) {
            Spacer().frame(height: max(topInset, 28) - 8)
            if let track = nowPlaying.track {
                NowPlayingCard(store: nowPlaying, track: track)
                ForEach(others.prefix(2)) { a in ActivityRow(activity: a) { onAction(a, $0) } }
                Spacer(minLength: 0)
            } else if others.isEmpty {
                Text("All quiet. Start something:")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.55))
                    .frame(maxWidth: .infinity)
                QuickActionRow(actions: quickActions)
                Spacer(minLength: 0)
            } else {
                ForEach(others.prefix(3)) { a in ActivityRow(activity: a) { onAction(a, $0) } }
                Spacer(minLength: 0)
                QuickActionRow(actions: quickActions)
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 16)
    }
}

struct ActivityRow: View {
    let activity: Activity
    var onAction: ((ActivityAction) -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            ActivityGlyph(activity: activity, size: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(activity.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                if let s = activity.subtitle {
                    Text(s).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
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
                        .background(.white.opacity(0.14), in: Circle())
                        .foregroundStyle(action.isDestructive ? Color.red : .white)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(action.title)
            }
        }
    }
}

struct QuickActionRow: View {
    let actions: [QuickAction]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(actions) { action in
                Button { action.perform() } label: {
                    VStack(spacing: 5) {
                        Image(systemName: action.systemImage).font(.system(size: 16, weight: .medium))
                        Text(action.title).font(.system(size: 10, weight: .medium)).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(action.title)
            }
        }
    }
}
