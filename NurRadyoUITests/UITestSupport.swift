import XCTest

extension XCUIApplication {
    /// Erişilebilirlik kimliğiyle öğe (türünden bağımsız).
    func element(_ identifier: String) -> XCUIElement {
        descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    func elements(_ identifier: String) -> XCUIElementQuery {
        descendants(matching: .any).matching(identifier: identifier)
    }
}

extension XCTestCase {
    /// Uygulamayı sabit içerikle (ağa çıkmadan) başlatır.
    func launchWithFixtures(scenario: String = "live") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiFixtures", "-uiScenario", scenario]
        app.launch()
        return app
    }

    func assertExists(
        _ element: XCUIElement,
        timeout: TimeInterval = 8,
        _ message: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "öğe bulunamadı: \(element) \(message)", file: file, line: line)
    }

    func assertGone(
        _ element: XCUIElement,
        timeout: TimeInterval = 8,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        XCTAssertEqual(result, .completed, "öğe hâlâ ekranda: \(element)", file: file, line: line)
    }

    /// Öğenin etiketi verilen koşulu sağlayana kadar bekler (ör. `label == "Durdur"`).
    func assertLabel(
        _ element: XCUIElement,
        _ format: String,
        _ arguments: CVarArg...,
        timeout: TimeInterval = 8,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let predicate = NSPredicate(format: format, argumentArray: arguments)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        let label = element.exists ? element.label : "<yok>"
        XCTAssertEqual(result, .completed, "beklenen: \(format) \(arguments) — görülen etiket: \"\(label)\"", file: file, line: line)
    }

    /// Ekran görüntüsünü test raporuna ekler; `SCREENSHOT_DIR` tanımlıysa dosyaya da yazar.
    func capture(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let directory = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !directory.isEmpty else { return }
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
    }
}
