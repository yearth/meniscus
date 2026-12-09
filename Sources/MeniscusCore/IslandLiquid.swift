import Foundation

public enum IslandForm: String, Sendable, Codable, CaseIterable {
    case notch
    case capsule
    case line
}

public struct LiquidPoint: Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// Pure analytic viscous-liquid ripple, bead, metaball neck, and dual-flash glow model
/// ported faithfully from BrimDeck's IslandLiquid.cs.
public final class IslandLiquid: Sendable {
    public struct Circle: Sendable, Equatable {
        public let x: Double
        public let y: Double
        public let r: Double

        public init(x: Double, y: Double, r: Double) {
            self.x = x
            self.y = y
            self.r = r
        }
    }

    /// Analytic metaball neck connecting two circles pulling apart.
    public struct Neck: Sendable, Equatable {
        public let p1, h1, h3, p3: LiquidPoint
        public let p4, h4, h2, p2: LiquidPoint
    }

    /// Sampled point along the rest outline with outward unit normal and arc length s.
    public struct EdgePoint: Sendable, Equatable {
        public let x: Double
        public let y: Double
        public let nx: Double
        public let ny: Double
        public let s: Double
    }

    private struct Ripple: Sendable {
        var corner: Double
        var dir: Int
        var born: Double
        var amp: Double
        var sigma: Double
        var speed: Double
        var life: Double
        var bead: Double
        var reach: Double
    }

    private struct Drop: Sendable {
        let side: Int
        let born: Double
        let r: Double
        let take: Double
        let life: Double
        let k: Double
        let v0: Double
        let theta: Double
        let omega: Double
        let damp: Double
    }

    private struct BeadsWave: Sendable {
        let l1, l2, v1, v2, p1, p2: Double
    }

    public static let designSeed: Int = 769_243_480
    public static let designHeight: Double = 32
    public static let tail: Double = 1.0
    public static let breath: Double = 0.9
    public static let band: Double = 5.0
    public static let lineReach: Double = 12.0
    public static let glowLength: Double = 0.75

    private static let pinch: Double = 0.1
    private static let refill: Double = 0.2
    private static let relayMost: Double = 200.0

    public let form: IslandForm
    public let width: Double
    public let height: Double
    public let separation: Double
    public let liquid: Bool
    public let total: Double
    public let settled: Double
    public let outline: [EdgePoint]
    public let outlineLength: Double

    private let along: [Double]
    private let closed: Bool
    private let ripples: [Ripple]
    private let drops: [Drop]
    private let beadsWave: BeadsWave
    private let cornerLeft: Double
    private let cornerRight: Double

    public init(
        form: IslandForm,
        width: Double,
        height: Double,
        seed: Int = IslandLiquid.designSeed,
        liquid: Bool = true,
        fury: Double = 5.0,
        separation: Double = 0.6,
        angleDegrees: Double = 80.0,
        pull: Double = 3.0,
        corner: Double = 14.0,
        shoulder: Double = 16.0
    ) {
        self.form = form
        self.liquid = liquid
        let safeW = max(1.0, width.isFinite ? width : 1.0)
        let safeH = max(1.0, height.isFinite ? height : 1.0)
        self.width = safeW
        self.height = safeH
        self.separation = separation

        let cornerClamped = min(corner, safeH * 0.5)
        let angleRad = angleDegrees * Double.pi / 180.0

        var rand = Mulberry32(seed: UInt32(bitPattern: Int32(truncatingIfNeeded: seed)))
        var builtOutline: [EdgePoint] = []
        var cLeft = 0.0
        var cRight = 0.0
        var length = 0.0
        var isClosed = false
        var builtRipples: [Ripple] = []
        var builtDrops: [Drop] = []
        var wave = BeadsWave(l1: 10, l2: 15, v1: 20, v2: -14, p1: 0, p2: 0)
        var totalDuration = form == .line
            ? max(separation + Self.tail, 2.0 * Self.breath) + 0.15
            : separation + Self.tail + 0.15

        switch form {
        case .notch:
            (builtOutline, cRight, cLeft, length) = Self.buildNotchOutline(
                width: safeW, height: safeH, corner: cornerClamped, shoulder: shoulder
            )
            isClosed = false
            if liquid {
                builtRipples = Self.spawnRipples(
                    rand: &rand,
                    closed: false,
                    outlineLength: length,
                    cornerLeft: cLeft,
                    cornerRight: cRight,
                    separation: separation,
                    fury: fury
                )
                Self.relay(ripples: &builtRipples, total: &totalDuration)
            }
        case .capsule:
            (builtOutline, cRight, cLeft, length) = Self.buildCapsuleOutline(width: safeW, height: safeH)
            isClosed = true
            if liquid {
                builtRipples = Self.spawnRipples(
                    rand: &rand,
                    closed: true,
                    outlineLength: length,
                    cornerLeft: cLeft,
                    cornerRight: cRight,
                    separation: separation,
                    fury: fury
                )
                Self.relay(ripples: &builtRipples, total: &totalDuration)
            }
        case .line:
            if liquid {
                (builtDrops, wave) = Self.spawnDrops(
                    rand: &rand,
                    thick: safeH,
                    separation: separation,
                    fury: fury,
                    angleRad: angleRad,
                    pull: pull
                )
            }
        }

        var settledAt = 0.0
        for w in builtRipples {
            settledAt = max(settledAt, w.born + w.life)
        }
        for b in builtDrops {
            settledAt = max(settledAt, b.born + max(b.life, Self.pinch + 4.5 * Self.refill))
        }
        if !builtDrops.isEmpty {
            settledAt = max(settledAt, separation + 0.45)
        }
        settledAt = min(settledAt, totalDuration)

        self.outline = builtOutline
        self.along = builtOutline.map(\.s)
        self.outlineLength = length
        self.closed = isClosed
        self.cornerLeft = cLeft
        self.cornerRight = cRight
        self.ripples = builtRipples
        self.drops = builtDrops
        self.beadsWave = wave
        self.total = totalDuration
        self.settled = settledAt
    }

    public func isFinished(at t: Double) -> Bool {
        t >= total
    }

    // MARK: - Shared optical curves

    /// Two cosine-interpolated backlight flashes within 0.75 s.
    public static func glowAt(_ t: Double) -> Double {
        let keys: [(Double, Double)] = [(0, 0), (0.12, 1.0), (0.30, 0.12), (0.42, 1.0), (0.75, 0)]
        if t <= 0 || t >= keys[keys.count - 1].0 { return 0 }
        for i in 1..<keys.count {
            if t <= keys[i].0 {
                let (t0, v0) = keys[i - 1]
                let (t1, v1) = keys[i]
                return v0 + (v1 - v0) * (0.5 - 0.5 * cos(Double.pi * (t - t0) / (t1 - t0)))
            }
        }
        return 0
    }

    /// Two breaths for the indicator line.
    public static func breathAt(_ t: Double) -> Double {
        if t <= 0 || t >= 2.0 * breath { return 0 }
        let s = sin(Double.pi * t / breath)
        return s * s
    }

    /// One subtle breath for a plain notice on the indicator line.
    public static func flashAt(_ t: Double) -> Double {
        if t <= 0 || t >= breath { return 0 }
        let s = sin(Double.pi * t / breath)
        return s * s
    }

    // MARK: - Analytic metaball join

    public static func join(
        x1: Double, y1: Double, r1: Double,
        x2: Double, y2: Double, r2: Double,
        snap: Double, soft: Double
    ) -> Neck? {
        let dx = x2 - x1
        let dy = y2 - y1
        let d = sqrt(dx * dx + dy * dy)
        if r1 <= 0.5 || r2 <= 0.5 || d <= max(r1, r2) - 0.2 * min(r1, r2) || d >= r1 + r2 + snap {
            return nil
        }
        let gap = d - (r1 + r2)
        let v = soft * (gap <= 0 ? 1.0 : 1.0 - MotionCurves.smooth(gap / snap))
        if v <= 0.03 { return nil }

        let u1 = d < r1 + r2
            ? acos(min(max((r1 * r1 + d * d - r2 * r2) / (2.0 * r1 * d), -1.0), 1.0))
            : 0.0
        let u2 = d < r1 + r2
            ? acos(min(max((r2 * r2 + d * d - r1 * r1) / (2.0 * r2 * d), -1.0), 1.0))
            : 0.0

        let angle = atan2(dy, dx)
        let spread = acos(min(max((r1 - r2) / d, -1.0), 1.0))
        let a1 = angle + u1 + (spread - u1) * v
        let a2 = angle - u1 - (spread - u1) * v
        let a3 = angle + Double.pi - u2 - (Double.pi - u2 - spread) * v
        let a4 = angle - Double.pi + u2 + (Double.pi - u2 - spread) * v

        func at(_ x: Double, _ y: Double, _ r: Double, _ a: Double) -> LiquidPoint {
            LiquidPoint(x: x + r * cos(a), y: y + r * sin(a))
        }

        let p1 = at(x1, y1, r1, a1)
        let p2 = at(x1, y1, r1, a2)
        let p3 = at(x2, y2, r2, a3)
        let p4 = at(x2, y2, r2, a4)

        let p13 = hypot(p3.x - p1.x, p3.y - p1.y)
        let hs = min(v * 2.6, p13 / (r1 + r2)) * min(1.0, d * 2.0 / (r1 + r2))

        return Neck(
            p1: p1,
            h1: at(p1.x, p1.y, r1 * hs, a1 - Double.pi / 2.0),
            h3: at(p3.x, p3.y, r2 * hs, a3 + Double.pi / 2.0),
            p3: p3,
            p4: p4,
            h4: at(p4.x, p4.y, r2 * hs, a4 - Double.pi / 2.0),
            h2: at(p2.x, p2.y, r1 * hs, a2 + Double.pi / 2.0),
            p2: p2
        )
    }

    // MARK: - Outline evaluation at time t

    public func edgeOut(atS s: Double, time t: Double) -> Double {
        guard !ripples.isEmpty else { return 0 }
        var sum = 0.0
        for w in ripples {
            let a = t - w.born
            if a <= 0 || a >= w.life { continue }
            let ds = alongDelta(s, Self.ripplePlace(w, age: a))
            if abs(ds) > w.sigma * 3.5 { continue }
            sum += w.amp * Self.rippleEnvelope(w, age: a) * exp(-ds * ds / (2.0 * w.sigma * w.sigma))
        }
        let fromTop = closed ? 6.0 : min(s, outlineLength - s)
        return Self.band * tanh(sum / Self.band) * MotionCurves.smooth(fromTop / 6.0)
    }

    /// Evaluates outward normal displacement for every sampled outline point at time t.
    public func edgeOuts(at t: Double) -> [Double] {
        let count = outline.count
        var result = Array(repeating: 0.0, count: count)
        guard !ripples.isEmpty, count > 0 else { return result }

        func addRange(_ from: Double, _ to: Double, place: Double, reach: Double, height: Double, spread: Double) {
            var low = 0
            var high = count
            while low < high {
                let mid = (low + high) >> 1
                if along[mid] < from { low = mid + 1 } else { high = mid }
            }
            var i = low
            while i < count && along[i] <= to {
                let ds = alongDelta(along[i], place)
                if abs(ds) <= reach {
                    result[i] += height * exp(-ds * ds / spread)
                }
                i += 1
            }
        }

        for w in ripples {
            let a = t - w.born
            if a <= 0 || a >= w.life { continue }
            let place = Self.ripplePlace(w, age: a)
            let reach = w.sigma * 3.5
            let h = w.amp * Self.rippleEnvelope(w, age: a)
            let spread = 2.0 * w.sigma * w.sigma

            if !closed {
                addRange(place - reach, place + reach, place: place, reach: reach, height: h, spread: spread)
                continue
            }
            let length = outlineLength
            let at = ((place.truncatingRemainder(dividingBy: length)) + length).truncatingRemainder(dividingBy: length)
            if 2.0 * reach >= length {
                addRange(0, length, place: place, reach: reach, height: h, spread: spread)
            } else if at - reach < 0 {
                addRange(at - reach + length, length, place: place, reach: reach, height: h, spread: spread)
                addRange(0, at + reach, place: place, reach: reach, height: h, spread: spread)
            } else if at + reach > length {
                addRange(at - reach, length, place: place, reach: reach, height: h, spread: spread)
                addRange(0, at + reach - length, place: place, reach: reach, height: h, spread: spread)
            } else {
                addRange(at - reach, at + reach, place: place, reach: reach, height: h, spread: spread)
            }
        }

        for i in 0..<count where result[i] != 0 {
            let s = along[i]
            let fromTop = closed ? 6.0 : min(s, outlineLength - s)
            result[i] = Self.band * tanh(result[i] / Self.band) * MotionCurves.smooth(fromTop / 6.0)
        }
        return result
    }

    /// Returns deformed outline points at time t.
    public func deformedOutline(at t: Double) -> [LiquidPoint] {
        guard !outline.isEmpty else { return [] }
        if !liquid || t <= 0 || t >= settled {
            return outline.map { LiquidPoint(x: $0.x, y: $0.y) }
        }
        let outs = edgeOuts(at: t)
        return zip(outline, outs).map { pt, out in
            LiquidPoint(x: pt.x + pt.nx * out, y: pt.y + pt.ny * out)
        }
    }

    /// Trailing micro-beads floating just outside active bulges.
    public func beads(at t: Double) -> [Circle] {
        guard !outline.isEmpty, liquid else { return [] }
        var circles: [Circle] = []
        for w in ripples {
            guard w.bead > 0 else { continue }
            let a = t - w.born
            if a <= 0.06 || a >= w.life { continue }
            var s = Self.ripplePlace(w, age: a) - Double(w.dir) * w.sigma * 1.7
            if closed {
                s = ((s.truncatingRemainder(dividingBy: outlineLength)) + outlineLength)
                    .truncatingRemainder(dividingBy: outlineLength)
            } else if s < 0 || s > outlineLength {
                continue
            }
            let rb = w.bead * Self.rippleEnvelope(w, age: a)
            if rb < 0.4 { continue }
            let idx = min(max(Int((s / outlineLength * Double(outline.count - 1)).rounded()), 0), outline.count - 1)
            let p = outline[idx]
            let off = min(Self.band - rb, edgeOut(atS: s, time: t) + rb + 0.7)
            circles.append(Circle(x: p.x + p.nx * off, y: p.y + p.ny * off, r: rb))
        }
        return circles
    }

    // MARK: - Indicator line beading & droplets

    public func lineEnd(at t: Double, side: Int) -> Double {
        var end = width * 0.5
        for b in drops where b.side == side {
            let a = t - b.born
            if a > 0 {
                end -= b.take * (a < Self.pinch ? MotionCurves.smooth(a / Self.pinch) : exp(-(a - Self.pinch) / Self.refill))
            }
        }
        return max(width * 0.5 - height * 2.0, end)
    }

    public func lineHalf(x: Double, at t: Double) -> Double {
        let h0 = height * 0.5
        let amp = liquid ? 0.5 * MotionCurves.smooth(t / 0.12) * (1.0 - MotionCurves.smooth((t - separation) / 0.45)) : 0
        if amp <= 0 { return h0 }
        let b = beadsWave
        let wave = 0.6 * cos(2.0 * Double.pi * (x - b.v1 * t) / b.l1 + b.p1)
            + 0.4 * cos(2.0 * Double.pi * (x - b.v2 * t) / b.l2 + b.p2)
        return h0 * max(0.45, 1.0 + amp * wave)
    }

    public func lineDrops(at t: Double) -> (circles: [Circle], necks: [Neck]) {
        guard liquid else { return ([], []) }
        var circles: [Circle] = []
        var necks: [Neck] = []
        let h0 = height * 0.5

        for side in [-1, 1] {
            let capX = side < 0 ? -lineEnd(at: t, side: -1) + h0 : lineEnd(at: t, side: 1) - h0
            let capH = lineHalf(x: capX, at: t)
            for b in drops where b.side == side {
                let a = t - b.born
                if a < 0 || a > b.life { continue }
                let p = a / b.life
                let from = Double(side) * (width * 0.5 - h0)
                let x = from + Double(side) * ((h0 - b.r) + b.v0 * (1.0 - exp(-b.k * a)) / b.k)
                var y = exp(-b.damp * a) * (b.v0 * sin(b.theta) * 0.5 / b.omega) * sin(b.omega * a)
                let r = b.r * (p > 0.7 ? 1.0 - MotionCurves.smooth((p - 0.7) / 0.3) : 1.0)
                if r <= 0.25 { continue }
                y = min(max(y, -height), height)
                circles.append(Circle(x: x, y: y, r: r))
                if p < 0.6, let neck = Self.join(x1: capX, y1: 0, r1: capH, x2: x, y2: y, r2: r, snap: r * 0.9, soft: 0.65) {
                    necks.append(neck)
                }
            }
        }
        return (circles, necks)
    }

    // MARK: - Internal geometry & spawning

    private func alongDelta(_ a: Double, _ b: Double) -> Double {
        var d = a - b
        if !closed || outlineLength <= 0 { return d }
        d = d.truncatingRemainder(dividingBy: outlineLength)
        if d > outlineLength * 0.5 { d -= outlineLength }
        else if d < -outlineLength * 0.5 { d += outlineLength }
        return d
    }

    private static func rippleEnvelope(_ w: Ripple, age a: Double) -> Double {
        MotionCurves.smooth(a / 0.08) * (1.0 - MotionCurves.smooth((a - w.life * 0.6) / (w.life * 0.4)))
    }

    private static func ripplePlace(_ w: Ripple, age a: Double) -> Double {
        w.corner + Double(w.dir) * w.speed * (1.0 - exp(-0.6 * a)) / 0.6
    }

    /// BrimDeck's two-segment cubic shoulder notch outline sampled every 1.5 pt.
    private static func buildNotchOutline(
        width: Double, height: Double, corner br: Double, shoulder sh: Double
    ) -> ([EdgePoint], Double, Double, Double) {
        let step = 1.5
        let top = 0.0
        let bottom = height
        let l = 0.0
        let r = width
        let clampedSh = min(sh, width * 0.25)
        let sd = clampedSh * 7.0 / 16.0
        let wl = l + clampedSh
        let wr = r - clampedSh
        let clampedBr = min(br, max(2.0, (wr - wl) * 0.5), max(2.0, height - sd))

        var pts: [EdgePoint] = []
        var s = 0.0

        func push(_ x: Double, _ y: Double, _ nx: Double, _ ny: Double) {
            if let last = pts.last {
                s += hypot(x - last.x, y - last.y)
            }
            pts.append(EdgePoint(x: x, y: y, nx: nx, ny: ny, s: s))
        }

        func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ nx: Double, _ ny: Double) {
            let n = max(1, Int(ceil(hypot(x2 - x1, y2 - y1) / step)))
            let start = pts.isEmpty ? 0 : 1
            for i in start...n {
                let f = Double(i) / Double(n)
                push(x1 + (x2 - x1) * f, y1 + (y2 - y1) * f, nx, ny)
            }
        }

        func arc(_ cx: Double, _ cy: Double, _ a1: Double, _ a2: Double) -> Double {
            let s0 = s
            let n = max(1, Int(ceil(clampedBr * abs(a2 - a1) / step)))
            for i in 1...n {
                let a = a1 + (a2 - a1) * Double(i) / Double(n)
                push(cx + clampedBr * cos(a), cy + clampedBr * sin(a), cos(a), sin(a))
            }
            return (s0 + s) * 0.5
        }

        func cubic(_ p0: (Double, Double), _ p1: (Double, Double), _ p2: (Double, Double), _ p3: (Double, Double)) {
            let n = 12
            let start = pts.isEmpty ? 0 : 1
            for i in start...n {
                let t = Double(i) / Double(n)
                let u = 1.0 - t
                let x = u * u * u * p0.0 + 3 * u * u * t * p1.0 + 3 * u * t * t * p2.0 + t * t * t * p3.0
                let y = u * u * u * p0.1 + 3 * u * u * t * p1.1 + 3 * u * t * t * p2.1 + t * t * t * p3.1
                let tx = 3 * u * u * (p1.0 - p0.0) + 6 * u * t * (p2.0 - p1.0) + 3 * t * t * (p3.0 - p2.0)
                let ty = 3 * u * u * (p1.1 - p0.1) + 6 * u * t * (p2.1 - p1.1) + 3 * t * t * (p3.1 - p2.1)
                let len = max(1e-9, hypot(tx, ty))
                push(x, y, ty / len, -tx / len)
            }
        }

        cubic((r, top), (r - clampedSh * 0.28, top), (r - clampedSh * 0.64, top), (r - clampedSh * 0.82, top + sd * 0.18))
        cubic((r - clampedSh * 0.82, top + sd * 0.18), (wr, top + sd * 0.36), (wr, top + sd * 0.72), (wr, top + sd))
        line(wr, top + sd, wr, bottom - clampedBr, 1, 0)
        let cornerRight = arc(wr - clampedBr, bottom - clampedBr, 0, Double.pi * 0.5)
        line(wr - clampedBr, bottom, wl + clampedBr, bottom, 0, 1)
        let cornerLeft = arc(wl + clampedBr, bottom - clampedBr, Double.pi * 0.5, Double.pi)
        line(wl, bottom - clampedBr, wl, top + sd, -1, 0)
        cubic((wl, top + sd), (wl, top + sd * 0.72), (wl, top + sd * 0.36), (l + clampedSh * 0.82, top + sd * 0.18))
        cubic((l + clampedSh * 0.82, top + sd * 0.18), (l + clampedSh * 0.64, top), (l + clampedSh * 0.28, top), (l, top))

        return (pts, cornerRight, cornerLeft, s)
    }

    private static func buildCapsuleOutline(width: Double, height: Double) -> ([EdgePoint], Double, Double, Double) {
        let step = 1.5
        let r = height * 0.5
        let right = max(width * 0.5, width - r)
        let left = min(width * 0.5, r)
        var pts: [EdgePoint] = []
        var s = 0.0

        func push(_ x: Double, _ y: Double, _ nx: Double, _ ny: Double) {
            if let last = pts.last { s += hypot(x - last.x, y - last.y) }
            pts.append(EdgePoint(x: x, y: y, nx: nx, ny: ny, s: s))
        }

        func line(_ x1: Double, _ y: Double, _ x2: Double, _ ny: Double) {
            let n = max(1, Int(ceil(abs(x2 - x1) / step)))
            let start = pts.isEmpty ? 0 : 1
            for i in start...n {
                push(x1 + (x2 - x1) * Double(i) / Double(n), y, 0, ny)
            }
        }

        func arc(_ cx: Double, _ a1: Double, _ a2: Double) -> Double {
            let s0 = s
            let n = max(1, Int(ceil(r * abs(a2 - a1) / step)))
            for i in 1...n {
                let a = a1 + (a2 - a1) * Double(i) / Double(n)
                push(cx + r * cos(a), r + r * sin(a), cos(a), sin(a))
            }
            return (s0 + s) * 0.5
        }

        line(width * 0.5, 0, right, -1)
        let cornerRight = arc(right, -Double.pi * 0.5, Double.pi * 0.5)
        line(right, height, left, 1)
        let cornerLeft = arc(left, Double.pi * 0.5, Double.pi * 1.5)
        line(left, 0, width * 0.5, -1)
        return (pts, cornerRight, cornerLeft, s)
    }

    private static func spawnRipples(
        rand: inout Mulberry32,
        closed: Bool,
        outlineLength: Double,
        cornerLeft: Double,
        cornerRight: Double,
        separation: Double,
        fury: Double
    ) -> [Ripple] {
        var result: [Ripple] = []
        let span = closed ? outlineLength * 0.5 : cornerLeft - cornerRight
        let swell = MotionCurves.smooth((span - 2.0 * relayMost) / relayMost)
        let half = span * 0.5
        let reach = min(half, relayMost) * (1.0 - swell)

        func addMirrored(_ w: Ripple) {
            result.append(w)
            var mirror = w
            mirror.corner = outlineLength - w.corner
            mirror.dir = -w.dir
            result.append(mirror)
        }

        let inward = -1
        addMirrored(Ripple(corner: cornerLeft, dir: 0, born: 0.02, amp: band * 0.85, sigma: 9, speed: 0, life: 0.45, bead: 0, reach: 0))

        var s = 0.06 + rand.next() * 0.04
        while s < separation {
            let n = rand.next() < 0.2 + fury * 0.06 ? 2 : 1
            for i in 0..<n {
                let dir = rand.next() < 0.68 ? inward : -inward
                let born = s + Double(i) * (0.02 + rand.next() * 0.05)
                let amp = 1.6 + rand.next() * 2.8
                let sigma = 4.5 + rand.next() * 5.0
                let speed = 220.0 + rand.next() * 200.0
                let life = 0.6 + rand.next() * 0.45
                let bead = rand.next() < 0.4 ? 1.3 + rand.next() * 1.1 : 0.0
                let rReach = (closed || dir == inward) ? reach : 0.0
                addMirrored(Ripple(corner: cornerLeft, dir: dir, born: born, amp: amp, sigma: sigma, speed: speed, life: life, bead: bead, reach: rReach))
                if closed {
                    addMirrored(Ripple(corner: cornerLeft, dir: -dir, born: born, amp: amp, sigma: sigma, speed: speed, life: life, bead: bead, reach: reach))
                }
            }
            let p = s / separation
            s += 0.03 + rand.exp(mean: max(0.005, 0.2 - fury * 0.03) * (p < 0.8 ? 1.0 : 1.0 + 4.0 * (p - 0.8)))
        }

        if swell > 0 {
            for i in 0..<3 {
                let born = 0.05 + Double(i) * 0.19 + rand.next() * 0.04
                let life = 1.1 + rand.next() * 0.1
                let sigma = min(max(half * 0.05, 9.0), 120.0)
                let speed = half * 0.6 / (1.0 - exp(-0.6 * 0.6 * life))
                let amp = (3.4 - Double(i) * 0.6) * swell
                addMirrored(Ripple(corner: cornerLeft, dir: inward, born: born, amp: amp, sigma: sigma, speed: speed, life: life, bead: 0, reach: 0))
                if closed {
                    addMirrored(Ripple(corner: cornerLeft, dir: -inward, born: born, amp: amp, sigma: sigma, speed: speed, life: life, bead: 0, reach: 0))
                }
            }
        }
        return result
    }

    private static func relay(ripples: inout [Ripple], total: inout Double) {
        let hand = 0.75
        let rise = 0.08
        let weaker = 0.8
        let initialCount = ripples.count
        for i in 0..<initialCount {
            var w = ripples[i]
            guard w.dir != 0, w.reach > 0 else { continue }
            var left = w.reach
            for _ in 0..<12 {
                let a = hand * w.life
                let run = w.speed * (1.0 - exp(-0.6 * a)) / 0.6
                left -= run
                if left <= 0 { break }
                w.corner += Double(w.dir) * run
                w.born += a - rise
                w.amp *= weaker
                w.bead = 0
                ripples.append(w)
            }
        }
        for w in ripples {
            total = max(total, w.born + w.life + 0.15)
        }
    }

    private static func spawnDrops(
        rand: inout Mulberry32,
        thick: Double,
        separation: Double,
        fury: Double,
        angleRad: Double,
        pull: Double
    ) -> ([Drop], BeadsWave) {
        var result: [Drop] = []
        for side in [-1, 1] {
            var s = 0.08 + rand.next() * 0.06
            while s < separation {
                let r = thick * 0.5 * (0.55 + rand.next() * 0.45)
                let k = 9.0 + rand.next() * 4.0
                let life = 0.5 + rand.next() * 0.4
                let v0 = k * (r * 2.6 + rand.next() * max(0.1, lineReach - r * 2.6))
                let theta = (rand.next() * 2.0 - 1.0) * angleRad
                let omega = 10.0 + rand.next() * 6.0
                result.append(Drop(
                    side: side, born: s, r: r, take: r * 1.3, life: life,
                    k: k, v0: v0, theta: theta, omega: omega, damp: 1.5 + pull * 0.9
                ))
                s += 0.06 + rand.exp(mean: max(0.005, 0.22 - fury * 0.03))
            }
        }
        result.sort { $0.born < $1.born }
        let wave = BeadsWave(
            l1: 9.0 + rand.next() * 3.0,
            l2: 14.0 + rand.next() * 4.0,
            v1: 18.0 + rand.next() * 10.0,
            v2: -(10.0 + rand.next() * 8.0),
            p1: rand.next() * 6.28,
            p2: rand.next() * 6.28
        )
        return (result, wave)
    }
}

private struct Mulberry32 {
    private var state: UInt32

    init(seed: UInt32) {
        self.state = seed
    }

    mutating func next() -> Double {
        state = state &+ 0x6D2B79F5
        var x = (state ^ (state >> 15)) &* (1 | state)
        x = (x &+ ((x ^ (x >> 7)) &* (61 | x))) ^ x
        return Double(x ^ (x >> 14)) / 4_294_967_296.0
    }

    mutating func exp(mean: Double) -> Double {
        let u = min(next(), 0.999999999)
        return -Foundation.log(1.0 - u) * mean
    }
}
