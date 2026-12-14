import Foundation

/// Socket.IO v4 (Engine.IO 4) metin paketleri. Dinleyici ekranının ihtiyacı olan kadarı çözülür.
enum SocketPacket: Equatable {
    /// Engine.IO "open": sunucu ping aralığını ve zaman aşımını bildirir (ms).
    case open(pingIntervalMs: Double, pingTimeoutMs: Double)
    /// Engine.IO "ping": "pong" ile yanıtlanmalıdır.
    case ping
    /// Engine.IO "close" ya da Socket.IO "disconnect" / "connect error": bağlantı bitti.
    case closed
    /// Socket.IO varsayılan ad alanına bağlanıldı.
    case connected
    /// Socket.IO olayı. `payload`, olayın ilk bağımsız değişkeninin JSON'udur.
    case event(name: String, payload: Data?)
    case ignored

    static let defaultPingIntervalMs = 25_000.0
    static let defaultPingTimeoutMs = 20_000.0

    /// Bağlantı açılınca varsayılan ad alanına katılmak için gönderilen paket.
    static let connectRequest = "40"
    /// Ping yanıtı.
    static let pong = "3"

    static func parse(_ text: String) -> SocketPacket {
        guard let type = text.first else { return .ignored }
        let body = String(text.dropFirst())
        switch type {
        case "0":
            var interval = defaultPingIntervalMs
            var timeout = defaultPingTimeoutMs
            if let data = body.data(using: .utf8),
               let info = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                if let value = (info["pingInterval"] as? NSNumber)?.doubleValue, value > 0 { interval = value }
                if let value = (info["pingTimeout"] as? NSNumber)?.doubleValue, value > 0 { timeout = value }
            }
            return .open(pingIntervalMs: interval, pingTimeoutMs: timeout)
        case "1":
            return .closed
        case "2":
            return .ping
        case "4":
            return parseSocketIO(body)
        default:
            return .ignored
        }
    }

    private static func parseSocketIO(_ packet: String) -> SocketPacket {
        guard let type = packet.first else { return .ignored }
        switch type {
        case "0":
            return .connected
        case "1", "4":
            return .closed
        case "2":
            guard let start = packet.firstIndex(of: "["),
                  let data = String(packet[start...]).data(using: .utf8),
                  let array = (try? JSONSerialization.jsonObject(with: data)) as? [Any],
                  let name = array.first as? String
            else { return .ignored }
            var payload: Data?
            if array.count > 1 {
                payload = try? JSONSerialization.data(withJSONObject: array[1], options: [.fragmentsAllowed])
            }
            return .event(name: name, payload: payload)
        default:
            return .ignored
        }
    }
}

/// Yeniden bağlanma beklemeleri (Android sürümüyle aynı değerler).
enum Backoff {
    /// Soket: 1 sn'den 10 sn'ye katlanarak artar, ±%50 rastgeleleştirilir. `attempt` 1'den başlar.
    static func socketDelay(attempt: Int, jitter: Double) -> TimeInterval {
        let base = min(1.0 * pow(2.0, Double(max(attempt, 1) - 1)), 10.0)
        let value = base * (0.5 + min(max(jitter, 0), 1))
        return min(max(value, 0.5), 10.0)
    }

    /// Yayın: çevrimdışıyken 3 sn; çevrimiçiyken 0,5 sn'den 5 sn'ye artar. `attempt` 1'den başlar.
    static func streamDelay(attempt: Int, online: Bool) -> TimeInterval {
        guard online else { return 3.0 }
        return min(0.5 * pow(1.5, Double(max(attempt, 1) - 1)), 5.0)
    }
}
