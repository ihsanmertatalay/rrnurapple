import SwiftUI

/// Başlığın üstündeki amblem: uygulama logosundaki ağaç ve etrafa yayılan yayın dalgaları.
/// Ağaç ve maske bir kez çizilir; her karede yalnızca halkalar yenilenir.
struct RadioEmblem: View {
    /// En/boy oranı.
    static let aspectRatio = EmblemGeometry.viewBox.width / EmblemGeometry.viewBox.height

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.motionPaused) private var motionPaused

    var body: some View {
        ZStack {
            // Ekran örtülüyken ve "Hareketi Azalt" açıkken dalgalar sabit durur
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: motionPaused || reduceMotion)) { timeline in
                EmblemWaves(phase: timeline.date.timeIntervalSinceReferenceDate / EmblemData.waveDuration)
            }
            .mask(EmblemWaveMask())
            EmblemTree()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private enum EmblemGeometry {
    static let viewBox = CGRect(x: 30, y: 20, width: 239, height: 246)
    static let waveCenter = CGPoint(x: 149.5, y: 141)
    static let tree = Path(svg: EmblemData.tree)
    static let sectors = Path(svg: EmblemData.sectors)

    /// Amblem birimlerinden görünüm noktalarına dönüşüm.
    static func transform(for size: CGSize) -> CGAffineTransform {
        let unit = size.height / viewBox.height
        return CGAffineTransform(scaleX: unit, y: unit).translatedBy(x: -viewBox.minX, y: -viewBox.minY)
    }
}

private struct EmblemWaves: View {
    let phase: Double

    var body: some View {
        let phase = phase
        Canvas { context, size in
            let unit = size.height / EmblemGeometry.viewBox.height
            let center = EmblemGeometry.waveCenter.applying(EmblemGeometry.transform(for: size))
            for index in 0..<EmblemData.waveCount {
                let progress = (phase + Double(index) / Double(EmblemData.waveCount)).truncatingRemainder(dividingBy: 1)
                let opacity = EmblemData.waveOpacity(at: progress)
                guard opacity > 0 else { continue }
                let span = EmblemData.waveMaxRadius - EmblemData.waveMinRadius
                let radius = CGFloat(EmblemData.waveMinRadius + span * progress) * unit
                let circle = Path(ellipseIn: CGRect(
                    x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2
                ))
                context.stroke(circle, with: .color(Palette.wave.opacity(opacity)), lineWidth: 1.3)
            }
        }
    }
}

/// Dalgaların göründüğü alan: üst ve yan dilimler, dalların çevresi hariç.
private struct EmblemWaveMask: View {
    var body: some View {
        Canvas { context, size in
            let transform = EmblemGeometry.transform(for: size)
            let tree = EmblemGeometry.tree.applying(transform)
            let halo = 8 * size.height / EmblemGeometry.viewBox.height
            context.fill(EmblemGeometry.sectors.applying(transform), with: .color(.black))
            context.blendMode = .destinationOut
            context.stroke(tree, with: .color(.black), style: StrokeStyle(lineWidth: halo, lineJoin: .round))
            context.fill(tree, with: .color(.black), style: FillStyle(eoFill: true))
        }
    }
}

private struct EmblemTree: View {
    var body: some View {
        Canvas { context, size in
            let transform = EmblemGeometry.transform(for: size)
            // Gövde aşağı doğru silikleşir
            context.fill(
                EmblemGeometry.tree.applying(transform),
                with: .linearGradient(
                    Gradient(colors: [.white, .white.opacity(0)]),
                    startPoint: CGPoint(x: 0, y: 222).applying(transform),
                    endPoint: CGPoint(x: 0, y: 265).applying(transform)
                ),
                style: FillStyle(eoFill: true)
            )
        }
    }
}
