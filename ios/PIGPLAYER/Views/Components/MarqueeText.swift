import SwiftUI

/// Smooth horizontal marquee label for long track titles and artist names.
struct MarqueeText: View {
    let text: String
    let font: Font
    let color: Color

    @State private var textWidth: CGFloat = 0
    @State private var containerWidth: CGFloat = 0
    @State private var offset: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let needsScroll = textWidth > geo.size.width + 4

            ZStack(alignment: needsScroll ? .leading : .center) {
                Text(text)
                    .font(font)
                    .foregroundColor(color)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .background(
                        GeometryReader { textGeo in
                            Color.clear.onAppear {
                                textWidth = textGeo.size.width
                                containerWidth = geo.size.width
                                restartAnimationIfNeeded()
                            }
                            .onChange(of: text) { _ in
                                textWidth = textGeo.size.width
                                containerWidth = geo.size.width
                                restartAnimationIfNeeded()
                            }
                        }
                    )
                    .offset(x: needsScroll ? offset : 0)
            }
            .frame(width: geo.size.width, alignment: needsScroll ? .leading : .center)
            .clipped()
            .onChange(of: geo.size.width) { newWidth in
                containerWidth = newWidth
                restartAnimationIfNeeded()
            }
        }
        .frame(height: 24)
    }

    private func restartAnimationIfNeeded() {
        offset = 0
        guard textWidth > containerWidth + 4 else { return }
        let distance = textWidth - containerWidth + 12
        let duration = max(3.0, Double(distance) / 28.0)

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            withAnimation(
                .linear(duration: duration)
                .repeatForever(autoreverses: true)
            ) {
                offset = -distance
            }
        }
    }
}
