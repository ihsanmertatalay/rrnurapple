import SwiftUI

/// Öğeleri satırlara dizen, her satırı yatayda ortalayan yerleşim (CSS `flex-wrap` + `justify-content: center`).
struct CenteredFlowLayout: Layout {
    var horizontalSpacing: CGFloat
    var verticalSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = makeRows(maxWidth: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.reduce(0) { $0 + $1.height } + verticalSpacing * CGFloat(max(0, rows.count - 1))
        let widest = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in makeRows(maxWidth: bounds.width, subviews: subviews) {
            var x = bounds.minX + (bounds.width - row.width) / 2
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(
                    at: CGPoint(x: x, y: y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(size)
                )
                x += size.width + horizontalSpacing
            }
            y += row.height + verticalSpacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func makeRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let widthWithItem = row.indices.isEmpty ? size.width : row.width + horizontalSpacing + size.width
            if !row.indices.isEmpty, widthWithItem > maxWidth {
                rows.append(row)
                row = Row(indices: [index], width: size.width, height: size.height)
            } else {
                row.indices.append(index)
                row.width = widthWithItem
                row.height = max(row.height, size.height)
            }
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}

/// Dinleyici sayfasının dikey düzeni: [üst boşluk] [oynatıcı] [alt bölge].
/// Üst boşluk ve alt bölge kalan yüksekliği eşit paylaşır, oynatıcı ortada kalır; alt bölge en az
/// `bottomMinHeight` olur. İçerik ekrana sığmazsa (yatay telefon) toplam yükseklik büyür ve kaydırılır.
/// Üçüncü alt görünüm (amblem) başlığın üstündeki mevcut boşluğa yerleşir; diğerlerinin yerini değiştirmez.
struct ListenerColumnLayout: Layout {
    var viewportHeight: CGFloat
    var bottomMinHeight: CGFloat
    /// Oynatıcının kendi üst boşluğu: amblem başlığa bu kadar yaklaşabilir.
    var playerTopPadding: CGFloat
    /// 0 ise amblem gösterilmez.
    var emblemMaxHeight: CGFloat

    private struct Metrics {
        var top: CGFloat
        var player: CGSize
        var bottom: CGFloat
    }

    private func metrics(width: CGFloat, subviews: Subviews) -> Metrics {
        guard subviews.count == 3 else { return Metrics(top: 0, player: .zero, bottom: 0) }
        let player = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let free = max(0, viewportHeight - player.height)
        var bottom = (free / 2).rounded(.down)
        var top = free - bottom
        if bottom < bottomMinHeight {
            bottom = bottomMinHeight
            top = max(0, viewportHeight - player.height - bottomMinHeight)
        }
        return Metrics(top: top, player: player, bottom: bottom)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let values = metrics(width: width, subviews: subviews)
        return CGSize(width: width, height: values.top + values.player.height + values.bottom)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let values = metrics(width: bounds.width, subviews: subviews)
        subviews[0].place(
            at: CGPoint(x: bounds.midX, y: bounds.minY + values.top),
            anchor: .top,
            proposal: ProposedViewSize(width: bounds.width, height: nil)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + values.top + values.player.height),
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: values.bottom)
        )
        // Amblem: üstte 6 pt pay bırakır, başlığa 2 pt'ye kadar yaklaşır; çok küçülecekse gösterilmez
        let emblemBottom = values.top + playerTopPadding - 2
        let available = min(emblemBottom - 6, emblemMaxHeight)
        let emblemHeight = available < 40 ? 0 : available
        subviews[2].place(
            at: CGPoint(x: bounds.midX, y: bounds.minY + emblemBottom),
            anchor: .bottom,
            proposal: ProposedViewSize(width: emblemHeight * RadioEmblem.aspectRatio, height: emblemHeight)
        )
    }
}
