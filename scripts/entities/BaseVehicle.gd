extends RigidBody3D
class_name BaseVehicle
## Realistic 4-wheel raycast spring-damper suspension vehicle physics (RigidBody3D).
## Features:
## - Independent 4-wheel raycast articulation matching exact uneven terrain slope (pitch, roll, bounce, weight transfer)
## - Low tire traction on snow/ice biome surfaces
## - Impact damage tracking -> smoke (<65%) -> fire (<25%) -> FULL EXPLOSION ("blasting") + charred wreckage state
## - Garage customization (paint tint, spoiler wing, engine & armor upgrades, extinguish/repair)
## - Police sirens/lightbar, Fire Truck water cannon, Tank turret cannon hook!

signal exploded(vehicle: BaseVehicle)

var spec_id: String = "supercar_white"
var spec: Dictionary = {}
var vehicle_kind: String = "car" # car/police/firetruck/ambulance/tank
var is_player_driven: bool = false
var is_wrecked: bool = false
var is_on_fire: bool = false
var fire_fuse: float = 5.5

var max_hp: float = 150.0
var hp: float = 150.0
var prev_vel: Vector3 = Vector3.ZERO

# Controls (-1..1)
var throttle: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0
var handbrake: bool = false
var siren_on: bool = false

# Visual & Suspension nodes
var body_mesh_root: Node3D
var body_meshes: Array[MeshInstance3D] = []
var spoiler_node: Node3D
var wheel_nodes: Array[Node3D] = []
var wheel_rays: Array[RayCast3D] = []
var wheel_rest_offsets: Array[Vector3] = []
var wheel_radius: float = 0.36
var wheel_spin: float = 0.0
var rest_length: float = 0.62
var prev_compression: Array[float] = [0.0, 0.0, 0.0, 0.0]

# Damage FX
var smoke_fx: CPUParticles3D
var fire_fx: CPUParticles3D
var light_red: OmniLight3D
var light_blue: OmniLight3D
var light_timer: float = 0.0
var turret_pivot: Node3D
var turret_cooldown: float = 0.0
var horn_cooldown: float = 0.0

var effects_ref: EffectsManager
var engine_mult: float = 1.0
var armor_mult: float = 1.0
var showroom_owned: bool = false # stealing showroom supercars triggers wanted heat!

func setup(id: String, effects: EffectsManager, is_showroom: bool = false) -> void:
	spec_id = id
	spec = AssetDB.VEHICLE_SPECS.get(id, AssetDB.VEHICLE_SPECS["supercar_white"])
	vehicle_kind = spec.get("kind", "car")
	effects_ref = effects
	showroom_owned = is_showroom

	add_to_group("vehicles")
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	mass = spec.get("mass", 1500.0)
	max_hp = spec.get("hp", 150.0)
	hp = max_hp
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.32, 0) # Lower CoM keeps cars planted on steep uneven hills!
	linear_damp = 0.08
	angular_damp = 0.9

	var target_len: float = spec.get("len", 4.6)
	body_mesh_root = AssetDB.instantiate_model(spec["model"], target_len, true)
	# Lift body slightly so real 4-wheel suspension travel shows cleanly beneath fenders
	body_mesh_root.position.y = 0.14 if vehicle_kind != "tank" else 0.05
	add_child(body_mesh_root)
	_collect_meshes(body_mesh_root)

	var aabb := AssetDB.compute_aabb(body_mesh_root)
	var half_w := maxf(0.85, aabb.size.x * 0.48)
	var half_l := maxf(1.5, aabb.size.z * 0.34)
	var h := maxf(1.2, aabb.size.y)

	# Solid chassis collider matching exact model bounds
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(aabb.size.x * 0.92, h * 0.72, aabb.size.z * 0.94)
	cs.shape = bs
	cs.position = Vector3(0, h * 0.46 + 0.14, 0)
	add_child(cs)

	# Real 3D articulated wheels (4-wheel raycast suspension!)
	wheel_radius = spec.get("wheel_r", 0.36)
	var wheel_path: String = spec.get("wheel_model", "models/vehicles/wheel_sport.glb")
	wheel_rest_offsets = [
		Vector3(-half_w, 0.44, -half_l), # Front Left (-Z is forward)
		Vector3(half_w, 0.44, -half_l),  # Front Right
		Vector3(-half_w, 0.44, half_l),  # Rear Left
		Vector3(half_w, 0.44, half_l),   # Rear Right
	]
	for i in range(4):
		var ray := RayCast3D.new()
		ray.position = wheel_rest_offsets[i]
		ray.target_position = Vector3(0, -(rest_length + wheel_radius), 0)
		ray.collision_mask = 1
		ray.exclude_parent = true
		add_child(ray)
		wheel_rays.append(ray)

		var wpivot := Node3D.new()
		wpivot.position = wheel_rest_offsets[i] - Vector3(0, rest_length * 0.6, 0)
		if wheel_path != "" and vehicle_kind != "tank":
			var wm := AssetDB.instantiate_model_fit_height(wheel_path, wheel_radius * 2.0, false)
			if i % 2 == 1:
				wm.rotation_degrees.y = 180.0
			wpivot.add_child(wm)
		add_child(wpivot)
		wheel_nodes.append(wpivot)

	# Damage smoke & fire emitters
	smoke_fx = _make_fx_emitter(Color(0.2, 0.2, 0.22), 14, 1.1, 1.3)
	smoke_fx.position = Vector3(0, h * 0.65, -half_l * 0.85)
	smoke_fx.emitting = false
	add_child(smoke_fx)

	fire_fx = _make_fx_emitter(Color(1.0, 0.38, 0.06), 20, 0.65, 1.15)
	fire_fx.position = Vector3(0, h * 0.72, -half_l * 0.85)
	fire_fx.emitting = false
	add_child(fire_fx)

	# Police/Fire/Ambulance emergency flashing lights
	if vehicle_kind in ["police", "firetruck", "ambulance"]:
		light_red = OmniLight3D.new()
		light_red.light_color = Color(1.0, 0.1, 0.1)
		light_red.omni_range = 16.0
		light_red.light_energy = 0.0
		light_red.position = Vector3(-0.45, h + 0.45, 0)
		add_child(light_red)
		light_blue = OmniLight3D.new()
		light_blue.light_color = Color(0.15, 0.45, 1.0)
		light_blue.omni_range = 16.0
		light_blue.light_energy = 0.0
		light_blue.position = Vector3(0.45, h + 0.45, 0)
		add_child(light_blue)

	# Tank cannon turret muzzle pivot
	if vehicle_kind == "tank":
		turret_pivot = Node3D.new()
		turret_pivot.position = Vector3(0, h * 0.75, -0.4)
		add_child(turret_pivot)

func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		body_meshes.append(node)
	for c in node.get_children():
		_collect_meshes(c)

func _make_fx_emitter(col: Color, amount: int, life: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	var sm := SphereMesh.new()
	sm.radius = size * 0.45; sm.height = size * 0.9
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = col.r > 0.6
	mat.emission = col
	mat.emission_energy_multiplier = 2.6
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.72
	sm.material = mat
	p.mesh = sm
	p.direction = Vector3.UP
	p.spread = 32.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 5.5
	p.gravity = Vector3(0, 3.0, 0)
	return p

func _physics_process(dt: float) -> void:
	turret_cooldown = maxf(0.0, turret_cooldown - dt)
	horn_cooldown = maxf(0.0, horn_cooldown - dt)

	# Emergency flashing strobe lights
	if light_red and light_blue:
		if siren_on and not is_wrecked:
			light_timer += dt * 11.0
			var flip := fmod(light_timer, 2.0) < 1.0
			light_red.light_energy = 4.5 if flip else 0.0
			light_blue.light_energy = 0.0 if flip else 4.5
		else:
			light_red.light_energy = 0.0
			light_blue.light_energy = 0.0

	# Track burning fuse -> EXPLOSION ("BLASTING")
	if is_on_fire and not is_wrecked:
		fire_fuse -= dt
		if fire_fuse <= 0.0:
			explode()
			return

	# Impact collision damage detection via sharp velocity delta
	var dv := (linear_velocity - prev_vel).length()
	if dv > 11.5 and not is_wrecked:
		apply_damage((dv - 9.0) * 2.4 / maxf(1.0, armor_mult))
		if is_player_driven:
			AudioManager.play_sfx("crash", 0.08, -2.0)
	prev_vel = linear_velocity

	# True 4-Wheel Raycast Spring-Damper Suspension Forces
	var icy := WorldMath.is_icy_surface(global_position.x, global_position.z)
	var grip_mult := 0.28 if icy else (1.15 if spec.get("offroad", false) else 1.0)
	var spring_k := mass * 38.0
	var damper_c := mass * 5.2
	var forward_dir := -global_transform.basis.z
	var right_dir := global_transform.basis.x
	var up_dir := global_transform.basis.y
	var fwd_speed := linear_velocity.dot(forward_dir)
	var max_spd: float = spec.get("max_speed", 48.0) * (1.0 + 0.14 * (engine_mult - 1.0))

	if is_player_driven and not is_wrecked:
		AudioManager.update_engine(true, clampf(absf(fwd_speed) / max_spd, 0.0, 1.0))
		AudioManager.set_siren(siren_on)

	var grounded_count := 0
	for i in range(4):
		var ray := wheel_rays[i]
		var wpivot := wheel_nodes[i]
		ray.force_raycast_update()
		var is_front := i < 2
		if is_front:
			wpivot.rotation.y = lerpf(wpivot.rotation.y, -steer_input * 0.48, dt * 10.0)

		if ray.is_colliding():
			grounded_count += 1
			var hit_pt := ray.get_collision_point()
			var hit_nrm := ray.get_collision_normal()
			var dist := ray.global_position.distance_to(hit_pt)
			var compression := clampf((rest_length + wheel_radius) - dist, 0.0, rest_length)
			var comp_vel := (compression - prev_compression[i]) / maxf(dt, 0.001)
			prev_compression[i] = compression

			# Hooke's law spring + damper force projected along surface normal
			var f_spring := maxf(0.0, spring_k * compression + damper_c * comp_vel)
			var force_pos := ray.global_position - global_position
			apply_force(hit_nrm * f_spring, force_pos)

			# Update exact visual wheel vertical articulation matching terrain slope!
			wpivot.position.y = wheel_rest_offsets[i].y - (rest_length - compression)

			if not is_wrecked:
				# Point velocity at contact patch for lateral/longitudinal tire friction
				var pt_vel := linear_velocity + angular_velocity.cross(force_pos)
				var lat_dir := right_dir.rotated(up_dir, -steer_input * 0.45 if is_front else 0.0)
				var lat_speed := pt_vel.dot(lat_dir)
				var lat_grip := (11.5 if not handbrake else 2.2) * grip_mult
				apply_force(-lat_dir * lat_speed * mass * 0.25 * lat_grip * dt * 16.0, force_pos)

				# Engine drive & braking force (4WD for better hill climbing on uneven mountains!)
				var drive_force := 0.0
				var ef: float = spec.get("engine_force", 18000.0) * engine_mult
				if throttle > 0.01 and fwd_speed < max_spd:
					drive_force = ef * throttle * 0.28 * grip_mult
				elif brake_input > 0.01:
					if fwd_speed > 2.0:
						drive_force = -ef * brake_input * 0.45 * grip_mult
					elif fwd_speed > -18.0:
						drive_force = -ef * brake_input * 0.18 * grip_mult
				elif absf(fwd_speed) > 0.2:
					drive_force = -signf(fwd_speed) * mass * 1.4 # rolling drag
				if handbrake and i >= 2:
					drive_force = -signf(fwd_speed) * mass * 7.5
				apply_force(forward_dir * drive_force, force_pos)
		else:
			prev_compression[i] = lerpf(prev_compression[i], 0.0, dt * 8.0)
			wpivot.position.y = lerpf(wpivot.position.y, wheel_rest_offsets[i].y - rest_length, dt * 12.0)

		# Spin wheels matching actual speed
		if not is_wrecked:
			wheel_spin += (fwd_speed / maxf(wheel_radius, 0.2)) * dt * 0.25
			wpivot.rotation.x = wheel_spin

	# Gentle upright self-stabilizer on grounded cars + responsive yaw steering torque
	if grounded_count > 0 and not is_wrecked:
		var steer_amt := steer_input * clampf(absf(fwd_speed) / 4.5, 0.0, 1.0)
		var rev_sign := -1.0 if fwd_speed < -0.5 else 1.0
		if vehicle_kind == "tank":
			steer_amt = steer_input * 0.85 # Tanks pivot in place!
			rev_sign = 1.0
		apply_torque(Vector3.UP * (-steer_amt * rev_sign * mass * 10.5 * grip_mult))
		var tilt_axis := up_dir.cross(Vector3.UP)
		apply_torque(tilt_axis * mass * 14.0)

func trigger_special_action() -> void:
	if is_wrecked:
		return
	if vehicle_kind == "tank" and turret_cooldown <= 0.0 and effects_ref:
		turret_cooldown = 1.15
		var muzzle := global_position + Vector3(0, 2.5, 0) - global_transform.basis.z * 4.5
		effects_ref.fire_projectile(muzzle, -global_transform.basis.z + Vector3.UP * 0.06, 95.0, 260.0, 14.0, "player", "shell")
		AudioManager.play_sfx("explosion", 0.05, -2.0)
		apply_central_impulse(global_transform.basis.z * 8500.0) # Recoil kick!
	elif vehicle_kind == "firetruck" and effects_ref:
		var nozzle := global_position + Vector3(0, 3.2, 0) - global_transform.basis.z * 3.8
		effects_ref.spawn_water_jet(nozzle, -global_transform.basis.z)
	elif horn_cooldown <= 0.0:
		horn_cooldown = 0.55
		if vehicle_kind in ["police", "ambulance"]:
			siren_on = not siren_on
		else:
			AudioManager.play_sfx("horn", 0.04, -3.0)

func apply_damage(dmg: float) -> void:
	if is_wrecked:
		return
	hp = maxf(0.0, hp - dmg)
	var ratio := hp / maxf(max_hp, 1.0)
	if ratio < 0.65 and not smoke_fx.emitting:
		smoke_fx.emitting = true
	if ratio < 0.25 and not is_on_fire:
		is_on_fire = true
		fire_fx.emitting = true
		fire_fuse = 5.0
		if is_player_driven:
			GameState.notify(GameState.tr_pair("ENGINE ON FIRE! Bail out!", "इंजन में आग! तुरंत बाहर निकलें!"))
	if hp <= 0.0:
		explode()

func explode() -> void:
	if is_wrecked:
		return
	is_wrecked = true
	is_on_fire = false
	fire_fx.emitting = false
	smoke_fx.emitting = true
	if effects_ref:
		effects_ref.spawn_explosion(global_position + Vector3(0, 1.2, 0), 14.0, 180.0, 32000.0)
	# Swap materials to charred blackened wreckage state!
	var charred := StandardMaterial3D.new()
	charred.albedo_color = Color(0.09, 0.08, 0.08)
	charred.roughness = 0.96
	for mi in body_meshes:
		mi.material_override = charred
	apply_central_impulse(Vector3.UP * mass * 6.5)
	exploded.emit(self)

func extinguish() -> void:
	if is_on_fire:
		is_on_fire = false
		fire_fx.emitting = false
		fire_fuse = 5.0

func apply_garage_repair_and_mods() -> void:
	hp = max_hp * (1.0 + 0.35 * GameState.vehicle_armor_level)
	armor_mult = 1.0 + 0.35 * GameState.vehicle_armor_level
	engine_mult = 1.0 + 0.22 * GameState.vehicle_engine_level
	is_wrecked = false
	extinguish()
	smoke_fx.emitting = false
	# Paint tint override
	if GameState.vehicle_paint_color != Color(0.95, 0.95, 0.98):
		for mi in body_meshes:
			var orig := mi.get_active_material(0)
			if orig is StandardMaterial3D:
				var copy := orig.duplicate() as StandardMaterial3D
				copy.albedo_color = GameState.vehicle_paint_color
				mi.material_override = copy
	# Spoiler visual upgrade
	if GameState.vehicle_spoiler_level > 0 and not spoiler_node:
		spoiler_node = MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(1.65, 0.14, 0.38)
		spoiler_node.mesh = bm
		var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.1, 0.1, 0.12); mat.metallic = 0.6; mat.roughness = 0.25
		spoiler_node.material_override = mat
		spoiler_node.position = Vector3(0, 1.35, 1.85)
		add_child(spoiler_node)
