extends CharacterBody3D
class_name PlayerController
## Third-person rigged player controller supporting:
## - Mobile virtual thumbstick movement, sprint, jump, auto-aim assist
## - All 9 weapons (USP & AK-47 free, Shotgun, SMG, Sniper, Grenades, Flamethrower, RPG, Minigun)
## - Entering/exiting any car, truck, tank, airplane, fighter jet, helicopter, or riding trains!

signal entered_vehicle(vehicle: Node3D)
signal exited_vehicle
signal died

var visual: CharacterVisual
var effects_ref: EffectsManager
var fire_cd: float = 0.0
var is_dead: bool = false

# Input driven by MainHUD multi-touch controls (plus keyboard fallback for testing!)
var move_input: Vector2 = Vector2.ZERO
var sprint_held: bool = false
var jump_requested: bool = false
var shoot_held: bool = false
var auto_aim_enabled: bool = true

var current_vehicle: Node3D = null
var riding_train: bool = false
var riding_train_kind: String = ""
var camera_yaw: float = 0.0

const WALK_SPEED: float = 6.8
const SPRINT_SPEED: float = 11.4
const JUMP_VEL: float = 8.4

func setup(effects: EffectsManager) -> void:
	effects_ref = effects
	add_to_group("player")
	collision_layer = 4
	collision_mask = 1 | 2

	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.82
	cs.shape = cap
	cs.position.y = 0.91
	add_child(cs)

	visual = CharacterVisual.new()
	add_child(visual)
	visual.setup("player")
	visual.equip_weapon(GameState.active_weapon)
	GameState.weapon_changed.connect(func(wid): visual.equip_weapon(wid))

func _physics_process(dt: float) -> void:
	if is_dead:
		return
	fire_cd = maxf(0.0, fire_cd - dt)

	if current_vehicle != null or riding_train:
		return

	# Gravity
	if not is_on_floor():
		velocity.y -= 20.0 * dt
	elif jump_requested:
		velocity.y = JUMP_VEL
		jump_requested = false
	else:
		jump_requested = false

	# Keyboard fallback for desktop testing
	var mi := move_input
	if mi.length_squared() < 0.01:
		var kx := Input.get_axis("ui_left", "ui_right")
		var kz := Input.get_axis("ui_up", "ui_down")
		if absf(kx) > 0.05 or absf(kz) > 0.05:
			mi = Vector2(kx, kz).normalized()

	var spd := WALK_SPEED
	if sprint_held and GameState.stamina > 5.0 and mi.length() > 0.2:
		spd = SPRINT_SPEED
		GameState.stamina = maxf(0.0, GameState.stamina - 18.0 * dt)
	else:
		GameState.stamina = minf(100.0, GameState.stamina + 14.0 * dt)

	var cam_basis := Basis(Vector3.UP, camera_yaw)
	var move_dir := (cam_basis * Vector3(mi.x, 0.0, mi.y))
	if move_dir.length() > 0.05:
		move_dir = move_dir.normalized()
		velocity.x = move_dir.x * spd
		velocity.z = move_dir.z * spd
		if not shoot_held:
			var target_yaw := atan2(-move_dir.x, -move_dir.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, dt * 11.0)
		visual.play_anim("run" if spd > WALK_SPEED + 1.0 else "walk")
	else:
		velocity.x = move_toward(velocity.x, 0.0, dt * 28.0)
		velocity.z = move_toward(velocity.z, 0.0, dt * 28.0)
		visual.play_anim("aim" if shoot_held else "idle")

	move_and_slide()

	# Firing active weapon
	if shoot_held and fire_cd <= 0.0:
		_fire_weapon()

func _get_aim_dir(muzzle: Vector3) -> Vector3:
	var fallback := -global_transform.basis.z
	if auto_aim_enabled:
		var best: Node3D = null
		var best_dist := 75.0
		for n in get_tree().get_nodes_in_group("npcs"):
			if not is_instance_valid(n) or n.get("is_dead"):
				continue
			if not n.get("is_hostile"):
				continue
			var d := muzzle.distance_to(n.global_position)
			if d < best_dist:
				best_dist = d
				best = n
		if best:
			var aim_pt := best.global_position + Vector3(0, 1.15, 0)
			var flat := aim_pt - global_position
			rotation.y = atan2(-flat.x, -flat.z)
			return (aim_pt - muzzle).normalized()
	return fallback

func _fire_weapon() -> void:
	var wid := GameState.active_weapon
	var wdef: Dictionary = GameState.WEAPON_DEFS.get(wid, {})
	if wdef.is_empty():
		return
	var ammo: int = GameState.weapon_ammo.get(wid, 0)
	if ammo <= 0 and wid != "usp": # USP keeps backup ammo so player is never soft-locked!
		GameState.notify(GameState.tr_pair("Out of ammo! Visit Gun Shop.", "गोलियां खत्म! गन शॉप जाएं।"))
		fire_cd = 0.4
		return
	if ammo > 0:
		GameState.weapon_ammo[wid] = ammo - 1
	fire_cd = wdef.get("rate", 0.2)
	visual.play_anim("shoot")

	var muzzle := global_position + Vector3(0, 1.32, 0) - global_transform.basis.z * 0.75
	var dir := _get_aim_dir(muzzle)
	var wtype: String = wdef.get("type", "bullet")
	AudioManager.play_sfx(wdef.get("sfx", "gun_pistol"), 0.08, -4.0)

	match wtype:
		"flame":
			effects_ref.spawn_flame_stream(muzzle, dir, wdef["dmg"])
		"rocket":
			effects_ref.fire_projectile(muzzle, dir, 70.0, wdef["dmg"], 13.0, "player", "rocket")
		"grenade":
			effects_ref.fire_projectile(muzzle, (dir + Vector3.UP * 0.45).normalized(), 26.0, wdef["dmg"], 11.0, "player", "grenade")
		"shotgun":
			var pellets: int = wdef.get("pellets", 6)
			for _i in range(pellets):
				_ray_shot(muzzle, dir, wdef["range"], wdef["dmg"], wdef["spread"])
		_:
			_ray_shot(muzzle, dir, wdef["range"], wdef["dmg"], wdef["spread"])

	# Firing in city attracts minor police attention
	if GameState.wanted_stars == 0 and randf() < 0.04:
		GameState.add_wanted(1)

func _ray_shot(origin: Vector3, dir: Vector3, max_range: float, dmg: float, spread: float) -> void:
	var sdir := (dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
	var end_pt := origin + sdir * max_range
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, end_pt)
	q.exclude = [self]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		end_pt = hit["position"]
		var col = hit["collider"]
		if col.has_method("apply_damage"):
			if col.is_in_group("npcs"):
				col.apply_damage(dmg, sdir)
				effects_ref.spawn_burst_particles(end_pt, Color(0.95, 0.15, 0.15), 6, 4.0, 0.25, 0.3, -10.0)
			else:
				col.apply_damage(dmg * 0.65)
				effects_ref.spawn_burst_particles(end_pt, Color(1.0, 0.85, 0.3), 6, 5.0, 0.2, 0.25, -9.0)
	effects_ref.spawn_tracer(origin, end_pt)

func reload_weapon() -> void:
	var wid := GameState.active_weapon
	var mag: int = GameState.WEAPON_DEFS[wid]["mag"]
	if GameState.weapon_ammo.get(wid, 0) < mag:
		GameState.weapon_ammo[wid] = mag * 2
		AudioManager.play_sfx("coin", 0.05, -8.0)

func enter_vehicle(veh: Node3D) -> void:
	current_vehicle = veh
	veh.set("is_player_driven", true)
	if veh.get("showroom_owned"):
		veh.set("showroom_owned", false)
		GameState.set_wanted(max(2, GameState.wanted_stars))
		AudioManager.play_vo("wanted_high", false)
		GameState.notify(GameState.tr_pair("Showroom Supercar Stolen! 2-Star Heat!", "शोरूम सुपरकार चोरी! 2-स्टार पुलिस अलर्ट!"))
	visible = false
	collision_layer = 0
	GameState.player_in_vehicle = true
	GameState.player_vehicle_kind = str(veh.get("vehicle_kind"))
	entered_vehicle.emit(veh)

func exit_vehicle() -> void:
	if current_vehicle == null:
		return
	var veh := current_vehicle
	veh.set("is_player_driven", false)
	veh.set("throttle", 0.0)
	veh.set("brake_input", 0.0)
	veh.set("steer_input", 0.0)
	AudioManager.update_engine(false, 0.0)
	AudioManager.set_siren(false)
	var exit_pos := veh.global_position - veh.global_transform.basis.x * 2.8 + Vector3.UP * 1.1
	global_position = exit_pos
	visible = true
	collision_layer = 4
	current_vehicle = null
	GameState.player_in_vehicle = false
	GameState.player_vehicle_kind = ""
	exited_vehicle.emit()

func apply_damage(dmg: float) -> void:
	if is_dead:
		return
	if GameState.take_damage(dmg):
		is_dead = true
		visual.play_anim("death")
		died.emit()

func respawn_at_hospital() -> void:
	is_dead = false
	if current_vehicle:
		exit_vehicle()
	var hp_pos: Vector2 = WorldMath.LANDMARKS["hospital"]
	global_position = Vector3(hp_pos.x, WorldMath.get_terrain_height(hp_pos.x, hp_pos.y) + 1.0, hp_pos.y + 22.0)
	GameState.health = GameState.max_health
	GameState.armor = 50.0
	GameState.set_wanted(0)
	visual.play_anim("idle")
