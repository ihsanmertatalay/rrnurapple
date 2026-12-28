import Foundation

// Sunucunun (rrnurb) gönderdiği veriler. Çözümleme bilerek hoşgörülüdür: eksik ya da beklenmeyen
// türde bir alan bütün yanıtı geçersiz kılmaz, yalnızca o alan varsayılan değerini alır.

/// `radio-state` olayı ve `/api/radio/state` yanıtı.
struct RadioState: Decodable, Equatable {
    var isPlaying: Bool = false
    var currentTrack: Track?
    var listeners: Int = 0
    /// Parçanın başladığı an (sunucu saati, ms).
    var trackStartTime: Double?
    /// Yanıtın üretildiği an (sunucu saati, ms).
    var serverTime: Double?
    /// Gerçek dinleyiciye eklenen sayının aralığı (admin panelden ayarlanır).
    var listenerBoost: ListenerBoost?

    init(
        isPlaying: Bool = false,
        currentTrack: Track? = nil,
        listeners: Int = 0,
        trackStartTime: Double? = nil,
        serverTime: Double? = nil,
        listenerBoost: ListenerBoost? = nil
    ) {
        self.isPlaying = isPlaying
        self.currentTrack = currentTrack
        self.listeners = listeners
        self.trackStartTime = trackStartTime
        self.serverTime = serverTime
        self.listenerBoost = listenerBoost
    }

    private enum CodingKeys: String, CodingKey {
        case isPlaying, currentTrack, listeners, trackStartTime, serverTime, listenerBoost
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isPlaying = c.flexBool(.isPlaying) ?? false
        currentTrack = try? c.decodeIfPresent(Track.self, forKey: .currentTrack)
        listeners = c.flexInt(.listeners) ?? 0
        trackStartTime = c.flexDouble(.trackStartTime)
        serverTime = c.flexDouble(.serverTime)
        listenerBoost = try? c.decodeIfPresent(ListenerBoost.self, forKey: .listenerBoost)
    }
}

struct ListenerBoost: Decodable, Equatable {
    var min: Int
    var max: Int
}

struct Track: Decodable, Equatable {
    var id: String?
    var name: String?
    var reader: String?
    var description: String?
    /// Saniye cinsinden parça süresi.
    var duration: Double?

    init(id: String? = nil, name: String? = nil, reader: String? = nil, description: String? = nil, duration: Double? = nil) {
        self.id = id
        self.name = name
        self.reader = reader
        self.description = description
        self.duration = duration
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, reader, description, duration
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flexString(.id)
        name = c.flexString(.name)
        reader = c.flexString(.reader)
        description = c.flexString(.description)
        duration = c.flexDouble(.duration)
    }

    /// Boşlukları atılmış, boş değilse okuyan adı.
    var readerText: String? { reader.trimmedNonEmpty }
    /// Boşlukları atılmış, boş değilse açıklama.
    var descriptionText: String? { description.trimmedNonEmpty }
}

struct LinkItem: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var url: String
    var iconId: String?
    var customIcon: String?

    init(id: String, name: String = "", url: String = "", iconId: String? = nil, customIcon: String? = nil) {
        self.id = id
        self.name = name
        self.url = url
        self.iconId = iconId
        self.customIcon = customIcon
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, url, iconId, customIcon
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.flexString(.name) ?? ""
        url = c.flexString(.url) ?? ""
        iconId = c.flexString(.iconId).trimmedNonEmpty
        customIcon = c.flexString(.customIcon).trimmedNonEmpty
        id = c.flexString(.id) ?? "\(name)|\(url)"
    }
}

struct Reader: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var description: String?

    init(id: String, name: String = "", description: String? = nil) {
        self.id = id
        self.name = name
        self.description = description
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, description
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.flexString(.name) ?? ""
        description = c.flexString(.description)
        id = c.flexString(.id) ?? name
    }
}

struct Slide: Codable, Equatable, Identifiable {
    var id: String
    var filename: String

    init(id: String, filename: String) {
        self.id = id
        self.filename = filename
    }

    private enum CodingKeys: String, CodingKey {
        case id, filename
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        filename = try c.decode(String.self, forKey: .filename)
        id = c.flexString(.id) ?? filename
    }
}

struct NoticeText: Codable, Equatable {
    var id: String?
    var text: String

    init(id: String? = nil, text: String = "") {
        self.id = id
        self.text = text
    }

    private enum CodingKeys: String, CodingKey {
        case id, text
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flexString(.id)
        text = c.flexString(.text) ?? ""
    }
}

struct AboutResponse: Decodable {
    var text: String

    private enum CodingKeys: String, CodingKey {
        case text
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = c.flexString(.text) ?? ""
    }
}

struct ContactRequest: Encodable, Equatable {
    var name: String
    var email: String
    var phone: String
    var message: String
    /// Web formundaki bot tuzağı alanı; uygulamada her zaman boş gönderilir.
    var website: String = ""
    /// Formun açıldığı an (ms). Sunucu 3 sn'den hızlı gönderilen formları bot sayar.
    var openedAt: Int64
}

struct ErrorResponse: Decodable {
    var error: String?

    private enum CodingKeys: String, CodingKey {
        case error
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        error = c.flexString(.error)
    }
}

/// Bir dizinin bozuk öğelerini atlayarak çözer (tek hatalı kayıt bütün listeyi düşürmesin).
struct LossyArray<Element: Decodable>: Decodable {
    var elements: [Element]

    private struct Skipped: Decodable {}

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var result: [Element] = []
        while !container.isAtEnd {
            if let element = try? container.decode(Element.self) {
                result.append(element)
            } else {
                _ = try? container.decode(Skipped.self)
            }
        }
        elements = result
    }
}

// MARK: - Hoşgörülü alan okuma

extension KeyedDecodingContainer {
    func flexString(_ key: Key) -> String? {
        if let value = try? decodeIfPresent(String.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Int64.self, forKey: key) { return String(value) }
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return String(value) }
        return nil
    }

    func flexDouble(_ key: Key) -> Double? {
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return value.isFinite ? value : nil }
        if let text = try? decodeIfPresent(String.self, forKey: key) {
            return Double(text.trimmingCharacters(in: .whitespaces))
        }
        return nil
    }

    func flexInt(_ key: Key) -> Int? {
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return value }
        if let value = flexDouble(key), abs(value) < 1e15 { return Int(value.rounded()) }
        return nil
    }

    func flexBool(_ key: Key) -> Bool? {
        if let value = try? decodeIfPresent(Bool.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return value != 0 }
        if let text = try? decodeIfPresent(String.self, forKey: key) {
            switch text.lowercased() {
            case "true", "1": return true
            case "false", "0": return false
            default: return nil
            }
        }
        return nil
    }
}

extension Optional where Wrapped == String {
    /// Baştaki/sondaki boşluklar atılmış metin; boşsa `nil`.
    var trimmedNonEmpty: String? {
        guard let value = self?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }
}
