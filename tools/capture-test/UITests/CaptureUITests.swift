import XCTest

/// iOS の中から画面を撮り、守った動画が消えるかを見る。別のアプリに移って戻ったあとと、アプリの切り替え画面も撮る。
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

        // 画面の下から上へゆっくりなぞって、アプリの切り替え画面を開く
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.999)).press(
            forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)),
            withVelocity: .slow, thenHoldForDuration: 1.5)
        Thread.sleep(forTimeInterval: 2)
        save("3-switcher")
    }

    private func save(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
