import XCTest
import TZCore
@testable import TZPlatform

final class ChainTests: XCTestCase {
    let dispatcher = ActionDispatcher()
    let append = ActionRef("input.append", ["char":"a"])
    let pause = ActionRef("chain.pause", ["ms":"50"])
    func testWaitsForScriptThenEvaluatesConditionAndPause() {
        let done = expectation(description: "chain completed")
        var app = "one"
        dispatcher.frontApp = { app }
        dispatcher.register("switch") { _,_ in app = "two" }
        dispatcher.register("done") { _,_ in done.fulfill() }
        var conditional = append
        conditional.params["onlyInApp"] = "two"
        let start = Date()
        dispatcher.run([conditional, ActionRef("script.shell", ["command":"sleep 0.1"]),
                        ActionRef("switch"), pause, conditional, ActionRef("done")])
        XCTAssertEqual(app, "one")
        wait(for: [done], timeout: 3)
        XCTAssertGreaterThanOrEqual(Date().timeIntervalSince(start), 0.14)
        XCTAssertEqual(dispatcher.input.text, "a")
    }
    func testCancellationDropsPendingSteps() {
        let done = expectation(description: "new chain")
        dispatcher.register("done") { _,_ in done.fulfill() }
        dispatcher.run([pause, append])
        dispatcher.cancelPending()
        dispatcher.run([pause, pause, ActionRef("done")])
        wait(for: [done], timeout: 2)
        XCTAssertEqual(dispatcher.input.text, "")
    }
    func testSwitchProfile() {
        let id = UUID()
        var switched: UUID?
        dispatcher.onProfile = { switched = $0 }
        dispatcher.run(ActionRef("overlay.profile", ["profile":id.uuidString]))
        XCTAssertEqual(switched, id)
    }
}
