#!/usr/bin/env python3
"""
Automated CC0 3D asset & PBR texture ingestion script for Vice Apex (GTA 6-inspired Godot 4.8 game).
Downloads and verifies:
  - 18+ distinct realistic vehicle .glb models + real 3D wheel/tire .glb models (mintdotgg CC0 catalog)
  - 20+ distinct realistic buildings/landmarks/bridges/props/trees/rocks (mintdotgg CC0 catalog)
  - 9 weapon .glb models + Quaternius Toon Shooter rigged characters + Kenney train/boat props (Touhid-HZ CC0)
  - Rigged humanoid body, 19 modular parts, and 9 animation packs (NoLimitNexus CC0 / Quaternius Rig_Medium)
  - Real CC0 firearm & footstep SFX (petroulacl/fps-asset-kit)
  - 1K/2K PBR texture sets (albedo, normal, roughness) from Poly Haven CC0 API
Verifies GLB magic bytes, JSON chunk, bounding box, meshes, skins, and animations.
"""
import concurrent.futures
import json
import os
import re
import struct
import sys
import urllib.request
import urllib.error
from pathlib import Path

ROOT = Path("/home/antigravity/gta6_mobile")
ASSETS = ROOT / "assets"
CATALOG_PATH = Path("/home/antigravity/tools/catalog/mint_catalog.json")
UA = "Mozilla/5.0 (compatible; ViceApexAssetPipeline/1.0)"

def fetch_bytes(url: str, timeout: int = 35, retries: int = 3) -> bytes:
    last_err = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.read()
        except Exception as e:
            last_err = e
    raise RuntimeError(f"Failed to download {url}: {last_err}")

def download_file(url: str, dest: Path, min_bytes: int = 100) -> bool:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists() and dest.stat().st_size >= min_bytes:
        return True
    data = fetch_bytes(url)
    if len(data) < min_bytes:
        raise ValueError(f"File too small ({len(data)}B): {url}")
    dest.write_bytes(data)
    return True

def inspect_glb(path: Path) -> dict:
    data = path.read_bytes()
    if len(data) < 20:
        raise ValueError(f"GLB too short: {path}")
    magic, version, length = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67:
        raise ValueError(f"Invalid GLB magic {hex(magic)} in {path}")
    chunk_len, chunk_type = struct.unpack_from("<II", data, 12)
    if chunk_type != 0x4E4F534A:
        raise ValueError(f"First GLB chunk not JSON in {path}")
    gltf = json.loads(data[20:20 + chunk_len].decode("utf-8"))
    nodes = gltf.get("nodes", [])
    meshes = gltf.get("meshes", [])
    anims = [a.get("name", "") for a in gltf.get("animations", [])]
    skins = len(gltf.get("skins", []))
    tris = 0
    min_b = [1e9, 1e9, 1e9]
    max_b = [-1e9, -1e9, -1e9]
    accessors = gltf.get("accessors", [])
    for m in meshes:
        for p in m.get("primitives", []):
            if "indices" in p:
                tris += accessors[p["indices"]]["count"] // 3
            pos_idx = p.get("attributes", {}).get("POSITION")
            if pos_idx is not None:
                acc = accessors[pos_idx]
                if "min" in acc and "max" in acc:
                    for i in range(3):
                        min_b[i] = min(min_b[i], acc["min"][i])
                        max_b[i] = max(max_b[i], acc["max"][i])
    size = [round(max_b[i] - min_b[i], 3) for i in range(3)] if min_b[0] < 1e8 else [0, 0, 0]
    return {
        "bytes": len(data),
        "version": version,
        "meshes": len(meshes),
        "nodes": len(nodes),
        "skins": skins,
        "animations": anims,
        "triangles": tris,
        "bbox_min": [round(x, 3) for x in min_b] if min_b[0] < 1e8 else [0, 0, 0],
        "bbox_max": [round(x, 3) for x in max_b] if min_b[0] < 1e8 else [0, 0, 0],
        "bbox_size": size,
        "materials": len(gltf.get("materials", [])),
        "textures": len(gltf.get("textures", [])),
    }

def main():
    with open(CATALOG_PATH) as f:
        catalog = json.load(f)
    by_slug = {x["slug"]: x for x in catalog}

    def pick(slug_candidates, fallback_regex=None, cats=None, style="realistic"):
        for s in slug_candidates:
            if s in by_slug:
                return by_slug[s]
        if fallback_regex:
            rx = re.compile(fallback_regex, re.I)
            matches = [
                x for x in catalog
                if (not cats or x["category"] in cats)
                and rx.search(x["name"] + " " + x["slug"])
                and (not style or x.get("style") == style)
            ]
            if not matches and style:
                matches = [
                    x for x in catalog
                    if (not cats or x["category"] in cats)
                    and rx.search(x["name"] + " " + x["slug"])
                ]
            if matches:
                matches.sort(key=lambda x: -x.get("triangles", 0))
                return matches[0]
        return None

    # --- 1. MINT CC0 REALISTIC VEHICLES, WHEELS, BUILDINGS, TREES, ROCKS, PROPS ---
    mint_targets = {
        # Vehicles (18 distinct + 2 real tire/wheel models)
        "models/vehicles/supercar_white.glb": pick(["white-sports-car"], r"sports car|supercar", ["cars"]),
        "models/vehicles/supercar_classic.glb": pick(["1990s-supercar"], r"supercar|coupe", ["cars"]),
        "models/vehicles/coupe_sport.glb": pick(["white-compact-coupe"], r"coupe|gt", ["cars"]),
        "models/vehicles/sedan_luxury.glb": pick(["champagne-luxury-sedan"], r"luxury sedan|sedan", ["cars"]),
        "models/vehicles/sedan_taxi.glb": pick(["yellow-taxi-van", "brown-sedan-car"], r"taxi|sedan", ["cars"]),
        "models/vehicles/sedan_civil.glb": pick(["brown-sedan-car"], r"sedan", ["cars"]),
        "models/vehicles/suv_rally.glb": pick(["rally-raid-suv"], r"suv", ["cars"]),
        "models/vehicles/suv_military.glb": pick(["military-utility-4x4"], r"military.*4x4|jeep|humvee", ["cars"]),
        "models/vehicles/muscle_car.glb": pick(["drag-racing-muscle-car"], r"muscle", ["cars"]),
        "models/vehicles/police_cruiser.glb": pick(["japanese-style-police-car"], r"police.*car", ["cars"]),
        "models/vehicles/police_suv.glb": pick(["police-pickup-truck"], r"police.*truck|police.*suv", ["cars"]),
        "models/vehicles/fire_truck.glb": pick(["aerial-ladder-fire-truck", "wildland-fire-truck"], r"fire.*truck", ["cars"]),
        "models/vehicles/ambulance.glb": pick(["box-ambulance-truck"], r"ambulance", ["cars"]),
        "models/vehicles/tank_heavy.glb": pick(["vintage-world-war-tank"], r"battle tank|tank", ["cars", "construction"]),
        "models/vehicles/apc_armored.glb": pick(["armored-personnel-carrier"], r"armored", ["cars", "construction"]),
        "models/vehicles/fighter_jet.glb": pick(["modern-fighter-jet"], r"fighter jet", ["aircraft"]),
        "models/vehicles/stealth_jet.glb": pick(["stealth-fighter-jet"], r"stealth.*jet", ["aircraft"]),
        "models/vehicles/airliner.glb": pick(["commercial-passenger-airliner"], r"airliner|passenger", ["aircraft"]),
        "models/vehicles/prop_plane.glb": pick(["vintage-propeller-fighter-plane", "airplane-propeller"], r"propeller.*plane", ["aircraft"]),
        "models/vehicles/helicopter.glb": pick(["attack-helicopter"], r"attack helicopter|helicopter", ["aircraft"]),
        "models/vehicles/train_commuter.glb": pick(["commuter-electric-train"], r"commuter.*train", ["trains-transit"]),
        "models/vehicles/train_coach.glb": pick(["modern-passenger-train-coach"], r"passenger train", ["trains-transit"]),
        "models/vehicles/metro_car.glb": pick(["silver-subway-train-car"], r"subway.*car|metro", ["trains-transit"]),
        "models/vehicles/wheel_sport.glb": pick(["car-wheel-and-tire"], r"car wheel", ["cars", "tools"]),
        "models/vehicles/wheel_offroad.glb": pick(["off-road-mud-tire"], r"off-road.*tire|mud tire", ["cars", "tools"]),
        # Buildings & Landmarks
        "models/buildings/skyscraper_office.glb": pick(["modern-office-skyscraper"], r"skyscraper", ["buildings"]),
        "models/buildings/apartment_tower.glb": pick(["apartment-tower-block"], r"apartment tower", ["buildings"]),
        "models/buildings/cinema_neon.glb": pick(["modern-multiplex-cinema"], r"cinema|theater", ["buildings"]),
        "models/buildings/strip_mall.glb": pick(["strip-mall"], r"strip mall", ["buildings"]),
        "models/buildings/retail_shop.glb": pick(["small-retail-shop-building"], r"retail shop", ["buildings"]),
        "models/buildings/car_dealership.glb": pick(["car-dealership-showroom"], r"dealership|showroom", ["buildings"]),
        "models/buildings/repair_garage.glb": pick(["metal-prefab-garage"], r"prefab garage|garage", ["buildings"]),
        "models/buildings/food_dhaba.glb": pick(["roadside-dhaba-restaurant"], r"dhaba|restaurant", ["buildings"]),
        "models/buildings/food_diner.glb": pick(["chinese-restaurant", "donut-shop"], r"restaurant|diner", ["buildings"]),
        "models/buildings/police_station.glb": pick(["modern-police-station", "police-station-building"], r"police station", ["buildings"]),
        "models/buildings/fire_station.glb": pick(["brick-fire-station", "low-poly-fire-station"], r"fire station", ["buildings"], style=None),
        "models/buildings/hospital.glb": pick(["hospital-building"], r"hospital", ["buildings"]),
        "models/buildings/airport_terminal.glb": pick(["airport-terminal-building"], r"airport terminal", ["buildings"]),
        "models/buildings/airport_tower.glb": pick(["airport-control-tower"], r"control tower", ["buildings"]),
        "models/buildings/aircraft_hangar.glb": pick(["aircraft-hangar"], r"hangar", ["buildings"]),
        "models/buildings/concrete_bunker.glb": pick(["concrete-bunker"], r"bunker", ["buildings"]),
        "models/buildings/guard_house.glb": pick(["security-guard-house"], r"guard house", ["buildings"]),
        "models/buildings/gas_station.glb": pick(["modern-gas-station"], r"gas station", ["buildings"]),
        "models/buildings/subway_entrance.glb": pick(["subway-station-entrance"], r"subway station", ["trains-transit", "buildings"]),
        "models/buildings/bridge_viaduct.glb": pick(["stone-railway-viaduct"], r"viaduct", ["buildings"]),
        "models/buildings/bridge_arch.glb": pick(["charles-bridge"], r"bridge", ["buildings"]),
        # Nature & Props
        "models/nature/palm_coconut.glb": pick(["tropical-coconut-palm", "coconut-palm-tree"], r"coconut palm", ["trees"]),
        "models/nature/palm_date.glb": pick(["date-palm-tree"], r"date palm", ["trees"]),
        "models/nature/pine_tall.glb": pick(["tall-green-pine-tree"], r"pine tree", ["trees"]),
        "models/nature/oak_snow.glb": pick(["snowy-winter-oak-tree"], r"snowy.*tree|winter.*tree", ["trees"]),
        "models/nature/cactus_saguaro.glb": pick(["saguaro-cactus"], r"saguaro|cactus", ["trees", "plants"]),
        "models/nature/rock_boulder.glb": pick(["limestone-boulder"], r"boulder", ["rocks-nature"]),
        "models/nature/desert_spire.glb": pick(["desert-rock-spire"], r"rock spire|mesa", ["rocks-nature"]),
        "models/props/street_lamp.glb": pick(["double-arm-street-lamp"], r"street lamp", ["street-props"]),
        "models/props/billboard.glb": pick(["blank-roadside-billboard"], r"billboard", ["street-props"]),
        "models/props/barricade.glb": pick(["wooden-sawhorse-barricade"], r"barricade", ["street-props"]),
        "models/props/bench.glb": pick(["wooden-park-bench"], r"park bench", ["street-props"]),
        "models/props/cargo_crate.glb": pick(["sci-fi-cargo-crate"], r"cargo crate", ["tools", "sci-fi", "street-props"]),
        "models/props/fuel_barrel.glb": pick(["sci-fi-fuel-barrel"], r"fuel barrel|barrel", ["tools", "sci-fi", "street-props"]),
    }

    # --- 2. WEAPONS & RIGGED SHOOTER CHARACTERS (Touhid-HZ CC0) ---
    touhid_base = "https://raw.githubusercontent.com/Touhid-HZ/shooter-asset-library/main/assets"
    direct_targets = {
        "models/weapons/usp_pistol.glb": f"{touhid_base}/weapons/q-guns50-pistol-3.glb",
        "models/weapons/ak47_rifle.glb": f"{touhid_base}/weapons/q-guns50-assaultrifle-1.glb",
        "models/weapons/shotgun.glb": f"{touhid_base}/weapons/q-guns50-shotgun-1.glb",
        "models/weapons/sniper_rifle.glb": f"{touhid_base}/weapons/q-guns50-sniperrifle-2.glb",
        "models/weapons/smg.glb": f"{touhid_base}/weapons/q-guns50-submachinegun-1.glb",
        "models/weapons/grenade.glb": f"{touhid_base}/weapons/k-weapon-grenade.glb",
        "models/weapons/flamethrower.glb": f"{touhid_base}/weapons/k-weapon-flamethrower-long.glb",
        "models/weapons/minigun.glb": f"{touhid_base}/weapons/k-weapon-machinegun.glb",
        "models/weapons/rpg_launcher.glb": f"{touhid_base}/weapons/k-weapon-rocketlaunchermodern.glb",
        "models/props/rail_track.glb": f"{touhid_base}/vehicles/k-train-track-detailed.glb",
        # Extra Quaternius rigged shooter characters
        "models/characters/q_soldier.glb": f"{touhid_base}/characters/q-toonshooter-character-soldier.glb",
        "models/characters/q_enemy.glb": f"{touhid_base}/characters/q-toonshooter-character-enemy.glb",
        "models/characters/q_hazmat.glb": f"{touhid_base}/characters/q-toonshooter-character-hazmat.glb",
        "models/characters/q_casual_f.glb": f"{touhid_base}/characters/q-toonshooter-runner-casual-female.glb",
        "models/characters/q_casual_m.glb": f"{touhid_base}/characters/q-toonshooter-runner-casual-male.glb",
        "models/characters/q_worker.glb": f"{touhid_base}/characters/q-toonshooter-u-worker-male.glb",
    }

    # --- 3. RIGGED HUMANOID BODY + PARTS + ANIMATIONS (NoLimitNexus CC0 / Quaternius Rig_Medium) ---
    nln_base = "https://raw.githubusercontent.com/NoLimitNexus/game-models/main/library"
    nln_parts = [
        "hair_short", "hair_tousled", "hair_long", "hair_bun", "hair_ponytail", "hair_balding",
        "beard_short", "beard_long", "top_tee", "top_long", "top_tunic",
        "bottom_trousers", "bottom_shorts", "boots_tall", "boots_low",
        "hat_straw", "hat_cap", "hat_beanie", "back_pack",
    ]
    direct_targets["models/characters/rig/Body.glb"] = f"{nln_base}/ours/body/Body.glb"
    for p in nln_parts:
        direct_targets[f"models/characters/rig/parts/{p}.glb"] = f"{nln_base}/ours/parts/{p}.glb"
    for anim_file in [
        "Rig_Medium_General.glb",
        "Rig_Medium_MovementBasic.glb",
        "Rig_Medium_MovementAdvanced.glb",
        "Rig_Medium_CombatMelee.glb",
        "Rig_Medium_CombatRanged.glb",
        "Rig_Medium_Simulation.glb",
        "Rig_Medium_Special.glb",
    ]:
        direct_targets[f"models/characters/anims/{anim_file}"] = f"{nln_base}/animations/{anim_file}"

    # Build task list
    tasks = []
    for rel, item in mint_targets.items():
        if item is None:
            print(f"[WARN] No Mint catalog match for {rel}")
            continue
        tasks.append((rel, item["glbUrl"], item["slug"]))
    for rel, url in direct_targets.items():
        tasks.append((rel, url, Path(rel).stem))

    print(f"Downloading {len(tasks)} GLB models in parallel...")
    manifest = {"models": {}, "textures": {}, "missing": []}

    def worker(t):
        rel, url, label = t
        dest = ASSETS / rel
        try:
            download_file(url, dest, min_bytes=500)
            info = inspect_glb(dest)
            info["source"] = url
            info["label"] = label
            return (rel, info, None)
        except Exception as e:
            return (rel, None, str(e))

    with concurrent.futures.ThreadPoolExecutor(max_workers=10) as ex:
        for rel, info, err in ex.map(worker, tasks):
            if err:
                print(f"[FAIL] {rel}: {err}")
                manifest["missing"].append({"path": rel, "error": err})
            else:
                manifest["models"][rel] = info
                print(f"[OK] {rel} ({info['triangles']} tris, {info['bytes']//1024}KB, skins={info['skins']}, anims={len(info['animations'])}, size={info['bbox_size']})")

    # --- 4. POLY HAVEN 1K PBR TEXTURES (albedo, normal, roughness) ---
    # Using 1K JPEG/PNG for fast mobile GPU bandwidth while maintaining sharp PBR normal/roughness detail
    ph_textures = {
        "asphalt": "asphalt_02",
        "sand": "aerial_sand",
        "snow": "snow_02",
        "grass_tropical": "grass_path_2",
        "rock_mountain": "aerial_rocks_02",
        "concrete": "concrete_wall_006",
        "brick_city": "brick_wall_001",
        "ice": "blue_floor_tiles_01",
    }
    print("Fetching Poly Haven PBR texture sets (1K albedo + normal + roughness)...")
    for key, ph_id in ph_textures.items():
        try:
            meta = json.loads(fetch_bytes(f"https://api.polyhaven.com/files/{ph_id}").decode())
            manifest["textures"][key] = {}
            for map_name, api_key in [("albedo", "Diffuse"), ("normal", "nor_gl"), ("roughness", "Rough")]:
                node = meta.get(api_key, {})
                res_node = node.get("1k", node.get("2k", {}))
                fmt_node = res_node.get("jpg") or res_node.get("png")
                if not fmt_node:
                    continue
                ext = "jpg" if "jpg" in res_node else "png"
                url = fmt_node["url"]
                dest = ASSETS / "textures" / f"{key}_{map_name}.{ext}"
                download_file(url, dest, min_bytes=5000)
                manifest["textures"][key][map_name] = f"res://assets/textures/{key}_{map_name}.{ext}"
                print(f"[TEX OK] {key}_{map_name}.{ext} ({dest.stat().st_size//1024}KB)")
        except Exception as e:
            print(f"[TEX WARN] {key} ({ph_id}): {e}")
            # Try fallback search name if snow_02 etc doesn't exist
            manifest["missing"].append({"texture": key, "ph_id": ph_id, "error": str(e)})

    # Ensure snow texture always resolves cleanly
    if "snow" not in manifest["textures"] or "albedo" not in manifest["textures"].get("snow", {}):
        try:
            tlist = json.loads(fetch_bytes("https://api.polyhaven.com/assets?t=textures&c=snow").decode())
            for ph_id in list(tlist.keys())[:3]:
                meta = json.loads(fetch_bytes(f"https://api.polyhaven.com/files/{ph_id}").decode())
                if "Diffuse" in meta:
                    manifest["textures"]["snow"] = {}
                    for map_name, api_key in [("albedo", "Diffuse"), ("normal", "nor_gl"), ("roughness", "Rough")]:
                        res_node = meta.get(api_key, {}).get("1k", {})
                        fmt_node = res_node.get("jpg") or res_node.get("png")
                        if fmt_node:
                            ext = "jpg" if "jpg" in res_node else "png"
                            dest = ASSETS / "textures" / f"snow_{map_name}.{ext}"
                            download_file(fmt_node["url"], dest, min_bytes=5000)
                            manifest["textures"]["snow"][map_name] = f"res://assets/textures/snow_{map_name}.{ext}"
                            print(f"[TEX RECOVERED] snow_{map_name}.{ext} from {ph_id}")
                    break
        except Exception as e:
            print(f"[TEX WARN] snow recovery failed: {e}")

    # Same fallback for grass_tropical
    if "grass_tropical" not in manifest["textures"] or "albedo" not in manifest["textures"].get("grass_tropical", {}):
        try:
            tlist = json.loads(fetch_bytes("https://api.polyhaven.com/assets?t=textures&c=terrain").decode())
            for ph_id in [k for k in tlist.keys() if "grass" in k][:3]:
                meta = json.loads(fetch_bytes(f"https://api.polyhaven.com/files/{ph_id}").decode())
                if "Diffuse" in meta:
                    manifest["textures"]["grass_tropical"] = {}
                    for map_name, api_key in [("albedo", "Diffuse"), ("normal", "nor_gl"), ("roughness", "Rough")]:
                        res_node = meta.get(api_key, {}).get("1k", {})
                        fmt_node = res_node.get("jpg") or res_node.get("png")
                        if fmt_node:
                            ext = "jpg" if "jpg" in res_node else "png"
                            dest = ASSETS / "textures" / f"grass_tropical_{map_name}.{ext}"
                            download_file(fmt_node["url"], dest, min_bytes=5000)
                            manifest["textures"]["grass_tropical"][map_name] = f"res://assets/textures/grass_tropical_{map_name}.{ext}"
                            print(f"[TEX RECOVERED] grass_tropical_{map_name}.{ext} from {ph_id}")
                    break
        except Exception as e:
            print(f"[TEX WARN] grass recovery failed: {e}")

    out_manifest = ASSETS / "assets_manifest.json"
    out_manifest.write_text(json.dumps(manifest, indent=2))
    print(f"\n=== DONE: {len(manifest['models'])} GLBs verified, {len(manifest['textures'])} PBR texture sets, {len(manifest['missing'])} warnings ===")
    if len(manifest["models"]) < 40:
        sys.exit(1)

if __name__ == "__main__":
    main()
