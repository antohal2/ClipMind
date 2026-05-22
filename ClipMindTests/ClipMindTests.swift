import XCTest
@testable import ClipMind

final class ClipMindTests: XCTestCase {
    func testAppStateHoldsActionsStore() {
        let state = AppState()
        // actionsStore should be initialised with at least the 6 defaults
        XCTAssertGreaterThanOrEqual(state.actionsStore.actions.count, 6)
    }

    func testActionsDefaultsLoadFromBundle() {
        XCTAssertEqual(Action.defaults.count, 6)
        let names = Action.defaults.map(\.name)
        XCTAssertTrue(names.contains("Translate"))
        XCTAssertTrue(names.contains("Improve Writing"))
    }
}
