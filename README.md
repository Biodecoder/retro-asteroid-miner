# Retro Asteroid Miner

Revised arcade-style macOS mining shooter built with SwiftUI + SpriteKit.

This folder now also includes a browser build in [web](/Users/deryaunutmaz/GAMES-CODEX/retro-asteroid-miner/web) with a canvas-based wave/mining/shop loop and Nano Banana 2-generated art for the asteroid/resource set.

## What Changed

- Full visual overhaul with nebula backdrop, parallax starfield, vector glow overlays, camera shake, debris bursts, and textured ship/pirate art.
- New run features: `Shift` afterburner, combo multiplier with peak tracking, salvage pickups, shield charges, and foreman miniboss sectors every fifth wave.
- Expanded encounter set with crystal, volatile, and titan asteroids plus raider, spinner, and foreman pirate behaviors.
- Audio upgrade with looped background music and dedicated shoot, pickup, hit, pulse, and explosion cues.

## Gameplay Loop

`ready -> running (sector) -> hangar shop -> running ... -> gameOver -> restart`

- Endless sector progression with named sectors and escalating threat
- Crystal mining for ore, combo-scored kills, and between-sector upgrades
- Foreman waves every `5` sectors
- Persistent profile for `bestScore` and `unlockTier`

## Controls

- `A` / `Left`: rotate left
- `D` / `Right`: rotate right
- `W` / `Up`: thrust
- `Shift`: afterburner boost
- `Space`: fire, start/restart, or launch next sector from shop
- `M`: mining pulse
- `1...8`: buy hangar upgrades
- `R`: relaunch from ready/game-over

## Build

```bash
cd /Users/deryaunutmaz/GAMES-CODEX/retro-asteroid-miner
xcodegen generate
xcodebuild -project "RetroAsteroidMiner.xcodeproj" -scheme "RetroAsteroidMiner" -destination "platform=macOS" build
```

## Test

```bash
xcodebuild -project "RetroAsteroidMiner.xcodeproj" -scheme "RetroAsteroidMiner" -destination "platform=macOS" test
```

## Browser Version

```bash
cd /Users/deryaunutmaz/GAMES-CODEX/retro-asteroid-miner/web
npm install
npm run dev
```

Open [http://127.0.0.1:4178](http://127.0.0.1:4178).

## Assets

- Background/ship/pirate textures: `Sources/Assets/Sprites`
- Audio: `Sources/Assets/Audio`

## Profile Persistence

`~/Library/Application Support/RetroAsteroidMiner/profile.json`
