import SwiftUI

/// Hakkında metni, gizlilik politikası bağlantısı ve sürüm bilgisi.
struct AboutView: View {
    @EnvironmentObject private var store: RadioStore
    @Environment(\.openURL) private var openURL
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    var body: some View {
        let scale = min(textScale, 1.5)
        VStack(spacing: 0) {
            if store.about.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                EmptyText(text: Strings.aboutEmpty)
            } else {
                Text(store.about)
                    .font(.system(size: rem(1) * scale))
                    .lineSpacing(rem(1) * scale * 0.5)
                    .foregroundColor(Color.white.opacity(0.9))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, rem(0.5))
                    .textSelection(.enabled)
                    .accessibilityIdentifier("aboutText")
            }

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
                .padding(.top, rem(0.75))
                .padding(.bottom, rem(0.25))

            Button {
                openURL(AppEnvironment.privacyPolicyURL)
            } label: {
                Text(Strings.privacyPolicy)
                    .font(.rem(0.9, weight: .medium))
                    .foregroundColor(Palette.gold)
                    .underline()
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressDimStyle())
            .accessibilityAddTraits(.isLink)
            .accessibilityIdentifier("privacyPolicy")

            Text(Strings.version(AppEnvironment.appVersion))
                .font(.rem(0.75))
                .foregroundColor(Color.white.opacity(0.4))
                .padding(.bottom, rem(0.25))
        }
    }
}
