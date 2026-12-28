import Foundation

/// Arayüz metinleri (uygulama Türkçedir).
enum Strings {
    static let appName = "Risale-i Nur Radyo"
    static let titleMain = "RİSALE-İ NUR"
    static let titleSub = "RADYO"
    static let offlineMessage = "Bismillah"
    static let play = "Dinle"
    static let stop = "Durdur"
    static let connecting = "Bağlanıyor"
    static let volume = "Ses seviyesi"
    static let mute = "Sesi kapat"
    static let unmute = "Sesi aç"
    static let announcements = "Duyurular"
    static let remainingTime = "Kalan süre"
    static let sleepTimerActive = "Uyku zamanlayıcısı"

    static func listeners(_ count: Int) -> String { "\(count) dinleyici" }

    static let menu = "Menü"
    static let back = "← Geri"
    static let backAccessibility = "Geri"
    static let close = "Kapat"
    static let storeForIPhone = "iPhone için"
    static let storeAppStore = "App Store"
    static let menuTimer = "Zamanlayıcı"
    static let menuSlideshow = "Resim Modu"
    static let menuReaders = "Okuyanlar"
    static let menuAbout = "Hakkında"
    static let menuContact = "Bize Ulaşın"

    static let readersEmpty = "Henüz okuyan eklenmemiş"
    static let aboutEmpty = "Henüz hakkında bilgisi eklenmemiş"
    static let privacyPolicy = "Gizlilik Politikası"
    static func version(_ value: String) -> String { "Sürüm \(value)" }

    static let timerIntro = "Seçtiğiniz süre boyunca radyo çalar, süre bitince ses yavaşça kısılarak durur."
    static let timerMinutes = "dakika"
    static let timerHours = "saat"
    static let timerOther = "Diğer"
    static let timerBroadcastOff = "Yayın şu an kapalı."
    static let timerLeft = "kaldı"
    static let timerClosingAt = "Kapanış saati: "
    static let timerExtend = "+15 dk"
    static let timerCancel = "İptal Et"
    static let timerStart = "Başlat"
    static let timerHoursUp = "Saat artır"
    static let timerHoursDown = "Saat azalt"
    static let timerMinutesUp = "Dakika artır"
    static let timerMinutesDown = "Dakika azalt"

    static let contactName = "Ad Soyad"
    static let contactEmail = "E-posta"
    static let contactPhone = "Telefon"
    static let contactMessage = "Mesajınız"
    static let contactOptional = "(isteğe bağlı)"
    static let contactSend = "Gönder"
    static let contactSending = "Gönderiliyor..."
    static let contactSentTitle = "Mesajınız iletildi"
    static let contactSentText = "Bize yazdığınız için teşekkür ederiz."
    static let contactBackToMenu = "Menüye dön"
    static let contactErrorMessage = "Lütfen mesajınızı yazın."
    static let contactErrorEmail = "E-posta adresi geçersiz."
    static let contactErrorNetwork = "Mesaj gönderilemedi. İnternet bağlantınızı kontrol edip tekrar deneyin."

    static let slideshowHint = "Kapatmak için ekrana dokunun"
    static let slide = "Slayt"
}
