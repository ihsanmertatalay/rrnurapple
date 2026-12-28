import XCTest
#if canImport(NurRadyoCore)
@testable import NurRadyoCore
#else
@testable import NurRadyo
#endif

final class HelpersTests: XCTestCase {
    func testDurationFormatting() {
        XCTAssertEqual(Formatting.duration(0), "0:00")
        XCTAssertEqual(Formatting.duration(85), "1:25")
        XCTAssertEqual(Formatting.duration(3600), "60:00")
        XCTAssertEqual(Formatting.duration(-5), "0:00")
        XCTAssertEqual(Formatting.sleepTime(59), "00:59")
        XCTAssertEqual(Formatting.sleepTime(900), "15:00")
        XCTAssertEqual(Formatting.sleepTime(3725), "1:02:05")
    }

    func testPresetLabelsAndUppercase() {
        XCTAssertEqual(Formatting.presetLabel(minutes: 45), "45 dk")
        XCTAssertEqual(Formatting.presetLabel(minutes: 60), "1 saat")
        XCTAssertEqual(Formatting.presetLabel(minutes: 90), "1,5 saat")
        XCTAssertEqual(Formatting.presetLabel(minutes: 180), "3 saat")
        XCTAssertEqual(Formatting.uppercased("dakika"), "DAKİKA")
        XCTAssertEqual(Formatting.uppercased("kaldı"), "KALDI")
        XCTAssertEqual(Formatting.noticeDuration(characterCount: 0), 14)
        XCTAssertEqual(Formatting.noticeDuration(characterCount: 100), 36)
    }

    /// Değerler web sitesindeki JavaScript işleviyle üretildi.
    func testListenerOffsetMatchesWebsite() {
        let samples: [(Double, Int)] = [
            (1_797_263_151_740, 33), (1_797_263_271_740, 33), (1_700_000_000_000, 33),
            (1_750_000_000_000, 33), (1_800_000_000_000, 33), (1_797_280_000_000, 33),
        ]
        for (now, expected) in samples {
            XCTAssertEqual(ListenerMath.displayListenerOffset(nowMs: now), expected)
        }
        for step in 0..<500 {
            let value = ListenerMath.displayListenerOffset(nowMs: 1_700_000_000_000 + Double(step) * 120_000)
            XCTAssertTrue((33...43).contains(value))
        }
    }

    /// Aralık admin panelden gelir; değerler web sitesindeki JavaScript işleviyle üretildi.
    func testListenerOffsetWithBoostMatchesWebsite() {
        let samples: [(now: Double, small: Int, wide: Int)] = [
            (1_797_549_642_572, 53, 830), (1_700_000_000_000, 46, 380),
            (1_765_000_000_000, 45, 347), (1_800_000_123_456, 46, 403),
        ]
        for sample in samples {
            func offset(_ low: Int, _ high: Int) -> Int {
                ListenerMath.displayListenerOffset(nowMs: sample.now, boost: ListenerBoost(min: low, max: high))
            }
            XCTAssertEqual(offset(40, 55), sample.small)
            XCTAssertEqual(offset(0, 1000), sample.wide)
            XCTAssertEqual(offset(33, 33), 33)
            XCTAssertEqual(offset(0, 0), 0)
            // Geçersiz aralıkta sabit formüle dönülür
            XCTAssertTrue((33...43).contains(offset(10, 5)))
        }
    }

    func testEmblemData() {
        XCTAssertGreaterThan(SVGPath.parse(EmblemData.tree).count, 100)
        XCTAssertEqual(SVGPath.parse(EmblemData.sectors).filter { $0 == .close }.count, 3)
        XCTAssertEqual(EmblemData.waveOpacity(at: 0), 0)
        XCTAssertEqual(EmblemData.waveOpacity(at: 0.14), 1, accuracy: 0.001)
        XCTAssertEqual(EmblemData.waveOpacity(at: 0.865), 0.14, accuracy: 0.001)
        XCTAssertEqual(EmblemData.waveOpacity(at: 0.97), 0)
    }

    func testRemainingSeconds() {
        let track = Track(id: "t", duration: 371)
        let state = RadioState(isPlaying: true, currentTrack: track, trackStartTime: 1_000_000, serverTime: 1_000_500)
        // 100 sn geçmiş, sunucu saati cihazdan 5 sn ileride
        XCTAssertEqual(ListenerMath.remainingSeconds(state: state, nowMs: 1_095_000, clockOffsetMs: 5_000, bufferedAhead: 0), 271)
        // 4 sn tampon: dinleyici 4 sn geriden duyar
        XCTAssertEqual(ListenerMath.remainingSeconds(state: state, nowMs: 1_095_000, clockOffsetMs: 5_000, bufferedAhead: 4), 275)
        // Anlamsız tampon değeri yok sayılır
        XCTAssertEqual(ListenerMath.remainingSeconds(state: state, nowMs: 1_095_000, clockOffsetMs: 5_000, bufferedAhead: 45), 271)
        // Süre doldu
        XCTAssertEqual(ListenerMath.remainingSeconds(state: state, nowMs: 2_000_000, clockOffsetMs: 0, bufferedAhead: 0), 0)

        var stopped = state
        stopped.isPlaying = false
        XCTAssertNil(ListenerMath.remainingSeconds(state: stopped, nowMs: 1_095_000, clockOffsetMs: 0, bufferedAhead: 0))
        let unknown = RadioState(isPlaying: true, currentTrack: Track(id: "t"), trackStartTime: 1_000_000)
        XCTAssertNil(ListenerMath.remainingSeconds(state: unknown, nowMs: 1_095_000, clockOffsetMs: 0, bufferedAhead: 0))
    }

    func testSleepRemainingRoundsUp() {
        XCTAssertEqual(ListenerMath.sleepRemaining(endAtMs: nil, nowMs: 0), 0)
        XCTAssertEqual(ListenerMath.sleepRemaining(endAtMs: 10_000, nowMs: 9_999), 1)
        XCTAssertEqual(ListenerMath.sleepRemaining(endAtMs: 10_000, nowMs: 9_000), 1)
        XCTAssertEqual(ListenerMath.sleepRemaining(endAtMs: 10_000, nowMs: 8_999), 2)
        XCTAssertEqual(ListenerMath.sleepRemaining(endAtMs: 10_000, nowMs: 20_000), 0)
    }

    func testWaveformLevelAndVolumeSnap() {
        XCTAssertEqual(ListenerMath.levelToPercent(0), 5)
        XCTAssertEqual(ListenerMath.levelToPercent(0.004), 5)
        XCTAssertEqual(ListenerMath.levelToPercent(1), 100, accuracy: 0.001)
        XCTAssertEqual(ListenerMath.levelToPercent(5), 100, accuracy: 0.001)
        XCTAssertEqual(ListenerMath.levelToPercent(.nan), 5)
        let mid = ListenerMath.levelToPercent(0.1)
        XCTAssertEqual(mid, 5 + Float(log10(11.0) / log10(101.0)) * 95, accuracy: 0.01)
        XCTAssertEqual(ListenerMath.snapVolume(0.34), 0.3, accuracy: 0.0001)
        XCTAssertEqual(ListenerMath.snapVolume(0.36), 0.4, accuracy: 0.0001)
        XCTAssertEqual(ListenerMath.snapVolume(-1), 0)
        XCTAssertEqual(ListenerMath.snapVolume(7), 1)
    }

    func testSpeechLikeLevelLooksLikeSpeech() {
        let start = 800_000_000.0
        let levels = (0..<2400).map { ListenerMath.speechLikeLevel(at: start + Double($0) * 0.05) }
        XCTAssertTrue(levels.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1 })
        // Aynı an için hep aynı değer
        XCTAssertEqual(ListenerMath.speechLikeLevel(at: start + 1.25), ListenerMath.speechLikeLevel(at: start + 1.25))
        let percents = levels.map(ListenerMath.levelToPercent)
        let silent = percents.filter { $0 <= 6 }.count
        let loud = percents.filter { $0 >= 55 }.count
        // İki dakikada hem nefes araları hem yüksek heceler bulunur; çoğu zaman ses vardır
        XCTAssertGreaterThan(silent, 20)
        XCTAssertLessThan(silent, 600)
        XCTAssertGreaterThan(loud, 100)
        let mean = percents.reduce(0, +) / Float(percents.count)
        XCTAssertTrue((25...60).contains(mean), "ortalama çubuk yüksekliği: \(mean)")
        // Komşu çubuklar arasında sıçrama olmaz (eğri yumuşaktır)
        let biggestStep = zip(percents, percents.dropFirst()).map { abs($0 - $1) }.max() ?? 0
        XCTAssertLessThan(biggestStep, 45)
        XCTAssertEqual(ListenerMath.speechLikeLevel(at: .nan), 0)
        XCTAssertEqual(ListenerMath.speechLikeLevel(at: .infinity), 0)
    }

    func testEmailValidation() {
        XCTAssertTrue(Validation.isValidEmail("ali@example.com"))
        XCTAssertTrue(Validation.isValidEmail("a.b+c@alt.example.com.tr"))
        XCTAssertFalse(Validation.isValidEmail("ali@example"))
        XCTAssertFalse(Validation.isValidEmail("ali example@x.com"))
        XCTAssertFalse(Validation.isValidEmail("@example.com"))
        XCTAssertFalse(Validation.isValidEmail("ali@@example.com"))
    }

    func testLinkRules() {
        let playStore = LinkItem(id: "1", name: "Play Store Android Uygulama İndir",
                                 url: "https://play.google.com/store/apps/details?id=com.nurradyo.twa&hl=tr")
        let youtube = LinkItem(id: "2", name: "YouTube'den İzle", url: "https://www.youtube.com/@RisaleiNurRadyo/streams", iconId: "youtube")
        let shortcut = LinkItem(id: "3", name: "iPhone Ekran Kısa Yol Oluşturma", url: "https://www.youtube.com/shorts/Ks3AwRoWwYw")
        let instagram = LinkItem(id: "4", name: "Instagram", url: "https://instagram.com/x", iconId: "instagram")
        let apk = LinkItem(id: "5", name: "İndir", url: "https://nurradyo.com/Risale-i%20Nur%20Radyo.apk")
        let empty = LinkItem(id: "6", name: "Boş", url: "")

        XCTAssertTrue(LinkRules.isHiddenOnIOS(playStore))
        XCTAssertTrue(LinkRules.isHiddenOnIOS(shortcut))
        XCTAssertTrue(LinkRules.isHiddenOnIOS(apk))
        XCTAssertTrue(LinkRules.isHiddenOnIOS(empty))
        XCTAssertFalse(LinkRules.isHiddenOnIOS(youtube))
        XCTAssertFalse(LinkRules.isHiddenOnIOS(instagram))

        XCTAssertEqual(LinkRules.featured(youtube), .youtube)
        XCTAssertEqual(LinkRules.featured(LinkItem(id: "7", name: "Kanal", url: "https://youtu.be/abc")), .youtube)
        XCTAssertNil(LinkRules.featured(instagram))

        let appStore = LinkItem(id: "8", name: "iPhone App Store ", url: "https://apps.apple.com/tr/app/risale-i-nur-radyo/id6847299630?l=tr")
        XCTAssertFalse(LinkRules.isHiddenOnIOS(appStore))
        XCTAssertEqual(LinkRules.featured(appStore), .appStore)

        XCTAssertNotNil(LinkRules.openableURL("  https://nurradyo.com  "))
        XCTAssertNotNil(LinkRules.openableURL("mailto:bilgi@nurradyo.com"))
        XCTAssertNil(LinkRules.openableURL("javascript:alert(1)"))
        XCTAssertNil(LinkRules.openableURL("file:///etc/passwd"))
        XCTAssertNil(LinkRules.openableURL("adres değil"))
    }
}
