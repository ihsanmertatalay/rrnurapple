import Combine
import Foundation
import UIKit

/// Uygulamanın tek bağımlılık noktası: ağ, yayın durumu, oynatıcı ve zamanlayıcı burada kurulup
/// birbirine bağlanır.
@MainActor
final class AppEnvironment: ObservableObject {
    static let apiBaseURL = URL(string: "https://api.nurradyo.com")!
    static let privacyPolicyURL = URL(string: "https://nurradyo.com/privacy-policy")!

    let launch: LaunchOptions
    let api: RadioAPI
    let network: NetworkMonitor
    let store: RadioStore
    let sleepTimer: SleepTimer
    let player: RadioPlayer
    let ticker: SecondTicker
    let contact: ContactFormModel
    let images: ImageLoader

    private var cancellables = Set<AnyCancellable>()
    private var volumeBeforeMute: Double = 1

    init(launch: LaunchOptions = .current) {
        self.launch = launch

        let transport: HTTPTransport
        #if DEBUG
        if launch.usesFixtures {
            transport = FixtureTransport(scenario: launch.scenario)
        } else {
            transport = URLSessionTransport(session: Self.makeAPISession())
        }
        #else
        transport = URLSessionTransport(session: Self.makeAPISession())
        #endif

        let api = RadioAPI(baseURL: Self.apiBaseURL, transport: transport, userAgent: Self.userAgent)
        let network = NetworkMonitor()
        let store = RadioStore(
            api: api,
            cache: launch.usesFixtures ? nil : ContentCache(),
            realtime: !launch.usesFixtures
        )
        let sleepTimer = SleepTimer()
        let player = RadioPlayer(
            streamURL: { api.streamURL(nowMs: RadioStore.nowMs()) },
            isOnline: { [weak network] in network?.isOnline ?? true },
            sleepTimer: sleepTimer,
            appName: Strings.appName,
            demoMode: launch.usesFixtures
        )

        self.api = api
        self.network = network
        self.store = store
        self.sleepTimer = sleepTimer
        self.player = player
        ticker = SecondTicker()
        contact = ContactFormModel(send: { request in try await api.sendContact(request) })
        images = ImageLoader(fixtures: launch.usesFixtures)
        volumeBeforeMute = player.volume > 0 ? player.volume : 1

        network.$isOnline
            .removeDuplicates()
            .sink { [weak store, weak player] online in
                store?.setOnline(online)
                player?.networkChanged(online: online)
            }
            .store(in: &cancellables)

        store.$radioState
            .sink { [weak player] state in player?.updateMetadata(for: state) }
            .store(in: &cancellables)

        player.$isPlaying
            .removeDuplicates()
            .sink { [weak store] playing in store?.setPlaying(playing) }
            .store(in: &cancellables)

    }

    /// Uygulama ekrandayken yayın durumu canlı izlenir ve saniyelik göstergeler çalışır.
    func setForeground(_ value: Bool) {
        store.setForeground(value)
        ticker.setRunning(value)
    }

    // MARK: Arayüz komutları

    func setVolume(_ value: Double) {
        if value > 0 { volumeBeforeMute = value }
        player.setVolume(value)
    }

    func toggleMute() {
        if player.volume > 0 {
            volumeBeforeMute = player.volume
            player.setVolume(0)
        } else {
            player.setVolume(volumeBeforeMute > 0 ? volumeBeforeMute : 1)
        }
    }

    func startSleepTimer(minutes: Int) {
        guard minutes > 0 else { return }
        sleepTimer.start(minutes: minutes)
        // Radyo çalmıyorsa başlat (yayın açıksa)
        if !player.isPlaying, store.radioState.isPlaying {
            player.startPlayback()
        }
    }

    // MARK: Kurulum yardımcıları

    static var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0"
    }

    static var userAgent: String {
        "NurRadyo-iOS/\(appVersion) (\(UIDevice.current.systemName) \(UIDevice.current.systemVersion))"
    }

    private static func makeAPISession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }
}

/// Başlatma seçenekleri. Arayüz testleri uygulamayı sabit içerikle (ağa çıkmadan) açabilir;
/// bu seçenekler yalnızca DEBUG derlemelerinde etkilidir.
struct LaunchOptions {
    var usesFixtures = false
    var scenario = "live"

    static var current: LaunchOptions {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        func value(_ name: String) -> String? {
            guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }
        var options = LaunchOptions()
        options.usesFixtures = arguments.contains("-uiFixtures")
        options.scenario = value("-uiScenario") ?? "live"
        return options
        #else
        return LaunchOptions()
        #endif
    }
}
