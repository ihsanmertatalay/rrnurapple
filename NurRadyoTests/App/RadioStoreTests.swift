import XCTest
@testable import NurRadyo

/// Yayın deposunun sabit yanıtlarla (ağa çıkmadan) doğru dolduğunu sınar.
@MainActor
final class RadioStoreTests: XCTestCase {
    private func makeStore(scenario: String) -> RadioStore {
        let api = RadioAPI(
            baseURL: AppEnvironment.apiBaseURL,
            transport: FixtureTransport(scenario: scenario),
            userAgent: "NurRadyo-Tests"
        )
        return RadioStore(api: api, cache: nil, realtime: false)
    }

    private func wait(_ description: String, timeout: TimeInterval = 5, until condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(condition(), description)
    }

    func testLoadsStateAndContent() async {
        let store = makeStore(scenario: "live")
        XCTAssertFalse(store.radioState.isPlaying)
        store.setForeground(true)
        await wait("yayın durumu gelmeli") { store.radioState.isPlaying }
        await wait("içerik gelmeli") { !store.links.isEmpty && !store.readers.isEmpty && !store.slides.isEmpty }

        XCTAssertEqual(store.radioState.currentTrack?.readerText, "Mehmet Akif Hoca")
        XCTAssertEqual(store.radioState.currentTrack?.duration, 1500)
        XCTAssertEqual(store.readers.count, 3)
        XCTAssertEqual(store.notices.count, 2)
        XCTAssertFalse(store.about.isEmpty)
        // Sunucu ve cihaz saati aynı olduğundan fark sıfıra yakın olmalı
        XCTAssertLessThan(abs(store.clockOffsetMs), 2_000)

        let remaining = ListenerMath.remainingSeconds(
            state: store.radioState,
            nowMs: Double(RadioStore.nowMs()),
            clockOffsetMs: store.clockOffsetMs,
            bufferedAhead: 0
        )
        XCTAssertNotNil(remaining)
        XCTAssertEqual(Double(remaining ?? 0), 1500 - 95, accuracy: 5)
    }

    func testOfflineBroadcast() async {
        let store = makeStore(scenario: "offline")
        store.setForeground(true)
        await wait("içerik gelmeli") { !store.links.isEmpty }
        XCTAssertFalse(store.radioState.isPlaying)
        XCTAssertNil(store.radioState.currentTrack)
    }

    func testPlayStoreLinkIsHiddenOnIOS() async {
        let store = makeStore(scenario: "live")
        store.setForeground(true)
        await wait("bağlantılar gelmeli") { !store.links.isEmpty }
        let visible = store.links.filter { !LinkRules.isHiddenOnIOS($0) }
        XCTAssertEqual(store.links.count, 7)
        XCTAssertEqual(visible.count, 6)
        XCTAssertFalse(visible.contains { $0.url.contains("play.google.com") })
        XCTAssertEqual(visible.filter { LinkRules.featured($0) == .youtube }.map(\.name), ["YouTube'den İzle"])
        XCTAssertEqual(visible.filter { LinkRules.featured($0) == .appStore }.map(\.name), ["iPhone App Store"])
    }
}
