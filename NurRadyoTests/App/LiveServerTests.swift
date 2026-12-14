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

    func testLiveStreamPlays() async throws {
        let state = try await api.radioState(nowMs: RadioStore.nowMs())
        try XCTSkipUnless(state.isPlaying, "Yayın şu an kapalı")

        let first = try await playLive(tracklessTap: false)
        XCTAssertTrue(first.started, "canlı yayın 45 sn içinde çalmaya başlamalı")
        XCTAssertGreaterThan(first.advanced, 4, "ses 6 sn'de en az 4 sn ilerlemeli")

        // Ses seviyesi ölçümü akış türüne bağlıdır: çalışmazsa dalga grafiği yapay seviyeyle çizilir.
        // Burada yalnızca hangi yolun veri verdiği günlüğe yazılır.
        if first.tapBuffers == 0 {
            _ = try await playLive(tracklessTap: true)
        }
    }

    private struct LiveRun {
        var started: Bool
        var advanced: Double
        var tapBuffers: UInt64
    }

    private func playLive(tracklessTap: Bool) async throws -> LiveRun {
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
        player.allowsTracklessLevelTap = tracklessTap
        player.startPlayback()
        defer { player.stop() }
        XCTAssertTrue(player.isPlaying, "radyo açılmalı")

        let begin = Date()
        while !player.diagnostics.isLivePlaying, Date().timeIntervalSince(begin) < 45 {
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        let startup = Date().timeIntervalSince(begin)
        let started = player.diagnostics.isLivePlaying
        if started { XCTAssertFalse(player.isBuffering) }

        let before = player.diagnostics.position
        var peak: Float = 0
        for _ in 0..<60 {
            try await Task.sleep(nanoseconds: 100_000_000)
            peak = max(peak, player.currentLevel())
        }
        let after = player.diagnostics
        let advanced = after.position - before
        print("NURRADYO-LIVE trackless=\(tracklessTap) startup=\(String(format: "%.1f", startup))s "
            + "advanced=\(String(format: "%.2f", advanced))s tapMode=\(after.levelTapMode.rawValue) "
            + "tapPrepares=\(after.levelTapPrepares) tapBuffers=\(after.processedLevelBuffers) "
            + "itemTracks=\(after.itemTrackCount) audioAssetTracks=\(after.itemAudioAssetTracks) "
            + "peakLevel=\(peak) bufferedAhead=\(player.bufferedAhead)")

        player.stop()
        XCTAssertFalse(player.isPlaying)
        return LiveRun(started: started, advanced: advanced, tapBuffers: after.processedLevelBuffers)
    }
}
