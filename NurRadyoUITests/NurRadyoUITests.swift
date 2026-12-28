import XCTest

/// Arayüz akışları. Uygulama sabit içerikle açılır; sonuçlar ağa ve yayına bağlı değildir.
final class NurRadyoUITests: UITestCase {
    func testMainScreenAndPlayback() {
        let app = launchWithFixtures()
        assertExists(app.element("radioTitle"))
        let play = app.buttons["playButton"]
        assertExists(play)
        XCTAssertTrue(play.isEnabled)
        XCTAssertEqual(play.label, "Dinle")
        assertLabel(app.element("readerName"), "label == %@", "Mehmet Akif Hoca")
        assertExists(app.element("trackDescription"))
        assertLabel(app.element("listenerCount"), "label MATCHES %@", "^[0-9]+ dinleyici$")
        assertLabel(app.element("countdown"), "label BEGINSWITH %@", "Kalan süre 2")
        assertExists(app.element("noticeStrip"))
        XCTAssertFalse(app.element("offlineMessage").exists)

        play.tap()
        assertLabel(play, "label == %@", "Durdur")
        play.tap()
        assertLabel(play, "label == %@", "Dinle")

        let mute = app.buttons["muteButton"]
        XCTAssertEqual(mute.label, "Sesi kapat")
        mute.tap()
        assertLabel(mute, "label == %@", "Sesi aç")
        assertLabel(app.element("volumeSlider"), "value == %@", "%0")
        mute.tap()
        assertLabel(mute, "label == %@", "Sesi kapat")
    }

    func testOfflineBroadcast() {
        let app = launchWithFixtures(scenario: "offline")
        assertExists(app.element("offlineMessage"))
        let play = app.buttons["playButton"]
        assertExists(play)
        XCTAssertFalse(play.isEnabled, "yayın kapalıyken dinle düğmesi kapalı olmalı")
        XCTAssertFalse(app.element("countdown").exists)
        XCTAssertFalse(app.element("readerName").exists)

        // Yayın kapalıyken zamanlayıcı bunu söyler
        app.buttons["menuButton"].tap()
        app.buttons["menuTimer"].tap()
        assertLabel(app.element("menuTitle"), "label == %@", "Zamanlayıcı")
        assertLabel(app.element("timerBroadcastOff"), "label == %@", "Yayın şu an kapalı.")
    }

    func testMenuNavigation() {
        let app = launchWithFixtures()
        let menuButton = app.buttons["menuButton"]
        assertExists(menuButton)
        menuButton.tap()

        let title = app.element("menuTitle")
        assertLabel(title, "label == %@", "Menü")
        assertLabel(app.element("featuredLink"), "label CONTAINS %@", "YouTube")
        XCTAssertEqual(app.buttons.matching(identifier: "featuredLink").count, 1)
        XCTAssertEqual(app.buttons.matching(identifier: "storeLink").count, 1)
        XCTAssertEqual(app.buttons.matching(identifier: "socialLink").count, 4)
        // Başka platformların mağaza bağlantıları iOS'ta gösterilmez
        let playStore = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", "Play Store"))
        XCTAssertEqual(playStore.count, 0)
        XCTAssertFalse(app.buttons["menuBack"].exists)

        app.buttons["menuReaders"].tap()
        assertLabel(title, "label == %@", "Okuyanlar")
        let firstReader = app.buttons.matching(identifier: "readerCard").firstMatch
        assertExists(firstReader)
        let description = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Uzun yıllardır")).firstMatch
        XCTAssertFalse(description.exists)
        firstReader.tap()
        assertExists(description)
        firstReader.tap()
        assertGone(description)

        app.buttons["menuBack"].tap()
        assertLabel(title, "label == %@", "Menü")

        app.buttons["menuAbout"].tap()
        assertLabel(title, "label == %@", "Hakkında")
        assertLabel(app.element("aboutText"), "label BEGINSWITH %@", "Risale-i Nur Radyo")
        assertExists(app.buttons["privacyPolicy"])
        app.buttons["menuBack"].tap()

        app.buttons["menuClose"].tap()
        assertGone(title)
        XCTAssertTrue(menuButton.isHittable)
    }

    func testSleepTimer() {
        let app = launchWithFixtures()
        let play = app.buttons["playButton"]
        assertExists(play)
        XCTAssertFalse(app.element("sleepTimerPill").exists)

        app.buttons["menuButton"].tap()
        app.buttons["menuTimer"].tap()
        assertLabel(app.element("menuTitle"), "label == %@", "Zamanlayıcı")
        app.buttons["timer15"].tap()

        let remaining = app.element("timerRemaining")
        assertLabel(remaining, "label MATCHES %@", "^1[45]:[0-9]{2}.*")
        assertExists(app.element("closingTime"))
        app.buttons["timerExtend"].tap()
        assertLabel(remaining, "label MATCHES %@", "^(29|30):[0-9]{2}.*")

        // Zamanlayıcı kurulunca radyo da açılır; ana ekranda kalan süre görünür
        app.buttons["menuClose"].tap()
        assertLabel(play, "label == %@", "Durdur")
        let pill = app.buttons["sleepTimerPill"]
        assertExists(pill)
        pill.tap()
        assertLabel(app.element("menuTitle"), "label == %@", "Zamanlayıcı")
        app.buttons["timerCancel"].tap()
        assertExists(app.buttons["timer15"])

        // Özel süre: 1 saat 05 dakika
        app.buttons["timerOther"].tap()
        assertExists(app.buttons["timerStart"])
        app.buttons["Dakika artır"].tap()
        app.buttons["timerStart"].tap()
        assertLabel(remaining, "label MATCHES %@", "^1:0[45]:[0-9]{2}.*")
        app.buttons["timerCancel"].tap()
        app.buttons["menuClose"].tap()
        assertGone(pill)
    }

    func testContactForm() {
        let app = launchWithFixtures()
        app.buttons["menuButton"].tap()
        app.buttons["menuContact"].tap()
        assertLabel(app.element("menuTitle"), "label == %@", "Bize Ulaşın")

        let send = app.buttons["contactSend"]
        let error = app.element("contactError")
        send.tap()
        assertLabel(error, "label == %@", "Lütfen mesajınızı yazın.")

        let message = app.element("contactMessage")
        message.tap()
        message.typeText("Merhaba, bu bir deneme mesajidir.")
        assertGone(error)

        let email = app.element("contactEmail")
        email.tap()
        email.typeText("gecersiz")
        app.element("menuTitle").tap() // klavyeyi indir
        send.tap()
        assertLabel(error, "label == %@", "E-posta adresi geçersiz.")

        email.tap()
        email.typeText("@example.com")
        app.element("menuTitle").tap()
        send.tap()
        assertExists(app.element("contactSentTitle"))
        app.buttons["contactBackToMenu"].tap()
        assertLabel(app.element("menuTitle"), "label == %@", "Menü")

        // Form yeniden açıldığında boş gelir
        app.buttons["menuContact"].tap()
        assertExists(send)
        XCTAssertFalse(app.element("contactSentTitle").exists)
    }

    func testContactServerError() {
        let app = launchWithFixtures(scenario: "contact-error")
        app.buttons["menuButton"].tap()
        app.buttons["menuContact"].tap()
        let message = app.element("contactMessage")
        assertExists(message)
        message.tap()
        message.typeText("Merhaba, bu bir deneme mesajidir.")
        app.element("menuTitle").tap()
        app.buttons["contactSend"].tap()
        assertLabel(app.element("contactError"), "label BEGINSWITH %@", "Çok fazla mesaj")
        XCTAssertFalse(app.element("contactSentTitle").exists)
    }

    func testSlideshow() {
        let app = launchWithFixtures()
        app.buttons["menuButton"].tap()
        app.buttons["menuSlideshow"].tap()
        let slideshow = app.element("slideshow")
        assertExists(slideshow)
        assertGone(app.element("menuTitle"))
        capture("fixture-slideshow")
        slideshow.tap()
        assertGone(slideshow)
        XCTAssertTrue(app.buttons["menuButton"].isHittable)
    }

    /// Her ekranın görüntüsünü alır (yerleşim denetimi için); yatay ekranda da sığdığını doğrular.
    func testLayoutScreenshots() {
        let app = launchWithFixtures()
        let play = app.buttons["playButton"]
        assertExists(play)
        play.tap()
        assertLabel(play, "label == %@", "Durdur")
        sleep(3) // dalga grafiği dolsun
        capture("fixture-main")

        let title = app.element("menuTitle")
        tap(app.buttons["menuButton"])
        assertLabel(title, "label == %@", "Menü")
        sleep(1)
        capture("fixture-menu")

        tap(app.buttons["menuReaders"])
        tap(app.buttons.matching(identifier: "readerCard").firstMatch)
        sleep(1)
        capture("fixture-readers")
        tap(app.buttons["menuBack"])
        assertLabel(title, "label == %@", "Menü")

        tap(app.buttons["menuAbout"])
        assertLabel(title, "label == %@", "Hakkında")
        sleep(1)
        capture("fixture-about")
        tap(app.buttons["menuBack"])
        assertLabel(title, "label == %@", "Menü")

        tap(app.buttons["menuContact"])
        assertLabel(title, "label == %@", "Bize Ulaşın")
        sleep(1)
        capture("fixture-contact")
        tap(app.buttons["menuBack"])
        assertLabel(title, "label == %@", "Menü")

        tap(app.buttons["menuTimer"])
        assertLabel(title, "label == %@", "Zamanlayıcı")
        sleep(1)
        capture("fixture-timer")
        tap(app.buttons["timerOther"])
        assertExists(app.buttons["timerStart"])
        sleep(1)
        capture("fixture-timer-custom")
        tap(app.buttons["timerStart"])
        assertExists(app.element("timerRemaining"))
        sleep(1)
        capture("fixture-timer-active")
        tap(app.buttons["menuClose"])
        assertExists(app.buttons["sleepTimerPill"])
        sleep(1)
        capture("fixture-main-timer")

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        XCTAssertTrue(play.exists)
        XCTAssertTrue(app.buttons["menuButton"].isHittable)
        capture("fixture-main-landscape")
        tap(app.buttons["menuButton"])
        assertLabel(title, "label == %@", "Menü")
        sleep(1)
        capture("fixture-menu-landscape")
        tap(app.buttons["menuClose"])
        XCUIDevice.shared.orientation = .portrait
    }
}
