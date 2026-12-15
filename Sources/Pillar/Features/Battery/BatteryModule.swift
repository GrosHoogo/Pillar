import Foundation
import IOKit.ps
import PillarCore

/// Battery HUDs (plug/unplug, low, critical, full) driven by IOKit power-source notifications — no polling.
@MainActor
final class BatteryModule: PillarModule {
    let descriptor = ModuleDescriptor(
        id: "battery", name: "Battery", systemImage: "battery.100",
        summary: "Shows charging, low-battery and fully-charged alerts. Requires a Mac with a battery.")

    private static let lowActivityID = "battery.low"
    private var context: ModuleContext?
    private var detector = BatteryEventDetector()
    private var source: CFRunLoopSource?

    func start(context: ModuleContext) {
        self.context = context
        detector = BatteryEventDetector()
        let callback: IOPowerSourceCallbackType = { ctx in
            guard let ctx else { return }
            let module = Unmanaged<BatteryModule>.fromOpaque(ctx).takeUnretainedValue()
            MainActor.assumeIsolated { module.refresh() }
        }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        guard let src = IOPSNotificationCreateRunLoopSource(callback, ctx)?.takeRetainedValue() else { return }
        source = src
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
        refresh()
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode) }
        source = nil
        context?.activities.end(id: Self.lowActivityID)
        context = nil
    }

    private func refresh() {
        guard let context, let snapshot = Self.readSnapshot() else { return }
        for event in detector.ingest(snapshot) {
            switch event {
            case .pluggedIn:
                context.presentNotice(IslandNotice(
                    title: snapshot.isFullyCharged ? "Fully charged" : "Charging",
                    systemImage: "bolt.fill", level: Double(snapshot.percent) / 100))
            case .unplugged:
                context.presentNotice(IslandNotice(
                    title: "On battery", systemImage: Self.symbol(for: snapshot.percent),
                    level: Double(snapshot.percent) / 100))
            case .fullyCharged:
                context.presentNotice(IslandNotice(
                    title: "Fully charged", subtitle: "You can unplug", systemImage: "battery.100.bolt", level: 1))
            case .low(let p), .critical(let p):
                context.activities.upsert(Activity(
                    id: Self.lowActivityID, title: "Low battery", subtitle: L10n.tr("%lld%% remaining", p),
                    iconSystemName: "battery.0percent", progress: Double(p) / 100, priority: .critical))
            case .recovered:
                context.activities.end(id: Self.lowActivityID)
            }
        }
    }

    private static func symbol(for percent: Int) -> String {
        switch percent {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }

    /// Reads the internal battery, or `nil` on Macs without one.
    private static func readSnapshot() -> BatterySnapshot? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType,
                  let current = d[kIOPSCurrentCapacityKey] as? Int,
                  let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            return BatterySnapshot(
                percent: Int((Double(current) / Double(max) * 100).rounded()),
                isOnACPower: (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue,
                isCharging: (d[kIOPSIsChargingKey] as? Bool) ?? false,
                isFullyCharged: (d[kIOPSIsChargedKey] as? Bool) ?? false)
        }
        return nil
    }
}
