import Foundation

enum ResourceKind: CaseIterable {
    case ironOre
    case copperOre
    case goldOre
    case crystalShards
    case rareGems

    var shortLabel: String {
        switch self {
        case .ironOre:
            return "Iron"
        case .copperOre:
            return "Copper"
        case .goldOre:
            return "Gold"
        case .crystalShards:
            return "Crystal"
        case .rareGems:
            return "Gems"
        }
    }

    var displayName: String {
        switch self {
        case .ironOre:
            return "Iron Ore"
        case .copperOre:
            return "Copper Ore"
        case .goldOre:
            return "Gold Ore"
        case .crystalShards:
            return "Crystal Shards"
        case .rareGems:
            return "Rare Gems"
        }
    }

    var flashLabel: String {
        switch self {
        case .ironOre:
            return "IRON"
        case .copperOre:
            return "COPPER"
        case .goldOre:
            return "GOLD"
        case .crystalShards:
            return "CRYSTAL"
        case .rareGems:
            return "GEM"
        }
    }

    var spriteName: String {
        switch self {
        case .ironOre:
            return "resource_iron"
        case .copperOre:
            return "resource_copper"
        case .goldOre:
            return "resource_gold"
        case .crystalShards:
            return "resource_crystal"
        case .rareGems:
            return "resource_rare_gem"
        }
    }

    var baseOreValue: Int {
        switch self {
        case .ironOre:
            return 4
        case .copperOre:
            return 7
        case .goldOre:
            return 11
        case .crystalShards:
            return 16
        case .rareGems:
            return 24
        }
    }

    var baseScoreValue: Int {
        switch self {
        case .ironOre:
            return 22
        case .copperOre:
            return 38
        case .goldOre:
            return 64
        case .crystalShards:
            return 92
        case .rareGems:
            return 148
        }
    }
}

enum ResourceSystem {
    static func kind(for asteroidKind: AsteroidKind, wave: Int) -> ResourceKind {
        switch asteroidKind {
        case .basalt:
            return wave < 5 ? .ironOre : .copperOre
        case .crystal:
            return wave < 5 ? .copperOre : .crystalShards
        case .volatile:
            return wave < 8 ? .goldOre : .crystalShards
        case .titan:
            return wave < 9 ? .goldOre : .rareGems
        }
    }

    static func dropCount(for asteroidKind: AsteroidKind, fromPulse: Bool) -> Int {
        let baseCount: Int
        switch asteroidKind {
        case .basalt:
            baseCount = 1
        case .crystal:
            baseCount = 2
        case .volatile:
            baseCount = 2
        case .titan:
            baseCount = 3
        }
        return baseCount + (fromPulse ? 1 : 0)
    }

    static func oreValue(for resourceKind: ResourceKind, wave: Int) -> Int {
        resourceKind.baseOreValue + max(0, wave - 1) / 6
    }

    static func scoreValue(for resourceKind: ResourceKind, wave: Int) -> Int {
        resourceKind.baseScoreValue + max(0, wave - 1) * 2
    }
}
