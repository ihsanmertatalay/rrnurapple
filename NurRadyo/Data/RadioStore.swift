import Combine
import Foundation

/// Yayın durumu ve dinleyici ekranı içerikleri (bağlantılar, okuyanlar, hakkında, duyurular, slaytlar).
///
/// Web sitesindeki gibi: Socket.IO ile anlık güncellenir; soket bağlı değilken 10 sn'de, bağlıyken
/// 60 sn'de bir REST ile yedek kontrol yapılır. Uygulama ön plandayken ya da radyo çalarken etkindir;
/// ikisi de değilse bağlantı kapatılır (pil ve veri harcanmaz).
@MainActor
final class RadioStore: ObservableObject {
    @Published private(set) var radioState = RadioState()
    @Published private(set) var links: [LinkItem] = []
    @Published private(set) var readers: [Reader] = []
    @Published private(set) var about = ""
    @Published private(set) var notices: [NoticeText] = []
    @Published private(set) var slides: [Slide] = []

    /// Sunucu saati − cihaz saati (ms). Telefon saati yanlış olsa bile kalan süre doğru hesaplanır.
    private(set) var clockOffsetMs: Double = 0

    let api: RadioAPI
    private let cache: ContentCache?
    private let realtime: Bool
    private var socket: RadioSocket?

    private var foreground = false
    private var playing = false
    private var online = true
    private var active = false

    private var lastServerTime: Double = 0
    private var stateRequest: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var lastPollAt = Date.distantPast
    private var lastEndRefreshAt = Date.distantPast
    private var contentLoadedAt: Date?
    private var contentGeneration = 0

    /// - Parameter realtime: `false` ise soket ve periyodik yenileme kullanılmaz (arayüz testleri).
    init(api: RadioAPI, cache: ContentCache? = ContentCache(), realtime: Bool = true) {
        self.api = api
        self.cache = cache
        self.realtime = realtime
        if let snapshot = cache?.load() {
            links = snapshot.links
            readers = snapshot.readers
            about = snapshot.about
            notices = snapshot.notices
            slides = snapshot.slides
        }
        if realtime {
            socket = RadioSocket(
                url: api.socketURL,
                onConnected: { [weak self] in self?.refreshState() },
                onEvent: { [weak self] name, payload in self?.handleSocketEvent(name: name, payload: payload) }
            )
        }
    }

    // MARK: Dış dünyadan gelen durumlar

    func setForeground(_ value: Bool) {
        foreground = value
        updateActive()
        // Uygulamaya her dönüşte içerik 5 dakikadan eskiyse yenilenir
        if value { refreshContent(maxAge: 5 * 60) }
    }

    func setPlaying(_ value: Bool) {
        playing = value
        updateActive()
    }

    func setOnline(_ value: Bool) {
        let cameBack = value && !online
        online = value
        guard cameBack, active else { return }
        socket?.reconnectNow()
        refreshState()
        if contentLoadedAt == nil { refreshContent(maxAge: 0) }
    }

    // MARK: Yenileme

    /// Durumu REST ile yeniden çek (aynı anda tek istek).
    func refreshState() {
        guard stateRequest == nil else { return }
        stateRequest = Task { [weak self] in
            guard let self else { return }
            let state = try? await self.api.radioState(nowMs: Self.nowMs())
            self.stateRequest = nil
            if let state { self.apply(state) }
        }
    }

    /// Parça süresi bitti ama yeni parça bilgisi gelmediyse sunucuya sor (en fazla 5 sn'de bir).
    func requestEndRefresh() {
        let now = Date()
        guard now.timeIntervalSince(lastEndRefreshAt) >= 5 else { return }
        lastEndRefreshAt = now
        refreshState()
    }

    private func refreshContent(maxAge: TimeInterval) {
        let now = Date()
        if let loadedAt = contentLoadedAt, now.timeIntervalSince(loadedAt) < maxAge { return }
        contentLoadedAt = now
        contentGeneration += 1
        let generation = contentGeneration
        Task { [weak self] in
            guard let self else { return }
            async let links = try? self.api.links()
            async let readers = try? self.api.readers()
            async let about = try? self.api.about()
            async let notices = try? self.api.noticeTexts()
            async let slides = try? self.api.slides()
            let (newLinks, newReaders, newAbout, newNotices, newSlides) = await (links, readers, about, notices, slides)
            guard generation == self.contentGeneration else { return }
            if let newLinks, newLinks != self.links { self.links = newLinks }
            if let newReaders, newReaders != self.readers { self.readers = newReaders }
            if let newAbout, newAbout != self.about { self.about = newAbout }
            if let newNotices, newNotices != self.notices { self.notices = newNotices }
            if let newSlides, newSlides != self.slides { self.slides = newSlides }
            let failed = newLinks == nil && newReaders == nil && newAbout == nil && newNotices == nil && newSlides == nil
            if failed {
                // Hiçbiri gelmedi: bir sonraki fırsatta yeniden dene
                self.contentLoadedAt = nil
            } else {
                self.saveSnapshot()
            }
        }
    }

    private func saveSnapshot() {
        guard let cache else { return }
        let snapshot = ContentSnapshot(links: links, readers: readers, about: about, notices: notices, slides: slides)
        Task.detached(priority: .utility) {
            cache.save(snapshot)
        }
    }

    private func updateActive() {
        let value = foreground || playing
        guard active != value else { return }
        active = value
        pollTask?.cancel()
        pollTask = nil
        guard realtime else {
            if value { refreshState() }
            return
        }
        if value {
            socket?.connect()
            refreshState()
            refreshContent(maxAge: 5 * 60)
            pollTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 10_000_000_000)
                    guard !Task.isCancelled, let self else { return }
                    let now = Date()
                    let connected = self.socket?.isConnected ?? false
                    if !connected || now.timeIntervalSince(self.lastPollAt) >= 60 {
                        self.lastPollAt = now
                        self.refreshState()
                    }
                    if self.contentLoadedAt == nil { self.refreshContent(maxAge: 0) }
                }
            }
        } else {
            socket?.disconnect()
        }
    }

    /// Eski / geç gelen yanıtlar yeni durumu ezmesin.
    private func apply(_ state: RadioState) {
        if let serverTime = state.serverTime {
            if serverTime < lastServerTime { return }
            lastServerTime = serverTime
            clockOffsetMs = serverTime - Double(Self.nowMs())
        }
        if state != radioState { radioState = state }
    }

    private func handleSocketEvent(name: String, payload: Data?) {
        guard let payload else { return }
        switch name {
        case "radio-state":
            if let state = try? JSONDecoder().decode(RadioState.self, from: payload) { apply(state) }
        case "notice-texts":
            if let list = try? JSONDecoder().decode(LossyArray<NoticeText>.self, from: payload) {
                if list.elements != notices {
                    notices = list.elements
                    saveSnapshot()
                }
            }
        default:
            break
        }
    }

    nonisolated static func nowMs() -> Int64 {
        Int64((Date().timeIntervalSince1970 * 1000).rounded())
    }
}
