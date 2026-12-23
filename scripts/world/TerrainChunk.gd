extends Node3D
class_name TerrainChunk
## Single 500m x 500m chunk of the 4km x 4km open world.
## Generates PBR multi-biome terrain mesh + solid ConcavePolygonShape3D collider + biome vegetation/rocks.

var chunk_coord: Vector2i
var origin_x: float
var origin_z: float
var body: StaticBody3D
var mesh_inst: MeshInstance3D
var props_root: Node3D
var props_populated: bool = false
var is_detailed: bool = true

const SUBDIVS: int = 20 # 25m grid spacing (400 quads / 800 tris per chunk — mobile fast!)

func build(cx: int, cz: int, terrain_mat: ShaderMaterial) -> void:
	chunk_coord = Vector2i(cx, cz)
	origin_x = -WorldMath.WORLD_HALF + float(cx) * WorldMath.CHUNK_SIZE
	origin_z = -WorldMath.WORLD_HALF + float(cz) * WorldMath.CHUNK_SIZE
	name = "Chunk_%d_%d" % [cx, cz]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step := WorldMath.CHUNK_SIZE / float(SUBDIVS)
	var verts: Array[Vector3] = []
	var cols: Array[Color] = []
	var uvs: Array[Vector2] = []

	for iz in range(SUBDIVS + 1):
		var wz := origin_z + float(iz) * step
		for ix in range(SUBDIVS + 1):
			var wx := origin_x + float(ix) * step
			var wy := WorldMath.get_terrain_height(wx, wz)
			verts.append(Vector3(wx, wy, wz))
			cols.append(WorldMath.get_biome_weights(wx, wz))
			uvs.append(Vector2(wx * 0.045, wz * 0.045))

	var stride := SUBDIVS + 1
	var faces := PackedVector3Array()
	for iz in range(SUBDIVS):
		for ix in range(SUBDIVS):
			var i0 := iz * stride + ix
			var i1 := i0 + 1
			var i2 := i0 + stride
			var i3 := i2 + 1

			# Triangle 1 (CCW upward normal)
			st.set_color(cols[i0]); st.set_uv(uvs[i0]); st.add_vertex(verts[i0])
			st.set_color(cols[i1]); st.set_uv(uvs[i1]); st.add_vertex(verts[i1])
			st.set_color(cols[i2]); st.set_uv(uvs[i2]); st.add_vertex(verts[i2])
			faces.append(verts[i0]); faces.append(verts[i1]); faces.append(verts[i2])

			# Triangle 2
			st.set_color(cols[i1]); st.set_uv(uvs[i1]); st.add_vertex(verts[i1])
			st.set_color(cols[i3]); st.set_uv(uvs[i3]); st.add_vertex(verts[i3])
			st.set_color(cols[i2]); st.set_uv(uvs[i2]); st.add_vertex(verts[i2])
			faces.append(verts[i1]); faces.append(verts[i3]); faces.append(verts[i2])

	st.generate_normals()
	var arr_mesh := st.commit()

	mesh_inst = MeshInstance3D.new()
	mesh_inst.mesh = arr_mesh
	mesh_inst.material_override = terrain_mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_inst)

	body = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	col.shape = shape
	body.add_child(col)
	add_child(body)

	props_root = Node3D.new()
	props_root.name = "Props"
	add_child(props_root)

func populate_props() -> void:
	if props_populated:
		return
	props_populated = true
	var rng := RandomNumberGenerator.new()
	rng.seed = int(chunk_coord.x * 73856093 ^ chunk_coord.y * 19349663)

	var count := 12
	for _i in range(count):
		var wx := origin_x + rng.randf_range(25.0, WorldMath.CHUNK_SIZE - 25.0)
		var wz := origin_z + rng.randf_range(25.0, WorldMath.CHUNK_SIZE - 25.0)
		var wy := WorldMath.get_terrain_height(wx, wz)
		if wy < WorldMath.SEA_LEVEL + 1.2:
			continue
		if _is_near_road_or_pad(wx, wz):
			continue
		var biome := WorldMath.get_biome(wx, wz)
		var rel_path := ""
		var target_h := 8.0
		var col_r := 0.7
		match biome:
			WorldMath.Biome.CITY:
				rel_path = "models/nature/palm_coconut.glb" if rng.randf() < 0.6 else "models/nature/palm_date.glb"
				target_h = rng.randf_range(9.0, 14.0)
				col_r = 0.55
			WorldMath.Biome.DESERT:
				var r := rng.randf()
				if r < 0.5:
					rel_path = "models/nature/cactus_saguaro.glb"
					target_h = rng.randf_range(4.5, 7.5)
					col_r = 0.5
				elif r < 0.82:
					rel_path = "models/nature/desert_spire.glb"
					target_h = rng.randf_range(12.0, 24.0)
					col_r = 4.2
				else:
					rel_path = "models/nature/rock_boulder.glb"
					target_h = rng.randf_range(3.5, 7.0)
					col_r = 2.0
			WorldMath.Biome.SNOW:
				rel_path = "models/nature/oak_snow.glb" if rng.randf() < 0.55 else "models/nature/pine_tall.glb"
				target_h = rng.randf_range(9.0, 15.0)
				col_r = 0.75
			WorldMath.Biome.MOUNTAIN:
				if rng.randf() < 0.55:
					rel_path = "models/nature/pine_tall.glb"
					target_h = rng.randf_range(9.0, 14.0)
					col_r = 0.65
				else:
					rel_path = "models/nature/rock_boulder.glb"
					target_h = rng.randf_range(4.0, 9.5)
					col_r = 2.5

		var prop := AssetDB.instantiate_model_fit_height(rel_path, target_h, true)
		prop.position = Vector3(wx, wy - 0.15, wz)
		prop.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		props_root.add_child(prop)

		# Solid collision cylinder so player/cars never drive straight through trees or rocks
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.position = Vector3(wx, wy + target_h * 0.35, wz)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = col_r
		cyl.height = target_h * 0.7
		cs.shape = cyl
		sb.add_child(cs)
		props_root.add_child(sb)

func _is_near_road_or_pad(wx: float, wz: float) -> bool:
	var p := Vector2(wx, wz)
	# Keep clear of downtown, airport runway, military base, ice lake
	if absf(wx - 180.0) < 420.0 and absf(wz - 420.0) < 380.0:
		return true
	if absf(wx + 880.0) < 180.0 and absf(wz - 920.0) < 160.0:
		return true
	if absf(wx + 620.0) < 470.0 and absf(wz - 1280.0) < 110.0:
		return true
	if absf(wx - WorldMath.MIL_BASE_CENTER.x) < WorldMath.MIL_BASE_HALF.x + 28.0 and absf(wz - WorldMath.MIL_BASE_CENTER.y) < WorldMath.MIL_BASE_HALF.y + 28.0:
		return true
	if p.distance_to(WorldMath.LANDMARKS["ice_lake"]) < 190.0:
		return true
	for seg in WorldMath.ROAD_SEGMENTS:
		if WorldMath.dist_to_segment(p, seg["a"], seg["b"]) < seg["w"] + 10.0:
			return true
	return false

func set_active_lod(near: bool, visible_dist: bool) -> void:
	visible = visible_dist
	if props_root:
		props_root.visible = near
	if body:
		body.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
	is_detailed = near
