import XCTest
@testable import PillarCore

final class IslandStateMachineTests: XCTestCase {
    private func settle(_ m: inout IslandStateMachine) { m.send(.transitionFinished) }

    func testStartsIdle() {
        XCTAssertEqual(IslandStateMachine().state, .settled(.idle))
    }

    func testActivityCountDrivesMode() {
        var m = IslandStateMachine()
        m.send(.activityCountChanged(1))
        XCTAssertEqual(m.state, .transitioning(from: .idle, to: .compact))
        settle(&m)
        XCTAssertEqual(m.state, .settled(.compact))
        m.send(.activityCountChanged(3)); settle(&m)
        XCTAssertEqual(m.state, .settled(.multiActivity))
        m.send(.activityCountChanged(0)); settle(&m)
        XCTAssertEqual(m.state, .settled(.idle))
    }

    func testHoverExpandsAndCollapses() {
        var m = IslandStateMachine()
        m.send(.hoverChanged(true)); settle(&m)
        XCTAssertEqual(m.state, .settled(.expanded))
        m.send(.hoverChanged(false)); settle(&m)
        XCTAssertEqual(m.state, .settled(.idle))
    }

    func testHoverDisabledDoesNotExpand() {
        var m = IslandStateMachine(hoverExpands: false)
        m.send(.hoverChanged(true))
        XCTAssertEqual(m.state, .settled(.idle))
    }

    func testClickPinsExpansionAcrossHoverExit() {
        var m = IslandStateMachine()
        m.send(.toggleExpanded); settle(&m)
        m.send(.hoverChanged(true)); m.send(.hoverChanged(false))
        XCTAssertEqual(m.state.destination, .expanded)
        m.send(.collapse); settle(&m)
        XCTAssertEqual(m.state, .settled(.idle))
    }

    func testCollapseSuppressesHoverUntilPointerLeaves() {
        var m = IslandStateMachine()
        m.send(.hoverChanged(true)); settle(&m)
        m.send(.collapse); settle(&m)
        XCTAssertEqual(m.state, .settled(.idle))
        m.send(.hoverChanged(false)); m.send(.hoverChanged(true))
        XCTAssertEqual(m.state.destination, .expanded)
    }

    func testNotificationPrecedence() {
        var m = IslandStateMachine()
        m.send(.activityCountChanged(2))
        m.send(.notificationPosted); settle(&m)
        XCTAssertEqual(m.state, .settled(.notification))
        m.send(.toggleExpanded); settle(&m)
        XCTAssertEqual(m.state, .settled(.expanded))
        m.send(.toggleExpanded); settle(&m)
        XCTAssertEqual(m.state, .settled(.notification))
        m.send(.notificationDismissed); settle(&m)
        XCTAssertEqual(m.state, .settled(.multiActivity))
    }

    func testRetargetDuringTransition() {
        var m = IslandStateMachine()
        m.send(.activityCountChanged(1))
        m.send(.toggleExpanded)
        XCTAssertEqual(m.state, .transitioning(from: .compact, to: .expanded))
        settle(&m)
        XCTAssertEqual(m.state, .settled(.expanded))
    }

    func testMediaBannerPrecedence() {
        var m = IslandStateMachine()
        m.send(.activityCountChanged(1))
        m.send(.mediaPosted); settle(&m)
        XCTAssertEqual(m.state, .settled(.media))
        m.send(.notificationPosted); settle(&m)
        XCTAssertEqual(m.state, .settled(.notification))
        m.send(.notificationDismissed); settle(&m)
        XCTAssertEqual(m.state, .settled(.media))
        m.send(.mediaDismissed); settle(&m)
        XCTAssertEqual(m.state, .settled(.compact))
    }

    func testHoverShowsMediaCardOnlyWhenTrackLoaded() {
        var m = IslandStateMachine(hoverExpands: false)
        m.send(.hoverChanged(true))
        XCTAssertEqual(m.state.destination, .idle)
        m.send(.hoverChanged(false))
        m.send(.activityCountChanged(1)); m.send(.mediaAvailabilityChanged(true)); settle(&m)
        XCTAssertEqual(m.state, .settled(.compact))
        m.send(.hoverChanged(true)); settle(&m)
        XCTAssertEqual(m.state, .settled(.media))
        m.send(.toggleExpanded); settle(&m)
        XCTAssertEqual(m.state, .settled(.expanded))
        m.send(.collapse); settle(&m)
        XCTAssertEqual(m.state, .settled(.compact)) // hover suppressed until the pointer leaves
        m.send(.hoverChanged(false)); m.send(.hoverChanged(true)); settle(&m)
        XCTAssertEqual(m.state, .settled(.media))
    }
}
