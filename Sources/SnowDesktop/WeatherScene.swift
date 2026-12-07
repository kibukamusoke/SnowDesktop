import SpriteKit

struct SceneParams: Equatable {
    var effect: WeatherEffect
    /// ~0.2 (barely) ... 1 (moderate) ... 3+ (very heavy). Live data × user slider.
    var intensity: CGFloat
    /// km/h, positive = blowing toward screen right.
    var wind: CGFloat
    /// °C at the location, if known. Decides how fast piled-up snow melts.
    var temperature: CGFloat? = nil
}

/// One transparent SpriteKit scene per display. Effects live in a container node;
/// switching effects stops the old emitters (existing particles finish falling)
/// and ramps the new ones in, so changes blend naturally.
final class WeatherScene: SKScene {
    private var current: SKNode?
    private var currentParams: SceneParams?
    private let pile: SnowPile
    private var lastUpdate: TimeInterval?
    private var wasIdle = true

    /// Whether snow accumulates at the bottom of the screen.
    var pileEnabled = true {
        didSet { if !pileEnabled { pile.clear() } }
    }
    /// Called when the scene goes from showing something to showing nothing (or back).
    var onIdleChange: (() -> Void)?

    override init(size: CGSize) {
        pile = SnowPile(width: size.width, screenHeight: size.height)
        super.init(size: size)
        backgroundColor = .clear
        scaleMode = .resizeFill
        pile.zPosition = 5          // above falling flakes, so they disappear into it
        addChild(pile)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// True when nothing is on screen, so the view can be paused to save power.
    var isIdle: Bool {
        pile.isEmpty && children.allSatisfy { $0 === pile || $0.children.isEmpty }
    }

    func clearPile() { pile.clear() }

    func apply(_ p: SceneParams) {
        let previous = currentParams
        currentParams = p
        if let c = previous, c.effect == p.effect,
           abs(c.intensity - p.intensity) < 0.05, abs(c.wind - p.wind) < 2 {
            return
        }
        let isFirst = previous == nil
        let sameEffect = previous?.effect == p.effect

        if let old = current { retire(old) }

        let layer = EffectFactory.make(p, size: size)
        if isFirst {
            prewarm(layer)          // screen is already full of snow/rain at launch
            if p.effect == .snow && pileEnabled { pile.seed(fraction: 0.15) }
        } else if !sameEffect {
            rampIn(layer)           // new weather builds up gradually
        }
        addChild(layer)
        current = layer
        wasIdle = false
    }

    /// Set once the scene has run at least one frame.
    private(set) var hasRendered = false

    override func update(_ currentTime: TimeInterval) {
        hasRendered = true
        let dt = lastUpdate.map { currentTime - $0 } ?? 0
        lastUpdate = currentTime

        if let p = currentParams {
            let snowing = pileEnabled && p.effect == .snow
            pile.step(dt: dt, snowing: snowing, intensity: p.intensity,
                      wind: p.wind, melt: snowing ? 0 : meltRate(p))
        }

        let idle = isIdle
        if idle != wasIdle {
            wasIdle = idle
            onIdleChange?()
        }
    }

    /// Points per second. Rain washes snow away fast; below freezing it barely shrinks.
    private func meltRate(_ p: SceneParams) -> CGFloat {
        switch p.effect {
        case .rain, .thunderstorm: return 1.5
        case .drizzle: return 0.8
        default:
            guard let t = p.temperature else { return 0.25 }
            if t <= 0 { return 0.02 }
            return min(1.0, 0.1 + t * 0.03)
        }
    }

    private func prewarm(_ layer: SKNode) {
        for case let e as SKEmitterNode in layer.children {
            e.advanceSimulationTime(TimeInterval(e.particleLifetime))
        }
    }

    private func rampIn(_ layer: SKNode, duration: TimeInterval = 4) {
        let emitters = layer.children.compactMap { $0 as? SKEmitterNode }
        let base = emitters.map { $0.particleBirthRate }
        emitters.forEach { $0.particleBirthRate = 0 }
        layer.run(.customAction(withDuration: duration) { _, elapsed in
            let f = min(1, elapsed / CGFloat(duration))
            for (e, b) in zip(emitters, base) { e.particleBirthRate = b * f }
        })
    }

    private func retire(_ layer: SKNode) {
        layer.removeAllActions()
        var maxLife: CGFloat = 0.5
        for child in layer.children {
            if let e = child as? SKEmitterNode {
                e.particleBirthRate = 0
                maxLife = max(maxLife, e.particleLifetime + e.particleLifetimeRange / 2)
            } else {
                child.removeAllActions()
                child.run(.fadeOut(withDuration: 0.5))
            }
        }
        layer.run(.sequence([.wait(forDuration: TimeInterval(maxLife) + 0.5), .removeFromParent()]))
    }
}

// MARK: - Effect builders

private enum EffectFactory {
    static func make(_ p: SceneParams, size: CGSize) -> SKNode {
        let node = SKNode()
        guard size.width > 0, size.height > 0 else { return node }
        // Keep density consistent across screen sizes (tuned on a 1440pt-wide display).
        let density = max(0.5, size.width / 1440)

        switch p.effect {
        case .clear, .cloudy:
            break
        case .snow:
            for depth in snowDepths { node.addChild(snow(depth, p, size, density)) }
        case .drizzle:
            rain(into: node, p, size, density, drizzle: true)
        case .rain:
            rain(into: node, p, size, density, drizzle: false)
        case .thunderstorm:
            rain(into: node, p, size, density, drizzle: false, boost: 1.4)
            node.addChild(lightning(size: size))
        case .fog:
            node.addChild(fog(p, size, density))
        }
        return node
    }

    // MARK: Snow — three depth layers for parallax

    struct Depth {
        let scale: CGFloat, speed: CGFloat, alpha: CGFloat, rate: CGFloat
        let sway: CGFloat, swayPeriod: TimeInterval, z: CGFloat
    }

    static let snowDepths: [Depth] = [
        Depth(scale: 0.12, speed: 38, alpha: 0.55, rate: 22, sway: 8, swayPeriod: 1.7, z: 0),   // far
        Depth(scale: 0.22, speed: 65, alpha: 0.80, rate: 12, sway: 14, swayPeriod: 2.1, z: 1),  // mid
        Depth(scale: 0.38, speed: 105, alpha: 0.92, rate: 4, sway: 22, swayPeriod: 2.6, z: 2),  // near
    ]

    static func snow(_ k: Depth, _ p: SceneParams, _ size: CGSize, _ density: CGFloat) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = Textures.flake

        let fall = k.speed
        let windPx = clamp(p.wind * 1.4 * (k.speed / 65), -2 * fall, 2 * fall)
        let life = (size.height + 80) / (fall * 0.7)      // slowest flakes still reach the bottom
        let drift = windPx * life
        let spawnWidth = size.width + abs(drift) + 200

        e.position = CGPoint(x: size.width / 2 - drift / 2, y: size.height + 30)
        e.particlePositionRange = CGVector(dx: spawnWidth, dy: 0)
        e.emissionAngle = atan2(-fall, windPx)
        e.emissionAngleRange = 0.25
        e.particleSpeed = hypot(fall, windPx)
        e.particleSpeedRange = e.particleSpeed * 0.6
        e.particleLifetime = life
        e.particleBirthRate = k.rate * p.intensity * density * (spawnWidth / size.width)

        e.particleScale = k.scale
        e.particleScaleRange = k.scale * 0.5
        e.particleAlpha = k.alpha
        e.particleAlphaRange = 0.2
        e.particleColor = .white
        e.particleColorBlendFactor = 1
        e.particleBlendMode = .alpha
        e.zPosition = k.z

        // Side-to-side flutter. Each particle starts the action at birth, so they're out of phase.
        let sway = SKAction.moveBy(x: k.sway, y: 0, duration: k.swayPeriod)
        sway.timingMode = .easeInEaseOut
        e.particleAction = .repeatForever(.sequence([sway, sway.reversed()]))
        return e
    }

    // MARK: Rain / drizzle

    static func rain(into node: SKNode, _ p: SceneParams, _ size: CGSize, _ density: CGFloat,
                     drizzle: Bool, boost: CGFloat = 1) {
        let tint = NSColor(calibratedRed: 0.78, green: 0.85, blue: 0.97, alpha: 1)
        typealias Layer = (speed: CGFloat, scale: CGFloat, alpha: CGFloat, rate: CGFloat, z: CGFloat)
        let layers: [Layer] = drizzle
            ? [(520, 0.35, 0.16, 70, 0), (700, 0.50, 0.24, 30, 1)]
            : [(950, 0.60, 0.22, 140, 0), (1450, 0.95, 0.38, 55, 1)]

        for l in layers {
            let windPx = p.wind * 9 * (l.speed / 1000)
            let tilt = clamp(atan2(windPx, l.speed), -0.5, 0.5)   // radians from vertical
            let travel = size.height + 120
            let drift = tan(tilt) * travel
            let spawnWidth = size.width + abs(drift) + 100

            let e = SKEmitterNode()
            e.particleTexture = Textures.streak
            e.position = CGPoint(x: size.width / 2 - drift / 2, y: size.height + 60)
            e.particlePositionRange = CGVector(dx: spawnWidth, dy: 0)
            e.emissionAngle = -.pi / 2 + tilt
            e.emissionAngleRange = 0.02
            e.particleSpeed = l.speed
            e.particleSpeedRange = l.speed * 0.2
            e.particleLifetime = travel / (l.speed * cos(tilt) * 0.9)
            e.particleBirthRate = l.rate * p.intensity * boost * density * (spawnWidth / size.width)
            e.particleRotation = tilt           // align streak with direction of travel
            e.particleScale = l.scale
            e.particleScaleRange = l.scale * 0.3
            e.particleAlpha = l.alpha
            e.particleAlphaRange = 0.1
            e.particleColor = tint
            e.particleColorBlendFactor = 1
            e.particleBlendMode = .alpha
            e.zPosition = l.z
            node.addChild(e)
        }

        guard !drizzle else { return }
        // Splashes along the bottom edge of the screen.
        let s = SKEmitterNode()
        s.particleTexture = Textures.droplet
        s.position = CGPoint(x: size.width / 2, y: 2)
        s.particlePositionRange = CGVector(dx: size.width, dy: 0)
        s.particleBirthRate = 40 * p.intensity * boost * density
        s.particleLifetime = 0.35
        s.particleLifetimeRange = 0.15
        s.emissionAngle = .pi / 2
        s.emissionAngleRange = 1.4
        s.particleSpeed = 90
        s.particleSpeedRange = 60
        s.yAcceleration = -900
        s.particleScale = 0.3
        s.particleScaleRange = 0.15
        s.particleAlpha = 0.5
        s.particleAlphaSpeed = -1.4
        s.particleColor = tint
        s.particleColorBlendFactor = 1
        s.zPosition = 3
        node.addChild(s)
    }

    // MARK: Lightning

    static func lightning(size: CGSize) -> SKNode {
        let flash = SKSpriteNode(color: .white, size: size)
        flash.position = CGPoint(x: size.width / 2, y: size.height / 2)
        flash.alpha = 0
        flash.zPosition = 10
        let strike = SKAction.sequence([
            .fadeAlpha(to: 0.28, duration: 0.04),
            .fadeAlpha(to: 0, duration: 0.12),
            .wait(forDuration: 0.07),
            .fadeAlpha(to: 0.18, duration: 0.03),
            .fadeAlpha(to: 0, duration: 0.5),
        ])
        flash.run(.repeatForever(.sequence([.wait(forDuration: 12, withRange: 16), strike])))
        return flash
    }

    // MARK: Fog

    static func fog(_ p: SceneParams, _ size: CGSize, _ density: CGFloat) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = Textures.puff
        // Low-lying banks: denser near the bottom, thinning out toward the top of the screen.
        e.position = CGPoint(x: size.width / 2, y: size.height * 0.3)
        e.particlePositionRange = CGVector(dx: size.width * 1.3, dy: size.height * 0.7)
        e.emissionAngle = p.wind >= 0 ? 0 : .pi
        e.emissionAngleRange = 0.4
        e.particleSpeed = 6 + abs(p.wind) * 0.6
        e.particleSpeedRange = 4
        e.particleLifetime = 40
        e.particleLifetimeRange = 10
        e.particleBirthRate = 0.15 * density * min(p.intensity, 2)
        e.particleScale = 2.6
        e.particleScaleRange = 1.2
        // Each bank is faint; several overlap, so keep the per-bank peak low.
        let peak = min(0.09, 0.05 * p.intensity)
        e.particleAlphaSequence = SKKeyframeSequence(
            keyframeValues: [0.0, peak, peak, 0.0],
            times: [0, 0.3, 0.7, 1]
        )
        e.particleColor = .white
        e.particleColorBlendFactor = 1
        e.particleBlendMode = .alpha
        return e
    }

    static func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        min(hi, max(lo, v))
    }
}
