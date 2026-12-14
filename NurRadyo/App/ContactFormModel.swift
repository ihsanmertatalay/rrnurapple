import Combine
import Foundation

/// "Bize Ulaşın" formunun durumu ve gönderimi.
@MainActor
final class ContactFormModel: ObservableObject {
    enum Status: Equatable {
        case idle
        case sending
        case sent
        case error(String)
    }

    enum Limits {
        static let name = 100
        static let email = 254
        static let phone = 30
        static let message = 2000
        static let messageMinimum = 5
    }

    @Published var name = "" { didSet { edited(\.name, oldValue: oldValue, limit: Limits.name) } }
    @Published var email = "" { didSet { edited(\.email, oldValue: oldValue, limit: Limits.email) } }
    @Published var phone = "" { didSet { edited(\.phone, oldValue: oldValue, limit: Limits.phone) } }
    @Published var message = "" { didSet { edited(\.message, oldValue: oldValue, limit: Limits.message) } }
    @Published private(set) var status: Status = .idle

    private let send: (ContactRequest) async throws -> Void
    private let now: () -> Date
    private var openedAt: Date
    private var clearing = false

    init(now: @escaping () -> Date = Date.init, send: @escaping (ContactRequest) async throws -> Void) {
        self.send = send
        self.now = now
        openedAt = now()
    }

    /// Form her açıldığında çağrılır. Sunucu, açılıştan çok kısa süre sonra gelen gönderimleri
    /// (otomatik doldurucular) yok saydığı için açılış anı kaydedilir.
    func open() {
        openedAt = now()
        if status == .sent {
            clear()
            status = .idle
        }
    }

    func submit() {
        guard status != .sending else { return }
        let trimmedMessage = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedMessage.count < Limits.messageMinimum {
            status = .error(Strings.contactErrorMessage)
            return
        }
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedEmail.isEmpty, !Validation.isValidEmail(trimmedEmail) {
            status = .error(Strings.contactErrorEmail)
            return
        }
        let request = ContactRequest(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            email: trimmedEmail,
            phone: phone.trimmingCharacters(in: .whitespacesAndNewlines),
            message: trimmedMessage,
            openedAt: Int64((openedAt.timeIntervalSince1970 * 1000).rounded())
        )
        status = .sending
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.send(request)
                self.clear()
                self.status = .sent
            } catch let error as APIError {
                self.status = .error(error.serverMessage ?? Strings.contactErrorNetwork)
            } catch {
                self.status = .error(Strings.contactErrorNetwork)
            }
        }
    }

    private func clear() {
        clearing = true
        name = ""
        email = ""
        phone = ""
        message = ""
        clearing = false
    }

    private func edited(_ keyPath: ReferenceWritableKeyPath<ContactFormModel, String>, oldValue: String, limit: Int) {
        let value = self[keyPath: keyPath]
        if value.count > limit {
            self[keyPath: keyPath] = String(value.prefix(limit))
            return
        }
        // Kullanıcı yazmaya devam edince hata iletisi kalkar
        if !clearing, value != oldValue, case .error = status { status = .idle }
    }
}
