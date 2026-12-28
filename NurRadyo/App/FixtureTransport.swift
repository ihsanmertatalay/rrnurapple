#if DEBUG
import Foundation

/// Arayüz testleri için sabit yanıtlar: uygulama ağa çıkmadan, her çalıştırmada aynı içerikle açılır.
/// Yalnızca DEBUG derlemelerinde vardır.
struct FixtureTransport: HTTPTransport {
    /// "live": yayın açık · "offline": yayın kapalı · "contact-error": form gönderimi reddedilir
    let scenario: String

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let url = request.url else { throw URLError(.badURL) }
        try? await Task.sleep(nanoseconds: 50_000_000)
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        var status = 200
        let body: String

        switch url.path {
        case "/api/radio/state":
            if scenario == "offline" {
                body = #"{"isPlaying":false,"currentTrack":null,"listeners":0,"trackStartTime":null,"serverTime":\#(nowMs)}"#
            } else {
                body = """
                {"isPlaying":true,"listeners":12,"trackStartTime":\(nowMs - 95_000),"serverTime":\(nowMs),
                 "currentTrack":{"id":"t1","name":"sozler-23.mp3","reader":"Mehmet Akif Hoca",
                 "description":"Sözler — Yirmi Üçüncü Söz: İman insanı insan eder, belki insanı sultan eder","duration":1500}}
                """
            }
        case "/api/links":
            body = """
            [{"id":"l0","name":"Play Store Android Uygulama İndir","url":"https://play.google.com/store/apps/details?id=x","iconId":null},
             {"id":"l1","name":"YouTube'den İzle","url":"https://www.youtube.com/@RisaleiNurRadyo/streams","iconId":"youtube"},
             {"id":"l6","name":"iPhone App Store","url":"https://apps.apple.com/tr/app/risale-i-nur-radyo/id6847299630","iconId":null},
             {"id":"l2","name":"Instagram","url":"https://instagram.com/nurradyo","iconId":"instagram"},
             {"id":"l3","name":"Telegram","url":"https://t.me/nurradyo","iconId":"telegram"},
             {"id":"l4","name":"WhatsApp","url":"https://wa.me/900000000000","iconId":"whatsapp"},
             {"id":"l5","name":"Web Sitesi","url":"https://nurradyo.com","iconId":"website"}]
            """
        case "/api/readers":
            body = """
            [{"id":"r1","name":"Mehmet Akif Hoca","description":"Uzun yıllardır Risale-i Nur derslerini seslendirmektedir. Sözler ve Mektubat okumaları radyomuzda yayınlanır."},
             {"id":"r2","name":"Ahmet Yılmaz","description":null},
             {"id":"r3","name":"Mustafa Demir","description":"Lem'alar ve Şuâlar okumaları."}]
            """
        case "/api/about":
            body = #"{"text":"Risale-i Nur Radyo, Risale-i Nur Külliyatı'ndan okumaları günün her saatinde kesintisiz olarak yayınlar.\n\nYayınımızı uygulamamızdan ve web sitemizden dinleyebilirsiniz."}"#
        case "/api/notice-texts":
            body = #"[{"id":"n1","text":"Hayırlı dinlemeler dileriz"},{"id":"n2","text":"Yayınımız 24 saat kesintisiz devam etmektedir"}]"#
        case "/api/slides":
            body = #"[{"id":"s1","filename":"slide-1.jpg"},{"id":"s2","filename":"slide-2.jpg"},{"id":"s3","filename":"slide-3.jpg"}]"#
        case "/api/contact":
            try? await Task.sleep(nanoseconds: 300_000_000)
            if scenario == "contact-error" {
                status = 429
                body = #"{"error":"Çok fazla mesaj gönderdiniz. Lütfen daha sonra tekrar deneyin."}"#
            } else {
                body = #"{"success":true}"#
            }
        default:
            status = 404
            body = #"{"error":"Bulunamadı"}"#
        }

        guard let response = HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json; charset=utf-8"]
        ) else { throw URLError(.badServerResponse) }
        return (Data(body.utf8), response)
    }
}
#endif
