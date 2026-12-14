import SwiftUI

/// Tam ekran resim modu: slaytlar karışık sırayla 30 sn'de bir değişir, ekran kararmaz,
/// dokununca kapanır. Radyo arkada çalmaya devam eder.
struct Slideshow: View {
    let slides: [Slide]
    let onClose: () -> Void

    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var loader: ImageLoader
    @State private var image: UIImage?
    @State private var visible = false
    @State private var hintOpacity: Double = 0

    private static let interval: UInt64 = 30_000_000_000
    private static let fade: Double = 0.5

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black
                if let image {
                    // Telefonda tam ekranı kaplasın; geniş ekranda (tablet) resim bütün görünsün
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: proxy.size.width >= 768 ? .fit : .fill)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .opacity(visible ? 1 : 0)
                        .scaleEffect(visible ? 1 : 1.02)
                        .accessibilityLabel(Strings.slide)
                } else {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(.white)
                }
                VStack {
                    Spacer()
                    Text(Strings.slideshowHint)
                        .font(.rem(0.85))
                        .foregroundColor(Color.white.opacity(0.7))
                        .padding(.horizontal, rem(1))
                        .padding(.vertical, rem(0.5))
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.black.opacity(0.6)))
                        .opacity(hintOpacity)
                        .padding(.bottom, 30 + proxy.safeAreaInsets.bottom)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture(perform: onClose)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Strings.menuSlideshow)
        .accessibilityHint(Strings.slideshowHint)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.escape, onClose)
        .accessibilityIdentifier("slideshow")
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .task { await showHint() }
        .task { await run() }
    }

    private func showHint() async {
        withAnimation(.easeOut(duration: 0.4)) { hintOpacity = 1 }
        try? await Task.sleep(nanoseconds: 2_800_000_000)
        guard !Task.isCancelled else { return }
        withAnimation(.easeIn(duration: 1.2)) { hintOpacity = 0 }
    }

    private func run() async {
        let order = slides.shuffled()
        guard !order.isEmpty else { return }
        let bounds = UIScreen.main.nativeBounds
        let maxPixelSize = min(max(bounds.width, bounds.height), 2732)
        var index = 0
        while !Task.isCancelled {
            let url = environment.api.slideURL(filename: order[index].filename)
            let next = await loader.image(for: url, maxPixelSize: maxPixelSize)
            if Task.isCancelled { return }
            guard let next else {
                // İndirilemedi: kısa bir beklemeden sonra sıradakini dene
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                index = (index + 1) % order.count
                continue
            }
            image = next
            withAnimation(.easeInOut(duration: Self.fade)) { visible = true }
            guard order.count > 1 else { return }

            // Sıradaki resmi önceden indir
            let following = (index + 1) % order.count
            let followingURL = environment.api.slideURL(filename: order[following].filename)
            let preload = Task { _ = await loader.image(for: followingURL, maxPixelSize: maxPixelSize) }

            try? await Task.sleep(nanoseconds: Self.interval)
            if Task.isCancelled {
                preload.cancel()
                return
            }
            withAnimation(.easeInOut(duration: Self.fade)) { visible = false }
            try? await Task.sleep(nanoseconds: UInt64(Self.fade * 1_000_000_000))
            index = following
        }
    }
}
