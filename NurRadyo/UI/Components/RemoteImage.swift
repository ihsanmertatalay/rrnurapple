import SwiftUI

/// Ağdan gelen resim; yüklenene kadar `placeholder` gösterilir.
struct RemoteImage<Placeholder: View>: View {
    let url: URL?
    /// Resmin uzun kenarı için üst sınır (piksel).
    var maxPixelSize: CGFloat = 256
    var contentMode: ContentMode = .fill
    @ViewBuilder var placeholder: () -> Placeholder

    @EnvironmentObject private var loader: ImageLoader
    @State private var loaded: UIImage?
    @State private var loadedURL: URL?

    var body: some View {
        let ready = current
        ZStack {
            if let ready {
                Image(uiImage: ready)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            guard let url else {
                loaded = nil
                loadedURL = nil
                return
            }
            let image = await loader.image(for: url, maxPixelSize: maxPixelSize)
            guard !Task.isCancelled else { return }
            loaded = image
            loadedURL = url
        }
    }

    private var current: UIImage? {
        guard let url else { return nil }
        if loadedURL == url, let loaded { return loaded }
        return loader.cached(url, maxPixelSize: maxPixelSize)
    }
}
