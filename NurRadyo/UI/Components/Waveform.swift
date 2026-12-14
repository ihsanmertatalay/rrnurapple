import SwiftUI

/// Sağdan sola dolan ses dalgası (web'deki `.audio-waveform`). Yükseklikler oynatıcının verdiği
/// ses seviyesinden (logaritmik ölçek) hesaplanır; bkz. `RadioPlayer.currentLevel()`.
struct Waveform: View {
    let active: Bool
    let height: CGFloat
    let verticalPadding: CGFloat
    /// Çubuklar arası boşluk (web: telefonda 1 px, geniş ekranda 2 px).
    var gap: CGFloat = 1
    let level: () -> Float

    @StateObject private var model = WaveformModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.motionPaused) private var motionPaused

    var body: some View {
        let bars = model.bars
        let active = active
        let verticalPadding = verticalPadding
        let gap = gap
        return Canvas { context, size in
            let count = bars.count
            let minimumBar: CGFloat = 4
            let barWidth = (size.width - gap * CGFloat(count - 1)) / CGFloat(count)
            let area = size.height - 2 * verticalPadding
            var path = Path()
            for index in 0..<count {
                let barHeight = active ? max(minimumBar, area * CGFloat(bars[index]) / 100) : minimumBar
                path.addRect(CGRect(
                    x: CGFloat(index) * (barWidth + gap),
                    y: (size.height - barHeight) / 2,
                    width: barWidth,
                    height: barHeight
                ))
            }
            context.fill(path, with: .color(Color.white.opacity(0.9)))
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .accessibilityHidden(true)
        .onAppear {
            model.levelProvider = level
            model.setRunning(active && scenePhase == .active && !motionPaused)
        }
        .onDisappear { model.setRunning(false) }
        .onChange(of: active) { value in
            model.reset()
            model.setRunning(value && scenePhase == .active && !motionPaused)
        }
        .onChange(of: scenePhase) { phase in
            model.setRunning(active && phase == .active && !motionPaused)
        }
        .onChange(of: motionPaused) { paused in
            model.setRunning(active && scenePhase == .active && !paused)
        }
    }
}

@MainActor
final class WaveformModel: ObservableObject {
    static let barCount = 77          // 77 çubuk
    static let interval: TimeInterval = 0.05 // her 50 ms'de sağdan yeni çubuk
    static let minimumPercent: Float = 5

    @Published private(set) var bars = [Float](repeating: WaveformModel.minimumPercent, count: WaveformModel.barCount)
    var levelProvider: () -> Float = { 0 }

    private var timer: Timer?

    func reset() {
        bars = [Float](repeating: Self.minimumPercent, count: Self.barCount)
    }

    func setRunning(_ running: Bool) {
        if running {
            guard timer == nil else { return }
            let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in self?.tick() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } else {
            timer?.invalidate()
            timer = nil
        }
    }

    private func tick() {
        guard timer != nil else { return }
        var next = bars
        next.removeFirst()
        next.append(ListenerMath.levelToPercent(levelProvider()))
        bars = next
    }
}
