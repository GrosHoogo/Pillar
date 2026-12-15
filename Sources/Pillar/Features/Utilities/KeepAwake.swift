import Foundation
import IOKit.pwr_mgt
import Observation

/// Prevents display/idle sleep with a public IOKit power assertion while switched on.
@MainActor
@Observable
final class KeepAwake {
    private(set) var isOn = false
    @ObservationIgnored private var assertionID = IOPMAssertionID(0)

    @discardableResult
    func toggle() -> Bool {
        if isOn {
            IOPMAssertionRelease(assertionID)
            isOn = false
        } else {
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Pillar Keep Awake" as CFString, &assertionID)
            isOn = result == kIOReturnSuccess
        }
        return isOn
    }
}
