extends Node3D
class_name EffectsManager
## Handles explosions (fireball + shockwave impulse + blast damage), projectiles (rockets, tank shells,
## missiles, grenades), flamethrower stream + burn DoT, fire truck water cannon, tracers, and mission beacons.

var projectiles: Array[Dictionary] = [] # {node, vel, life, dmg, radius, owner_tag, kind}
var waypoint_pillar: Node3D
var sky_rings: Array[Node3D] = []

func _ready() -> void:
	_build_waypoint_pillar()

func _build_waypoint_pillar() -> void:
	waypoint_pillar = Node3D.new()
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.6; cm.bottom_radius = 1.6; cm.height = 95.0; cm.radial_segments = 16
	beam.mesh = cm
	beam.position.y = 47.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.25, 0.78, 0.34)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.22, 0.76)
	mat.emission_energy_multiplier = 2.8
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = mat
	waypoint_pillar.add_child(beam)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 3.2; tm.outer_radius = 4.0
	ring.mesh = tm
	ring.position.y = 1.0
	ring.material_override = mat
	waypoint_pillar.add_child(ring)
	waypoint_pillar.visible = false
	add_child(waypoint_pillar)

func update_waypoint(pos2: Vector2, active: bool) -> void:
	waypoint_pillar.visible = active
	if active:
		var y := WorldMath.get_road_surface_height(pos2.x, pos2.y)
		waypoint_pillar.global_position = Vector3(pos2.x, y, pos2.y)

func spawn_tracer(from_pos: Vector3, to_pos: Vector3, col: Color = Color(1.0, 0.88, 0.35), width: float = 0.06, life: float = 0.08) -> void:
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.2:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, width, dist)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 4.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	add_child(mi)
	mi.look_at_from_position((from_pos + to_pos) * 0.5, to_pos, Vector3.UP)
	get_tree().create_timer(life).timeout.connect(mi.queue_free)

func spawn_burst_particles(pos: Vector3, col: Color, count: int = 16, speed: float = 12.0, size: float = 0.8, life: float = 0.85, gravity: float = -6.0) -> void:
	var p := CPUParticles3D.new()
	p.position = pos
	p.emitting = true
	p.one_shot = true
	p.amount = count
	p.lifetime = life
	p.explosiveness = 0.92
	var mesh := SphereMesh.new()
	mesh.radius = size * 0.5
	mesh.height = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.6
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	p.mesh = mesh
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, gravity, 0)
	add_child(p)
	get_tree().create_timer(life + 0.5).timeout.connect(p.queue_free)

func spawn_explosion(pos: Vector3, radius: float = 12.0, max_dmg: float = 160.0, shockwave: float = 28000.0) -> void:
	AudioManager.play_sfx("explosion", 0.1, 2.0)
	# Layered fireball + bright core + thick dark smoke!
	spawn_burst_particles(pos + Vector3(0, 0.8, 0), Color(1.0, 0.92, 0.35), 22, 16.0, 2.4, 0.55, 2.0)
	spawn_burst_particles(pos + Vector3(0, 1.2, 0), Color(1.0, 0.36, 0.06), 28, 20.0, 2.8, 0.9, 3.0)
	spawn_burst_particles(pos + Vector3(0, 2.0, 0), Color(0.16, 0.15, 0.15), 24, 11.0, 3.4, 1.8, 4.5)

	# Expanding flash light
	var fl := OmniLight3D.new()
	fl.position = pos + Vector3(0, 2.0, 0)
	fl.light_color = Color(1.0, 0.65, 0.2)
	fl.light_energy = 12.0
	fl.omni_range = radius * 2.5
	add_child(fl)
	var tw := create_tween()
	tw.tween_property(fl, "light_energy", 0.0, 0.45)
	tw.tween_callback(fl.queue_free)

	# Shockwave physics impulse & blast damage on all nearby entities
	for v in get_tree().get_nodes_in_group("vehicles"):
		if not is_instance_valid(v):
			continue
		var v3 := v as Node3D
		if not v3:
			continue
		var d: float = v3.global_position.distance_to(pos)
		if d < radius and d > 0.05:
			var falloff: float = 1.0 - (d / radius)
			var dir: Vector3 = ((v3.global_position - pos).normalized() + Vector3.UP * 0.55).normalized()
			if v3 is RigidBody3D:
				(v3 as RigidBody3D).apply_central_impulse(dir * shockwave * falloff * 0.12)
			if v3.has_method("apply_damage"):
				v3.apply_damage(max_dmg * falloff * 0.85)

	for n in get_tree().get_nodes_in_group("npcs"):
		if not is_instance_valid(n):
			continue
		var n3 := n as Node3D
		if not n3:
			continue
		var d: float = n3.global_position.distance_to(pos)
		if d < radius:
			var falloff: float = 1.0 - (d / radius)
			if n3.has_method("apply_damage"):
				n3.apply_damage(max_dmg * falloff * 1.4, (n3.global_position - pos).normalized())

	for p in get_tree().get_nodes_in_group("player"):
		if is_instance_valid(p) and not GameState.player_in_vehicle:
			var p3 := p as Node3D
			if not p3:
				continue
			var d: float = p3.global_position.distance_to(pos)
			if d < radius * 0.85:
				var falloff: float = 1.0 - (d / (radius * 0.85))
				if p3.has_method("apply_damage"):
					p3.apply_damage(max_dmg * falloff * 0.45)

func fire_projectile(origin: Vector3, dir: Vector3, speed: float, dmg: float, radius: float, owner_tag: String, kind: String = "rocket") -> void:
	var node := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.25 if kind != "shell" else 0.35
	sm.height = sm.radius * 2.0
	node.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.5, 0.1) if kind != "missile" else Color(0.2, 0.9, 1.0)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 4.0
	node.material_override = mat
	node.position = origin
	add_child(node)
	projectiles.append({
		"node": node,
		"vel": dir.normalized() * speed,
		"life": 4.0 if kind != "grenade" else 2.0,
		"dmg": dmg,
		"radius": radius,
		"owner_tag": owner_tag,
		"kind": kind,
	})

func spawn_water_jet(origin: Vector3, dir: Vector3) -> void:
	spawn_burst_particles(origin + dir * 2.0, Color(0.45, 0.82, 1.0), 10, 18.0, 0.95, 0.55, -14.0)
	# Also extinguish nearby burning vehicles or fire mission targets!
	var hit_pt := origin + dir.normalized() * 14.0
	for v in get_tree().get_nodes_in_group("vehicles"):
		if is_instance_valid(v) and v.global_position.distance_to(hit_pt) < 12.0:
			if v.has_method("extinguish"):
				v.extinguish()
	for fz in get_tree().get_nodes_in_group("mission_fires"):
		if is_instance_valid(fz) and fz.global_position.distance_to(hit_pt) < 14.0:
			fz.set_meta("extinguished", true)
			fz.visible = false

func spawn_flame_stream(origin: Vector3, dir: Vector3, dmg: float) -> void:
	spawn_burst_particles(origin + dir * 1.4, Color(1.0, 0.45, 0.08), 8, 13.0, 1.1, 0.4, 2.5)
	var target_pt := origin + dir.normalized() * 8.0
	for n in get_tree().get_nodes_in_group("npcs"):
		if is_instance_valid(n) and n.global_position.distance_to(target_pt) < 7.5:
			n.apply_damage(dmg, dir)
	for v in get_tree().get_nodes_in_group("vehicles"):
		if is_instance_valid(v) and v.global_position.distance_to(target_pt) < 7.5 and not v.get("is_player_driven"):
			v.apply_damage(dmg * 0.65)

func _physics_process(dt: float) -> void:
	var space := get_world_3d().direct_space_state
	var alive: Array[Dictionary] = []
	for p in projectiles:
		var node: MeshInstance3D = p["node"]
		p["life"] -= dt
		if p["life"] <= 0.0:
			spawn_explosion(node.global_position, p["radius"], p["dmg"])
			node.queue_free()
			continue
		var vel: Vector3 = p["vel"]
		if p["kind"] == "grenade" or p["kind"] == "shell":
			vel.y -= 18.0 * dt if p["kind"] == "grenade" else 6.0 * dt
			p["vel"] = vel
		var next_pos := node.global_position + vel * dt
		var q := PhysicsRayQueryParameters3D.create(node.global_position, next_pos)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var hit_obj = hit["collider"]
			if not (p["owner_tag"] == "player" and hit_obj.is_in_group("player")):
				spawn_explosion(hit["position"], p["radius"], p["dmg"])
				node.queue_free()
				continue
		node.global_position = next_pos
		alive.append(p)
	projectiles = alive
