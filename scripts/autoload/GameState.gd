extends Node
## Global game state, player economy, weapon inventory, garage mods,
## bilingual language setting (English / Hindi), graphics quality, and wanted level.

signal state_changed
signal coins_changed(new_coins: int)
signal wanted_changed(stars: int)
signal language_changed(lang: String)
signal graphics_changed(quality: String)
signal subtitle_changed(text: String)
signal weapon_changed(weapon_id: String)
signal notification(msg: String)

var language: String = "en" # "en" or "hi"
var graphics_quality: String = "Medium" # "Medium", "High", "Ultra"
var steering_mode: String = "buttons" # "buttons", "wheel", "tilt"
var sfx_volume: float = 0.85

var coins: int = 500
var max_health: float = 100.0
var health: float = 100.0
var max_armor: float = 100.0
var armor: float = 50.0
var stamina: float = 100.0

var wanted_stars: int = 0
var wanted_decay_timer: float = 0.0
var in_military_base: bool = false

# Default free loadout: USP Pistol + AK-47!
const WEAPON_DEFS: Dictionary = {
	"usp": {"name_en": "USP Pistol", "name_hi": "यूएसपी पिस्तौल", "price": 0, "dmg": 22.0, "rate": 0.24, "range": 55.0, "mag": 15, "auto": false, "spread": 0.018, "model": "models/weapons/usp_pistol.glb", "sfx": "gun_pistol", "type": "bullet"},
	"ak47": {"name_en": "AK-47", "name_hi": "एके-47", "price": 0, "dmg": 28.0, "rate": 0.11, "range": 78.0, "mag": 30, "auto": true, "spread": 0.032, "model": "models/weapons/ak47_rifle.glb", "sfx": "gun_rifle", "type": "bullet"},
	"shotgun": {"name_en": "Shotgun", "name_hi": "शॉटगन", "price": 1500, "dmg": 18.0, "rate": 0.68, "range": 28.0, "mag": 8, "auto": false, "spread": 0.11, "pellets": 6, "model": "models/weapons/shotgun.glb", "sfx": "gun_shotgun", "type": "shotgun"},
	"smg": {"name_en": "SMG", "name_hi": "एसएमजी", "price": 1800, "dmg": 17.0, "rate": 0.075, "range": 48.0, "mag": 36, "auto": true, "spread": 0.048, "model": "models/weapons/smg.glb", "sfx": "gun_pistol", "type": "bullet"},
	"sniper": {"name_en": "Sniper Rifle", "name_hi": "स्नाइपर राइफल", "price": 2500, "dmg": 110.0, "rate": 1.05, "range": 170.0, "mag": 5, "auto": false, "spread": 0.002, "model": "models/weapons/sniper_rifle.glb", "sfx": "gun_shotgun", "type": "bullet"},
	"grenade": {"name_en": "Grenades", "name_hi": "ग्रेनेड", "price": 800, "dmg": 150.0, "rate": 0.9, "range": 38.0, "mag": 6, "auto": false, "spread": 0.0, "model": "models/weapons/grenade.glb", "sfx": "explosion", "type": "grenade"},
	"flamethrower": {"name_en": "Flamethrower", "name_hi": "फ्लेमथ्रोअर", "price": 4000, "dmg": 16.0, "rate": 0.09, "range": 16.0, "mag": 100, "auto": true, "spread": 0.08, "model": "models/weapons/flamethrower.glb", "sfx": "flame", "type": "flame"},
	"rpg": {"name_en": "RPG Launcher", "name_hi": "आरपीजी लॉन्चर", "price": 5000, "dmg": 220.0, "rate": 1.4, "range": 130.0, "mag": 4, "auto": false, "spread": 0.008, "model": "models/weapons/rpg_launcher.glb", "sfx": "explosion", "type": "rocket"},
	"minigun": {"name_en": "Minigun", "name_hi": "मिनीगन", "price": 6000, "dmg": 24.0, "rate": 0.045, "range": 85.0, "mag": 200, "auto": true, "spread": 0.045, "model": "models/weapons/minigun.glb", "sfx": "gun_rifle", "type": "bullet"},
}

const WEAPON_ORDER: Array[String] = ["usp", "ak47", "shotgun", "smg", "sniper", "grenade", "flamethrower", "rpg", "minigun"]

var owned_weapons: Dictionary = {"usp": true, "ak47": true}
var weapon_ammo: Dictionary = {"usp": 120, "ak47": 240}
var active_weapon: String = "ak47"

# Vehicle upgrades purchased at Car Garage
var vehicle_paint_color: Color = Color(0.95, 0.95, 0.98)
var vehicle_spoiler_level: int = 0
var vehicle_engine_level: int = 0
var vehicle_armor_level: int = 0

# Mission tracking
var current_mission_id: int = 0 # 0 = free roam
var completed_missions: Dictionary = {}
var gps_waypoint: Vector2 = Vector2.ZERO
var gps_active: bool = false
var current_subtitle: String = ""
var current_objective: String = ""
var player_in_vehicle: bool = false
var player_vehicle_kind: String = "" # car/tank/plane/jet/heli/train/metro
var is_game_paused: bool = false

func set_language(new_lang: String) -> void:
	if new_lang != "en" and new_lang != "hi":
		return
	language = new_lang
	language_changed.emit(language)
	state_changed.emit()

func tr_pair(en_text: String, hi_text: String) -> String:
	return hi_text if language == "hi" else en_text

func set_graphics_quality(q: String) -> void:
	graphics_quality = q
	graphics_changed.emit(q)
	state_changed.emit()

func add_coins(amount: int) -> void:
	coins = max(0, coins + amount)
	coins_changed.emit(coins)
	state_changed.emit()

func spend_coins(amount: int) -> bool:
	if coins < amount:
		return false
	coins -= amount
	coins_changed.emit(coins)
	state_changed.emit()
	return true

func set_wanted(stars: int) -> void:
	var clamped := clampi(stars, 0, 5)
	if clamped > wanted_stars:
		wanted_decay_timer = 18.0 + clamped * 5.0
	if clamped != wanted_stars:
		wanted_stars = clamped
		wanted_changed.emit(wanted_stars)

func add_wanted(delta: int) -> void:
	set_wanted(wanted_stars + delta)

func tick_wanted(dt: float) -> void:
	if in_military_base:
		set_wanted(5)
		wanted_decay_timer = 28.0
		return
	if wanted_stars > 0:
		wanted_decay_timer -= dt
		if wanted_decay_timer <= 0.0:
			wanted_stars -= 1
			wanted_decay_timer = 14.0
			wanted_changed.emit(wanted_stars)

func equip_weapon(wid: String) -> void:
	if not owned_weapons.get(wid, false):
		return
	active_weapon = wid
	weapon_changed.emit(wid)

func cycle_weapon(dir: int = 1) -> void:
	var owned: Array[String] = []
	for wid in WEAPON_ORDER:
		if owned_weapons.get(wid, false):
			owned.append(wid)
	if owned.is_empty():
		return
	var idx := owned.find(active_weapon)
	idx = posmod(idx + dir, owned.size())
	equip_weapon(owned[idx])

func unlock_weapon(wid: String) -> void:
	owned_weapons[wid] = true
	var mag: int = WEAPON_DEFS[wid]["mag"]
	weapon_ammo[wid] = weapon_ammo.get(wid, 0) + mag * 5
	equip_weapon(wid)
	state_changed.emit()

func heal(amount: float) -> void:
	health = minf(max_health, health + amount)
	state_changed.emit()

func add_armor(amount: float) -> void:
	armor = minf(max_armor, armor + amount)
	state_changed.emit()

func take_damage(dmg: float) -> bool:
	# Returns true if player died
	if armor > 0.0:
		var absorbed := minf(armor, dmg * 0.65)
		armor -= absorbed
		dmg -= absorbed
	health = maxf(0.0, health - dmg)
	state_changed.emit()
	return health <= 0.0

func set_subtitle(text: String) -> void:
	current_subtitle = text
	subtitle_changed.emit(text)

func notify(msg: String) -> void:
	notification.emit(msg)

func set_gps(pos2: Vector2) -> void:
	gps_waypoint = pos2
	gps_active = true

func clear_gps() -> void:
	gps_active = false

func get_save_dict() -> Dictionary:
	return {
		"coins": coins,
		"language": language,
		"graphics": graphics_quality,
		"steering": steering_mode,
		"owned_weapons": owned_weapons,
		"weapon_ammo": weapon_ammo,
		"completed_missions": completed_missions,
		"spoiler": vehicle_spoiler_level,
		"engine": vehicle_engine_level,
		"armor_mod": vehicle_armor_level,
	}

func save_progress() -> void:
	var f := FileAccess.open("user://vice_apex_save.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(get_save_dict()))

func load_progress() -> void:
	if not FileAccess.file_exists("user://vice_apex_save.json"):
		return
	var f := FileAccess.open("user://vice_apex_save.json", FileAccess.READ)
	if not f:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	coins = int(parsed.get("coins", coins))
	language = str(parsed.get("language", language))
	graphics_quality = str(parsed.get("graphics", graphics_quality))
	steering_mode = str(parsed.get("steering", steering_mode))
	if parsed.has("owned_weapons"):
		owned_weapons = parsed["owned_weapons"]
	if parsed.has("weapon_ammo"):
		weapon_ammo = parsed["weapon_ammo"]
	if parsed.has("completed_missions"):
		completed_missions = parsed["completed_missions"]
	vehicle_spoiler_level = int(parsed.get("spoiler", 0))
	vehicle_engine_level = int(parsed.get("engine", 0))
	vehicle_armor_level = int(parsed.get("armor_mod", 0))
