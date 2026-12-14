import SwiftUI

/// Web'deki kayan yazı: metin kutunun sağ kenarından girer, tamamen sola çıkınca baştan başlar
/// (`padding-left: 100%` + `translateX(0 → -100%)`). "Hareketi Azalt" açıksa sabit, ortalı gösterilir.
struct MarqueeText: View {
    let text: String
    let font: Font
    let color: Color
    /// Bir turun süresi (sn).
    let duration: Double
    var kerning: CGFloat = 0
    /// Kenarlarda yumuşak kaybolma (mask-image: linear-gradient(...)).
    var fadeEdges = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.motionPaused) private var motionPaused
    @State private var textWidth: CGFloat = 0
    @State private var startDate = Date()

    var body: some View {
        Group {
            if reduceMotion {
                label
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            } else {
                scrolling
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private var label: some View {
        Text(text)
            .font(font)
            .kerning(kerning)
            .foregroundColor(color)
    }

    private var scrolling: some View {
        // Görünmeyen tek satır kutunun yüksekliğini belirler
        Text(" ")
            .font(font)
            .frame(maxWidth: .infinity)
            .hidden()
            .overlay(
                GeometryReader { proxy in
                    // Yazı saniyede en çok 60 kez kaydırılır; ekran örtülüyken durur
                    TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: motionPaused)) { timeline in
                        label
                            .lineLimit(1)
                            .fixedSize()
                            .background(
                                GeometryReader { inner in
                                    Color.clear.preference(key: MarqueeTextWidthKey.self, value: inner.size.width)
                                }
                            )
                            .offset(x: offset(containerWidth: proxy.size.width, at: timeline.date))
                            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .leading)
                    }
                }
            )
            .onPreferenceChange(MarqueeTextWidthKey.self) { textWidth = $0 }
            .clipped()
            .mask(edgeMask)
            .onChange(of: text) { _ in startDate = Date() }
    }

    private func offset(containerWidth: CGFloat, at date: Date) -> CGFloat {
        guard duration > 0, textWidth > 0 else { return containerWidth }
        let elapsed = max(0, date.timeIntervalSince(startDate))
        let progress = CGFloat((elapsed / duration).truncatingRemainder(dividingBy: 1))
        return containerWidth - progress * (containerWidth + textWidth)
    }

    @ViewBuilder
    private var edgeMask: some View {
        if fadeEdges {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.08),
                    .init(color: .black, location: 0.92),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        } else {
            Rectangle()
        }
    }
}

private struct MarqueeTextWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
