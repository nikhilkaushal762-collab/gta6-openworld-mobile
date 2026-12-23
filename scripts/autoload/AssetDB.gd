extends Node
## Cached loader & spec registry for all 102 CC0 GLB 3D models and 8 Poly Haven PBR texture sets.
## Computes exact bounding box scaling so zero vehicles, buildings, or characters float or sink.

var _scene_cache: Dictionary = {}
var _tex_cache: Dictionary = {}
var _mat_cache: Dictionary = {}

# Vehicle specifications: 18+ distinct realistic vehicles!
const VEHICLE_SPECS: Dictionary = {
	"supercar_white": {"name": "Apex V12 GT", "kind": "car", "model": "models/vehicles/supercar_white.glb", "len": 4.6, "mass": 1450.0, "max_speed": 62.0, "engine_force": 19500.0, "hp": 140.0, "offroad": false, "wheel_model": "models/vehicles/wheel_sport.glb", "wheel_r": 0.36},
	"supercar_classic": {"name": "Vice Countach", "kind": "car", "model": "models/vehicles/supercar_classic.glb", "len": 4.5, "mass": 1400.0, "max_speed": 58.0, "engine_force": 18500.0, "hp": 135.0, "offroad": false, "wheel_model": "models/vehicles/wheel_sport.glb", "wheel_r": 0.35},
	"coupe_sport": {"name": "Neon Coupe RS", "kind": "car", "model": "models/vehicles/coupe_sport.glb", "len": 4.3, "mass": 1380.0, "max_speed": 50.0, "engine_force": 16000.0, "hp": 130.0, "offroad": false, "wheel_model": "models/vehicles/wheel_sport.glb", "wheel_r": 0.34},
	"sedan_luxury": {"name": "Sovereign Sedan", "kind": "car", "model": "models/vehicles/sedan_luxury.glb", "len": 4.8, "mass": 1650.0, "max_speed": 42.0, "engine_force": 15500.0, "hp": 150.0, "offroad": false, "wheel_model": "models/vehicles/wheel_sport.glb", "wheel_r": 0.35},
	"sedan_taxi": {"name": "Metro Cab", "kind": "car", "model": "models/vehicles/sedan_taxi.glb", "len": 4.6, "mass": 1700.0, "max_speed": 38.0, "engine_force": 14500.0, "hp": 160.0, "offroad": false, "wheel_model": "models/vehicles/wheel_sport.glb", "wheel_r": 0.36},
	"sedan_civil": {"name": "Coast Cruiser", "kind": "car", "model": "models/vehicles/sedan_civil.glb", "len": 4.5, "mass": 1520.0, "max_speed": 40.0, "engine_force": 14000.0, "hp": 135.0, "offroad": false, "wheel_model": "models/vehicles/wheel_sport.glb", "wheel_r": 0.34},
	"suv_rally": {"name": "Dune Raid SUV", "kind": "car", "model": "models/vehicles/suv_rally.glb", "len": 4.9, "mass": 2100.0, "max_speed": 46.0, "engine_force": 21500.0, "hp": 220.0, "offroad": true, "wheel_model": "models/vehicles/wheel_offroad.glb", "wheel_r": 0.44},
	"suv_military": {"name": "Tactical 4x4", "kind": "car", "model": "models/vehicles/suv_military.glb", "len": 5.0, "mass": 2500.0, "max_speed": 40.0, "engine_force": 24000.0, "hp": 320.0, "offroad": true, "wheel_model": "models/vehicles/wheel_offroad.glb", "wheel_r": 0.46},
	"muscle_car": {"name": "Diablo Muscle", "kind": "car", "model": "models/vehicles/muscle_car.glb", "len": 4.7, "mass": 1620.0, "max_speed": 54.0, "engine_force": 20500.0, "hp": 155.0, "offroad": false, "wheel_model": "models/vehicles/wheel_sport.glb", "wheel_r": 0.37},
	"police_cruiser": {"name": "VCPD Interceptor", "kind": "police", "model": "models/vehicles/police_cruiser.glb", "len": 4.8, "mass": 1750.0, "max_speed": 50.0, "engine_force": 19000.0, "hp": 185.0, "offroad": false, "wheel_model": "models/vehicles/wheel_sport.glb", "wheel_r": 0.36},
	"police_suv": {"name": "SWAT Enforcer", "kind": "police", "model": "models/vehicles/police_suv.glb", "len": 5.2, "mass": 2350.0, "max_speed": 44.0, "engine_force": 22500.0, "hp": 260.0, "offroad": true, "wheel_model": "models/vehicles/wheel_offroad.glb", "wheel_r": 0.44},
	"fire_truck": {"name": "Ladder Engine 9", "kind": "firetruck", "model": "models/vehicles/fire_truck.glb", "len": 8.4, "mass": 4200.0, "max_speed": 34.0, "engine_force": 34000.0, "hp": 360.0, "offroad": true, "wheel_model": "models/vehicles/wheel_offroad.glb", "wheel_r": 0.50},
	"ambulance": {"name": "MedEvac Unit", "kind": "ambulance", "model": "models/vehicles/ambulance.glb", "len": 6.2, "mass": 2800.0, "max_speed": 38.0, "engine_force": 24000.0, "hp": 250.0, "offroad": false, "wheel_model": "models/vehicles/wheel_sport.glb", "wheel_r": 0.42},
	"tank_heavy": {"name": "Iron Titan Tank", "kind": "tank", "model": "models/vehicles/tank_heavy.glb", "len": 7.2, "mass": 6500.0, "max_speed": 22.0, "engine_force": 48000.0, "hp": 900.0, "offroad": true, "wheel_model": "models/vehicles/wheel_offroad.glb", "wheel_r": 0.48},
	"apc_armored": {"name": "Rhino APC", "kind": "tank", "model": "models/vehicles/apc_armored.glb", "len": 6.6, "mass": 4800.0, "max_speed": 29.0, "engine_force": 38000.0, "hp": 620.0, "offroad": true, "wheel_model": "models/vehicles/wheel_offroad.glb", "wheel_r": 0.48},
	"fighter_jet": {"name": "F-29 Viper Jet", "kind": "jet", "model": "models/vehicles/fighter_jet.glb", "len": 13.5, "mass": 3200.0, "max_speed": 115.0, "engine_force": 65000.0, "hp": 340.0, "offroad": false, "wheel_model": "", "wheel_r": 0.3},
	"stealth_jet": {"name": "Ghost Raider X", "kind": "jet", "model": "models/vehicles/stealth_jet.glb", "len": 14.5, "mass": 3400.0, "max_speed": 125.0, "engine_force": 72000.0, "hp": 380.0, "offroad": false, "wheel_model": "", "wheel_r": 0.3},
	"airliner": {"name": "Apex Air 740", "kind": "plane", "model": "models/vehicles/airliner.glb", "len": 20.0, "mass": 6000.0, "max_speed": 88.0, "engine_force": 85000.0, "hp": 450.0, "offroad": false, "wheel_model": "", "wheel_r": 0.3},
	"prop_plane": {"name": "Corsair Prop", "kind": "plane", "model": "models/vehicles/prop_plane.glb", "len": 9.8, "mass": 1900.0, "max_speed": 68.0, "engine_force": 35000.0, "hp": 220.0, "offroad": false, "wheel_model": "", "wheel_r": 0.3},
	"helicopter": {"name": "Valkyrie Chopper", "kind": "heli", "model": "models/vehicles/helicopter.glb", "len": 11.5, "mass": 2600.0, "max_speed": 58.0, "engine_force": 45000.0, "hp": 290.0, "offroad": false, "wheel_model": "", "wheel_r": 0.3},
}

func get_scene(rel_path: String) -> PackedScene:
	var full := rel_path if rel_path.begins_with("res://") else ("res://assets/" + rel_path)
	if _scene_cache.has(full):
		return _scene_cache[full]
	if ResourceLoader.exists(full):
		var sc := load(full) as PackedScene
		_scene_cache[full] = sc
		return sc
	return null

func instantiate_model(rel_path: String, target_max_dim: float = 0.0, align_bottom_zero: bool = true, yaw_deg: float = 0.0) -> Node3D:
	var sc := get_scene(rel_path)
	if not sc:
		var empty := Node3D.new()
		return empty
	var root := Node3D.new()
	var inst := sc.instantiate() as Node3D
	root.add_child(inst)
	if yaw_deg != 0.0:
		inst.rotation_degrees.y = yaw_deg

	var aabb := compute_aabb(inst)
	if aabb.size.length() > 0.001:
		var max_axis := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
		if target_max_dim > 0.0:
			var s := target_max_dim / max_axis
			inst.scale = Vector3(s, s, s)
			aabb = AABB(aabb.position * s, aabb.size * s)
		if align_bottom_zero:
			var center_x := aabb.position.x + aabb.size.x * 0.5
			var center_z := aabb.position.z + aabb.size.z * 0.5
			inst.position -= Vector3(center_x, aabb.position.y, center_z)
	return root

func instantiate_model_fit_height(rel_path: String, target_height: float, align_bottom_zero: bool = true) -> Node3D:
	var sc := get_scene(rel_path)
	if not sc:
		return Node3D.new()
	var root := Node3D.new()
	var inst := sc.instantiate() as Node3D
	root.add_child(inst)
	var aabb := compute_aabb(inst)
	if aabb.size.y > 0.001:
		var s := target_height / aabb.size.y
		inst.scale = Vector3(s, s, s)
		aabb = AABB(aabb.position * s, aabb.size * s)
		if align_bottom_zero:
			inst.position -= Vector3(aabb.position.x + aabb.size.x * 0.5, aabb.position.y, aabb.position.z + aabb.size.z * 0.5)
	return root

func compute_aabb(node: Node3D) -> AABB:
	var has := false
	var min_p := Vector3(1e9, 1e9, 1e9)
	var max_p := Vector3(-1e9, -1e9, -1e9)
	var stack: Array = [[node, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var pair = stack.pop_back()
		var n: Node = pair[0]
		var xf: Transform3D = pair[1]
		if n is MeshInstance3D and n.mesh != null:
			var mi := n as MeshInstance3D
			var b := mi.mesh.get_aabb()
			for ix in range(2):
				for iy in range(2):
					for iz in range(2):
						var corner := b.position + Vector3(b.size.x * ix, b.size.y * iy, b.size.z * iz)
						var wc := xf * corner
						min_p.x = minf(min_p.x, wc.x)
						min_p.y = minf(min_p.y, wc.y)
						min_p.z = minf(min_p.z, wc.z)
						max_p.x = maxf(max_p.x, wc.x)
						max_p.y = maxf(max_p.y, wc.y)
						max_p.z = maxf(max_p.z, wc.z)
						has = true
		for c in n.get_children():
			var cxf := xf
			if c is Node3D:
				cxf = xf * (c as Node3D).transform
			stack.append([c, cxf])
	if not has:
		return AABB(Vector3.ZERO, Vector3.ZERO)
	return AABB(min_p, max_p - min_p)

func get_texture(rel_path: String) -> Texture2D:
	var full := rel_path if rel_path.begins_with("res://") else ("res://assets/textures/" + rel_path)
	if _tex_cache.has(full):
		return _tex_cache[full]
	if ResourceLoader.exists(full):
		var t := load(full) as Texture2D
		_tex_cache[full] = t
		return t
	return null

func get_pbr_material(tex_key: String, uv_scale: Vector2 = Vector2(1, 1), tint: Color = Color.WHITE, roughness_val: float = 0.85, metallic_val: float = 0.0) -> StandardMaterial3D:
	var key := "%s_%s_%s" % [tex_key, str(uv_scale), tint.to_html()]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = roughness_val
	mat.metallic = metallic_val
	mat.uv1_scale = Vector3(uv_scale.x, uv_scale.y, 1.0)
	var alb := get_texture(tex_key + "_albedo.jpg")
	if alb:
		mat.albedo_texture = alb
	var nrm := get_texture(tex_key + "_normal.jpg")
	if nrm:
		mat.normal_enabled = true
		mat.normal_texture = nrm
		mat.normal_scale = 0.9
	var rgh := get_texture(tex_key + "_roughness.jpg")
	if rgh:
		mat.roughness_texture = rgh
	_mat_cache[key] = mat
	return mat
