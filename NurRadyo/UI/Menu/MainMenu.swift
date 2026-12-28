import SwiftUI

/// Ana menü: öne çıkan bağlantılar, uygulama bölümleri ve sosyal medya bağlantıları.
struct MainMenu: View {
    let onOpen: (MenuView) -> Void
    let onStartSlideshow: () -> Void

    @EnvironmentObject private var store: RadioStore
    @EnvironmentObject private var sleepTimer: SleepTimer
    @Environment(\.viewport) private var vp
    @Environment(\.openURL) private var openURL

    var body: some View {
        let links = store.links.filter { !LinkRules.isHiddenOnIOS($0) && LinkRules.openableURL($0.url) != nil }
        let stores = links.filter { LinkRules.featured($0) == .appStore }
        let youtube = links.filter { LinkRules.featured($0) == .youtube }
        let others = links.filter { LinkRules.featured($0) == nil }
        let gap = vp.clampVh(rem(0.45), 1.2, rem(0.75))
        let sectionSpacing = vp.clampVh(rem(0.6), 1.6, rem(1))

        VStack(spacing: 0) {
            // Mağaza (web'de Google Play ile yan yana; iOS'ta yalnızca App Store, bkz. LinkRules)
            if !stores.isEmpty {
                HStack(spacing: gap) {
                    ForEach(stores) { link in
                        StoreLink { open(link) }
                    }
                }
                .padding(.bottom, gap)
            }

            // YouTube: altta tam genişlik
            if !youtube.isEmpty {
                VStack(spacing: gap) {
                    ForEach(youtube) { link in
                        FeaturedLink(link: link) { open(link) }
                    }
                }
                .padding(.bottom, sectionSpacing)
            }

            VStack(spacing: gap) {
                MenuTile(icon: "⏳", title: Strings.menuTimer, identifier: "menuTimer", showsTimerBadge: sleepTimer.endAt != nil) {
                    onOpen(.timer)
                }
                if !store.slides.isEmpty {
                    MenuTile(icon: "🖼️", title: Strings.menuSlideshow, identifier: "menuSlideshow", action: onStartSlideshow)
                }
                MenuTile(icon: "📖", title: Strings.menuReaders, identifier: "menuReaders") { onOpen(.readers) }
                MenuTile(icon: "ℹ️", title: Strings.menuAbout, identifier: "menuAbout") { onOpen(.about) }
                MenuTile(icon: "✉️", title: Strings.menuContact, identifier: "menuContact") { onOpen(.contact) }
            }

            if !others.isEmpty {
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 1)
                    .padding(.vertical, sectionSpacing)
                CenteredFlowLayout(horizontalSpacing: rem(0.75), verticalSpacing: rem(0.5)) {
                    ForEach(others) { link in
                        SocialLink(link: link, showName: !vp.isShort) { open(link) }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func open(_ link: LinkItem) {
        guard let url = LinkRules.openableURL(link.url) else { return }
        openURL(url)
    }
}

/// Mağaza kartı (web'deki `.menu-store-item`): logo + iki satır yazı.
private struct StoreLink: View {
    let action: () -> Void

    @Environment(\.viewport) private var vp

    var body: some View {
        let iconSize = vp.clampVw(24, 7, 32)
        Button(action: action) {
            HStack(spacing: vp.clampVw(rem(0.35), 1.8, rem(0.6))) {
                BrandIconView(spec: BrandIconData.appStore)
                    .frame(width: iconSize, height: iconSize)
                VStack(alignment: .leading, spacing: 0) {
                    Text(Strings.storeForIPhone)
                        .font(.system(size: vp.clampVw(rem(0.62), 2.8, rem(0.78)), weight: .medium))
                        .foregroundColor(Palette.storeCaption)
                    Text(Strings.storeAppStore)
                        .font(.system(size: vp.clampVw(rem(0.78), 3.6, rem(1)), weight: .bold))
                        .foregroundColor(Palette.featuredText)
                }
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, rem(0.4))
            .padding(.vertical, vp.clampVh(rem(0.6), 1.8, rem(0.9)))
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
            .shadow(color: Color.black.opacity(0.25), radius: 7, x: 0, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.97))
        .accessibilityAddTraits(.isLink)
        .accessibilityIdentifier("storeLink")
    }
}

private struct FeaturedLink: View {
    let link: LinkItem
    let action: () -> Void

    @Environment(\.viewport) private var vp

    var body: some View {
        let iconSize = vp.clampVh(26, 3.8, 32)
        Button(action: action) {
            HStack(spacing: rem(1)) {
                LinkIcon(link: link)
                    .frame(width: iconSize, height: iconSize)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                Text(link.name)
                    .font(.system(size: vp.clampVh(rem(0.95), 2.2, rem(1.1)), weight: .bold))
                    .foregroundColor(Palette.featuredText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("›")
                    .font(.rem(1.5))
                    .foregroundColor(Color.black.opacity(0.35))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, rem(1.25))
            .padding(.vertical, vp.clampVh(rem(0.65), 2, rem(1.05)))
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
            .shadow(color: Color.black.opacity(0.2), radius: 7.5, x: 0, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.98))
        .accessibilityAddTraits(.isLink)
        .accessibilityIdentifier("featuredLink")
    }
}

private struct MenuTile: View {
    let icon: String
    let title: String
    let identifier: String
    var showsTimerBadge = false
    let action: () -> Void

    @Environment(\.viewport) private var vp

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Text(icon)
                    .font(.system(size: vp.clampVh(rem(1.4), 3.2, rem(1.8))))
                    .frame(width: rem(2))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: vp.clampVh(rem(1), 2.3, rem(1.15)), weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .padding(.leading, rem(1))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if showsTimerBadge {
                    SleepTimerBadge()
                }
                Text("›")
                    .font(.rem(1.5))
                    .foregroundColor(Color.white.opacity(0.35))
                    .padding(.leading, rem(0.5))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, rem(1.25))
            .padding(.vertical, vp.clampVh(rem(0.7), 2.2, rem(1.15)))
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.07)))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.98))
        .accessibilityIdentifier(identifier)
    }
}

/// Zamanlayıcı kuruluysa menü satırında kalan süre.
private struct SleepTimerBadge: View {
    @EnvironmentObject private var sleepTimer: SleepTimer
    @EnvironmentObject private var ticker: SecondTicker

    var body: some View {
        let seconds = ListenerMath.sleepRemaining(
            endAtMs: sleepTimer.endAt.map { $0.timeIntervalSince1970 * 1000 },
            nowMs: ticker.nowMs
        )
        Text(Formatting.sleepTime(seconds))
            .font(.rem(0.8, weight: .bold))
            .monospacedDigit()
            .foregroundColor(Palette.bgOuter)
            .padding(.horizontal, rem(0.6))
            .padding(.vertical, rem(0.15))
            .background(Capsule().fill(Palette.gold))
            .accessibilityIdentifier("timerBadge")
    }
}

private struct SocialLink: View {
    let link: LinkItem
    let showName: Bool
    let action: () -> Void

    @Environment(\.viewport) private var vp

    var body: some View {
        let circle = vp.clampVh(38, 6, 48)
        Button(action: action) {
            VStack(spacing: rem(0.3)) {
                ZStack {
                    Circle().fill(Color.white.opacity(0.92))
                    if link.customIcon.trimmedNonEmpty != nil {
                        LinkIcon(link: link)
                            .clipShape(Circle())
                    } else {
                        LinkIcon(link: link)
                            .frame(width: 24, height: 24)
                    }
                }
                .frame(width: circle, height: circle)
                if showName {
                    Text(link.name)
                        .font(.rem(0.7))
                        .foregroundColor(Color.white.opacity(0.75))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(width: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.92))
        .accessibilityLabel(link.name)
        .accessibilityAddTraits(.isLink)
        .accessibilityIdentifier("socialLink")
    }
}

/// Bağlantının ikonu: yönetim panelinden yüklenmiş özel resim ya da marka ikonu.
private struct LinkIcon: View {
    let link: LinkItem

    @EnvironmentObject private var environment: AppEnvironment

    var body: some View {
        if let custom = link.customIcon.trimmedNonEmpty {
            RemoteImage(url: environment.api.iconURL(filename: custom), maxPixelSize: 192) {
                Color.black.opacity(0.06)
            }
        } else {
            BrandIconView(iconId: link.iconId)
        }
    }
}
