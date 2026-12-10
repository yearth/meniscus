import SwiftUI

/// Centered single-line lyric ticker that NEVER pushes sibling controls out of an HStack:
/// - Sizing base is `Color.clear` (`minWidth: 0, maxWidth: .infinity`), with text rendered in `.overlay`
/// - Perfect horizontal centering when the line fits
/// - Gentle marquee glide + soft edge alpha feather when a line overflows
struct LyricTickerView: View {
    let text: String
    let textColor: Color
    let isPlaying: Bool

    @State private var containerWidth: CGFloat = 0
    @State private var textWidth: CGFloat = 0
    @State private var scrollOffset: CGFloat = 0
    @State private var marqueeTask: Task<Void, Never>?

    private var overflows: Bool {
        textWidth > containerWidth + 2 && containerWidth > 20
    }

    var body: some View {
        Color.clear
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            .background {
                GeometryReader { geo in
                    Color.clear
                        .onAppear {
                            containerWidth = geo.size.width
                            restartMarqueeIfNeeded()
                        }
                        .onChange(of: geo.size.width) { _, newVal in
                            containerWidth = newVal
                            restartMarqueeIfNeeded()
                        }
                }
            }
            .overlay(alignment: overflows ? .leading : .center) {
                Text(text)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .background {
                        GeometryReader { geo in
                            Color.clear
                                .onAppear {
                                    textWidth = geo.size.width
                                    restartMarqueeIfNeeded()
                                }
                                .onChange(of: geo.size.width) { _, newVal in
                                    textWidth = newVal
                                    restartMarqueeIfNeeded()
                                }
                        }
                    }
                    .offset(x: overflows ? scrollOffset : 0)
            }
            .mask {
                if overflows {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.07),
                            .init(color: .black, location: 0.90),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                } else {
                    Rectangle()
                }
            }
            .clipped()
            .onChange(of: text) { _, _ in
                restartMarqueeIfNeeded()
            }
            .onChange(of: isPlaying) { _, _ in
                restartMarqueeIfNeeded()
            }
            .onDisappear {
                marqueeTask?.cancel()
                marqueeTask = nil
            }
    }

    private func restartMarqueeIfNeeded() {
        marqueeTask?.cancel()
        marqueeTask = nil
        scrollOffset = 0

        guard isPlaying, overflows else { return }
        let travel = textWidth - containerWidth + 14
        guard travel > 4 else { return }

        let duration = min(max(Double(travel) / 28.0, 1.4), 6.0)
        marqueeTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(750))
            guard !Task.isCancelled else { return }
            withAnimation(.linear(duration: duration)) {
                scrollOffset = -travel
            }
        }
    }
}
