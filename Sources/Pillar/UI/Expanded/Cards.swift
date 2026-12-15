import PillarCore
import SwiftUI

/// Rounded dark card with an icon + title header.
struct Card<Content: View>: View {
    let title: LocalizedStringKey
    let systemImage: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
            content
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassCard(cornerRadius: 20)
        .foregroundStyle(.white)
    }
}

struct CalendarCard: View {
    let store: CalendarStore

    var body: some View {
        Card(title: "Calendar", systemImage: "calendar") {
            switch store.access {
            case .unknown:
                Text("See your next events here.").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                Button("Allow calendar access") { store.requestAccess() }
                    .buttonStyle(.plain).font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .glassCapsule()
            case .denied:
                Text("Calendar access is off. Enable it in System Settings › Privacy & Security › Calendars.")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
            case .granted:
                if store.events.isEmpty {
                    Text("No more events soon").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                } else {
                    TimelineView(.periodic(from: .now, by: 30)) { ctx in
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(store.events.prefix(2)) { event in eventRow(event, now: ctx.date) }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func eventRow(_ e: CalendarStore.Event, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(e.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            if e.isCurrent(at: now) {
                let left = Int(e.end.timeIntervalSince(now) / 60)
                Text("\(left) min left").font(.system(size: 11)).foregroundStyle(.green)
                if GlassRendering.flat {
                    // Offscreen README renders cannot draw ProgressView.
                    ThinProgress(level: now.timeIntervalSince(e.start) / max(e.end.timeIntervalSince(e.start), 1), tint: .green)
                } else {
                    ProgressView(value: now.timeIntervalSince(e.start), total: e.end.timeIntervalSince(e.start))
                        .tint(.green).controlSize(.mini)
                }
            } else {
                Text(e.isAllDay ? "All day" : e.start.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: L10n.locale)))
                    .font(.system(size: 11)).foregroundStyle(.pink)
            }
        }
    }
}

struct TimerCard: View {
    let engine: TimerEngine
    let start: (Int) -> Void
    let startFocus: () -> Void

    var body: some View {
        Card(title: "Timer", systemImage: "timer") {
            if engine.timers.isEmpty {
                Text("--:--").font(.system(size: 22, weight: .light).monospacedDigit()).foregroundStyle(.white.opacity(0.5))
                HStack(spacing: 6) {
                    chip("5m") { start(5) }
                    chip("25m") { start(25) }
                    chip("Focus") { startFocus() }
                }
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(engine.timers.prefix(2)) { t in row(t, now: ctx.date) }
                    }
                }
            }
        }
    }

    private func row(_ t: PillarTimer, now: Date) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text(TimerModule.format(t.remaining(at: now) ?? t.elapsed(at: now)))
                    .font(.system(size: 20, weight: .medium).monospacedDigit())
                Text(L10n.tr(t.label)).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
            }
            Spacer(minLength: 0)
            round(t.isPaused ? "play.fill" : "pause.fill") { t.isPaused ? engine.resume(id: t.id) : engine.pause(id: t.id) }
            round("xmark") { engine.stop(id: t.id) }
        }
    }

    private func round(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold)).frame(width: 22, height: 22)
                .glassCircle()
        }.buttonStyle(.plain)
    }

    private func chip(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .semibold)).padding(.horizontal, 9).padding(.vertical, 4)
                .glassCapsule()
        }.buttonStyle(.plain)
    }
}

struct SystemCard: View {
    let sampler: SystemStatsSampler

    var body: some View {
        Card(title: "System", systemImage: "gauge.with.dots.needle.67percent") {
            Sparkline(values: sampler.cpuHistory).frame(height: 26)
            HStack(spacing: 16) {
                ring("CPU", sampler.cpu, tint: .orange, detail: nil)
                ring("Memory", sampler.memoryFraction, tint: .purple,
                     detail: "\(gb(sampler.memoryUsed)) / \(gb(sampler.memoryTotal)) GB")
            }
        }
    }

    private func gb(_ bytes: UInt64) -> String { (Double(bytes) / 1_073_741_824).formatted(.number.precision(.fractionLength(1))) }

    private func ring(_ name: LocalizedStringKey, _ value: Double, tint: Color, detail: String?) -> some View {
        HStack(spacing: 6) {
            ZStack {
                Circle().stroke(tint.opacity(0.25), lineWidth: 4)
                Circle().trim(from: 0, to: min(max(value, 0), 1)).stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(value, format: .percent.precision(.fractionLength(0))).font(.system(size: 15, weight: .semibold).monospacedDigit())
                Text(name).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                if let detail { Text(detail).font(.system(size: 9)).foregroundStyle(.white.opacity(0.45)) }
            }
        }
    }
}

struct Sparkline: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            Path { p in
                guard values.count > 1 else { return }
                for (i, v) in values.enumerated() {
                    let pt = CGPoint(x: geo.size.width * CGFloat(i) / CGFloat(values.count - 1),
                                     y: geo.size.height * (1 - CGFloat(min(max(v, 0), 1))))
                    i == 0 ? p.move(to: pt) : p.addLine(to: pt)
                }
            }
            .stroke(Color.purple, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
    }
}
