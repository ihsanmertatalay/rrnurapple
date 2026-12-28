import SwiftUI

/// Uygulamanın tek ekranı: canlı yayın oynatıcısı; üzerinde menü penceresi ve resim modu açılır.
struct ListenerScreen: View {
    @EnvironmentObject private var store: RadioStore
    @EnvironmentObject private var contact: ContactFormModel

    @State private var menuOpen = false
    @State private var menuView: MenuView = .main
    @State private var customTimerOpen = false
    @State private var slideshowOpen = false
    /// Menü penceresi klavye açılınca daralır; ölçüleri ise klavyesiz ekran boyutuna göre kalır.
    @State private var menuViewport = Viewport(width: 400, height: 800)

    var body: some View {
        ZStack {
            PageBackground()

            GeometryReader { proxy in
                let viewport = Viewport(width: proxy.size.width, height: proxy.size.height)
                ZStack(alignment: .bottomTrailing) {
                    ListenerContent(onOpenTimer: { openMenu(.timer) })
                    MenuButton { openMenu(.main) }
                        .padding(.trailing, 20)
                        .padding(.bottom, 20)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .environment(\.viewport, viewport)
                .environment(\.motionPaused, menuOpen || slideshowOpen)
                // Menü açıkken arkadaki ekran bulanıklaşır (backdrop-filter: blur(8px))
                .blur(radius: menuOpen ? 8 : 0)
                .accessibilityHidden(menuOpen || slideshowOpen)
                .onAppear { menuViewport = viewport }
                .onChange(of: viewport) { menuViewport = $0 }
            }
            .ignoresSafeArea(.keyboard)

            if menuOpen {
                MenuOverlay(
                    view: $menuView,
                    customTimerOpen: $customTimerOpen,
                    onClose: closeMenu,
                    onStartSlideshow: {
                        closeMenu()
                        withAnimation(.easeInOut(duration: 0.3)) { slideshowOpen = true }
                    }
                )
                .environment(\.viewport, menuViewport)
                .zIndex(1)
                .transition(.opacity)
            }

            if slideshowOpen, !store.slides.isEmpty {
                Slideshow(slides: store.slides) {
                    withAnimation(.easeInOut(duration: 0.3)) { slideshowOpen = false }
                }
                .zIndex(2)
                .transition(.opacity)
            }
        }
    }

    private func openMenu(_ view: MenuView) {
        menuView = view
        customTimerOpen = false
        if view == .contact { contact.open() }
        withAnimation(.easeOut(duration: 0.25)) { menuOpen = true }
    }

    private func closeMenu() {
        dismissKeyboard()
        withAnimation(.easeIn(duration: 0.2)) { menuOpen = false }
    }
}

// MARK: - Sayfa düzeni

private struct ListenerContent: View {
    let onOpenTimer: () -> Void

    @EnvironmentObject private var store: RadioStore
    @Environment(\.viewport) private var viewport

    /// .listener-bottom-zone: Menü düğmesinin dikey ortası alttan 40 pt; en az 40 pt + 2,4rem
    private let menuCenter: CGFloat = 40

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            ListenerColumnLayout(
                viewportHeight: viewport.height,
                bottomMinHeight: menuCenter + rem(2.4),
                playerTopPadding: viewport.playerTopPadding,
                emblemMaxHeight: emblemMaxHeight
            ) {
                RadioPlayerView(onOpenTimer: onOpenTimer)
                    .frame(maxWidth: 1200)
                NoticeStrip(notices: store.notices)
                    .padding(.horizontal, 16)
                    .padding(.bottom, menuCenter)
                RadioEmblem()
            }
        }
        .bounceOnlyWhenScrollable()
    }

    /// Yan çevrilmiş telefonda başlığın üstünde yer yoktur.
    private var emblemMaxHeight: CGFloat {
        if viewport.width > viewport.height, viewport.height <= 500 { return 0 }
        return min(viewport.vh(15.4), 170)
    }
}

private extension Viewport {
    /// Oynatıcının (`.radio-player`) üst boşluğu.
    var playerTopPadding: CGFloat { clampVh(rem(0.5), 3, rem(3)) }
}

/// Alttaki kayan duyuru şeridi (web'deki `.notice-marquee`).
private struct NoticeStrip: View {
    let notices: [NoticeText]

    var body: some View {
        ZStack {
            Color.clear
            if !notices.isEmpty {
                let joined = notices.map(\.text).joined(separator: "   •   ")
                MarqueeText(
                    text: joined,
                    font: .rem(0.85),
                    color: Color.white.opacity(0.45),
                    duration: Formatting.noticeDuration(characterCount: joined.count),
                    kerning: rem(0.85) * 0.01,
                    fadeEdges: true
                )
                .frame(maxWidth: 520)
                .accessibilityLabel("\(Strings.announcements): \(joined)")
                .accessibilityIdentifier("noticeStrip")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Oynatıcı

private struct RadioPlayerView: View {
    let onOpenTimer: () -> Void

    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var store: RadioStore
    @EnvironmentObject private var player: RadioPlayer
    @EnvironmentObject private var sleepTimer: SleepTimer
    @Environment(\.viewport) private var vp

    var body: some View {
        let radio = store.radioState
        let track = radio.currentTrack

        VStack(spacing: 0) {
            RadioTitle()
            // .radio-logo ve boş .now-playing alt boşlukları (CSS'te birleşir: büyük olan geçerli)
            Spacer()
                .frame(height: max(vp.clampVh(rem(0.5), 3, rem(2)), vp.clampVh(rem(0.25), 2, rem(2))))

            // .player-controls
            VStack(spacing: vp.clampVh(rem(0.5), 2, rem(1.5))) {
                PlayButton(
                    playing: player.isPlaying,
                    buffering: player.isPlaying && player.isBuffering,
                    enabled: radio.isPlaying || player.isPlaying,
                    size: vp.clampVh(64, 12, 100),
                    glyphSize: vp.clampVh(rem(1.7), 4.5, rem(2.5)),
                    action: {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        player.togglePlay()
                    }
                )

                if let reader = track?.readerText {
                    Text(reader)
                        .font(.rem(1.2, weight: .medium))
                        .foregroundColor(Palette.gold)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .accessibilityIdentifier("readerName")
                }

                if let description = track?.descriptionText {
                    MarqueeText(
                        text: description,
                        font: .rem(1, weight: .bold),
                        color: .white,
                        duration: 15
                    )
                    .frame(maxWidth: 600)
                    .accessibilityIdentifier("trackDescription")
                }

                // Telefonda ekranı boydan boya kaplar; geniş ekranda (web'deki gibi) en çok 600 pt
                Waveform(
                    active: player.isPlaying,
                    height: vp.clampVh(44, 9, 80),
                    verticalPadding: vp.clampVh(4, 1, 10),
                    gap: vp.width > 768 ? 2 : 1,
                    level: { [weak player] in player?.currentLevel() ?? 0 }
                )
                .frame(maxWidth: vp.width > 768 ? 600 : .infinity)

                if radio.isPlaying {
                    CountdownText()
                }
            }

            Spacer().frame(height: vp.clampVh(rem(0.5), 2.5, rem(2)))

            if !radio.isPlaying {
                Text(Strings.offlineMessage)
                    .font(.rem(1))
                    .foregroundColor(Color.white.opacity(0.5))
                    .padding(.bottom, rem(1))
                    .accessibilityIdentifier("offlineMessage")
            }

            VolumeControl(
                volume: player.volume,
                onVolumeChange: { environment.setVolume($0) },
                onToggleMute: { environment.toggleMute() }
            )

            Spacer().frame(height: vp.clampVh(rem(0.4), 1.5, rem(1)))
            ListenerCountText()

            // Aktif zamanlayıcı göstergesi
            if sleepTimer.endAt != nil {
                Spacer().frame(height: vp.clampVh(rem(0.35), 1, rem(0.75)))
                SleepTimerPill(action: onOpenTimer)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, vp.playerTopPadding)
        .padding(.bottom, vp.clampVh(rem(0.25), 1, rem(1)))
    }
}

private struct RadioTitle: View {
    @Environment(\.viewport) private var vp

    var body: some View {
        let mainSize = min(rem(3.5), vp.vh(7), vp.vw(11))
        let subSize = min(rem(2.8), vp.vh(6), vp.vw(10))
        VStack(spacing: vp.clampVh(rem(0.15), 0.8, rem(0.5))) {
            Text(Strings.titleMain)
                .font(.title(size: mainSize))
                .kerning(mainSize * 0.03)
                .foregroundColor(Palette.gold)
                .glow(Palette.gold.opacity(0.5), blur: 26)
            Text(Strings.titleSub)
                .font(.title(size: subSize))
                .kerning(subSize * 0.05)
                .foregroundColor(Palette.cream)
                .glow(Palette.creamGlow.opacity(0.5), blur: 26)
        }
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Strings.appName)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("radioTitle")
    }
}

/// Parçanın kalan süresi. Saniyede bir yalnızca bu görünüm yeniden çizilir.
private struct CountdownText: View {
    @EnvironmentObject private var store: RadioStore
    @EnvironmentObject private var player: RadioPlayer
    @EnvironmentObject private var ticker: SecondTicker

    var body: some View {
        let remaining = ListenerMath.remainingSeconds(
            state: store.radioState,
            nowMs: ticker.nowMs,
            clockOffsetMs: store.clockOffsetMs,
            bufferedAhead: player.bufferedAhead
        )
        Group {
            if let remaining {
                Text(Formatting.duration(remaining))
                    .font(.countdown(size: rem(1)))
                    .kerning(1)
                    .foregroundColor(Palette.countdown)
                    .glow(Palette.gold.opacity(0.4), blur: 8)
                    .accessibilityLabel("\(Strings.remainingTime) \(Formatting.duration(remaining))")
                    .accessibilityIdentifier("countdown")
            }
        }
        .onChange(of: remaining) { value in
            // Süre bitti ama yeni parça bilgisi gelmediyse sunucuya sor
            if value == 0 { store.requestEndRefresh() }
        }
    }
}

private struct ListenerCountText: View {
    @EnvironmentObject private var store: RadioStore
    @EnvironmentObject private var ticker: SecondTicker

    var body: some View {
        let count = store.radioState.listeners + ListenerMath.displayListenerOffset(
            nowMs: ticker.nowMs,
            boost: store.radioState.listenerBoost
        )
        Text(Strings.listeners(count))
            .font(.rem(0.9))
            .foregroundColor(Color.white.opacity(0.5))
            .monospacedDigit()
            .accessibilityIdentifier("listenerCount")
    }
}

private struct SleepTimerPill: View {
    let action: () -> Void

    @EnvironmentObject private var sleepTimer: SleepTimer
    @EnvironmentObject private var ticker: SecondTicker

    var body: some View {
        let seconds = ListenerMath.sleepRemaining(
            endAtMs: sleepTimer.endAt.map { $0.timeIntervalSince1970 * 1000 },
            nowMs: ticker.nowMs
        )
        Button(action: action) {
            HStack(spacing: rem(0.4)) {
                Text("⏳")
                    .font(.rem(1))
                Text(Formatting.sleepTime(seconds))
                    .font(.rem(0.85))
                    .monospacedDigit()
                    .foregroundColor(Palette.gold)
            }
            .padding(.horizontal, rem(0.9))
            .padding(.vertical, rem(0.35))
            .background(Capsule().fill(Palette.gold.opacity(0.12)))
            .overlay(Capsule().strokeBorder(Palette.gold.opacity(0.35), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel("\(Strings.sleepTimerActive): \(Formatting.sleepTime(seconds))")
        .accessibilityIdentifier("sleepTimerPill")
    }
}

private struct MenuButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(Strings.menu)
                .font(.rem(1, weight: .semibold))
                .kerning(rem(1) * 0.02)
                .foregroundColor(Color.white.opacity(0.85))
                .padding(.horizontal, rem(1.25))
                .padding(.vertical, rem(0.55))
                .background(Capsule().fill(Color.white.opacity(0.07)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier("menuButton")
    }
}
