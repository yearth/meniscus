import MeniscusCore
import SwiftUI

/// Crisp low-FPS (3.5 Hz) pixel-art companion for the collapsed notch.
/// Uses its own periodic timeline so the outer 120 Hz liquid canvas stays completely paused at rest.
struct PixelSpriteView: View {
    let style: PixelMascotStyle
    let accentColor: Color
    let hasUnread: Bool
    var followAccentColor: Bool = false
    let animate: Bool

    private var tintWithAccent: Bool {
        hasUnread || followAccentColor
    }

    var body: some View {
        if style == .none {
            EmptyView()
        } else {
            TimelineView(.periodic(from: .now, by: animate ? 0.28 : 60.0)) { timeline in
                let tick = animate ? Int(timeline.date.timeIntervalSinceReferenceDate / 0.28) : 0
                Canvas { context, size in
                    switch style {
                    case .ripple:
                        drawRippleMatrix(context: &context, size: size, tick: tick)
                    case .jellyfish:
                        drawJellyfish(context: &context, size: size, tick: tick)
                    case .clawd:
                        drawClawd(context: &context, size: size, tick: tick)
                    case .none:
                        break
                    }
                }
            }
            .frame(width: 24, height: 15)
            .accessibilityHidden(true)
        }
    }

    // MARK: - 1. Meniscus Dot-Matrix Wave (11 x 7)

    private func drawRippleMatrix(context: inout GraphicsContext, size: CGSize, tick: Int) {
        let cols = 11
        let rows = 7
        let cell: CGFloat = 2.0
        let pitch: CGFloat = 2.15
        let totalW = CGFloat(cols - 1) * pitch + cell
        let totalH = CGFloat(rows - 1) * pitch + cell
        let ox = floor((size.width - totalW) * 0.5)
        let oy = floor((size.height - totalH) * 0.5)

        let phase = Double(tick) * (hasUnread ? 0.72 : 0.42)
        let primary = tintWithAccent ? accentColor : Color(red: 0.62, green: 0.78, blue: 0.98)

        for r in 0..<rows {
            for c in 0..<cols {
                let xNorm = Double(c) / Double(cols - 1) // 0..1
                // Meniscus curve: edges gently climb up like surface tension against walls
                let wallLift = pow(abs(xNorm - 0.5) * 2.0, 2.2) * 1.4
                let wave = sin(xNorm * Double.pi * 2.0 - phase) * (hasUnread ? 1.15 : 0.75)
                let surfaceRow = 3.7 - wallLift + wave

                let dist = Double(r) - surfaceRow
                let alpha: Double
                let color: Color
                if abs(dist) < 0.65 {
                    // Crisp bright meniscus crest
                    alpha = hasUnread ? 0.96 : 0.84
                    color = primary
                } else if dist >= 0.65 && dist < 2.2 {
                    // Translucent liquid body underneath
                    alpha = hasUnread ? 0.34 : 0.22
                    color = primary
                } else {
                    // Faint dot-matrix grid above surface
                    alpha = 0.08
                    color = .white
                }

                let rect = CGRect(
                    x: ox + CGFloat(c) * pitch,
                    y: oy + CGFloat(r) * pitch,
                    width: cell - 0.3,
                    height: cell - 0.3
                )
                context.fill(Path(roundedRect: rect, cornerRadius: 0.4), with: .color(color.opacity(alpha)))
            }
        }
    }

    // MARK: - 2. Pixel Jellyfish (10 x 8, 4 frames + occasional blink)

    private func drawJellyfish(context: inout GraphicsContext, size: CGSize, tick: Int) {
        let blink = !hasUnread && (tick % 14 == 13)
        let strideFrame = tick % 4

        let frames: [[String]] = [
            [
                "...CCCC...",
                "..CCLLCC..",
                ".CCCEECC..",
                ".CCCCCCCC.",
                "..C.CC.C..",
                "..c..c.c..",
                ".c...c..c.",
                ".........."
            ],
            [
                "..........",
                "...CCCC...",
                "..CCLLCC..",
                ".CCCEECC..",
                ".CCCCCCCC.",
                "..C.CC.C..",
                ".c..c..c..",
                "..c..c...."
            ],
            [
                "...CCCC...",
                "..CCLLCC..",
                ".CCCEECC..",
                ".CCCCCCCC.",
                ".C..CC..C.",
                "..c.c..c..",
                "..c..c....",
                ".........."
            ],
            [
                "..CCCCCC..",
                ".CCLLLLCC.",
                ".CCCEECC..",
                "..CCCCCC..",
                "..C.CC.C..",
                ".c..c..c..",
                "....c.....",
                ".........."
            ]
        ]

        let bobY: CGFloat = hasUnread ? (tick % 2 == 0 ? -0.8 : 0.6) : 0
        let base = tintWithAccent ? accentColor : Color(red: 0.58, green: 0.78, blue: 1.0)
        let light = Color.white.opacity(tintWithAccent ? 0.92 : 0.72)

        renderBitmap(
            frames[strideFrame],
            in: &context,
            size: size,
            pixel: 1.85,
            offsetY: bobY
        ) { ch in
            switch ch {
            case "C": return base.opacity(hasUnread ? 0.95 : 0.72)
            case "L": return light
            case "c": return base.opacity(hasUnread ? 0.58 : 0.42)
            case "E": return blink ? base.opacity(0.6) : Color(red: 0.04, green: 0.05, blue: 0.08)
            default: return nil
            }
        }
    }

    // MARK: - 3. Pixel Clawd Companion (11 x 8, idle blink/look, alert wave)

    private func drawClawd(context: inout GraphicsContext, size: CGSize, tick: Int) {
        let alertFrames: [[String]] = [
            [
                ".C.......C.",
                ".C.CCCCC.C.",
                "..CCCCCCC..",
                "..CECCCEC..",
                "..CCCCCCC..",
                "...CCCCC...",
                "..C..C..C..",
                "..........."
            ],
            [
                "...........",
                ".C.CCCCC.C.",
                "..CCCCCCC..",
                "..CECCCEC..",
                "..CCCCCCC..",
                "...CCCCC...",
                ".C..C.C..C.",
                "..........."
            ]
        ]

        let idleFrames: [[String]] = [
            [
                "...........",
                "...CCCCC...",
                "..CCCCCCC..",
                ".CCECCC.CC.",
                ".CCCCCCCCC.",
                "..CCCCCCC..",
                "..C.C.C.C..",
                "..........."
            ],
            [
                "...........",
                "...CCCCC...",
                "..CCCCCCC..",
                ".CC.CCCECC.",
                ".CCCCCCCCC.",
                "..CCCCCCC..",
                "..C.C.C.C..",
                "..........."
            ],
            [
                "...........",
                "...CCCCC...",
                "..CCCCCCC..",
                ".CCCCCCCCC.",
                ".CCCCCCCCC.",
                "..CCCCCCC..",
                "..C.C.C.C..",
                "..........."
            ]
        ]

        let bitmap: [String]
        let bobY: CGFloat
        if hasUnread {
            bitmap = alertFrames[tick % alertFrames.count]
            bobY = tick % 2 == 0 ? -0.9 : 0.3
        } else {
            let mod = tick % 16
            if mod == 15 {
                bitmap = idleFrames[2] // blink
            } else if mod >= 8 && mod <= 11 {
                bitmap = idleFrames[1] // glance right
            } else {
                bitmap = idleFrames[0] // rest
            }
            bobY = 0
        }

        let bodyColor = tintWithAccent ? accentColor : Color(red: 0.86, green: 0.56, blue: 0.44)
        renderBitmap(
            bitmap,
            in: &context,
            size: size,
            pixel: 1.8,
            offsetY: bobY
        ) { ch in
            switch ch {
            case "C": return bodyColor.opacity(hasUnread ? 0.96 : 0.80)
            case "E": return Color(red: 0.05, green: 0.05, blue: 0.08)
            default: return nil
            }
        }
    }

    private func renderBitmap(
        _ rows: [String],
        in context: inout GraphicsContext,
        size: CGSize,
        pixel: CGFloat,
        offsetY: CGFloat,
        palette: (Character) -> Color?
    ) {
        let rowCount = rows.count
        let colCount = rows.first?.count ?? 0
        let totalW = CGFloat(colCount) * pixel
        let totalH = CGFloat(rowCount) * pixel
        let ox = floor((size.width - totalW) * 0.5)
        let oy = floor((size.height - totalH) * 0.5) + offsetY

        for (r, line) in rows.enumerated() {
            for (c, ch) in line.enumerated() {
                guard let color = palette(ch) else { continue }
                let rect = CGRect(
                    x: ox + CGFloat(c) * pixel,
                    y: oy + CGFloat(r) * pixel,
                    width: pixel - 0.15,
                    height: pixel - 0.15
                )
                context.fill(Path(rect), with: .color(color))
            }
        }
    }
}
