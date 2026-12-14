import Combine
import ImageIO
import UIKit

/// Slayt ve özel ikon resimlerini indirir. Dosya adları sunucuda benzersiz olduğundan bir kez inen
/// resim diskten okunur; büyük resimler ekrana göre küçültülerek belleğe alınır.
@MainActor
final class ImageLoader: ObservableObject {
    private let memory = NSCache<NSString, UIImage>()
    private let session: URLSession
    private let fixtures: Bool
    private var inflight: [String: Task<UIImage?, Never>] = [:]

    init(fixtures: Bool = false) {
        self.fixtures = fixtures
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 4 << 20, diskCapacity: 200 << 20)
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 60
        session = URLSession(configuration: configuration)
        memory.totalCostLimit = 96 << 20
    }

    /// Bellekteki hazır resim (varsa); görünüm ilk çizimde boş kalmasın diye.
    func cached(_ url: URL, maxPixelSize: CGFloat) -> UIImage? {
        memory.object(forKey: Self.key(url, maxPixelSize) as NSString)
    }

    /// - Parameter maxPixelSize: resmin uzun kenarı en fazla bu kadar piksel olacak şekilde küçültülür.
    func image(for url: URL, maxPixelSize: CGFloat) async -> UIImage? {
        let key = Self.key(url, maxPixelSize)
        if let cached = memory.object(forKey: key as NSString) { return cached }
        if let running = inflight[key] { return await running.value }

        let session = self.session
        let fixtures = self.fixtures
        let task = Task<UIImage?, Never>.detached(priority: .userInitiated) {
            #if DEBUG
            if fixtures { return Self.placeholder(for: url, maxPixelSize: maxPixelSize) }
            #endif
            var request = URLRequest(url: url)
            request.cachePolicy = .returnCacheDataElseLoad
            guard let (data, response) = try? await session.data(for: request),
                  let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode)
            else { return nil }
            return Self.decode(data, maxPixelSize: maxPixelSize)
        }
        inflight[key] = task
        let image = await task.value
        inflight[key] = nil
        if let image {
            let cost = Int(image.size.width * image.scale * image.size.height * image.scale * 4)
            memory.setObject(image, forKey: key as NSString, cost: cost)
        }
        return image
    }

    private static func key(_ url: URL, _ maxPixelSize: CGFloat) -> String {
        "\(Int(maxPixelSize))|\(url.absoluteString)"
    }

    /// Resmi ana iş parçacığı dışında çözer ve küçültür (2400 px'lik bir fotoğraf telefonda ~1/4 bellek tutar).
    nonisolated private static func decode(_ data: Data, maxPixelSize: CGFloat) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as [CFString: Any] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(64, Int(maxPixelSize)),
        ] as [CFString: Any] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    #if DEBUG
    /// Arayüz testlerinde ağa çıkılmaz; resim yerine adresten türetilen renkli bir yüzey çizilir.
    nonisolated private static func placeholder(for url: URL, maxPixelSize: CGFloat) -> UIImage? {
        let side = min(max(maxPixelSize, 64), 1200)
        let size = CGSize(width: side * 0.75, height: side)
        let seed = url.lastPathComponent.unicodeScalars.reduce(UInt32(7)) { ($0 &* 31) &+ $1.value }
        let hue = CGFloat(seed % 360) / 360
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let colors = [
                UIColor(hue: hue, saturation: 0.55, brightness: 0.55, alpha: 1).cgColor,
                UIColor(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.7, brightness: 0.25, alpha: 1).cgColor,
            ] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])
            else { return }
            context.cgContext.drawLinearGradient(
                gradient,
                start: .zero,
                end: CGPoint(x: size.width, y: size.height),
                options: []
            )
        }
    }
    #endif
}
