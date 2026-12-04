import CryptoKit
import XCTest

final class StoreShotsUITests: XCTestCase {
    private struct Language {
        let code: String
        let locale: String
        let home: String
        let departure: String
        let late: String
        let editor: String
        let settings: String
        let pro: String
        let mission: String
        let wake: String
        let share: String
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        executionTimeAllowance = 900
    }

    func testEnglishStoreScreenshots() {
        capture(Language(code: "en", locale: "en_US", home: "All Alarms",
                         departure: "When do you leave tomorrow?", late: "6 min late",
                             editor: "New Alarm", settings: "Settings", pro: "Unlock Premium",
                             mission: "Finish the mission to stop", wake: "You’re Up", share: "Share Wake-up Card"))
    }

    func testSimplifiedChineseStoreScreenshots() {
        capture(Language(code: "zh-Hans", locale: "zh_CN", home: "全部闹钟",
                         departure: "明早几点出门", late: "预计晚 6 分钟",
                             editor: "新建闹钟", settings: "设置", pro: "解锁高级版",
                             mission: "做完任务才会停", wake: "起床成功", share: "分享早起卡"))
    }

    func testTraditionalChineseStoreScreenshots() {
        capture(Language(code: "zh-Hant", locale: "zh_TW", home: "所有鬧鐘",
                         departure: "明早幾點出門", late: "預計晚 6 分鐘",
                             editor: "新增鬧鐘", settings: "設定", pro: "解鎖進階版",
                             mission: "做完任務才會停", wake: "起床成功", share: "分享早起卡"))
    }

    func testJapaneseStoreScreenshots() {
        capture(Language(code: "ja", locale: "ja_JP", home: "すべてのアラーム",
                         departure: "明朝、何時に出ますか？", late: "6分遅れる見込み",
                             editor: "新規アラーム", settings: "設定", pro: "プレミアムを解除",
                             mission: "ミッションを終えると止まります", wake: "起きられました", share: "早起きカードを共有"))
    }

    func testWelcomeOfferShownOnlyOnceAndSkippable() {
        let app = XCUIApplication()
        let arguments = ["-store-screenshots", "-test-welcome-paywall", "-AppleLanguages", "(en)"]
        app.launchArguments = arguments + ["-reset-premium-ui-fixture"]
        app.launch()
        shows(app.staticTexts["Unlock Premium"])
        tap(app.buttons["closePaywall"])
        shows(app.buttons["addAlarm"])

        app.terminate()
        app.launchArguments = arguments
        app.launch()
        shows(app.buttons["addAlarm"])
        XCTAssertFalse(app.buttons["closePaywall"].exists)

        for skip in ["-skip-welcome-paywall", "-fixture-owned-premium", "-fixture-legacy-premium"] {
            app.terminate()
            app.launchArguments = arguments + ["-reset-premium-ui-fixture", skip]
            app.launch()
            shows(app.buttons["addAlarm"])
            XCTAssertFalse(app.buttons["closePaywall"].exists)
        }
    }

    func testFreeAlarmCapAndOneUseTheme() {
        let app = XCUIApplication()
        app.launchArguments = ["-store-screenshots", "-skip-welcome-paywall", "-reset-premium-ui-fixture",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        tap(app.buttons["addAlarm"])
        tap(app.buttons["saveAlarm"])
        shows(app.buttons["addAlarm"])
        tap(app.buttons["addAlarm"])
        shows(app.buttons["buyPremium"])
        tap(app.buttons["closePaywall"])
        XCTAssertEqual(app.buttons.matching(identifier: "alarmRow").count, 3)

        tap(app.buttons["openSettings"])
        let theme = app.buttons["openTheme"]
        tap(theme)
        let preview = app.alerts["Try this Premium feature once for free"]
        shows(preview)
        tap(preview.buttons["Cancel"])
        tap(theme)
        tap(preview.buttons["Try once"])
        tap(theme)
        tap(theme)
        shows(app.buttons["buyPremium"])
    }

    func testExistingAlarmsAboveFreeCapRemainEditable() {
        let app = XCUIApplication()
        app.launchArguments = ["-store-screenshots", "-skip-welcome-paywall", "-fixture-many-alarms",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let alarms = app.buttons.matching(identifier: "alarmRow")
        shows(alarms.firstMatch)
        XCTAssertEqual(alarms.count, 4)
        tap(alarms.firstMatch)
        shows(app.staticTexts["Edit Alarm"])
        tap(app.buttons["saveAlarm"])
        shows(alarms.firstMatch)
        XCTAssertEqual(alarms.count, 4)
        tap(app.buttons["addAlarm"])
        shows(app.buttons["buyPremium"])
    }

    func testReviewDemo() {
        let app = XCUIApplication()
        let arguments = ["-store-screenshots", "-skip-welcome-paywall",
                         "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchArguments = arguments
        app.launch()

        let hero = app.staticTexts["departureHeroTitle"]
        shows(hero)
        XCTAssertEqual(hero.label, "When do you leave tomorrow?")
        sleep(2)

        tap(app.buttons["editDeparture"])
        let preview = departureElement("departurePreviewAlarm", in: app)
        shows(preview)
        XCTAssertTrue(preview.label.contains("7:00"))
        sleep(2)

        changeReviewDepartureTime(in: app)
        XCTAssertTrue(preview.label.contains("7:05"))
        sleep(2)

        let editor = app.scrollViews.firstMatch
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.70))
            .press(forDuration: 0.15, thenDragTo: editor.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.40)))
        XCTAssertTrue(departureElement("departureStepDuration", in: app).isHittable)
        XCTAssertTrue(departureElement("departureStepRequired", in: app).isHittable)
        sleep(2)

        tap(app.buttons["saveDeparture"])
        shows(departureElement("departureScheduled", in: app))
        XCTAssertTrue(departureElement("departureAlarmTime", in: app).label.contains("7:05"))
        sleep(2)

        app.terminate()
        app.launchArguments = arguments + ["-store-late-departure"]
        app.launch()
        let start = app.buttons["startPreparation"]
        shows(start)
        sleep(2)

        tap(start)
        shows(departureElement("departureReplanned", in: app))
        let late = departureElement("departureLate", in: app)
        shows(late)
        XCTAssertTrue(late.label.contains("6 min late"))
        let skipped = departureElement("departureSkippedStep", in: app)
        shows(skipped)
        XCTAssertTrue(skipped.label.contains("Have Breakfast"))
        sleep(2)

        let required = app.descendants(matching: .any).matching(identifier: "departureRequiredStep")
        XCTAssertEqual(required.count, 2)
        let completeStep = app.buttons["completeDepartureStep"]
        tap(completeStep)
        let oneStepLeft = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in required.count == 1 }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [oneStepLeft], timeout: 5), .completed)
        sleep(2)

        tap(completeStep)
        let items = app.buttons.matching(identifier: "departureChecklistItem")
        shows(items.firstMatch)
        XCTAssertEqual(items.count, 2)
        app.scrollViews.firstMatch.swipeUp()
        sleep(2)

        let ready = departureElement("departureReady", in: app)
        tap(items.element(boundBy: 0), scrollingIn: app)
        XCTAssertFalse(ready.exists)
        sleep(2)
        tap(items.element(boundBy: 1), scrollingIn: app)
        shows(ready)
        if !ready.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(ready.isHittable)
        sleep(2)

        tap(app.buttons["finishDeparture"])
        shows(hero)
        shows(app.buttons["armDepartureAgain"])
        sleep(2)

        tap(app.buttons["openSettings"])
        let settings = app.staticTexts["Settings"]
        shows(settings)
        sleep(2)

        tap(app.buttons["openPro"])
        let closePaywall = app.buttons["closePaywall"]
        shows(closePaywall)
        shows(app.staticTexts["Unlock Premium"])
        let restore = app.buttons["restorePurchases"]
        shows(restore)
        XCTAssertTrue(restore.isHittable)
        sleep(2)

        tap(closePaywall)
        shows(settings)
        XCTAssertFalse(closePaywall.exists)
        sleep(2)
    }

    private func changeReviewDepartureTime(in app: XCUIApplication) {
        let picker = departureElement("departureTimePicker", in: app)
        shows(picker)
        let timeButton = picker.buttons.firstMatch
        if timeButton.exists {
            tap(timeButton)
        } else {
            picker.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.5)).tap()
        }
        sleep(2)

        let minuteWheel = app.pickerWheels.element(boundBy: 1)
        if minuteWheel.waitForExistence(timeout: 4) {
            minuteWheel.adjust(toPickerWheelValue: "40")
        } else {
            let minuteField = app.textFields.matching(NSPredicate(format: "value == %@", "35")).firstMatch
            tap(minuteField)
            let delete = XCUIKeyboardKey.delete.rawValue
            minuteField.typeText(delete + delete + "40")
        }
        sleep(2)
        app.staticTexts["Departure Plan"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    private func capture(_ language: Language) {
        let app = XCUIApplication()
        let launchArguments = ["-store-screenshots", "-skip-welcome-paywall", "-AppleLanguages", "(\(language.code))",
                               "-AppleLocale", language.locale]
        app.launchArguments = launchArguments
        app.launch()

        let alarmRows = app.buttons.matching(identifier: "alarmRow")
        shows(app.staticTexts["departureHeroTitle"])
        XCTAssertEqual(app.staticTexts["departureHeroTitle"].label, language.departure)
        tap(app.buttons["editDeparture"])
        shows(departureElement("departurePreviewAlarm", in: app))
        tap(app.buttons["saveDeparture"])
        shows(departureElement("departureScheduled", in: app))
        XCTAssertTrue(departureElement("departureAlarmTime", in: app).label.contains("7:00"))
        shows(app.staticTexts[language.home])
        XCTAssertEqual(alarmRows.count, 2)
        shot(app, language, "1")

        tap(app.buttons["addAlarm"])
        shows(app.staticTexts[language.editor])
        shows(app.buttons["saveAlarm"])
        shot(app, language, "2-editor")
        tap(app.buttons["saveAlarm"])
        shows(app.staticTexts[language.home])
        XCTAssertEqual(alarmRows.count, 3)

        tap(app.buttons["openSettings"])
        shows(app.staticTexts[language.settings])
        shot(app, language, "5-settings")
        tap(app.buttons["openPro"])
        shows(app.staticTexts[language.pro])
        shows(app.buttons["restorePurchases"])
        if language.code == "en" {
            shows(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "$4.99")).firstMatch)
            XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "$0.00")).firstMatch.exists)
        }
        shot(app, language, "6-paywall")

        app.terminate()
        app.launchArguments = launchArguments + ["-store-mission"]
        app.launch()
        shows(app.staticTexts[language.mission])
        shows(app.staticTexts["mathQuestion"])
        shot(app, language, "3-math")

        for (expression, answer) in [("24 + 18", "42"), ("36 − 15", "21"), ("27 + 16", "43")] {
            let question = app.staticTexts.matching(identifier: "mathQuestion")
                .matching(NSPredicate(format: "label == %@", expression)).firstMatch
            shows(question)
            for digit in answer { tap(app.buttons[String(digit)]) }
            tap(app.buttons["submitAnswer"])
        }
        shows(app.staticTexts[language.wake])
        shows(app.buttons[language.share])
        shot(app, language, "4-wake")

        app.terminate()
        app.launchArguments = launchArguments + ["-store-late-departure"]
        app.launch()
        tap(app.buttons["startPreparation"])
        shows(departureElement("departureReplanned", in: app))
        let late = departureElement("departureLate", in: app)
        shows(late)
        XCTAssertTrue(late.label.contains(language.late))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "departureRequiredStep").count, 2)
        shows(departureElement("departureSkippedStep", in: app))
        XCTAssertFalse(app.buttons.matching(identifier: "departureChecklistItem").firstMatch.exists)
        shot(app, language, "2")

        let remainingRequired = app.descendants(matching: .any).matching(identifier: "departureRequiredStep")
        tap(app.buttons["completeDepartureStep"])
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in remainingRequired.count == 1 },
                                                object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed)
        tap(app.buttons["completeDepartureStep"])
        let items = app.buttons.matching(identifier: "departureChecklistItem")
        tap(items.element(boundBy: 0), scrollingIn: app)
        XCTAssertFalse(departureElement("departureReady", in: app).exists)
        tap(items.element(boundBy: 1), scrollingIn: app)
        shows(departureElement("departureReady", in: app))
        tap(app.buttons["finishDeparture"])
        tap(app.buttons["armDepartureAgain"])
        shows(departureElement("departureScheduled", in: app))
    }

    private func departureElement(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func shows(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        dismissSystemAlerts()
        if !element.waitForExistence(timeout: 4) { dismissSystemAlerts() }
        XCTAssertTrue(element.waitForExistence(timeout: 8), element.debugDescription, file: file, line: line)
    }

    private func dismissSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<3 {
            let alert = springboard.alerts.firstMatch
            guard alert.waitForExistence(timeout: 1) else { return }
            let count = alert.buttons.count
            guard count > 0 else { return }
            alert.buttons.element(boundBy: count - 1).tap()
        }
    }

    private func tap(_ button: XCUIElement, scrollingIn app: XCUIApplication? = nil,
                     file: StaticString = #filePath, line: UInt = #line) {
        shows(button, file: file, line: line)
        if let app {
            for _ in 0..<3 where !button.isHittable { app.scrollViews.firstMatch.swipeUp() }
        }
        XCTAssertTrue(button.isHittable, button.debugDescription, file: file, line: line)
        button.tap()
    }

    private func shot(_ app: XCUIApplication, _ language: Language, _ name: String) {
        dismissSystemAlerts()
        app.activate()
        let png = app.screenshot().pngRepresentation
        let filename = "store-\(language.code)-\(name)"
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = filename
        attachment.lifetime = .keepAlways
        add(attachment)

        let digest = SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined()
        print("STORE_SCREENSHOT \(filename) \(digest)")

        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["SHOTS_DIR"] ?? environment["TEST_RUNNER_SHOTS_DIR"] else { return }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
            .appendingPathComponent("shots", isDirectory: true)
            .appendingPathComponent(language.code, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try png.write(to: directory.appendingPathComponent(name + ".png"))
        } catch {
            print("Screenshot is available in xcresult: \(filename) (\(error))")
        }
    }
}
