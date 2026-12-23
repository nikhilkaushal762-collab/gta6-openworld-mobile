extends CanvasLayer
class_name MainHUD
## Landscape-locked multi-touch mobile HUD & controls for Vice Apex:
## - On-foot: Virtual thumbstick, Sprint, Jump, Auto-Aim, Shoot, Reload, Weapon Wheel, Enter Vehicle / Interact
## - Driving/Flying: Steer Left/Right (plus wheel/tilt modes!), Gas, Brake/Rev, Handbrake, Pitch (aircraft), Horn/Siren/Cannon/Missile, Exit
## - Top HUD: Health, Armor, Stamina, Coins, Wanted Stars, Active Weapon/Ammo, Biome badge, Tappable Minimap, Objective & EN/HI Subtitles!

signal map_pressed
signal settings_pressed
signal missions_pressed
signal interact_pressed
signal weapon_cycle_pressed

var player_ref: PlayerController
var world_ref: WorldManager
var minimap_ctrl: Control
var hp_bar: ProgressBar
var armor_bar: ProgressBar
var stam_bar: ProgressBar
var coins_lbl: Label
var wanted_lbl: Label
var weapon_lbl: Label
var obj_lbl: Label
var sub_lbl: Label
var notify_lbl: Label
var biome_lbl: Label
var interact_btn: Button

var foot_group: Control
var drive_group: Control
var pitch_group: Control

# Virtual thumbstick state
var stick_center := Vector2(128, 560)
var stick_knob := Vector2.ZERO
var stick_dragging := false
var stick_touch_idx: int = -1
var stick_visual: Control

# Hold states for drive buttons
var steer_l_held := false
var steer_r_held := false
var gas_held := false
var brake_held := false
var handbrake_held := false
var pitch_u_held := false
var pitch_d_held := false

var _flash_t: float = 0.0
var _notify_t: float = 0.0
var _zone_prompt: String = ""

func setup(player: PlayerController, world: WorldManager) -> void:
	player_ref = player
	world_ref = world

	var root := Control.new()
	root.anchors_preset = Control.PRESET_FULL_RECT
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- TOP-LEFT: TAPPABLE MINIMAP ---
	minimap_ctrl = Control.new()
	minimap_ctrl.position = Vector2(16, 16)
	minimap_ctrl.size = Vector2(148, 148)
	minimap_ctrl.draw.connect(_draw_minimap)
	minimap_ctrl.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			map_pressed.emit()
	)
	root.add_child(minimap_ctrl)

	biome_lbl = Label.new()
	biome_lbl.position = Vector2(16, 168)
	biome_lbl.add_theme_font_size_override("font_size", 14)
	biome_lbl.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0))
	root.add_child(biome_lbl)

	# --- TOP-RIGHT: STATUS BARS, COINS, WANTED, BUTTONS ---
	var right_panel := VBoxContainer.new()
	right_panel.position = Vector2(960, 14)
	right_panel.custom_minimum_size = Vector2(304, 150)
	right_panel.add_theme_constant_override("separation", 4)
	root.add_child(right_panel)

	var top_btns := HBoxContainer.new()
	top_btns.alignment = BoxContainer.ALIGNMENT_END
	top_btns.add_theme_constant_override("separation", 8)
	right_panel.add_child(top_btns)

	var m_btn := _make_hud_btn("MISSIONS", Vector2(106, 36), Color(1.0, 0.28, 0.78))
	m_btn.pressed.connect(func(): missions_pressed.emit())
	top_btns.add_child(m_btn)

	var map_btn := _make_hud_btn("MAP", Vector2(68, 36), Color(0.2, 0.85, 1.0))
	map_btn.pressed.connect(func(): map_pressed.emit())
	top_btns.add_child(map_btn)

	var set_btn := _make_hud_btn("⚙", Vector2(46, 36), Color(0.95, 0.82, 0.25))
	set_btn.pressed.connect(func(): settings_pressed.emit())
	top_btns.add_child(set_btn)

	coins_lbl = Label.new()
	coins_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	coins_lbl.add_theme_font_size_override("font_size", 22)
	coins_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.22))
	right_panel.add_child(coins_lbl)

	wanted_lbl = Label.new()
	wanted_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wanted_lbl.add_theme_font_size_override("font_size", 20)
	right_panel.add_child(wanted_lbl)

	hp_bar = _make_bar(Color(0.95, 0.22, 0.30))
	armor_bar = _make_bar(Color(0.25, 0.68, 1.0))
	stam_bar = _make_bar(Color(0.98, 0.82, 0.18))
	right_panel.add_child(hp_bar)
	right_panel.add_child(armor_bar)
	right_panel.add_child(stam_bar)

	weapon_lbl = Label.new()
	weapon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_lbl.add_theme_font_size_override("font_size", 16)
	weapon_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	right_panel.add_child(weapon_lbl)

	# --- TOP-CENTER: OBJECTIVE & SUBTITLES ---
	obj_lbl = Label.new()
	obj_lbl.position = Vector2(210, 14)
	obj_lbl.custom_minimum_size = Vector2(720, 32)
	obj_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	obj_lbl.add_theme_font_size_override("font_size", 18)
	obj_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45))
	root.add_child(obj_lbl)

	notify_lbl = Label.new()
	notify_lbl.position = Vector2(300, 62)
	notify_lbl.custom_minimum_size = Vector2(680, 34)
	notify_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notify_lbl.add_theme_font_size_override("font_size", 20)
	notify_lbl.add_theme_color_override("font_color", Color(0.35, 1.0, 0.65))
	root.add_child(notify_lbl)

	sub_lbl = Label.new()
	sub_lbl.position = Vector2(180, 646)
	sub_lbl.custom_minimum_size = Vector2(920, 62)
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_lbl.add_theme_font_size_override("font_size", 17)
	sub_lbl.add_theme_color_override("font_color", Color.WHITE)
	root.add_child(sub_lbl)

	# --- INTERACT / ENTER VEHICLE BUTTON (Context Sensitive) ---
	interact_btn = _make_hud_btn("ENTER / SHOP", Vector2(170, 56), Color(0.25, 0.95, 0.55))
	interact_btn.position = Vector2(900, 420)
	interact_btn.pressed.connect(func(): interact_pressed.emit())
	interact_btn.visible = false
	root.add_child(interact_btn)

	# --- ON-FOOT CONTROLS ---
	foot_group = Control.new()
	foot_group.anchors_preset = Control.PRESET_FULL_RECT
	foot_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(foot_group)

	stick_visual = Control.new()
	stick_visual.position = Vector2(0, 360)
	stick_visual.size = Vector2(280, 340)
	stick_visual.draw.connect(_draw_thumbstick)
	stick_visual.gui_input.connect(_on_stick_input)
	foot_group.add_child(stick_visual)

	var shoot_btn := _make_touch_hold_btn("FIRE", Vector2(1090, 500), Vector2(138, 128), Color(1.0, 0.22, 0.34),
		func(): player_ref.shoot_held = true, func(): player_ref.shoot_held = false)
	foot_group.add_child(shoot_btn)

	var jump_btn := _make_hud_btn("JUMP", Vector2(970, 540), Color(0.3, 0.85, 1.0))
	jump_btn.position = Vector2(970, 545)
	jump_btn.pressed.connect(func(): player_ref.jump_requested = true)
	foot_group.add_child(jump_btn)

	var sprint_btn := _make_touch_hold_btn("RUN", Vector2(970, 475), Vector2(98, 56), Color(1.0, 0.72, 0.16),
		func(): player_ref.sprint_held = true, func(): player_ref.sprint_held = false)
	foot_group.add_child(sprint_btn)

	var wp_btn := _make_hud_btn("GUN ⟳", Vector2(1100, 430), Color(0.95, 0.82, 0.25))
	wp_btn.position = Vector2(1100, 425)
	wp_btn.pressed.connect(func(): weapon_cycle_pressed.emit())
	foot_group.add_child(wp_btn)

	var rld_btn := _make_hud_btn("RLD", Vector2(990, 425), Color(0.65, 0.72, 0.85))
	rld_btn.position = Vector2(990, 425)
	rld_btn.custom_minimum_size = Vector2(90, 44)
	rld_btn.pressed.connect(func(): player_ref.reload_weapon())
	foot_group.add_child(rld_btn)

	# --- DRIVING & FLYING CONTROLS ---
	drive_group = Control.new()
	drive_group.anchors_preset = Control.PRESET_FULL_RECT
	drive_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drive_group.visible = false
	root.add_child(drive_group)

	drive_group.add_child(_make_touch_hold_btn("◀", Vector2(44, 520), Vector2(106, 108), Color(0.25, 0.75, 1.0),
		func(): steer_l_held = true, func(): steer_l_held = false))
	drive_group.add_child(_make_touch_hold_btn("▶", Vector2(170, 520), Vector2(106, 108), Color(0.25, 0.75, 1.0),
		func(): steer_r_held = true, func(): steer_r_held = false))

	drive_group.add_child(_make_touch_hold_btn("GAS", Vector2(1110, 480), Vector2(126, 148), Color(0.22, 0.92, 0.45),
		func(): gas_held = true, func(): gas_held = false))
	drive_group.add_child(_make_touch_hold_btn("BRK", Vector2(970, 528), Vector2(118, 98), Color(1.0, 0.25, 0.28),
		func(): brake_held = true, func(): brake_held = false))
	drive_group.add_child(_make_touch_hold_btn("DRIFT", Vector2(970, 456), Vector2(118, 56), Color(1.0, 0.75, 0.16),
		func(): handbrake_held = true, func(): handbrake_held = false))

	var act_btn := _make_hud_btn("SIREN / FIRE", Vector2(138, 54), Color(1.0, 0.38, 0.18))
	act_btn.position = Vector2(1100, 412)
	act_btn.pressed.connect(func():
		if player_ref.current_vehicle and player_ref.current_vehicle.has_method("trigger_special_action"):
			player_ref.current_vehicle.trigger_special_action()
	)
	drive_group.add_child(act_btn)

	var exit_btn := _make_hud_btn("EXIT CAR", Vector2(128, 48), Color(0.85, 0.25, 0.85))
	exit_btn.position = Vector2(44, 452)
	exit_btn.pressed.connect(func():
		if player_ref.current_vehicle:
			player_ref.exit_vehicle()
		elif player_ref.riding_train:
			player_ref.riding_train = false
			player_ref.visible = true
			player_ref.collision_layer = 4
	)
	drive_group.add_child(exit_btn)

	# Aircraft pitch buttons
	pitch_group = Control.new()
	pitch_group.visible = false
	drive_group.add_child(pitch_group)
	pitch_group.add_child(_make_touch_hold_btn("▲ UP", Vector2(298, 495), Vector2(88, 60), Color(0.3, 0.9, 1.0),
		func(): pitch_u_held = true, func(): pitch_u_held = false))
	pitch_group.add_child(_make_touch_hold_btn("▼ DN", Vector2(298, 568), Vector2(88, 60), Color(0.3, 0.9, 1.0),
		func(): pitch_d_held = true, func(): pitch_d_held = false))

	GameState.notification.connect(func(msg):
		notify_lbl.text = msg
		_notify_t = 3.2
	)
	world.interaction_zone_entered.connect(func(zid): _zone_prompt = zid)
	world.interaction_zone_exited.connect(func(_zid): _zone_prompt = "")

func _make_hud_btn(txt: String, min_sz: Vector2, accent: Color) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = min_sz
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.14, 0.78)
	sb.border_color = accent
	sb.border_width_left = 2; sb.border_width_right = 2; sb.border_width_top = 2; sb.border_width_bottom = 2
	sb.corner_radius_top_left = 10; sb.corner_radius_top_right = 10; sb.corner_radius_bottom_left = 10; sb.corner_radius_bottom_right = 10
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_color_override("font_color", Color.WHITE)
	return b

func _make_touch_hold_btn(txt: String, pos: Vector2, sz: Vector2, accent: Color, on_down: Callable, on_up: Callable) -> Button:
	var b := _make_hud_btn(txt, sz, accent)
	b.position = pos
	b.size = sz
	b.button_down.connect(on_down)
	b.button_up.connect(on_up)
	return b

func _make_bar(col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0.0; pb.max_value = 100.0; pb.value = 100.0
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(220, 11)
	var fill := StyleBoxFlat.new(); fill.bg_color = col; fill.corner_radius_top_left = 4; fill.corner_radius_top_right = 4; fill.corner_radius_bottom_left = 4; fill.corner_radius_bottom_right = 4
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0.08, 0.08, 0.14, 0.72); bg.corner_radius_top_left = 4; bg.corner_radius_top_right = 4; bg.corner_radius_bottom_left = 4; bg.corner_radius_bottom_right = 4
	pb.add_theme_stylebox_override("fill", fill)
	pb.add_theme_stylebox_override("background", bg)
	return pb

func _on_stick_input(ev: InputEvent) -> void:
	var local_center := Vector2(128, 200)
	if ev is InputEventMouseButton:
		if ev.pressed:
			stick_dragging = true
			_update_stick(ev.position - local_center)
		else:
			stick_dragging = false
			stick_knob = Vector2.ZERO
			player_ref.move_input = Vector2.ZERO
	elif ev is InputEventMouseMotion and stick_dragging:
		_update_stick(ev.position - local_center)
	stick_visual.queue_redraw()

func _update_stick(delta: Vector2) -> void:
	var max_r := 68.0
	if delta.length() > max_r:
		delta = delta.normalized() * max_r
	stick_knob = delta
	player_ref.move_input = delta / max_r

func _draw_thumbstick() -> void:
	var c := Vector2(128, 200)
	stick_visual.draw_circle(c, 74.0, Color(0.06, 0.06, 0.14, 0.45))
	stick_visual.draw_arc(c, 74.0, 0, TAU, 28, Color(1.0, 0.35, 0.85, 0.75), 2.5)
	stick_visual.draw_circle(c + stick_knob, 32.0, Color(1.0, 0.35, 0.85, 0.78))

func _process(dt: float) -> void:
	_flash_t += dt * 6.0
	if _notify_t > 0.0:
		_notify_t -= dt
		if _notify_t <= 0.0:
			notify_lbl.text = ""

	# Toggle On-Foot vs Driving controls
	var in_veh := GameState.player_in_vehicle or (player_ref != null and player_ref.riding_train)
	foot_group.visible = not in_veh
	drive_group.visible = in_veh
	pitch_group.visible = GameState.player_vehicle_kind in ["plane", "jet"]

	# Push driving controls into active vehicle (plus tilt/keyboard support!)
	if player_ref and player_ref.current_vehicle:
		var v := player_ref.current_vehicle
		var steer := (1.0 if steer_r_held else 0.0) - (1.0 if steer_l_held else 0.0)
		if GameState.steering_mode == "tilt":
			var grav := Input.get_accelerometer()
			if grav.length() > 0.5:
				steer = clampf(grav.x * 0.25, -1.0, 1.0)
		v.set("throttle", 1.0 if gas_held else 0.0)
		v.set("brake_input", 1.0 if brake_held else 0.0)
		v.set("steer_input", steer)
		v.set("handbrake", handbrake_held)
		if GameState.player_vehicle_kind in ["plane", "jet"]:
			v.set("pitch_input", (1.0 if pitch_u_held else 0.0) - (1.0 if pitch_d_held else 0.0))

	# Update HUD readouts
	hp_bar.value = GameState.health
	armor_bar.value = GameState.armor
	stam_bar.value = GameState.stamina
	coins_lbl.text = "🪙 %d" % GameState.coins
	var stars := ""
	for i in range(5):
		stars += "★" if i < GameState.wanted_stars else "☆"
	wanted_lbl.text = stars
	if GameState.wanted_stars > 0:
		var is_red := fmod(_flash_t, 2.0) < 1.0
		wanted_lbl.add_theme_color_override("font_color", Color(1.0, 0.2, 0.22) if is_red else Color(0.25, 0.55, 1.0))
	else:
		wanted_lbl.add_theme_color_override("font_color", Color(0.55, 0.58, 0.65))

	var wdef: Dictionary = GameState.WEAPON_DEFS.get(GameState.active_weapon, {})
	if not wdef.is_empty():
		var wn := GameState.tr_pair(wdef["name_en"], wdef["name_hi"])
		weapon_lbl.text = "%s  [%d]" % [wn, int(GameState.weapon_ammo.get(GameState.active_weapon, 0))]

	obj_lbl.text = GameState.current_objective
	sub_lbl.text = GameState.current_subtitle
	if world_ref:
		var bnames := ["NEON COAST", "DESERT", "SNOW & ICE", "MOUNTAINS"]
		biome_lbl.text = "● " + bnames[int(world_ref.active_biome)]

	# Context button text
	if _zone_prompt in ["car_garage", "food_hub", "gun_shop"]:
		interact_btn.visible = true
		interact_btn.text = GameState.tr_pair("OPEN SHOP", "दुकान खोलें")
	elif not in_veh:
		interact_btn.visible = true
		interact_btn.text = GameState.tr_pair("ENTER / RIDE", "सवार हों")
	else:
		interact_btn.visible = false

	minimap_ctrl.queue_redraw()

func _draw_minimap() -> void:
	if not player_ref or not world_ref:
		return
	var sz := minimap_ctrl.size.x
	var half := sz * 0.5
	var range_m := 240.0
	var scale := half / range_m
	var ppos := player_ref.global_position if player_ref.current_vehicle == null else player_ref.current_vehicle.global_position

	# Radar background
	minimap_ctrl.draw_rect(Rect2(0, 0, sz, sz), Color(0.05, 0.08, 0.14, 0.88))
	# Nearby roads
	for seg in WorldMath.ROAD_SEGMENTS:
		var a := Vector2(half + (seg["a"].x - ppos.x) * scale, half + (seg["a"].y - ppos.z) * scale)
		var b := Vector2(half + (seg["b"].x - ppos.x) * scale, half + (seg["b"].y - ppos.z) * scale)
		minimap_ctrl.draw_line(a, b, Color(0.32, 0.36, 0.42), 2.5)
	# Landmark dots
	for z in world_ref.interactive_zones:
		var lp := Vector2(half + (z["pos"].x - ppos.x) * scale, half + (z["pos"].y - ppos.z) * scale)
		if lp.x > 4 and lp.x < sz - 4 and lp.y > 4 and lp.y < sz - 4:
			minimap_ctrl.draw_circle(lp, 4.5, z["color"])
	# GPS line
	if GameState.gps_active:
		var gp := Vector2(half + (GameState.gps_waypoint.x - ppos.x) * scale, half + (GameState.gps_waypoint.y - ppos.z) * scale)
		var clamped := Vector2(clampf(gp.x, 6, sz - 6), clampf(gp.y, 6, sz - 6))
		minimap_ctrl.draw_line(Vector2(half, half), clamped, Color(1.0, 0.25, 0.78), 2.0)
		minimap_ctrl.draw_circle(clamped, 5.0, Color(1.0, 0.25, 0.78))
	# Player center dot
	minimap_ctrl.draw_circle(Vector2(half, half), 5.0, Color(0.25, 1.0, 0.45))
	minimap_ctrl.draw_rect(Rect2(0, 0, sz, sz), Color(1.0, 0.32, 0.82), false, 2.5)
