import AVFoundation
import Combine
import Foundation
import MediaPlayer
import UIKit

/// Canlı yayını çalan oynatıcı.
///
/// Web sitesindeki ve Android uygulamasındaki dinleyici davranışını iOS'a uygular:
/// - Radyo açılınca besmele ile birlikte her zaman güncel (canlı) yayına bağlanır.
/// - Bağlantı koparsa vazgeçmeden yeniden bağlanır; arka planda da (kısa sessiz ses ile uygulama
///   uyanık tutulur, böylece tünelden çıkınca yayın kendiliğinden geri gelir).
/// - Bildirim sesi / telefon araması gibi kesintilerden sonra kaldığı yerden devam eder;
///   5 sn'den uzun kesintilerde geriden gelmesin diye güncel yayına geçer ve sesi yumuşakça açar.
/// - Kulaklık çıkarılınca / araç bağlantısı kopunca radyo durur.
/// - Kullanıcı durdurunca yayın bağlantısı kapatılır (veri harcanmaz), kilit ekranındaki ▶ kalır.
/// - Uyku zamanlayıcısı bitince ses 5 sn'de kısılarak radyo durur.
/// - Kilit ekranı, Denetim Merkezi, kulaklık / Bluetooth / araç kumandaları desteklenir.
@MainActor
final class RadioPlayer: NSObject, ObservableObject {
    /// Kullanıcı radyoyu açtı (ses o an sistem tarafından kesilmiş ya da bağlantı bekleniyor olabilir).
    @Published private(set) var isPlaying = false
    /// Radyo açık ama ses henüz gelmiyor (bağlanıyor / yeniden bağlanıyor).
    @Published private(set) var isBuffering = false
    /// Uygulama içi ses seviyesi (0…1).
    @Published private(set) var volume: Double

    private let streamURL: () -> URL
    private let isOnline: () -> Bool
    private let sleepTimer: SleepTimer
    private let appName: String
    private let defaults: UserDefaults
    private let demoMode: Bool

    private var player: AVPlayer
    private let liveMeter = NRLevelMeter()
    private var besmele: AVAudioPlayer?
    private var keepAlive: AVAudioPlayer?
    private var sessionConfigured = false
    private var hasEverPlayed = false

    private var playerObservations: [NSKeyValueObservation] = []
    private var itemObservations: [NSKeyValueObservation] = []
    private var itemTokens: [NSObjectProtocol] = []
    private var sessionTokens: [NSObjectProtocol] = []
    private var cancellables: Set<AnyCancellable> = []
    private var tapAttached = false
    private var tapLookupStarted = false
    private var levelTapMode = LevelTapMode.notAttached
    /// Akış parça bilgisi vermediğinde dinleme noktasını parçasız takmayı dener (şimdilik yalnızca sınamalarda).
    var allowsTracklessLevelTap = false
    private var itemHasPlayed = false

    // Kesintiler (arama, Siri, başka uygulamanın sesi)
    private var interruptSince: Date?
    private var interruptEndedAt: Date?
    private var interruptStale = false
    private var interruptStaleTask: Task<Void, Never>?

    // Ses geçişleri
    private var fadeTask: Task<Void, Never>?
    private var fadeToken = 0
    private var pendingFadeIn = false
    private var sleepFadeTask: Task<Void, Never>?
    private var sleepExpiryTask: Task<Void, Never>?

    // Yeniden bağlanma ve sağlık denetimi
    private var reconnectTask: Task<Void, Never>?
    private var reconnectAttempt = 0
    private var watchdogTask: Task<Void, Never>?
    private var waitingSince: Date?
    private var pausedSince: Date?
    private var outageSince: Date?
    private var playingSince: Date?
    private var lastPosition = -1.0
    private var lastProgressAt = Date()

    // Kilit ekranı bilgileri
    private var nowPlayingTitle: String
    private var nowPlayingArtist: String
    private var artwork: MPMediaItemArtwork?

    init(
        streamURL: @escaping () -> URL,
        isOnline: @escaping () -> Bool,
        sleepTimer: SleepTimer,
        appName: String,
        defaults: UserDefaults = .standard,
        demoMode: Bool = false
    ) {
        self.streamURL = streamURL
        self.isOnline = isOnline
        self.sleepTimer = sleepTimer
        self.appName = appName
        self.defaults = defaults
        self.demoMode = demoMode
        let saved = defaults.object(forKey: Keys.volume) as? Double
        volume = min(max(saved ?? 1, 0), 1)
        player = AVPlayer()
        nowPlayingTitle = appName
        nowPlayingArtist = appName
        super.init()
        configurePlayer()
        observeSession()
        configureRemoteCommands()
        sleepTimer.$endAt
            .dropFirst()
            .sink { [weak self] endAt in self?.sleepTimerChanged(endAt) }
            .store(in: &cancellables)
    }

    // MARK: - Arayüzün kullandığı komutlar

    /// Dinleyici ekranındaki büyük düğme: çalıyorsa durdur, durmuşsa canlı yayını başlat.
    func togglePlay() {
        if isPlaying { stopListening() } else { startListening() }
    }

    func startPlayback() {
        if !isPlaying { startListening() }
    }

    func stop() {
        if isPlaying { stopListening() }
    }

    func setVolume(_ value: Double) {
        let clamped = min(max(value, 0), 1)
        if clamped != volume { volume = clamped }
        defaults.set(clamped, forKey: Keys.volume)
        besmele?.volume = Float(clamped)
        let busy = fadeTask != nil || pendingFadeIn || interruptStale || sleepFadeTask != nil
        if !busy { player.volume = Float(clamped) }
    }

    /// Oynatıcının çalınan andan ne kadar ilerisini indirdiği (sn): dinleyici yayını bu kadar geriden duyar.
    var bufferedAhead: Double {
        guard isPlaying, player.timeControlStatus == .playing, let item = player.currentItem else { return 0 }
        return Self.bufferedSeconds(of: item)
    }

    /// Çalan sesin anlık seviyesi (RMS, 0…1). Dalga grafiği her karede bunu okur.
    func currentLevel() -> Float {
        #if DEBUG
        if demoMode { return isPlaying ? Self.syntheticLevel(at: Date()) * Float(volume) : 0 }
        #endif
        var level: Float = 0
        if player.timeControlStatus == .playing {
            if liveMeter.processedBufferCount() > 0 {
                level = liveMeter.currentLevel() * player.volume
            } else if let since = playingSince, Date().timeIntervalSince(since) > 2 {
                // Ölçüm alınamıyorsa (bazı ses yollarında olabilir) grafik yine de canlı kalsın
                level = Self.syntheticLevel(at: Date()) * player.volume
            }
        }
        if let besmele, besmele.isPlaying {
            besmele.updateMeters()
            let decibels = besmele.averagePower(forChannel: 0)
            let linear = decibels.isFinite ? powf(10, decibels / 20) : 0
            level = max(level, min(linear, 1) * besmele.volume)
        }
        return level
    }

    /// Kilit ekranı / Denetim Merkezi / araç ekranındaki parça bilgisi.
    func updateMetadata(for state: RadioState) {
        let title = state.currentTrack?.descriptionText ?? appName
        let artist = state.currentTrack?.readerText ?? appName
        guard title != nowPlayingTitle || artist != nowPlayingArtist else { return }
        nowPlayingTitle = title
        nowPlayingArtist = artist
        publishNowPlaying()
    }

    /// İnternet durumu değişti.
    func networkChanged(online: Bool) {
        guard online, isPlaying, interruptSince == nil, !demoMode else { return }
        // İnternet geri geldi: ses gelmiyorsa beklemeden yeniden bağlan
        if player.timeControlStatus != .playing {
            cancelReconnect()
            goLive(fadeIn: false)
        }
    }

    /// Testler ve tanılama için oynatıcının iç durumu.
    struct Diagnostics {
        var isLivePlaying: Bool
        var position: Double
        var processedLevelBuffers: UInt64
        var hasItem: Bool
        var itemFailed: Bool
        var levelTapMode: LevelTapMode
        var levelTapPrepares: UInt64
        var itemTrackCount: Int
        var itemAudioAssetTracks: Int
    }

    /// Ses seviyesi dinleme noktasının hangi yolla takıldığı.
    enum LevelTapMode: String {
        case notAttached, itemTrack, assetTrack, trackless
    }

    var diagnostics: Diagnostics {
        Diagnostics(
            isLivePlaying: player.timeControlStatus == .playing,
            position: CMTimeGetSeconds(player.currentTime()),
            processedLevelBuffers: liveMeter.processedBufferCount(),
            hasItem: player.currentItem != nil,
            itemFailed: player.currentItem?.status == .failed,
            levelTapMode: levelTapMode,
            levelTapPrepares: liveMeter.prepareCount(),
            itemTrackCount: player.currentItem?.tracks.count ?? 0,
            itemAudioAssetTracks: player.currentItem?.tracks.filter { $0.assetTrack?.mediaType == .audio }.count ?? 0
        )
    }

    // MARK: - Çalma / durdurma

    /// Kullanıcı radyoyu açtı: besmele ile birlikte güncel yayına bağlan.
    private func startListening() {
        cancelReconnect()
        clearInterrupt()
        stopFade()
        cancelSleepFade()
        #if DEBUG
        if demoMode {
            isPlaying = true
            refreshDerivedState()
            return
        }
        #endif
        // Ses izni alınamadıysa (ör. arama sürüyor) radyo açılmaz
        guard activateSession() else { return }
        hasEverPlayed = true
        isPlaying = true
        outageSince = nil
        player.volume = Float(volume)
        goLive(fadeIn: false)
        playBesmele()
        startWatchdog()
        refreshDerivedState()
        publishNowPlaying()
    }

    /// Kullanıcı ya da zamanlayıcı radyoyu kapattı: yayın bağlantısını kapat.
    private func stopListening() {
        cancelReconnect()
        clearInterrupt()
        stopFade()
        if let task = sleepFadeTask {
            task.cancel()
            sleepFadeTask = nil
        }
        watchdogTask?.cancel()
        watchdogTask = nil
        besmele?.stop()
        besmele?.currentTime = 0
        isPlaying = false
        sleepTimer.cancel() // Elle durdurulunca zamanlayıcı iptal
        park()
        player.volume = Float(volume)
        besmele?.volume = Float(volume)
        outageSince = nil
        refreshDerivedState()
        publishNowPlaying()
    }

    /// Kilit ekranı, Denetim Merkezi, kulaklık / araç tuşundan gelen "duraklat".
    private func externalPause() {
        guard isPlaying else { return }
        // Arama gelince / bitince bazı araçlar kendiliğinden "duraklat" gönderir. Sistem sesi zaten
        // susturuyor: bunu kullanıcının durdurması sayma ki arama bitince yayın kendiliğinden geri gelsin.
        if interruptSince != nil { return }
        if let endedAt = interruptEndedAt, Date().timeIntervalSince(endedAt) < Timing.keyPauseIgnore { return }
        stopListening()
    }

    /// Kilit ekranı, Denetim Merkezi, kulaklık / araç tuşundan gelen "oynat".
    private func externalPlay() {
        guard isPlaying else {
            startListening()
            return
        }
        if interruptSince != nil {
            // Kesinti sürerken kullanıcı kendisi "oynat" dedi
            endInterrupt(shouldResume: true)
        } else if player.timeControlStatus != .playing, reconnectTask != nil || player.currentItem == nil {
            // Zaten açık ama bağlantı kopuk: beklemeden yeniden bağlan
            cancelReconnect()
            goLive(fadeIn: false)
        }
    }

    /// Güncel yayına (yeniden) bağlan. `fadeIn`: ses duyulmaya başlayınca yumuşakça açılır.
    private func goLive(fadeIn: Bool) {
        removeItem()
        interruptStale = false
        if fadeIn {
            pendingFadeIn = true
            player.volume = 0
        }
        liveMeter.reset()
        let item = AVPlayerItem(url: streamURL())
        observe(item)
        player.replaceCurrentItem(with: item)
        let now = Date()
        waitingSince = now
        pausedSince = nil
        playingSince = nil
        lastPosition = -1
        lastProgressAt = now
        if isPlaying, interruptSince == nil { player.play() }
        refreshDerivedState()
    }

    /// Yayın bağlantısını kapat (oynatıcı boşta bekler, kilit ekranındaki ▶ kalır).
    private func park() {
        removeItem()
        player.replaceCurrentItem(with: nil)
    }

    // MARK: - Oynatıcı kurulumu ve olayları

    private func configurePlayer() {
        player.automaticallyWaitsToMinimizeStalling = true
        player.allowsExternalPlayback = false
        player.volume = Float(volume)
        playerObservations.forEach { $0.invalidate() }
        playerObservations = [
            player.observe(\.timeControlStatus, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in self?.playerStateChanged() }
            },
        ]
    }

    private func observe(_ item: AVPlayerItem) {
        itemObservations = [
            item.observe(\.status, options: [.new]) { [weak self] observed, _ in
                Task { @MainActor [weak self, weak observed] in
                    guard let self, let observed else { return }
                    self.itemStatusChanged(observed)
                }
            },
            item.observe(\.tracks, options: [.new]) { [weak self] observed, _ in
                Task { @MainActor [weak self, weak observed] in
                    guard let self, let observed else { return }
                    self.attachLevelTapIfPossible(observed)
                }
            },
        ]
        let center = NotificationCenter.default
        let names: [Notification.Name] = [.AVPlayerItemFailedToPlayToEndTime, .AVPlayerItemDidPlayToEndTime]
        itemTokens = names.map { name in
            center.addObserver(forName: name, object: item, queue: .main) { [weak self, weak item] _ in
                Task { @MainActor [weak self, weak item] in
                    guard let self, let item else { return }
                    self.itemEnded(item)
                }
            }
        }
    }

    private func removeItem() {
        itemObservations.forEach { $0.invalidate() }
        itemObservations = []
        itemTokens.forEach { NotificationCenter.default.removeObserver($0) }
        itemTokens = []
        tapAttached = false
        tapLookupStarted = false
        levelTapMode = .notAttached
        itemHasPlayed = false
    }

    private func itemStatusChanged(_ item: AVPlayerItem) {
        guard item === player.currentItem else { return }
        switch item.status {
        case .readyToPlay:
            attachLevelTapIfPossible(item)
        case .failed:
            scheduleReconnect()
        default:
            break
        }
    }

    /// Sunucu akışı kapattı ya da akış hata verdi: canlı yayında "son" yoktur, yeniden bağlan.
    private func itemEnded(_ item: AVPlayerItem) {
        guard item === player.currentItem else { return }
        scheduleReconnect()
    }

    /// Dalga grafiği için gerçek ses seviyesini ölçen dinleme noktasını tak.
    private func attachLevelTapIfPossible(_ item: AVPlayerItem) {
        guard !tapAttached, item === player.currentItem, item.status == .readyToPlay else { return }
        let itemTrack = item.tracks
            .compactMap { $0.assetTrack }
            .first { $0.mediaType == .audio }
        if let itemTrack {
            attachLevelTap(to: item, track: itemTrack, mode: .itemTrack)
            return
        }
        // Canlı akışlarda oynatıcı parçayı vermeyebilir: kaynağın kendisine sor
        guard !tapLookupStarted else { return }
        tapLookupStarted = true
        let asset = item.asset
        Task { @MainActor [weak self, weak item] in
            let assetTrack = try? await asset.loadTracks(withMediaType: .audio).first
            guard let self, let item, item === self.player.currentItem, !self.tapAttached else { return }
            if let assetTrack {
                self.attachLevelTap(to: item, track: assetTrack, mode: .assetTrack)
            } else if self.allowsTracklessLevelTap {
                self.attachLevelTap(to: item, track: nil, mode: .trackless)
            }
        }
    }

    private func attachLevelTap(to item: AVPlayerItem, track: AVAssetTrack?, mode: LevelTapMode) {
        guard let mix = NRAudioLevelTap.makeAudioMix(track: track, meter: liveMeter) else { return }
        item.audioMix = mix
        tapAttached = true
        levelTapMode = mode
    }

    private func playerStateChanged() {
        switch player.timeControlStatus {
        case .playing:
            reconnectAttempt = 0
            waitingSince = nil
            pausedSince = nil
            outageSince = nil
            itemHasPlayed = true
            if playingSince == nil { playingSince = Date() }
            if pendingFadeIn {
                pendingFadeIn = false
                fadeIn()
            }
        case .waitingToPlayAtSpecifiedRate:
            if waitingSince == nil { waitingSince = Date() }
            playingSince = nil
        case .paused:
            playingSince = nil
        @unknown default:
            break
        }
        refreshDerivedState()
    }

    /// Arayüze açılan türetilmiş durumları ve arka plan nöbetini güncelle.
    private func refreshDerivedState() {
        var buffering = false
        if isPlaying, !demoMode, interruptSince == nil {
            buffering = player.timeControlStatus != .playing
        }
        if buffering != isBuffering { isBuffering = buffering }
        updateKeepAlive()
    }

    // MARK: - Ses oturumu

    private func activateSession() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            if !sessionConfigured {
                do {
                    try session.setCategory(.playback, mode: .default, policy: .longFormAudio, options: [])
                } catch {
                    try session.setCategory(.playback, mode: .default, options: [])
                }
                sessionConfigured = true
            }
            try session.setActive(true)
            return true
        } catch {
            return false
        }
    }

    private func observeSession() {
        let center = NotificationCenter.default
        sessionTokens.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsValue = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            Task { @MainActor [weak self] in
                self?.handleInterruption(typeValue: typeValue, optionsValue: optionsValue)
            }
        })
        sessionTokens.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
        ) { [weak self] note in
            let reasonValue = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            let previous = note.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
            let builtIn: [AVAudioSession.Port] = [.builtInSpeaker, .builtInReceiver]
            let hadExternalOutput = previous?.outputs.contains { !builtIn.contains($0.portType) } ?? false
            Task { @MainActor [weak self] in
                self?.handleRouteChange(reasonValue: reasonValue, hadExternalOutput: hadExternalOutput)
            }
        })
        sessionTokens.append(center.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.handleMediaServicesReset() }
        })
    }

    private func handleInterruption(typeValue: UInt?, optionsValue: UInt) {
        guard let typeValue, let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        switch type {
        case .began:
            beginInterrupt()
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
            endInterrupt(shouldResume: options.contains(.shouldResume))
        @unknown default:
            break
        }
    }

    private func handleRouteChange(reasonValue: UInt?, hadExternalOutput: Bool) {
        guard let reasonValue, let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else { return }
        // Kulaklık çıkarıldı / Bluetooth ya da araç bağlantısı koptu: ses hoparlörden devam etmesin
        if reason == .oldDeviceUnavailable, hadExternalOutput, isPlaying, interruptSince == nil {
            stopListening()
        }
    }

    /// Sistem ses hizmeti yeniden başladı: oynatıcıları baştan kur.
    private func handleMediaServicesReset() {
        let wasPlaying = isPlaying
        removeItem()
        playerObservations.forEach { $0.invalidate() }
        playerObservations = []
        player = AVPlayer()
        configurePlayer()
        besmele = nil
        keepAlive = nil
        sessionConfigured = false
        guard wasPlaying, !demoMode else { return }
        if activateSession() {
            goLive(fadeIn: false)
        } else {
            stopListening()
        }
    }

    // MARK: - Kesintiler (arama, Siri, başka uygulama)

    private func beginInterrupt() {
        guard isPlaying, interruptSince == nil, !demoMode else { return }
        interruptSince = Date()
        besmele?.pause()
        player.pause()
        cancelReconnect()
        stopFade()
        interruptStaleTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Timing.interruptShort * 1_000_000_000))
            guard !Task.isCancelled, let self, self.interruptSince != nil else { return }
            // Uzun kesinti: duraklatılan yayın geriden gelecek; geri dönünce önce bu eski ses duyulmasın
            self.interruptStale = true
            self.player.volume = 0
        }
        refreshDerivedState()
    }

    private func endInterrupt(shouldResume: Bool) {
        guard let since = interruptSince else { return }
        let duration = Date().timeIntervalSince(since)
        let stale = interruptStale
        clearInterrupt()
        interruptEndedAt = Date()
        guard isPlaying else { return }
        // Sistem "devam etme" diyorsa (ses başka bir uygulamada kaldı) ya da ses alınamıyorsa radyo kapanır
        guard shouldResume, activateSession() else {
            stopListening()
            return
        }
        let broken = player.currentItem == nil || player.currentItem?.status == .failed
        if stale || duration > Timing.interruptShort || broken {
            goLive(fadeIn: true)
        } else {
            player.play()
            if player.volume < Float(volume), sleepFadeTask == nil { fadeIn() }
        }
        refreshDerivedState()
    }

    private func clearInterrupt() {
        interruptStaleTask?.cancel()
        interruptStaleTask = nil
        interruptSince = nil
        interruptStale = false
    }

    // MARK: - Ses geçişleri

    private func fadeIn() {
        fadeTask?.cancel()
        fadeToken += 1
        let token = fadeToken
        let start = Date()
        fadeTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.fadeToken == token else { return }
                let progress = min(1, Date().timeIntervalSince(start) / Timing.fadeIn)
                self.player.volume = Float(self.volume * progress)
                if progress >= 1 {
                    self.fadeTask = nil
                    return
                }
                try? await Task.sleep(nanoseconds: 16_000_000)
            }
        }
    }

    private func stopFade() {
        fadeTask?.cancel()
        fadeTask = nil
        fadeToken += 1
        pendingFadeIn = false
    }

    // MARK: - Uyku zamanlayıcısı

    private func sleepTimerChanged(_ endAt: Date?) {
        sleepExpiryTask?.cancel()
        sleepExpiryTask = nil
        // Zamanlayıcı uzatıldı / iptal edildi: süren kısılma varsa geri al
        if endAt == nil || endAt.map({ $0 > Date() }) == true { cancelSleepFade() }
        guard let endAt else { return }
        sleepExpiryTask = Task { [weak self] in
            // Duvar saatine göre bekle: uygulama askıya alınıp dönse de doğru anda biter
            while !Task.isCancelled {
                let remaining = endAt.timeIntervalSinceNow
                if remaining <= 0 { break }
                try? await Task.sleep(nanoseconds: UInt64(min(remaining, 15) * 1_000_000_000))
            }
            guard !Task.isCancelled, let self else { return }
            self.sleepExpiryTask = nil
            self.sleepTimerFired()
        }
    }

    private func sleepTimerFired() {
        guard isPlaying else {
            sleepTimer.cancel()
            return
        }
        guard sleepFadeTask == nil else { return }
        stopFade()
        // Ses ~5 sn'de kısılır, sonra radyo durur (ses seviyesi bir sonraki açılış için geri yüklenir)
        let startVolume = demoMode ? Float(volume) : player.volume
        sleepFadeTask = Task { [weak self] in
            for step in 1...Timing.sleepFadeSteps {
                try? await Task.sleep(nanoseconds: UInt64(Timing.sleepFadeStep * 1_000_000_000))
                guard !Task.isCancelled, let self else { return }
                let value = startVolume * (1 - Float(step) / Float(Timing.sleepFadeSteps))
                self.player.volume = value
                if let besmele = self.besmele { besmele.volume = min(besmele.volume, value) }
            }
            guard !Task.isCancelled, let self else { return }
            self.sleepFadeTask = nil
            self.stopListening()
        }
    }

    private func cancelSleepFade() {
        guard let task = sleepFadeTask else { return }
        task.cancel()
        sleepFadeTask = nil
        player.volume = Float(volume)
        besmele?.volume = Float(volume)
    }

    // MARK: - Yeniden bağlanma

    private func scheduleReconnect() {
        // Sistem sesi durdurduysa (arama vb.) bekle
        guard isPlaying, interruptSince == nil, reconnectTask == nil, !demoMode else { return }
        reconnectAttempt += 1
        let delay = Backoff.streamDelay(attempt: reconnectAttempt, online: isOnline())
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.reconnectTask = nil
            guard self.isPlaying, self.interruptSince == nil else { return }
            // Çevrimdışı görünse bile dene: ağ izleyicisi yalnızca ipucudur
            self.goLive(fadeIn: false)
        }
        refreshDerivedState()
    }

    private func cancelReconnect() {
        reconnectTask?.cancel()
        reconnectTask = nil
        reconnectAttempt = 0
    }

    private func startWatchdog() {
        guard watchdogTask == nil else { return }
        watchdogTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard !Task.isCancelled else { return }
                self?.watchdogTick()
            }
        }
    }

    /// Yarım saniyede bir oynatıcının sağlığını denetler: takılma, sessiz kopma ve uzun bekleme
    /// durumlarında yayına yeniden bağlanır.
    private func watchdogTick() {
        guard isPlaying, interruptSince == nil, !demoMode else { return }
        let now = Date()
        let status = player.timeControlStatus

        if status == .playing {
            // "Çalıyor" görünüp konum ilerlemiyorsa bağlantı sessizce ölmüştür
            let position = CMTimeGetSeconds(player.currentTime())
            if position.isFinite, abs(position - lastPosition) > 0.05 {
                lastPosition = position
                lastProgressAt = now
            } else if now.timeIntervalSince(lastProgressAt) > Timing.stuckTimeout {
                goLive(fadeIn: false)
            }
            return
        }
        lastProgressAt = now

        // Çok uzun süredir ses alınamıyorsa pili korumak için vazgeç; kullanıcı ▶ ile yeniden açar
        if let since = outageSince {
            if now.timeIntervalSince(since) > Timing.giveUp {
                stopListening()
                return
            }
        } else {
            outageSince = now
        }

        guard reconnectTask == nil else { return }
        guard let item = player.currentItem, item.status != .failed else {
            scheduleReconnect()
            return
        }

        switch status {
        case .waitingToPlayAtSpecifiedRate:
            let waited = now.timeIntervalSince(waitingSince ?? now)
            if waited > Timing.bufferingTimeout {
                // Bağlantı açık ama ses gelmiyor
                reconnectAttempt += 1
                goLive(fadeIn: false)
            } else if !itemHasPlayed, Self.bufferedSeconds(of: item) >= Timing.startBuffer {
                // Yayın gerçek zamanlı gelir: ilk açılışta 1,5 sn tamponla hemen başla
                player.playImmediately(atRate: 1)
            }
        case .paused:
            // Sistem oynatıcıyı kendiliğinden durdurmuş: kısa süre bekle, düzelmezse yeniden bağlan
            if let since = pausedSince {
                if now.timeIntervalSince(since) > Timing.unexpectedPause { goLive(fadeIn: false) }
            } else {
                pausedSince = now
            }
        default:
            break
        }
    }

    private static func bufferedSeconds(of item: AVPlayerItem) -> Double {
        guard let range = item.loadedTimeRanges.last?.timeRangeValue else { return 0 }
        let end = CMTimeGetSeconds(CMTimeRangeGetEnd(range))
        let current = CMTimeGetSeconds(item.currentTime())
        let ahead = end - current
        return ahead.isFinite && ahead > 0 ? ahead : 0
    }

    // MARK: - Besmele ve arka plan nöbeti

    private func playBesmele() {
        if besmele == nil, let url = Bundle.main.url(forResource: "besmele", withExtension: "mp3") {
            besmele = try? AVAudioPlayer(contentsOf: url)
            besmele?.isMeteringEnabled = true
        }
        guard let besmele else { return }
        besmele.currentTime = 0
        besmele.volume = Float(volume)
        besmele.play()
    }

    /// Radyo açıkken ses gelmiyorsa (bağlanıyor / yeniden bağlanıyor) duyulmayan bir ses çalarak
    /// uygulamayı arka planda uyanık tutar; yoksa iOS uygulamayı askıya alır ve yayın geri gelmez.
    private func updateKeepAlive() {
        let needed = isPlaying && !demoMode && interruptSince == nil && player.timeControlStatus != .playing
        if needed {
            if keepAlive == nil {
                keepAlive = try? AVAudioPlayer(data: Self.silentWAV())
                keepAlive?.numberOfLoops = -1
                keepAlive?.volume = 0
            }
            if let keepAlive, !keepAlive.isPlaying { keepAlive.play() }
        } else if let keepAlive, keepAlive.isPlaying {
            keepAlive.stop()
        }
    }

    /// 1 saniyelik sessiz WAV (8 kHz, 16 bit, tek kanal).
    private static func silentWAV() -> Data {
        let sampleRate: UInt32 = 8_000
        let dataSize: UInt32 = sampleRate * 2
        var data = Data()
        func append32(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        func append16(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8))
        append32(36 + dataSize)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append32(16)          // fmt bölümünün boyu
        append16(1)           // PCM
        append16(1)           // tek kanal
        append32(sampleRate)
        append32(sampleRate * 2) // bayt/sn
        append16(2)           // blok boyu
        append16(16)          // bit/örnek
        data.append(contentsOf: Array("data".utf8))
        append32(dataSize)
        data.append(Data(count: Int(dataSize)))
        return data
    }

    /// Ölçüm yokken dalga grafiğini canlı tutan yumuşak, tekrarlanabilir seviye.
    private static func syntheticLevel(at date: Date) -> Float {
        let t = date.timeIntervalSinceReferenceDate
        let value = 0.11 + 0.06 * sin(t * 2.3) + 0.045 * sin(t * 6.1 + 1.3) + 0.03 * sin(t * 13.7 + 0.4)
        return Float(max(0.01, value))
    }

    // MARK: - Kilit ekranı ve uzaktan kumandalar

    private func publishNowPlaying() {
        // Kullanıcı radyoyu hiç açmadıysa kilit ekranında yer kaplama
        guard hasEverPlayed else { return }
        if artwork == nil, let image = UIImage(named: "Artwork") {
            artwork = Self.makeArtwork(image)
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: nowPlayingTitle,
            MPMediaItemPropertyArtist: nowPlayingArtist,
            MPMediaItemPropertyAlbumTitle: appName,
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// Görsel isteği arka plan iş parçacığından çağrılır; bu yüzden ana aktöre bağlı olmamalıdır.
    private nonisolated static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.externalPlay() }
            return .success
        }
        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.externalPause() }
            return .success
        }
        center.stopCommand.isEnabled = true
        center.stopCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.externalPause() }
            return .success
        }
        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.isPlaying { self.externalPause() } else { self.externalPlay() }
            }
            return .success
        }
        // Canlı yayında ileri/geri sarma ve parça değiştirme yoktur
        let unsupported: [MPRemoteCommand] = [
            center.nextTrackCommand, center.previousTrackCommand,
            center.skipForwardCommand, center.skipBackwardCommand,
            center.seekForwardCommand, center.seekBackwardCommand,
            center.changePlaybackPositionCommand, center.changePlaybackRateCommand,
        ]
        unsupported.forEach { $0.isEnabled = false }
    }

    // MARK: - Sabitler

    private enum Keys {
        static let volume = "playerVolume"
    }

    private enum Timing {
        /// Bundan kısa kesintide (bildirim sesi) kaldığı yerden devam edilir.
        static let interruptShort: TimeInterval = 5
        /// Kesinti bittikten hemen sonra gelen "duraklat" aracın tepkisidir.
        static let keyPauseIgnore: TimeInterval = 5
        /// Kesintiden sonra sesin yumuşak açılma süresi.
        static let fadeIn: TimeInterval = 0.5
        /// Bu kadar süre "yükleniyor"da kalırsa yeniden bağlan.
        static let bufferingTimeout: TimeInterval = 15
        /// "Çalıyor" görünüp konum bu kadar süre ilerlemezse yeniden bağlan.
        static let stuckTimeout: TimeInterval = 10
        static let unexpectedPause: TimeInterval = 2
        static let startBuffer: Double = 1.5
        /// Bu kadar süre hiç ses alınamazsa radyo kapanır.
        static let giveUp: TimeInterval = 30 * 60
        static let sleepFadeSteps = 20
        static let sleepFadeStep: TimeInterval = 0.25 // 20 × 250 ms ≈ 5 sn
    }
}
