import Foundation

/// Menü içeriğinin (bağlantılar, okuyanlar, hakkında, duyurular, slaytlar) son hali.
/// Diske yazılır; uygulama açılır açılmaz — internet yokken bile — içerik hazır olur.
struct ContentSnapshot: Codable, Equatable {
    var links: [LinkItem] = []
    var readers: [Reader] = []
    var about: String = ""
    var notices: [NoticeText] = []
    var slides: [Slide] = []
}

struct ContentCache {
    private let fileURL: URL?

    init(fileName: String = "content-v1.json") {
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        fileURL = directory?.appendingPathComponent(fileName)
    }

    func load() -> ContentSnapshot? {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(ContentSnapshot.self, from: data)
    }

    func save(_ snapshot: ContentSnapshot) {
        guard let fileURL, let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
