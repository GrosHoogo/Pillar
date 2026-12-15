import AppKit
import PillarCore
import SwiftUI

/// Borderless, non-activating floating panel. It never becomes key or main, so it
/// cannot steal keyboard focus from the frontmost app.
final class IslandPanel: NSPanel {
    init(frame: CGRect) {
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        animationBehavior = .none
        title = "Pillar Island"
    }

    /// Only true while the user is typing in a field inside the island (e.g. clipboard search).
    var allowsKeyboardInput = false
    override var canBecomeKey: Bool { allowsKeyboardInput }
    override var canBecomeMain: Bool { false }

    /// Allow the panel to sit over the menu bar / notch area.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Hosting view that reports pointer enter/exit even while the app is inactive.
final class IslandHostingView<Content: View>: NSHostingView<Content> {
    var onHoverChanged: ((Bool) -> Void)?
    /// Reports every primary click with its click count.
    var onClick: ((Int) -> Void)?
    /// Called for each recognized two-finger swipe.
    var onSwipe: ((SwipeRecognizer.Direction) -> Void)?
    /// Provides the current travel threshold; `nil` disables swipe recognition.
    var swipeThreshold: (() -> Double?)?
    private var recognizer = SwipeRecognizer(threshold: 55)

    required init(rootView: Content) {
        super.init(rootView: rootView)
        sizingOptions = []
        safeAreaRegions = []
    }

    @MainActor required dynamic init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onHoverChanged?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChanged?(false) }
    override func mouseDown(with event: NSEvent) {
        onClick?(event.clickCount)
        super.mouseDown(with: event)
    }

    /// Observes trackpad swipes without consuming them, so SwiftUI scroll views keep working.
    override func scrollWheel(with event: NSEvent) {
        defer { super.scrollWheel(with: event) }
        // Trackpad only: a mouse wheel never counts, and neither does inertia after the fingers lift.
        guard event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty,
              let threshold = swipeThreshold?() else { return }
        if event.phase.contains(.began) || event.phase.contains(.mayBegin) { recognizer.begin() }
        if event.phase.contains(.ended) || event.phase.contains(.cancelled) { recognizer.end(); return }
        recognizer.threshold = threshold
        // Normalize to finger direction regardless of the "natural scrolling" preference.
        let sign: Double = event.isDirectionInvertedFromDevice ? 1 : -1
        if let direction = recognizer.add(dx: Double(event.scrollingDeltaX) * sign,
                                          dy: Double(event.scrollingDeltaY) * sign,
                                          at: event.timestamp) {
            onSwipe?(direction)
        }
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
