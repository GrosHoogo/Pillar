import AppKit
import PillarCore
import SwiftUI

struct WeatherCard: View {
    let store: WeatherStore

    var body: some View {
        Card(title: "Weather", systemImage: "cloud.sun") {
            switch store.phase {
            case .off:
                Text("Show the forecast for where you are. This uses your approximate location and sends it, rounded to about 1 km, to open-meteo.com.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                pill("Enable weather") { store.enable() }
            case .locating, .loading:
                ProgressView().controlSize(.small)
            case .denied:
                Text("Location access is off. Allow Pillar in System Settings › Privacy & Security › Location Services.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                pill("Open Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
                        NSWorkspace.shared.open(url)
                    }
                }
            case .failed:
                Text("The forecast couldn't be loaded.").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                pill("Try again") { store.enable() }
            case .loaded(let f, let place):
                forecast(f, place: place)
            }
        }
    }

    private func pill(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 5).glassCapsule()
        }.buttonStyle(.plain)
    }

    private func deg(_ v: Double) -> String { "\(Int(v.rounded()))°" }

    @ViewBuilder
    private func forecast(_ f: WeatherForecast, place: String?) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(deg(f.temperature)).font(.system(size: 44, weight: .light))
                Text(LocalizedStringKey(WeatherCode.description(f.code))).font(.system(size: 14, weight: .semibold))
                Text("H:\(deg(f.high)) L:\(deg(f.low))").font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                if let place { Text(place).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)) }
            }
            Spacer(minLength: 0)
            Image(systemName: WeatherCode.symbol(f.code, isDay: f.isDay))
                .symbolRenderingMode(.multicolor).font(.system(size: 30))
        }
        Spacer(minLength: 0)
        HStack(spacing: 0) {
            ForEach(Array(f.hours.enumerated()), id: \.offset) { i, h in
                column(top: i == 0 ? L10n.tr("Now") : h.time.formatted(Date.FormatStyle(locale: L10n.locale, timeZone: f.timeZone).hour()),
                       symbol: WeatherCode.symbol(h.code, isDay: h.isDay), value: deg(h.temperature), low: nil)
            }
        }
        HStack(spacing: 0) {
            ForEach(Array(f.days.enumerated()), id: \.offset) { i, d in
                column(top: i == 0 ? L10n.tr("Today") : d.date.formatted(Date.FormatStyle(locale: L10n.locale, timeZone: f.timeZone).weekday(.abbreviated)),
                       symbol: WeatherCode.symbol(d.code), value: deg(d.high), low: deg(d.low))
            }
        }
    }

    private func column(top: String, symbol: String, value: String, low: String?) -> some View {
        VStack(spacing: 3) {
            Text(top).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.55))
            Image(systemName: symbol).symbolRenderingMode(.multicolor).font(.system(size: 13)).frame(height: 16)
            Text(value).font(.system(size: 12, weight: .semibold))
            if let low { Text(low).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)) }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Claude Code usage from the local logs (`~/.claude/projects`). Token counts only; the 5-hour window is an
/// estimate reconstructed from those logs, and no usage limit is shown because none is available locally.
struct ClaudeUsageCard: View {
    let loader: ClaudeUsageLoader

    var body: some View {
        Card(title: "Claude", systemImage: "sparkles") {
            switch loader.phase {
            case .idle, .loading:
                ProgressView().controlSize(.small)
            case .unavailable(let message):
                Text(message).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
            case .loaded(let s):
                loaded(s)
            }
        }
    }

    private func tokens(_ n: Int) -> String { n.formatted(.number.notation(.compactName).precision(.fractionLength(0...1))) }

    @ViewBuilder
    private func loaded(_ s: UsageSummary) -> some View {
        switch loader.limits {
        case .loaded(let limits):
            limitsBlock(limits)
        default:
            localBlock(s)
            connectRow
        }
        Spacer(minLength: 0)
        HStack(spacing: 14) {
            stat("Today", s.today.total)
            stat("7 days", s.last7Days.total)
            Spacer(minLength: 0)
            bars(s)
        }
    }

    /// Real, provider-reported windows.
    private func limitsBlock(_ l: ClaudeLimits) -> some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            VStack(alignment: .leading, spacing: 7) {
                if let w = l.fiveHour { windowRow("5 h", w, now: ctx.date, long: false) }
                if let w = l.weekly { windowRow("Week", w, now: ctx.date, long: true) }
                if let w = l.weeklyOpus, w.utilization > 0 { windowRow("Opus", w, now: ctx.date, long: true) }
            }
        }
    }

    private func windowRow(_ name: LocalizedStringKey, _ w: LimitWindow, now: Date, long: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(name).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                Text("\(Int(w.utilization.rounded()))%").font(.system(size: 17, weight: .semibold).monospacedDigit())
                Spacer(minLength: 0)
                if let reset = w.resetsAt {
                    Text(Self.resetText(reset, now: now, long: long))
                        .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                }
            }
            ThinProgress(level: w.fraction, tint: w.fraction >= 0.9 ? .red : (w.fraction >= 0.7 ? .orange : nil))
        }
    }

    /// Token counts reconstructed from local logs (an estimate; shown until live limits are connected).
    @ViewBuilder
    private func localBlock(_ s: UsageSummary) -> some View {
        if let block = s.block {
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                let left = max(block.end.timeIntervalSince(ctx.date), 0)
                let fraction = min(max(1 - left / SessionBlock.length, 0), 1)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(tokens(block.usage.total)).font(.system(size: 24, weight: .semibold))
                        Text("tokens · 5 h window").font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                    }
                    ThinProgress(level: fraction)
                    Text("Resets in \(Self.duration(left)) (estimate)")
                        .font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                }
            }
        } else {
            Text("No active 5 h window").font(.system(size: 12, weight: .semibold))
        }
    }

    /// Opt-in prompt, or the reason live limits are not showing.
    @ViewBuilder
    private var connectRow: some View {
        switch loader.limits {
        case .off:
            Button { loader.connectLive() } label: {
                Label("Show real limits", systemImage: "link").font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 9).padding(.vertical, 4).glassCapsule()
            }.buttonStyle(.plain)
        case .loading:
            ProgressView().controlSize(.mini)
        case .problem(let f):
            HStack(spacing: 6) {
                Text(Self.message(for: f)).font(.system(size: 10)).foregroundStyle(.orange).lineLimit(2)
                Button("Retry") { loader.reloadLimits(force: true) }
                    .disabled(loader.blockedUntil.map { $0 > Date() } ?? false)
                    .buttonStyle(.plain).font(.system(size: 10, weight: .semibold))
            }
        case .loaded:
            EmptyView()
        }
    }

    private static func message(for f: ClaudeLimitsClient.Failure) -> LocalizedStringKey {
        switch f {
        case .notSignedIn: "Sign in to Claude Code first."
        case .keychainDenied: "Keychain access was declined."
        case .loginExpired: "Claude login expired: open Claude Code once."
        case .tokenRejected: "Token refused. Check it in Settings."
        case .rateLimited: "Anthropic asked Pillar to slow down. It retries automatically."
        case .unavailable: "Limits unavailable right now."
        }
    }

    private static func resetText(_ date: Date, now: Date, long: Bool) -> String {
        let left = date.timeIntervalSince(now)
        if left <= 0 { return L10n.tr("Resetting…") }
        if long && left > 86_400 {
            return L10n.tr("Resets") + " " + date.formatted(Date.FormatStyle(locale: L10n.locale).weekday(.abbreviated).hour().minute())
        }
        return L10n.tr("Resets in") + " " + duration(left)
    }

    private func stat(_ name: LocalizedStringKey, _ n: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tokens(n)).font(.system(size: 13, weight: .semibold))
            Text(name).font(.system(size: 9)).foregroundStyle(.white.opacity(0.5))
        }
    }

    private func bars(_ s: UsageSummary) -> some View {
        let peak = max(s.days.map(\.usage.total).max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 2) {
            ForEach(s.days) { d in
                RoundedRectangle(cornerRadius: 1.5).fill(Color.orange.opacity(0.85))
                    .frame(width: 5, height: max(CGFloat(d.usage.total) / CGFloat(peak) * 24, 2))
            }
        }
        .frame(height: 24, alignment: .bottom)
    }

    private static func duration(_ seconds: TimeInterval) -> String {
        let m = Int(seconds / 60)
        return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
    }
}
