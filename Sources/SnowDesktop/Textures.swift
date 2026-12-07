import SpriteKit

/// Particle textures generated in code, so the project needs no asset files.
enum Textures {
    /// Soft round snowflake.
    static let flake = radial(diameter: 32, stops: [(0, 1), (0.35, 0.95), (1, 0)])
    /// Tiny droplet used for splashes.
    static let droplet = radial(diameter: 8, stops: [(0, 1), (0.5, 0.8), (1, 0)])
    /// Very soft, large blob used for fog banks.
    static let puff = radial(diameter: 256, stops: [(0, 1), (0.4, 0.55), (0.75, 0.15), (1, 0)])
    /// Thin vertical raindrop streak, bright at the bottom (leading edge).
    static let streak = makeStreak(width: 3, height: 56)

    private static let colorSpace = CGColorSpaceCreateDeviceRGB()

    private static func context(_ w: Int, _ h: Int) -> CGContext {
        CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
    }

    private static func white(_ alpha: CGFloat) -> CGColor {
        CGColor(red: 1, green: 1, blue: 1, alpha: alpha)
    }

    private static func radial(diameter: Int, stops: [(CGFloat, CGFloat)]) -> SKTexture {
        let ctx = context(diameter, diameter)
        let colors = stops.map { white($0.1) } as CFArray
        let locations = stops.map { $0.0 }
        let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations)!
        let r = CGFloat(diameter) / 2
        let center = CGPoint(x: r, y: r)
        ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: r, options: [])
        return SKTexture(cgImage: ctx.makeImage()!)
    }

    private static func makeStreak(width: Int, height: Int) -> SKTexture {
        let ctx = context(width, height)
        let colors = [white(0.95), white(0.5), white(0)] as CFArray
        let locations: [CGFloat] = [0, 0.3, 1]
        let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations)!
        // CG origin is bottom-left: y = 0 is the bottom of the texture (the drop's head).
        ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: height), options: [])
        return SKTexture(cgImage: ctx.makeImage()!)
    }
}
