# Ship Equipment Roadmap

## Goal
Extend the current between-wave upgrade loop into a build-and-attach equipment system where mined resources and salvage pickups become actual ship modules, not only abstract ore currency.

## Design Direction
- Keep the current instant-buy upgrade tracks for baseline progression.
- Add a second layer called `Forge Bay` for craftable equipment with visible attachment slots.
- Use resources for recipes and salvage for special activation parts.
- Make equipment run-based first, then add persistent blueprint unlocks later.

## Equipment Slots
- Nose Tool: mining drill, focused blaster, piercing lance.
- Port Utility: tractor booster, ore scanner, shield capacitor.
- Starboard Utility: afterburner reservoir, decoy emitter, salvage magnet.
- Core Module: reactor, combo stabilizer, pulse condenser.
- Hull Plating: reinforced armor, crystal mesh, volatile dampener.

## Existing Materials To Reuse
- Iron Ore: cheap structural recipes.
- Copper Ore: power routing and fire-rate recipes.
- Gold Ore: premium weapon and reactor recipes.
- Crystal Shards: scanner, tractor, and beam amplification recipes.
- Rare Gems: top-tier boss and endgame modules.
- Shield Salvage: required component for defensive modules.
- Ore Cache Salvage: recipe catalyst for economic modules.
- Afterburner Salvage: required component for mobility modules.

## Example Craftable Equipment
### Early Game
- Rivet Drill
  - Cost: 10 Iron, 4 Copper
  - Effect: mining pulse deals +1 to basalt and crystal asteroids.
- Salvage Clamp
  - Cost: 8 Iron, 6 Crystal
  - Effect: salvage pickup radius increased beyond normal tractor pull.
- Booster Baffles
  - Cost: 8 Copper, 1 Afterburner Salvage
  - Effect: lower boost drain and faster post-boost control recovery.

### Mid Game
- Prism Extractor
  - Cost: 10 Copper, 8 Crystal, 3 Gold
  - Effect: crystal and volatile drops spawn one extra shard occasionally.
- Bulwark Lattice
  - Cost: 12 Iron, 6 Gold, 1 Shield Salvage
  - Effect: adds one temporary armor pip before hull damage.
- Combo Flywheel
  - Cost: 8 Copper, 6 Gold, 1 Ore Cache Salvage
  - Effect: extends combo timer after drone kills.

### Boss / Late Game
- Foreman Breaker Lance
  - Cost: 10 Gold, 10 Crystal, 3 Rare Gems
  - Effect: concentrated shot bonus against foreman-class enemies.
- Singularity Core
  - Cost: 8 Gold, 8 Crystal, 5 Rare Gems
  - Effect: mining pulse briefly stuns drones and drags rare drops harder.
- Gemglass Plating
  - Cost: 14 Iron, 6 Crystal, 4 Rare Gems
  - Effect: improves hull cap and converts one fatal hit into shield collapse.

## Between-Wave Flow
- `Shop`: keep current numeric upgrades.
- `Forge Bay`: new tab or lower panel beside upgrades.
- Player chooses a slot, sees craftable blueprints, recipe costs, and currently attached module.
- Attach action is instant between waves.
- Swapping equipment refunds only salvage catalysts, not ores, to preserve meaningful choices.

## Runtime Behavior
- Equipment should live in `RunEquipmentLoadout` and reset each run.
- Crafted modules modify `GameplayModifiers` the same way upgrade tracks do.
- Multiple modules can stack only when explicitly marked stackable.
- Boss-specific equipment should interact with foreman waves, not trivialize normal waves.

## Persistence Plan
### Phase 1
- Run-only crafted equipment.
- No persistent inventory.
- Blueprint list is fixed and unlocked by score tier.

### Phase 2
- Persistent blueprint unlocks tied to `bestScore` and boss clears.
- Optional codex with discovered recipes.

### Phase 3
- Persistent salvage archive and meta-build planning before launch.

## UI Plan
- Add a slot strip with pixel silhouettes for `Nose`, `Port`, `Starboard`, `Core`, `Hull`.
- Crafted modules should show a small icon mounted on the ship preview in the shop.
- Hover or focus states should show recipe breakdown and effect summary.
- If a recipe is blocked, UI should say whether the blocker is `ores`, `salvage`, or `tier`.

## Code Structure Proposal
- `EquipmentSystem.swift`
  - `EquipmentSlot`
  - `EquipmentBlueprint`
  - `EquipmentRecipe`
  - `RunEquipmentLoadout`
- `GameplayModifiers`
  - extend with optional equipment-derived bonuses
- `GameViewModel`
  - own crafting validation and attachment state
- `GameRootView`
  - add Forge Bay panel and slot UI
- `GameScene`
  - consume finalized modifiers only, no crafting logic inside the scene

## Implementation Order
1. Add data model and 6-8 starter blueprints.
2. Add Forge Bay UI in the between-wave shop.
3. Hook crafted equipment into `GameplayModifiers`.
4. Add ship preview attachments in the hangar UI.
5. Add blueprint tier unlocks.
6. Add foreman-only recipes and rare gem sinks.

## Risks To Manage
- Do not overload the current shop screen; split upgrades and equipment cleanly.
- Keep recipe math readable so players can understand why a craft is blocked.
- Avoid stacking too many passive modifiers that make control feel muddy.
- Boss rewards should matter, but should not snowball wave 6+ balance instantly.
