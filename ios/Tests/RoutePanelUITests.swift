import XCTest

final class RoutePanelUITests: XCTestCase {
  @MainActor
  func testDragToEachStop() {
    let app = XCUIApplication()
    app.launchArguments = ["-sampleWalk"]
    app.launch()
    let button = app.buttons["Start"].firstMatch
    guard button.waitForExistence(timeout: 90) else {
      XCTFail("Sample walk did not load")
      return
    }
    let screen = app.frame
    let middle = button.frame.midY
    func drag(to y: CGFloat) {
      let origin = app.coordinate(withNormalizedOffset: .zero)
      let handle = origin.withOffset(CGVector(dx: screen.midX, dy: button.frame.midY - 24))
      let end = origin.withOffset(CGVector(dx: screen.midX, dy: y))
      handle.press(forDuration: 0.15, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
    }
    func waitForStop(_ range: ClosedRange<CGFloat>) {
      // Avoid starting another drag while the panel is still settling.
      var last: CGFloat = -.infinity
      let settled = NSPredicate { _, _ in
        let y = button.frame.midY
        defer { last = y }
        return range.contains(y) && abs(y - last) < 0.5
      }
      let position = XCTNSPredicateExpectation(predicate: settled, object: nil)
      XCTAssertEqual(XCTWaiter.wait(for: [position], timeout: 8), .completed,
                     "Expected center within \(range), got \(button.frame.midY)")
    }
    XCTAssertEqual(middle, screen.height * 0.55, accuracy: 55)
    drag(to: screen.height * 0.13)
    waitForStop(0...(screen.height * 0.25))
    drag(to: screen.height * 0.90)
    // The collapsed controls should remain clear of the system home swipe.
    waitForStop((screen.maxY - 100)...(screen.maxY - 65))
    XCTAssertGreaterThan(screen.maxY - button.frame.maxY, 34)
    drag(to: middle - 24)
    waitForStop((middle - 4)...(middle + 4))
    drag(to: middle - 65)
    waitForStop((middle - 4)...(middle + 4))
  }
}
