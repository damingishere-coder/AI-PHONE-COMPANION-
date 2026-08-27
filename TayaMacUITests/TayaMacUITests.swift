import XCTest

final class TayaMacUITests: XCTestCase {
    private var launchedApp: XCUIApplication?

    override func tearDown() {
        launchedApp?.terminate()
        launchedApp = nil
        super.tearDown()
    }

    @MainActor
    func testNativeMacOnboardingLaunchesAndAdvances() throws {
        let app = launchApp(arguments: ["-TayaUITesting"])

        let startButton = app.buttons["开始设置"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 8))
        startButton.click()
        XCTAssertTrue(app.staticTexts["TA 是谁？"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testNativeSidebarAndSafeRuntimeDiagnostics() throws {
        let app = launchApp(arguments: [
            "-TayaUITesting",
            "-TayaUITestingSeedCompanion",
        ])

        let settings = app.staticTexts["设置与隐私"]
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["最近通话"].exists)
        XCTAssertTrue(app.staticTexts["联系人"].exists)
        XCTAssertTrue(app.staticTexts["拨号盘"].exists)

        settings.click()
        XCTAssertTrue(app.staticTexts["本机验证"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["已关闭"].exists)
        XCTAssertFalse(app.buttons["扬声器"].exists)
    }

    @MainActor
    private func launchApp(arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        launchedApp = app
        app.terminate()
        app.launchArguments = [
            "-ApplePersistenceIgnoreState",
            "YES",
            "-NSQuitAlwaysKeepsWindows",
            "NO",
        ] + arguments
        app.launch()
        app.activate()
        return app
    }
}
