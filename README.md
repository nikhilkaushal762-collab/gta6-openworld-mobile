# Vice Apex — 3D Open-World Action Game (Godot 4.8 Android)

A complete, playable GTA 6-inspired 3D open-world action game built with **Godot 4.8 (Mobile / Vulkan Renderer)** featuring a **4 km × 4 km** multi-biome world, **20 distinct realistic CC0 vehicle models** (cars, police, fire truck, ambulance, tanks, fighter jets, airliners, helicopters, inter-city train & metro), **12 rigged animated humanoid character archetypes**, **9 weapons**, **18 story missions**, and **offline neural voiceovers in both English and Hindi**.

## Download Android APK

Grab the compiled `ViceApex-v1.0.0.apk` directly from the **[Releases (`v1.0.0`)](../../releases/latest)** page!

> Requires Android 7.0+ (`minSdk 24`, `targetSdk 36`, `arm64-v8a`).

## Key Features

- **Engine & Rendering**: Godot 4.8 Mobile/Vulkan renderer, dynamic sun/skybox day-night cycle, ACES Filmic tonemapping, glow/bloom, real-time shadows, biome-tinted atmospheric fog, and 8 Poly Haven PBR texture sets (albedo, normal, roughness).
- **Zero Primitive Placeholders**: Automated asset pipeline (`tools/download_assets.py`) downloads and verifies **102 CC0 `.glb` 3D models** (vehicles, real articulated tires/wheels, rigged characters with skeletal animations, weapons, skyscrapers, landmarks, bridges, trees, rocks, props) and **24 PBR texture maps**.
- **True 4-Wheel Uneven-Terrain Suspension Physics**: Custom `RigidBody3D` raycast spring-damper suspension with independent wheel articulation, pitch/roll/bounce/weight transfer, low snow/ice traction, vehicle damage → smoke → fire → **full explosion ("blasting")** with shockwave physics impulse and charred wreckage state.
- **Strictly Fixed Driving Camera**: Constant chase distance (`7.8 m` cars / `22.0 m` aircraft) and constant FOV (`60°` / `62°`) — zero speed-based zoom or pull-back.
- **Massive 4 km × 4 km Multi-Biome World** (`8 × 8` chunk streaming):
  - **Neon Coastal Metropolis** + Satellite Coastal City
  - **Desert Region** (sand dunes, mesas, desert highway)
  - **Snow & Ice Region** (low-traction frozen lake & icy roads)
  - **Mountain Region** (winding uneven switchbacks, canyon arch bridge)
  - **Inter-City Train Network** & **Elevated Metro System** (moving multi-car rideable trains + fast-transit)
  - **Airport** (800 m runway, control tower, hangars, flyable airliner/prop plane/helicopter)
  - **Interactive Landmarks**: Car Dealership/Showroom (stealing triggers wanted stars), Car Garage/Mods, Food Hub, Gun Shop, Military Base (5-star lockdown, tanks & fighter jets), Police Station, Fire Station (water cannon), Hospital (respawn point).
- **Weapons & Balanced Economy**:
  - Free starter loadout: **USP Pistol** & **AK-47**
  - Gun Shop unlockables: Shotgun (`1,500`), SMG (`1,800`), Sniper Rifle (`2,500`), Grenades (`800`), **Flamethrower** (`4,000`), **RPG Launcher** (`5,000`), **Minigun** (`6,000`)
  - Food Hub meals: `50`–`150` coins | Garage repair: `200` coins | Paint/Spoiler/Engine/Armor mods: `400`–`1,000` coins | Mission rewards: `1,000`–`5,000` coins
- **18 Playable Story Missions + Offline Bilingual Voiceovers (English + Hindi)**:
  - **114 pre-generated offline neural TTS MP3s** (`tools/generate_voiceovers.py` using `edge-tts`) covering English & Hindi briefings, objectives, and completion dialogue.
  - Switch **English / हिन्दी (Hindi)** live inside Settings for instant voiceover & subtitle switching.
  - Full-screen stylized **RESPECT** and **BUSTED** outcome overlays with custom victory/fail audio stings.

## Build From Source

```bash
# 1. Fetch CC0 3D models & Poly Haven PBR textures
python3 tools/download_assets.py

# 2. Generate offline English & Hindi neural voiceovers + SFX WAVs
python3 tools/generate_voiceovers.py

# 3. Validate project import & assets headlessly in Godot 4.8
godot4 --headless --path . --import --quit
godot4 --headless --path . -s tools/verify_game.gd

# 4. Export installable Android APK (Gradle build)
godot4 --headless --path . --export-debug "Android" builds/ViceApex-v1.0.0.apk
```

## Asset Attribution

All 3D models and textures are CC0 1.0 Public Domain sourced via automated scripts from:
- [mintdotgg/free-3d-models](https://github.com/mintdotgg/free-3d-models) (CC0 1.0 realistic vehicles, buildings, trees, props)
- [Touhid-HZ/shooter-asset-library](https://github.com/Touhid-HZ/shooter-asset-library) (CC0 1.0 Quaternius & Kenney weapons, characters, rails)
- [NoLimitNexus/game-models](https://github.com/NoLimitNexus/game-models) (CC0 1.0 rigged modular humanoids & Quaternius `Rig_Medium` animations)
- [Poly Haven](https://polyhaven.com/) (CC0 1.0 PBR texture sets)
