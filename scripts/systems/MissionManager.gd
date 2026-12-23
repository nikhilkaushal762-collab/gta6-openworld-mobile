extends Node
class_name MissionManager
## Implements all 18 distinct playable story missions with bilingual EN/HI voiceovers & subtitles,
## dynamic target/enemy/ring/fire spawning, progressive coin rewards (1,000 - 5,000), and RESPECT/BUSTED outcomes.

signal mission_started(mission_id: int, title: String)
signal mission_passed(mission_id: int, title: String, reward: int, bonus: int)
signal mission_failed(mission_id: int, title: String)

var i18n_data: Array = []
var active_id: int = 0
var active_stage: int = 0
var active_targets: Array[Node3D] = []
var spawn_container: Node3D
var player_ref: PlayerController
var effects_ref: EffectsManager
var world_ref: WorldManager
var transit_ref: TransitSystem
var mission_timer: float = 0.0
var total_targets_needed: int = 0

# Exact configuration for all 18 story missions
const MISSION_CONFIGS: Dictionary = {
	1:  {"type": "kill_zone",  "pos": Vector2(180, 260),    "enemies": 3, "arch": "gang_enforcer", "reward": 1000},
	2:  {"type": "steal_deliver", "src": Vector2(280, 198), "dst": Vector2(60, 176), "wanted": 2, "reward": 1500},
	3:  {"type": "kill_zone",  "pos": Vector2(195, 435),    "enemies": 4, "arch": "gang_enforcer", "reward": 1200},
	4:  {"type": "reach_kill", "pos": Vector2(-240, 640),   "enemies": 2, "arch": "enemy_heavy",   "reward": 1600},
	5:  {"type": "reach_zone", "pos": Vector2(420, 780),    "radius": 28.0, "reward": 1800},
	6:  {"type": "steal_deliver", "src": Vector2(300, 960), "dst": Vector2(346, 410), "wanted": 1, "reward": 2000},
	7:  {"type": "kill_zone",  "pos": Vector2(-460, 30),    "enemies": 4, "arch": "enemy_heavy",   "reward": 2200},
	8:  {"type": "kill_zone",  "pos": Vector2(-1080, -280), "enemies": 5, "arch": "hazmat",        "reward": 2500},
	9:  {"type": "kill_zone",  "pos": Vector2(-1480, -900), "enemies": 5, "arch": "gang_enforcer", "reward": 2400},
	10: {"type": "reach_kill", "pos": Vector2(820, -960),   "enemies": 4, "arch": "enemy_heavy",   "reward": 2800},
	11: {"type": "extinguish", "pos": Vector2(380, 260),    "fires": 3, "reward": 2500},
	12: {"type": "reach_zone", "pos": Vector2(880, -1080),  "radius": 32.0, "reward": 3000},
	13: {"type": "kill_zone",  "pos": Vector2(1460, -260),  "enemies": 4, "arch": "soldier", "boss": true, "reward": 3200},
	14: {"type": "fly_rings",  "pos": Vector2(-620, 1280),  "rings": 4, "reward": 3500},
	15: {"type": "reach_deliver", "src": Vector2(-1180, -1280), "dst": Vector2(180, 260), "wanted": 5, "reward": 4000},
	16: {"type": "destroy_targets", "pos": Vector2(-1120, -1220), "targets": 4, "reward": 4200},
	17: {"type": "fly_rings",  "pos": Vector2(-1180, -1210), "rings": 5, "reward": 4500},
	18: {"type": "kill_zone",  "pos": Vector2(520, 560),    "enemies": 5, "arch": "enemy_heavy", "boss": true, "reward": 5000},
}

func setup(player: PlayerController, effects: EffectsManager, world: WorldManager) -> void:
	player_ref = player
	effects_ref = effects
	world_ref = world
	transit_ref = world.transit
	spawn_container = Node3D.new()
	spawn_container.name = "MissionSpawns"
	world.add_child(spawn_container)
	_load_i18n()
	GameState.language_changed.connect(_on_lang_changed)

func _load_i18n() -> void:
	if not FileAccess.file_exists("res://data/missions_i18n.json"):
		return
	var f := FileAccess.open("res://data/missions_i18n.json", FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if typeof(parsed) == TYPE_ARRAY:
			i18n_data = parsed

func get_mission_meta(mid: int) -> Dictionary:
	for row in i18n_data:
		if int(row.get("id", -1)) == mid:
			return row
	return {"id": mid, "title_en": "Mission %d" % mid, "title_hi": "मिशन %d" % mid, "brief_en": "", "brief_hi": "", "obj_en": "Complete objective", "obj_hi": "लक्ष्य पूरा करें", "pass_en": "Respect!", "pass_hi": "सम्मान!"}

func get_next_uncompleted_id() -> int:
	for mid in range(1, 19):
		if not GameState.completed_missions.get(str(mid), false):
			return mid
	return 18

func start_mission(mid: int) -> void:
	clear_mission_spawns()
	if not MISSION_CONFIGS.has(mid):
		return
	active_id = mid
	active_stage = 0
	mission_timer = 0.0
	GameState.current_mission_id = mid
	var cfg: Dictionary = MISSION_CONFIGS[mid]
	var meta := get_mission_meta(mid)
	var title := GameState.tr_pair(meta["title_en"], meta["title_hi"])
	GameState.current_objective = GameState.tr_pair(meta["obj_en"], meta["obj_hi"])
	GameState.set_subtitle(GameState.tr_pair(meta["brief_en"], meta["brief_hi"]))
	AudioManager.play_vo("m%02d_brief" % mid, true)

	match cfg["type"]:
		"kill_zone", "reach_kill":
			var p2: Vector2 = cfg["pos"]
			GameState.set_gps(p2)
			var count: int = cfg.get("enemies", 3)
			total_targets_needed = count + (1 if cfg.get("boss", false) else 0)
			for i in range(count):
				var off := Vector2(cos(float(i) * TAU / float(count)) * 12.0, sin(float(i) * TAU / float(count)) * 12.0)
				_spawn_mission_enemy(cfg.get("arch", "gang_enforcer"), p2 + off, false)
			if cfg.get("boss", false):
				_spawn_mission_enemy("boss", p2, true)
		"steal_deliver", "reach_deliver":
			var src: Vector2 = cfg["src"]
			GameState.set_gps(src)
			if cfg.get("wanted", 0) > 0:
				GameState.set_wanted(max(GameState.wanted_stars, int(cfg["wanted"])))
		"reach_zone":
			GameState.set_gps(cfg["pos"])
		"extinguish":
			var p2: Vector2 = cfg["pos"]
			GameState.set_gps(p2)
			total_targets_needed = cfg.get("fires", 3)
			for i in range(total_targets_needed):
				var fp := p2 + Vector2((i - 1) * 14.0, (i % 2) * 8.0)
				_spawn_fire_zone(fp)
		"fly_rings":
			var base: Vector2 = cfg["pos"]
			total_targets_needed = cfg.get("rings", 4)
			for i in range(total_targets_needed):
				var rp := Vector3(base.x + 120.0 + float(i) * 135.0, 55.0 + float(i % 2) * 28.0, base.y - float(i) * 65.0)
				_spawn_sky_ring(rp)
			if not active_targets.is_empty():
				GameState.set_gps(Vector2(active_targets[0].global_position.x, active_targets[0].global_position.z))
		"destroy_targets":
			var p2: Vector2 = cfg["pos"]
			GameState.set_gps(p2)
			total_targets_needed = cfg.get("targets", 4)
			for i in range(total_targets_needed):
				var tp := p2 + Vector2((i - 1.5) * 26.0, -35.0)
				_spawn_armored_target(tp)

	mission_started.emit(mid, title)

func _spawn_mission_enemy(arch: String, p2: Vector2, is_boss: bool) -> void:
	var npc := NPCController.new()
	spawn_container.add_child(npc)
	var pos := Vector3(p2.x, WorldMath.get_terrain_height(p2.x, p2.y) + 0.3, p2.y)
	npc.setup(arch, pos, player_ref, effects_ref, true, is_boss, "mission")
	active_targets.append(npc)

func _spawn_fire_zone(p2: Vector2) -> void:
	var node := Node3D.new()
	node.add_to_group("mission_fires")
	var y := WorldMath.get_terrain_height(p2.x, p2.y)
	node.position = Vector3(p2.x, y + 0.5, p2.y)
	var p := CPUParticles3D.new()
	p.amount = 24; p.lifetime = 0.8
	var sm := SphereMesh.new(); sm.radius = 0.9; sm.height = 1.8
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(1.0, 0.38, 0.05); mat.emission_enabled = true; mat.emission = mat.albedo_color; mat.emission_energy_multiplier = 3.2
	sm.material = mat
	p.mesh = sm; p.direction = Vector3.UP; p.spread = 35.0; p.initial_velocity_min = 3.0; p.initial_velocity_max = 7.0
	node.add_child(p)
	spawn_container.add_child(node)
	active_targets.append(node)

func _spawn_sky_ring(pos: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = 12.0; tm.outer_radius = 14.0; tm.rings = 24; tm.ring_segments = 12
	ring.mesh = tm
	ring.position = pos
	ring.rotation_degrees.x = 90.0
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.15, 0.95, 1.0); mat.emission_enabled = true; mat.emission = mat.albedo_color; mat.emission_energy_multiplier = 3.5
	ring.material_override = mat
	spawn_container.add_child(ring)
	active_targets.append(ring)

func _spawn_armored_target(p2: Vector2) -> void:
	var v := BaseVehicle.new()
	spawn_container.add_child(v)
	v.setup("apc_armored", effects_ref, false)
	v.global_position = Vector3(p2.x, WorldMath.get_terrain_height(p2.x, p2.y) + 1.0, p2.y)
	v.hp = 120.0
	active_targets.append(v)

func _process(dt: float) -> void:
	if active_id == 0 or not is_instance_valid(player_ref):
		return
	mission_timer += dt
	var cfg: Dictionary = MISSION_CONFIGS.get(active_id, {})
	if cfg.is_empty():
		return
	var ppos := player_ref.global_position if player_ref.current_vehicle == null else player_ref.current_vehicle.global_position
	var p2 := Vector2(ppos.x, ppos.z)

	match cfg["type"]:
		"kill_zone", "reach_kill":
			var alive := 0
			for t in active_targets:
				if is_instance_valid(t) and not t.get("is_dead"):
					alive += 1
			if alive == 0:
				_complete_mission()
		"steal_deliver", "reach_deliver":
			if active_stage == 0:
				if p2.distance_to(cfg["src"]) < 26.0:
					active_stage = 1
					GameState.set_gps(cfg["dst"])
					GameState.notify(GameState.tr_pair("Deliver to the destination!", "मंजिल तक पहुंचाएं!"))
					if cfg.get("wanted", 0) >= 5:
						GameState.set_wanted(5)
			else:
				if p2.distance_to(cfg["dst"]) < 28.0:
					_complete_mission()
		"reach_zone":
			if p2.distance_to(cfg["pos"]) < cfg.get("radius", 30.0):
				_complete_mission()
		"extinguish":
			var remaining := 0
			for t in active_targets:
				if is_instance_valid(t) and not t.get_meta("extinguished", false):
					remaining += 1
					# Also allow drive-by fire extinguisher radius when driving Fire Truck!
					if GameState.player_vehicle_kind == "firetruck" and ppos.distance_to(t.global_position) < 20.0:
						t.set_meta("extinguished", true)
						t.visible = false
			if remaining == 0:
				_complete_mission()
		"fly_rings":
			for t in active_targets:
				if is_instance_valid(t) and t.visible and ppos.distance_to(t.global_position) < 28.0:
					t.visible = false
					AudioManager.play_sfx("coin", 0.05, 0.0)
			var next_ring: Node3D = null
			for t in active_targets:
				if is_instance_valid(t) and t.visible:
					next_ring = t
					break
			if next_ring == null:
				_complete_mission()
			else:
				GameState.set_gps(Vector2(next_ring.global_position.x, next_ring.global_position.z))
		"destroy_targets":
			var remaining := 0
			for t in active_targets:
				if is_instance_valid(t) and not t.get("is_wrecked"):
					remaining += 1
			if remaining == 0:
				_complete_mission()

func _complete_mission() -> void:
	var mid := active_id
	var cfg: Dictionary = MISSION_CONFIGS[mid]
	var meta := get_mission_meta(mid)
	var reward: int = cfg.get("reward", 1000)
	var bonus := 250 if mission_timer < 120.0 else 0
	GameState.add_coins(reward + bonus)
	GameState.completed_missions[str(mid)] = true
	GameState.save_progress()
	GameState.current_mission_id = 0
	GameState.current_objective = ""
	GameState.clear_gps()
	var pass_line := GameState.tr_pair(meta["pass_en"], meta["pass_hi"])
	GameState.set_subtitle(pass_line)
	AudioManager.play_vo("m%02d_pass" % mid, true)
	AudioManager.play_sfx("respect_sting", 0.0, 2.0)
	active_id = 0
	clear_mission_spawns()
	mission_passed.emit(mid, GameState.tr_pair(meta["title_en"], meta["title_hi"]), reward, bonus)

func fail_active_mission() -> void:
	if active_id == 0:
		AudioManager.play_vo("busted", true)
		AudioManager.play_sfx("busted_sting", 0.0, 2.0)
		mission_failed.emit(0, GameState.tr_pair("Free Roam", "फ्री रोम"))
		return
	var mid := active_id
	var meta := get_mission_meta(mid)
	AudioManager.play_vo("busted", true)
	AudioManager.play_sfx("busted_sting", 0.0, 2.0)
	active_id = 0
	GameState.current_mission_id = 0
	clear_mission_spawns()
	mission_failed.emit(mid, GameState.tr_pair(meta["title_en"], meta["title_hi"]))

func clear_mission_spawns() -> void:
	for c in spawn_container.get_children():
		c.queue_free()
	active_targets.clear()

func _on_lang_changed(_lang: String) -> void:
	if active_id != 0:
		var meta := get_mission_meta(active_id)
		GameState.current_objective = GameState.tr_pair(meta["obj_en"], meta["obj_hi"])
		GameState.set_subtitle(GameState.tr_pair(meta["brief_en"], meta["brief_hi"]))
