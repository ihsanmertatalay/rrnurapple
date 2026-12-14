import Combine
import Foundation

/// Uyku zamanlayıcısı. Süre dolunca oynatıcı sesi yavaşça kısıp radyoyu durdurur.
@MainActor
final class SleepTimer: ObservableObject {
    /// Bitiş zamanı; zamanlayıcı kurulu değilse `nil`.
    @Published private(set) var endAt: Date?

    func start(minutes: Int) {
        guard minutes > 0 else { return }
        endAt = Date().addingTimeInterval(TimeInterval(minutes) * 60)
    }

    func extend(minutes: Int) {
        guard let current = endAt else { return }
        endAt = current.addingTimeInterval(TimeInterval(minutes) * 60)
    }

    func cancel() {
        if endAt != nil { endAt = nil }
    }
}
