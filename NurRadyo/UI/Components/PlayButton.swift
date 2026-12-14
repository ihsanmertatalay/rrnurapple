import SwiftUI

/// Ortadaki yuvarlak oynat / durdur düğmesi (web'deki `.play-button`).
/// `glyphSize`: ▶ için yazı boyutu (CSS: clamp(1.7rem, 4.5vh, 2.5rem)); ❚❚ bunun %80'i.
struct PlayButton: View {
    let playing: Bool
    /// Radyo açık ama ses henüz gelmiyor: çevresinde dönen halka gösterilir.
    let buffering: Bool
    let enabled: Bool
    let size: CGFloat
    let glyphSize: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(playing ? 0.2 : 0.1))
                Circle()
                    .strokeBorder(Color.white.opacity(playing ? 0.7 : 0.6), lineWidth: size * 0.03)
                if buffering {
                    BufferingRing(lineWidth: size * 0.03)
                }
                PlayGlyph(playing: playing, glyphSize: glyphSize)
                    .fill(Color.white)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
        .animation(.easeInOut(duration: 0.2), value: playing)
        .accessibilityLabel(playing ? Strings.stop : Strings.play)
        .accessibilityValue(buffering ? Strings.connecting : "")
        .accessibilityIdentifier("playButton")
    }
}

/// ▶ ve ❚❚ şekilleri (yazı tipi farklarından etkilenmemek için çizilir).
private struct PlayGlyph: Shape {
    var playing: Bool
    var glyphSize: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let cx = rect.midX
        let cy = rect.midY
        if playing {
            let glyph = glyphSize * 0.8
            let barWidth = glyph * 0.2
            let barHeight = glyph * 0.72
            let gap = glyph * 0.2
            let radius = barWidth * 0.12
            let left = CGRect(x: cx - gap / 2 - barWidth, y: cy - barHeight / 2, width: barWidth, height: barHeight)
            let right = CGRect(x: cx + gap / 2, y: cy - barHeight / 2, width: barWidth, height: barHeight)
            path.addRoundedRect(in: left, cornerSize: CGSize(width: radius, height: radius))
            path.addRoundedRect(in: right, cornerSize: CGSize(width: radius, height: radius))
        } else {
            // Optik olarak ortalamak için hafif sağa kaydırılır
            let height = glyphSize * 0.62
            let width = height * 0.87
            let left = cx - width / 2 + width * 0.1
            path.move(to: CGPoint(x: left, y: cy - height / 2))
            path.addLine(to: CGPoint(x: left + width, y: cy))
            path.addLine(to: CGPoint(x: left, y: cy + height / 2))
            path.closeSubpath()
        }
        return path
    }
}

private struct BufferingRing: View {
    let lineWidth: CGFloat

    var body: some View {
        TimelineView(.animation) { timeline in
            let turns = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.1) / 1.1
            Circle()
                .inset(by: lineWidth / 2)
                .trim(from: 0, to: 0.22)
                .stroke(Palette.gold, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(turns * 360 - 90))
        }
        .accessibilityHidden(true)
    }
}
