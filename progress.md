Original prompt: create this for browser: Retro Asteroid Miner — Classic vector-style asteroids but you're mining resources and upgrading your ship between waves. Use nano banana 2 for graphic assets

- 2026-03-22: Confirmed existing `retro-asteroid-miner` project is a macOS Swift game. Plan is to preserve that app and add a self-contained browser build in `web/`.
- 2026-03-22: Verified `GEMINI_API_KEY` is available and located shared tooling for Nano Banana image generation and browser game Playwright validation.
- 2026-03-22: Added browser project scaffold in `web/` with Vite, a canvas-based arcade loop, wave/shop/game-over states, responsive shell, and `render_game_to_text` plus deterministic `advanceTime(ms)` hooks.
- 2026-03-22: Generated Nano Banana 2 art for ship, standard asteroid, rare asteroid, pirate drone, ore pickup, and hangar panel into `web/public/assets/generated/`.
- 2026-03-22: Verified browser build with Vite and Playwright screenshots. Fixed automation-friendly title start, cleaned baked JPG backgrounds where practical, reverted HUD panel to a clean vector frame, and left enemy drones as vector outlines to avoid image artifacts.
- TODO: If more art polish is needed later, regenerate ship/drone/panel assets with alpha-safe output or run a stronger postprocess to remove checkerboard JPEG backgrounds.
- 2026-03-23: Replaced the player hull with a transparent miner-ship asset set inspired by the new sprite sheet and added a thrust-specific ship variant for acceleration feedback.
- 2026-03-23: Added procedural WebAudio SFX for firing, thrust, mining pulse, impacts, explosions, pickups, damage, upgrades, and wave clears; also upgraded projectile rendering with muzzle bursts, glowing beam trails, and impact sparks.
- 2026-03-23: Separated shop buy vs launch controls for keyboard use, added installed-upgrades summaries to the hangar and gameplay HUD, and made the right-side keyboard panel title-only.
- 2026-03-23: Expanded the hangar to 10 upgrades, added dynamic current-vs-next effect descriptions for stacked purchases, mapped quick-buy hotkeys to 1-0, and made shield level explicit in both the hangar and gameplay HUD.
- 2026-03-23: Replaced the generic enemy placeholder with a three-ship enemy fleet set inspired by the new sprite sheet: raider, fighter, and gunship variants with matching radii and movement weights.
