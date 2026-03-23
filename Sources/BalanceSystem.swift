import CoreGraphics
import Foundation

enum ForemanPhase: Int, CaseIterable {
    case phase1 = 1
    case phase2 = 2
    case phase3 = 3

    var label: String {
        switch self {
        case .phase1:
            return "PHASE 1"
        case .phase2:
            return "PHASE 2"
        case .phase3:
            return "PHASE 3"
        }
    }
}

struct ForemanAttackProfile {
    let phase: ForemanPhase
    let cooldown: TimeInterval
    let volleyCount: Int
    let spread: CGFloat
    let bulletSpeed: CGFloat
    let bulletDamage: Int
    let driftMultiplier: CGFloat
    let shake: CGFloat
}

enum BalanceSystem {
    static let maxComboMultiplier = 6
    static let dualShotComboThreshold = 5
    static let laserAudioComboThreshold = 6

    static func asteroidCount(for wave: Int, isForemanWave: Bool) -> Int {
        let safeWave = max(1, wave)
        if isForemanWave {
            return min(9, 5 + max(0, safeWave - 7) / 3)
        }
        return min(16, 4 + safeWave + max(0, safeWave - 3) / 3)
    }

    static func regularDroneCount(for wave: Int) -> Int {
        let safeWave = max(1, wave)
        guard safeWave >= 3 else {
            return 0
        }
        if safeWave == 3 {
            return 1
        }
        return min(5, 1 + (safeWave - 2) / 2)
    }

    static func asteroidSpeedMultiplier(for wave: Int) -> Double {
        let safeWave = max(1, wave)
        return min(1.42, 1.0 + Double(safeWave) * 0.035)
    }

    static func foremanHitPoints(for wave: Int) -> Int {
        let safeWave = max(1, wave)
        return 16 + safeWave + safeWave / 2
    }

    static func foremanEscortCount(for wave: Int) -> Int {
        let safeWave = max(1, wave)
        return 1 + max(0, safeWave - 5) / 5
    }

    static func foremanFireCooldown(for wave: Int) -> TimeInterval {
        let safeWave = max(1, wave)
        return max(1.12, 1.55 - Double(safeWave) * 0.015)
    }

    static func foremanVolleyCount(for wave: Int) -> Int {
        max(4, min(5, 4 + max(0, wave - 9) / 10))
    }

    static func foremanPhase(hull: Int, maxHull: Int) -> ForemanPhase {
        let safeMaxHull = max(1, maxHull)
        let ratio = Double(max(0, hull)) / Double(safeMaxHull)

        if ratio <= 0.33 {
            return .phase3
        }
        if ratio <= 0.66 {
            return .phase2
        }
        return .phase1
    }

    static func foremanAttackProfile(for wave: Int, hull: Int, maxHull: Int) -> ForemanAttackProfile {
        let phase = foremanPhase(hull: hull, maxHull: maxHull)
        let baseCooldown = foremanFireCooldown(for: wave)
        let baseVolley = foremanVolleyCount(for: wave)

        switch phase {
        case .phase1:
            return ForemanAttackProfile(
                phase: phase,
                cooldown: baseCooldown,
                volleyCount: baseVolley,
                spread: 0.42,
                bulletSpeed: 330,
                bulletDamage: 1,
                driftMultiplier: 1.0,
                shake: 5.5
            )
        case .phase2:
            return ForemanAttackProfile(
                phase: phase,
                cooldown: max(0.92, baseCooldown - 0.16),
                volleyCount: min(6, baseVolley + 1),
                spread: 0.56,
                bulletSpeed: 360,
                bulletDamage: 1,
                driftMultiplier: 1.14,
                shake: 7.0
            )
        case .phase3:
            return ForemanAttackProfile(
                phase: phase,
                cooldown: max(0.78, baseCooldown - 0.28),
                volleyCount: min(7, baseVolley + 2),
                spread: 0.72,
                bulletSpeed: 400,
                bulletDamage: 1,
                driftMultiplier: 1.26,
                shake: 8.8
            )
        }
    }

    static func raiderFireCooldown(for wave: Int) -> TimeInterval {
        let safeWave = max(1, wave)
        return max(0.9, 1.65 - Double(safeWave) * 0.03)
    }

    static func spinnerFireCooldown(for wave: Int) -> TimeInterval {
        let safeWave = max(1, wave)
        return max(1.05, 1.8 - Double(safeWave) * 0.028)
    }

    static func lancerFireCooldown(for wave: Int) -> TimeInterval {
        let safeWave = max(1, wave)
        return max(0.96, 1.55 - Double(safeWave) * 0.026)
    }

    static func comboScoreMultiplier(for comboMultiplier: Int) -> Double {
        let clamped = max(1, min(comboMultiplier, maxComboMultiplier))
        return 1 + Double(clamped - 1) * 0.24
    }

    static func salvageDropChance(for wave: Int) -> Double {
        let safeWave = max(1, wave)
        return min(0.28, 0.18 + Double(max(0, safeWave - 2)) * 0.017)
    }

    static func oreCacheOrePayout(for wave: Int) -> Int {
        14 + max(1, wave)
    }

    static func oreCacheScorePayout(for wave: Int) -> Int {
        90 + max(1, wave) * 8
    }
}
