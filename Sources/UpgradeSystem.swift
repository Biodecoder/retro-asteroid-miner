import Foundation

enum GamePhase {
    case ready
    case running
    case shop
    case gameOver
}

enum UpgradeID: Int, CaseIterable, Hashable {
    case blasterDamage = 1
    case blasterFireRate = 2
    case miningYield = 3
    case tractorRadius = 4
    case maxHull = 5
    case thrustPower = 6
    case turnRate = 7
    case miningPulse = 8

    var keyLabel: String {
        "\(rawValue)"
    }
}

struct UpgradeDefinition {
    let id: UpgradeID
    let name: String
    let baseCost: Int
    let growth: Double
    let description: String
}

struct RunUpgradeState: Equatable {
    private var levels: [UpgradeID: Int] = {
        var values: [UpgradeID: Int] = [:]
        for id in UpgradeID.allCases {
            values[id] = 0
        }
        return values
    }()

    func level(for id: UpgradeID) -> Int {
        levels[id] ?? 0
    }

    mutating func increment(_ id: UpgradeID) {
        levels[id, default: 0] += 1
    }

    mutating func reset() {
        for id in UpgradeID.allCases {
            levels[id] = 0
        }
    }
}

struct GameplayModifiers {
    let weaponDamage: Int
    let fireInterval: TimeInterval
    let miningYieldBonus: Int
    let tractorRadius: CGFloat
    let tractorStrength: CGFloat
    let maxHull: Int
    let thrustPower: CGFloat
    let turnRate: CGFloat
    let miningPulseRadius: CGFloat
    let miningPulseDamage: Int
    let miningPulseCooldown: TimeInterval
    let boostMultiplier: CGFloat
    let boostRechargeRate: Double
    let boostDrainRate: Double
    let shieldCapacity: Int
    let comboWindow: TimeInterval
    let salvageTractorMultiplier: CGFloat
    let bossDamageMultiplier: Double
    let pulseAsteroidBonusDamage: Int
}

enum PurchaseResult: Equatable {
    case purchased(cost: Int, newLevel: Int)
    case insufficientOre(required: Int, available: Int)
    case atCap(maxLevel: Int)
    case invalidPhase
}

enum UpgradeSystem {
    static let allDefinitions: [UpgradeDefinition] = [
        UpgradeDefinition(
            id: .blasterDamage,
            name: "Blaster Damage",
            baseCost: 40,
            growth: 1.55,
            description: "Cuts through titan hull faster and boosts foreman wave clear speed."
        ),
        UpgradeDefinition(
            id: .blasterFireRate,
            name: "Blaster Fire Rate",
            baseCost: 48,
            growth: 1.6,
            description: "Shortens burst cooldown and helps maintain high combo chains."
        ),
        UpgradeDefinition(
            id: .miningYield,
            name: "Mining Yield",
            baseCost: 55,
            growth: 1.58,
            description: "Converts every crystal haul into more ore and stronger score spikes."
        ),
        UpgradeDefinition(
            id: .tractorRadius,
            name: "Tractor Radius",
            baseCost: 44,
            growth: 1.52,
            description: "Wider, stronger tractor field for ore shards and salvage pods."
        ),
        UpgradeDefinition(
            id: .maxHull,
            name: "Max Hull",
            baseCost: 58,
            growth: 1.62,
            description: "Raises hull ceiling and expands shield-carry capacity."
        ),
        UpgradeDefinition(
            id: .thrustPower,
            name: "Thrust Power",
            baseCost: 42,
            growth: 1.5,
            description: "Harder acceleration, faster boost recharge, and stronger escape bursts."
        ),
        UpgradeDefinition(
            id: .turnRate,
            name: "Turn Rate",
            baseCost: 38,
            growth: 1.45,
            description: "Sharper vector handling and a more forgiving combo window."
        ),
        UpgradeDefinition(
            id: .miningPulse,
            name: "Mining Pulse",
            baseCost: 60,
            growth: 1.66,
            description: "Bigger shockwave that strips crystal seams and stuns pirate formations."
        ),
    ]

    private static let byID: [UpgradeID: UpgradeDefinition] = {
        var values: [UpgradeID: UpgradeDefinition] = [:]
        for definition in allDefinitions {
            values[definition.id] = definition
        }
        return values
    }()

    static func definition(for id: UpgradeID) -> UpgradeDefinition {
        guard let definition = byID[id] else {
            fatalError("Missing definition for \(id)")
        }
        return definition
    }

    static func cost(for id: UpgradeID, currentLevel: Int) -> Int {
        let definition = definition(for: id)
        let raw = Double(definition.baseCost) * pow(definition.growth, Double(currentLevel))
        return max(1, Int(raw.rounded(.toNearestOrAwayFromZero)))
    }

    static func maxRunLevel(unlockTier: Int) -> Int {
        switch unlockTier {
        case ..<2:
            return 2
        case 2:
            return 4
        default:
            return 6
        }
    }

    static func tier(forBestScore score: Int) -> Int {
        if score >= 12000 {
            return 3
        }
        if score >= 6000 {
            return 2
        }
        return 1
    }

    static func modifiers(from upgrades: RunUpgradeState) -> GameplayModifiers {
        let damage = upgrades.level(for: .blasterDamage)
        let fireRate = upgrades.level(for: .blasterFireRate)
        let miningYield = upgrades.level(for: .miningYield)
        let tractor = upgrades.level(for: .tractorRadius)
        let hull = upgrades.level(for: .maxHull)
        let thrust = upgrades.level(for: .thrustPower)
        let turn = upgrades.level(for: .turnRate)
        let pulse = upgrades.level(for: .miningPulse)

        return GameplayModifiers(
            weaponDamage: 1 + damage,
            fireInterval: max(0.08, 0.28 - (Double(fireRate) * 0.024)),
            miningYieldBonus: miningYield * 2,
            tractorRadius: 120 + CGFloat(tractor * 28),
            tractorStrength: 240 + CGFloat(tractor * 70),
            maxHull: 3 + hull,
            thrustPower: 220 + CGFloat(thrust * 38),
            turnRate: 2.7 + CGFloat(turn) * 0.42,
            miningPulseRadius: 140 + CGFloat(pulse * 28),
            miningPulseDamage: 2 + pulse,
            miningPulseCooldown: max(0.35, 1.05 - Double(pulse) * 0.11),
            boostMultiplier: 1.55 + CGFloat(thrust) * 0.08,
            boostRechargeRate: 0.18 + Double(thrust) * 0.018,
            boostDrainRate: max(0.14, 0.34 - Double(thrust) * 0.02),
            shieldCapacity: 1 + hull / 2,
            comboWindow: 1.95 + Double(turn) * 0.07,
            salvageTractorMultiplier: 0.8,
            bossDamageMultiplier: 1.0,
            pulseAsteroidBonusDamage: 0
        )
    }
}
