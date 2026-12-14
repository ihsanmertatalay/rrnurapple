import XCTest
@testable import NurRadyo

@MainActor
final class ContactFormModelTests: XCTestCase {
    private final class Recorder {
        var requests: [ContactRequest] = []
        var error: Error?
    }

    private func makeModel(_ recorder: Recorder, now: @escaping () -> Date = Date.init) -> ContactFormModel {
        ContactFormModel(now: now) { request in
            recorder.requests.append(request)
            if let error = recorder.error { throw error }
        }
    }

    private func waitUntilSettled(_ model: ContactFormModel) async {
        for _ in 0..<200 where model.status == .sending {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    func testShortMessageIsRejectedWithoutSending() {
        let recorder = Recorder()
        let model = makeModel(recorder)
        model.message = "  ab  "
        model.submit()
        XCTAssertEqual(model.status, .error(Strings.contactErrorMessage))
        XCTAssertTrue(recorder.requests.isEmpty)
    }

    func testInvalidEmailIsRejected() {
        let recorder = Recorder()
        let model = makeModel(recorder)
        model.message = "Merhaba, selamlar"
        model.email = "abc@"
        model.submit()
        XCTAssertEqual(model.status, .error(Strings.contactErrorEmail))
        XCTAssertTrue(recorder.requests.isEmpty)
    }

    func testEditingClearsError() {
        let model = makeModel(Recorder())
        model.submit()
        XCTAssertEqual(model.status, .error(Strings.contactErrorMessage))
        model.message = "M"
        XCTAssertEqual(model.status, .idle)
    }

    func testSuccessfulSubmitTrimsFieldsAndClearsForm() async {
        let recorder = Recorder()
        let opened = Date(timeIntervalSince1970: 1_700_000_000)
        let model = makeModel(recorder, now: { opened })
        model.open()
        model.name = "  Ali Veli "
        model.email = " ali@example.com "
        model.phone = " 0555 "
        model.message = "  Hayırlı yayınlar dilerim.  "
        model.submit()
        XCTAssertEqual(model.status, .sending)
        await waitUntilSettled(model)

        XCTAssertEqual(model.status, .sent)
        XCTAssertEqual(recorder.requests.count, 1)
        let request = recorder.requests[0]
        XCTAssertEqual(request.name, "Ali Veli")
        XCTAssertEqual(request.email, "ali@example.com")
        XCTAssertEqual(request.phone, "0555")
        XCTAssertEqual(request.message, "Hayırlı yayınlar dilerim.")
        XCTAssertEqual(request.website, "")
        XCTAssertEqual(request.openedAt, 1_700_000_000_000)
        XCTAssertEqual(model.message, "")
        XCTAssertEqual(model.name, "")

        // Form yeniden açılınca "gönderildi" ekranı kalkar
        model.open()
        XCTAssertEqual(model.status, .idle)
    }

    func testServerMessageIsShown() async {
        let recorder = Recorder()
        recorder.error = APIError(statusCode: 429, serverMessage: "Çok fazla mesaj gönderdiniz.")
        let model = makeModel(recorder)
        model.message = "Merhaba, selamlar"
        model.submit()
        await waitUntilSettled(model)
        XCTAssertEqual(model.status, .error("Çok fazla mesaj gönderdiniz."))
        XCTAssertEqual(model.message, "Merhaba, selamlar", "Hata olursa yazılan mesaj silinmemeli")
    }

    func testNetworkFailureShowsGenericMessage() async {
        let recorder = Recorder()
        recorder.error = URLError(.notConnectedToInternet)
        let model = makeModel(recorder)
        model.message = "Merhaba, selamlar"
        model.submit()
        await waitUntilSettled(model)
        XCTAssertEqual(model.status, .error(Strings.contactErrorNetwork))
    }

    func testFieldLimits() {
        let model = makeModel(Recorder())
        model.name = String(repeating: "a", count: 150)
        model.phone = String(repeating: "1", count: 50)
        model.message = String(repeating: "m", count: 2500)
        XCTAssertEqual(model.name.count, ContactFormModel.Limits.name)
        XCTAssertEqual(model.phone.count, ContactFormModel.Limits.phone)
        XCTAssertEqual(model.message.count, ContactFormModel.Limits.message)
    }
}
