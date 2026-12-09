import Foundation

/// BrimDeck-inspired unified motion curves and timing rules.
public enum MotionCurves {
    public static let bounceDamping: Double = 0.91
    public static let bounceDecay: Double = 6.2
    public static var bounceOmega: Double {
        bounceDecay / bounceDamping * sqrt(1.0 - bounceDamping * bounceDamping)
    }

    private static let bounceEnd: Double = bouncePath(1.0)

    private static func bouncePath(_ x: Double) -> Double {
        1.0 - exp(-bounceDecay * x) * cos(bounceOmega * x)
    }

    /// Opening spring curve: rapid attack, ~0.32% micro-overshoot, normalized to end cleanly at 1.0.
    public static func bounce(_ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        return bouncePath(x) / bounceEnd
    }

    /// Peak overshoot fraction above 1.0 (approx 0.0032).
    public static var bounceOvershoot: Double {
        let peakX = (Double.pi - atan(bounceDecay / bounceOmega)) / bounceOmega
        return bounce(peakX) - 1.0
    }

    /// Cubic Hermite follow curve: 1.5x - 0.5x^3 (never overshoots).
    public static func follow(_ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        return 1.5 * x - 0.5 * x * x * x
    }

    /// Smoothstep easing.
    public static func smooth(_ p: Double) -> Double {
        let clamped = min(max(p, 0), 1)
        return clamped * clamped * (3.0 - 2.0 * clamped)
    }

    /// CSS cubic-bezier(x1, y1, x2, y2).
    public static func bezier(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, at x: Double) -> Double {
        let target = min(max(x, 0), 1)
        var t = target
        for _ in 0..<8 {
            let slope = bezierSlope(t, x1, x2)
            if abs(slope) < 1e-6 { break }
            t = min(max(t - (bezierSample(t, x1, x2) - target) / slope, 0), 1)
        }
        if abs(bezierSample(t, x1, x2) - target) > 1e-5 {
            var low = 0.0
            var high = 1.0
            for _ in 0..<30 {
                t = (low + high) * 0.5
                if bezierSample(t, x1, x2) < target { low = t } else { high = t }
            }
        }
        return bezierSample(t, y1, y2)
    }

    /// Drawer closing curve: cubic-bezier(0.32, 0.72, 0, 1).
    public static func drawer(_ x: Double) -> Double {
        bezier(0.32, 0.72, 0.0, 1.0, at: x)
    }

    /// Standard soft landing: cubic-bezier(0.22, 0.8, 0.28, 1).
    public static func softOut(_ x: Double) -> Double {
        bezier(0.22, 0.8, 0.28, 1.0, at: x)
    }

    private static func bezierSample(_ t: Double, _ a1: Double, _ a2: Double) -> Double {
        ((1.0 - 3.0 * a2 + 3.0 * a1) * t + (3.0 * a2 - 6.0 * a1)) * t * t + 3.0 * a1 * t
    }

    private static func bezierSlope(_ t: Double, _ a1: Double, _ a2: Double) -> Double {
        3.0 * (1.0 - 3.0 * a2 + 3.0 * a1) * t * t + 2.0 * (3.0 * a2 - 6.0 * a1) * t + 3.0 * a1
    }
}

/// BrimDeck panel timing & mid-flight turnback math.
public enum PanelMotion {
    public static let openDuration: Double = 0.36
    public static let closeFactor: Double = 0.75
    public static let keyFactor: Double = 0.60
    public static let closeSurfaceDelay: Double = 0.12
    public static let redirectMin: Double = 0.40
    public static let hoverIn: Double = 0.16
    public static let hoverOut: Double = 0.16 * 0.7

    public static func duration(base: Double = openDuration, closing: Bool, keyboard: Bool = false) -> Double {
        guard base > 0 else { return 0 }
        let factor = keyboard ? keyFactor : (closing ? closeFactor : 1.0)
        return base * factor
    }

    public static func closeSurfaceStart(turned: Bool) -> Double {
        turned ? 0 : closeSurfaceDelay
    }

    public static func remainingShare(_ pairs: [(now: Double, left: Double, target: Double)]) -> Double {
        var share = -1.0
        for item in pairs {
            let whole = abs(item.left - item.target)
            guard whole.isFinite, item.now.isFinite, whole >= 1 else { continue }
            share = max(share, abs(item.now - item.target) / whole)
        }
        return share < 0 ? 1.0 : min(max(share, redirectMin), 1.0)
    }
}

/// Tracks an in-progress open/close move so mid-flight reversals scale cleanly without pausing.
public struct MoveTurn: Sendable {
    private var endsAt: Double = 0
    private var opening: Bool = false
    private var targetWidth: Double = .nan
    private var targetHeight: Double = .nan

    public init() {}

    public mutating func started(now: Double, duration: Double, opening: Bool, width: Double, height: Double) {
        endsAt = duration > 0 ? now + duration : 0
        self.opening = opening
        targetWidth = width
        targetHeight = height
    }

    public func turns(now: Double, opening: Bool) -> Bool {
        now < endsAt && opening != self.opening
    }

    public func share(now: Double, opening: Bool, width: Double, height: Double, toWidth: Double, toHeight: Double) -> Double {
        guard turns(now: now, opening: opening) else { return 1.0 }
        return PanelMotion.remainingShare([
            (now: width, left: targetWidth, target: toWidth),
            (now: height, left: targetHeight, target: toHeight)
        ])
    }
}
