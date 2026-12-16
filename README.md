# LYGameTank (`萌萌坦克`) — True 2.5D 45° Isometric Military Tank Combat

A native universal iOS 16.0+ **True 2.5D Realistic Military Tactical 45° Isometric** armored combat game built with **Swift + SpriteKit + SwiftUI/UIKit**, managed via **XcodeGen**, and automated for **TestFlight** distribution via GitHub Actions.

---

## Project Metadata

| Field | Value |
| :--- | :--- |
| **Project Name** | `LYGameTank` |
| **Bundle Display Name** | `萌萌坦克` |
| **Bundle Identifier** | `com.leongyutrading.lygametank` |
| **SKU** | `lygametank2026` |
| **Deployment Target** | iOS 16.0+ Universal (Full-Screen Edge-to-Edge on iPhone 16+ & iPad) |
| **In-Game UI Language** | Pure English |
| **Player Vehicle** | Option 02 — Desert Light Assault Tank (16-Direction Hull + Independent Dual-30mm Turret) |

---

## Architecture Highlights (STAGE 1-1: OPERATION CROSSING)

- **Full-Screen 45° Isometric Engine + Smooth Camera Follow**: Edge-to-edge `SKView` (`scaleMode = .resizeFill`) fills 100% of the display with zero black letterboxing. An `SKCameraNode` tracks the player smoothly across a `1600×1320` urban combat zone with directional look-ahead and impact screen shake.
- **360° Free Movement & Continuous Rigid-Body Physics**: Native UIKit multi-touch **360° Tactical Analog Joystick** (with outer 4-way cardinal compass ticks) paired with continuous circular rigid-body collision so tanks glide smoothly past ruined walls, sandbags, steel hedgehogs, and bridge guardrails without snagging.
- **16-Direction 2.5D Stereo Vehicle Rendering & Dynamic Y-Sorted Z-Order**: True 3D-projected isometric hull and independent dual-30mm turret sprites (`00`..`15`), persistent fading tread marks, ejected brass shell casings, and real-time Y-sorted `zPosition` occlusion behind/in front of buildings, bushes, and Command HQ.
- **Operation Crossing Battlefield**: Two-lane asphalt urban crossroads with zebra crosswalks, blast craters, shimmering water canal (impassable to tanks, shells fly over) spanned by 3 reinforced concrete bridges, collapsible red-brick ruins, sandbag emplacements, steel Czech hedgehogs, semi-transparent camouflage bushes, and the Allied Command HQ Bunker with rotating rooftop radar.
- **45-Second Boss Battle (`IRON BEHEMOTH`)**: Countdown switches to `WARNING: BOSS INCOMING`, the multi-turret armored dreadnought crosses the central concrete bridge with fan-spread autocannons, telegraphed charged heavy siege blasts, and progressive sparks/smoke damage VFX.
- **Hidden Debug Mode**: Tap `STAGE 1-1` in the top-left HUD **5 times** rapidly to toggle SpriteKit physics wireframes, FPS, and node count.

---

## Zero-Code Hot-Swap Resource Architecture (`GameAssets/`)

`GameAssets/` is linked as an Xcode Folder Reference (`type: folder` in `project.yml`) and loaded via [`AssetManager`](LYGameTank/Core/AssetManager.swift) and [`MapLoader`](LYGameTank/Core/MapLoader.swift). Replace any PNG or edit `stage_1_1.json` with zero Swift changes.

### 1. `GameAssets/Vehicles/` — 16-Direction 2.5D Isometric Units & Crates

Direction suffixes `_00` through `_15` step clockwise in 22.5° increments starting from North (`_00` = North, `_04` = East, `_08` = South, `_12` = West). Supports `@1x`, `@2x`, `@3x`.

| Asset Pattern | Base Size | Description |
| :--- | :--- | :--- |
| `player_desert_tank_hull_00`..`15` | `92×92` | Option 02 Desert Light Assault Tank 2.5D armored hull |
| `player_desert_tank_turret_00`..`15` | `92×92` | Independent rotating dual-30mm autocannon turret |
| `enemy_scout_00`..`15` | `84×84` | Red-and-black camo fast recon light tank |
| `enemy_medium_00`..`15` | `94×94` | Heavy armored olive-steel medium tank |
| `boss_iron_behemoth_00`..`15` | `172×172` | Stage 1 Boss multi-turret dreadnought |
| `item_hp_kit` | `84×84` | Glowing 3D green medical armor repair & max-HP upgrade crate |
| `item_bomb_crate` | `84×84` | Glowing 3D alert-orange tactical bomb crate |
| `item_weapon_power` | `84×84` | Glowing blue-gold plasma power core (upgrades weapon LV.1 → LV.2 3-Way → LV.3 5-Way Heavy Brick-Piercing) |

### 2. `GameAssets/Tiles/` — 2.5D Isometric Urban Props & Explosions

| Asset Base Name | Base Size | Description |
| :--- | :--- | :--- |
| `tile_ground` | `128×128` | War-torn desert gravel & earth ground tile |
| `prop_brick_ruin_full` / `_damaged` / `_critical` | `112×112` | Half-destroyed red-brick urban building (3 progressive damage stages) |
| `prop_rubble` | `96×96` | Passable collapsed brick rubble pile |
| `prop_sandbag` | `88×88` | Stacked 2.5D military sandbag emplacement |
| `prop_hedgehog` | `72×72` | Indestructible steel anti-tank Czech hedgehog |
| `prop_bush` | `96×96` | Dense camouflage bush cluster (fades semi-transparent when tanks enter) |
| `prop_crater` | `84×84` | Scorched 2.5D shell blast crater |
| `prop_hq_bunker` / `prop_hq_destroyed` | `128×128` | Allied Command HQ concrete bunker (with live spinning radar dish) |
| `fx_explosion_0`..`3` | `84×84` | 4-frame 2.5D layered explosion animation |

### 3. `GameAssets/Maps/stage_1_1.json` — Free-Coordinate Map Schema

Defines `worldWidth`/`worldHeight`, `roads` (asphalt segments & zebra `crosswalks`), `canal` & concrete `bridges`, `craters`, `structures` (`brick_ruin`, `sandbag`, `hedgehog`, `bush` at free `(x, y)` coordinates), `playerSpawn`, `hqPosition`, `enemySpawns`, `bossSpawn`, `bossTriggerSeconds: 45.0`, and unit/Boss stats.

---

## Local Build & TestFlight CI

```bash
brew install xcodegen
xcodegen generate --spec project.yml
open LYGameTank.xcodeproj
```

Pushing to `main` automatically runs [`.github/workflows/testflight.yml`](.github/workflows/testflight.yml), increments `CURRENT_PROJECT_VERSION` via `GITHUB_RUN_NUMBER`, archives the universal Release build, and uploads directly to TestFlight.
