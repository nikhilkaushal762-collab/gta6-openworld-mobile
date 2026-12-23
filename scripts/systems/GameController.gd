extends Node3D
class_name GameController
## Root game controller for Vice Apex.
## Wires WorldManager, PlayerController, TrafficManager, EffectsManager, MissionManager,
## MainHUD, WorldMapOverlay, ShopModals, OutcomeOverlay, AND the STRICTLY LOCKED DRIVING CHASE CAMERA:
##   - Fixed distance (7.8m cars, 22.0m aircraft)
##   - Fixed FOV (60.0° cars, 62.0° aircraft) — ZERO dynamic zoom or speed pull-back!

var world: WorldManager
var effects: EffectsManager
var player: PlayerController
var traffic: TrafficManager
var missions: MissionManager
var camera: Camera3D

var hud: MainHUD
var map_overlay: WorldMapOverlay
var shops: ShopModals
var outcomes: OutcomeOverlay
var title_overlay: Control

var _last_mission_id: int = 1
var _game_started: bool = false

# STRICT FIXED CAMERA CONSTANTS (Never modified by velocity!)
const FOOT_CAM_DIST: float = 5.4
const FOOT_CAM_HEIGHT: float = 2.6
const FOOT_CAM_FOV: float = 64.0
const DRIVE_CAM_DIST: float = 7.8
const DRIVE_CAM_HEIGHT: float = 3.1
const DRIVE_CAM_FOV: float = 60.0
const AIR_CAM_DIST: float = 22.0
const AIR_CAM_HEIGHT: float = 7.2
const AIR_CAM_FOV: float = 62.0

var _cam_yaw: float = 0.0

var _is_loading: bool = true
var _load_status_lbl: Label
var _play_btn_ref: Button

func _ready() -> void:
	GameState.load_progress()

	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.fov = FOOT_CAM_FOV
	camera.near = 0.25
	camera.far = 2600.0
	camera.current = true
	camera.position = Vector3(180, 56, 440)
	add_child(camera)

	# Build minimal UI / Title overlay FIRST so Android renders Frame 1 immediately!
	_build_title_only()
	call_deferred("_staged_load")

func _staged_load() -> void:
	_set_load_status("Loading 4km² Multi-Biome World...")
	await get_tree().process_frame

	world = WorldManager.new()
	world.name = "WorldManager"
	add_child(world)
	await get_tree().process_frame

	_set_load_status("Initializing FX & Player...")
	await get_tree().process_frame

	effects = EffectsManager.new()
	effects.name = "EffectsManager"
	add_child(effects)

	player = PlayerController.new()
	player.name = "Player"
	add_child(player)
	var sp: Vector2 = WorldMath.LANDMARKS["spawn"]
	player.global_position = Vector3(sp.x, WorldMath.get_terrain_height(sp.x, sp.y) + 0.8, sp.y)
	player.setup(effects)
	await get_tree().process_frame

	_set_load_status("Spawning Vehicles, Aircraft & NPCs...")
	await get_tree().process_frame

	traffic = TrafficManager.new()
	traffic.name = "TrafficManager"
	add_child(traffic)
	traffic.populate_world(effects, player, world)
	await get_tree().process_frame

	_set_load_status("Loading 18 Bilingual Missions...")
	await get_tree().process_frame

	missions = MissionManager.new()
	missions.name = "MissionManager"
	add_child(missions)
	missions.setup(player, effects, world)

	_build_gameplay_ui()
	_connect_signals()

	# Force initial chunk populate around spawn
	world.update_streaming_and_sky(player.global_position, 0.016)
	_is_loading = false
	_set_load_status("Ready! Tap PLAY")
	if _play_btn_ref:
		_play_btn_ref.disabled = false
		_play_btn_ref.text = "▶ PLAY"
	_update_camera(0.016, true)

func _set_load_status(msg: String) -> void:
	if _load_status_lbl:
		_load_status_lbl.text = msg

var _modal_layer: CanvasLayer

func _build_title_only() -> void:
	_modal_layer = CanvasLayer.new()
	_modal_layer.layer = 10
	add_child(_modal_layer)

	# Stylized Title / Boot Splash overlay directly over live 3D neon world!
	title_overlay = Control.new()
	title_overlay.anchors_preset = Control.PRESET_FULL_RECT
	_modal_layer.add_child(title_overlay)

	var tint := ColorRect.new()
	tint.color = Color(0.06, 0.02, 0.14, 0.85)
	tint.anchors_preset = Control.PRESET_FULL_RECT
	title_overlay.add_child(tint)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-340, -180)
	box.custom_minimum_size = Vector2(680, 360)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	title_overlay.add_child(box)

	var logo := Label.new()
	logo.text = "VICE APEX"
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.add_theme_font_size_override("font_size", 84)
	logo.add_theme_color_override("font_color", Color(1.0, 0.30, 0.80))
	box.add_child(logo)

	var tag := Label.new()
	tag.text = "4km × 4km Open World  •  English & हिन्दी Voiceovers"
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size", 22)
	tag.add_theme_color_override("font_color", Color(0.25, 0.92, 1.0))
	box.add_child(tag)

	_load_status_lbl = Label.new()
	_load_status_lbl.text = "Starting Vice Apex..."
	_load_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_status_lbl.add_theme_font_size_override("font_size", 18)
	_load_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.3))
	box.add_child(_load_status_lbl)

	var lang_row := HBoxContainer.new()
	lang_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lang_row.add_theme_constant_override("separation", 14)
	box.add_child(lang_row)

	var btn_en := Button.new(); btn_en.text = "English"; btn_en.custom_minimum_size = Vector2(140, 44)
	btn_en.pressed.connect(func(): GameState.set_language("en"))
	lang_row.add_child(btn_en)

	var btn_hi := Button.new(); btn_hi.text = "हिन्दी (Hindi)"; btn_hi.custom_minimum_size = Vector2(160, 44)
	btn_hi.pressed.connect(func(): GameState.set_language("hi"))
	lang_row.add_child(btn_hi)

	_play_btn_ref = Button.new()
	_play_btn_ref.text = "LOADING..."
	_play_btn_ref.disabled = true
	_play_btn_ref.custom_minimum_size = Vector2(260, 62)
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(1.0, 0.2, 0.65)
	psb.corner_radius_top_left = 14; psb.corner_radius_top_right = 14; psb.corner_radius_bottom_left = 14; psb.corner_radius_bottom_right = 14
	_play_btn_ref.add_theme_stylebox_override("normal", psb)
	_play_btn_ref.add_theme_font_size_override("font_size", 28)
	_play_btn_ref.pressed.connect(_start_game)
	var center_play := CenterContainer.new()
	center_play.add_child(_play_btn_ref)
	box.add_child(center_play)

func _build_gameplay_ui() -> void:
	hud = MainHUD.new()
	add_child(hud)
	hud.setup(player, world)

	map_overlay = WorldMapOverlay.new()
	_modal_layer.add_child(map_overlay)
	map_overlay.setup(world, func():
		return player.current_vehicle.global_position if player.current_vehicle else player.global_position
	)

	shops = ShopModals.new()
	_modal_layer.add_child(shops)

	outcomes = OutcomeOverlay.new()
	_modal_layer.add_child(outcomes)

	# Keep title overlay on top until PLAY is tapped
	_modal_layer.move_child(title_overlay, _modal_layer.get_child_count() - 1)

func _start_game() -> void:
	_game_started = true
	title_overlay.visible = false
	AudioManager.play_vo("welcome", true)
	GameState.set_subtitle(GameState.tr_pair("Welcome to Vice Apex! Starting Mission 1 soon or tap MISSIONS.", "वाइस एपेक्स में स्वागत है! मिशन शुरू करें या शहर घूमें।"))
	missions.start_mission(missions.get_next_uncompleted_id())

func _connect_signals() -> void:
	hud.map_pressed.connect(func(): map_overlay.open_map())
	hud.settings_pressed.connect(func(): shops.open_shop("settings"))
	hud.missions_pressed.connect(func(): shops.open_shop("missions", missions))
	hud.weapon_cycle_pressed.connect(func(): GameState.cycle_weapon(1))
	hud.interact_pressed.connect(_on_interact)

	map_overlay.fast_transit_selected.connect(func(pos2, lbl):
		if player.current_vehicle:
			player.exit_vehicle()
		player.global_position = Vector3(pos2.x, WorldMath.get_terrain_height(pos2.x, pos2.y) + 1.2, pos2.y)
		GameState.notify(GameState.tr_pair("Arrived: %s" % lbl, "पहुँच गए: %s" % lbl))
	)

	shops.mission_selected.connect(func(mid):
		_last_mission_id = mid
		missions.start_mission(mid)
	)
	shops.repair_vehicle_requested.connect(func():
		var veh := player.current_vehicle if player.current_vehicle else traffic.get_nearest_vehicle(player.global_position, 16.0)
		if veh and veh.has_method("apply_garage_repair_and_mods"):
			veh.apply_garage_repair_and_mods()
	)

	missions.mission_started.connect(func(mid, _title): _last_mission_id = mid)
	missions.mission_passed.connect(func(_mid, title, reward, bonus): outcomes.show_respect(title, reward, bonus))
	missions.mission_failed.connect(func(_mid, title): outcomes.show_busted(title))

	player.died.connect(func(): missions.fail_active_mission())
	outcomes.retry_requested.connect(func():
		player.respawn_at_hospital()
		missions.start_mission(_last_mission_id)
	)
	outcomes.respawn_requested.connect(func(): player.respawn_at_hospital())
	outcomes.continue_requested.connect(func():
		var nxt := missions.get_next_uncompleted_id()
		if nxt <= 18:
			missions.start_mission(nxt)
	)

func _on_interact() -> void:
	if world.current_zone_id in ["car_garage", "food_hub", "gun_shop"]:
		shops.open_shop(world.current_zone_id)
		return
	if player.current_vehicle:
		player.exit_vehicle()
		return
	# Check nearest vehicle first
	var v := traffic.get_nearest_vehicle(player.global_position, 10.5)
	if v:
		player.enter_vehicle(v)
		return
	# Otherwise check moving Inter-City Train / Metro!
	var tr := world.transit.get_nearest_train_pos(player.global_position)
	if tr["dist"] < 24.0:
		player.riding_train = true
		player.riding_train_kind = tr["kind"]
		player.visible = false
		player.collision_layer = 0
		GameState.notify(GameState.tr_pair("Riding %s! Tap EXIT to dismount." % tr["kind"].capitalize(), "ट्रेन में सवार! उतरने के लिए EXIT दबाएं।"))
		return
	GameState.notify(GameState.tr_pair("No vehicle or train nearby.", "आसपास कोई गाड़ी या ट्रेन नहीं है।"))

func _process(dt: float) -> void:
	if _is_loading or not world or not player or not effects:
		return
	GameState.tick_wanted(dt)

	# Keep player riding train synced tightly
	if player.riding_train:
		var tpos := world.transit.intercity_pos if player.riding_train_kind == "train" else world.transit.metro_pos
		player.global_position = tpos + Vector3(0, 2.2, 0)

	var track_pos := player.current_vehicle.global_position if player.current_vehicle else player.global_position
	world.update_streaming_and_sky(track_pos, dt)
	effects.update_waypoint(GameState.gps_waypoint, GameState.gps_active)
	_update_camera(dt, false)

func _update_camera(dt: float, snap: bool) -> void:
	if not _game_started:
		# Scenic rotating showcase camera over Neon Vice Coastline!
		var t := Time.get_ticks_msec() * 0.00018
		var center := Vector3(180, 12, 300)
		camera.global_position = center + Vector3(cos(t) * 140.0, 52.0, sin(t) * 140.0)
		camera.look_at(center, Vector3.UP)
		camera.fov = 58.0
		return

	if player.current_vehicle != null:
		var v := player.current_vehicle
		var is_air := GameState.player_vehicle_kind in ["plane", "jet", "heli"]
		# STRICTLY FIXED CAMERA DISTANCE AND FOV — ZERO dynamic pull-back or speed-based FOV widening!
		var fixed_dist := AIR_CAM_DIST if is_air else DRIVE_CAM_DIST
		var fixed_h := AIR_CAM_HEIGHT if is_air else DRIVE_CAM_HEIGHT
		camera.fov = AIR_CAM_FOV if is_air else DRIVE_CAM_FOV

		var target_yaw := v.rotation.y
		_cam_yaw = target_yaw if snap else lerp_angle(_cam_yaw, target_yaw, minf(1.0, dt * 6.5))
		var back := Basis(Vector3.UP, _cam_yaw) * Vector3(0, 0, fixed_dist)
		var desired := v.global_position + back + Vector3(0, fixed_h, 0)
		camera.global_position = desired if snap else camera.global_position.lerp(desired, minf(1.0, dt * 11.0))
		camera.look_at(v.global_position + Vector3(0, 1.35 if not is_air else 2.2, 0), Vector3.UP)
	else:
		# Third-person on-foot camera (also fixed distance & FOV)
		camera.fov = FOOT_CAM_FOV
		_cam_yaw = player.rotation.y if snap else lerp_angle(_cam_yaw, player.rotation.y, minf(1.0, dt * 2.5))
		player.camera_yaw = _cam_yaw
		var desired := player.global_position + Basis(Vector3.UP, _cam_yaw) * Vector3(0, FOOT_CAM_HEIGHT, FOOT_CAM_DIST)
		camera.global_position = desired if snap else camera.global_position.lerp(desired, minf(1.0, dt * 9.0))
		camera.look_at(player.global_position + Vector3(0, 1.55, 0), Vector3.UP)
