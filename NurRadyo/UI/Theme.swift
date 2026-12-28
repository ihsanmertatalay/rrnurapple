import SwiftUI

/// Web sitesinin (App.css) renkleri.
enum Palette {
    static let gold = Color(hex: 0xF5E6A3)          // başlık, vurgu
    static let cream = Color(hex: 0xFFF6CE)         // "RADYO"
    static let creamGlow = Color(hex: 0xFFF8D8)
    static let countdown = Color(hex: 0xFFF4C5)     // kalan süre
    static let bgInner = Color(hex: 0xAC0D0D)       // radial-gradient #ac0d0d → #830c0c → #580909
    static let bgMid = Color(hex: 0x830C0C)
    static let bgOuter = Color(hex: 0x580909)
    static let volumeFill = Color(hex: 0xF00C0C)
    static let volumeThumb = Color(hex: 0xB22222)
    static let dangerText = Color(hex: 0xFFB4B4)
    static let errorText = Color(hex: 0xFFB3B3)
    static let errorTint = Color(hex: 0xFF6363)
    static let ink = Color(hex: 0x1A1A2E)
    static let featuredText = Color(hex: 0x222222)
    static let storeCaption = Color(hex: 0x666666)
    static let wave = Color(hex: 0xF5DCA5)          // amblemdeki yayın dalgaları
}

extension Color {
    /// 0xRRGGBB
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// Görünür alanın boyutu. Web sitesindeki `clamp(min, Nvh, max)` ölçüleri buna göre hesaplanır,
/// böylece ekran yerleşimi her cihazda sitedeki gibi tek ekrana sığar. 1 CSS px = 1 pt.
struct Viewport: Equatable {
    var width: CGFloat
    var height: CGFloat

    func vh(_ percent: CGFloat) -> CGFloat { height * percent / 100 }
    func vw(_ percent: CGFloat) -> CGFloat { width * percent / 100 }

    func clampVh(_ minimum: CGFloat, _ percent: CGFloat, _ maximum: CGFloat) -> CGFloat {
        min(max(vh(percent), minimum), maximum)
    }

    func clampVw(_ minimum: CGFloat, _ percent: CGFloat, _ maximum: CGFloat) -> CGFloat {
        min(max(vw(percent), minimum), maximum)
    }

    var isShort: Bool { height <= 560 }
    var isNarrow: Bool { width <= 360 }
}

private struct ViewportKey: EnvironmentKey {
    static let defaultValue = Viewport(width: 400, height: 800)
}

private struct MotionPausedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var viewport: Viewport {
        get { self[ViewportKey.self] }
        set { self[ViewportKey.self] = newValue }
    }

    /// Ekran başka bir katmanın (menü, resim modu) arkasındayken sürekli animasyonlar durur;
    /// görünmeyen hareket için işlemci ve pil harcanmaz.
    var motionPaused: Bool {
        get { self[MotionPausedKey.self] }
        set { self[MotionPausedKey.self] = newValue }
    }
}

/// Açık klavyeyi indirir.
@MainActor
func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// CSS `rem` (16 px).
func rem(_ value: CGFloat) -> CGFloat { 16 * value }

extension Font {
    /// Sistem yazı tipi, CSS `rem` ölçüsünde.
    static func rem(_ value: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: 16 * value, weight: weight)
    }

    /// Başlık yazı tipi (web: 'Georgia', serif).
    static func title(size: CGFloat) -> Font {
        .custom("Georgia", fixedSize: size)
    }

    /// Kalan süre yazı tipi (web: 'Courier New', kalın).
    static func countdown(size: CGFloat) -> Font {
        .custom("CourierNewPS-BoldMT", fixedSize: size)
    }
}

extension View {
    /// CSS `text-shadow: 0 0 Npx renk` karşılığı (bulanıklık yarıçapı ≈ N/2).
    func glow(_ color: Color, blur: CGFloat) -> some View {
        shadow(color: color, radius: blur / 2)
    }

    /// İçerik ekrana sığıyorsa kaydırma esnemesi olmasın.
    @ViewBuilder
    func bounceOnlyWhenScrollable() -> some View {
        if #available(iOS 16.4, *) {
            scrollBounceBehavior(.basedOnSize)
        } else {
            self
        }
    }
}

/// Basılınca hafifçe küçülen düğme stili.
struct PressScaleStyle: ButtonStyle {
    var scale: CGFloat = 0.95

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Basılınca hafifçe soluklaşan düğme stili (kart ve satırlar için).
struct PressDimStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
