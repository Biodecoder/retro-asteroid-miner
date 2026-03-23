import Foundation

struct SectorDescriptor: Equatable {
    let wave: Int
    let name: String
    let threat: String
    let isForemanWave: Bool

    var objectiveText: String {
        if isForemanWave {
            return "Foreman contact detected. Break command hull and strip the field."
        }
        return "Harvest the belt, outrun pirate pressure, and bank enough ore for the next jump."
    }
}

enum SectorSystem {
    private static let names = [
        "Cinder Span",
        "Auric Verge",
        "Shatter Loop",
        "Glasswake Rim",
        "Helix Scar",
        "Bastion Drift",
        "Hollow Meridian",
        "Torchline Belt",
        "Obsidian Reach",
        "Pale Furnace",
    ]

    static func descriptor(for wave: Int) -> SectorDescriptor {
        let safeWave = max(1, wave)
        let threat: String

        switch safeWave {
        case 1 ... 2:
            threat = "Low"
        case 3 ... 4:
            threat = "Medium"
        case 5 ... 7:
            threat = "High"
        case 8 ... 11:
            threat = "Severe"
        default:
            threat = "Cataclysmic"
        }

        return SectorDescriptor(
            wave: safeWave,
            name: names[(safeWave - 1) % names.count],
            threat: threat,
            isForemanWave: safeWave.isMultiple(of: 5)
        )
    }
}
