import AppKit
import SpriteKit

private enum PhysicsCategory {
    static let player: UInt32 = 1 << 0
    static let playerBullet: UInt32 = 1 << 1
    static let asteroid: UInt32 = 1 << 2
    static let drone: UInt32 = 1 << 3
    static let ore: UInt32 = 1 << 4
    static let enemyBullet: UInt32 = 1 << 5
    static let salvage: UInt32 = 1 << 6
}

enum AsteroidKind {
    case basalt
    case crystal
    case volatile
    case titan
}

private enum DroneKind {
    case raider
    case spinner
    case lancer
    case foreman
}

private enum ComboBehavior {
    case none
    case sustain
    case increase
}

private enum PixelGlyphFont {
    static let width = 5
    static let height = 5

    static func glyph(for character: Character) -> [String] {
        switch character {
        case "B":
            return ["11110", "10001", "11110", "10001", "11110"]
        case "A":
            return ["01110", "10001", "11111", "10001", "10001"]
        case "C":
            return ["01111", "10000", "10000", "10000", "01111"]
        case "D":
            return ["11110", "10001", "10001", "10001", "11110"]
        case "E":
            return ["11111", "10000", "11110", "10000", "11111"]
        case "F":
            return ["11111", "10000", "11110", "10000", "10000"]
        case "G":
            return ["01111", "10000", "10011", "10001", "01110"]
        case "H":
            return ["10001", "10001", "11111", "10001", "10001"]
        case "I":
            return ["11111", "00100", "00100", "00100", "11111"]
        case "L":
            return ["10000", "10000", "10000", "10000", "11111"]
        case "M":
            return ["10001", "11011", "10101", "10001", "10001"]
        case "N":
            return ["10001", "11001", "10101", "10011", "10001"]
        case "O":
            return ["01110", "10001", "10001", "10001", "01110"]
        case "P":
            return ["11110", "10001", "11110", "10000", "10000"]
        case "R":
            return ["11110", "10001", "11110", "10010", "10001"]
        case "S":
            return ["01111", "10000", "01110", "00001", "11110"]
        case "T":
            return ["11111", "00100", "00100", "00100", "00100"]
        case "Y":
            return ["10001", "01010", "00100", "00100", "00100"]
        case "W":
            return ["10001", "10001", "10101", "11011", "10001"]
        case " ":
            return ["00000", "00000", "00000", "00000", "00000"]
        default:
            return ["11111", "10001", "00110", "00000", "00100"]
        }
    }
}

private final class PixelWordNode: SKNode {
    let pixelSize: CGSize

    init(text: String, color: SKColor, shadowColor: SKColor = SKColor(calibratedWhite: 0.04, alpha: 0.9), cellSize: CGFloat = 4.0) {
        let letters = Array(text.uppercased())
        let letterWidth = CGFloat(PixelGlyphFont.width) * cellSize
        let letterSpacing = cellSize * 1.4
        let totalWidth = CGFloat(max(0, letters.count - 1)) * (letterWidth + letterSpacing) + letterWidth
        let totalHeight = CGFloat(PixelGlyphFont.height) * cellSize
        self.pixelSize = CGSize(width: totalWidth, height: totalHeight)

        super.init()

        let originX = -totalWidth / 2
        let originY = totalHeight / 2

        for (letterIndex, letter) in letters.enumerated() {
            let glyph = PixelGlyphFont.glyph(for: letter)
            let baseX = originX + CGFloat(letterIndex) * (letterWidth + letterSpacing)

            for (rowIndex, row) in glyph.enumerated() {
                for (columnIndex, bit) in row.enumerated() where bit == "1" {
                    let localX = baseX + CGFloat(columnIndex) * cellSize + cellSize / 2
                    let localY = originY - CGFloat(rowIndex) * cellSize - cellSize / 2

                    let shadow = SKSpriteNode(color: shadowColor, size: CGSize(width: cellSize, height: cellSize))
                    shadow.position = CGPoint(x: localX + cellSize * 0.38, y: localY - cellSize * 0.38)
                    shadow.zPosition = -1
                    addChild(shadow)

                    let face = SKSpriteNode(color: color, size: CGSize(width: cellSize, height: cellSize))
                    face.position = CGPoint(x: localX, y: localY)
                    addChild(face)

                    if rowIndex == 0 || (rowIndex == 1 && columnIndex > 0 && columnIndex < PixelGlyphFont.width - 1) {
                        let highlight = SKSpriteNode(
                            color: color.blended(withFraction: 0.42, of: .white) ?? color,
                            size: CGSize(width: cellSize, height: max(1.4, cellSize * 0.4))
                        )
                        highlight.position = CGPoint(x: localX, y: localY + cellSize * 0.22)
                        highlight.zPosition = 1
                        addChild(highlight)
                    }
                }
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private final class AsteroidNode: SKNode {
    let kind: AsteroidKind
    let radius: CGFloat
    var hitPoints: Int

    init(kind: AsteroidKind, radius: CGFloat, hitPoints: Int, seed: UInt64, texture: SKTexture? = nil) {
        self.kind = kind
        self.radius = radius
        self.hitPoints = hitPoints
        super.init()

        name = "asteroid"
        zPosition = 22

        if let texture {
            let shadow = SKShapeNode(ellipseOf: CGSize(width: radius * 1.8, height: radius * 1.2))
            shadow.position = CGPoint(x: -radius * 0.08, y: -radius * 0.08)
            shadow.fillColor = SKColor(calibratedWhite: 0.02, alpha: 0.26)
            shadow.strokeColor = .clear
            shadow.zPosition = -2
            addChild(shadow)

            let sprite = SKSpriteNode(texture: texture)
            sprite.size = Self.textureSize(for: kind, radius: radius)
            sprite.colorBlendFactor = 0
            addChild(sprite)

            let rim = SKShapeNode(circleOfRadius: radius * 0.88)
            rim.strokeColor = Self.strokeColor(for: kind).withAlphaComponent(kind == .basalt ? 0.18 : 0.24)
            rim.lineWidth = kind == .titan ? 1.6 : 1.2
            rim.glowWidth = kind == .titan ? 3.6 : 2.4
            rim.fillColor = .clear
            rim.zPosition = -1
            addChild(rim)
        } else {
            let shell = SKShapeNode(path: Self.path(radius: radius, seed: seed))
            shell.lineWidth = kind == .titan ? 2.8 : 2.0
            shell.strokeColor = Self.strokeColor(for: kind)
            shell.fillColor = Self.fillColor(for: kind)
            shell.glowWidth = kind == .basalt ? 1.4 : 2.2
            addChild(shell)

            for crater in Self.craterNodes(radius: radius, seed: seed) {
                addChild(crater)
            }

            if kind == .crystal || kind == .volatile || kind == .titan {
                let vein = SKShapeNode(path: Self.veinPath(radius: radius, kind: kind))
                vein.strokeColor = kind == .volatile
                    ? SKColor(calibratedRed: 1.0, green: 0.56, blue: 0.18, alpha: 0.8)
                    : SKColor(calibratedRed: 0.48, green: 0.96, blue: 0.92, alpha: 0.75)
                vein.lineWidth = 1.2
                vein.glowWidth = 2.4
                addChild(vein)
            }

            for deposit in Self.resourceNodes(radius: radius, kind: kind, seed: seed ^ 0xA1D4_55A9) {
                addChild(deposit)
            }
        }

        let body: SKPhysicsBody
        if let texture {
            body = SKPhysicsBody(
                texture: texture,
                alphaThreshold: 0.42,
                size: Self.textureSize(for: kind, radius: radius)
            )
        } else {
            body = SKPhysicsBody(polygonFrom: Self.path(radius: radius * 0.9, seed: seed))
        }
        body.isDynamic = true
        body.affectedByGravity = false
        body.categoryBitMask = PhysicsCategory.asteroid
        body.contactTestBitMask = PhysicsCategory.playerBullet | PhysicsCategory.player
        body.collisionBitMask = 0
        body.linearDamping = 0
        body.angularDamping = 0
        physicsBody = body
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func path(radius: CGFloat, seed: UInt64) -> CGPath {
        var rng = SeededGenerator(seed: seed)
        let pointCount = 10
        let path = CGMutablePath()

        for index in 0..<pointCount {
            let angle = CGFloat(index) / CGFloat(pointCount) * (.pi * 2)
            let distance = radius * CGFloat.random(in: 0.72...1.0, using: &rng)
            let point = CGPoint(x: cos(angle) * distance, y: sin(angle) * distance)
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }

        path.closeSubpath()
        return path
    }

    private static func textureSize(for kind: AsteroidKind, radius: CGFloat) -> CGSize {
        let scale: CGFloat
        switch kind {
        case .basalt:
            scale = 2.25
        case .crystal, .volatile:
            scale = 2.4
        case .titan:
            scale = 2.55
        }

        return CGSize(width: radius * scale, height: radius * scale)
    }

    private static func veinPath(radius: CGFloat, kind: AsteroidKind) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -radius * 0.45, y: radius * 0.15))
        path.addLine(to: CGPoint(x: -radius * 0.1, y: -radius * 0.12))
        path.addLine(to: CGPoint(x: radius * 0.32, y: radius * 0.18))

        if kind == .titan {
            path.move(to: CGPoint(x: -radius * 0.2, y: radius * 0.42))
            path.addLine(to: CGPoint(x: radius * 0.18, y: -radius * 0.36))
        }

        return path
    }

    private static func craterNodes(radius: CGFloat, seed: UInt64) -> [SKShapeNode] {
        var rng = SeededGenerator(seed: seed ^ 0xC6A4_A793_5BD1_E995)
        let count = max(2, Int(radius / 12))
        return (0..<count).map { _ in
            let craterRadius = radius * CGFloat.random(in: 0.08...0.16, using: &rng)
            let crater = SKShapeNode(circleOfRadius: craterRadius)
            crater.position = CGPoint(
                x: CGFloat.random(in: (-radius * 0.45)...(radius * 0.45), using: &rng),
                y: CGFloat.random(in: (-radius * 0.45)...(radius * 0.45), using: &rng)
            )
            crater.fillColor = SKColor(calibratedRed: 0.08, green: 0.1, blue: 0.14, alpha: 0.34)
            crater.strokeColor = SKColor(calibratedRed: 0.22, green: 0.24, blue: 0.29, alpha: 0.45)
            crater.lineWidth = 0.8
            return crater
        }
    }

    private static func resourceNodes(radius: CGFloat, kind: AsteroidKind, seed: UInt64) -> [SKShapeNode] {
        var rng = SeededGenerator(seed: seed)
        let count: Int
        switch kind {
        case .basalt:
            return []
        case .crystal, .volatile:
            count = 4
        case .titan:
            count = 5
        }

        return (0..<count).map { index in
            let node = SKShapeNode(circleOfRadius: radius * CGFloat.random(in: 0.08...0.15, using: &rng))
            node.position = CGPoint(
                x: CGFloat.random(in: (-radius * 0.42)...(radius * 0.42), using: &rng),
                y: CGFloat.random(in: (-radius * 0.42)...(radius * 0.42), using: &rng)
            )
            let palette = depositColors(for: kind, index: index)
            node.fillColor = palette.fill
            node.strokeColor = palette.stroke
            node.lineWidth = 1
            node.glowWidth = 2.6
            return node
        }
    }

    private static func depositColors(for kind: AsteroidKind, index: Int) -> (fill: SKColor, stroke: SKColor) {
        switch kind {
        case .crystal:
            return (
                SKColor(calibratedRed: 0.39, green: 0.88, blue: 1.0, alpha: 0.88),
                SKColor(calibratedRed: 0.14, green: 0.52, blue: 0.94, alpha: 1.0)
            )
        case .volatile:
            return (
                SKColor(calibratedRed: 1.0, green: 0.82, blue: 0.35, alpha: 0.88),
                SKColor(calibratedRed: 0.92, green: 0.52, blue: 0.18, alpha: 1.0)
            )
        case .titan:
            if index.isMultiple(of: 2) {
                return (
                    SKColor(calibratedRed: 0.39, green: 0.88, blue: 1.0, alpha: 0.88),
                    SKColor(calibratedRed: 0.14, green: 0.52, blue: 0.94, alpha: 1.0)
                )
            }
            return (
                SKColor(calibratedRed: 1.0, green: 0.82, blue: 0.35, alpha: 0.88),
                SKColor(calibratedRed: 0.92, green: 0.52, blue: 0.18, alpha: 1.0)
            )
        case .basalt:
            return (
                SKColor(calibratedRed: 0.2, green: 0.2, blue: 0.2, alpha: 0.2),
                SKColor(calibratedRed: 0.2, green: 0.2, blue: 0.2, alpha: 0.2)
            )
        }
    }

    fileprivate static func strokeColor(for kind: AsteroidKind) -> SKColor {
        switch kind {
        case .basalt:
            return SKColor(calibratedRed: 0.91, green: 0.93, blue: 0.96, alpha: 1.0)
        case .crystal:
            return SKColor(calibratedRed: 0.41, green: 0.98, blue: 0.92, alpha: 1.0)
        case .volatile:
            return SKColor(calibratedRed: 1.0, green: 0.62, blue: 0.28, alpha: 1.0)
        case .titan:
            return SKColor(calibratedRed: 0.96, green: 0.8, blue: 0.37, alpha: 1.0)
        }
    }

    fileprivate static func fillColor(for kind: AsteroidKind) -> SKColor {
        switch kind {
        case .basalt:
            return SKColor(calibratedRed: 0.12, green: 0.14, blue: 0.18, alpha: 0.58)
        case .crystal:
            return SKColor(calibratedRed: 0.05, green: 0.22, blue: 0.25, alpha: 0.55)
        case .volatile:
            return SKColor(calibratedRed: 0.28, green: 0.11, blue: 0.06, alpha: 0.62)
        case .titan:
            return SKColor(calibratedRed: 0.24, green: 0.18, blue: 0.05, alpha: 0.62)
        }
    }
}

private final class DroneNode: SKNode {
    let kind: DroneKind
    var hitPoints: Int
    var fireCooldown: TimeInterval = 0
    var introTimeRemaining: TimeInterval = 0
    var phaseIndex: Int = 1
    var attackCycle = 0
    var velocity = CGVector.zero
    var behaviorPolarity: CGFloat = 1

    init(kind: DroneKind, texture: SKTexture?, hitPoints: Int) {
        self.kind = kind
        self.hitPoints = hitPoints
        super.init()

        name = "drone"
        zPosition = 34

        if let texture {
            let sprite = SKSpriteNode(texture: texture)
            sprite.size = kind == .foreman ? CGSize(width: 110, height: 110) : (kind == .lancer ? CGSize(width: 58, height: 58) : CGSize(width: 52, height: 52))
            sprite.colorBlendFactor = 0
            addChild(sprite)
        }

        let outline = SKShapeNode(path: Self.outlinePath(for: kind))
        outline.strokeColor = Self.strokeColor(for: kind).withAlphaComponent(0.24)
        outline.fillColor = Self.fillColor(for: kind).withAlphaComponent(0.10)
        outline.lineWidth = kind == .foreman ? 1.3 : 1.0
        outline.glowWidth = kind == .foreman ? 1.4 : 0.8
        addChild(outline)

        if kind == .foreman {
            let ring = SKShapeNode(circleOfRadius: 28)
            ring.name = "ring"
            ring.strokeColor = SKColor(calibratedRed: 1.0, green: 0.78, blue: 0.33, alpha: 0.8)
            ring.lineWidth = 1.2
            ring.fillColor = .clear
            ring.glowWidth = 3
            addChild(ring)

            let portTurret = SKShapeNode(rectOf: CGSize(width: 18, height: 8), cornerRadius: 2)
            portTurret.name = "bossMount"
            portTurret.position = CGPoint(x: -18, y: 20)
            portTurret.fillColor = SKColor(calibratedRed: 0.28, green: 0.3, blue: 0.36, alpha: 0.94)
            portTurret.strokeColor = SKColor(calibratedRed: 0.98, green: 0.58, blue: 0.52, alpha: 0.35)
            portTurret.lineWidth = 0.8
            addChild(portTurret)

            let starboardTurret = portTurret.copy() as? SKShapeNode ?? SKShapeNode(rectOf: CGSize(width: 18, height: 8), cornerRadius: 2)
            starboardTurret.position = CGPoint(x: -18, y: -20)
            addChild(starboardTurret)

            let spine = SKShapeNode(rectOf: CGSize(width: 34, height: 5), cornerRadius: 2)
            spine.name = "bossMount"
            spine.position = CGPoint(x: 6, y: 0)
            spine.fillColor = SKColor(calibratedRed: 0.66, green: 0.2, blue: 0.22, alpha: 0.92)
            spine.strokeColor = .clear
            spine.glowWidth = 1.2
            addChild(spine)
        }

        let radius: CGFloat
        switch kind {
        case .foreman:
            radius = 28
        case .lancer:
            radius = 18
        case .raider, .spinner:
            radius = 16
        }
        let body = SKPhysicsBody(circleOfRadius: radius)
        body.isDynamic = false
        body.categoryBitMask = PhysicsCategory.drone
        body.contactTestBitMask = PhysicsCategory.playerBullet | PhysicsCategory.player
        body.collisionBitMask = 0
        physicsBody = body
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func outlinePath(for kind: DroneKind) -> CGPath {
        let path = CGMutablePath()
        switch kind {
        case .raider:
            path.move(to: CGPoint(x: 17, y: 0))
            path.addLine(to: CGPoint(x: -10, y: 12))
            path.addLine(to: CGPoint(x: -18, y: 0))
            path.addLine(to: CGPoint(x: -10, y: -12))
        case .spinner:
            path.move(to: CGPoint(x: 16, y: 0))
            path.addLine(to: CGPoint(x: 0, y: 16))
            path.addLine(to: CGPoint(x: -16, y: 0))
            path.addLine(to: CGPoint(x: 0, y: -16))
        case .lancer:
            path.move(to: CGPoint(x: 19, y: 0))
            path.addLine(to: CGPoint(x: 3, y: 12))
            path.addLine(to: CGPoint(x: -16, y: 10))
            path.addLine(to: CGPoint(x: -20, y: 0))
            path.addLine(to: CGPoint(x: -16, y: -10))
            path.addLine(to: CGPoint(x: 3, y: -12))
        case .foreman:
            path.move(to: CGPoint(x: 26, y: 0))
            path.addLine(to: CGPoint(x: 8, y: 24))
            path.addLine(to: CGPoint(x: -22, y: 16))
            path.addLine(to: CGPoint(x: -26, y: 0))
            path.addLine(to: CGPoint(x: -22, y: -16))
            path.addLine(to: CGPoint(x: 8, y: -24))
        }
        path.closeSubpath()
        return path
    }

    fileprivate static func strokeColor(for kind: DroneKind) -> SKColor {
        switch kind {
        case .raider:
            return SKColor(calibratedRed: 1.0, green: 0.45, blue: 0.38, alpha: 1.0)
        case .spinner:
            return SKColor(calibratedRed: 1.0, green: 0.7, blue: 0.32, alpha: 1.0)
        case .lancer:
            return SKColor(calibratedRed: 0.6, green: 0.82, blue: 1.0, alpha: 1.0)
        case .foreman:
            return SKColor(calibratedRed: 1.0, green: 0.82, blue: 0.38, alpha: 1.0)
        }
    }

    fileprivate static func fillColor(for kind: DroneKind) -> SKColor {
        switch kind {
        case .raider:
            return SKColor(calibratedRed: 0.33, green: 0.08, blue: 0.1, alpha: 0.45)
        case .spinner:
            return SKColor(calibratedRed: 0.32, green: 0.18, blue: 0.08, alpha: 0.45)
        case .lancer:
            return SKColor(calibratedRed: 0.09, green: 0.16, blue: 0.28, alpha: 0.46)
        case .foreman:
            return SKColor(calibratedRed: 0.33, green: 0.22, blue: 0.08, alpha: 0.48)
        }
    }
}

private final class OreShardNode: SKNode {
    let resourceKind: ResourceKind
    let oreValue: Int
    let scoreValue: Int
    var ttl: TimeInterval
    private var bob: CGFloat

    init(texture: SKTexture?, resourceKind: ResourceKind, oreValue: Int, scoreValue: Int, ttl: TimeInterval = 8.0, bob: CGFloat) {
        self.resourceKind = resourceKind
        self.oreValue = oreValue
        self.scoreValue = scoreValue
        self.ttl = ttl
        self.bob = bob
        super.init()

        name = "ore"
        zPosition = 28

        if let texture {
            let sprite = SKSpriteNode(texture: texture)
            sprite.size = Self.textureSize(for: resourceKind)
            sprite.colorBlendFactor = 0
            addChild(sprite)
        }

        let diamond = SKShapeNode(path: Self.path(for: resourceKind))
        diamond.strokeColor = Self.strokeColor(for: resourceKind)
        diamond.fillColor = Self.fillColor(for: resourceKind)
        diamond.lineWidth = 1.4
        diamond.glowWidth = resourceKind == .rareGems ? 4.0 : 2.8
        addChild(diamond)

        let body = SKPhysicsBody(circleOfRadius: 10)
        body.isDynamic = true
        body.affectedByGravity = false
        body.categoryBitMask = PhysicsCategory.ore
        body.contactTestBitMask = PhysicsCategory.player
        body.collisionBitMask = 0
        body.linearDamping = 0.55
        physicsBody = body
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func animate(delta: TimeInterval) {
        bob += CGFloat(delta * 4.8)
        zRotation += CGFloat(delta * 1.3)
        position.y += sin(bob) * 0.08
    }

    private static func textureSize(for kind: ResourceKind) -> CGSize {
        switch kind {
        case .rareGems:
            return CGSize(width: 26, height: 26)
        case .crystalShards:
            return CGSize(width: 28, height: 28)
        default:
            return CGSize(width: 24, height: 24)
        }
    }

    private static func path(for kind: ResourceKind) -> CGPath {
        switch kind {
        case .crystalShards:
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: 12))
            path.addLine(to: CGPoint(x: 7, y: 3))
            path.addLine(to: CGPoint(x: 3, y: -11))
            path.addLine(to: CGPoint(x: -4, y: -5))
            path.addLine(to: CGPoint(x: -7, y: 4))
            path.closeSubpath()
            return path
        case .rareGems:
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: 11))
            path.addLine(to: CGPoint(x: 9, y: 2))
            path.addLine(to: CGPoint(x: 5, y: -9))
            path.addLine(to: CGPoint(x: -5, y: -9))
            path.addLine(to: CGPoint(x: -9, y: 2))
            path.closeSubpath()
            return path
        default:
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: 10))
            path.addLine(to: CGPoint(x: 8, y: 4))
            path.addLine(to: CGPoint(x: 6, y: -8))
            path.addLine(to: CGPoint(x: -3, y: -10))
            path.addLine(to: CGPoint(x: -8, y: 1))
            path.closeSubpath()
            return path
        }
    }

    private static func strokeColor(for kind: ResourceKind) -> SKColor {
        switch kind {
        case .ironOre:
            return SKColor(calibratedRed: 0.42, green: 0.46, blue: 0.54, alpha: 1.0)
        case .copperOre:
            return SKColor(calibratedRed: 0.87, green: 0.5, blue: 0.28, alpha: 1.0)
        case .goldOre:
            return SKColor(calibratedRed: 1.0, green: 0.82, blue: 0.32, alpha: 1.0)
        case .crystalShards:
            return SKColor(calibratedRed: 0.42, green: 0.95, blue: 1.0, alpha: 1.0)
        case .rareGems:
            return SKColor(calibratedRed: 0.92, green: 0.54, blue: 1.0, alpha: 1.0)
        }
    }

    private static func fillColor(for kind: ResourceKind) -> SKColor {
        switch kind {
        case .ironOre:
            return SKColor(calibratedRed: 0.18, green: 0.2, blue: 0.24, alpha: 0.62)
        case .copperOre:
            return SKColor(calibratedRed: 0.33, green: 0.17, blue: 0.09, alpha: 0.6)
        case .goldOre:
            return SKColor(calibratedRed: 0.36, green: 0.24, blue: 0.06, alpha: 0.62)
        case .crystalShards:
            return SKColor(calibratedRed: 0.06, green: 0.19, blue: 0.31, alpha: 0.55)
        case .rareGems:
            return SKColor(calibratedRed: 0.22, green: 0.08, blue: 0.28, alpha: 0.58)
        }
    }
}

private final class SalvageNode: SKNode {
    let kind: SalvageKind
    var ttl: TimeInterval
    private var bob: CGFloat

    init(kind: SalvageKind, texture: SKTexture?, ttl: TimeInterval = 12.0, bob: CGFloat) {
        self.kind = kind
        self.ttl = ttl
        self.bob = bob
        super.init()

        name = "salvage"
        zPosition = 30

        if let texture {
            let sprite = SKSpriteNode(texture: texture)
            sprite.size = CGSize(width: 30, height: 30)
            sprite.colorBlendFactor = 0
            addChild(sprite)
        }

        let aura = SKShapeNode(circleOfRadius: 15)
        aura.name = "aura"
        aura.strokeColor = Self.strokeColor(for: kind).withAlphaComponent(0.75)
        aura.fillColor = Self.fillColor(for: kind).withAlphaComponent(0.18)
        aura.lineWidth = 1.2
        aura.glowWidth = 4.2
        aura.zPosition = -1
        addChild(aura)

        let shape = SKShapeNode(path: Self.path(for: kind))
        shape.strokeColor = Self.strokeColor(for: kind)
        shape.fillColor = Self.fillColor(for: kind)
        shape.lineWidth = 1.8
        shape.glowWidth = 3
        addChild(shape)

        let body = SKPhysicsBody(circleOfRadius: 12)
        body.isDynamic = true
        body.affectedByGravity = false
        body.categoryBitMask = PhysicsCategory.salvage
        body.contactTestBitMask = PhysicsCategory.player
        body.collisionBitMask = 0
        body.linearDamping = 0.65
        physicsBody = body
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func animate(delta: TimeInterval) {
        bob += CGFloat(delta * 3.2)
        zRotation -= CGFloat(delta * 0.8)
        position.y += sin(bob) * 0.06
        if let aura = childNode(withName: "aura") as? SKShapeNode {
            let pulse = 0.9 + ((sin(bob * 1.35) + 1) * 0.5) * 0.24
            aura.setScale(pulse)
            aura.alpha = 0.44 + ((sin(bob * 1.35) + 1) * 0.5) * 0.34
        }
    }

    private static func path(for kind: SalvageKind) -> CGPath {
        let path = CGMutablePath()
        switch kind {
        case .shield:
            path.addEllipse(in: CGRect(x: -10, y: -10, width: 20, height: 20))
        case .oreCache:
            path.move(to: CGPoint(x: 0, y: 10))
            path.addLine(to: CGPoint(x: 10, y: 0))
            path.addLine(to: CGPoint(x: 0, y: -10))
            path.addLine(to: CGPoint(x: -10, y: 0))
        case .afterburner:
            path.move(to: CGPoint(x: 0, y: 12))
            path.addLine(to: CGPoint(x: 8, y: 0))
            path.addLine(to: CGPoint(x: 0, y: -12))
            path.addLine(to: CGPoint(x: -8, y: 0))
        }
        path.closeSubpath()
        return path
    }

    private static func strokeColor(for kind: SalvageKind) -> SKColor {
        switch kind {
        case .shield:
            return SKColor(calibratedRed: 0.55, green: 0.86, blue: 1.0, alpha: 1.0)
        case .oreCache:
            return SKColor(calibratedRed: 0.98, green: 0.85, blue: 0.38, alpha: 1.0)
        case .afterburner:
            return SKColor(calibratedRed: 1.0, green: 0.62, blue: 0.24, alpha: 1.0)
        }
    }

    private static func fillColor(for kind: SalvageKind) -> SKColor {
        switch kind {
        case .shield:
            return SKColor(calibratedRed: 0.08, green: 0.18, blue: 0.3, alpha: 0.3)
        case .oreCache:
            return SKColor(calibratedRed: 0.28, green: 0.2, blue: 0.05, alpha: 0.55)
        case .afterburner:
            return SKColor(calibratedRed: 0.35, green: 0.16, blue: 0.06, alpha: 0.6)
        }
    }
}

private final class ProjectileNode: SKNode {
    let damage: Int
    let friendly: Bool
    var ttl: TimeInterval

    init(color: SKColor, damage: Int, ttl: TimeInterval, friendly: Bool, contact: UInt32) {
        self.damage = damage
        self.friendly = friendly
        self.ttl = ttl
        super.init()

        name = friendly ? "playerBullet" : "enemyBullet"
        zPosition = 44

        let beam = SKShapeNode(path: Self.path())
        beam.strokeColor = color
        beam.lineWidth = friendly ? 2.4 : 2.0
        beam.glowWidth = friendly ? 4 : 3
        addChild(beam)

        let body = SKPhysicsBody(circleOfRadius: 4)
        body.isDynamic = true
        body.affectedByGravity = false
        body.usesPreciseCollisionDetection = true
        body.categoryBitMask = friendly ? PhysicsCategory.playerBullet : PhysicsCategory.enemyBullet
        body.contactTestBitMask = contact
        body.collisionBitMask = 0
        physicsBody = body
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func path() -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -5, y: 0))
        path.addLine(to: CGPoint(x: 5, y: 0))
        return path
    }
}

final class GameScene: SKScene, SKPhysicsContactDelegate {
    weak var gameBridge: GameViewModel?

    private var player = SKNode()
    private var playerVelocity = CGVector.zero
    private var cameraRig = SKCameraNode()
    private var starLayers: [(node: SKNode, speed: CGFloat)] = []
    private var backdropNode = SKSpriteNode()
    private var backdropTintNode = SKSpriteNode()
    private var backgroundGrid = SKNode()
    private var bgmNode: SKAudioNode?

    private var lastUpdateTime: TimeInterval = 0
    private var fireCooldown: TimeInterval = 0
    private var miningPulseCooldown: TimeInterval = 0
    private var invulnerabilityRemaining: TimeInterval = 0
    private var comboTimer: TimeInterval = 0
    private var comboMultiplier = 1
    private var peakCombo = 1
    private var shieldCharges = 0
    private var boostEnergy = 1.0
    private var waveReportedClear = false
    private var screenShake: CGFloat = 0

    private var currentDescriptor = SectorSystem.descriptor(for: 1)
    private var runSeed: UInt64 = 0xA57E_1D32_B4EF

    private var textureCache: [String: SKTexture] = [:]

    override func didMove(to view: SKView) {
        backgroundColor = SKColor(calibratedRed: 0.01, green: 0.03, blue: 0.07, alpha: 1.0)
        physicsWorld.gravity = .zero
        physicsWorld.contactDelegate = self
        buildStaticWorld()
        buildPlayer()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard oldSize != .zero else {
            return
        }

        relayoutStaticWorld(from: oldSize)
        wrapEntities()
    }

    func startRun(descriptor: SectorDescriptor) {
        currentDescriptor = descriptor
        runSeed = 0xA57E_1D32_B4EF ^ UInt64(descriptor.wave) &* 0x9E37_79B1_85EB_CA87

        lastUpdateTime = 0
        fireCooldown = 0
        miningPulseCooldown = 0
        invulnerabilityRemaining = 0
        comboTimer = 0
        comboMultiplier = 1
        peakCombo = 1
        shieldCharges = 0
        boostEnergy = 1.0
        waveReportedClear = false
        screenShake = 0
        playerVelocity = .zero

        camera = nil
        removeAllChildren()
        removeAllActions()

        buildStaticWorld()
        buildPlayer()
        positionPlayerForWaveStart()
        spawnWave(descriptor: descriptor)
        syncTelemetry()
    }

    func startWave(descriptor: SectorDescriptor) {
        currentDescriptor = descriptor
        lastUpdateTime = 0
        fireCooldown = 0
        miningPulseCooldown = 0
        invulnerabilityRemaining = 0.45
        comboTimer = 0
        comboMultiplier = 1
        waveReportedClear = false
        screenShake = 0
        boostEnergy = 1.0

        clearEncounterNodes()
        refreshPlayerEquipmentArt()
        positionPlayerForWaveStart()
        spawnWave(descriptor: descriptor)
        syncTelemetry()
    }

    override func update(_ currentTime: TimeInterval) {
        if lastUpdateTime == 0 {
            lastUpdateTime = currentTime
            return
        }

        let delta = min(max(currentTime - lastUpdateTime, 0), 1.0 / 30.0)
        lastUpdateTime = currentTime

        updateBackdrop(delta: delta)
        updateCamera(delta: delta)
        animateLoot(delta: delta)
        animateForemanRings(delta: delta)

        guard let gameBridge, gameBridge.phase == .running else {
            return
        }

        invulnerabilityRemaining = max(0, invulnerabilityRemaining - delta)
        fireCooldown = max(0, fireCooldown - delta)
        miningPulseCooldown = max(0, miningPulseCooldown - delta)

        if comboTimer > 0 {
            comboTimer = max(0, comboTimer - delta)
            if comboTimer == 0, comboMultiplier != 1 {
                comboMultiplier = 1
                syncTelemetry()
            }
        }

        updatePlayer(delta: delta)
        updateShooting()
        updateMiningPulseIfNeeded()
        updateDrones(delta: delta)
        updateLootMagnetism(delta: delta)
        updateProjectileLifetime(delta: delta)
        wrapEntities()

        if !waveReportedClear && asteroidNodes().isEmpty && droneNodes().isEmpty {
            waveReportedClear = true
            gameBridge.sceneDidClearWave()
        }
    }

    func didBegin(_ contact: SKPhysicsContact) {
        let bodyA = contact.bodyA
        let bodyB = contact.bodyB

        if matches(bodyA, bodyB, PhysicsCategory.playerBullet, PhysicsCategory.asteroid),
           let bulletBody = body(for: PhysicsCategory.playerBullet, in: contact),
           let asteroidBody = body(for: PhysicsCategory.asteroid, in: contact),
           let bullet = bulletBody.node as? ProjectileNode,
           let asteroid = asteroidBody.node as? AsteroidNode {
            bullet.removeFromParent()
            spawnProjectileImpact(at: contact.contactPoint, color: AsteroidNode.strokeColor(for: asteroid.kind), scale: 1.0)
            damageAsteroid(asteroid, by: bullet.damage, fromPulse: false)
            return
        }

        if matches(bodyA, bodyB, PhysicsCategory.playerBullet, PhysicsCategory.drone),
           let bulletBody = body(for: PhysicsCategory.playerBullet, in: contact),
           let droneBody = body(for: PhysicsCategory.drone, in: contact),
           let bullet = bulletBody.node as? ProjectileNode,
           let drone = droneBody.node as? DroneNode {
            bullet.removeFromParent()
            spawnProjectileImpact(at: contact.contactPoint, color: DroneNode.strokeColor(for: drone.kind), scale: drone.kind == .foreman ? 1.2 : 1.0)
            damageDrone(drone, by: bullet.damage)
            return
        }

        if matches(bodyA, bodyB, PhysicsCategory.enemyBullet, PhysicsCategory.player),
           let bulletBody = body(for: PhysicsCategory.enemyBullet, in: contact) {
            bulletBody.node?.removeFromParent()
            playerTookHit()
            return
        }

        if matches(bodyA, bodyB, PhysicsCategory.asteroid, PhysicsCategory.player) {
            playerTookHit()
            return
        }

        if matches(bodyA, bodyB, PhysicsCategory.drone, PhysicsCategory.player),
           let droneBody = body(for: PhysicsCategory.drone, in: contact),
           let drone = droneBody.node as? DroneNode {
            playerTookHit()
            damageDrone(drone, by: 2)
            return
        }

        if matches(bodyA, bodyB, PhysicsCategory.ore, PhysicsCategory.player),
           let oreBody = body(for: PhysicsCategory.ore, in: contact),
           let ore = oreBody.node as? OreShardNode {
            collectOre(ore)
            return
        }

        if matches(bodyA, bodyB, PhysicsCategory.salvage, PhysicsCategory.player),
           let salvageBody = body(for: PhysicsCategory.salvage, in: contact),
           let salvage = salvageBody.node as? SalvageNode {
            collectSalvage(salvage)
        }
    }

    private func buildStaticWorld() {
        starLayers.removeAll(keepingCapacity: true)
        bgmNode = nil

        if let texture = loadTexture(named: "bg_nebula", ext: "jpg") {
            backdropNode = SKSpriteNode(texture: texture, color: .clear, size: frame.size)
            backdropNode.position = CGPoint(x: frame.midX, y: frame.midY)
            backdropNode.zPosition = -120
            backdropNode.alpha = 0.82
            addChild(backdropNode)
        }

        backdropTintNode = SKSpriteNode(
            color: SKColor(calibratedRed: 0.02, green: 0.04, blue: 0.12, alpha: 0.44),
            size: frame.size
        )
        backdropTintNode.position = CGPoint(x: frame.midX, y: frame.midY)
        backdropTintNode.zPosition = -118
        addChild(backdropTintNode)

        backgroundGrid = gridNode(size: frame.size)
        backgroundGrid.position = CGPoint(x: frame.midX, y: frame.midY)
        backgroundGrid.zPosition = -110
        addChild(backgroundGrid)

        buildStarLayer(count: 80, sizeRange: 0.8...1.8, alphaRange: 0.2...0.5, speed: 12, z: -105, seed: 0x101)
        buildStarLayer(count: 55, sizeRange: 1.2...2.2, alphaRange: 0.3...0.75, speed: 22, z: -100, seed: 0x202)
        buildStarLayer(count: 24, sizeRange: 2.0...3.2, alphaRange: 0.45...0.95, speed: 36, z: -94, seed: 0x303)

        cameraRig = SKCameraNode()
        cameraRig.position = CGPoint(x: frame.midX, y: frame.midY)
        addChild(cameraRig)
        camera = cameraRig

        let bgm = SKAudioNode(fileNamed: "bgm_loop.wav")
        bgm.autoplayLooped = true
        bgm.isPositional = false
        bgm.zPosition = -200
        addChild(bgm)
        bgmNode = bgm
    }

    private func buildPlayer() {
        player = SKNode()
        player.name = "player"
        player.zPosition = 60

        if let texture = loadTexture(named: "player_ship") {
            let sprite = SKSpriteNode(texture: texture)
            sprite.size = CGSize(width: 68, height: 68)
            player.addChild(sprite)
        }

        let outlinePath = CGMutablePath()
        outlinePath.move(to: CGPoint(x: 20, y: 0))
        outlinePath.addLine(to: CGPoint(x: -14, y: 12))
        outlinePath.addLine(to: CGPoint(x: -6, y: 0))
        outlinePath.addLine(to: CGPoint(x: -14, y: -12))
        outlinePath.closeSubpath()

        let outline = SKShapeNode(path: outlinePath)
        outline.strokeColor = SKColor(calibratedRed: 0.45, green: 0.95, blue: 1.0, alpha: 0.18)
        outline.fillColor = SKColor(calibratedRed: 0.02, green: 0.09, blue: 0.15, alpha: 0.06)
        outline.lineWidth = 1.0
        outline.glowWidth = 0.6
        player.addChild(outline)

        let hullRing = SKShapeNode(circleOfRadius: 18)
        hullRing.name = "hullRing"
        hullRing.strokeColor = SKColor(calibratedRed: 0.35, green: 0.82, blue: 1.0, alpha: 0.35)
        hullRing.lineWidth = 1.2
        hullRing.fillColor = .clear
        hullRing.zPosition = -1
        player.addChild(hullRing)

        let body = SKPhysicsBody(circleOfRadius: 13)
        body.isDynamic = false
        body.categoryBitMask = PhysicsCategory.player
        body.contactTestBitMask = PhysicsCategory.asteroid | PhysicsCategory.drone | PhysicsCategory.enemyBullet | PhysicsCategory.ore | PhysicsCategory.salvage
        body.collisionBitMask = 0
        player.physicsBody = body

        refreshPlayerEquipmentArt()
        addChild(player)
    }

    private func refreshPlayerEquipmentArt() {
        for node in player.children where node.name == "module" || node.name == "moduleMount" {
            node.removeFromParent()
        }

        for slot in EquipmentSlot.allCases {
            guard let blueprint = gameBridge?.equippedBlueprint(for: slot) else {
                continue
            }

            let anchor = moduleAnchor(for: slot)
            let level = max(1, gameBridge?.equippedBlueprintLevel(for: slot) ?? 1)
            let mountRadius = CGFloat(slot == .nose || slot == .hull ? 10 + level : 8 + level)
            let mount = SKShapeNode(circleOfRadius: mountRadius)
            mount.name = "moduleMount"
            mount.position = anchor
            mount.zPosition = -0.5
            mount.fillColor = moduleAccent(for: slot).withAlphaComponent(0.12 + CGFloat(level) * 0.04)
            mount.strokeColor = moduleAccent(for: slot).withAlphaComponent(0.72 + CGFloat(level) * 0.05)
            mount.lineWidth = CGFloat(1 + level) * 0.5
            mount.glowWidth = 2.4 + CGFloat(level) * 0.8
            player.addChild(mount)

            if let texture = loadTexture(named: blueprint.iconName) {
                let moduleSprite = SKSpriteNode(texture: texture)
                moduleSprite.name = "module"
                moduleSprite.position = anchor
                moduleSprite.zPosition = 1
                moduleSprite.size = moduleIconSize(for: slot, level: level)
                moduleSprite.alpha = 0.94
                player.addChild(moduleSprite)
            }
            addMountedModuleDecor(for: blueprint, slot: slot, anchor: anchor, level: level)
        }
    }

    private func moduleAnchor(for slot: EquipmentSlot) -> CGPoint {
        switch slot {
        case .nose:
            return CGPoint(x: 18, y: 0)
        case .port:
            return CGPoint(x: -2, y: 13)
        case .starboard:
            return CGPoint(x: -2, y: -13)
        case .core:
            return CGPoint(x: -2, y: 0)
        case .hull:
            return CGPoint(x: -18, y: 0)
        }
    }

    private func moduleIconSize(for slot: EquipmentSlot, level: Int) -> CGSize {
        switch slot {
        case .nose, .hull:
            return CGSize(width: 14 + CGFloat(level * 2), height: 14 + CGFloat(level * 2))
        case .core:
            return CGSize(width: 16 + CGFloat(level * 2), height: 16 + CGFloat(level * 2))
        case .port, .starboard:
            return CGSize(width: 12 + CGFloat(level * 2), height: 12 + CGFloat(level * 2))
        }
    }

    private func addMountedModuleDecor(for blueprint: EquipmentBlueprint, slot: EquipmentSlot, anchor: CGPoint, level: Int) {
        let accent = moduleAccent(for: slot)

        if level >= 2 {
            let halo = SKShapeNode(circleOfRadius: (slot == .nose || slot == .hull ? 12 : 10) + CGFloat(level))
            halo.name = "module"
            halo.position = anchor
            halo.zPosition = -0.6
            halo.fillColor = .clear
            halo.strokeColor = accent.withAlphaComponent(0.34)
            halo.lineWidth = 0.9
            halo.glowWidth = 2.8
            player.addChild(halo)
        }

        if level >= 3 {
            let brace = SKShapeNode(rectOf: CGSize(width: 7, height: 18), cornerRadius: 1.4)
            brace.name = "module"
            brace.position = anchor
            brace.zPosition = -0.55
            brace.fillColor = accent.withAlphaComponent(0.18)
            brace.strokeColor = accent.withAlphaComponent(0.68)
            brace.lineWidth = 0.8
            player.addChild(brace)
        }

        switch slot {
        case .nose:
            let lanceLength = CGFloat(14 + level * 5)
            let lance = SKShapeNode(rectOf: CGSize(width: lanceLength, height: CGFloat(3 + level)), cornerRadius: 1.2)
            lance.name = "module"
            lance.position = CGPoint(x: anchor.x + 8 + CGFloat(level * 2), y: anchor.y)
            lance.zPosition = 0.5
            lance.fillColor = accent
            lance.strokeColor = .clear
            player.addChild(lance)

            if level >= 2 {
                for offset in [-4.0, 4.0] {
                    let prong = SKShapeNode(rectOf: CGSize(width: 7, height: 2), cornerRadius: 1)
                    prong.name = "module"
                    prong.position = CGPoint(x: anchor.x + lanceLength * 0.36, y: anchor.y + offset)
                    prong.zPosition = 0.45
                    prong.fillColor = accent.withAlphaComponent(0.75)
                    prong.strokeColor = .clear
                    player.addChild(prong)
                }
            }
        case .port:
            for index in 0..<level {
                let clamp = SKShapeNode(rectOf: CGSize(width: 8 + CGFloat(level), height: 2.6), cornerRadius: 1)
                clamp.name = "module"
                clamp.position = CGPoint(x: anchor.x - 5 - CGFloat(index * 3), y: anchor.y + 5 + CGFloat(index * 3))
                clamp.zRotation = .pi / 6
                clamp.zPosition = 0.35
                clamp.fillColor = accent.withAlphaComponent(0.72)
                clamp.strokeColor = .clear
                player.addChild(clamp)
            }
        case .starboard:
            for index in 0..<level {
                let fin = SKShapeNode(rectOf: CGSize(width: 8 + CGFloat(level), height: 2.6), cornerRadius: 1)
                fin.name = "module"
                fin.position = CGPoint(x: anchor.x - 5 - CGFloat(index * 3), y: anchor.y - 5 - CGFloat(index * 3))
                fin.zRotation = -.pi / 6
                fin.zPosition = 0.35
                fin.fillColor = accent.withAlphaComponent(0.72)
                fin.strokeColor = .clear
                player.addChild(fin)
            }
        case .core:
            let reactor = SKShapeNode(circleOfRadius: CGFloat(4 + level))
            reactor.name = "module"
            reactor.position = anchor
            reactor.zPosition = 0.42
            reactor.fillColor = accent.withAlphaComponent(0.22)
            reactor.strokeColor = accent
            reactor.lineWidth = 1.0
            reactor.glowWidth = CGFloat(2 + level)
            player.addChild(reactor)
        case .hull:
            for offset in stride(from: -10.0, through: 10.0, by: 10.0) {
                let brace = SKShapeNode(rectOf: CGSize(width: CGFloat(4 + level), height: CGFloat(12 + level * 3)), cornerRadius: 1.5)
                brace.name = "module"
                brace.position = CGPoint(x: anchor.x, y: offset)
                brace.zPosition = -0.4
                brace.fillColor = accent.withAlphaComponent(0.72)
                brace.strokeColor = .clear
                player.addChild(brace)
            }
        }

        if blueprint.id == .foremanBreakerLance {
            let spike = SKShapeNode(rectOf: CGSize(width: CGFloat(8 + level * 4), height: 2.4), cornerRadius: 1)
            spike.name = "module"
            spike.position = CGPoint(x: anchor.x + 5, y: anchor.y)
            spike.zPosition = 0.48
            spike.fillColor = SKColor(calibratedRed: 1.0, green: 0.75, blue: 0.96, alpha: 0.95)
            spike.strokeColor = .clear
            player.addChild(spike)
        }
    }

    private func moduleAccent(for slot: EquipmentSlot) -> SKColor {
        switch slot {
        case .nose:
            return SKColor(calibratedRed: 0.46, green: 0.9, blue: 1.0, alpha: 1.0)
        case .port:
            return SKColor(calibratedRed: 0.42, green: 0.98, blue: 0.86, alpha: 1.0)
        case .starboard:
            return SKColor(calibratedRed: 1.0, green: 0.7, blue: 0.28, alpha: 1.0)
        case .core:
            return SKColor(calibratedRed: 0.95, green: 0.58, blue: 1.0, alpha: 1.0)
        case .hull:
            return SKColor(calibratedRed: 1.0, green: 0.46, blue: 0.34, alpha: 1.0)
        }
    }

    private func positionPlayerForWaveStart() {
        player.position = CGPoint(x: frame.midX, y: frame.midY)
        player.zRotation = .pi / 2
        playerVelocity = .zero
        player.alpha = 1
    }

    private func clearEncounterNodes() {
        for node in children {
            if node is AsteroidNode || node is DroneNode || node is OreShardNode || node is SalvageNode || node is ProjectileNode || node.name == "effect" {
                node.removeFromParent()
            }
        }

        for node in player.children where node.name == "trail" || node.name == "flash" {
            node.removeFromParent()
        }
    }

    private func buildStarLayer(count: Int, sizeRange: ClosedRange<CGFloat>, alphaRange: ClosedRange<CGFloat>, speed: CGFloat, z: CGFloat, seed: UInt64) {
        let container = SKNode()
        container.zPosition = z

        var rng = SeededGenerator(seed: seed)
        for _ in 0..<count {
            let radius = CGFloat.random(in: sizeRange, using: &rng)
            let star = SKShapeNode(circleOfRadius: radius)
            star.fillColor = .white
            star.strokeColor = .clear
            star.alpha = CGFloat.random(in: alphaRange, using: &rng)
            star.position = CGPoint(
                x: CGFloat.random(in: frame.minX...frame.maxX, using: &rng),
                y: CGFloat.random(in: frame.minY...frame.maxY, using: &rng)
            )
            container.addChild(star)
        }

        addChild(container)
        starLayers.append((container, speed))
    }

    private func relayoutStaticWorld(from oldSize: CGSize) {
        backdropNode.size = frame.size
        backdropNode.position = CGPoint(x: frame.midX, y: frame.midY)
        backdropTintNode.size = frame.size
        backdropTintNode.position = CGPoint(x: frame.midX, y: frame.midY)

        backgroundGrid.removeFromParent()
        backgroundGrid = gridNode(size: frame.size)
        backgroundGrid.position = CGPoint(x: frame.midX, y: frame.midY)
        backgroundGrid.zPosition = -110
        addChild(backgroundGrid)

        for layerIndex in starLayers.indices {
            let container = starLayers[layerIndex].node
            for star in container.children {
                let normalizedX = oldSize.width == 0 ? 0.5 : star.position.x / oldSize.width
                let normalizedY = oldSize.height == 0 ? 0.5 : star.position.y / oldSize.height
                star.position = CGPoint(
                    x: normalizedX * frame.width,
                    y: normalizedY * frame.height
                )
            }
        }

        if camera?.parent == nil {
            addChild(cameraRig)
            camera = cameraRig
        }
    }

    private func updateBackdrop(delta: TimeInterval) {
        if let texture = backdropNode.texture {
            backdropNode.texture = texture
            backdropNode.alpha = 0.82 + CGFloat(sin(lastUpdateTime * 0.1) * 0.03)
        }

        for layer in starLayers {
            let drift = CGFloat(delta) * layer.speed
            for node in layer.node.children {
                node.position.y -= drift
                if node.position.y < frame.minY - 6 {
                    node.position.y = frame.maxY + 6
                }
            }
        }
    }

    private func updateCamera(delta: TimeInterval) {
        screenShake = max(0, screenShake - CGFloat(delta * 42))
        if screenShake > 0 {
            cameraRig.position = CGPoint(
                x: frame.midX + CGFloat.random(in: -screenShake...screenShake),
                y: frame.midY + CGFloat.random(in: -screenShake...screenShake)
            )
        } else {
            cameraRig.position = CGPoint(x: frame.midX, y: frame.midY)
        }
    }

    private func animateLoot(delta: TimeInterval) {
        for ore in oreNodes() {
            ore.animate(delta: delta)
            ore.ttl -= delta
            ore.alpha = max(0.15, CGFloat(ore.ttl / 8.0))
            if ore.ttl <= 0 {
                ore.removeFromParent()
            }
        }

        for salvage in salvageNodes() {
            salvage.animate(delta: delta)
            salvage.ttl -= delta
            salvage.alpha = max(0.2, CGFloat(salvage.ttl / 12.0))
            if salvage.ttl <= 0 {
                salvage.removeFromParent()
            }
        }
    }

    private func animateForemanRings(delta: TimeInterval) {
        for drone in droneNodes() where drone.kind == .foreman {
            if let ring = drone.childNode(withName: "ring") as? SKShapeNode {
                ring.zRotation += CGFloat(delta * 1.2)
                ring.alpha = 0.55 + CGFloat(sin(lastUpdateTime * 2.4) * 0.2)
            }
        }
    }

    private func updatePlayer(delta: TimeInterval) {
        guard let gameBridge else {
            return
        }

        let input = gameBridge.currentInputState()
        let modifiers = gameBridge.currentModifiers()
        let turnRate = modifiers.turnRate * 1.08

        if input.turnLeft {
            player.zRotation += turnRate * CGFloat(delta)
        }
        if input.turnRight {
            player.zRotation -= turnRate * CGFloat(delta)
        }

        let boosting = input.boost && input.thrust && boostEnergy > 0.02
        let thrustScale = boosting ? modifiers.boostMultiplier : 1
        let thrustVector = CGVector(dx: cos(player.zRotation), dy: sin(player.zRotation))

        if input.thrust {
            playerVelocity.dx += thrustVector.dx * modifiers.thrustPower * thrustScale * 1.04 * CGFloat(delta)
            playerVelocity.dy += thrustVector.dy * modifiers.thrustPower * thrustScale * 1.04 * CGFloat(delta)
            spawnEngineTrail(boosting: boosting)
        }

        if input.brake {
            let currentSpeed = sqrt(playerVelocity.dx * playerVelocity.dx + playerVelocity.dy * playerVelocity.dy)
            if currentSpeed > 0.5 {
                let brakeStrength = min(currentSpeed, CGFloat(delta) * 360)
                let brakeVector = CGVector(dx: -playerVelocity.dx / currentSpeed, dy: -playerVelocity.dy / currentSpeed)
                playerVelocity.dx += brakeVector.dx * brakeStrength
                playerVelocity.dy += brakeVector.dy * brakeStrength
            } else {
                playerVelocity = .zero
            }
        }

        if boosting {
            boostEnergy = max(0, boostEnergy - modifiers.boostDrainRate * delta)
        } else {
            boostEnergy = min(1, boostEnergy + modifiers.boostRechargeRate * delta)
        }

        playerVelocity.dx *= 0.9925
        playerVelocity.dy *= 0.9925

        let maxSpeed: CGFloat = boosting ? 510 : 340
        let currentSpeed = sqrt(playerVelocity.dx * playerVelocity.dx + playerVelocity.dy * playerVelocity.dy)
        if currentSpeed > maxSpeed {
            let scale = maxSpeed / currentSpeed
            playerVelocity.dx *= scale
            playerVelocity.dy *= scale
        }

        player.position.x += playerVelocity.dx * CGFloat(delta)
        player.position.y += playerVelocity.dy * CGFloat(delta)
        wrap(node: player, margin: 24)

        if let ring = player.childNode(withName: "hullRing") as? SKShapeNode {
            let hullRatio = CGFloat(gameBridge.hull) / CGFloat(max(1, gameBridge.maxHull))
            ring.strokeColor = hullRatio > 0.45
                ? SKColor(calibratedRed: 0.35, green: 0.82, blue: 1.0, alpha: 0.45)
                : SKColor(calibratedRed: 1.0, green: 0.48, blue: 0.32, alpha: 0.6)
            ring.setScale(0.92 + hullRatio * 0.18)
        }

        if invulnerabilityRemaining > 0 {
            player.alpha = Int(invulnerabilityRemaining * 30).isMultiple(of: 2) ? 0.35 : 1.0
        } else {
            player.alpha = 1.0
        }

        syncTelemetry()
    }

    private func updateShooting() {
        guard let gameBridge else {
            return
        }

        let input = gameBridge.currentInputState()
        guard input.fire, fireCooldown <= 0 else {
            return
        }

        let modifiers = gameBridge.currentModifiers()
        fireCooldown = modifiers.fireInterval

        let isDual = comboMultiplier >= BalanceSystem.dualShotComboThreshold
        let offsets: [CGFloat] = isDual ? [-8, 8] : [0]

        for offset in offsets {
            let spawnPoint = CGPoint(
                x: player.position.x + cos(player.zRotation) * 26 - sin(player.zRotation) * offset,
                y: player.position.y + sin(player.zRotation) * 26 + cos(player.zRotation) * offset
            )
            spawnPlayerProjectile(
                origin: spawnPoint,
                rotation: player.zRotation,
                damage: modifiers.weaponDamage,
                speed: 620
            )
        }

        spawnMuzzleFlash()
        playSound(named: comboMultiplier >= BalanceSystem.laserAudioComboThreshold ? "sfx_laser.wav" : "sfx_shoot.wav")
    }

    private func updateMiningPulseIfNeeded() {
        guard let gameBridge else {
            return
        }

        guard gameBridge.consumeMiningPulseRequest(), miningPulseCooldown <= 0 else {
            return
        }

        let modifiers = gameBridge.currentModifiers()
        miningPulseCooldown = modifiers.miningPulseCooldown

        let pulse = SKShapeNode(circleOfRadius: 12)
        pulse.name = "effect"
        pulse.strokeColor = SKColor(calibratedRed: 0.32, green: 1.0, blue: 0.92, alpha: 0.9)
        pulse.lineWidth = 2.4
        pulse.fillColor = .clear
        pulse.position = player.position
        pulse.zPosition = 18
        addChild(pulse)

        let targetScale = modifiers.miningPulseRadius / 12
        pulse.run(.sequence([
            .group([
                .scale(to: targetScale, duration: 0.16),
                .fadeOut(withDuration: 0.16),
            ]),
            .removeFromParent(),
        ]))

        for asteroid in asteroidNodes() where asteroid.position.distance(to: player.position) <= modifiers.miningPulseRadius {
            let bonusDamage: Int
            switch asteroid.kind {
            case .basalt, .crystal:
                bonusDamage = modifiers.pulseAsteroidBonusDamage
            case .volatile, .titan:
                bonusDamage = 0
            }
            damageAsteroid(asteroid, by: modifiers.miningPulseDamage + bonusDamage, fromPulse: true)
        }

        for drone in droneNodes() where drone.position.distance(to: player.position) <= modifiers.miningPulseRadius {
            damageDrone(drone, by: 1)
            let knockback = CGVector(dx: drone.position.x - player.position.x, dy: drone.position.y - player.position.y).normalized
            drone.position.x += knockback.dx * 18
            drone.position.y += knockback.dy * 18
        }

        for ore in oreNodes() where ore.position.distance(to: player.position) <= modifiers.miningPulseRadius {
            if let body = ore.physicsBody {
                let direction = CGVector(dx: player.position.x - ore.position.x, dy: player.position.y - ore.position.y).normalized
                body.velocity.dx += direction.dx * 220
                body.velocity.dy += direction.dy * 220
            }
        }

        for salvage in salvageNodes() where salvage.position.distance(to: player.position) <= modifiers.miningPulseRadius {
            if let body = salvage.physicsBody {
                let direction = CGVector(dx: player.position.x - salvage.position.x, dy: player.position.y - salvage.position.y).normalized
                body.velocity.dx += direction.dx * 180
                body.velocity.dy += direction.dy * 180
            }
        }

        bumpScreenShake(7)
        playSound(named: "sfx_laser.wav")
    }

    private func updateDrones(delta: TimeInterval) {
        for drone in droneNodes() {
            if drone.introTimeRemaining > 0 {
                drone.introTimeRemaining = max(0, drone.introTimeRemaining - delta)
                drone.zRotation += CGFloat(delta * 0.35)
                continue
            }

            let vectorToPlayer = CGVector(dx: player.position.x - drone.position.x, dy: player.position.y - drone.position.y)
            let distance = max(1, sqrt(vectorToPlayer.dx * vectorToPlayer.dx + vectorToPlayer.dy * vectorToPlayer.dy))
            let towardPlayer = vectorToPlayer.normalized
            let tangent = CGVector(dx: -towardPlayer.dy, dy: towardPlayer.dx)

            let desiredVelocity: CGVector
            let cooldown: TimeInterval
            let bulletCount: Int
            let spread: CGFloat
            let bulletSpeed: CGFloat
            let bulletDamage: Int
            let response: CGFloat
            let visualRotation: CGFloat

            switch drone.kind {
            case .raider:
                let closingBias: CGFloat = distance > 170 ? 160 : 88
                let strafeBias: CGFloat = distance < 185 ? 122 * drone.behaviorPolarity : 36 * drone.behaviorPolarity
                desiredVelocity = CGVector(
                    dx: towardPlayer.dx * closingBias + tangent.dx * strafeBias,
                    dy: towardPlayer.dy * closingBias + tangent.dy * strafeBias
                )
                cooldown = max(0.78, BalanceSystem.raiderFireCooldown(for: currentDescriptor.wave) - 0.08)
                bulletCount = 1
                spread = 0.06
                bulletSpeed = 360
                bulletDamage = 1
                response = 4.5
                visualRotation = atan2(drone.velocity.dy, drone.velocity.dx)
            case .spinner:
                let orbitDistance: CGFloat = distance < 170 ? -34 : 22
                let orbitVector = CGVector(
                    dx: towardPlayer.dx * orbitDistance + tangent.dx * 172 * drone.behaviorPolarity,
                    dy: towardPlayer.dy * orbitDistance + tangent.dy * 172 * drone.behaviorPolarity
                )
                desiredVelocity = orbitVector
                cooldown = BalanceSystem.spinnerFireCooldown(for: currentDescriptor.wave)
                bulletCount = 3
                spread = 0.28
                bulletSpeed = 318
                bulletDamage = 1
                response = 2.2
                visualRotation = atan2(drone.velocity.dy, drone.velocity.dx) + CGFloat(sin(lastUpdateTime * 4 + Double(drone.attackCycle)) * 0.18)
            case .lancer:
                let standoffDistance: CGFloat = distance < 220 ? -92 : 118
                desiredVelocity = CGVector(
                    dx: towardPlayer.dx * standoffDistance + tangent.dx * 88 * drone.behaviorPolarity,
                    dy: towardPlayer.dy * standoffDistance + tangent.dy * 88 * drone.behaviorPolarity
                )
                cooldown = BalanceSystem.lancerFireCooldown(for: currentDescriptor.wave)
                bulletCount = 2
                spread = 0.12
                bulletSpeed = 405
                bulletDamage = 1
                response = 3.0
                visualRotation = atan2(towardPlayer.dy, towardPlayer.dx)
            case .foreman:
                let maxHull = BalanceSystem.foremanHitPoints(for: currentDescriptor.wave)
                let profile = BalanceSystem.foremanAttackProfile(for: currentDescriptor.wave, hull: drone.hitPoints, maxHull: maxHull)
                if drone.phaseIndex != profile.phase.rawValue {
                    drone.phaseIndex = profile.phase.rawValue
                    announceForemanPhase(profile.phase, at: drone.position)
                }

                let holdingDistance: CGFloat
                switch profile.phase {
                case .phase1:
                    holdingDistance = distance < 240 ? -80 : 80
                case .phase2:
                    holdingDistance = distance < 225 ? -95 : 74
                case .phase3:
                    holdingDistance = distance < 215 ? -118 : 58
                }

                desiredVelocity = CGVector(
                    dx: (towardPlayer.dx * holdingDistance + tangent.dx * 78 * drone.behaviorPolarity) * profile.driftMultiplier,
                    dy: (towardPlayer.dy * holdingDistance + tangent.dy * 78 * drone.behaviorPolarity) * profile.driftMultiplier
                )
                cooldown = profile.cooldown
                bulletCount = profile.volleyCount
                spread = profile.spread
                bulletSpeed = profile.bulletSpeed
                bulletDamage = profile.bulletDamage
                response = 1.45
                visualRotation = atan2(towardPlayer.dy, towardPlayer.dx) + CGFloat(sin(lastUpdateTime * 1.2) * 0.08)
            }

            drone.velocity.dx += (desiredVelocity.dx - drone.velocity.dx) * min(1, CGFloat(delta * response))
            drone.velocity.dy += (desiredVelocity.dy - drone.velocity.dy) * min(1, CGFloat(delta * response))
            drone.position.x += drone.velocity.dx * CGFloat(delta)
            drone.position.y += drone.velocity.dy * CGFloat(delta)
            drone.zRotation = visualRotation

            drone.fireCooldown -= delta
            if drone.fireCooldown <= 0 {
                drone.fireCooldown = cooldown
                if drone.kind == .foreman {
                    let maxHull = BalanceSystem.foremanHitPoints(for: currentDescriptor.wave)
                    let profile = BalanceSystem.foremanAttackProfile(for: currentDescriptor.wave, hull: drone.hitPoints, maxHull: maxHull)
                    fireForemanPattern(from: drone, profile: profile)
                } else {
                    spawnEnemyVolley(from: drone, count: bulletCount, spread: spread, speed: bulletSpeed, damage: bulletDamage)
                }
                if drone.kind == .foreman {
                    let phase = BalanceSystem.foremanPhase(
                        hull: drone.hitPoints,
                        maxHull: BalanceSystem.foremanHitPoints(for: currentDescriptor.wave)
                    )
                    bumpScreenShake(BalanceSystem.foremanAttackProfile(for: currentDescriptor.wave, hull: drone.hitPoints, maxHull: BalanceSystem.foremanHitPoints(for: currentDescriptor.wave)).shake)
                    if phase == .phase3 {
                        spawnProjectileImpact(at: drone.position, color: DroneNode.strokeColor(for: .foreman), scale: 1.6)
                    }
                }
            }
        }
    }

    private func fireForemanPattern(from drone: DroneNode, profile: ForemanAttackProfile) {
        switch profile.phase {
        case .phase1, .phase2:
            spawnEnemyVolley(
                from: drone,
                count: profile.volleyCount,
                spread: profile.spread,
                speed: profile.bulletSpeed,
                damage: profile.bulletDamage
            )
        case .phase3:
            drone.attackCycle += 1
            spawnEnemyVolley(
                from: drone,
                count: 3,
                spread: 0.18,
                speed: profile.bulletSpeed + 36,
                damage: profile.bulletDamage
            )

            let origin = drone.position
            let spinOffset = CGFloat(drone.attackCycle.isMultiple(of: 2) ? 0.0 : 0.32)
            spawnForemanCrossTelegraph(at: origin, baseOffset: spinOffset, duration: 0.24)
            let burstAction = SKAction.run { [weak self] in
                self?.spawnForemanCrossBurst(origin: origin, baseOffset: spinOffset, speed: 290, damage: 1)
            }
            run(.sequence([.wait(forDuration: 0.24), burstAction]))
        }
    }

    private func spawnForemanCrossTelegraph(at origin: CGPoint, baseOffset: CGFloat, duration: TimeInterval) {
        let telegraph = SKNode()
        telegraph.name = "effect"
        telegraph.position = origin
        telegraph.zPosition = 37
        addChild(telegraph)

        playSound(named: "sfx_foreman_telegraph.wav")
        spawnScreenTintFlash(
            color: SKColor(calibratedRed: 1.0, green: 0.44, blue: 0.28, alpha: 1.0),
            alpha: 0.16,
            duration: duration
        )

        let ring = SKShapeNode(circleOfRadius: 20)
        ring.strokeColor = SKColor(calibratedRed: 1.0, green: 0.52, blue: 0.34, alpha: 0.88)
        ring.fillColor = .clear
        ring.lineWidth = 1.8
        ring.glowWidth = 4.4
        telegraph.addChild(ring)

        let spokeLength: CGFloat = 30
        let spokeColor = SKColor(calibratedRed: 1.0, green: 0.68, blue: 0.42, alpha: 0.82)
        let angles: [CGFloat] = [
            baseOffset,
            baseOffset + (.pi / 2),
            baseOffset + .pi,
            baseOffset + (.pi * 1.5),
            baseOffset + (.pi / 4),
            baseOffset + (.pi * 0.75),
            baseOffset + (.pi * 1.25),
            baseOffset + (.pi * 1.75),
        ]

        for angle in angles {
            let spoke = SKShapeNode(rectOf: CGSize(width: spokeLength, height: 2.2), cornerRadius: 1)
            spoke.position = CGPoint(
                x: cos(angle) * 12,
                y: sin(angle) * 12
            )
            spoke.zRotation = angle
            spoke.fillColor = spokeColor
            spoke.strokeColor = .clear
            spoke.alpha = 0.2
            telegraph.addChild(spoke)
            spoke.run(.repeat(.sequence([
                .fadeAlpha(to: 0.9, duration: 0.06),
                .fadeAlpha(to: 0.22, duration: 0.08),
            ]), count: 2))
        }

        let core = SKShapeNode(circleOfRadius: 7)
        core.fillColor = SKColor(calibratedRed: 1.0, green: 0.55, blue: 0.32, alpha: 0.26)
        core.strokeColor = SKColor(calibratedRed: 1.0, green: 0.72, blue: 0.45, alpha: 0.92)
        core.lineWidth = 1.0
        core.glowWidth = 4
        telegraph.addChild(core)

        telegraph.run(.sequence([
            .group([
                .scale(to: 1.2, duration: duration),
                .fadeOut(withDuration: duration),
            ]),
            .removeFromParent(),
        ]))
    }

    private func spawnScreenTintFlash(color: SKColor, alpha: CGFloat, duration: TimeInterval) {
        let tint = SKSpriteNode(color: color, size: CGSize(width: frame.width * 1.6, height: frame.height * 1.6))
        tint.name = "effect"
        tint.zPosition = 310
        tint.alpha = 0
        cameraRig.addChild(tint)
        tint.run(.sequence([
            .fadeAlpha(to: alpha, duration: duration * 0.32),
            .fadeOut(withDuration: duration * 0.68),
            .removeFromParent(),
        ]))
    }

    private func spawnForemanCrossBurst(origin: CGPoint, baseOffset: CGFloat, speed: CGFloat, damage: Int) {
        let angles: [CGFloat] = [
            baseOffset,
            baseOffset + (.pi / 2),
            baseOffset + .pi,
            baseOffset + (.pi * 1.5),
            baseOffset + (.pi / 4),
            baseOffset + (.pi * 0.75),
            baseOffset + (.pi * 1.25),
            baseOffset + (.pi * 1.75),
        ]

        for angle in angles {
            spawnEnemyProjectile(origin: origin, angle: angle, speed: speed, damage: damage, kind: .foreman)
        }
    }

    private func updateLootMagnetism(delta: TimeInterval) {
        guard let modifiers = gameBridge?.currentModifiers() else {
            return
        }

        for ore in oreNodes() {
            let distance = ore.position.distance(to: player.position)
            guard distance <= modifiers.tractorRadius, let body = ore.physicsBody else {
                continue
            }

            let pull = CGVector(dx: player.position.x - ore.position.x, dy: player.position.y - ore.position.y).normalized
            let strength = max(40, modifiers.tractorStrength * (1 - distance / modifiers.tractorRadius))
            body.velocity.dx += pull.dx * strength * CGFloat(delta)
            body.velocity.dy += pull.dy * strength * CGFloat(delta)
        }

        for salvage in salvageNodes() {
            let distance = salvage.position.distance(to: player.position)
            let salvageRadius = modifiers.tractorRadius * modifiers.salvageTractorMultiplier
            guard distance <= salvageRadius, let body = salvage.physicsBody else {
                continue
            }

            let pull = CGVector(dx: player.position.x - salvage.position.x, dy: player.position.y - salvage.position.y).normalized
            let strength = max(32, modifiers.tractorStrength * 0.55 * (1 - distance / max(1, salvageRadius)))
            body.velocity.dx += pull.dx * strength * CGFloat(delta)
            body.velocity.dy += pull.dy * strength * CGFloat(delta)
        }
    }

    private func updateProjectileLifetime(delta: TimeInterval) {
        for node in children.compactMap({ $0 as? ProjectileNode }) {
            node.ttl -= delta
            if node.ttl <= 0 || !expandedFrame(by: 160).contains(node.position) {
                node.removeFromParent()
            }
        }
    }

    private func wrapEntities() {
        wrap(node: player, margin: 28)

        for asteroid in asteroidNodes() {
            wrap(node: asteroid, margin: asteroid.radius + 8)
        }

        for drone in droneNodes() {
            wrap(node: drone, margin: 34)
        }
    }

    private func spawnWave(descriptor: SectorDescriptor) {
        waveReportedClear = false

        var rng = SeededGenerator(seed: runSeed ^ UInt64(descriptor.wave) &* 0x517C_C1B7_2722_0A95)
        let asteroidCount = BalanceSystem.asteroidCount(for: descriptor.wave, isForemanWave: descriptor.isForemanWave)

        for index in 0..<asteroidCount {
            let kind = asteroidKind(for: descriptor.wave, index: index, rng: &rng)
            let radius = asteroidRadius(for: kind, wave: descriptor.wave, using: &rng)

            let asteroidSeed = rng.next()
            let asteroid = AsteroidNode(
                kind: kind,
                radius: radius,
                hitPoints: hitPoints(for: kind, wave: descriptor.wave),
                seed: asteroidSeed,
                texture: texture(for: kind, radius: radius, seed: asteroidSeed)
            )
            asteroid.position = spawnPointOnEdge(margin: radius + 20, using: &rng)

            let angle = CGFloat.random(in: 0...(2 * .pi), using: &rng)
            let speed = CGFloat(Double.random(in: 48...126, using: &rng) * BalanceSystem.asteroidSpeedMultiplier(for: descriptor.wave))
            asteroid.physicsBody?.velocity = CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed)
            asteroid.physicsBody?.angularVelocity = CGFloat.random(in: -1.2...1.2, using: &rng)
            addChild(asteroid)
        }

        if descriptor.isForemanWave {
            let foreman = DroneNode(
                kind: .foreman,
                texture: loadTexture(named: "enemy_tank"),
                hitPoints: BalanceSystem.foremanHitPoints(for: descriptor.wave)
            )
            foreman.behaviorPolarity = rng.next().isMultiple(of: 2) ? 1 : -1
            let foremanTarget = CGPoint(x: frame.midX, y: frame.maxY - 110)
            foreman.position = CGPoint(x: frame.midX, y: frame.maxY + 140)
            foreman.introTimeRemaining = 1.2
            foreman.fireCooldown = BalanceSystem.foremanFireCooldown(for: descriptor.wave) + 0.25
            addChild(foreman)
            foreman.run(.move(to: foremanTarget, duration: 1.05))
            spawnForemanArrivalPresentation(at: foremanTarget)

            for _ in 0..<BalanceSystem.foremanEscortCount(for: descriptor.wave) {
                let escort = DroneNode(
                    kind: .raider,
                    texture: loadTexture(named: "enemy_scout"),
                    hitPoints: 3 + descriptor.wave / 4
                )
                escort.behaviorPolarity = rng.next().isMultiple(of: 2) ? 1 : -1
                escort.position = spawnPointOnEdge(margin: 30, using: &rng)
                escort.fireCooldown = Double.random(in: 0.9...1.5, using: &rng)
                addChild(escort)
            }
        } else {
            let droneCount = BalanceSystem.regularDroneCount(for: descriptor.wave)
            for index in 0..<droneCount {
                let kind: DroneKind
                if descriptor.wave >= 7, index == 0 {
                    kind = .lancer
                } else if descriptor.wave >= 9, index.isMultiple(of: 3) {
                    kind = .spinner
                } else if descriptor.wave >= 6 && index.isMultiple(of: 2) {
                    kind = .spinner
                } else {
                    kind = .raider
                }
                let drone = DroneNode(
                    kind: kind,
                    texture: texture(for: kind),
                    hitPoints: {
                        switch kind {
                        case .raider:
                            return 3 + descriptor.wave / 5
                        case .spinner:
                            return 4 + descriptor.wave / 4
                        case .lancer:
                            return 5 + descriptor.wave / 4
                        case .foreman:
                            return BalanceSystem.foremanHitPoints(for: descriptor.wave)
                        }
                    }()
                )
                drone.behaviorPolarity = rng.next().isMultiple(of: 2) ? 1 : -1
                drone.position = spawnPointOnEdge(margin: 30, using: &rng)
                drone.fireCooldown = Double.random(in: 0.8...1.55, using: &rng)
                addChild(drone)
            }
        }
    }

    private func asteroidKind<T: RandomNumberGenerator>(for wave: Int, index: Int, rng: inout T) -> AsteroidKind {
        if wave >= 10, wave.isMultiple(of: 5), index == 0 {
            return .titan
        }

        let roll = Double.random(in: 0...1, using: &rng)
        if wave >= 8 && roll < 0.12 {
            return .titan
        }
        if wave >= 5 && roll < 0.28 {
            return .volatile
        }
        if roll < 0.62 {
            return .crystal
        }
        return .basalt
    }

    private func hitPoints(for kind: AsteroidKind, wave: Int) -> Int {
        switch kind {
        case .basalt:
            return 2 + wave / 7
        case .crystal:
            return 2 + wave / 5
        case .volatile:
            return 3 + wave / 5
        case .titan:
            return 5 + wave / 4
        }
    }

    private func asteroidRadius<T: RandomNumberGenerator>(for kind: AsteroidKind, wave: Int, using rng: inout T) -> CGFloat {
        let roll = Double.random(in: 0...1, using: &rng)

        switch kind {
        case .basalt:
            let tier: ClosedRange<CGFloat>
            switch wave {
            case 1:
                tier = roll < 0.72 ? 20...23 : 26...29
            case 2:
                if roll < 0.38 {
                    tier = 20...23
                } else if roll < 0.9 {
                    tier = 26...30
                } else {
                    tier = 33...35
                }
            case 3 ... 4:
                if roll < 0.2 {
                    tier = 20...23
                } else if roll < 0.72 {
                    tier = 26...30
                } else {
                    tier = 33...36
                }
            default:
                if roll < 0.12 {
                    tier = 20...23
                } else if roll < 0.48 {
                    tier = 26...30
                } else if roll < 0.84 {
                    tier = 33...36
                } else {
                    tier = 38...42
                }
            }
            return CGFloat.random(in: tier, using: &rng)
        case .crystal:
            let tier: ClosedRange<CGFloat>
            switch wave {
            case 1 ... 2:
                tier = roll < 0.58 ? 19...22 : 25...28
            case 3 ... 4:
                tier = roll < 0.32 ? 19...22 : 25...29
            default:
                tier = roll < 0.18 ? 19...22 : 25...29
            }
            return CGFloat.random(in: tier, using: &rng)
        case .volatile:
            let tier: ClosedRange<CGFloat>
            if wave < 7 {
                tier = roll < 0.62 ? 21...24 : 27...30
            } else {
                tier = roll < 0.35 ? 21...24 : 27...31
            }
            return CGFloat.random(in: tier, using: &rng)
        case .titan:
            let tier: ClosedRange<CGFloat> = wave < 10 || roll < 0.46 ? 34...40 : 41...47
            return CGFloat.random(in: tier, using: &rng)
        }
    }

    private func spawnPlayerProjectile(origin: CGPoint, rotation: CGFloat, damage: Int, speed: CGFloat) {
        let projectile = ProjectileNode(
            color: SKColor(calibratedRed: 0.39, green: 1.0, blue: 0.95, alpha: 1.0),
            damage: damage,
            ttl: 1.5,
            friendly: true,
            contact: PhysicsCategory.asteroid | PhysicsCategory.drone
        )
        projectile.position = origin
        projectile.zRotation = rotation
        projectile.physicsBody?.velocity = CGVector(
            dx: cos(rotation) * speed + playerVelocity.dx * 0.24,
            dy: sin(rotation) * speed + playerVelocity.dy * 0.24
        )
        playerVelocity.dx -= cos(rotation) * 7
        playerVelocity.dy -= sin(rotation) * 7
        bumpScreenShake(1.3)
        addChild(projectile)
    }

    private func spawnEnemyVolley(from drone: DroneNode, count: Int, spread: CGFloat, speed: CGFloat, damage: Int) {
        let baseAngle = atan2(player.position.y - drone.position.y, player.position.x - drone.position.x)
        let start = baseAngle - spread * 0.5
        let step = count > 1 ? spread / CGFloat(count - 1) : 0

        for index in 0..<count {
            let angle = start + CGFloat(index) * step
            spawnEnemyProjectile(origin: drone.position, angle: angle, speed: speed, damage: damage, kind: drone.kind)
        }
    }

    private func spawnEnemyProjectile(origin: CGPoint, angle: CGFloat, speed: CGFloat, damage: Int, kind: DroneKind) {
        let projectile = ProjectileNode(
            color: projectileColor(for: kind),
            damage: damage,
            ttl: 2.2,
            friendly: false,
            contact: PhysicsCategory.player
        )
        projectile.position = origin
        projectile.zRotation = angle
        projectile.physicsBody?.velocity = CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed)
        addChild(projectile)
    }

    private func projectileColor(for kind: DroneKind) -> SKColor {
        switch kind {
        case .raider:
            return SKColor(calibratedRed: 1.0, green: 0.58, blue: 0.34, alpha: 1.0)
        case .spinner:
            return SKColor(calibratedRed: 0.92, green: 0.46, blue: 1.0, alpha: 1.0)
        case .lancer:
            return SKColor(calibratedRed: 0.48, green: 0.84, blue: 1.0, alpha: 1.0)
        case .foreman:
            return SKColor(calibratedRed: 1.0, green: 0.74, blue: 0.34, alpha: 1.0)
        }
    }

    private func damageAsteroid(_ asteroid: AsteroidNode, by amount: Int, fromPulse: Bool) {
        asteroid.hitPoints -= amount
        if asteroid.hitPoints > 0 {
            asteroid.run(.sequence([
                .fadeAlpha(to: 0.35, duration: 0.05),
                .fadeAlpha(to: 1.0, duration: 0.08),
            ]))
            spawnSparkBurst(at: asteroid.position, color: AsteroidNode.strokeColor(for: asteroid.kind), count: 4)
            return
        }

        let position = asteroid.position
        let velocity = asteroid.physicsBody?.velocity ?? .zero
        let radius = asteroid.radius
        let kind = asteroid.kind
        let resourceKind = ResourceSystem.kind(for: kind, wave: currentDescriptor.wave)
        asteroid.removeFromParent()

        switch kind {
        case .basalt:
            award(baseScore: 24, comboBehavior: .increase)
            spawnResources(
                at: position,
                count: ResourceSystem.dropCount(for: kind, fromPulse: fromPulse),
                resourceKind: resourceKind,
                seed: UInt64(abs(Int(position.x * 13 + position.y * 7)))
            )
        case .crystal:
            award(baseScore: 72, comboBehavior: .increase)
            spawnResources(
                at: position,
                count: ResourceSystem.dropCount(for: kind, fromPulse: fromPulse),
                resourceKind: resourceKind,
                seed: UInt64(abs(Int(position.x + position.y)))
            )
        case .volatile:
            award(baseScore: 68, comboBehavior: .increase)
            spawnResources(
                at: position,
                count: ResourceSystem.dropCount(for: kind, fromPulse: fromPulse),
                resourceKind: resourceKind,
                seed: UInt64(abs(Int(position.x * 5 - position.y * 11)))
            )
            triggerVolatileExplosion(at: position, radius: 118)
        case .titan:
            award(baseScore: 110, comboBehavior: .increase)
            spawnResources(
                at: position,
                count: ResourceSystem.dropCount(for: kind, fromPulse: fromPulse),
                resourceKind: resourceKind,
                seed: UInt64(abs(Int(position.x - position.y)))
            )
            spawnTitanFragments(at: position, velocity: velocity, radius: radius)
        }

        spawnBreakLabel(for: resourceKind, at: position)
        spawnImpactShockwave(
            at: position,
            color: flashColor(for: resourceKind),
            radius: kind == .titan ? 70 : (kind == .volatile ? 54 : 44),
            lineWidth: kind == .titan ? 2.6 : 2.0
        )
        spawnExplosionBurst(
            at: position,
            color: AsteroidNode.strokeColor(for: kind),
            count: kind == .titan ? 11 : 7,
            texture: fragmentTexture(for: kind)
        )
        bumpScreenShake(kind == .titan ? 16 : 10)
        playSound(named: "sfx_explosion.wav")
    }

    private func damageDrone(_ drone: DroneNode, by amount: Int) {
        let appliedDamage: Int
        if drone.kind == .foreman, let modifiers = gameBridge?.currentModifiers() {
            appliedDamage = max(amount, Int((Double(amount) * modifiers.bossDamageMultiplier).rounded(.up)))
        } else {
            appliedDamage = amount
        }

        drone.hitPoints -= appliedDamage
        if drone.hitPoints > 0 {
            drone.run(.sequence([
                .fadeAlpha(to: 0.35, duration: 0.05),
                .fadeAlpha(to: 1.0, duration: 0.09),
            ]))
            spawnSparkBurst(at: drone.position, color: DroneNode.strokeColor(for: drone.kind), count: 5)
            return
        }

        let position = drone.position
        let kind = drone.kind
        drone.removeFromParent()

        let score: Int
        switch kind {
        case .raider:
            score = 120
        case .spinner:
            score = 160
        case .lancer:
            score = 240
        case .foreman:
            score = 720
        }

        if kind == .foreman {
            award(baseScore: score, comboBehavior: .increase, status: "Foreman core destabilized. Salvage the wreck.")
            maybeDropSalvage(at: position, guarantee: true)
            spawnForemanDeathSequence(at: position)
            syncTelemetry()
            playSound(named: "sfx_explosion.wav")
            return
        }

        award(baseScore: score, comboBehavior: .increase)
        maybeDropSalvage(at: position, guarantee: false)
        spawnImpactShockwave(
            at: position,
            color: DroneNode.strokeColor(for: kind),
            radius: 42,
            lineWidth: 2.0
        )
        if kind == .spinner {
            spawnSpinnerDeathBurst(at: position)
        } else {
            spawnExplosionBurst(at: position, color: DroneNode.strokeColor(for: kind), count: kind == .lancer ? 10 : 8)
        }
        bumpScreenShake(8)
        playSound(named: "sfx_explosion.wav")
    }

    private func spawnSpinnerDeathBurst(at position: CGPoint) {
        spawnExplosionBurst(
            at: position,
            color: DroneNode.strokeColor(for: .spinner),
            count: 9,
            texture: loadTexture(named: "spinner_wing_fragment")
        )
        spawnPixelLabel(
            text: "SHRED",
            color: SKColor(calibratedRed: 0.96, green: 0.58, blue: 1.0, alpha: 0.98),
            at: position,
            cellSize: 3.8,
            yOffset: 18,
            rise: 28
        )
    }

    private func spawnForemanArrivalPresentation(at position: CGPoint) {
        spawnBossBanner(text: "FOREMAN", tint: SKColor(calibratedRed: 1.0, green: 0.77, blue: 0.34, alpha: 1.0))
        spawnImpactShockwave(
            at: position,
            color: SKColor(calibratedRed: 1.0, green: 0.77, blue: 0.34, alpha: 0.94),
            radius: 128,
            lineWidth: 3.0
        )
        spawnProjectileImpact(at: position, color: SKColor(calibratedRed: 1.0, green: 0.77, blue: 0.34, alpha: 0.94), scale: 1.8)
        gameBridge?.grant(status: "Foreman entering sector. Break the command hull.")
        bumpScreenShake(11)
    }

    private func spawnForemanDeathSequence(at position: CGPoint) {
        spawnBossBanner(text: "CORE DOWN", tint: SKColor(calibratedRed: 1.0, green: 0.46, blue: 0.3, alpha: 1.0))
        spawnImpactShockwave(
            at: position,
            color: SKColor(calibratedRed: 1.0, green: 0.52, blue: 0.34, alpha: 0.96),
            radius: 168,
            lineWidth: 3.6
        )
        spawnExplosionBurst(at: position, color: DroneNode.strokeColor(for: .foreman), count: 20)
        spawnSparkBurst(at: position, color: SKColor(calibratedRed: 1.0, green: 0.82, blue: 0.38, alpha: 1.0), count: 14)
        bumpScreenShake(24)

        spawnResources(
            at: position,
            count: 4,
            resourceKind: .rareGems,
            seed: UInt64(abs(Int(position.x * 19 + position.y * 37)))
        )

        clearEnemyProjectiles()
        collapseEscortDrones(around: position)
    }

    private func announceForemanPhase(_ phase: ForemanPhase, at position: CGPoint) {
        let tint: SKColor
        let status: String

        switch phase {
        case .phase1:
            return
        case .phase2:
            tint = SKColor(calibratedRed: 1.0, green: 0.68, blue: 0.28, alpha: 1.0)
            status = "Foreman overclocked its broadside batteries."
        case .phase3:
            tint = SKColor(calibratedRed: 1.0, green: 0.44, blue: 0.3, alpha: 1.0)
            status = "Foreman breached. Final weapons surge incoming."
        }

        spawnBossBanner(text: phase.label, tint: tint)
        spawnImpactShockwave(at: position, color: tint.withAlphaComponent(0.94), radius: 112, lineWidth: 2.8)
        gameBridge?.grant(status: status)
        clearEnemyProjectiles()
        bumpScreenShake(phase == .phase3 ? 14 : 10)
    }

    private func clearEnemyProjectiles() {
        for projectile in children.compactMap({ $0 as? ProjectileNode }) where !projectile.friendly {
            projectile.removeFromParent()
        }
    }

    private func collapseEscortDrones(around position: CGPoint) {
        var delay: TimeInterval = 0.05
        for drone in droneNodes() where drone.kind != .foreman {
            let collapsePosition = drone.position
            let color = DroneNode.strokeColor(for: drone.kind)
            drone.removeFromParent()

            let trigger = SKAction.run { [weak self] in
                self?.spawnExplosionBurst(at: collapsePosition, color: color, count: 7)
                self?.spawnSparkBurst(at: collapsePosition, color: color, count: 5)
            }
            run(.sequence([.wait(forDuration: delay), trigger]))
            delay += 0.08
        }
    }

    private func spawnBossBanner(text: String, tint: SKColor) {
        let banner = SKNode()
        banner.name = "effect"
        banner.zPosition = 320
        banner.position = CGPoint(x: 0, y: frame.height * 0.32)

        let backing = SKShapeNode(
            rectOf: CGSize(width: max(240, CGFloat(text.count) * 28), height: 46),
            cornerRadius: 6
        )
        backing.fillColor = SKColor(calibratedWhite: 0.02, alpha: 0.82)
        backing.strokeColor = tint.withAlphaComponent(0.68)
        backing.lineWidth = 1.6
        backing.glowWidth = 4
        banner.addChild(backing)

        let label = PixelWordNode(text: text, color: tint, cellSize: 4.8)
        banner.addChild(label)

        cameraRig.addChild(banner)
        banner.alpha = 0
        banner.setScale(0.86)
        banner.run(.sequence([
            .group([
                .fadeAlpha(to: 1.0, duration: 0.08),
                .scale(to: 1.0, duration: 0.08),
            ]),
            .wait(forDuration: 0.5),
            .group([
                .fadeOut(withDuration: 0.18),
                .scale(to: 1.08, duration: 0.18),
            ]),
            .removeFromParent(),
        ]))
    }

    private func spawnProjectileImpact(at position: CGPoint, color: SKColor, scale: CGFloat) {
        let flash = SKShapeNode(circleOfRadius: 5 * scale)
        flash.name = "effect"
        flash.position = position
        flash.zPosition = 42
        flash.fillColor = color.withAlphaComponent(0.28)
        flash.strokeColor = color
        flash.lineWidth = 1.2
        flash.glowWidth = 4
        addChild(flash)
        flash.run(.sequence([
            .group([
                .scale(to: 1.8, duration: 0.08),
                .fadeOut(withDuration: 0.08),
            ]),
            .removeFromParent(),
        ]))

        spawnSparkBurst(at: position, color: color, count: Int(4 * scale.rounded(.up)))
        bumpScreenShake(1.6 * scale)
    }

    private func triggerVolatileExplosion(at position: CGPoint, radius: CGFloat) {
        let ring = SKShapeNode(circleOfRadius: 12)
        ring.name = "effect"
        ring.position = position
        ring.zPosition = 18
        ring.strokeColor = SKColor(calibratedRed: 1.0, green: 0.56, blue: 0.22, alpha: 0.85)
        ring.lineWidth = 2.2
        ring.fillColor = .clear
        addChild(ring)
        ring.run(.sequence([
            .group([
                .scale(to: radius / 12, duration: 0.18),
                .fadeOut(withDuration: 0.18),
            ]),
            .removeFromParent(),
        ]))

        for asteroid in asteroidNodes() where asteroid.position.distance(to: position) <= radius {
            damageAsteroid(asteroid, by: 2, fromPulse: true)
        }

        for drone in droneNodes() where drone.position.distance(to: position) <= radius {
            damageDrone(drone, by: 2)
        }

        if player.position.distance(to: position) <= radius {
            playerTookHit()
        }
    }

    private func spawnTitanFragments(at position: CGPoint, velocity: CGVector, radius: CGFloat) {
        guard radius > 24 else {
            return
        }

        var rng = SeededGenerator(seed: UInt64(abs(Int(position.x * 31 + position.y * 17))))
        for index in 0..<2 {
            let fragmentKind: AsteroidKind = index.isMultiple(of: 2) ? .basalt : .crystal
            let fragmentSeed = rng.next()
            let fragment = AsteroidNode(
                kind: fragmentKind,
                radius: radius * 0.55,
                hitPoints: 2,
                seed: fragmentSeed,
                texture: texture(for: fragmentKind, radius: radius * 0.55, seed: fragmentSeed)
            )
            fragment.position = position
            let angle = CGFloat(index) * .pi + CGFloat.random(in: -0.35...0.35, using: &rng)
            fragment.physicsBody?.velocity = CGVector(
                dx: velocity.dx * 0.35 + cos(angle) * 120,
                dy: velocity.dy * 0.35 + sin(angle) * 120
            )
            fragment.physicsBody?.angularVelocity = CGFloat.random(in: -1.4...1.4, using: &rng)
            addChild(fragment)
        }
    }

    private func spawnResources(at position: CGPoint, count: Int, resourceKind: ResourceKind, seed: UInt64) {
        var rng = SeededGenerator(seed: seed == 0 ? 0x7712 : seed)
        for _ in 0..<count {
            let ore = OreShardNode(
                texture: loadTexture(named: resourceKind.spriteName),
                resourceKind: resourceKind,
                oreValue: ResourceSystem.oreValue(for: resourceKind, wave: currentDescriptor.wave),
                scoreValue: ResourceSystem.scoreValue(for: resourceKind, wave: currentDescriptor.wave),
                bob: CGFloat.random(in: 0...(2 * .pi), using: &rng)
            )
            ore.position = position
            let angle = CGFloat.random(in: 0...(2 * .pi), using: &rng)
            let speed = CGFloat.random(in: 80...190, using: &rng)
            ore.physicsBody?.velocity = CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed)
            addChild(ore)
        }

        if resourceKind == .crystalShards || resourceKind == .rareGems {
            spawnPickupPulse(at: position, color: flashColor(for: resourceKind), radius: resourceKind == .rareGems ? 34 : 28)
        }
    }

    private func maybeDropSalvage(at position: CGPoint, guarantee: Bool) {
        let roll = Double.random(in: 0...1)
        let dropChance = BalanceSystem.salvageDropChance(for: currentDescriptor.wave)
        guard guarantee || roll < dropChance else {
            return
        }

        let kind: SalvageKind
        if guarantee {
            kind = .shield
        } else {
            let scaledRoll = min(0.999, roll / max(dropChance, 0.001))
            if scaledRoll < 0.18 {
                kind = .afterburner
            } else if scaledRoll < 0.52 {
                kind = .shield
            } else {
                kind = .oreCache
            }
        }

        let salvage = SalvageNode(kind: kind, texture: texture(for: kind), bob: CGFloat.random(in: 0...(2 * .pi)))
        salvage.position = position
        let angle = CGFloat.random(in: 0...(2 * .pi))
        let speed = CGFloat.random(in: 50...120)
        salvage.physicsBody?.velocity = CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed)
        addChild(salvage)
        spawnPickupPulse(at: position, color: salvageColor(for: kind), radius: guarantee ? 30 : 24)
    }

    private func collectOre(_ ore: OreShardNode) {
        let position = ore.position
        let bonusOre = gameBridge?.currentModifiers().miningYieldBonus ?? 0
        let payout = ore.oreValue + bonusOre
        ore.removeFromParent()
        gameBridge?.collectResource(ore.resourceKind)
        award(baseScore: ore.scoreValue + bonusOre * 4, ore: payout, comboBehavior: .sustain)
        spawnPickupPulse(at: position, color: flashColor(for: ore.resourceKind), radius: ore.resourceKind == .rareGems ? 26 : 20)
        playSound(named: "sfx_pickup.wav")
    }

    private func collectSalvage(_ salvage: SalvageNode) {
        guard let gameBridge else {
            return
        }

        let position = salvage.position
        salvage.removeFromParent()
        gameBridge.collectSalvage(salvage.kind)

        switch salvage.kind {
        case .shield:
            shieldCharges = min(gameBridge.currentModifiers().shieldCapacity, shieldCharges + 1)
            gameBridge.grant(score: 95, status: "Shield lattice recovered.")
        case .oreCache:
            award(
                baseScore: BalanceSystem.oreCacheScorePayout(for: currentDescriptor.wave),
                ore: BalanceSystem.oreCacheOrePayout(for: currentDescriptor.wave),
                comboBehavior: .sustain,
                status: "Salvage cache cracked."
            )
        case .afterburner:
            boostEnergy = 1.0
            gameBridge.grant(score: 90, status: "Afterburner cells refilled.")
        }

        spawnSalvageCollectEffect(for: salvage.kind, at: position)
        syncTelemetry()
        playSound(named: "sfx_pickup.wav")
    }

    private func playerTookHit() {
        guard let gameBridge, invulnerabilityRemaining <= 0 else {
            return
        }

        if shieldCharges > 0 {
            shieldCharges -= 1
            invulnerabilityRemaining = 0.45
            bumpScreenShake(8)
            gameBridge.grant(status: "Shield lattice absorbed the impact.")
            syncTelemetry()
            playSound(named: "sfx_player_hit.wav")
            return
        }

        let preImpactLives = gameBridge.lives
        invulnerabilityRemaining = 1.0
        gameBridge.applyPlayerDamage(1)
        positionPlayerForWaveStart()
        bumpScreenShake(preImpactLives == gameBridge.lives ? 10 : 16)
        spawnExplosionBurst(at: player.position, color: SKColor(calibratedRed: 1.0, green: 0.52, blue: 0.36, alpha: 1.0), count: 8)
        playSound(named: "sfx_player_hit.wav")

        if gameBridge.phase == .gameOver {
            clearEncounterNodes()
        }
    }

    private func award(baseScore: Int, ore: Int = 0, comboBehavior: ComboBehavior, status: String? = nil) {
        guard let gameBridge else {
            return
        }

        var awardedScore = baseScore
        let comboWindow = gameBridge.currentModifiers().comboWindow

        switch comboBehavior {
        case .none:
            break
        case .sustain:
            if comboTimer > 0 {
                comboTimer = min(comboWindow, comboTimer + comboWindow * 0.22)
                awardedScore = Int((Double(baseScore) * BalanceSystem.comboScoreMultiplier(for: comboMultiplier)).rounded())
            }
        case .increase:
            if comboTimer > 0 {
                comboMultiplier = min(comboMultiplier + 1, BalanceSystem.maxComboMultiplier)
            } else {
                comboMultiplier = 1
            }
            comboTimer = comboWindow
            peakCombo = max(peakCombo, comboMultiplier)
            awardedScore = Int((Double(baseScore) * BalanceSystem.comboScoreMultiplier(for: comboMultiplier)).rounded())
        }

        gameBridge.grant(score: awardedScore, ore: ore, status: status)
        syncTelemetry()
    }

    private func syncTelemetry() {
        gameBridge?.syncCombatTelemetry(
            comboMultiplier: comboMultiplier,
            peakCombo: peakCombo,
            shieldCharges: shieldCharges,
            boostEnergy: boostEnergy
        )

        if let foreman = droneNodes().first(where: { $0.kind == .foreman }) {
            let maxHull = BalanceSystem.foremanHitPoints(for: currentDescriptor.wave)
            gameBridge?.syncBossTelemetry(
                name: "FOREMAN",
                hull: max(0, foreman.hitPoints),
                maxHull: maxHull,
                phase: BalanceSystem.foremanPhase(hull: foreman.hitPoints, maxHull: maxHull).rawValue
            )
        } else {
            gameBridge?.syncBossTelemetry(name: nil, hull: 0, maxHull: 0, phase: 0)
        }
    }

    private func spawnEngineTrail(boosting: Bool) {
        let trail = SKShapeNode(rectOf: CGSize(width: boosting ? 11 : 7, height: boosting ? 5 : 3), cornerRadius: 1.5)
        trail.name = "trail"
        trail.fillColor = boosting
            ? SKColor(calibratedRed: 1.0, green: 0.75, blue: 0.26, alpha: 0.95)
            : SKColor(calibratedRed: 0.44, green: 1.0, blue: 0.94, alpha: 0.88)
        trail.strokeColor = .clear
        trail.position = CGPoint(x: -18, y: 0)
        trail.zRotation = .pi
        trail.alpha = 0.95
        player.addChild(trail)
        trail.run(.sequence([.fadeOut(withDuration: boosting ? 0.12 : 0.08), .removeFromParent()]))
    }

    private func spawnMuzzleFlash() {
        let flash = SKShapeNode(circleOfRadius: 6)
        flash.name = "flash"
        flash.fillColor = SKColor(calibratedRed: 0.56, green: 1.0, blue: 0.96, alpha: 0.88)
        flash.strokeColor = .clear
        flash.position = CGPoint(x: 22, y: 0)
        player.addChild(flash)
        flash.run(.sequence([.fadeOut(withDuration: 0.06), .removeFromParent()]))
    }

    private func spawnSparkBurst(at position: CGPoint, color: SKColor, count: Int) {
        var rng = SeededGenerator(seed: UInt64(abs(Int(position.x * 11 + position.y * 19 + CGFloat(count)))))
        for _ in 0..<count {
            let spark = SKShapeNode(rectOf: CGSize(width: 4, height: 1.4), cornerRadius: 0.4)
            spark.name = "effect"
            spark.position = position
            spark.zPosition = 36
            spark.fillColor = color
            spark.strokeColor = .clear
            addChild(spark)

            let angle = CGFloat.random(in: 0...(2 * .pi), using: &rng)
            let distance = CGFloat.random(in: 14...34, using: &rng)
            let move = SKAction.moveBy(x: cos(angle) * distance, y: sin(angle) * distance, duration: 0.16)
            spark.run(.sequence([.group([move, .fadeOut(withDuration: 0.16)]), .removeFromParent()]))
        }
    }

    private func spawnExplosionBurst(at position: CGPoint, color: SKColor, count: Int, texture: SKTexture? = nil) {
        var rng = SeededGenerator(seed: UInt64(abs(Int(position.x * 41 + position.y * 17 + CGFloat(count)))))

        let coreFlash = SKShapeNode(circleOfRadius: 9)
        coreFlash.name = "effect"
        coreFlash.position = position
        coreFlash.zPosition = 39
        coreFlash.fillColor = color.withAlphaComponent(0.26)
        coreFlash.strokeColor = color.withAlphaComponent(0.82)
        coreFlash.lineWidth = 1.4
        coreFlash.glowWidth = 6
        addChild(coreFlash)
        coreFlash.run(.sequence([
            .group([
                .scale(to: 2.4, duration: 0.14),
                .fadeOut(withDuration: 0.14),
            ]),
            .removeFromParent(),
        ]))

        for _ in 0..<count {
            let angle = CGFloat.random(in: 0...(2 * .pi), using: &rng)
            let distance = CGFloat.random(in: 24...84, using: &rng)

            if let texture {
                let fragment = SKSpriteNode(texture: texture)
                fragment.name = "effect"
                fragment.position = position
                fragment.zPosition = 38
                let size = CGFloat.random(in: 16...24, using: &rng)
                fragment.size = CGSize(width: size, height: size)
                fragment.alpha = 0.95
                fragment.zRotation = CGFloat.random(in: 0...(2 * .pi), using: &rng)
                addChild(fragment)

                let move = SKAction.moveBy(x: cos(angle) * distance, y: sin(angle) * distance, duration: 0.22)
                let spin = SKAction.rotate(byAngle: CGFloat.random(in: -0.8...0.8, using: &rng), duration: 0.22)
                let scale = SKAction.sequence([.scale(to: 1.06, duration: 0.05), .scale(to: 0.84, duration: 0.17)])
                fragment.run(.sequence([.group([move, spin, scale, .fadeOut(withDuration: 0.22)]), .removeFromParent()]))
                continue
            }

            let fragment = SKShapeNode(rectOf: CGSize(width: 7, height: 2), cornerRadius: 0.8)
            fragment.name = "effect"
            fragment.position = position
            fragment.zPosition = 38
            fragment.fillColor = color
            fragment.strokeColor = .clear
            fragment.zRotation = CGFloat.random(in: 0...(2 * .pi), using: &rng)
            addChild(fragment)

            let move = SKAction.moveBy(x: cos(angle) * distance, y: sin(angle) * distance, duration: 0.22)
            fragment.run(.sequence([.group([move, .fadeOut(withDuration: 0.22)]), .removeFromParent()]))
        }
    }

    private func spawnBreakLabel(for resourceKind: ResourceKind, at position: CGPoint) {
        spawnPixelLabel(
            text: resourceKind.flashLabel,
            color: flashColor(for: resourceKind),
            at: position,
            cellSize: resourceKind == .rareGems ? 4.5 : 3.9,
            yOffset: 20,
            rise: 32
        )
    }

    private func flashColor(for resourceKind: ResourceKind) -> SKColor {
        switch resourceKind {
        case .ironOre:
            return SKColor(calibratedRed: 0.88, green: 0.92, blue: 0.98, alpha: 0.95)
        case .copperOre:
            return SKColor(calibratedRed: 1.0, green: 0.72, blue: 0.43, alpha: 0.95)
        case .goldOre:
            return SKColor(calibratedRed: 1.0, green: 0.86, blue: 0.36, alpha: 0.95)
        case .crystalShards:
            return SKColor(calibratedRed: 0.49, green: 0.93, blue: 1.0, alpha: 0.95)
        case .rareGems:
            return SKColor(calibratedRed: 0.98, green: 0.56, blue: 1.0, alpha: 0.98)
        }
    }

    private func spawnPixelLabel(text: String, color: SKColor, at position: CGPoint, cellSize: CGFloat, yOffset: CGFloat, rise: CGFloat) {
        let flash = PixelWordNode(text: text, color: color, cellSize: cellSize)
        flash.name = "effect"
        flash.position = CGPoint(x: position.x, y: position.y + yOffset)
        flash.zPosition = 44
        flash.alpha = 0
        flash.setScale(0.62)

        let plate = SKShapeNode(
            rectOf: CGSize(
                width: flash.pixelSize.width + cellSize * 3.2,
                height: flash.pixelSize.height + cellSize * 1.8
            ),
            cornerRadius: max(2, cellSize * 0.35)
        )
        plate.fillColor = SKColor(calibratedWhite: 0.03, alpha: 0.58)
        plate.strokeColor = color.withAlphaComponent(0.24)
        plate.lineWidth = 1.0
        plate.glowWidth = 1.4
        plate.zPosition = -2
        flash.addChild(plate)
        addChild(flash)

        let riseAction = SKAction.moveBy(x: 0, y: rise, duration: 0.46)
        let popIn = SKAction.group([
            .fadeAlpha(to: 1.0, duration: 0.05),
            .scale(to: 1.0, duration: 0.08),
        ])
        let settle = SKAction.scale(to: 0.94, duration: 0.08)
        let popOut = SKAction.group([
            .fadeOut(withDuration: 0.16),
            .scale(to: 1.12, duration: 0.16),
        ])
        flash.run(.sequence([
            .group([
                riseAction,
                .sequence([popIn, settle, .wait(forDuration: 0.12), popOut]),
            ]),
            .removeFromParent(),
        ]))
    }

    private func spawnPickupPulse(at position: CGPoint, color: SKColor, radius: CGFloat) {
        let baseRadius = max(8, radius * 0.34)
        let ring = SKShapeNode(circleOfRadius: baseRadius)
        ring.name = "effect"
        ring.position = position
        ring.zPosition = 24
        ring.strokeColor = color.withAlphaComponent(0.88)
        ring.fillColor = color.withAlphaComponent(0.12)
        ring.lineWidth = 1.8
        ring.glowWidth = 4.2
        addChild(ring)
        ring.run(.sequence([
            .group([
                .scale(to: radius / baseRadius, duration: 0.2),
                .fadeOut(withDuration: 0.2),
            ]),
            .removeFromParent(),
        ]))

        spawnSparkBurst(at: position, color: color, count: 5)
    }

    private func spawnImpactShockwave(at position: CGPoint, color: SKColor, radius: CGFloat, lineWidth: CGFloat) {
        let baseRadius = max(10, radius * 0.22)
        let ring = SKShapeNode(circleOfRadius: baseRadius)
        ring.name = "effect"
        ring.position = position
        ring.zPosition = 20
        ring.strokeColor = color.withAlphaComponent(0.84)
        ring.fillColor = .clear
        ring.lineWidth = lineWidth
        ring.glowWidth = 5.4
        addChild(ring)
        ring.run(.sequence([
            .group([
                .scale(to: radius / baseRadius, duration: 0.18),
                .fadeOut(withDuration: 0.18),
            ]),
            .removeFromParent(),
        ]))
    }

    private func spawnSalvageCollectEffect(for kind: SalvageKind, at position: CGPoint) {
        let color = salvageColor(for: kind)
        spawnPickupPulse(at: position, color: color, radius: kind == .shield ? 28 : 24)
        spawnPixelLabel(
            text: salvageLabel(for: kind),
            color: color,
            at: position,
            cellSize: 3.3,
            yOffset: 18,
            rise: 26
        )
    }

    private func salvageColor(for kind: SalvageKind) -> SKColor {
        switch kind {
        case .shield:
            return SKColor(calibratedRed: 0.55, green: 0.86, blue: 1.0, alpha: 1.0)
        case .oreCache:
            return SKColor(calibratedRed: 0.98, green: 0.85, blue: 0.38, alpha: 1.0)
        case .afterburner:
            return SKColor(calibratedRed: 0.52, green: 1.0, blue: 0.46, alpha: 1.0)
        }
    }

    private func salvageLabel(for kind: SalvageKind) -> String {
        switch kind {
        case .shield:
            return "SHIELD"
        case .oreCache:
            return "CACHE"
        case .afterburner:
            return "BOOST"
        }
    }

    private func bumpScreenShake(_ amount: CGFloat) {
        screenShake = max(screenShake, amount)
    }

    private func gridNode(size: CGSize) -> SKNode {
        let node = SKNode()
        let spacing: CGFloat = 64
        let color = SKColor(calibratedRed: 0.25, green: 0.55, blue: 0.78, alpha: 0.06)

        for x in stride(from: -size.width / 2, through: size.width / 2, by: spacing) {
            let line = SKShapeNode(path: verticalLine(height: size.height + 200, x: x))
            line.strokeColor = color
            line.lineWidth = 1
            node.addChild(line)
        }

        for y in stride(from: -size.height / 2, through: size.height / 2, by: spacing) {
            let line = SKShapeNode(path: horizontalLine(width: size.width + 200, y: y))
            line.strokeColor = color
            line.lineWidth = 1
            node.addChild(line)
        }

        return node
    }

    private func verticalLine(height: CGFloat, x: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: x, y: -height / 2))
        path.addLine(to: CGPoint(x: x, y: height / 2))
        return path
    }

    private func horizontalLine(width: CGFloat, y: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -width / 2, y: y))
        path.addLine(to: CGPoint(x: width / 2, y: y))
        return path
    }

    private func asteroidNodes() -> [AsteroidNode] {
        children.compactMap { $0 as? AsteroidNode }
    }

    private func droneNodes() -> [DroneNode] {
        children.compactMap { $0 as? DroneNode }
    }

    private func oreNodes() -> [OreShardNode] {
        children.compactMap { $0 as? OreShardNode }
    }

    private func salvageNodes() -> [SalvageNode] {
        children.compactMap { $0 as? SalvageNode }
    }

    private func wrap(node: SKNode, margin: CGFloat) {
        var x = node.position.x
        var y = node.position.y

        if x < frame.minX - margin {
            x = frame.maxX + margin
        } else if x > frame.maxX + margin {
            x = frame.minX - margin
        }

        if y < frame.minY - margin {
            y = frame.maxY + margin
        } else if y > frame.maxY + margin {
            y = frame.minY - margin
        }

        node.position = CGPoint(x: x, y: y)
    }

    private func expandedFrame(by margin: CGFloat) -> CGRect {
        frame.insetBy(dx: -margin, dy: -margin)
    }

    private func spawnPointOnEdge<T: RandomNumberGenerator>(margin: CGFloat, using generator: inout T) -> CGPoint {
        switch Int.random(in: 0...3, using: &generator) {
        case 0:
            return CGPoint(
                x: CGFloat.random(in: frame.minX...frame.maxX, using: &generator),
                y: frame.maxY + margin
            )
        case 1:
            return CGPoint(
                x: CGFloat.random(in: frame.minX...frame.maxX, using: &generator),
                y: frame.minY - margin
            )
        case 2:
            return CGPoint(
                x: frame.minX - margin,
                y: CGFloat.random(in: frame.minY...frame.maxY, using: &generator)
            )
        default:
            return CGPoint(
                x: frame.maxX + margin,
                y: CGFloat.random(in: frame.minY...frame.maxY, using: &generator)
            )
        }
    }

    private func loadTexture(named name: String, ext: String = "png") -> SKTexture? {
        let cacheKey = "\(name).\(ext)"
        if let cached = textureCache[cacheKey] {
            return cached
        }

        let resourceURL = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Assets/Sprites")
            ?? Bundle.main.url(forResource: name, withExtension: ext)

        guard let resourceURL, let image = NSImage(contentsOf: resourceURL) else {
            return nil
        }

        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        textureCache[cacheKey] = texture
        return texture
    }

    private func texture(for kind: DroneKind) -> SKTexture? {
        switch kind {
        case .raider:
            return loadTexture(named: "enemy_scout")
        case .spinner:
            return loadTexture(named: "enemy_spinner")
        case .lancer:
            return loadTexture(named: "enemy_lancer")
        case .foreman:
            return loadTexture(named: "enemy_tank")
        }
    }

    private func texture(for kind: AsteroidKind, radius: CGFloat, seed: UInt64) -> SKTexture? {
        let name: String
        switch kind {
        case .basalt:
            switch radius {
            case ..<24:
                name = "asteroid_gray_1"
            case ..<31:
                name = (seed & 1) == 0 ? "asteroid_gray_2" : "asteroid_gray_3"
            case ..<38:
                name = "asteroid_gray_3"
            default:
                name = "asteroid_gray_4"
            }
        case .crystal:
            name = radius < 24 ? "asteroid_blue_1" : "asteroid_blue_2"
        case .volatile:
            name = radius < 25 ? "asteroid_gold_1" : "asteroid_gold_2"
        case .titan:
            name = radius < 41 ? "asteroid_titan_1" : "asteroid_titan_2"
        }

        return loadTexture(named: name)
    }

    private func fragmentTexture(for kind: AsteroidKind) -> SKTexture? {
        switch kind {
        case .basalt:
            return loadTexture(named: "asteroid_fragments_gray")
        case .crystal:
            return loadTexture(named: "asteroid_fragments_blue")
        case .volatile:
            return loadTexture(named: "asteroid_fragments_gold")
        case .titan:
            return loadTexture(named: "asteroid_fragments_mixed")
        }
    }

    private func texture(for kind: SalvageKind) -> SKTexture? {
        switch kind {
        case .shield:
            return loadTexture(named: "pickup_shield")
        case .oreCache:
            return loadTexture(named: "pickup_ore_cache")
        case .afterburner:
            return loadTexture(named: "pickup_afterburner")
        }
    }

    private func playSound(named name: String) {
        run(.playSoundFileNamed(name, waitForCompletion: false))
    }

    private func matches(_ a: SKPhysicsBody, _ b: SKPhysicsBody, _ first: UInt32, _ second: UInt32) -> Bool {
        (a.categoryBitMask == first && b.categoryBitMask == second)
            || (a.categoryBitMask == second && b.categoryBitMask == first)
    }

    private func body(for category: UInt32, in contact: SKPhysicsContact) -> SKPhysicsBody? {
        if contact.bodyA.categoryBitMask == category {
            return contact.bodyA
        }
        if contact.bodyB.categoryBitMask == category {
            return contact.bodyB
        }
        return nil
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func next() -> UInt64 {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        return state &* 2685821657736338717
    }
}

private extension CGFloat {
    static func random<T: RandomNumberGenerator>(in range: ClosedRange<CGFloat>, using generator: inout T) -> CGFloat {
        CGFloat(Double.random(in: Double(range.lowerBound)...Double(range.upperBound), using: &generator))
    }
}

private extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        let dx = x - other.x
        let dy = y - other.y
        return sqrt(dx * dx + dy * dy)
    }
}

private extension CGVector {
    var normalized: CGVector {
        let length = sqrt(dx * dx + dy * dy)
        guard length > 0.0001 else {
            return .zero
        }
        return CGVector(dx: dx / length, dy: dy / length)
    }
}
