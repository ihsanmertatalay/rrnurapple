import XCTest

/// App Store ekran görüntüleri: uygulama gerçek sunucuya bağlanır ve canlı yayını çalar.
/// İnternet gerektirir; `SKIP_LIVE_TESTS=1` ile atlanır.
final class StoreScreenshotTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testStoreScreenshots() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SKIP_LIVE_TESTS"] == "1", "Canlı sınamalar kapalı")
        let app = XCUIApplication()
        app.launch()

        let play = app.buttons["playButton"]
        assertExists(play, timeout: 20)
        // Yayın bilgisi sunucudan gelene kadar bekle
        let reader = app.element("readerName")
        guard reader.waitForExistence(timeout: 25) else {
            capture("store-00-yayin-kapali")
            throw XCTSkip("Yayın şu an kapalı ya da sunucuya ulaşılamadı")
        }
        XCTAssertTrue(play.isEnabled)
        play.tap()
        assertLabel(play, "label == %@", "Durdur")
        // Canlı ses gelsin, dalga grafiği dolsun
        assertLabel(play, "NOT (value CONTAINS %@)", "Bağlanıyor", timeout: 45)
        sleep(6)
        capture("store-01-canli-yayin")

        app.buttons["menuButton"].tap()
        assertExists(app.element("menuTitle"))
        sleep(2) // ikonlar yüklensin
        capture("store-02-menu")

        app.buttons["menuTimer"].tap()
        sleep(1)
        capture("store-03-zamanlayici")
        app.buttons["timer30"].tap()
        assertExists(app.element("timerRemaining"))
        sleep(1)
        capture("store-04-zamanlayici-acik")
        app.buttons["timerCancel"].tap()
        app.buttons["menuBack"].tap()

        if app.buttons["menuReaders"].exists {
            app.buttons["menuReaders"].tap()
            sleep(1)
            capture("store-05-okuyanlar")
            app.buttons["menuBack"].tap()
        }

        if app.buttons["menuSlideshow"].exists {
            app.buttons["menuSlideshow"].tap()
            let slideshow = app.element("slideshow")
            assertExists(slideshow)
            sleep(8) // resim insin, ipucu yazısı kaybolsun
            capture("store-06-resim-modu")
            slideshow.tap()
        } else {
            app.buttons["menuClose"].tap()
        }

        assertLabel(play, "label == %@", "Durdur")
        play.tap()
        assertLabel(play, "label == %@", "Dinle")
    }
}
