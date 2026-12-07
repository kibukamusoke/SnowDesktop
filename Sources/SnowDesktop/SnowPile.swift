import SpriteKit

/// Snow that accumulates along the bottom edge of the screen.
///
/// SpriteKit emitter particles can't collide with anything, so the pile is a separate
/// height map: every frame, "virtual flakes" land at random columns at a rate that
/// matches the snowfall intensity (biased downwind), and a slope-limiting pass lets
/// steep bits slump into soft drifts. It's drawn as one filled shape above the
/// falling flakes, so flakes vanish into the pile as they reach it.
final class SnowPile: SKNode {
    let maxHeight: CGFloat
    private(set) var peak: CGFloat = 0

    private let spacing: CGFloat = 6
    private var heights: [CGFloat]
    private let capProfile: [CGFloat]       // per-column cap, so full drifts roll instead of being flat
    private let shape = SKShapeNode()
    private var sinceRedraw: CGFloat = 0

    /// Average growth in points per second at intensity 1.
    private let growthRate: CGFloat = 0.18
    /// Steepest slope (rise / run) before snow slumps sideways.
    private let maxSlope: CGFloat = 0.55

    init(width: CGFloat, screenHeight: CGFloat) {
        let n = Int(ceil(width / spacing)) + 1
        heights = Array(repeating: 0, count: n)
        maxHeight = min(80, max(40, screenHeight * 0.07))

        // Smooth random undulation from a few sine waves with random phases.
        let amps: [CGFloat] = [0.12, 0.07, 0.04]
        var waves: [(freq: CGFloat, phase: CGFloat, amp: CGFloat)] = []
        for k in 0..<amps.count {
            let freq = CGFloat(k + 1) * .pi * 2 / max(width, 1) * CGFloat.random(in: 1.5...3.5)
            waves.append((freq, CGFloat.random(in: 0...(2 * .pi)), amps[k]))
        }
        var profile: [CGFloat] = []
        for i in 0..<n {
            let x = CGFloat(i) * 6
            var v: CGFloat = 0.8
            for w in waves { v += w.amp * sin(x * w.freq + w.phase) }
            profile.append(v)
        }
        capProfile = profile

        super.init()

        shape.fillColor = NSColor(white: 1, alpha: 0.96)
        shape.strokeColor = NSColor(calibratedRed: 0.80, green: 0.87, blue: 0.98, alpha: 0.9)
        shape.lineWidth = 1.5
        shape.isAntialiased = true
        shape.isHidden = true
        addChild(shape)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var isEmpty: Bool { peak < 0.3 }

    /// Start with a thin, uneven layer (used when the app launches into snowy weather).
    func seed(fraction: CGFloat) {
        for i in heights.indices {
            heights[i] = maxHeight * fraction * capProfile[i] * CGFloat.random(in: 0.7...1.1)
        }
        relax(passes: 8)
        redraw()
    }

    func clear() {
        for i in heights.indices { heights[i] = 0 }
        redraw()
    }

    /// - Parameters:
    ///   - snowing: accumulate this frame
    ///   - melt: base melt rate in points/second when not snowing
    func step(dt rawDt: TimeInterval, snowing: Bool, intensity: CGFloat, wind: CGFloat, melt: CGFloat) {
        let dt = CGFloat(min(max(rawDt, 0), 0.1))     // ignore the jump after a pause
        guard dt > 0 else { return }
        if snowing {
            deposit(dt: dt, intensity: intensity, wind: wind)
        } else if melt > 0, !isEmpty {
            for i in heights.indices where heights[i] > 0 {
                // Thicker snow melts a bit faster in absolute terms, so drifts shrink evenly.
                heights[i] = max(0, heights[i] - melt * dt * (0.5 + heights[i] / maxHeight))
            }
        } else if isEmpty {
            return
        }
        relax(passes: 2)

        sinceRedraw += dt
        if sinceRedraw >= 1.0 / 15 {
            sinceRedraw = 0
            redraw()
        }
    }

    // MARK: - Simulation

    private func deposit(dt: CGFloat, intensity: CGFloat, wind: CGFloat) {
        let n = heights.count
        let volume = growthRate * intensity * dt * CGFloat(n)
        let drops = max(1, n / 25)
        let each = volume / CGFloat(drops)
        let skew = min(1, abs(wind) / 30)              // stronger wind → more snow downwind

        for _ in 0..<drops {
            var u = CGFloat.random(in: 0...1)
            if skew > 0 {
                u = pow(u, 1 / (1 + 1.5 * skew))       // pushes toward 1 (the right edge)
                if wind < 0 { u = 1 - u }
            }
            let center = min(n - 1, Int(u * CGFloat(n)))
            for (offset, weight) in [(-1, 0.25), (0, 0.5), (1, 0.25)] as [(Int, CGFloat)] {
                let j = center + offset
                guard j >= 0, j < n else { continue }
                let cap = maxHeight * capProfile[j]
                if heights[j] < cap {
                    heights[j] = min(cap, heights[j] + each * weight)
                }
            }
        }
    }

    private func relax(passes: Int) {
        let n = heights.count
        guard n > 2 else { return }
        let limit = maxSlope * spacing
        for _ in 0..<passes {
            // Slump anything steeper than the angle of repose (volume preserving).
            for i in 0..<(n - 1) {
                let d = heights[i] - heights[i + 1]
                let excess = abs(d) - limit
                if excess > 0 {
                    let t = excess * 0.25 * (d > 0 ? 1 : -1)
                    heights[i] -= t
                    heights[i + 1] += t
                }
            }
            // Light diffusion to round off the surface.
            var smoothed = heights
            for i in 1..<(n - 1) {
                smoothed[i] += 0.08 * (heights[i - 1] + heights[i + 1] - 2 * heights[i])
            }
            heights = smoothed
        }
    }

    // MARK: - Drawing

    private func redraw() {
        peak = heights.max() ?? 0
        guard !isEmpty else {
            shape.path = nil
            shape.isHidden = true
            return
        }
        shape.isHidden = false

        let n = heights.count
        let lastX = CGFloat(n - 1) * spacing
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -4, y: -4))
        path.addLine(to: CGPoint(x: -4, y: heights[0]))
        path.addLine(to: CGPoint(x: 0, y: heights[0]))
        // Quadratic curves through the midpoints give a smooth, rounded top edge.
        for i in 1..<n {
            let prev = CGPoint(x: CGFloat(i - 1) * spacing, y: heights[i - 1])
            let cur = CGPoint(x: CGFloat(i) * spacing, y: heights[i])
            let mid = CGPoint(x: (prev.x + cur.x) / 2, y: (prev.y + cur.y) / 2)
            path.addQuadCurve(to: mid, control: prev)
        }
        path.addLine(to: CGPoint(x: lastX, y: heights[n - 1]))
        path.addLine(to: CGPoint(x: lastX + 4, y: heights[n - 1]))
        path.addLine(to: CGPoint(x: lastX + 4, y: -4))
        path.closeSubpath()
        shape.path = path
    }
}
