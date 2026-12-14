import XCTest
import TZCore
@testable import TZPlatform

final class SliderReadTests: XCTestCase {
    func testScriptReadDoesNotBlockMainQueue() {
        let dispatcher = ActionDispatcher()
        let heartbeat = expectation(description: "UI remains responsive")
        let result = expectation(description: "Script value returned")
        var completed = false
        DispatchQueue.main.async {
            dispatcher.readSlider(SliderConfig(source: .script, getCommand: "sleep 0.3; echo 42")) { value in
                completed = true
                XCTAssertTrue(Thread.isMainThread)
                XCTAssertEqual(value ?? -1, 0.42, accuracy: 0.001)
                result.fulfill()
            }
            DispatchQueue.main.async {
                XCTAssertFalse(completed, "The main queue must run while the script is still sleeping")
                heartbeat.fulfill()
            }
        }
        wait(for: [heartbeat, result], timeout: 5, enforceOrder: true)
    }

    func testSynchronousReadNeverRunsScript() {
        let dispatcher = ActionDispatcher()
        XCTAssertNil(dispatcher.readSlider(SliderConfig(source: .script, getCommand: "echo 42")))
    }

    func testScriptReadRejectsFailedInvalidAndNonfiniteOutput() {
        let dispatcher = ActionDispatcher()
        let commands = ["echo 42; exit 1", "echo invalid", "echo nan", "echo inf"]
        let done = expectation(description: "Invalid values rejected")
        done.expectedFulfillmentCount = commands.count
        for command in commands {
            dispatcher.readSlider(SliderConfig(source: .script, getCommand: command)) { value in
                XCTAssertNil(value, command)
                done.fulfill()
            }
        }
        wait(for: [done], timeout: 5)
    }

    func testScriptReadMapsRangeAndClampsOutput() {
        let dispatcher = ActionDispatcher()
        let done = expectation(description: "Mapped values")
        let cases: [(Double, Double)] = [(10, 0), (15, 0.5), (30, 1)]
        done.expectedFulfillmentCount = cases.count
        for (raw, expected) in cases {
            dispatcher.readSlider(SliderConfig(source: .script, rangeMin: 10, rangeMax: 20,
                                                getCommand: "echo \(raw)")) { value in
                XCTAssertEqual(value ?? -1, expected, accuracy: 0.001)
                done.fulfill()
            }
        }
        wait(for: [done], timeout: 5)
    }
}
