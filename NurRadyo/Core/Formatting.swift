import Foundation

enum Formatting {
    static let turkish = Locale(identifier: "tr_TR")

    /// saniye → d:ss (ör. 85 → "1:25")
    static func duration(_ seconds: Int) -> String {
        let value = max(0, seconds)
        return "\(value / 60):\(twoDigits(value % 60))"
    }

    /// saniye → s:dd:ss ya da dd:ss (uyku zamanlayıcısı)
    static func sleepTime(_ totalSeconds: Int) -> String {
        let value = max(0, totalSeconds)
        let hours = value / 3600
        let minutes = (value % 3600) / 60
        let seconds = value % 60
        if hours > 0 {
            return "\(hours):\(twoDigits(minutes)):\(twoDigits(seconds))"
        }
        return "\(twoDigits(minutes)):\(twoDigits(seconds))"
    }

    static func twoDigits(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }

    /// Özel zamanlayıcıdaki hazır süre etiketleri: 45 → "45 dk", 60 → "1 saat", 90 → "1,5 saat".
    static func presetLabel(minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) dk" }
        if minutes % 60 == 0 { return "\(minutes / 60) saat" }
        return "\(minutes / 60),5 saat"
    }

    static func uppercased(_ text: String) -> String {
        text.uppercased(with: turkish)
    }

    /// Kayan duyuru şeridinin bir tur süresi (sn): uzunluktan bağımsız sabit, okunabilir hız.
    static func noticeDuration(characterCount: Int) -> Double {
        max(14, (Double(characterCount) * 0.28 + 8).rounded())
    }
}

/// Web sitesi ve Android sürümüyle aynı hesaplar.
enum ListenerMath {
    /// Gösterilen dinleyici sayısına eklenen, 2 dakikalık pencerelerde değişen sayı.
    /// Aralık sunucudan gelir; gelmediyse (eski sunucu) sabit formül kullanılır.
    static func displayListenerOffset(nowMs: Double, boost: ListenerBoost? = nil) -> Int {
        func seeded(_ seed: Double) -> Double {
            let x = sin(seed) * 10_000
            return x - floor(x)
        }
        let seed = floor(nowMs / 120_000)
        if let boost, boost.min >= 0, boost.max >= boost.min, boost.max < 1_000_000_000 {
            return boost.min + Int(floor(seeded(seed) * Double(boost.max - boost.min + 1)))
        }
        let base = Int(floor(seeded(seed) * 11)) + 23
        let direction = seeded(seed + 99) > 0.5 ? 1 : -1
        return min(max(base + direction, 33), 43)
    }

    /// Parçanın kalan süresi (sn); bilinmiyorsa `nil`.
    /// - Parameters:
    ///   - nowMs: cihaz saati (ms)
    ///   - clockOffsetMs: sunucu saati − cihaz saati
    ///   - bufferedAhead: oynatıcının çalınan andan ne kadar ilerisini indirdiği (sn)
    static func remainingSeconds(
        state: RadioState,
        nowMs: Double,
        clockOffsetMs: Double,
        bufferedAhead: Double
    ) -> Int? {
        guard state.isPlaying,
              let start = state.trackStartTime,
              let duration = state.currentTrack?.duration, duration > 0
        else { return nil }
        var elapsed = (nowMs + clockOffsetMs - start) / 1000
        // Dinleyici yayını tampon kadar geriden duyar; bu gecikmeyi düş
        if bufferedAhead > 0, bufferedAhead < 30 { elapsed -= bufferedAhead }
        return max(0, Int((duration - elapsed).rounded()))
    }

    /// Uyku zamanlayıcısında kalan süre (sn, yukarı yuvarlanır).
    static func sleepRemaining(endAtMs: Double?, nowMs: Double) -> Int {
        guard let endAtMs else { return 0 }
        return max(0, Int(((endAtMs - nowMs) / 1000).rounded(.up)))
    }

    /// Dalga grafiği çubuğu yüksekliği (%): sessizlik %5, aksi halde logaritmik %5–100.
    static func levelToPercent(_ rms: Float) -> Float {
        guard rms.isFinite, rms >= 0.005 else { return 5 }
        let value = 5 + (log10(min(rms, 1) * 100 + 1) / log10(101)) * 95
        return min(max(value, 5), 100)
    }

    /// Konuşma ritmine benzeyen ses seviyesi (0…~0,8). Canlı yayının ses örneklerine erişilemediği
    /// için dalga grafiği bununla çizilir: heceleri, kelimeleri ve nefes araları olan, aynı an için
    /// hep aynı değeri veren bir zarf. `time` saniye cinsindendir.
    static func speechLikeLevel(at time: Double) -> Float {
        guard time.isFinite, abs(time) < 1e12 else { return 0 }
        let drift = smoothNoise(time * 0.19, seed: 11)     // okuyuşun genel yüksekliği
        let pause = smoothNoise(time * 0.9, seed: 53)      // nefes araları
        let word = smoothNoise(time * 2.6, seed: 23)
        let syllable = smoothNoise(time * 6.7, seed: 37)
        let fine = smoothNoise(time * 17.0, seed: 71)
        let gate = smoothStep(0.08, 0.20, pause)
        var loudness = (0.33 + 0.25 * drift) + 0.45 * (word - 0.5) + 0.40 * (syllable - 0.5) + 0.22 * (fine - 0.5)
        loudness = min(max(loudness, 0.06), 0.95) * gate
        // `levelToPercent` logaritmiktir; çubuk yüksekliği "loudness" ile doğru orantılı olsun
        return Float((pow(101, loudness) - 1) / 100)
    }

    private static func smoothStep(_ low: Double, _ high: Double, _ value: Double) -> Double {
        let t = min(max((value - low) / (high - low), 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// Tam sayı noktalarında rastgele (ama tekrarlanabilir) değerler arasında yumuşak geçiş; 0…1.
    private static func smoothNoise(_ x: Double, seed: UInt64) -> Double {
        let base = x.rounded(.down)
        let fraction = x - base
        let index = UInt64(bitPattern: Int64(base))
        let a = latticeValue(index, seed: seed)
        let b = latticeValue(index &+ 1, seed: seed)
        let t = fraction * fraction * (3 - 2 * fraction)
        return a + (b - a) * t
    }

    private static func latticeValue(_ index: UInt64, seed: UInt64) -> Double {
        // SplitMix64 karıştırıcısı
        var z = index &+ seed &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }

    /// Ses çubuğu 0,1 adımlarla ilerler.
    static func snapVolume(_ value: Double) -> Double {
        (min(max(value, 0), 1) * 10).rounded() / 10
    }
}

enum Validation {
    /// Web formundaki desenle aynı: `^[^\s@]+@[^\s@]+\.[^\s@]{2,}$`
    static func isValidEmail(_ text: String) -> Bool {
        text.range(of: "^[^\\s@]+@[^\\s@]+\\.[^\\s@]{2,}$", options: .regularExpression) != nil
    }
}

/// Menüde gösterilecek bağlantıların seçimi.
enum LinkRules {
    enum Featured: Equatable {
        case appStore
        case youtube
    }

    /// iOS uygulamasında gösterilmeyen bağlantılar: başka platformların mağazaları / kurulum dosyaları
    /// (App Store kuralı 2.3.10) ve iPhone'a web kısayolu ekleme anlatımı (uygulama zaten kurulu).
    static func isHiddenOnIOS(_ link: LinkItem) -> Bool {
        let url = link.url.lowercased()
        let name = link.name.lowercased(with: Formatting.turkish)
        if url.isEmpty { return true }
        let blockedHosts = ["play.google.com", "market://", "appgallery.huawei", "galaxy.store", ".apk"]
        if blockedHosts.contains(where: { url.contains($0) }) { return true }
        let blockedWords = ["android", "play store", "google play", "apk", "kısa yol", "kısayol"]
        return blockedWords.contains(where: { name.contains($0) })
    }

    /// Menünün üstünde beyaz kart olarak öne çıkarılan bağlantılar.
    static func featured(_ link: LinkItem) -> Featured? {
        let url = link.url.lowercased()
        if url.contains("apps.apple.com") || url.contains("itunes.apple.com") { return .appStore }
        if link.iconId == "youtube" || url.contains("youtube.com") || url.contains("youtu.be") {
            return .youtube
        }
        return nil
    }

    /// Yalnızca güvenli şemalar açılır.
    static func openableURL(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else { return nil }
        return ["http", "https", "mailto", "tel"].contains(scheme) ? url : nil
    }
}
