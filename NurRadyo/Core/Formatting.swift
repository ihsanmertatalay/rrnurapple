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
    static func displayListenerOffset(nowMs: Double) -> Int {
        func seeded(_ seed: Double) -> Double {
            let x = sin(seed) * 10_000
            return x - floor(x)
        }
        let seed = floor(nowMs / 120_000)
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
