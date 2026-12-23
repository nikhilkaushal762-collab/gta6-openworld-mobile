extends Node3D
class_name TransitSystem
## Inter-City Train Network (5-station world loop) and Metro System (5-station city loop).
## Builds elevated viaduct tracks, station canopies, and moves multi-car rideable trains continuously.

var intercity_t: float = 0.0
var metro_t: float = 0.0
var intercity_root: Node3D
var metro_root: Node3D
var intercity_cars: Array[Node3D] = []
var metro_cars: Array[Node3D] = []
var intercity_pos: Vector3 = Vector3.ZERO
var metro_pos: Vector3 = Vector3.ZERO

const INTERCITY_SPEED: float = 0.0085 # full loop ~117s
const METRO_SPEED: float = 0.017      # full loop ~58s

func build_network() -> void:
	_build_rail_line(WorldMath.TRAIN_LOOP, Color(0.32, 0.34, 0.38), true, 14.0)
	_build_rail_line(WorldMath.METRO_LOOP, Color(0.18, 0.78, 0.96), false, 11.5)

	# Build station entrances & platforms
	for st in WorldMath.TRAIN_STATIONS:
		var p: Vector2 = st["pos"]
		var h := maxf(4.0, WorldMath.get_terrain_height(p.x, p.y))
		var plat := _make_box_platform(Vector3(p.x + 8.0, h + 1.0, p.y), Vector3(10.0, 2.0, 24.0), Color(0.24, 0.25, 0.28))
		add_child(plat)
		var bldg := AssetDB.instantiate_model_fit_height("models/buildings/subway_entrance.glb", 7.0, true)
		bldg.position = Vector3(p.x + 12.0, h, p.y)
		add_child(bldg)

	for st in WorldMath.METRO_STATIONS:
		var p: Vector2 = st["pos"]
		var h := 4.0
		var bldg := AssetDB.instantiate_model_fit_height("models/buildings/subway_entrance.glb", 6.5, true)
		bldg.position = Vector3(p.x + 8.0, h, p.y)
		add_child(bldg)
		var neon := _make_neon_sign_post(Vector3(p.x + 5.0, h, p.y), Color(0.1, 0.9, 1.0))
		add_child(neon)

	# Spawn Inter-City Train (Locomotive + 2 Passenger Coaches)
	intercity_root = Node3D.new()
	intercity_root.name = "InterCityTrain"
	add_child(intercity_root)
	var loco := AssetDB.instantiate_model("models/vehicles/train_commuter.glb", 17.0, true)
	intercity_root.add_child(loco)
	intercity_cars.append(loco)
	for _i in range(2):
		var coach := AssetDB.instantiate_model("models/vehicles/train_coach.glb", 16.5, true)
		intercity_root.add_child(coach)
		intercity_cars.append(coach)

	# Spawn Metro Train (3 Silver Subway Cars)
	metro_root = Node3D.new()
	metro_root.name = "MetroTrain"
	add_child(metro_root)
	for _i in range(3):
		var mcar := AssetDB.instantiate_model("models/vehicles/metro_car.glb", 13.5, true)
		metro_root.add_child(mcar)
		metro_cars.append(mcar)

func _build_rail_line(loop: Array[Vector2], rail_col: Color, ground_level: bool, elevated_h: float) -> void:
	var track_mat := AssetDB.get_pbr_material("concrete", Vector2(1, 4), rail_col, 0.85, 0.2)
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.75, 0.78, 0.82)
	steel_mat.metallic = 0.85
	steel_mat.roughness = 0.35

	var n := loop.size()
	for i in range(n):
		var a := loop[i]
		var b := loop[(i + 1) % n]
		var dist := a.distance_to(b)
		var steps: int = maxi(2, int(dist / 32.0))
		for s in range(steps):
			var t0 := float(s) / float(steps)
			var t1 := float(s + 1) / float(steps)
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			var h0 := maxf(4.0, WorldMath.get_terrain_height(p0.x, p0.y)) + 0.55 if ground_level else elevated_h
			var h1 := maxf(4.0, WorldMath.get_terrain_height(p1.x, p1.y)) + 0.55 if ground_level else elevated_h
			var v0 := Vector3(p0.x, h0, p0.y)
			var v1 := Vector3(p1.x, h1, p1.y)
			var mid := (v0 + v1) * 0.5
			var seg_len := v0.distance_to(v1)
			var dir := (v1 - v0).normalized()

			var bed := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(3.6 if ground_level else 3.2, 0.7, seg_len + 0.4)
			bed.mesh = bm
			bed.material_override = track_mat
			bed.position = mid - Vector3(0, 0.2, 0)
			bed.look_at_from_position(bed.position, v1, Vector3.UP)
			add_child(bed)

			# Solid rail pillar supports for elevated Metro
			if not ground_level and s % 2 == 0:
				var th := WorldMath.get_terrain_height(p0.x, p0.y)
				var ph := maxf(2.0, h0 - th)
				var pillar := MeshInstance3D.new()
				var pm := BoxMesh.new()
				pm.size = Vector3(1.1, ph, 1.1)
				pillar.mesh = pm
				pillar.material_override = track_mat
				pillar.position = Vector3(p0.x, th + ph * 0.5, p0.y)
				add_child(pillar)

			# Two steel rail tops
			for rx in [-0.85, 0.85]:
				var rail := MeshInstance3D.new()
				var rm := BoxMesh.new()
				rm.size = Vector3(0.18, 0.2, seg_len + 0.2)
				rail.mesh = rm
				rail.material_override = steel_mat
				var right := dir.cross(Vector3.UP).normalized()
				rail.position = mid + right * rx + Vector3(0, 0.22, 0)
				rail.look_at_from_position(rail.position, v1 + right * rx + Vector3(0, 0.22, 0), Vector3.UP)
				add_child(rail)

func _make_box_platform(pos: Vector3, sz: Vector3, col: Color) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = AssetDB.get_pbr_material("concrete", Vector2(2, 4), col, 0.85)
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	sb.add_child(cs)
	return sb

func _make_neon_sign_post(pos: Vector3, col: Color) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.14; pm.bottom_radius = 0.18; pm.height = 5.5
	pole.mesh = pm
	pole.position.y = 2.75
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.13, 0.16)
	pole.material_override = m
	n.add_child(pole)

	var glow := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(2.2, 0.9, 0.25)
	glow.mesh = gm
	glow.position.y = 5.7
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = col
	gmat.emission_enabled = true
	gmat.emission = col
	gmat.emission_energy_multiplier = 2.4
	glow.material_override = gmat
	n.add_child(glow)
	return n

func _process(dt: float) -> void:
	intercity_t = fposmod(intercity_t + dt * INTERCITY_SPEED, 1.0)
	metro_t = fposmod(metro_t + dt * METRO_SPEED, 1.0)
	_place_train(intercity_cars, WorldMath.TRAIN_LOOP, intercity_t, 0.0042, true)
	_place_train(metro_cars, WorldMath.METRO_LOOP, metro_t, 0.0085, false)
	if not intercity_cars.is_empty():
		intercity_pos = intercity_cars[0].global_position
	if not metro_cars.is_empty():
		metro_pos = metro_cars[0].global_position

func _place_train(cars: Array[Node3D], loop: Array[Vector2], head_t: float, spacing_t: float, ground_level: bool) -> void:
	for i in range(cars.size()):
		var sample := WorldMath.sample_closed_loop(loop, head_t - float(i) * spacing_t)
		var p2: Vector2 = sample["pos"]
		var d2: Vector2 = sample["dir"]
		var y := maxf(4.0, WorldMath.get_terrain_height(p2.x, p2.y)) + 0.9 if ground_level else 11.9
		var car := cars[i]
		car.global_position = Vector3(p2.x, y, p2.y)
		var target := Vector3(p2.x + d2.x * 10.0, y, p2.y + d2.y * 10.0)
		car.look_at(target, Vector3.UP)

func get_nearest_train_pos(from_pos: Vector3) -> Dictionary:
	var d_inter := from_pos.distance_to(intercity_pos)
	var d_metro := from_pos.distance_to(metro_pos)
	if d_inter < d_metro:
		return {"kind": "train", "pos": intercity_pos, "dist": d_inter}
	return {"kind": "metro", "pos": metro_pos, "dist": d_metro}
