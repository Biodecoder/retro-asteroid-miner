import Combine
import Foundation
import SpriteKit

struct ShipInputState {
    let turnLeft: Bool
    let turnRight: Bool
    let thrust: Bool
    let brake: Bool
    let fire: Bool
    let boost: Bool
}

final class GameViewModel: ObservableObject {
    private static let shopLaunchDelay: TimeInterval = 0.8

    @Published private(set) var score = 0
    @Published private(set) var bestScore = 0
    @Published private(set) var highScores: [Int] = []
    @Published private(set) var ore = 0
    @Published private(set) var wave = 1
    @Published private(set) var lives = 3
    @Published private(set) var hull = 3
    @Published private(set) var maxHull = 3
    @Published private(set) var phase: GamePhase = .ready
    @Published private(set) var unlockTier = 1
    @Published private(set) var upgrades = RunUpgradeState()
    @Published private(set) var statusMessage = "Press Space to launch"
    @Published private(set) var lastRunScore = 0
    @Published private(set) var comboMultiplier = 1
    @Published private(set) var peakCombo = 1
    @Published private(set) var shieldCharges = 0
    @Published private(set) var boostEnergy = 1.0
    @Published private(set) var sectorName = SectorSystem.descriptor(for: 1).name
    @Published private(set) var threatLabel = SectorSystem.descriptor(for: 1).threat
    @Published private(set) var cargo = RunCargoInventory()
    @Published private(set) var loadout = RunEquipmentLoadout()
    @Published private(set) var archivedBlueprints: Set<EquipmentBlueprintID> = []
    @Published private(set) var blueprintLevels: [EquipmentBlueprintID: Int] = [:]
    @Published private(set) var bossName: String?
    @Published private(set) var bossHull = 0
    @Published private(set) var bossMaxHull = 0
    @Published private(set) var bossPhase = 0

    var turnLeft = false
    var turnRight = false
    var thrust = false
    var brake = false
    var fire = false
    var boost = false

    private var miningPulseRequested = false

    private let profileStore: ProfileStoring
    private let timeProvider: () -> TimeInterval
    private var profile: PersistentProfile
    private var shopLaunchArmed = true
    private var shopLaunchAvailableAt: TimeInterval = 0
    lazy var scene: GameScene = {
        let gameScene = GameScene(size: CGSize(width: 1400, height: 900))
        gameScene.scaleMode = .resizeFill
        gameScene.gameBridge = self
        return gameScene
    }()

    init(
        profileStore: ProfileStoring = ProfileStore(),
        timeProvider: @escaping () -> TimeInterval = { Date().timeIntervalSinceReferenceDate }
    ) {
        self.profileStore = profileStore
        self.timeProvider = timeProvider

        do {
            let loaded = try profileStore.loadProfile()
            profile = PersistentProfile(
                bestScore: max(0, loaded.bestScore),
                unlockTier: min(3, max(1, loaded.unlockTier)),
                highScores: loaded.highScores,
                archivedBlueprints: loaded.archivedBlueprints,
                blueprintLevels: loaded.blueprintLevels
            )
        } catch {
            print("[warn] Failed to load profile: \(error)")
            profile = .default
        }

        bestScore = profile.bestScore
        highScores = profile.highScores.sorted(by: >).prefix(10).map { $0 }
        unlockTier = profile.unlockTier
        archivedBlueprints = Set(profile.archivedBlueprints.compactMap(EquipmentBlueprintID.init(rawValue:)))
        blueprintLevels = Dictionary(
            uniqueKeysWithValues: profile.blueprintLevels.compactMap { rawValue, level in
                guard let id = EquipmentBlueprintID(rawValue: rawValue) else {
                    return nil
                }
                return (id, min(EquipmentSystem.maxLineLevel, max(1, level)))
            }
        )
        for id in archivedBlueprints where blueprintLevels[id] == nil {
            blueprintLevels[id] = 1
        }
    }

    func startOrRestart() {
        score = 0
        ore = 0
        wave = 1
        lives = 3
        lastRunScore = 0
        upgrades.reset()
        cargo.reset()
        loadout.reset()
        comboMultiplier = 1
        peakCombo = 1
        shieldCharges = 0
        boostEnergy = 1.0
        clearBossTelemetry()
        shopLaunchArmed = true
        shopLaunchAvailableAt = 0

        refreshHullCapacity(fillHull: true)

        let descriptor = SectorSystem.descriptor(for: wave)
        setSectorDescriptor(descriptor, status: descriptor.objectiveText)
        phase = .running
        resetInput()
        scene.startRun(descriptor: descriptor)
    }

    func handleKeyDown(_ keyCode: UInt16) {
        switch keyCode {
        case 123, 0:
            if phase == .running {
                turnLeft = true
            }
        case 124, 2:
            if phase == .running {
                turnRight = true
            }
        case 126, 13:
            if phase == .running {
                thrust = true
            }
        case 125, 1:
            if phase == .running {
                brake = true
            }
        case 49:
            if phase == .running {
                fire = true
            } else if phase == .shop {
                startNextWaveFromShop(triggeredByKeyboard: true)
            } else {
                startOrRestart()
            }
        case 46:
            if phase == .running {
                miningPulseRequested = true
            }
        case 56, 60:
            if phase == .running {
                boost = true
            }
        case 15:
            if phase != .running {
                startOrRestart()
            }
        case 18, 19, 20, 21, 23, 22, 26, 28:
            guard phase == .shop, let id = Self.upgradeID(for: keyCode) else {
                return
            }
            let result = purchaseUpgrade(id)
            switch result {
            case .purchased(let cost, let level):
                statusMessage = "Installed \(UpgradeSystem.definition(for: id).name) Lv\(level) for \(cost) ore"
            case .insufficientOre(let required, let available):
                statusMessage = "Need \(required) ore, have \(available)"
            case .atCap(let maxLevel):
                statusMessage = "Tier cap reached at Lv\(maxLevel)"
            case .invalidPhase:
                break
            }
        default:
            break
        }
    }

    func handleKeyUp(_ keyCode: UInt16) {
        switch keyCode {
        case 123, 0:
            turnLeft = false
        case 124, 2:
            turnRight = false
        case 126, 13:
            thrust = false
        case 125, 1:
            brake = false
        case 49:
            fire = false
            if phase == .shop {
                shopLaunchArmed = true
                if timeUntilShopLaunchReady > 0 {
                    statusMessage = "Hangar clamps still cycling. Review upgrades and relaunch in \(String(format: "%.1f", timeUntilShopLaunchReady))s."
                }
            }
        case 56, 60:
            boost = false
        default:
            break
        }
    }

    func currentInputState() -> ShipInputState {
        ShipInputState(
            turnLeft: turnLeft,
            turnRight: turnRight,
            thrust: thrust,
            brake: brake,
            fire: fire,
            boost: boost
        )
    }

    func currentModifiers() -> GameplayModifiers {
        EquipmentSystem.modifiers(
            from: loadout,
            blueprintLevels: blueprintLevels,
            applyingTo: UpgradeSystem.modifiers(from: upgrades)
        )
    }

    func consumeMiningPulseRequest() -> Bool {
        guard miningPulseRequested else {
            return false
        }
        miningPulseRequested = false
        return true
    }

    func grant(score gainedScore: Int = 0, ore gainedOre: Int = 0, status: String? = nil) {
        if gainedScore != 0 {
            score += gainedScore
        }
        if gainedOre != 0 {
            ore += gainedOre
        }
        if let status {
            statusMessage = status
        }
    }

    func syncCombatTelemetry(comboMultiplier: Int, peakCombo: Int, shieldCharges: Int, boostEnergy: Double) {
        self.comboMultiplier = comboMultiplier
        self.peakCombo = peakCombo
        self.shieldCharges = shieldCharges
        self.boostEnergy = min(1.0, max(0.0, boostEnergy))
    }

    func syncBossTelemetry(name: String?, hull: Int, maxHull: Int, phase: Int = 0) {
        bossName = name
        bossHull = max(0, hull)
        bossMaxHull = max(0, maxHull)
        bossPhase = max(0, phase)
    }

    func setSectorDescriptor(_ descriptor: SectorDescriptor, status: String? = nil) {
        sectorName = descriptor.name
        threatLabel = descriptor.threat
        if let status {
            statusMessage = status
        }
    }

    func applyPlayerDamage(_ amount: Int = 1) {
        guard phase == .running else {
            return
        }

        hull -= amount
        if hull > 0 {
            statusMessage = "Hull integrity \(hull)/\(maxHull)"
            return
        }

        lives -= 1
        if lives <= 0 {
            lives = 0
            hull = 0
            phase = .gameOver
            endRun()
            return
        }

        hull = maxHull
        statusMessage = "Hull breach. Spare frame deployed."
    }

    func repairToMaxHull() {
        hull = maxHull
    }

    func collectResource(_ kind: ResourceKind, count: Int = 1) {
        cargo.add(kind, count: count)
    }

    func collectSalvage(_ kind: SalvageKind, count: Int = 1) {
        cargo.add(kind, count: count)
    }

    func sceneDidClearWave() {
        guard phase == .running else {
            return
        }

        let fireHeldAtClear = fire
        let waveBonus = 280 + wave * 70 + comboMultiplier * 20
        let oreBonus = 40 + wave * 10
        grant(
            score: waveBonus,
            ore: oreBonus,
            status: "Sector stripped. Hangar window open. Buy upgrades, forge modules, then relaunch."
        )

        phase = .shop
        resetInput()
        shopLaunchArmed = !fireHeldAtClear
        shopLaunchAvailableAt = timeProvider() + Self.shopLaunchDelay
    }

    func purchaseUpgrade(_ id: UpgradeID) -> PurchaseResult {
        guard phase == .shop else {
            return .invalidPhase
        }

        let maxLevel = UpgradeSystem.maxRunLevel(unlockTier: unlockTier)
        let currentLevel = upgrades.level(for: id)
        if currentLevel >= maxLevel {
            return .atCap(maxLevel: maxLevel)
        }

        let cost = UpgradeSystem.cost(for: id, currentLevel: currentLevel)
        guard ore >= cost else {
            return .insufficientOre(required: cost, available: ore)
        }

        ore -= cost
        upgrades.increment(id)

        if id == .maxHull {
            refreshHullCapacity(fillHull: false)
        }

        return .purchased(cost: cost, newLevel: upgrades.level(for: id))
    }

    func forgeAvailability(for blueprint: EquipmentBlueprint) -> EquipmentAvailability {
        EquipmentSystem.availability(
            for: blueprint,
            unlockTier: unlockTier,
            cargo: cargo,
            loadout: loadout,
            archivedBlueprints: archivedBlueprints,
            blueprintLevels: blueprintLevels
        )
    }

    func craftEquipment(_ id: EquipmentBlueprintID) -> EquipmentCraftResult {
        guard phase == .shop else {
            return .invalidPhase
        }

        let blueprint = EquipmentSystem.definition(for: id)
        let availability = forgeAvailability(for: blueprint)

        let result: EquipmentCraftResult
        switch availability.state {
        case .readyToResearch:
            cargo.spend(EquipmentSystem.upgradeRecipe(for: blueprint, targetLevel: 1))
            loadout.equip(id, to: blueprint.slot)
            archivedBlueprints.insert(id)
            blueprintLevels[id] = 1
            persistProfile()
            refreshHullCapacity(fillHull: false)
            statusMessage = "Forge Bay archived and mounted \(blueprint.name) Lv1."
            result = .crafted(id, level: 1)
        case .readyToUpgrade(let nextLevel):
            cargo.spend(EquipmentSystem.upgradeRecipe(for: blueprint, targetLevel: nextLevel))
            archivedBlueprints.insert(id)
            blueprintLevels[id] = nextLevel
            if loadout.blueprintID(for: blueprint.slot) == nil {
                loadout.equip(id, to: blueprint.slot)
            }
            persistProfile()
            refreshHullCapacity(fillHull: false)
            statusMessage = "Forge Bay upgraded \(blueprint.name) to Lv\(nextLevel)."
            result = .upgraded(id, level: nextLevel)
        case .readyToMount(let level):
            loadout.equip(id, to: blueprint.slot)
            refreshHullCapacity(fillHull: false)
            statusMessage = "Mounted archived blueprint \(blueprint.name) Lv\(level)."
            result = .mounted(id, level: level)
        case .locked(let requiredTier):
            statusMessage = "Forge Bay locked until unlock tier \(requiredTier)."
            result = .locked(requiredTier: requiredTier)
        case .equipped(let level):
            statusMessage = "\(blueprint.name) Lv\(level) is already mounted."
            result = .alreadyEquipped
        case .slotFilled(let slot):
            statusMessage = "\(slot.displayName) slot is already occupied this run."
            result = .slotFilled(slot)
        case .insufficientMaterials(let summary):
            statusMessage = "Need \(summary)."
            result = .insufficientMaterials(summary)
        }

        return result
    }

    func equippedBlueprint(for slot: EquipmentSlot) -> EquipmentBlueprint? {
        guard let id = loadout.blueprintID(for: slot) else {
            return nil
        }
        return EquipmentSystem.definition(for: id)
    }

    func equippedBlueprintLevel(for slot: EquipmentSlot) -> Int {
        guard let id = loadout.blueprintID(for: slot) else {
            return 0
        }
        return blueprintLevel(for: id)
    }

    func isBlueprintArchived(_ id: EquipmentBlueprintID) -> Bool {
        archivedBlueprints.contains(id)
    }

    func blueprintLevel(for id: EquipmentBlueprintID) -> Int {
        if archivedBlueprints.contains(id) {
            return min(EquipmentSystem.maxLineLevel, max(1, blueprintLevels[id] ?? 1))
        }
        return 0
    }

    func maxBlueprintLevel(for blueprint: EquipmentBlueprint) -> Int {
        EquipmentSystem.maxLevel(for: unlockTier)
    }

    func nextRecipeSummary(for blueprint: EquipmentBlueprint) -> String? {
        let currentLevel = blueprintLevel(for: blueprint.id)
        let maxLevel = maxBlueprintLevel(for: blueprint)
        guard currentLevel < maxLevel else {
            return nil
        }
        let recipe = EquipmentSystem.upgradeRecipe(for: blueprint, targetLevel: max(currentLevel + 1, 1))
        return EquipmentSystem.recipeSummary(for: recipe)
    }

    func mountArchivedBlueprint(for slot: EquipmentSlot) -> EquipmentCraftResult {
        guard phase == .shop else {
            return .invalidPhase
        }
        guard let blueprint = archivedBlueprintOptions(for: slot).first else {
            statusMessage = "No archived \(slot.displayName.lowercased()) module is ready yet."
            return .insufficientMaterials("Archive a module first")
        }
        if loadout.blueprintID(for: slot) == blueprint.id {
            statusMessage = "\(blueprint.name) Lv\(blueprintLevel(for: blueprint.id)) is already mounted."
            return .alreadyEquipped
        }
        if let existing = loadout.blueprintID(for: slot), existing != blueprint.id {
            statusMessage = "\(slot.displayName) slot is already occupied this run."
            return .slotFilled(slot)
        }

        loadout.equip(blueprint.id, to: slot)
        refreshHullCapacity(fillHull: false)
        let level = blueprintLevel(for: blueprint.id)
        statusMessage = "Mounted archived blueprint \(blueprint.name) Lv\(level)."
        return .mounted(blueprint.id, level: level)
    }

    func cycleArchivedBlueprint(for slot: EquipmentSlot) -> EquipmentCraftResult {
        guard phase == .shop else {
            return .invalidPhase
        }

        let options = archivedBlueprintOptions(for: slot)
        guard let firstBlueprint = options.first else {
            statusMessage = "No archived \(slot.displayName.lowercased()) module is ready yet."
            return .insufficientMaterials("Archive a module first")
        }

        let current = loadout.blueprintID(for: slot)
        let nextBlueprint: EquipmentBlueprint

        if
            let current,
            let currentIndex = options.firstIndex(where: { $0.id == current }),
            options.count > 1
        {
            nextBlueprint = options[(currentIndex + 1) % options.count]
        } else if current == firstBlueprint.id {
            let level = blueprintLevel(for: firstBlueprint.id)
            statusMessage = "\(firstBlueprint.name) Lv\(level) is the only archived \(slot.displayName.lowercased()) module."
            return .alreadyEquipped
        } else {
            nextBlueprint = firstBlueprint
        }

        loadout.equip(nextBlueprint.id, to: slot)
        refreshHullCapacity(fillHull: false)
        let level = blueprintLevel(for: nextBlueprint.id)
        statusMessage = "Mounted archived blueprint \(nextBlueprint.name) Lv\(level)."
        return .mounted(nextBlueprint.id, level: level)
    }

    func launchNextWaveIfPossible() {
        startNextWaveFromShop(triggeredByKeyboard: false)
    }

    func archivedBlueprintOptions(for slot: EquipmentSlot) -> [EquipmentBlueprint] {
        EquipmentSystem.allBlueprints.filter { $0.slot == slot && archivedBlueprints.contains($0.id) }
    }

    var timeUntilShopLaunchReady: TimeInterval {
        max(0, shopLaunchAvailableAt - timeProvider())
    }

    private func startNextWaveFromShop(triggeredByKeyboard: Bool) {
        guard phase == .shop else {
            return
        }

        let remaining = timeUntilShopLaunchReady
        guard remaining <= 0 else {
            statusMessage = "Hangar clamps still cycling. Review upgrades and relaunch in \(String(format: "%.1f", remaining))s."
            return
        }

        if triggeredByKeyboard, !shopLaunchArmed {
            statusMessage = "Release Space after the firefight, then press it again to launch."
            return
        }

        wave += 1
        comboMultiplier = 1
        clearBossTelemetry()
        shopLaunchArmed = true
        shopLaunchAvailableAt = 0
        let descriptor = SectorSystem.descriptor(for: wave)
        setSectorDescriptor(descriptor, status: descriptor.objectiveText)
        phase = .running
        repairToMaxHull()
        boostEnergy = 1.0
        resetInput()
        scene.startWave(descriptor: descriptor)
    }

    private func endRun() {
        lastRunScore = score
        clearBossTelemetry()
        statusMessage = "Run ended in \(sectorName). Press R or Space to relaunch."

        if score > bestScore {
            bestScore = score
        }
        highScores = updatedHighScores(after: score)

        let newTier = max(unlockTier, UpgradeSystem.tier(forBestScore: bestScore))
        unlockTier = newTier

        persistProfile()
    }

    private func refreshHullCapacity(fillHull: Bool) {
        let newMaxHull = currentModifiers().maxHull
        let hullDelta = newMaxHull - maxHull
        maxHull = newMaxHull

        if fillHull {
            hull = newMaxHull
            return
        }

        if hullDelta > 0 {
            hull += hullDelta
        }
        hull = min(hull, maxHull)
    }

    private func resetInput() {
        turnLeft = false
        turnRight = false
        thrust = false
        brake = false
        fire = false
        boost = false
        miningPulseRequested = false
    }

    private func clearBossTelemetry() {
        bossName = nil
        bossHull = 0
        bossMaxHull = 0
        bossPhase = 0
    }

    private func persistProfile() {
        profile = PersistentProfile(
            bestScore: bestScore,
            unlockTier: unlockTier,
            highScores: highScores,
            archivedBlueprints: archivedBlueprints.map(\.rawValue).sorted(),
            blueprintLevels: Dictionary(
                uniqueKeysWithValues: blueprintLevels.map { ($0.key.rawValue, $0.value) }
            )
        )
        do {
            try profileStore.saveProfile(profile)
        } catch {
            print("[warn] Failed to save profile: \(error)")
        }
    }

    private static func upgradeID(for keyCode: UInt16) -> UpgradeID? {
        switch keyCode {
        case 18:
            return .blasterDamage
        case 19:
            return .blasterFireRate
        case 20:
            return .miningYield
        case 21:
            return .tractorRadius
        case 23:
            return .maxHull
        case 22:
            return .thrustPower
        case 26:
            return .turnRate
        case 28:
            return .miningPulse
        default:
            return nil
        }
    }

    private func updatedHighScores(after newScore: Int) -> [Int] {
        (highScores + [max(0, newScore)])
            .sorted(by: >)
            .prefix(10)
            .map { $0 }
    }
}
