import XCTest

final class WritingUI: XCTestCase {
    @MainActor
    func testResumeAndAutosave() throws {
        try verifyAutosave { app, reopening in
            let chapter = app.buttons[reopening ? "resume-3" : "chapter-3"]
            XCTAssertTrue(chapter.waitForExistence(timeout: 12))
            chapter.tap()
        }
    }

    @MainActor
    func testOutlineAutosave() throws {
        try verifyAutosave { app, _ in
            let tab = app.tabBars.buttons["相关"]
            XCTAssertTrue(tab.waitForExistence(timeout: 12))
            tab.tap()
            let outline = app.buttons["note-notes/作品大纲.md"]
            XCTAssertTrue(outline.waitForExistence(timeout: 12))
            outline.tap()
        }
    }

    @MainActor
    private func verifyAutosave(openDocument: (XCUIApplication, Bool) -> Void) throws {
        continueAfterFailure = false
        #if !targetEnvironment(simulator)
        throw XCTSkip("演示测试仅在模拟器运行")
        #endif
        let app = XCUIApplication()
        app.launchEnvironment["XUANXUAN_UI_TEST"] = UUID().uuidString
        func openBook() {
            app.launch()
            let book = app.buttons["book-lighthouse-demo"]
            XCTAssertTrue(book.waitForExistence(timeout: 25))
            book.tap()
        }
        openBook()
        openDocument(app, false)
        let body = app.textViews.firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 10))
        body.tap()
        let marker = "draft" + String(Int.random(in: 10000...99999))
        body.typeText(marker)
        XCTAssertTrue(app.staticTexts["已保存"].waitForExistence(timeout: 15))
        app.terminate()
        openBook()
        openDocument(app, true)
        XCTAssertTrue(body.waitForExistence(timeout: 10))
        XCTAssertTrue((body.value as? String)?.contains(marker) == true)
    }
}
