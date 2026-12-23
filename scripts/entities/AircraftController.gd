extends CharacterBody3D
class_name AircraftController
## Flyable Airplanes, Fighter Jets (with afterburner & missiles), and Helicopters.
## Uses smooth kinematic aerodynamic flight model for crisp, mobile-friendly takeoff, flight, and landing.

signal exploded(craft: AircraftController)

var spec_id: String = "fighter_jet"
var spec: Dictionary = {}
var vehicle_kind: String = "jet" # plane/jet/heli
var is_player_driven: bool = false
var is_wrecked: bool = false
var hp: float = 340.0
var max_hp: float = 340.0

var throttle: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0 # yaw/roll turn
var pitch_input: float = 0.0 # climb/dive
var airspeed: float = 0.0
var afterburner: bool = false
var missile_cd: float = 0.0

var mesh_root: Node3D
var effects_ref: EffectsManager
var flame_fx: CPUParticles3D

func setup(id: String, effects: EffectsManager) -> void:
	spec_id = id
	spec = AssetDB.VEHICLE_SPECS.get(id, AssetDB.VEHICLE_SPECS["fighter_jet"])
	vehicle_kind = spec.get("kind", "jet")
	effects_ref = effects
	hp = spec.get("hp", 340.0)
	max_hp = hp
	add_to_group("vehicles")
	collision_layer = 2
	collision_mask = 1

	var target_len: float = spec.get("len", 13.5)
	mesh_root = AssetDB.instantiate_model(spec["model"], target_len, true)
	add_child(mesh_root)

	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	var aabb := AssetDB.compute_aabb(mesh_root)
	bs.size = Vector3(maxf(3.0, aabb.size.x * 0.6), maxf(2.0, aabb.size.y * 0.8), maxf(4.0, aabb.size.z * 0.8))
	cs.shape = bs
	cs.position = Vector3(0, bs.size.y * 0.5, 0)
	add_child(cs)

	flame_fx = CPUParticles3D.new()
	flame_fx.amount = 14; flame_fx.lifetime = 0.25
	var sm := SphereMesh.new(); sm.radius = 0.5; sm.height = 1.0
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.25, 0.78, 1.0); mat.emission_enabled = true; mat.emission = Color(0.25, 0.78, 1.0); mat.emission_energy_multiplier = 4.0
	sm.material = mat
	flame_fx.mesh = sm
	flame_fx.position = Vector3(0, 1.2, target_len * 0.45)
	flame_fx.direction = Vector3(0, 0, 1)
	flame_fx.initial_velocity_min = 12.0; flame_fx.initial_velocity_max = 22.0
	flame_fx.emitting = false
	add_child(flame_fx)

func _physics_process(dt: float) -> void:
	missile_cd = maxf(0.0, missile_cd - dt)
	if is_wrecked:
		velocity.y -= 14.0 * dt
		move_and_slide()
		return

	if not is_player_driven:
		airspeed = move_toward(airspeed, 0.0, dt * 15.0)
		velocity = Vector3(0, -8.0 if not is_on_floor() else 0.0, 0)
		move_and_slide()
		return

	var max_spd: float = spec.get("max_speed", 95.0) * (1.35 if afterburner else 1.0)
	if throttle > 0.05:
		airspeed = move_toward(airspeed, max_spd, dt * (34.0 if afterburner else 20.0))
	elif brake_input > 0.05:
		airspeed = move_toward(airspeed, 0.0, dt * 28.0)
	else:
		airspeed = move_toward(airspeed, maxf(airspeed - 4.0 * dt, 0.0), dt * 4.0)

	flame_fx.emitting = airspeed > 18.0

	# Banking yaw & pitch
	rotation.y -= steer_input * dt * (1.35 if vehicle_kind != "plane" else 0.95)
	var target_roll := steer_input * 0.52
	mesh_root.rotation.z = lerpf(mesh_root.rotation.z, target_roll, dt * 5.0)

	var fwd := -global_transform.basis.z
	var climb_vel := 0.0
	if vehicle_kind == "heli":
		climb_vel = (throttle - brake_input) * 18.0
		velocity = fwd * airspeed + Vector3.UP * climb_vel
	else:
		var takeoff_ratio := clampf((airspeed - 16.0) / 18.0, 0.0, 1.0)
		if pitch_input != 0.0:
			climb_vel = pitch_input * 24.0 * takeoff_ratio
		elif airspeed > 28.0 and is_on_floor():
			climb_vel = 9.0 # smooth auto-liftoff once past V1 speed!
		elif airspeed < 14.0 and not is_on_floor():
			climb_vel = -12.0 # gentle stall sink
		mesh_root.rotation.x = lerpf(mesh_root.rotation.x, clampf(climb_vel * 0.015, -0.35, 0.35), dt * 5.0)
		velocity = fwd * airspeed + Vector3.UP * climb_vel

	# Keep above terrain cleanly
	move_and_slide()
	var gh := WorldMath.get_road_surface_height(global_position.x, global_position.z)
	if global_position.y < gh + 0.2:
		global_position.y = gh + 0.2
	AudioManager.update_engine(true, clampf(airspeed / max_spd, 0.0, 1.4))

func trigger_special_action() -> void:
	if is_wrecked:
		return
	if vehicle_kind == "jet":
		afterburner = true
		if missile_cd <= 0.0 and effects_ref:
			missile_cd = 0.55
			var m_pos := global_position + Vector3(0, 0.8, 0) - global_transform.basis.z * 7.0
			effects_ref.fire_projectile(m_pos, -global_transform.basis.z, 190.0, 240.0, 18.0, "player", "missile")
			AudioManager.play_sfx("explosion", 0.14, -4.0)
	elif vehicle_kind == "heli" and missile_cd <= 0.0 and effects_ref:
		missile_cd = 0.38
		var m_pos := global_position - global_transform.basis.z * 5.5
		effects_ref.fire_projectile(m_pos, -global_transform.basis.z, 165.0, 140.0, 12.0, "player", "missile")
		AudioManager.play_sfx("gun_shotgun", 0.08, -3.0)

func apply_damage(dmg: float) -> void:
	if is_wrecked:
		return
	hp = maxf(0.0, hp - dmg)
	if hp <= 0.0:
		is_wrecked = true
		if effects_ref:
			effects_ref.spawn_explosion(global_position + Vector3(0, 2.0, 0), 22.0, 220.0, 40000.0)
		exploded.emit(self)

func extinguish() -> void:
	pass
