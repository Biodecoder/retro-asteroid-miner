import CoreGraphics
import Foundation

enum SalvageKind: CaseIterable, Hashable {
    case shield
    case oreCache
    case afterburner

    var displayName: String {
        switch self {
        case .shield:
            return "Shield Salvage"
        case .oreCache:
            return "Ore Cache"
        case .afterburner:
            return "Afterburner Salvage"
        }
    }

    var shortLabel: String {
        switch self {
        case .shield:
            return "Shield"
        case .oreCache:
            return "Cache"
        case .afterburner:
            return "Boost"
        }
    }

    var spriteName: String {
        switch self {
        case .shield:
            return "pickup_shield"
        case .oreCache:
            return "pickup_ore_cache"
        case .afterburner:
            return "pickup_afterburner"
        }
    }
}

struct EquipmentRecipe: Equatable {
    let resources: [ResourceKind: Int]
    let salvage: [SalvageKind: Int]
}

struct RunCargoInventory: Equatable {
    private var resourceCounts: [ResourceKind: Int] = {
        var values: [ResourceKind: Int] = [:]
        for kind in ResourceKind.allCases {
            values[kind] = 0
        }
        return values
    }()

    private var salvageCounts: [SalvageKind: Int] = {
        var values: [SalvageKind: Int] = [:]
        for kind in SalvageKind.allCases {
            values[kind] = 0
        }
        return values
    }()

    func count(for kind: ResourceKind) -> Int {
        resourceCounts[kind] ?? 0
    }

    func count(for kind: SalvageKind) -> Int {
        salvageCounts[kind] ?? 0
    }

    var totalMaterialUnits: Int {
        resourceCounts.values.reduce(0, +) + salvageCounts.values.reduce(0, +)
    }

    mutating func add(_ kind: ResourceKind, count: Int = 1) {
        guard count > 0 else { return }
        resourceCounts[kind, default: 0] += count
    }

    mutating func add(_ kind: SalvageKind, count: Int = 1) {
        guard count > 0 else { return }
        salvageCounts[kind, default: 0] += count
    }

    mutating func reset() {
        for kind in ResourceKind.allCases {
            resourceCounts[kind] = 0
        }
        for kind in SalvageKind.allCases {
            salvageCounts[kind] = 0
        }
    }

    func shortages(for recipe: EquipmentRecipe) -> [String] {
        var missing: [String] = []

        for kind in ResourceKind.allCases {
            let required = recipe.resources[kind] ?? 0
            let available = count(for: kind)
            if required > available {
                missing.append("\(required - available) \(kind.shortLabel)")
            }
        }

        for kind in SalvageKind.allCases {
            let required = recipe.salvage[kind] ?? 0
            let available = count(for: kind)
            if required > available {
                missing.append("\(required - available) \(kind.shortLabel)")
            }
        }

        return missing
    }

    func canAfford(_ recipe: EquipmentRecipe) -> Bool {
        shortages(for: recipe).isEmpty
    }

    mutating func spend(_ recipe: EquipmentRecipe) {
        guard canAfford(recipe) else {
            return
        }

        for (kind, amount) in recipe.resources {
            resourceCounts[kind, default: 0] -= amount
        }
        for (kind, amount) in recipe.salvage {
            salvageCounts[kind, default: 0] -= amount
        }
    }
}

enum EquipmentSlot: String, CaseIterable, Hashable {
    case nose
    case port
    case starboard
    case core
    case hull

    var displayName: String {
        switch self {
        case .nose:
            return "Nose"
        case .port:
            return "Port"
        case .starboard:
            return "Starboard"
        case .core:
            return "Core"
        case .hull:
            return "Hull"
        }
    }

    var shortLabel: String {
        displayName.uppercased()
    }
}

enum EquipmentBlueprintID: String, CaseIterable, Hashable {
    case rivetDrill
    case focusedBlaster
    case salvageClamp
    case boosterBaffles
    case bulwarkLattice
    case foremanBreakerLance
}

struct EquipmentBlueprint: Equatable {
    let id: EquipmentBlueprintID
    let slot: EquipmentSlot
    let name: String
    let unlockTier: Int
    let summary: String
    let iconName: String
    let recipe: EquipmentRecipe
}

struct RunEquipmentLoadout: Equatable {
    private var equipped: [EquipmentSlot: EquipmentBlueprintID] = [:]

    func blueprintID(for slot: EquipmentSlot) -> EquipmentBlueprintID? {
        equipped[slot]
    }

    func contains(_ blueprintID: EquipmentBlueprintID) -> Bool {
        equipped.values.contains(blueprintID)
    }

    func equippedBlueprints() -> [EquipmentBlueprintID] {
        EquipmentSlot.allCases.compactMap { equipped[$0] }
    }

    mutating func equip(_ blueprintID: EquipmentBlueprintID, to slot: EquipmentSlot) {
        equipped[slot] = blueprintID
    }

    mutating func reset() {
        equipped.removeAll()
    }
}

struct EquipmentAvailability {
    enum State: Equatable {
        case readyToResearch
        case readyToUpgrade(nextLevel: Int)
        case readyToMount(level: Int)
        case locked(requiredTier: Int)
        case equipped(level: Int)
        case slotFilled(EquipmentSlot)
        case insufficientMaterials(String)
    }

    let state: State

    var canCraft: Bool {
        switch state {
        case .readyToResearch, .readyToUpgrade, .readyToMount:
            return true
        default:
            return false
        }
    }

    var buttonLabel: String {
        switch state {
        case .readyToResearch:
            return "Research"
        case .readyToUpgrade(let nextLevel):
            return "Upgrade Lv\(nextLevel)"
        case .readyToMount(let level):
            return "Mount Lv\(level)"
        case .locked(let requiredTier):
            return "Tier \(requiredTier)"
        case .equipped(let level):
            return "Mounted Lv\(level)"
        case .slotFilled:
            return "Occupied"
        case .insufficientMaterials:
            return "Need Cargo"
        }
    }

    var detailText: String {
        switch state {
        case .readyToResearch:
            return "Spend cargo to archive Lv1 + mount"
        case .readyToUpgrade(let nextLevel):
            return "Improve archived line to Lv\(nextLevel)"
        case .readyToMount(let level):
            return "Archived Lv\(level) ready"
        case .locked(let requiredTier):
            return "Unlock Tier \(requiredTier)"
        case .equipped(let level):
            return "Module mounted at Lv\(level)"
        case .slotFilled(let slot):
            return "\(slot.displayName) slot filled"
        case .insufficientMaterials(let summary):
            return summary
        }
    }
}

enum EquipmentCraftResult: Equatable {
    case crafted(EquipmentBlueprintID, level: Int)
    case upgraded(EquipmentBlueprintID, level: Int)
    case mounted(EquipmentBlueprintID, level: Int)
    case invalidPhase
    case locked(requiredTier: Int)
    case alreadyEquipped
    case slotFilled(EquipmentSlot)
    case insufficientMaterials(String)
}

enum EquipmentSystem {
    static let maxLineLevel = 3

    static let allBlueprints: [EquipmentBlueprint] = [
        EquipmentBlueprint(
            id: .rivetDrill,
            slot: .nose,
            name: "Rivet Drill",
            unlockTier: 1,
            summary: "Mining pulse bites harder into basalt and crystal seams.",
            iconName: "resource_iron",
            recipe: EquipmentRecipe(
                resources: [.ironOre: 10, .copperOre: 4],
                salvage: [:]
            )
        ),
        EquipmentBlueprint(
            id: .focusedBlaster,
            slot: .nose,
            name: "Focused Blaster",
            unlockTier: 1,
            summary: "Trades raw drilling bite for hotter, tighter anti-drone bursts.",
            iconName: "resource_gold",
            recipe: EquipmentRecipe(
                resources: [.copperOre: 8, .goldOre: 3],
                salvage: [:]
            )
        ),
        EquipmentBlueprint(
            id: .salvageClamp,
            slot: .port,
            name: "Salvage Clamp",
            unlockTier: 1,
            summary: "Extends tractor pull and yanks salvage pods in sooner.",
            iconName: "resource_crystal",
            recipe: EquipmentRecipe(
                resources: [.ironOre: 8, .crystalShards: 6],
                salvage: [:]
            )
        ),
        EquipmentBlueprint(
            id: .boosterBaffles,
            slot: .starboard,
            name: "Booster Baffles",
            unlockTier: 1,
            summary: "Reduces boost drain and keeps the ship sharper after burns.",
            iconName: "pickup_afterburner",
            recipe: EquipmentRecipe(
                resources: [.copperOre: 8],
                salvage: [.afterburner: 1]
            )
        ),
        EquipmentBlueprint(
            id: .bulwarkLattice,
            slot: .hull,
            name: "Bulwark Lattice",
            unlockTier: 2,
            summary: "Adds heavier plating and one more shield slot for attrition fights.",
            iconName: "pickup_shield",
            recipe: EquipmentRecipe(
                resources: [.ironOre: 12, .goldOre: 6],
                salvage: [.shield: 1]
            )
        ),
        EquipmentBlueprint(
            id: .foremanBreakerLance,
            slot: .core,
            name: "Foreman Breaker Lance",
            unlockTier: 3,
            summary: "Routes rare-gem charge into heavier foreman damage and hotter shots.",
            iconName: "resource_rare_gem",
            recipe: EquipmentRecipe(
                resources: [.goldOre: 10, .crystalShards: 10, .rareGems: 3],
                salvage: [:]
            )
        ),
    ]

    private static let byID: [EquipmentBlueprintID: EquipmentBlueprint] = {
        Dictionary(uniqueKeysWithValues: allBlueprints.map { ($0.id, $0) })
    }()

    static func definition(for id: EquipmentBlueprintID) -> EquipmentBlueprint {
        guard let definition = byID[id] else {
            fatalError("Missing equipment blueprint \(id)")
        }
        return definition
    }

    static func maxLevel(for unlockTier: Int) -> Int {
        min(maxLineLevel, max(1, unlockTier))
    }

    static func currentLevel(
        for blueprint: EquipmentBlueprint,
        archivedBlueprints: Set<EquipmentBlueprintID>,
        blueprintLevels: [EquipmentBlueprintID: Int]
    ) -> Int {
        guard archivedBlueprints.contains(blueprint.id) else {
            return 0
        }
        return min(maxLineLevel, max(1, blueprintLevels[blueprint.id] ?? 1))
    }

    static func upgradeRecipe(for blueprint: EquipmentBlueprint, targetLevel: Int) -> EquipmentRecipe {
        precondition((1...maxLineLevel).contains(targetLevel), "Unsupported target level \(targetLevel)")

        switch blueprint.id {
        case .rivetDrill:
            switch targetLevel {
            case 1:
                return blueprint.recipe
            case 2:
                return EquipmentRecipe(resources: [.ironOre: 14, .copperOre: 8, .goldOre: 3], salvage: [:])
            default:
                return EquipmentRecipe(resources: [.ironOre: 18, .copperOre: 10, .goldOre: 6, .crystalShards: 2], salvage: [:])
            }
        case .focusedBlaster:
            switch targetLevel {
            case 1:
                return blueprint.recipe
            case 2:
                return EquipmentRecipe(resources: [.copperOre: 12, .goldOre: 5, .crystalShards: 3], salvage: [:])
            default:
                return EquipmentRecipe(resources: [.copperOre: 16, .goldOre: 8, .crystalShards: 6, .rareGems: 1], salvage: [:])
            }
        case .salvageClamp:
            switch targetLevel {
            case 1:
                return blueprint.recipe
            case 2:
                return EquipmentRecipe(resources: [.ironOre: 10, .crystalShards: 8, .goldOre: 2], salvage: [:])
            default:
                return EquipmentRecipe(resources: [.ironOre: 12, .crystalShards: 12, .goldOre: 5], salvage: [.shield: 1])
            }
        case .boosterBaffles:
            switch targetLevel {
            case 1:
                return blueprint.recipe
            case 2:
                return EquipmentRecipe(resources: [.copperOre: 10, .crystalShards: 4], salvage: [.afterburner: 1])
            default:
                return EquipmentRecipe(resources: [.copperOre: 14, .goldOre: 4, .crystalShards: 4], salvage: [.afterburner: 2])
            }
        case .bulwarkLattice:
            switch targetLevel {
            case 1:
                return blueprint.recipe
            case 2:
                return EquipmentRecipe(resources: [.ironOre: 16, .goldOre: 10, .crystalShards: 4], salvage: [.shield: 1])
            default:
                return EquipmentRecipe(resources: [.ironOre: 20, .goldOre: 12, .crystalShards: 8, .rareGems: 1], salvage: [.shield: 2])
            }
        case .foremanBreakerLance:
            switch targetLevel {
            case 1:
                return blueprint.recipe
            case 2:
                return EquipmentRecipe(resources: [.goldOre: 14, .crystalShards: 12, .rareGems: 4], salvage: [:])
            default:
                return EquipmentRecipe(resources: [.goldOre: 18, .crystalShards: 16, .rareGems: 5], salvage: [.shield: 1])
            }
        }
    }

    static func recipeSummary(for recipe: EquipmentRecipe) -> String {
        var parts: [String] = []

        for kind in ResourceKind.allCases {
            if let amount = recipe.resources[kind], amount > 0 {
                parts.append("\(amount)x \(kind.shortLabel)")
            }
        }

        for kind in SalvageKind.allCases {
            if let amount = recipe.salvage[kind], amount > 0 {
                parts.append("\(amount)x \(kind.shortLabel)")
            }
        }

        return parts.joined(separator: "  •  ")
    }

    static func availability(
        for blueprint: EquipmentBlueprint,
        unlockTier: Int,
        cargo: RunCargoInventory,
        loadout: RunEquipmentLoadout,
        archivedBlueprints: Set<EquipmentBlueprintID>,
        blueprintLevels: [EquipmentBlueprintID: Int]
    ) -> EquipmentAvailability {
        if unlockTier < blueprint.unlockTier {
            return EquipmentAvailability(state: .locked(requiredTier: blueprint.unlockTier))
        }

        let currentLevel = currentLevel(
            for: blueprint,
            archivedBlueprints: archivedBlueprints,
            blueprintLevels: blueprintLevels
        )
        let lineCap = maxLevel(for: unlockTier)

        if currentLevel == 0 {
            let recipe = upgradeRecipe(for: blueprint, targetLevel: 1)
            let shortages = cargo.shortages(for: recipe)
            if shortages.isEmpty {
                return EquipmentAvailability(state: .readyToResearch)
            }
            return EquipmentAvailability(state: .insufficientMaterials("Lv1 needs \(shortages.joined(separator: ", "))"))
        }

        if let existing = loadout.blueprintID(for: blueprint.slot), existing != blueprint.id {
            return EquipmentAvailability(state: .slotFilled(blueprint.slot))
        }

        if currentLevel < lineCap {
            let nextLevel = currentLevel + 1
            let recipe = upgradeRecipe(for: blueprint, targetLevel: nextLevel)
            let shortages = cargo.shortages(for: recipe)
            if shortages.isEmpty {
                return EquipmentAvailability(state: .readyToUpgrade(nextLevel: nextLevel))
            }
            return EquipmentAvailability(state: .insufficientMaterials("Lv\(nextLevel) needs \(shortages.joined(separator: ", "))"))
        }

        if loadout.blueprintID(for: blueprint.slot) == blueprint.id {
            return EquipmentAvailability(state: .equipped(level: currentLevel))
        }

        return EquipmentAvailability(state: .readyToMount(level: currentLevel))
    }

    static func modifiers(
        from loadout: RunEquipmentLoadout,
        blueprintLevels: [EquipmentBlueprintID: Int],
        applyingTo base: GameplayModifiers
    ) -> GameplayModifiers {
        var weaponDamage = base.weaponDamage
        var fireInterval = base.fireInterval
        var miningYieldBonus = base.miningYieldBonus
        var tractorRadius = base.tractorRadius
        var tractorStrength = base.tractorStrength
        var maxHull = base.maxHull
        var thrustPower = base.thrustPower
        var turnRate = base.turnRate
        var miningPulseRadius = base.miningPulseRadius
        let miningPulseDamage = base.miningPulseDamage
        let miningPulseCooldown = base.miningPulseCooldown
        var boostMultiplier = base.boostMultiplier
        var boostRechargeRate = base.boostRechargeRate
        var boostDrainRate = base.boostDrainRate
        var shieldCapacity = base.shieldCapacity
        let comboWindow = base.comboWindow
        var salvageTractorMultiplier = base.salvageTractorMultiplier
        var bossDamageMultiplier = base.bossDamageMultiplier
        var pulseAsteroidBonusDamage = base.pulseAsteroidBonusDamage

        for blueprintID in loadout.equippedBlueprints() {
            let level = min(maxLineLevel, max(1, blueprintLevels[blueprintID] ?? 1))

            switch blueprintID {
            case .rivetDrill:
                miningYieldBonus += level
                miningPulseRadius += CGFloat(12 * level)
                pulseAsteroidBonusDamage += level
            case .focusedBlaster:
                weaponDamage += level
                fireInterval = max(0.07, fireInterval - Double(level) * 0.01)
                turnRate += Double(level) * 0.03
            case .salvageClamp:
                tractorRadius += CGFloat(18 * level)
                tractorStrength += CGFloat(55 * level)
                salvageTractorMultiplier += Double(level) * 0.3
            case .boosterBaffles:
                thrustPower += CGFloat(10 * level)
                turnRate += Double(level) * 0.07
                boostMultiplier += Double(level) * 0.04
                boostRechargeRate += Double(level) * 0.015
                boostDrainRate = max(0.1, boostDrainRate - Double(level) * 0.02)
            case .bulwarkLattice:
                maxHull += level
                shieldCapacity += 1 + (level >= 3 ? 1 : 0)
            case .foremanBreakerLance:
                weaponDamage += level
                fireInterval = max(0.065, fireInterval - Double(level) * 0.008)
                bossDamageMultiplier += Double(level) * 0.35
            }
        }

        return GameplayModifiers(
            weaponDamage: weaponDamage,
            fireInterval: fireInterval,
            miningYieldBonus: miningYieldBonus,
            tractorRadius: tractorRadius,
            tractorStrength: tractorStrength,
            maxHull: maxHull,
            thrustPower: thrustPower,
            turnRate: turnRate,
            miningPulseRadius: miningPulseRadius,
            miningPulseDamage: miningPulseDamage,
            miningPulseCooldown: miningPulseCooldown,
            boostMultiplier: boostMultiplier,
            boostRechargeRate: boostRechargeRate,
            boostDrainRate: boostDrainRate,
            shieldCapacity: shieldCapacity,
            comboWindow: comboWindow,
            salvageTractorMultiplier: salvageTractorMultiplier,
            bossDamageMultiplier: bossDamageMultiplier,
            pulseAsteroidBonusDamage: pulseAsteroidBonusDamage
        )
    }
}
