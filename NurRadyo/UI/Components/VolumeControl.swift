import SwiftUI

/// 🔈 + ses çubuğu (web'deki `.volume-control`, adım 0,1).
struct VolumeControl: View {
    let volume: Double
    let onVolumeChange: (Double) -> Void
    let onToggleMute: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onToggleMute) {
                Text(volume == 0 ? "🔇" : "🔈")
                    .font(.rem(1.2))
                    .frame(minWidth: 32, minHeight: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle(scale: 0.9))
            .accessibilityLabel(volume == 0 ? Strings.unmute : Strings.mute)
            .accessibilityIdentifier("muteButton")

            VolumeSlider(value: volume, onChange: onVolumeChange)
        }
    }
}

private struct VolumeSlider: View {
    let value: Double
    let onChange: (Double) -> Void

    private let thumbRadius: CGFloat = 9
    private let trackHeight: CGFloat = 8

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let usable = max(width - 2 * thumbRadius, 1)
            let fraction = CGFloat(min(max(value, 0), 1))
            ZStack(alignment: .leading) {
                // Kırmızı dolgu ses seviyesine kadar, kalanı yarı saydam beyaz
                Capsule()
                    .fill(Color.white.opacity(0.3))
                    .frame(height: trackHeight)
                Capsule()
                    .fill(Palette.volumeFill)
                    .frame(height: trackHeight)
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: width * fraction)
                    }
                Circle()
                    .fill(Palette.volumeThumb)
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
                    .frame(width: thumbRadius * 2, height: thumbRadius * 2)
                    .shadow(color: Color.black.opacity(0.4), radius: 4, x: 0, y: 2)
                    .offset(x: fraction * usable)
            }
            .frame(width: width, height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let snapped = ListenerMath.snapVolume(Double((gesture.location.x - thumbRadius) / usable))
                        if snapped != value { onChange(snapped) }
                    }
            )
        }
        .frame(width: 120, height: 32) // dokunma alanı; çubuk ortada 8 pt
        .accessibilityElement()
        .accessibilityLabel(Strings.volume)
        .accessibilityValue("%\(Int((value * 100).rounded()))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                onChange(ListenerMath.snapVolume(value + 0.1))
            case .decrement:
                onChange(ListenerMath.snapVolume(value - 0.1))
            @unknown default:
                break
            }
        }
        .accessibilityIdentifier("volumeSlider")
    }
}
