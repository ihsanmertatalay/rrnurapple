import SwiftUI

/// Okuyanlar listesi; açıklaması olan kartlar dokununca açılır.
struct ReadersView: View {
    @EnvironmentObject private var store: RadioStore
    @State private var expandedId: String?

    var body: some View {
        if store.readers.isEmpty {
            EmptyText(text: Strings.readersEmpty)
        } else {
            VStack(spacing: rem(0.5)) {
                ForEach(store.readers) { reader in
                    ReaderCard(reader: reader, open: expandedId == reader.id) {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            expandedId = (expandedId == reader.id) ? nil : reader.id
                        }
                    }
                }
            }
        }
    }
}

private struct ReaderCard: View {
    let reader: Reader
    let open: Bool
    let onToggle: () -> Void

    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    private var scale: CGFloat { min(textScale, 1.4) }

    var body: some View {
        let description = reader.description.trimmedNonEmpty
        let isOpen = open && description != nil
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        VStack(spacing: 0) {
            Button(action: onToggle) {
                HStack(spacing: rem(1)) {
                    Text("📖")
                        .font(.rem(1.5))
                        .frame(width: 44, height: 44)
                        .accessibilityHidden(true)
                    Text(reader.name)
                        .font(.system(size: rem(1) * scale, weight: .medium))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if description != nil {
                        Text("›")
                            .font(.rem(1.5))
                            .foregroundColor(isOpen ? Palette.gold : Color.white.opacity(0.4))
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, rem(1.25))
                .padding(.vertical, rem(1))
                .background(Color.white.opacity(0.06))
                .contentShape(Rectangle())
            }
            .buttonStyle(PressDimStyle())
            .disabled(description == nil)
            .accessibilityValue(description == nil ? "" : (isOpen ? "Açık" : "Kapalı"))

            if isOpen, let description {
                Text(description)
                    .font(.system(size: rem(0.95) * scale))
                    .lineSpacing(rem(0.95) * scale * 0.45)
                    .foregroundColor(Color.white.opacity(0.85))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, rem(1.25))
                    .padding(.top, rem(0.9))
                    .padding(.bottom, rem(1.1))
                    .background(Color.white.opacity(0.04))
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(Palette.gold.opacity(0.35))
                            .frame(height: 1)
                    }
                    .transition(.opacity)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(isOpen ? Palette.gold.opacity(0.35) : Color.white.opacity(0.08), lineWidth: 1))
        .accessibilityIdentifier("readerCard")
    }
}
