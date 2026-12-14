import SwiftUI

/// body: radial-gradient(ellipse at center, #ac0d0d 0%, #830c0c 50%, #580909 100%)
struct PageBackground: View {
    var body: some View {
        EllipticalGradient(
            stops: [
                .init(color: Palette.bgInner, location: 0),
                .init(color: Palette.bgMid, location: 0.5),
                .init(color: Palette.bgOuter, location: 1),
            ],
            center: .center,
            startRadiusFraction: 0,
            // "farthest-corner": elips en uzak köşeden geçer (yarıçap = kenar/2 × √2)
            endRadiusFraction: 0.7071
        )
        .ignoresSafeArea()
    }
}

/// .links-modal: radial-gradient(ellipse at top, rgba(172,13,13,.98) 0%, rgba(88,9,9,.98) 100%)
struct ModalBackground: View {
    var body: some View {
        GeometryReader { proxy in
            // Merkezi üst kenarda olan elips: iki kat yükseklikte çizilip yarısı gösterilir
            EllipticalGradient(
                colors: [
                    Color(.sRGB, red: 172 / 255, green: 13 / 255, blue: 13 / 255, opacity: 0.98),
                    Color(.sRGB, red: 88 / 255, green: 9 / 255, blue: 9 / 255, opacity: 0.98),
                ],
                center: .center,
                startRadiusFraction: 0,
                endRadiusFraction: 0.7071
            )
            .frame(width: proxy.size.width, height: proxy.size.height * 2)
            .offset(y: -proxy.size.height)
        }
        .clipped()
    }
}
