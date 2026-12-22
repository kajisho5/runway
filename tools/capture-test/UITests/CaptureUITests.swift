import XCTest

/// iOS の中から画面を撮り、守った動画が消えるかを見る。別のアプリに移って戻ったあとも撮る。
final class CaptureUITests: XCTestCase {
    func testCapture() {
        let app = XCUIApplication()
        app.launch()
        Thread.sleep(forTimeInterval: 5)
        save("1-launch")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 4)
        app.activate()
        Thread.sleep(forTimeInterval: 4)
        save("2-back")
        XCTAssertEqual(app.state, .runningForeground)
    }

    private func save(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
