import MeniscusCore
import SwiftUI

/// Renders the BrimDeck-inspired meniscus surface:
/// - Two-segment cubic Bézier shoulders anchored flush at y = 0
/// - Analytic viscous-liquid ripples & trailing micro-beads
/// - Shade backdrop + dual-layer two-flash backlight glow (visible on both light and dark wallpapers)
/// - Indicator bar mode with metaball droplet necks & breathing glow
struct LiquidIslandCanvas: View {
    let surfaceSize: CGSize
    let isIndicator: Bool
    let isHidden: Bool
    let unreadCount: Int
    let liquid: IslandLiquid?
    let liquidElapsed: Double
    let glowColor: Color
    let showRim: Bool
    let theme: IslandTheme

    var body: some View {
        Canvas { context, canvasSize in
            guard !isHidden else { return }
            let centerX = canvasSize.width * 0.5
            let surface = theme.surface

            if isIndicator {
                drawIndicator(context: &context, centerX: centerX)
                return
            }

            let w = max(surfaceSize.width, 40)
            let h = max(surfaceSize.height, 18)
            let originX = centerX - w * 0.5
            let originY: CGFloat = 0

            let glowStrength = liquid != nil ? IslandLiquid.glowAt(liquidElapsed) : 0
            let deformLiquid = surface.enableLiquidDeformation ? liquid : nil
            let outlinePath = buildNotchPath(
                originX: originX,
                originY: originY,
                width: w,
                height: h,
                liquid: deformLiquid,
                elapsed: liquidElapsed
            )

            // 1. Subtle drop shadow for depth
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: surface.shadowColor, radius: surface.shadowRadius, x: 0, y: surface.shadowYOffset))
                layer.fill(outlinePath, with: .color(surface.bodyTopColor.opacity(0.96)))
            }

            // 2. Shade + two-layer backlight behind the island (when enabled by theme)
            if surface.enableBacklightBloom && glowStrength > 0.004 {
                // Dark halo underneath so bright glow reads clearly on bright/white windows
                context.drawLayer { layer in
                    layer.opacity = glowStrength * 0.42
                    layer.addFilter(.blur(radius: 16))
                    layer.stroke(outlinePath, with: .color(.black), lineWidth: 12)
                }
                // Wide colored glow
                context.drawLayer { layer in
                    layer.opacity = glowStrength * 0.65
                    layer.addFilter(.blur(radius: 14))
                    layer.stroke(outlinePath, with: .color(glowColor), lineWidth: 7)
                }
                // Core bright rim glow
                context.drawLayer { layer in
                    layer.opacity = glowStrength * 0.92
                    layer.addFilter(.blur(radius: 4.5))
                    layer.stroke(outlinePath, with: .color(glowColor), lineWidth: 2.5)
                }
            }

            // 3. Main island body
            let bodyGradient = Gradient(colors: [
                surface.bodyTopColor,
                surface.bodyBottomColor
            ])
            context.fill(
                outlinePath,
                with: .linearGradient(
                    bodyGradient,
                    startPoint: CGPoint(x: centerX, y: 0),
                    endPoint: CGPoint(x: centerX, y: h)
                )
            )

            // 4. Open bottom/side inner rim (omitting top screen-docked edge)
            if showRim {
                let openRim = buildOpenRimPath(
                    originX: originX,
                    originY: originY,
                    width: w,
                    height: h,
                    liquid: deformLiquid,
                    elapsed: liquidElapsed
                )
                context.stroke(
                    openRim,
                    with: .color(surface.rimColor),
                    style: StrokeStyle(lineWidth: surface.rimWidth, lineCap: .round, lineJoin: .round)
                )

                // Flashing edge light along active outline (subtle 1px hairline flash in flat theme)
                if glowStrength > 0.01 {
                    context.stroke(
                        openRim,
                        with: .color(glowColor.opacity(glowStrength * surface.activeRimOpacity)),
                        style: StrokeStyle(lineWidth: surface.activeRimWidth, lineCap: .round, lineJoin: .round)
                    )
                }
            }

            // 5. Trailing micro-beads outside active ripples (liquid themes only)
            if surface.enableTrailingBeads,
               let liquid, liquid.form == .notch, liquidElapsed > 0, liquidElapsed < liquid.settled {
                let scaleX = w / max(liquid.width, 1)
                let scaleY = h / max(liquid.height, 1)
                for bead in liquid.beads(at: liquidElapsed) {
                    let bx = originX + bead.x * scaleX
                    let by = originY + bead.y * scaleY
                    let r = bead.r * min(scaleX, scaleY)
                    let rect = CGRect(x: bx - r, y: by - r, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(surface.bodyBottomColor))
                    if glowStrength > 0.05 {
                        context.stroke(Path(ellipseIn: rect), with: .color(glowColor.opacity(glowStrength * 0.6)), lineWidth: 0.8)
                    }
                }
            }
        }
    }

    private func drawIndicator(context: inout GraphicsContext, centerX: CGFloat) {
        let surface = theme.surface
        let w = max(surfaceSize.width, 84)
        let h: CGFloat = 4.5
        let cy: CGFloat = 6.5

        let breath = liquid != nil ? IslandLiquid.breathAt(liquidElapsed) : 0
        if surface.enableBacklightBloom && breath > 0.01 {
            let glowRect = CGRect(x: centerX - w * 0.5 - 4, y: cy - h, width: w + 8, height: h * 2)
            context.drawLayer { layer in
                layer.opacity = breath * 0.75
                layer.addFilter(.blur(radius: 7))
                layer.fill(Path(roundedRect: glowRect, cornerRadius: h), with: .color(glowColor))
            }
        }

        let barRect = CGRect(x: centerX - w * 0.5, y: cy - h * 0.5, width: w, height: h)
        let barColor = surface.indicatorColor.opacity(surface.indicatorBaseOpacity + breath * surface.indicatorBoostOpacity)
        context.fill(Path(roundedRect: barRect, cornerRadius: h * 0.5), with: .color(barColor))

        // Unread indicator dot at the right end (BrimDeck v1.4.1 detail)
        if unreadCount > 0 && breath <= 0.05 {
            let dotR: CGFloat = 3.0
            let dotRect = CGRect(x: centerX + w * 0.5 + 6, y: cy - dotR, width: dotR * 2, height: dotR * 2)
            context.fill(Path(ellipseIn: dotRect), with: .color(glowColor))
        }

        // Droplets & analytic metaball necks if active on line form (liquid themes only)
        if surface.enableIndicatorDroplets,
           let liquid, liquid.form == .line, liquidElapsed > 0, liquidElapsed < liquid.settled {
            let (circles, necks) = liquid.lineDrops(at: liquidElapsed)
            for neck in necks {
                var p = Path()
                p.move(to: CGPoint(x: centerX + neck.p1.x, y: cy + neck.p1.y))
                p.addCurve(
                    to: CGPoint(x: centerX + neck.p3.x, y: cy + neck.p3.y),
                    control1: CGPoint(x: centerX + neck.h1.x, y: cy + neck.h1.y),
                    control2: CGPoint(x: centerX + neck.h3.x, y: cy + neck.h3.y)
                )
                p.addLine(to: CGPoint(x: centerX + neck.p4.x, y: cy + neck.p4.y))
                p.addCurve(
                    to: CGPoint(x: centerX + neck.p2.x, y: cy + neck.p2.y),
                    control1: CGPoint(x: centerX + neck.h4.x, y: cy + neck.h4.y),
                    control2: CGPoint(x: centerX + neck.h2.x, y: cy + neck.h2.y)
                )
                p.closeSubpath()
                context.fill(p, with: .color(barColor))
            }
            for c in circles {
                let rect = CGRect(x: centerX + c.x - c.r, y: cy + c.y - c.r, width: c.r * 2, height: c.r * 2)
                context.fill(Path(ellipseIn: rect), with: .color(barColor))
            }
        }
    }

    private func buildNotchPath(
        originX: CGFloat, originY: CGFloat, width w: CGFloat, height h: CGFloat,
        liquid: IslandLiquid?, elapsed: Double
    ) -> Path {
        if let liquid, liquid.form == .notch, elapsed > 0, elapsed < liquid.settled {
            let pts = liquid.deformedOutline(at: elapsed)
            if pts.count >= 4 {
                let sx = w / max(liquid.width, 1)
                let sy = h / max(liquid.height, 1)
                var path = Path()
                path.move(to: CGPoint(x: originX + pts[0].x * sx, y: originY + pts[0].y * sy))
                for pt in pts.dropFirst() {
                    path.addLine(to: CGPoint(x: originX + pt.x * sx, y: originY + pt.y * sy))
                }
                path.closeSubpath()
                return path
            }
        }
        return staticMeniscusPath(originX: originX, originY: originY, width: w, height: h, closeTop: true)
    }

    private func buildOpenRimPath(
        originX: CGFloat, originY: CGFloat, width w: CGFloat, height h: CGFloat,
        liquid: IslandLiquid?, elapsed: Double
    ) -> Path {
        if let liquid, liquid.form == .notch, elapsed > 0, elapsed < liquid.settled {
            let pts = liquid.deformedOutline(at: elapsed)
            if pts.count >= 4 {
                let sx = w / max(liquid.width, 1)
                let sy = h / max(liquid.height, 1)
                var path = Path()
                path.move(to: CGPoint(x: originX + pts[0].x * sx, y: originY + pts[0].y * sy))
                for pt in pts.dropFirst() {
                    path.addLine(to: CGPoint(x: originX + pt.x * sx, y: originY + pt.y * sy))
                }
                return path
            }
        }
        return staticMeniscusPath(originX: originX, originY: originY, width: w, height: h, closeTop: false)
    }

    /// BrimDeck two-segment cubic Bézier shoulder outline.
    private func staticMeniscusPath(
        originX l: CGFloat, originY top: CGFloat, width w: CGFloat, height h: CGFloat, closeTop: Bool
    ) -> Path {
        let r = l + w
        let bottom = top + h
        let sh: CGFloat
        let rawBr: CGFloat
        if h > 100 {
            sh = min(22.0, w * 0.22)
            rawBr = 22.0 * theme.surface.cornerRadiusScale
        } else if h <= 32 {
            sh = min(11.0, h * 0.44, w * 0.22)
            rawBr = min(9.5, h * 0.40) * theme.surface.cornerRadiusScale
        } else {
            sh = min(15.0, w * 0.22)
            rawBr = 13.5 * theme.surface.cornerRadiusScale
        }
        let sd = sh * 7.0 / 16.0
        let wl = l + sh
        let wr = r - sh
        let br = min(rawBr, (wr - wl) * 0.5, max(4.0, h - sd))

        var p = Path()
        p.move(to: CGPoint(x: r, y: top))
        p.addCurve(
            to: CGPoint(x: r - sh * 0.82, y: top + sd * 0.18),
            control1: CGPoint(x: r - sh * 0.28, y: top),
            control2: CGPoint(x: r - sh * 0.64, y: top)
        )
        p.addCurve(
            to: CGPoint(x: wr, y: top + sd),
            control1: CGPoint(x: wr, y: top + sd * 0.36),
            control2: CGPoint(x: wr, y: top + sd * 0.72)
        )
        p.addLine(to: CGPoint(x: wr, y: bottom - br))
        p.addArc(
            center: CGPoint(x: wr - br, y: bottom - br),
            radius: br,
            startAngle: .degrees(0),
            endAngle: .degrees(90),
            clockwise: false
        )
        p.addLine(to: CGPoint(x: wl + br, y: bottom))
        p.addArc(
            center: CGPoint(x: wl + br, y: bottom - br),
            radius: br,
            startAngle: .degrees(90),
            endAngle: .degrees(180),
            clockwise: false
        )
        p.addLine(to: CGPoint(x: wl, y: top + sd))
        p.addCurve(
            to: CGPoint(x: l + sh * 0.82, y: top + sd * 0.18),
            control1: CGPoint(x: wl, y: top + sd * 0.72),
            control2: CGPoint(x: wl, y: top + sd * 0.36)
        )
        p.addCurve(
            to: CGPoint(x: l, y: top),
            control1: CGPoint(x: l + sh * 0.64, y: top),
            control2: CGPoint(x: l + sh * 0.28, y: top)
        )
        if closeTop {
            p.closeSubpath()
        }
        return p
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        switch cleaned.count {
        case 6:
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        default:
            r = 0.94; g = 0.95; b = 0.97
        }
        self.init(red: r, green: g, blue: b)
    }
}
