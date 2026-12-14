import SwiftUI

/// Sosyal medya / marka ikonu (24×24 birimlik SVG yollarından çizilir, her boyutta keskin kalır).
struct BrandIconView: View {
    let iconId: String?

    var body: some View {
        let layers = BrandIconCache.layers(for: iconId)
        Canvas { context, size in
            let scale = min(size.width, size.height) / 24
            let transform = CGAffineTransform(
                translationX: (size.width - 24 * scale) / 2,
                y: (size.height - 24 * scale) / 2
            ).scaledBy(x: scale, y: scale)
            for layer in layers {
                context.fill(layer.path.applying(transform), with: .color(layer.color))
            }
        }
        .accessibilityHidden(true)
    }
}

@MainActor
private enum BrandIconCache {
    struct Layer {
        let color: Color
        let path: Path
    }

    private static var cache: [String: [Layer]] = [:]

    static func layers(for iconId: String?) -> [Layer] {
        let spec = BrandIconData.spec(for: iconId)
        if let cached = cache[spec.id] { return cached }
        let layers = spec.layers.map { Layer(color: Color(hex: $0.color), path: Path(svg: $0.path)) }
        cache[spec.id] = layers
        return layers
    }
}

extension Path {
    init(svg data: String) {
        self.init()
        for command in SVGPath.parse(data) {
            switch command {
            case .move(let point):
                move(to: CGPoint(x: point.x, y: point.y))
            case .line(let point):
                addLine(to: CGPoint(x: point.x, y: point.y))
            case .cubic(let control1, let control2, let end):
                addCurve(
                    to: CGPoint(x: end.x, y: end.y),
                    control1: CGPoint(x: control1.x, y: control1.y),
                    control2: CGPoint(x: control2.x, y: control2.y)
                )
            case .close:
                closeSubpath()
            }
        }
    }
}
