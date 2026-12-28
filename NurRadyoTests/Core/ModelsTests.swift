import XCTest
#if canImport(NurRadyoCore)
@testable import NurRadyoCore
#else
@testable import NurRadyo
#endif

final class ModelsTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    func testRadioStateFromLiveServerSample() throws {
        let json = """
        {"isPlaying":true,"currentTrack":{"id":"29c3b2db-5117-44aa-a3ca-fc18ae6ab9ee","filename":"kuran-9.mp3",
        "name":"kuran-9","reader":"İbrahim Saruhan","description":"Kur'an'ı Kerim Tilaveti.","addedAt":"2026-12-09T17:08:34.268Z",
        "size":8911350,"duration":371,"type":"audio/mpeg","loudness":{"i":-18.1,"tp":-4.5}},"currentIndex":535,
        "playlistLength":755,"listeners":8,"trackStartTime":1797262949050,"serverTime":1797263151740}
        """
        let state = try decode(RadioState.self, json)
        XCTAssertTrue(state.isPlaying)
        XCTAssertEqual(state.listeners, 8)
        XCTAssertEqual(state.trackStartTime, 1_797_262_949_050)
        XCTAssertEqual(state.serverTime, 1_797_263_151_740)
        XCTAssertEqual(state.currentTrack?.id, "29c3b2db-5117-44aa-a3ca-fc18ae6ab9ee")
        XCTAssertEqual(state.currentTrack?.readerText, "İbrahim Saruhan")
        XCTAssertEqual(state.currentTrack?.descriptionText, "Kur'an'ı Kerim Tilaveti.")
        XCTAssertEqual(state.currentTrack?.duration, 371)
    }

    func testRadioStateListenerBoost() throws {
        let state = try decode(RadioState.self, #"{"listeners":2,"listenerBoost":{"min":40,"max":55}}"#)
        XCTAssertEqual(state.listenerBoost, ListenerBoost(min: 40, max: 55))
        XCTAssertNil(try decode(RadioState.self, #"{"listeners":2}"#).listenerBoost)
        XCTAssertNil(try decode(RadioState.self, #"{"listeners":2,"listenerBoost":"yok"}"#).listenerBoost)
    }

    func testRadioStateToleratesMissingAndOddFields() throws {
        let empty = try decode(RadioState.self, "{}")
        XCTAssertEqual(empty, RadioState())

        let odd = try decode(RadioState.self, """
        {"isPlaying":1,"currentTrack":null,"listeners":"12","trackStartTime":"1700000000000","serverTime":null}
        """)
        XCTAssertTrue(odd.isPlaying)
        XCTAssertNil(odd.currentTrack)
        XCTAssertEqual(odd.listeners, 12)
        XCTAssertEqual(odd.trackStartTime, 1_700_000_000_000)
        XCTAssertNil(odd.serverTime)

        let brokenTrack = try decode(RadioState.self, #"{"isPlaying":true,"currentTrack":"yok"}"#)
        XCTAssertTrue(brokenTrack.isPlaying)
        XCTAssertNil(brokenTrack.currentTrack)
    }

    func testTrackBlankTextsAreNil() throws {
        let track = try decode(Track.self, #"{"id":7,"reader":"   ","description":"\n"}"#)
        XCTAssertEqual(track.id, "7")
        XCTAssertNil(track.readerText)
        XCTAssertNil(track.descriptionText)
        XCTAssertNil(track.duration)
    }

    func testLinksAndLossyArray() throws {
        let json = """
        [{"id":"a","name":"YouTube'den İzle","url":"https://www.youtube.com/@x","icon":null,"iconId":"youtube"},
         "bozuk kayıt",
         {"id":"b","name":"Özel","url":"https://example.com","iconId":null,"customIcon":"abc.png"},
         {"name":"Kimliksiz","url":"https://example.org"}]
        """
        let links = try decode(LossyArray<LinkItem>.self, json).elements
        XCTAssertEqual(links.count, 3)
        XCTAssertEqual(links[0].iconId, "youtube")
        XCTAssertNil(links[0].customIcon)
        XCTAssertEqual(links[1].customIcon, "abc.png")
        XCTAssertNil(links[1].iconId)
        XCTAssertEqual(links[2].id, "Kimliksiz|https://example.org")
    }

    func testSlidesRequireFilename() throws {
        let slides = try decode(LossyArray<Slide>.self, #"[{"id":"1","filename":"a.jpg","width":10},{"id":"2"}]"#).elements
        XCTAssertEqual(slides, [Slide(id: "1", filename: "a.jpg")])
    }

    func testNoticesReadersAbout() throws {
        let notices = try decode(LossyArray<NoticeText>.self, #"[{"id":"n","text":"Duyuru"},{"id":"m"}]"#).elements
        XCTAssertEqual(notices.map(\.text), ["Duyuru", ""])
        let readers = try decode(LossyArray<Reader>.self, #"[{"id":"r","name":"Mustafa Sungur","description":"…"}]"#).elements
        XCTAssertEqual(readers.first?.name, "Mustafa Sungur")
        XCTAssertEqual(try decode(AboutResponse.self, #"{"text":"Hakkında"}"#).text, "Hakkında")
        XCTAssertEqual(try decode(AboutResponse.self, "{}").text, "")
    }

    func testContactRequestEncoding() throws {
        let request = ContactRequest(name: "Ali", email: "", phone: "", message: "Selam", openedAt: 1_700_000_000_123)
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any]
        XCTAssertEqual(object?["name"] as? String, "Ali")
        XCTAssertEqual(object?["website"] as? String, "")
        XCTAssertEqual((object?["openedAt"] as? NSNumber)?.int64Value, 1_700_000_000_123)
    }
}
