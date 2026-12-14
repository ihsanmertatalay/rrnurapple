import SwiftUI

enum MenuView: String {
    case main, readers, about, timer, contact

    var title: String {
        switch self {
        case .main: return Strings.menu
        case .readers: return Strings.menuReaders
        case .about: return Strings.menuAbout
        case .timer: return Strings.menuTimer
        case .contact: return Strings.menuContact
        }
    }
}

/// Menü penceresi (web'deki `.links-modal`).
struct MenuOverlay: View {
    @Binding var view: MenuView
    @Binding var customTimerOpen: Bool
    let onClose: () -> Void
    let onStartSlideshow: () -> Void

    @EnvironmentObject private var contact: ContactFormModel
    @Environment(\.viewport) private var vp
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var contentHeight: CGFloat = 0

    private let cardShape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)

            card
                .frame(maxWidth: 420)
                .padding(rem(1))
                .scaleEffect(shown || reduceMotion ? 1 : 0.95)
                .offset(y: shown || reduceMotion ? 0 : 40)
        }
        .onAppear {
            // cubic-bezier(0.16, 1, 0.3, 1), 350 ms
            withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.35)) { shown = true }
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
    }

    private var card: some View {
        VStack(spacing: 0) {
            MenuHeader(
                title: view.title,
                showBack: view != .main,
                onBack: goBack,
                onClose: onClose
            )
            ScrollViewReader { scroll in
                ScrollView(.vertical, showsIndicators: true) {
                    content(scroll: scroll)
                        .padding(vp.isShort ? rem(0.75) : rem(1))
                        .background(
                            GeometryReader { proxy in
                                Color.clear.preference(key: MenuContentHeightKey.self, value: proxy.size.height)
                            }
                        )
                }
                // Pencere içeriği kadar yüksek olur; sığmazsa ekranı doldurur ve içerik kaydırılır
                .frame(maxHeight: contentHeight)
                .onPreferenceChange(MenuContentHeightKey.self) { contentHeight = $0 }
                .bounceOnlyWhenScrollable()
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .background(ModalBackground())
        .clipShape(cardShape)
        .overlay(cardShape.strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.5), radius: 30, x: 0, y: 25)
        // Pencerenin içine dokunmak menüyü kapatmaz; yalnızca açık klavyeyi indirir
        .contentShape(cardShape)
        .onTapGesture { dismissKeyboard() }
    }

    @ViewBuilder
    private func content(scroll: ScrollViewProxy) -> some View {
        switch view {
        case .main:
            MainMenu(
                onOpen: { target in
                    if target == .contact { contact.open() }
                    view = target
                },
                onStartSlideshow: onStartSlideshow
            )
        case .readers:
            ReadersView()
        case .about:
            AboutView()
        case .timer:
            TimerView(customOpen: $customTimerOpen)
        case .contact:
            ContactView(scroll: scroll, onBackToMenu: { view = .main })
        }
    }

    private func goBack() {
        if view == .timer, customTimerOpen {
            customTimerOpen = false
        } else {
            dismissKeyboard()
            view = .main
        }
    }
}

private struct MenuContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Başlık, Geri ve Kapat düğmeleri aynı dikey eksende ortalı.
private struct MenuHeader: View {
    let title: String
    let showBack: Bool
    let onBack: () -> Void
    let onClose: () -> Void

    @Environment(\.viewport) private var vp

    var body: some View {
        ZStack {
            Text(title)
                .font(.rem(1.2, weight: .semibold))
                .kerning(rem(1.2) * 0.02)
                .foregroundColor(Palette.gold)
                .shadow(color: Palette.gold.opacity(0.3), radius: 4, x: 0, y: 2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, vp.isNarrow ? rem(5.5) : rem(6))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("menuTitle")

            HStack {
                if showBack {
                    Button(action: onBack) {
                        Text(Strings.back)
                            .font(.rem(vp.isNarrow ? 0.85 : 0.9))
                            .foregroundColor(Color.white.opacity(0.8))
                            .padding(.horizontal, vp.isNarrow ? rem(0.7) : rem(0.9))
                            .frame(height: 36)
                            .background(Capsule().fill(Color.white.opacity(0.1)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressDimStyle())
                    .accessibilityLabel(Strings.backAccessibility)
                    .accessibilityIdentifier("menuBack")
                }
                Spacer(minLength: 0)
                Button(action: onClose) {
                    Text("✕")
                        .font(.rem(1.2))
                        .foregroundColor(Color.white.opacity(0.7))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.white.opacity(0.1)))
                        .contentShape(Circle())
                }
                .buttonStyle(PressDimStyle())
                .accessibilityLabel(Strings.close)
                .accessibilityIdentifier("menuClose")
            }
            .padding(.horizontal, 12)
        }
        .frame(maxWidth: .infinity)
        .frame(height: vp.isShort ? 52 : 60)
        .background(Color.black.opacity(0.15))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
        }
    }
}

/// Menü görünümlerinde içerik yokken gösterilen yazı.
struct EmptyText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.rem(1).italic())
            .foregroundColor(Color.white.opacity(0.5))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, rem(1))
            .padding(.vertical, rem(2))
    }
}
