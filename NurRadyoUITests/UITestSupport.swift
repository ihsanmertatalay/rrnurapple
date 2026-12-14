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

/// Arayüz testlerinin ortak tabanı: bir test başarısız olursa o anki erişilebilirlik ağacını
/// günlüğe yazar ve ekran görüntüsü alır; böylece hata Xcode açmadan da incelenebilir.
class UITestCase: XCTestCase {
    private(set) var launchedApp: XCUIApplication?
    private var dumpedHierarchy = false

    override func setUp() {
        continueAfterFailure = false
        dumpedHierarchy = false
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        launchedApp = nil
    }

    /// Uygulamayı sabit içerikle (ağa çıkmadan) başlatır.
    func launchWithFixtures(scenario: String = "live") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiFixtures", "-uiScenario", scenario]
        app.launch()
        launchedApp = app
        return app
    }

    /// Uygulamayı gerçek sunucuya bağlanacak şekilde başlatır.
    func launchLive() -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()
        launchedApp = app
        return app
    }

    override func record(_ issue: XCTIssue) {
        if !dumpedHierarchy, let app = launchedApp {
            dumpedHierarchy = true
            let lines = app.debugDescription
                .split(separator: "\n")
                .filter { $0.contains("identifier:") || $0.contains("label:") }
                .prefix(160)
            print("NURRADYO-UI-BEGIN \(name)")
            lines.forEach { print("NURRADYO-UI \($0.trimmingCharacters(in: .whitespaces))") }
            print("NURRADYO-UI-END")
            capture("hata-" + name.replacingOccurrences(of: "[^A-Za-z0-9]+", with: "-", options: .regularExpression))
        }
        super.record(issue)
    }
}

extension XCTestCase {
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
        // Yavaş simülatörlerde tek bir sorgu saniyeler sürebilir: süre dolsa da son bir kez bakılır
        let deadline = Date().addingTimeInterval(timeout)
        var gone = !element.exists
        while !gone, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.25)
            gone = !element.exists
        }
        XCTAssertTrue(gone, "öğe hâlâ ekranda: \(element)", file: file, line: line)
    }

    /// Öğe görünene kadar bekleyip dokunur.
    func tap(_ element: XCUIElement, timeout: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        assertExists(element, timeout: timeout, file: file, line: line)
        element.tap()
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
