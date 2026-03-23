import AppKit
import SwiftUI
import XCTest
@testable import RetroAsteroidMiner

private final class InMemoryProfileStore: ProfileStoring {
    var profile: PersistentProfile

    init(profile: PersistentProfile) {
        self.profile = profile
    }

    func loadProfile() throws -> PersistentProfile {
        profile
    }

    func saveProfile(_ profile: PersistentProfile) throws {
        self.profile = profile
    }
}

final class RetroAsteroidMinerTests: XCTestCase {
    func testSectorDescriptorMarksForemanWaves() {
        XCTAssertFalse(SectorSystem.descriptor(for: 4).isForemanWave)
        XCTAssertTrue(SectorSystem.descriptor(for: 5).isForemanWave)
        XCTAssertEqual(SectorSystem.descriptor(for: 5).threat, "High")
    }

    func testEncounterBalanceSmoothsEarlyWavesAndForemanSpikes() {
        XCTAssertEqual(BalanceSystem.asteroidCount(for: 1, isForemanWave: false), 5)
        XCTAssertEqual(BalanceSystem.asteroidCount(for: 4, isForemanWave: false), 8)
        XCTAssertEqual(BalanceSystem.regularDroneCount(for: 3), 1)
        XCTAssertEqual(BalanceSystem.asteroidCount(for: 5, isForemanWave: true), 5)
        XCTAssertEqual(BalanceSystem.foremanEscortCount(for: 5), 1)
        XCTAssertEqual(BalanceSystem.foremanHitPoints(for: 5), 23)
        XCTAssertGreaterThan(BalanceSystem.foremanFireCooldown(for: 5), 1.4)
    }

    func testUpgradeCostCurveIsMonotonicAndDeterministic() {
        for id in UpgradeID.allCases {
            var previous = 0
            for level in 0..<8 {
                let first = UpgradeSystem.cost(for: id, currentLevel: level)
                let second = UpgradeSystem.cost(for: id, currentLevel: level)

                XCTAssertEqual(first, second, "Cost should be deterministic for \(id) at level \(level)")
                XCTAssertGreaterThan(first, previous, "Cost should increase each level for \(id)")
                previous = first
            }
        }
    }

    func testUnlockTierThresholds() {
        XCTAssertEqual(UpgradeSystem.tier(forBestScore: 0), 1)
        XCTAssertEqual(UpgradeSystem.tier(forBestScore: 5999), 1)
        XCTAssertEqual(UpgradeSystem.tier(forBestScore: 6000), 2)
        XCTAssertEqual(UpgradeSystem.tier(forBestScore: 11999), 2)
        XCTAssertEqual(UpgradeSystem.tier(forBestScore: 12000), 3)
    }

    func testComboAndSalvageCurvesStayControlled() {
        XCTAssertEqual(BalanceSystem.comboScoreMultiplier(for: 1), 1.0, accuracy: 0.0001)
        XCTAssertEqual(BalanceSystem.comboScoreMultiplier(for: 6), 2.2, accuracy: 0.0001)
        XCTAssertEqual(BalanceSystem.comboScoreMultiplier(for: 12), 2.2, accuracy: 0.0001)
        XCTAssertLessThan(BalanceSystem.salvageDropChance(for: 3), 0.21)
        XCTAssertGreaterThan(BalanceSystem.salvageDropChance(for: 8), BalanceSystem.salvageDropChance(for: 3))
        XCTAssertLessThanOrEqual(BalanceSystem.salvageDropChance(for: 30), 0.28)
    }

    func testResourceTiersIncreaseWithAsteroidDifficulty() {
        XCTAssertEqual(ResourceSystem.kind(for: .basalt, wave: 1), .ironOre)
        XCTAssertEqual(ResourceSystem.kind(for: .crystal, wave: 6), .crystalShards)
        XCTAssertEqual(ResourceSystem.kind(for: .volatile, wave: 5), .goldOre)
        XCTAssertEqual(ResourceSystem.kind(for: .titan, wave: 10), .rareGems)
        XCTAssertGreaterThan(
            ResourceSystem.oreValue(for: .rareGems, wave: 10),
            ResourceSystem.oreValue(for: .ironOre, wave: 1)
        )
    }

    func testResourceFlashLabelsStayShortAndReadable() {
        XCTAssertEqual(ResourceKind.ironOre.flashLabel, "IRON")
        XCTAssertEqual(ResourceKind.copperOre.flashLabel, "COPPER")
        XCTAssertEqual(ResourceKind.goldOre.flashLabel, "GOLD")
        XCTAssertEqual(ResourceKind.crystalShards.flashLabel, "CRYSTAL")
        XCTAssertEqual(ResourceKind.rareGems.flashLabel, "GEM")
    }

    func testBossTelemetrySyncsAndClears() {
        let store = InMemoryProfileStore(profile: .default)
        let viewModel = GameViewModel(profileStore: store)

        viewModel.syncBossTelemetry(name: "FOREMAN", hull: 18, maxHull: 24, phase: 2)
        XCTAssertEqual(viewModel.bossName, "FOREMAN")
        XCTAssertEqual(viewModel.bossHull, 18)
        XCTAssertEqual(viewModel.bossMaxHull, 24)
        XCTAssertEqual(viewModel.bossPhase, 2)

        viewModel.syncBossTelemetry(name: nil, hull: 0, maxHull: 0, phase: 0)
        XCTAssertNil(viewModel.bossName)
        XCTAssertEqual(viewModel.bossHull, 0)
        XCTAssertEqual(viewModel.bossMaxHull, 0)
        XCTAssertEqual(viewModel.bossPhase, 0)
    }

    func testForemanAttackProfileEscalatesAcrossPhases() {
        let phase1 = BalanceSystem.foremanAttackProfile(for: 5, hull: 23, maxHull: 23)
        let phase2 = BalanceSystem.foremanAttackProfile(for: 5, hull: 14, maxHull: 23)
        let phase3 = BalanceSystem.foremanAttackProfile(for: 5, hull: 6, maxHull: 23)

        XCTAssertEqual(phase1.phase, .phase1)
        XCTAssertEqual(phase2.phase, .phase2)
        XCTAssertEqual(phase3.phase, .phase3)
        XCTAssertLessThan(phase2.cooldown, phase1.cooldown)
        XCTAssertLessThan(phase3.cooldown, phase2.cooldown)
        XCTAssertGreaterThanOrEqual(phase2.volleyCount, phase1.volleyCount)
        XCTAssertGreaterThanOrEqual(phase3.volleyCount, phase2.volleyCount)
        XCTAssertGreaterThan(phase3.bulletSpeed, phase2.bulletSpeed)
    }

    func testWAndSMapToThrustAndBrakeDuringRun() {
        let store = InMemoryProfileStore(profile: .default)
        let viewModel = GameViewModel(profileStore: store)

        viewModel.startOrRestart()

        viewModel.handleKeyDown(13) // W
        viewModel.handleKeyDown(1) // S

        var input = viewModel.currentInputState()
        XCTAssertTrue(input.thrust)
        XCTAssertTrue(input.brake)

        viewModel.handleKeyUp(13)
        viewModel.handleKeyUp(1)

        input = viewModel.currentInputState()
        XCTAssertFalse(input.thrust)
        XCTAssertFalse(input.brake)
    }

    func testPersistentProfileRoundTrip() throws {
        let profile = PersistentProfile(
            bestScore: 8123,
            unlockTier: 2,
            highScores: [8123, 6400, 3900],
            archivedBlueprints: ["rivetDrill"],
            blueprintLevels: ["rivetDrill": 2]
        )
        let data = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(PersistentProfile.self, from: data)
        XCTAssertEqual(decoded, profile)
    }

    func testHighScoresPersistSortedAndTrimmedToTopTen() {
        let store = InMemoryProfileStore(profile: .default)
        let viewModel = GameViewModel(profileStore: store)

        let scores = [120, 980, 430, 2100, 75, 1600, 845, 510, 1320, 3000, 2500, 640]

        for score in scores {
            viewModel.startOrRestart()
            viewModel.grant(score: score)
            viewModel.applyPlayerDamage(3)
            viewModel.applyPlayerDamage(3)
            viewModel.applyPlayerDamage(3)
        }

        XCTAssertEqual(viewModel.highScores.count, 10)
        XCTAssertEqual(viewModel.highScores.first, 3000)
        XCTAssertEqual(viewModel.highScores, viewModel.highScores.sorted(by: >))
        XCTAssertFalse(viewModel.highScores.contains(75))
        XCTAssertEqual(store.profile.highScores.count, 10)
    }

    func testSpaceLaunchesNextWaveFromShopAfterHangarDelayAndSpaceRelease() {
        let store = InMemoryProfileStore(profile: .default)
        var currentTime: TimeInterval = 10
        let viewModel = GameViewModel(profileStore: store, timeProvider: { currentTime })

        viewModel.startOrRestart()
        viewModel.handleKeyDown(49) // fire held into wave clear
        viewModel.sceneDidClearWave()

        XCTAssertEqual(viewModel.phase, .shop)
        XCTAssertEqual(viewModel.wave, 1)

        viewModel.handleKeyDown(49)
        XCTAssertEqual(viewModel.phase, .shop)
        XCTAssertEqual(viewModel.wave, 1)

        currentTime += 1.0
        viewModel.handleKeyUp(49)
        viewModel.handleKeyDown(49)

        XCTAssertEqual(viewModel.phase, .running)
        XCTAssertEqual(viewModel.wave, 2)
    }

    func testShopLaunchButtonHonorsHangarDelay() {
        let store = InMemoryProfileStore(profile: .default)
        var currentTime: TimeInterval = 20
        let viewModel = GameViewModel(profileStore: store, timeProvider: { currentTime })

        viewModel.startOrRestart()
        viewModel.sceneDidClearWave()

        viewModel.launchNextWaveIfPossible()
        XCTAssertEqual(viewModel.phase, .shop)
        XCTAssertEqual(viewModel.wave, 1)

        currentTime += 1.0
        viewModel.launchNextWaveIfPossible()
        XCTAssertEqual(viewModel.phase, .running)
        XCTAssertEqual(viewModel.wave, 2)
    }

    func testLaunchingNextWaveSpawnsEncounterNodesInPersistentScene() {
        let store = InMemoryProfileStore(profile: .default)
        var currentTime: TimeInterval = 30
        let viewModel = GameViewModel(profileStore: store, timeProvider: { currentTime })
        let scene = viewModel.scene

        viewModel.startOrRestart()
        XCTAssertTrue(scene.children.contains(where: { $0.name == "asteroid" || $0.name == "drone" }))

        viewModel.sceneDidClearWave()
        currentTime += 1.0
        viewModel.launchNextWaveIfPossible()

        XCTAssertTrue(scene === viewModel.scene)
        XCTAssertEqual(viewModel.phase, .running)
        XCTAssertEqual(viewModel.wave, 2)
        XCTAssertTrue(scene.children.contains(where: { $0.name == "asteroid" || $0.name == "drone" }))
    }

    func testShopPurchaseValidationRejectsInsufficientOreAndCapExceeded() {
        let store = InMemoryProfileStore(profile: .default)
        let viewModel = GameViewModel(profileStore: store)

        viewModel.startOrRestart()
        viewModel.sceneDidClearWave() // transitions to shop and grants wave-clear ore

        let insufficient = viewModel.purchaseUpgrade(.miningPulse)
        if case .insufficientOre = insufficient {
            // Expected
        } else {
            XCTFail("Expected insufficient ore validation")
        }

        viewModel.grant(ore: 10_000)

        let maxLevel = UpgradeSystem.maxRunLevel(unlockTier: viewModel.unlockTier)
        for _ in 0..<maxLevel {
            let result = viewModel.purchaseUpgrade(.blasterDamage)
            if case .purchased = result {
                // Expected
            } else {
                XCTFail("Expected successful purchase before cap, got \(result)")
            }
        }

        let capped = viewModel.purchaseUpgrade(.blasterDamage)
        XCTAssertEqual(capped, .atCap(maxLevel: maxLevel))
    }

    func testForgeBayCraftConsumesCargoAndAppliesEquipmentModifiers() {
        let store = InMemoryProfileStore(profile: .default)
        let viewModel = GameViewModel(profileStore: store)

        viewModel.startOrRestart()
        viewModel.sceneDidClearWave()
        viewModel.collectResource(.ironOre, count: 10)
        viewModel.collectResource(.copperOre, count: 4)

        let result = viewModel.craftEquipment(.rivetDrill)
        XCTAssertEqual(result, .crafted(.rivetDrill, level: 1))
        XCTAssertEqual(viewModel.cargo.count(for: .ironOre), 0)
        XCTAssertEqual(viewModel.cargo.count(for: .copperOre), 0)
        XCTAssertEqual(viewModel.equippedBlueprint(for: .nose)?.id, .rivetDrill)
        XCTAssertEqual(viewModel.blueprintLevel(for: .rivetDrill), 1)
        XCTAssertEqual(viewModel.currentModifiers().pulseAsteroidBonusDamage, 1)

        let duplicate = viewModel.craftEquipment(.rivetDrill)
        XCTAssertEqual(duplicate, .alreadyEquipped)
    }

    func testBlueprintUpgradeLevelsPersistAndScaleModifiers() {
        let store = InMemoryProfileStore(profile: PersistentProfile(bestScore: 6500, unlockTier: 2))
        let viewModel = GameViewModel(profileStore: store)

        viewModel.startOrRestart()
        viewModel.sceneDidClearWave()
        viewModel.collectResource(.ironOre, count: 24)
        viewModel.collectResource(.copperOre, count: 12)
        viewModel.collectResource(.goldOre, count: 3)

        XCTAssertEqual(viewModel.craftEquipment(.rivetDrill), .crafted(.rivetDrill, level: 1))
        XCTAssertEqual(viewModel.craftEquipment(.rivetDrill), .upgraded(.rivetDrill, level: 2))
        XCTAssertEqual(viewModel.blueprintLevel(for: .rivetDrill), 2)
        XCTAssertEqual(viewModel.currentModifiers().pulseAsteroidBonusDamage, 2)
        XCTAssertEqual(viewModel.currentModifiers().miningYieldBonus, 2)

        let reloaded = GameViewModel(profileStore: store)
        XCTAssertEqual(reloaded.blueprintLevel(for: .rivetDrill), 2)
    }

    func testArchivedBlueprintsPersistAcrossRunsAndMountWithoutCargo() {
        let store = InMemoryProfileStore(profile: .default)
        let currentTime: TimeInterval = 50
        let viewModel = GameViewModel(profileStore: store, timeProvider: { currentTime })

        viewModel.startOrRestart()
        viewModel.sceneDidClearWave()
        viewModel.collectResource(.ironOre, count: 10)
        viewModel.collectResource(.copperOre, count: 4)
        XCTAssertEqual(viewModel.craftEquipment(.rivetDrill), .crafted(.rivetDrill, level: 1))

        let reloaded = GameViewModel(profileStore: store, timeProvider: { currentTime })
        XCTAssertTrue(reloaded.isBlueprintArchived(.rivetDrill))
        XCTAssertEqual(reloaded.blueprintLevel(for: .rivetDrill), 1)

        reloaded.startOrRestart()
        reloaded.sceneDidClearWave()

        XCTAssertEqual(reloaded.mountArchivedBlueprint(for: .nose), .mounted(.rivetDrill, level: 1))
    }

    func testCycleArchivedBlueprintRotatesThroughCompatibleSlotModules() {
        let store = InMemoryProfileStore(profile: .default)
        let viewModel = GameViewModel(profileStore: store)

        viewModel.startOrRestart()
        viewModel.sceneDidClearWave()
        viewModel.collectResource(.ironOre, count: 12)
        viewModel.collectResource(.copperOre, count: 16)
        viewModel.collectResource(.goldOre, count: 6)

        XCTAssertEqual(viewModel.craftEquipment(.rivetDrill), .crafted(.rivetDrill, level: 1))
        XCTAssertEqual(viewModel.craftEquipment(.focusedBlaster), .crafted(.focusedBlaster, level: 1))
        XCTAssertEqual(viewModel.archivedBlueprintOptions(for: .nose).map(\.id), [.rivetDrill, .focusedBlaster])
        XCTAssertEqual(viewModel.equippedBlueprint(for: .nose)?.id, .focusedBlaster)

        XCTAssertEqual(viewModel.cycleArchivedBlueprint(for: .nose), .mounted(.rivetDrill, level: 1))
        XCTAssertEqual(viewModel.equippedBlueprint(for: .nose)?.id, .rivetDrill)

        XCTAssertEqual(viewModel.cycleArchivedBlueprint(for: .nose), .mounted(.focusedBlaster, level: 1))
        XCTAssertEqual(viewModel.equippedBlueprint(for: .nose)?.id, .focusedBlaster)
    }

    @MainActor
    func testShopOverlayCanRenderAfterWaveOneClear() {
        let store = InMemoryProfileStore(profile: .default)
        let viewModel = GameViewModel(profileStore: store)
        let hostingView = NSHostingView(rootView: GameRootView(viewModel: viewModel))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )

        window.contentView = hostingView
        defer { window.orderOut(nil) }

        viewModel.startOrRestart()
        viewModel.sceneDidClearWave()

        hostingView.frame = window.contentView?.bounds ?? NSRect(x: 0, y: 0, width: 1280, height: 820)
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        XCTAssertEqual(viewModel.phase, .shop)
    }

    func testForgeBayRespectsTierLocks() {
        let store = InMemoryProfileStore(profile: .default)
        let viewModel = GameViewModel(profileStore: store)

        viewModel.startOrRestart()
        viewModel.sceneDidClearWave()
        viewModel.collectResource(.ironOre, count: 20)
        viewModel.collectResource(.goldOre, count: 8)
        viewModel.collectSalvage(.shield, count: 1)

        let result = viewModel.craftEquipment(.bulwarkLattice)
        XCTAssertEqual(result, .locked(requiredTier: 2))
    }
}
