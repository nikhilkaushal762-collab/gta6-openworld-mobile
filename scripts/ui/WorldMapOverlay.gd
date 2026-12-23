extends Control
class_name WorldMapOverlay
## Interactive full 4km x 4km multi-biome World Map overlay with landmark icons,
## road/rail/metro networks, moving train markers, tap-to-set GPS waypoint, and Metro Fast-Transit!

signal closed
signal fast_transit_selected(pos2: Vector2, label: String)

var world_ref: WorldManager
var player_pos_getter: Callable
var map_canvas: Control

func setup(world: WorldManager, pos_getter: Callable) -> void:
	world_ref = world
	player_pos_getter = pos_getter
	anchors_preset = Control.PRESET_FULL_RECT
	visible = false

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.09, 0.94)
	bg.anchors_preset = Control.PRESET_FULL_RECT
	add_child(bg)

	var header := Label.new()
	header.text = "VICE APEX — 4km × 4km WORLD MAP (Tap anywhere for GPS)"
	header.position = Vector2(24, 14)
	header.add_theme_font_size_override("font_size", 22)
	header.add_theme_color_override("font_color", Color(1.0, 0.35, 0.85))
	add_child(header)

	var close_btn := Button.new()
	close_btn.text = "✕ CLOSE"
	close_btn.position = Vector2(1110, 12)
	close_btn.custom_minimum_size = Vector2(140, 44)
	close_btn.pressed.connect(func(): visible = false; closed.emit())
	add_child(close_btn)

	# Interactive map drawing canvas (square centered)
	map_canvas = Control.new()
	map_canvas.position = Vector2(30, 66)
	map_canvas.size = Vector2(610, 610)
	map_canvas.draw.connect(_draw_map)
	map_canvas.gui_input.connect(_on_map_tap)
	add_child(map_canvas)

	# Legend & Metro Fast-Transit Panel on right
	var panel := VBoxContainer.new()
	panel.position = Vector2(675, 76)
	panel.custom_minimum_size = Vector2(560, 580)
	panel.add_theme_constant_override("separation", 8)
	add_child(panel)

	var leg_title := Label.new()
	leg_title.text = "METRO & LANDMARK FAST TRANSIT"
	leg_title.add_theme_font_size_override("font_size", 18)
	leg_title.add_theme_color_override("font_color", Color(0.2, 0.9, 1.0))
	panel.add_child(leg_title)

	var jump_targets := [
		["Downtown Plaza", "डाउनटाउन प्लाज़ा", WorldMath.LANDMARKS["downtown_plaza"]],
		["Car Dealership / Showroom", "कार शोरूम", WorldMath.LANDMARKS["car_dealership"]],
		["Car Garage / Mods", "गैराज / रिपेयर", WorldMath.LANDMARKS["car_garage"]],
		["Food Hub", "फूड हब", WorldMath.LANDMARKS["food_hub"]],
		["Gun Shop", "गन शॉप", WorldMath.LANDMARKS["gun_shop"]],
		["Airport Runway (Fly!)", "एयरपोर्ट रनवे", Vector2(-620, 1255)],
		["Military Base (5★ Tanks/Jets)", "मिलिट्री बेस (5★)", Vector2(-1180, -1100)],
		["Desert Outpost", "रेगिस्तानी आउटपोस्ट", WorldMath.LANDMARKS["desert_outpost"]],
		["Snow Station & Ice Lake", "बर्फीला स्टेशन", WorldMath.LANDMARKS["snow_station"]],
		["Mountain Summit", "पर्वत शिखर", WorldMath.LANDMARKS["mountain_summit"]],
	]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	panel.add_child(grid)
	for jt in jump_targets:
		var b := Button.new()
		b.text = GameState.tr_pair(jt[0], jt[1])
		b.custom_minimum_size = Vector2(265, 44)
		var pos2: Vector2 = jt[2]
		var lbl: String = jt[0]
		b.pressed.connect(func():
			visible = false
			fast_transit_selected.emit(pos2, lbl)
		)
		grid.add_child(b)

	var hint := Label.new()
	hint.text = "● Pink=Showroom  ● Green=Garage  ● Orange=Food  ● Yellow=Guns\n● Blue=Police  ● Red=Fire/Military  ● Cyan=Airport/Metro  ● White=Hospital"
	hint.add_theme_color_override("font_color", Color(0.8, 0.85, 0.92))
	panel.add_child(hint)

func open_map() -> void:
	visible = true
	map_canvas.queue_redraw()

func _world_to_map(wx: float, wz: float) -> Vector2:
	var s := map_canvas.size.x
	var u := (wx + WorldMath.WORLD_HALF) / WorldMath.WORLD_SIZE
	var v := (wz + WorldMath.WORLD_HALF) / WorldMath.WORLD_SIZE
	return Vector2(clampf(u, 0.0, 1.0) * s, clampf(v, 0.0, 1.0) * s)

func _on_map_tap(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		var mb := ev as InputEventMouseButton
		var s: float = map_canvas.size.x
		var wx: float = (mb.position.x / s) * WorldMath.WORLD_SIZE - WorldMath.WORLD_HALF
		var wz: float = (mb.position.y / s) * WorldMath.WORLD_SIZE - WorldMath.WORLD_HALF
		GameState.set_gps(Vector2(wx, wz))
		GameState.notify(GameState.tr_pair("GPS Waypoint Set!", "जीपीएस लोकेशन सेट!"))
		map_canvas.queue_redraw()

func _draw_map() -> void:
	var s := map_canvas.size.x
	# 1. Biome background grid (32x32 crisp sampling)
	var cells := 32
	var cs := s / float(cells)
	for iz in range(cells):
		for ix in range(cells):
			var wx := -WorldMath.WORLD_HALF + (float(ix) + 0.5) / float(cells) * WorldMath.WORLD_SIZE
			var wz := -WorldMath.WORLD_HALF + (float(iz) + 0.5) / float(cells) * WorldMath.WORLD_SIZE
			var h := WorldMath.get_terrain_height(wx, wz)
			var col := Color(0.08, 0.25, 0.44) # ocean
			if h >= WorldMath.SEA_LEVEL:
				match WorldMath.get_biome(wx, wz):
					WorldMath.Biome.CITY: col = Color(0.24, 0.38, 0.28)
					WorldMath.Biome.DESERT: col = Color(0.76, 0.58, 0.34)
					WorldMath.Biome.SNOW: col = Color(0.78, 0.86, 0.94)
					WorldMath.Biome.MOUNTAIN: col = Color(0.42, 0.38, 0.35)
			map_canvas.draw_rect(Rect2(ix * cs, iz * cs, cs + 1, cs + 1), col)

	# 2. Roads & Bridge
	for seg in WorldMath.ROAD_SEGMENTS:
		var a := _world_to_map(seg["a"].x, seg["a"].y)
		var b := _world_to_map(seg["b"].x, seg["b"].y)
		var c := Color(0.18, 0.19, 0.22) if seg["type"] != "bridge" else Color(0.95, 0.72, 0.22)
		map_canvas.draw_line(a, b, c, 3.0)

	# 3. Inter-City Train & Metro loops
	_draw_loop(WorldMath.TRAIN_LOOP, Color(0.88, 0.88, 0.92), 2.0)
	_draw_loop(WorldMath.METRO_LOOP, Color(0.1, 0.92, 1.0), 2.2)

	# 4. Interactive Landmarks
	if world_ref:
		for z in world_ref.interactive_zones:
			var pt := _world_to_map(z["pos"].x, z["pos"].y)
			map_canvas.draw_circle(pt, 7.0, z["color"])
			map_canvas.draw_arc(pt, 8.5, 0, TAU, 16, Color.WHITE, 1.5)

	# 5. Moving Train / Metro Blips
	if world_ref and world_ref.transit:
		var tp := _world_to_map(world_ref.transit.intercity_pos.x, world_ref.transit.intercity_pos.z)
		map_canvas.draw_rect(Rect2(tp - Vector2(4, 4), Vector2(8, 8)), Color.WHITE)
		var mp := _world_to_map(world_ref.transit.metro_pos.x, world_ref.transit.metro_pos.z)
		map_canvas.draw_rect(Rect2(mp - Vector2(4, 4), Vector2(8, 8)), Color(0.1, 1.0, 1.0))

	# 6. GPS Waypoint & Player Arrow
	if player_pos_getter.is_valid():
		var pp: Vector3 = player_pos_getter.call()
		var pm := _world_to_map(pp.x, pp.z)
		if GameState.gps_active:
			var gm := _world_to_map(GameState.gps_waypoint.x, GameState.gps_waypoint.y)
			map_canvas.draw_line(pm, gm, Color(1.0, 0.25, 0.78), 2.5)
			map_canvas.draw_circle(gm, 8.0, Color(1.0, 0.25, 0.78))
		map_canvas.draw_circle(pm, 6.5, Color(0.2, 1.0, 0.4))
		map_canvas.draw_arc(pm, 8.5, 0, TAU, 16, Color.BLACK, 2.0)

	map_canvas.draw_rect(Rect2(0, 0, s, s), Color(1.0, 0.35, 0.85), false, 3.0)

func _draw_loop(loop: Array[Vector2], col: Color, w: float) -> void:
	for i in range(loop.size()):
		var a := _world_to_map(loop[i].x, loop[i].y)
		var b := _world_to_map(loop[(i + 1) % loop.size()].x, loop[(i + 1) % loop.size()].y)
		map_canvas.draw_line(a, b, col, w)
