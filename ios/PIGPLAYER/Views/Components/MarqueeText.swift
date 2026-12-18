import SwiftUI

/// Smooth horizontal marquee label for long track titles and artist names.
/// Cancels pending animation work items cleanly so animations never stack up over long sessions.
struct MarqueeText: View {
    let text: String
    let font: Font
    let color: Color

    @State private var textWidth: CGFloat = 0
    @State private var containerWidth: CGFloat = 0
    @State private var offset: CGFloat = 0
    @State private var pendingWorkItem: DispatchWorkItem?
    @State private var activeKey: String = ""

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
                                updateMetrics(newTextW: textGeo.size.width, newContainerW: geo.size.width)
                            }
                            .onChange(of: text) { _ in
                                updateMetrics(newTextW: textGeo.size.width, newContainerW: geo.size.width)
                            }
                        }
                    )
                    .offset(x: needsScroll ? offset : 0)
            }
            .frame(width: geo.size.width, alignment: needsScroll ? .leading : .center)
            .clipped()
            .onChange(of: geo.size.width) { newWidth in
                if abs(newWidth - containerWidth) > 2 {
                    updateMetrics(newTextW: textWidth, newContainerW: newWidth)
                }
            }
            .onDisappear {
                pendingWorkItem?.cancel()
                pendingWorkItem = nil
            }
        }
        .frame(height: 24)
    }

    private func updateMetrics(newTextW: CGFloat, newContainerW: CGFloat) {
        let key = "\(text)|\(Int(newTextW))|\(Int(newContainerW))"
        guard key != activeKey else { return }
        activeKey = key
        textWidth = newTextW
        containerWidth = newContainerW
        restartAnimationIfNeeded()
    }

    private func restartAnimationIfNeeded() {
        pendingWorkItem?.cancel()
        pendingWorkItem = nil

        withAnimation(.none) {
            offset = 0
        }

        guard textWidth > containerWidth + 4 else { return }
        let distance = textWidth - containerWidth + 12
        let duration = max(3.0, Double(distance) / 28.0)

        let item = DispatchWorkItem {
            withAnimation(
                .linear(duration: duration)
                .repeatForever(autoreverses: true)
            ) {
                offset = -distance
            }
        }
        pendingWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: item)
    }
}
