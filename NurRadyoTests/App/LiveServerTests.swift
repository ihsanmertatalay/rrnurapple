import XCTest
@testable import NurRadyo

/// Gerçek sunucuya (api.nurradyo.com) karşı uçtan uca sınamalar: REST, anlık bağlantı ve canlı ses.
/// İnternet gerektirir; `SKIP_LIVE_TESTS=1` ortam değişkeniyle atlanabilir.
@MainActor
final class LiveServerTests: XCTestCase {
    private var api: RadioAPI!

    override func setUp() async throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SKIP_LIVE_TESTS"] == "1", "Canlı sınamalar kapalı")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        api = RadioAPI(
            baseURL: AppEnvironment.apiBaseURL,
            transport: URLSessionTransport(session: URLSession(configuration: configuration)),
            userAgent: "NurRadyo-iOS-Tests"
        )
    }

    func testRestEndpointsDecode() async throws {
        let state = try await api.radioState(nowMs: RadioStore.nowMs())
        XCTAssertNotNil(state.serverTime, "sunucu saati gelmeli")
        if state.isPlaying {
            XCTAssertNotNil(state.currentTrack)
            XCTAssertNotNil(state.trackStartTime)
        }
        // İçerik uçları boş olabilir ama çözümlenebilmeli
        _ = try await api.links()
        _ = try await api.readers()
        _ = try await api.about()
        _ = try await api.noticeTexts()
        _ = try await api.slides()
    }

    func testSocketDeliversRadioState() async throws {
        var connected = false
        var events: [String] = []
        var decoded: RadioState?
        let socket = RadioSocket(
            url: api.socketURL,
            onConnected: { connected = true },
            onEvent: { name, payload in
                events.append(name)
                if name == "radio-state", let payload {
                    decoded = try? JSONDecoder().decode(RadioState.self, from: payload)
                }
            }
        )
        socket.connect()
        defer { socket.disconnect() }

        let deadline = Date().addingTimeInterval(20)
        while decoded == nil, Date() < deadline {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertTrue(connected, "soket bağlanmalı")
        XCTAssertTrue(socket.isConnected)
        XCTAssertTrue(events.contains("radio-state"), "bağlanınca yayın durumu gelmeli; gelenler: \(events)")
        XCTAssertNotNil(decoded?.serverTime)
    }

    func testLiveStreamPlaysAndIsMetered() async throws {
        let state = try await api.radioState(nowMs: RadioStore.nowMs())
        try XCTSkipUnless(state.isPlaying, "Yayın şu an kapalı")

        let suite = "nurradyo.live-test"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let api = try XCTUnwrap(self.api)
        let player = RadioPlayer(
            streamURL: { api.streamURL(nowMs: RadioStore.nowMs()) },
            isOnline: { true },
            sleepTimer: SleepTimer(),
            appName: "Test",
            defaults: defaults
        )
        player.startPlayback()
        defer { player.stop() }
        XCTAssertTrue(player.isPlaying, "radyo açılmalı")

        let started = Date()
        while !player.diagnostics.isLivePlaying, Date().timeIntervalSince(started) < 45 {
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        let startup = Date().timeIntervalSince(started)
        XCTAssertTrue(player.diagnostics.isLivePlaying, "canlı yayın 45 sn içinde çalmaya başlamalı")
        XCTAssertFalse(player.isBuffering)

        let before = player.diagnostics.position
        var peak: Float = 0
        for _ in 0..<60 {
            try await Task.sleep(nanoseconds: 100_000_000)
            peak = max(peak, player.currentLevel())
        }
        let after = player.diagnostics
        print("NURRADYO-LIVE startup=\(String(format: "%.1f", startup))s advanced=\(after.position - before)s "
            + "tapBuffers=\(after.processedLevelBuffers) peakLevel=\(peak) bufferedAhead=\(player.bufferedAhead)")
        XCTAssertGreaterThan(after.position - before, 4, "ses 6 sn'de en az 4 sn ilerlemeli")
        XCTAssertGreaterThan(after.processedLevelBuffers, 0, "ses seviyesi ölçümü çalışmalı")

        player.stop()
        XCTAssertFalse(player.isPlaying)
    }
}
