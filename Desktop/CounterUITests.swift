import XCTest

final class CounterUITests: XCTestCase {
    @MainActor func testIncrement() throws {
        continueAfterFailure = false
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let version = try String(contentsOf: directory.appendingPathComponent("expected.txt"), encoding: .utf8)
        let app = XCUIApplication()
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 15))
        func text(_ value: String) -> XCUIElement {
            window.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", value, value)).firstMatch
        }
        XCTAssertTrue(text(version).waitForExistence(timeout: 5))
        XCTAssertTrue(text("0").exists)
        XCTAssertFalse(text("1").exists)
        let button = window.buttons["Sumar"]
        XCTAssertTrue(button.isHittable)
        print("BEFORE \(version) count=0 button=Sumar")
        button.click()
        XCTAssertTrue(text("1").waitForExistence(timeout: 5))
        XCTAssertFalse(text("0").exists)
        print("AFTER \(version) count=1")
        try? window.screenshot().pngRepresentation.write(to: directory.appendingPathComponent("clicked.png"))
    }
}
