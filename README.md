# LYGameTank (`萌萌坦克`)

A native universal iOS 16.0+ **2.5D Realistic Military Tactical Isometric** tank combat game built with **Swift + SpriteKit + SwiftUI/UIKit**, managed via **XcodeGen** and automated for **TestFlight** deployment via GitHub Actions.

---

## Project Metadata

| Field | Value |
| :--- | :--- |
| **Project Name** | `LYGameTank` |
| **Bundle Display Name** | `萌萌坦克` |
| **Bundle Identifier** | `com.leongyutrading.lygametank` |
| **SKU** | `lygametank2026` |
| **Deployment Target** | iOS 16.0+ (Universal: iPhone 16+ Portrait & iPad Portrait/Landscape) |
| **In-Game UI Language** | Pure English |
| **Default Player Vehicle** | Option 02 — Desert Light Assault Tank (Dual 30mm Rapid Autocannons) |

---

## Core Features (STAGE 1-1: IRON FRONTIER)

- **Instant Play Launch**: Boots straight into active combat on `STAGE 1-1` with zero menu latency.
- **Adaptive SafeArea Ergonomics**:
  - **iPhone 16+**: Top tactical HUD + centered 2.5D battlefield + bottom tactile control deck (respects Dynamic Island and Home Indicator).
  - **iPad (Portrait & Landscape)**: Proportionally scaled large battlefield viewport with ergonomic bottom-left D-Pad and bottom-right `FIRE`/`BOMB` clusters.
- **Tactile Multi-Touch Controls**:
  - **4-Way Circular D-Pad**: Native UIKit multi-touch drag-and-slide steering with built-in **Corner Sliding** collision smoothing so tanks never snag on brick corners.
  - **`FIRE` Button**: Single tap or hold continuous rapid fire from alternating dual 30mm autocannons.
  - **`BOMB` Tactical Button**: Clears all enemy shells on screen, destroys regular enemy units, heavily damages the Boss, and triggers shockwave VFX + intense screen shake (starts with 2, max 5).
- **Phase 1 (0–45s)**: Continuous `enemy_scout` and `enemy_medium` waves, score accumulation, and supply crate drops (`HP Repair Kit` restores +25 armor AND raises max armor cap; `Bomb Crate` adds +1 tactical bomb).
- **Phase 2 (45s Boss Fight — `IRON BEHEMOTH`)**: `WARNING: BOSS INCOMING` alert banner, armored north gate breach, dedicated Boss HP bar, 3-way fan spread autocannons, telegraphed charged main siege cannon, and progressive sparks/smoke hull damage VFX.
- **Procedural Audio & Haptics**: Pure `AVAudioEngine` PCM synthesized military SFX (no external MP3s required) + `UIImpactFeedbackGenerator` haptics.
- **Hidden Debug Mode**: Rapidly tap the top-left `STAGE 1-1` label **5 times** within 2 seconds to toggle SpriteKit `showsPhysics`, `showsFPS`, and `showsNodeCount`.

---

## Zero-Code Hot-Swap Resource Architecture (`GameAssets/`)

`GameAssets/` is mounted directly into the App Bundle as a **Folder Reference** (`type: folder` in `project.yml`) and loaded through [`AssetManager`](LYGameTank/Core/AssetManager.swift) and [`MapLoader`](LYGameTank/Core/MapLoader.swift). You can replace any tank skin, tile texture, or map layout **without modifying a single line of Swift code**.

### 1. `GameAssets/Vehicles/` — Units & Supply Crates

Replace any PNG file (supports `@1x`, `@2x`, `@3x`; `AssetManager` selects the best match for the device screen scale and falls back to runtime CoreGraphics drawing if any file is absent). All vehicles should face **UP (North)**.

| Asset Base Name | Base Logical Size | Description |
| :--- | :--- | :--- |
| `player_desert_tank` | `64x64` (`@2x` 128, `@3x` 192) | Option 02 Desert Light Assault Tank (dual 30mm barrels) |
| `enemy_scout` | `64x64` | Fast recon light tank |
| `enemy_medium` | `64x64` | Medium armored battle tank |
| `boss_iron_behemoth` | `128x128` (`@2x` 256, `@3x` 384) | Stage 1 Boss multi-turret armored dreadnought |
| `item_hp_kit` | `48x48` | Green medical armor repair & max-HP upgrade crate |
| `item_bomb_crate` | `48x48` | Alert-orange tactical bomb crate |

### 2. `GameAssets/Tiles/` — Terrain & Explosions

| Asset Base Name | Base Logical Size | Description |
| :--- | :--- | :--- |
| `tile_ground` | `48x48` | Tactical desert sand / tarmac ground (`0`) |
| `tile_brick_full` | `48x48` | Intact rust-red brick wall (`1`) |
| `tile_brick_damaged` | `48x48` | Brick wall damage stage 1 |
| `tile_brick_critical` | `48x48` | Brick wall damage stage 2 |
| `tile_steel` | `48x48` | Indestructible anti-tank steel barrier (`2`) |
| `tile_sandbag` | `48x48` | Sandbag cover bunker (`3`) |
| `tile_water` | `48x48` | Canal waterway — blocks tanks, shells pass over (`4`) |
| `tile_bush` | `48x48` | Camouflage net — turns semi-transparent when tanks drive through (`5`) |
| `tile_hq_eagle` | `48x48` | Allied Command HQ Eagle bunker (`9`) |
| `tile_hq_destroyed` | `48x48` | Destroyed Command HQ bunker |
| `fx_explosion_0` .. `fx_explosion_3` | `64x64` | 4-frame 2.5D layered explosion animation |

> **Regenerating Default Assets**: If `GameAssets/` PNGs are deleted, Xcode's pre-build script automatically runs `Scripts/GenerateAssets.swift` using CoreGraphics. You can also run it manually on macOS:
> ```bash
> xcrun --sdk macosx swift Scripts/GenerateAssets.swift GameAssets
> ```

### 3. `GameAssets/Maps/` — Stage & Wave JSON Config

Edit `GameAssets/Maps/stage_1_1.json` to tune map layout, Boss arrival time (`bossTriggerSeconds: 45.0`), wave spawn cadence, drop probabilities, and Boss/unit stats.

**Grid Tile Codes (`13 columns × 15 rows`)**:
- `0` — Tactical sand / tarmac road
- `1` — Destructible rust-red brick wall (2 damage stages before destruction)
- `2` — Indestructible anti-tank steel barrier
- `3` — Sandbag bunker cover
- `4` — Canal waterway (impassable for tanks; projectiles fly over)
- `5` — Camouflage foliage net (semi-transparent cover)
- `9` — Allied Command HQ Eagle bunker

---

## Local Build (macOS + XcodeGen)

```bash
brew install xcodegen
xcodegen generate --spec project.yml
open LYGameTank.xcodeproj
```

---

## GitHub Actions TestFlight CI/CD

Workflow file: [`.github/workflows/testflight.yml`](.github/workflows/testflight.yml)

Every push to `main` installs XcodeGen, generates `LYGameTank.xcodeproj`, increments `CURRENT_PROJECT_VERSION` using `GITHUB_RUN_NUMBER`, archives a Release build, and uploads directly to TestFlight.

### Supported Repository Secrets

**Option 1 — Manual Certificate & Provisioning Profile (Recommended for fixed profiles):**
- `APP_STORE_CONNECT_API_KEY_ID` (or `ASC_KEY_ID`)
- `APP_STORE_CONNECT_ISSUER_ID` (or `ASC_ISSUER_ID`)
- `APP_STORE_CONNECT_PRIVATE_KEY` (or `ASC_KEY_P8`, raw PEM or Base64)
- `BUILD_CERTIFICATE_BASE64`
- `P12_PASSWORD`
- `PROVISIONING_PROFILE_BASE64`
- `KEYCHAIN_PASSWORD`

**Option 2 — Automatic Cloud Signing via App Store Connect API Key:**
- `APPLE_TEAM_ID`
- `ASC_KEY_ID` (or `APP_STORE_CONNECT_API_KEY_ID`)
- `ASC_ISSUER_ID` (or `APP_STORE_CONNECT_ISSUER_ID`)
- `ASC_KEY_P8` (or `APP_STORE_CONNECT_PRIVATE_KEY`)
