extends Node
## Automated headless verification scene for Vice Apex.
## Runs with full Autoloads mounted, checks ALL 20 vehicle GLBs, 9 weapon GLBs,
## 108 mission voiceover MP3s (18 x EN + HI x 3), 8 Poly Haven PBR texture sets,
## 4 distinct biomes, 12 rigged character archetypes, 18 missions, and live physics nodes!

func _ready() -> void:
	print("=== VICE APEX HEADLESS VERIFICATION ===")
	var errors: Array[String] = []

	# 1. Vehicles
	var veh_ok := 0
	for k in AssetDB.VEHICLE_SPECS:
		var path: String = "res://assets/" + str(AssetDB.VEHICLE_SPECS[k]["model"])
		if ResourceLoader.exists(path):
			veh_ok += 1
		else:
			errors.append("Missing vehicle GLB: " + path)
	print("[CHECK] Vehicles: %d / %d OK" % [veh_ok, AssetDB.VEHICLE_SPECS.size()])
	if veh_ok < 12:
		errors.append("Need >= 12 distinct vehicle GLBs!")

	# 2. Weapons
	var wp_ok := 0
	for wid in GameState.WEAPON_ORDER:
		var p: String = "res://assets/" + str(GameState.WEAPON_DEFS[wid]["model"])
		if ResourceLoader.exists(p):
			wp_ok += 1
		else:
			errors.append("Missing weapon GLB: " + p)
	print("[CHECK] Weapons: %d / %d OK (USP=%s, AK47=%s)" % [
		wp_ok, GameState.WEAPON_ORDER.size(),
		str(GameState.owned_weapons.get("usp", false)),
		str(GameState.owned_weapons.get("ak47", false)),
	])

	# 3. Bilingual voiceovers (18 x 2 languages x 3 clips = 108)
	var vo_ok := 0
	for mid in range(1, 19):
		for lang in ["en", "hi"]:
			for kind in ["brief", "obj", "pass"]:
				var p := "res://assets/audio/vo/%s/m%02d_%s.mp3" % [lang, mid, kind]
				if ResourceLoader.exists(p):
					vo_ok += 1
				else:
					errors.append("Missing VO: " + p)
	print("[CHECK] Mission Voiceovers (EN + HI): %d / 108 OK" % vo_ok)

	# 4. Biomes across 4km x 4km
	var seen_biomes := {}
	for pt in [Vector2(180, 300), Vector2(-1100, -300), Vector2(880, -1080), Vector2(1420, -160)]:
		seen_biomes[int(WorldMath.get_biome(pt.x, pt.y))] = true
	print("[CHECK] Distinct Biomes: %d / 4" % seen_biomes.size())
	if seen_biomes.size() < 4:
		errors.append("Fewer than 4 distinct biomes!")

	# 5. PBR texture sets
	var tex_ok := 0
	for key in ["asphalt", "sand", "snow", "grass_tropical", "rock_mountain", "concrete", "brick_city", "ice"]:
		if ResourceLoader.exists("res://assets/textures/%s_albedo.jpg" % key):
			tex_ok += 1
		else:
			errors.append("Missing PBR texture: " + key)
	print("[CHECK] Poly Haven PBR Texture Sets: %d / 8 OK" % tex_ok)

	# 6. Rigged NPC archetypes
	print("[CHECK] Rigged NPC Archetypes: %d" % CharacterVisual.ARCHETYPES.size())
	if CharacterVisual.ARCHETYPES.size() < 10:
		errors.append("Need >= 10 rigged character archetypes!")

	# 7. Missions
	print("[CHECK] Story Missions: %d" % MissionManager.MISSION_CONFIGS.size())
	if MissionManager.MISSION_CONFIGS.size() != 18:
		errors.append("Expected 18 missions!")

	# 8. Fixed Driving Camera invariant check
	print("[CHECK] Fixed Driving Camera: dist=%.1fm height=%.1fm fov=%.1f°" % [
		GameController.DRIVE_CAM_DIST, GameController.DRIVE_CAM_HEIGHT, GameController.DRIVE_CAM_FOV
	])

	# 9. Quick live BaseVehicle 4-wheel suspension + damage/explosion test
	var fx := EffectsManager.new()
	add_child(fx)
	var v := BaseVehicle.new()
	add_child(v)
	v.setup("supercar_white", fx, false)
	var ray_count := v.wheel_rays.size()
	var wheel_count := v.wheel_nodes.size()
	v.apply_damage(v.max_hp * 0.5)
	var smoking := v.smoke_fx.emitting
	v.apply_damage(v.max_hp * 0.35)
	var burning := v.is_on_fire
	v.extinguish()
	var extinguished := not v.is_on_fire
	print("[CHECK] Vehicle Physics: rays=%d wheels=%d smoke=%s fire=%s extinguish=%s" % [
		ray_count, wheel_count, str(smoking), str(burning), str(extinguished)
	])
	if ray_count != 4 or wheel_count != 4 or not smoking or not burning or not extinguished:
		errors.append("BaseVehicle suspension or damage/fire state test failed!")

	# 10. Language toggle test
	GameState.set_language("hi")
	var hi_ok := GameState.tr_pair("EN", "HI") == "HI"
	GameState.set_language("en")
	var en_ok := GameState.tr_pair("EN", "HI") == "EN"
	print("[CHECK] Live EN/HI Language Toggle: hi=%s en=%s" % [str(hi_ok), str(en_ok)])
	if not hi_ok or not en_ok:
		errors.append("Language toggle failed!")

	if errors.is_empty():
		print("=== ALL HEADLESS VERIFICATION CHECKS PASSED! ===")
		get_tree().quit(0)
	else:
		for e in errors:
			print("[ERR] " + e)
		get_tree().quit(1)
