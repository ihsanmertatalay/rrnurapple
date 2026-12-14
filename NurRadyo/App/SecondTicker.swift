import Combine
import Foundation

/// Saniyede bir, saniye başlarına hizalı olarak güncellenen saat. Kalan süre, dinleyici sayısı ve
/// uyku zamanlayıcısı göstergeleri bunu izler. Uygulama ekranda değilken durur.
@MainActor
final class SecondTicker: ObservableObject {
    @Published private(set) var now = Date()

    private var task: Task<Void, Never>?

    var nowMs: Double { now.timeIntervalSince1970 * 1000 }

    func setRunning(_ running: Bool) {
        if running {
            guard task == nil else { return }
            now = Date()
            task = Task { [weak self] in
                while !Task.isCancelled {
                    let fraction = Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1)
                    let wait = max(0.05, 1 - fraction)
                    try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                    guard !Task.isCancelled, let self else { return }
                    self.now = Date()
                }
            }
        } else {
            task?.cancel()
            task = nil
        }
    }
}
