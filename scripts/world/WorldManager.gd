extends Node3D
class_name WorldManager
## Orchestrates the 4km x 4km multi-biome open world:
## - 8x8 TerrainChunk streaming with PBR multi-biome shader
## - Dynamic Day-Night cycle, skybox, shadows, bloom, biome atmospheric fog
## - Roads, elevated canyon arch bridge, ocean, frozen ice lake
## - Airport runway, Military Base compound (5-star trigger), and all 8 interactive city landmarks
## - TransitSystem (Inter-City Train + Metro)

signal interaction_zone_entered(zone_id: String)
signal interaction_zone_exited(zone_id: String)

var chunks: Dictionary = {} # Vector2i -> TerrainChunk
var terrain_mat: ShaderMaterial
var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var transit: TransitSystem

var day_time: float = 0.34 # Start at golden morning/noon neon-coastal vibes!
var interactive_zones: Array[Dictionary] = [] # {id, pos, radius, label_en, label_hi, color}
var showroom_spots: Array[Transform3D] = []
var active_biome: WorldMath.Biome = WorldMath.Biome.CITY
var current_zone_id: String = ""

const STREAM_NEAR_DIST: float = 950.0
const STREAM_VIS_DIST: float = 1650.0

func _ready() -> void:
	_setup_lighting_and_env()
	_setup_terrain_shader()
	_build_all_terrain_chunks()
	_build_water_and_ice()
	_build_roads_and_bridges()
	_build_airport()
	_build_military_base()
	_build_city_and_landmarks()
	transit = TransitSystem.new()
	transit.name = "TransitSystem"
	add_child(transit)
	transit.build_network()
	GameState.graphics_changed.connect(_apply_graphics_quality)
	_apply_graphics_quality(GameState.graphics_quality)

func _setup_lighting_and_env() -> void:
	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.light_color = Color(1.0, 0.94, 0.84)
	sun_light.light_energy = 1.45
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 160.0
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.rotation_degrees = Vector3(-42.0, 38.0, 0.0)
	add_child(sun_light)

	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.42, 0.84)
	sky_mat.sky_horizon_color = Color(0.95, 0.62, 0.56) # GTA 6 Vice neon sunset tint!
	sky_mat.ground_bottom_color = Color(0.18, 0.16, 0.22)
	sky_mat.ground_horizon_color = Color(0.75, 0.55, 0.58)
	sky_mat.sun_angle_max = 28.0

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.18
	env.glow_hdr_threshold = 0.95
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.68, 0.82)
	env.fog_density = 0.00065
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.25

	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

func _apply_graphics_quality(q: String) -> void:
	if not world_env or not sun_light:
		return
	var env := world_env.environment
	match q:
		"Medium":
			sun_light.shadow_enabled = false
			env.glow_enabled = false
			env.fog_density = 0.00095
		"High":
			sun_light.shadow_enabled = true
			sun_light.directional_shadow_max_distance = 130.0
			env.glow_enabled = true
			env.glow_bloom = 0.16
			env.fog_density = 0.00065
		"Ultra":
			sun_light.shadow_enabled = true
			sun_light.directional_shadow_max_distance = 220.0
			env.glow_enabled = true
			env.glow_bloom = 0.28
			env.fog_density = 0.0005

func _setup_terrain_shader() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform sampler2D tex_city : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nrm_city : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_sand : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nrm_sand : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_snow : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nrm_snow : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_rock : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nrm_rock : hint_normal, filter_linear_mipmap, repeat_enable;

void fragment() {
	vec4 w = COLOR;
	float sum = max(w.r + w.g + w.b + w.a, 0.001);
	w /= sum;
	vec3 c_city = texture(tex_city, UV).rgb;
	vec3 c_sand = texture(tex_sand, UV).rgb;
	vec3 c_snow = texture(tex_snow, UV).rgb * 1.12;
	vec3 c_rock = texture(tex_rock, UV).rgb;
	ALBEDO = c_city * w.r + c_sand * w.g + c_snow * w.b + c_rock * w.a;
	vec3 n_city = texture(nrm_city, UV).rgb;
	vec3 n_sand = texture(nrm_sand, UV).rgb;
	vec3 n_snow = texture(nrm_snow, UV).rgb;
	vec3 n_rock = texture(nrm_rock, UV).rgb;
	NORMAL_MAP = n_city * w.r + n_sand * w.g + n_snow * w.b + n_rock * w.a;
	NORMAL_MAP_DEPTH = 0.8;
	ROUGHNESS = 0.90 * w.r + 0.94 * w.g + 0.55 * w.b + 0.92 * w.a;
	METALLIC = 0.02 * w.b;
}
"""
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = sh
	terrain_mat.set_shader_parameter("tex_city", AssetDB.get_texture("grass_tropical_albedo.jpg"))
	terrain_mat.set_shader_parameter("nrm_city", AssetDB.get_texture("grass_tropical_normal.jpg"))
	terrain_mat.set_shader_parameter("tex_sand", AssetDB.get_texture("sand_albedo.jpg"))
	terrain_mat.set_shader_parameter("nrm_sand", AssetDB.get_texture("sand_normal.jpg"))
	terrain_mat.set_shader_parameter("tex_snow", AssetDB.get_texture("snow_albedo.jpg"))
	terrain_mat.set_shader_parameter("nrm_snow", AssetDB.get_texture("snow_normal.jpg"))
	terrain_mat.set_shader_parameter("tex_rock", AssetDB.get_texture("rock_mountain_albedo.jpg"))
	terrain_mat.set_shader_parameter("nrm_rock", AssetDB.get_texture("rock_mountain_normal.jpg"))

func _build_all_terrain_chunks() -> void:
	var parent := Node3D.new()
	parent.name = "TerrainChunks"
	add_child(parent)
	for cz in range(WorldMath.CHUNK_COUNT):
		for cx in range(WorldMath.CHUNK_COUNT):
			var ch := TerrainChunk.new()
			parent.add_child(ch)
			ch.build(cx, cz, terrain_mat)
			chunks[Vector2i(cx, cz)] = ch

func _build_water_and_ice() -> void:
	# Vast ocean surrounding the coastal beaches
	var ocean := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(5600, 5600)
	ocean.mesh = pm
	ocean.position = Vector3(0, WorldMath.SEA_LEVEL, 0)
	var omat := StandardMaterial3D.new()
	omat.albedo_color = Color(0.05, 0.36, 0.56, 0.92)
	omat.roughness = 0.14
	omat.metallic = 0.35
	omat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ocean.material_override = omat
	add_child(ocean)

	# Frozen Ice Lake in the Snow biome (low tire traction handled in BaseVehicle!)
	var lp: Vector2 = WorldMath.LANDMARKS["ice_lake"]
	var lake_body := StaticBody3D.new()
	lake_body.position = Vector3(lp.x, 14.08, lp.y)
	var lake_mesh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 185.0; cm.bottom_radius = 185.0; cm.height = 0.35; cm.radial_segments = 32
	lake_mesh.mesh = cm
	lake_mesh.material_override = AssetDB.get_pbr_material("ice", Vector2(18, 18), Color(0.75, 0.92, 1.0), 0.08, 0.25)
	lake_body.add_child(lake_mesh)
	var cs := CollisionShape3D.new()
	var csh := CylinderShape3D.new()
	csh.radius = 185.0; csh.height = 0.35
	cs.shape = csh
	lake_body.add_child(cs)
	add_child(lake_body)

func _build_roads_and_bridges() -> void:
	var road_root := Node3D.new()
	road_root.name = "RoadsAndBridges"
	add_child(road_root)

	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(0.96, 0.80, 0.18)
	stripe_mat.roughness = 0.6

	for seg in WorldMath.ROAD_SEGMENTS:
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var rw: float = seg["w"]
		var rtype: String = seg["type"]
		var dist := a.distance_to(b)
		var steps: int = maxi(1, int(dist / 26.0)) if rtype != "city" else maxi(1, int(dist / 60.0))

		var tex_key := "asphalt"
		var tint := Color(0.86, 0.86, 0.9)
		if rtype == "ice" or rtype == "snow":
			tint = Color(0.82, 0.90, 0.98)
		elif rtype == "desert":
			tint = Color(0.92, 0.80, 0.66)
		var mat := AssetDB.get_pbr_material(tex_key, Vector2(rw * 0.18, 2.0), tint, 0.82 if rtype != "ice" else 0.15)

		for s in range(steps):
			var t0 := float(s) / float(steps)
			var t1 := float(s + 1) / float(steps)
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			var h0 := WorldMath.get_road_surface_height(p0.x, p0.y) + 0.18
			var h1 := WorldMath.get_road_surface_height(p1.x, p1.y) + 0.18
			var v0 := Vector3(p0.x, h0, p0.y)
			var v1 := Vector3(p1.x, h1, p1.y)
			var mid := (v0 + v1) * 0.5
			var seg_len := v0.distance_to(v1)

			var sb := StaticBody3D.new()
			sb.collision_layer = 1
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(rw, 0.7 if rtype == "bridge" else 0.4, seg_len + 1.0)
			mi.mesh = bm
			mi.material_override = mat
			sb.add_child(mi)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = bm.size
			cs.shape = bs
			sb.add_child(cs)
			sb.position = mid - Vector3(0, bm.size.y * 0.42, 0)
			sb.look_at_from_position(sb.position, v1 - Vector3(0, bm.size.y * 0.42, 0), Vector3.UP)
			road_root.add_child(sb)

			# Yellow center line marking
			var stripe := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.32, 0.05, seg_len * 0.65)
			stripe.mesh = sm
			stripe.material_override = stripe_mat
			stripe.position = Vector3(0, bm.size.y * 0.5 + 0.03, 0)
			sb.add_child(stripe)

			# Bridge guardrails + piers so players NEVER drive off accidentally or see floating deck!
			if rtype == "bridge":
				for gx in [-rw * 0.48, rw * 0.48]:
					var rail := MeshInstance3D.new()
					var rmm := BoxMesh.new()
					rmm.size = Vector3(0.7, 1.4, seg_len + 0.8)
					rail.mesh = rmm
					rail.material_override = AssetDB.get_pbr_material("concrete", Vector2(1, 2), Color(0.8, 0.8, 0.82))
					rail.position = Vector3(gx, 0.9, 0)
					sb.add_child(rail)
					var rcs := CollisionShape3D.new()
					var rbs := BoxShape3D.new()
					rbs.size = rmm.size
					rcs.shape = rbs
					rcs.position = rail.position
					sb.add_child(rcs)
				if s % 3 == 0:
					var pier := MeshInstance3D.new()
					var pm := BoxMesh.new()
					pm.size = Vector3(rw * 0.75, 22.0, 2.5)
					pier.mesh = pm
					pier.material_override = AssetDB.get_pbr_material("concrete", Vector2(1, 4))
					pier.position = Vector3(mid.x, mid.y - 11.2, mid.z)
					road_root.add_child(pier)

	# Decorative iconic Canyon Arch Bridge model beneath the elevated road deck
	var arch := AssetDB.instantiate_model("models/buildings/bridge_arch.glb", 42.0, true)
	arch.position = Vector3(-460.0, -5.0, 30.0)
	arch.rotation_degrees.y = 26.0
	road_root.add_child(arch)

func _build_airport() -> void:
	var root := Node3D.new()
	root.name = "Airport"
	add_child(root)
	var ry := WorldMath.RUNWAY_Y
	var cx := (WorldMath.RUNWAY_START.x + WorldMath.RUNWAY_END.x) * 0.5
	var cz := WorldMath.RUNWAY_START.y
	var rlen := WorldMath.RUNWAY_START.distance_to(WorldMath.RUNWAY_END)

	# Solid runway tarmac slab
	var sb := StaticBody3D.new()
	sb.position = Vector3(cx, ry - 0.15, cz)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(rlen, 0.6, WorldMath.RUNWAY_WIDTH)
	mi.mesh = bm
	mi.material_override = AssetDB.get_pbr_material("asphalt", Vector2(24, 2), Color(0.76, 0.76, 0.8), 0.78)
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = bm.size
	cs.shape = bs
	sb.add_child(cs)
	root.add_child(sb)

	# Runway dashed white centerline + glowing edge lights
	var wmat := StandardMaterial3D.new(); wmat.albedo_color = Color.WHITE; wmat.emission_enabled = true; wmat.emission = Color.WHITE; wmat.emission_energy_multiplier = 0.6
	var lmat := StandardMaterial3D.new(); lmat.albedo_color = Color(0.2, 0.9, 1.0); lmat.emission_enabled = true; lmat.emission = Color(0.2, 0.9, 1.0); lmat.emission_energy_multiplier = 3.0
	for i in range(18):
		var lx := WorldMath.RUNWAY_START.x + 28.0 + float(i) * 42.0
		var dash := MeshInstance3D.new()
		var dm := BoxMesh.new(); dm.size = Vector3(18.0, 0.06, 1.1)
		dash.mesh = dm; dash.material_override = wmat
		dash.position = Vector3(lx, ry + 0.18, cz)
		root.add_child(dash)
		for side in [-1.0, 1.0]:
			var bl := MeshInstance3D.new()
			var blm := SphereMesh.new(); blm.radius = 0.45
			bl.mesh = blm; bl.material_override = lmat
			bl.position = Vector3(lx, ry + 0.45, cz + side * (WorldMath.RUNWAY_WIDTH * 0.5 + 1.2))
			root.add_child(bl)

	# Terminal, Control Tower, Hangars (real GLB models!)
	_place_building(root, "models/buildings/airport_terminal.glb", Vector3(-620, ry, 1210), 22.0, 0.0)
	_place_building(root, "models/buildings/airport_tower.glb", Vector3(-540, ry, 1205), 34.0, 0.0)
	_place_building(root, "models/buildings/aircraft_hangar.glb", Vector3(-760, ry, 1200), 18.0, 90.0)
	_place_building(root, "models/buildings/aircraft_hangar.glb", Vector3(-430, ry, 1200), 18.0, 90.0)
	_add_zone("airport", Vector2(-620, 1255), 35.0, "Airport", "एयरपोर्ट", Color(0.25, 0.85, 1.0))

func _build_military_base() -> void:
	var root := Node3D.new()
	root.name = "MilitaryBase"
	add_child(root)
	var c := WorldMath.MIL_BASE_CENTER
	var h := WorldMath.MIL_BASE_HALF
	var y := WorldMath.MIL_BASE_Y

	# Concrete compound ground pad
	var pad := StaticBody3D.new()
	pad.position = Vector3(c.x, y - 0.15, c.y)
	var pmi := MeshInstance3D.new()
	var pbm := BoxMesh.new(); pbm.size = Vector3(h.x * 2.0, 0.5, h.y * 2.0)
	pmi.mesh = pbm
	pmi.material_override = AssetDB.get_pbr_material("concrete", Vector2(18, 14), Color(0.76, 0.78, 0.72), 0.9)
	pad.add_child(pmi)
	var pcs := CollisionShape3D.new(); var pbs := BoxShape3D.new(); pbs.size = pbm.size; pcs.shape = pbs
	pad.add_child(pcs)
	root.add_child(pad)

	# Perimeter walls (with southern gate opening for driving in!)
	var wall_mat := AssetDB.get_pbr_material("concrete", Vector2(8, 2), Color(0.55, 0.58, 0.52), 0.9)
	_add_wall(root, Vector3(c.x, y + 3.0, c.y - h.y), Vector3(h.x * 2.0, 6.0, 2.2), wall_mat)
	_add_wall(root, Vector3(c.x - h.x, y + 3.0, c.y), Vector3(2.2, 6.0, h.y * 2.0), wall_mat)
	_add_wall(root, Vector3(c.x + h.x, y + 3.0, c.y), Vector3(2.2, 6.0, h.y * 2.0), wall_mat)
	_add_wall(root, Vector3(c.x - h.x * 0.55, y + 3.0, c.y + h.y), Vector3(h.x * 0.9, 6.0, 2.2), wall_mat)
	_add_wall(root, Vector3(c.x + h.x * 0.55, y + 3.0, c.y + h.y), Vector3(h.x * 0.9, 6.0, 2.2), wall_mat)

	# Hangars, bunkers, guard houses, radar tower
	_place_building(root, "models/buildings/aircraft_hangar.glb", Vector3(c.x - 95, y, c.y - 50), 18.0, 0.0)
	_place_building(root, "models/buildings/concrete_bunker.glb", Vector3(c.x + 85, y, c.y - 60), 14.0, 180.0)
	_place_building(root, "models/buildings/concrete_bunker.glb", Vector3(c.x + 85, y, c.y + 40), 14.0, 90.0)
	_place_building(root, "models/buildings/guard_house.glb", Vector3(c.x - 35, y, c.y + h.y + 6), 8.5, 0.0)
	_place_building(root, "models/buildings/airport_tower.glb", Vector3(c.x - 140, y, c.y + 100), 26.0, 0.0)

	# Military airstrip inside base
	var strip := MeshInstance3D.new()
	var sbm := BoxMesh.new(); sbm.size = Vector3(310.0, 0.08, 26.0)
	strip.mesh = sbm
	strip.material_override = AssetDB.get_pbr_material("asphalt", Vector2(12, 2), Color(0.6, 0.62, 0.6))
	strip.position = Vector3(c.x, y + 0.14, c.y + 70.0)
	root.add_child(strip)

	_add_zone("military_base", c, 150.0, "Military Base (5★)", "मिलिट्री बेस (5★)", Color(1.0, 0.18, 0.18))

func _add_wall(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material) -> void:
	var sb := StaticBody3D.new()
	sb.position = pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = sz
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)

func _build_city_and_landmarks() -> void:
	var root := Node3D.new()
	root.name = "CityAndLandmarks"
	add_child(root)

	# --- ALL 8 INTERACTIVE CITY LANDMARKS ---
	var y := 4.0
	# 1. Car Dealership / Showroom
	var cd: Vector2 = WorldMath.LANDMARKS["car_dealership"]
	_place_building(root, "models/buildings/car_dealership.glb", Vector3(cd.x, y, cd.y), 14.0, 180.0)
	_add_zone("car_dealership", cd + Vector2(0, 18), 18.0, "Car Showroom", "कार शोरूम", Color(1.0, 0.25, 0.78))
	showroom_spots.append(Transform3D(Basis.IDENTITY, Vector3(cd.x - 10, y + 0.8, cd.y + 18)))
	showroom_spots.append(Transform3D(Basis.IDENTITY, Vector3(cd.x, y + 0.8, cd.y + 20)))
	showroom_spots.append(Transform3D(Basis.IDENTITY, Vector3(cd.x + 10, y + 0.8, cd.y + 18)))

	# 2. Car Garage / Repair Shop
	var cg: Vector2 = WorldMath.LANDMARKS["car_garage"]
	_place_building(root, "models/buildings/repair_garage.glb", Vector3(cg.x, y, cg.y), 12.0, 0.0)
	_add_zone("car_garage", cg + Vector2(0, 16), 14.0, "Garage / Mods", "गैराज / रिपेयर", Color(0.25, 0.95, 0.55))

	# 3. Food Hub
	var fh: Vector2 = WorldMath.LANDMARKS["food_hub"]
	_place_building(root, "models/buildings/food_dhaba.glb", Vector3(fh.x, y, fh.y), 11.0, 180.0)
	_place_building(root, "models/buildings/food_diner.glb", Vector3(fh.x + 26, y, fh.y + 2), 11.0, 180.0)
	_add_zone("food_hub", fh + Vector2(10, 15), 14.0, "Food Hub", "फूड हब", Color(1.0, 0.65, 0.15))

	# 4. Gun Shop
	var gs: Vector2 = WorldMath.LANDMARKS["gun_shop"]
	_place_building(root, "models/buildings/retail_shop.glb", Vector3(gs.x, y, gs.y), 11.0, 90.0)
	_add_zone("gun_shop", gs + Vector2(-14, 0), 13.0, "Gun Shop", "गन शॉप", Color(1.0, 0.88, 0.18))

	# 5. Police Station
	var ps: Vector2 = WorldMath.LANDMARKS["police_station"]
	_place_building(root, "models/buildings/police_station.glb", Vector3(ps.x, y, ps.y), 16.0, 90.0)
	_add_zone("police_station", ps + Vector2(18, 0), 14.0, "Police HQ", "पुलिस स्टेशन", Color(0.25, 0.55, 1.0))

	# 6. Fire Station
	var fs: Vector2 = WorldMath.LANDMARKS["fire_station"]
	_place_building(root, "models/buildings/fire_station.glb", Vector3(fs.x, y, fs.y), 15.0, -90.0)
	_add_zone("fire_station", fs + Vector2(-16, 0), 14.0, "Fire Station", "फायर स्टेशन", Color(1.0, 0.3, 0.15))

	# 7. Hospital
	var hp: Vector2 = WorldMath.LANDMARKS["hospital"]
	_place_building(root, "models/buildings/hospital.glb", Vector3(hp.x, y, hp.y), 20.0, 0.0)
	_add_zone("hospital", hp + Vector2(0, 20), 14.0, "Hospital", "अस्पताल", Color(0.95, 0.25, 0.35))

	# --- DOWNTOWN NEON METROPOLIS SKYLINE ---
	var sky_slots: Array[Array] = [
		[Vector2(80, 360), "models/buildings/skyscraper_office.glb", 58.0, 0.0],
		[Vector2(140, 210), "models/buildings/apartment_tower.glb", 42.0, 90.0],
		[Vector2(300, 340), "models/buildings/skyscraper_office.glb", 66.0, 180.0],
		[Vector2(340, 200), "models/buildings/apartment_tower.glb", 48.0, 0.0],
		[Vector2(480, 180), "models/buildings/skyscraper_office.glb", 54.0, 90.0],
		[Vector2(500, 370), "models/buildings/cinema_neon.glb", 18.0, -90.0],
		[Vector2(510, 520), "models/buildings/apartment_tower.glb", 44.0, 0.0],
		[Vector2(100, 540), "models/buildings/strip_mall.glb", 14.0, 0.0],
		[Vector2(310, 540), "models/buildings/skyscraper_office.glb", 52.0, 0.0],
		[Vector2(110, 740), "models/buildings/gas_station.glb", 9.0, 90.0],
		[Vector2(-110, 510), "models/buildings/apartment_tower.glb", 38.0, 90.0],
		[Vector2(-130, 70), "models/buildings/strip_mall.glb", 12.0, 0.0],
		[Vector2(330, 60), "models/buildings/apartment_tower.glb", 46.0, 180.0],
		# Syndicate Boss compound at SE Neon Core
		[Vector2(520, 585), "models/buildings/skyscraper_office.glb", 72.0, 0.0],
		# Dock Warehouse
		[Vector2(300, 960), "models/buildings/aircraft_hangar.glb", 16.0, 0.0],
		# Satellite Coastal City (SW)
		[Vector2(-820, 840), "models/buildings/apartment_tower.glb", 36.0, 0.0],
		[Vector2(-950, 860), "models/buildings/strip_mall.glb", 12.0, 90.0],
		[Vector2(-820, 1000), "models/buildings/cinema_neon.glb", 16.0, 180.0],
		[Vector2(-960, 1010), "models/buildings/gas_station.glb", 9.0, 0.0],
		# Desert Outpost & Mesa camp
		[Vector2(-1080, -320), "models/buildings/gas_station.glb", 9.0, 0.0],
		[Vector2(-1040, -250), "models/buildings/food_dhaba.glb", 10.0, 90.0],
		[Vector2(-1480, -900), "models/buildings/concrete_bunker.glb", 12.0, 0.0],
		# Snow Station
		[Vector2(880, -1120), "models/buildings/retail_shop.glb", 11.0, 0.0],
		[Vector2(920, -1060), "models/buildings/repair_garage.glb", 11.0, -90.0],
		# Mountain Summit outpost
		[Vector2(1460, -275), "models/buildings/guard_house.glb", 10.0, 180.0],
	]
	for item in sky_slots:
		var p: Vector2 = item[0]
		var gh := WorldMath.get_terrain_height(p.x, p.y)
		_place_building(root, item[1], Vector3(p.x, gh, p.y), item[2], item[3])

	# Neon billboards & street lamps lining main avenues
	for lx in [-180, -60, 60, 160, 280, 400, 520]:
		var lamp := AssetDB.instantiate_model_fit_height("models/props/street_lamp.glb", 8.5, true)
		lamp.position = Vector3(lx, y, 290)
		root.add_child(lamp)
		var lamp2 := AssetDB.instantiate_model_fit_height("models/props/street_lamp.glb", 8.5, true)
		lamp2.position = Vector3(lx, y, 310)
		lamp2.rotation_degrees.y = 180.0
		root.add_child(lamp2)
	for bb_pos in [Vector3(240, y, 278), Vector3(120, y, 452), Vector3(420, y, 130)]:
		var bb := AssetDB.instantiate_model_fit_height("models/props/billboard.glb", 13.0, true)
		bb.position = bb_pos
		root.add_child(bb)

func _place_building(parent: Node3D, rel_path: String, pos: Vector3, target_h: float, yaw_deg: float) -> void:
	var model := AssetDB.instantiate_model_fit_height(rel_path, target_h, true)
	model.position = pos
	model.rotation_degrees.y = yaw_deg
	parent.add_child(model)

	var aabb := AssetDB.compute_aabb(model)
	if aabb.size.length() > 0.5:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.position = pos + Vector3(0, aabb.size.y * 0.5, 0)
		sb.rotation_degrees.y = yaw_deg
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(maxf(2.0, aabb.size.x * 0.88), maxf(2.0, aabb.size.y), maxf(2.0, aabb.size.z * 0.88))
		cs.shape = bs
		sb.add_child(cs)
		parent.add_child(sb)

func _add_zone(zid: String, pos2: Vector2, radius: float, label_en: String, label_hi: String, col: Color) -> void:
	var y := WorldMath.get_road_surface_height(pos2.x, pos2.y)
	interactive_zones.append({
		"id": zid, "pos": pos2, "radius": radius,
		"label_en": label_en, "label_hi": label_hi, "color": col
	})
	if zid == "military_base":
		return
	# Glowing ground ring beacon so shops/stations are unmistakably visible in 3D!
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = minf(6.5, radius * 0.55)
	tm.outer_radius = minf(7.5, radius * 0.55 + 0.8)
	tm.rings = 24; tm.ring_segments = 12
	ring.mesh = tm
	ring.position = Vector3(pos2.x, y + 0.35, pos2.y)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = col
	rmat.emission_enabled = true
	rmat.emission = col
	rmat.emission_energy_multiplier = 2.6
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color.a = 0.82
	ring.material_override = rmat
	add_child(ring)

func update_streaming_and_sky(player_pos: Vector3, dt: float) -> void:
	# Dynamic day-night cycle (~12 minutes per full day!)
	day_time = fposmod(day_time + dt * 0.0014, 1.0)
	var sun_angle := day_time * TAU - PI * 0.5
	var elevation := sin(sun_angle) # -1 night, +1 noon
	var day_factor := clampf((elevation + 0.15) / 0.85, 0.0, 1.0)
	sun_light.rotation.x = -clampf(elevation, -0.35, 1.0) * 1.15 - 0.15
	sun_light.rotation.y += dt * 0.003
	sun_light.light_energy = lerpf(0.28, 1.65, day_factor)
	sun_light.light_color = Color(0.35, 0.45, 0.85).lerp(Color(1.0, 0.90, 0.78), clampf(day_factor * 1.3, 0.0, 1.0))

	# Skybox colors shift smoothly from Vice neon sunset to sunlit coastal blue to starry midnight
	sky_mat.sky_top_color = Color(0.03, 0.05, 0.14).lerp(Color(0.14, 0.44, 0.86), day_factor)
	sky_mat.sky_horizon_color = Color(0.12, 0.08, 0.24).lerp(Color(0.95, 0.62, 0.58), clampf(1.0 - absf(elevation - 0.2), 0.25, 1.0) * maxf(0.25, day_factor))
	world_env.environment.ambient_light_energy = lerpf(0.28, 0.78, day_factor)

	# Biome atmospheric fog transition
	active_biome = WorldMath.get_biome(player_pos.x, player_pos.z)
	var target_fog := WorldMath.get_biome_fog_color(active_biome, day_factor)
	world_env.environment.fog_light_color = world_env.environment.fog_light_color.lerp(target_fog, dt * 1.8)

	# Chunk streaming LOD
	for coord in chunks:
		var ch: TerrainChunk = chunks[coord]
		var cc_pos := Vector3(ch.origin_x + WorldMath.CHUNK_SIZE * 0.5, player_pos.y, ch.origin_z + WorldMath.CHUNK_SIZE * 0.5)
		var d := cc_pos.distance_to(player_pos)
		var near := d < STREAM_NEAR_DIST
		var vis := d < STREAM_VIS_DIST
		if near and not ch.props_populated:
			ch.populate_props()
		ch.set_active_lod(near, vis)

	# Check Military Base perimeter (triggers 5-STAR MAXIMUM HEAT!)
	var c := WorldMath.MIL_BASE_CENTER
	var h := WorldMath.MIL_BASE_HALF
	var inside_mil := absf(player_pos.x - c.x) < h.x and absf(player_pos.z - c.y) < h.y
	if inside_mil and not GameState.in_military_base:
		GameState.in_military_base = true
		GameState.set_wanted(5)
		AudioManager.play_vo("wanted_high", true)
		GameState.set_subtitle(GameState.tr_pair("WARNING: Restricted Military Base! 5-Star Heat!", "चेतावनी: मिलिट्री बेस में प्रवेश! 5-स्टार अलर्ट!"))
	elif not inside_mil and GameState.in_military_base:
		GameState.in_military_base = false

	# Check interactive shop/station zones
	var found_zone := ""
	var p2 := Vector2(player_pos.x, player_pos.z)
	for z in interactive_zones:
		if z["id"] == "military_base":
			continue
		if p2.distance_to(z["pos"]) < z["radius"]:
			found_zone = z["id"]
			break
	if found_zone != current_zone_id:
		if current_zone_id != "":
			interaction_zone_exited.emit(current_zone_id)
		current_zone_id = found_zone
		if current_zone_id != "":
			interaction_zone_entered.emit(current_zone_id)
