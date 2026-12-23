extends Control
class_name ShopModals
## Stylized overlays for Car Garage (repair/paint/mods), Food Hub, Gun Shop,
## Settings (Medium/High/Ultra Graphics, English/Hindi Voiceover switch, Steering mode), and 18-Mission Selector!

signal mission_selected(mid: int)
signal repair_vehicle_requested
signal closed

var title_lbl: Label
var content_box: VBoxContainer
var current_mode: String = ""

func _ready() -> void:
	anchors_preset = Control.PRESET_FULL_RECT
	visible = false

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.08, 0.88)
	dim.anchors_preset = Control.PRESET_FULL_RECT
	add_child(dim)

	var card := PanelContainer.new()
	card.position = Vector2(210, 56)
	card.custom_minimum_size = Vector2(860, 608)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.16, 0.96)
	sb.border_color = Color(1.0, 0.28, 0.78)
	sb.border_width_left = 3; sb.border_width_right = 3; sb.border_width_top = 3; sb.border_width_bottom = 3
	sb.corner_radius_top_left = 16; sb.corner_radius_top_right = 16; sb.corner_radius_bottom_left = 16; sb.corner_radius_bottom_right = 16
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	card.add_child(outer)

	var top := HBoxContainer.new()
	outer.add_child(top)
	title_lbl = Label.new()
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 26)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.28))
	top.add_child(title_lbl)

	var close_btn := Button.new()
	close_btn.text = "✕ CLOSE"
	close_btn.custom_minimum_size = Vector2(120, 44)
	close_btn.pressed.connect(func(): visible = false; closed.emit())
	top.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(820, 510)
	outer.add_child(scroll)

	content_box = VBoxContainer.new()
	content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_box.add_theme_constant_override("separation", 10)
	scroll.add_child(content_box)

func open_shop(mode: String, mission_mgr: MissionManager = null) -> void:
	current_mode = mode
	visible = true
	for c in content_box.get_children():
		c.queue_free()

	match mode:
		"food_hub":
			title_lbl.text = GameState.tr_pair("🍔 FOOD HUB — Restore Health", "🍔 फूड हब — स्वास्थ्य बढ़ाएं")
			_add_buy_row("Street Taco (+35 HP)", "स्ट्रीट टैको (+35 HP)", 50, func(): GameState.heal(35.0))
			_add_buy_row("Vice Smash Burger (+70 HP)", "वाइस बर्गर (+70 HP)", 100, func(): GameState.heal(70.0))
			_add_buy_row("Deluxe Thali Feast (Full HP + Stamina)", "डीलक्स थाली (फुल HP + स्टैमिना)", 150, func(): GameState.heal(100.0); GameState.stamina = 100.0)
		"car_garage":
			title_lbl.text = GameState.tr_pair("🔧 GARAGE & CUSTOM MODS", "🔧 गैराज और कार मॉडिफिकेशन")
			_add_buy_row("Full Repair & Extinguish Fire", "पूरी रिपेयर और आग बुझाएं", 200, func(): repair_vehicle_requested.emit())
			_add_buy_row("Neon Magenta Paint", "नियॉन गुलाबी पेंट", 400, func(): GameState.vehicle_paint_color = Color(1.0, 0.16, 0.65); repair_vehicle_requested.emit())
			_add_buy_row("Midnight Cyan Paint", "स्यान ब्लू पेंट", 400, func(): GameState.vehicle_paint_color = Color(0.08, 0.78, 1.0); repair_vehicle_requested.emit())
			_add_buy_row("Carbon Rear Spoiler", "रियर स्पॉइलर विंग", 500, func(): GameState.vehicle_spoiler_level = 1; repair_vehicle_requested.emit())
			_add_buy_row("Twin-Turbo Engine Upgrade", "टर्बो इंजन अपग्रेड", 800, func(): GameState.vehicle_engine_level += 1; repair_vehicle_requested.emit())
			_add_buy_row("Reinforced Armor Plating", "मज़बूत आर्मर प्लेटिंग", 1000, func(): GameState.vehicle_armor_level += 1; repair_vehicle_requested.emit())
		"gun_shop":
			title_lbl.text = GameState.tr_pair("🔫 GUN SHOP — Heavy Armory", "🔫 गन शॉप — हथियार खरीदें")
			for wid in GameState.WEAPON_ORDER:
				var wdef: Dictionary = GameState.WEAPON_DEFS[wid]
				if wid == "usp" or wid == "ak47":
					_add_info_row("%s — %s" % [GameState.tr_pair(wdef["name_en"], wdef["name_hi"]), GameState.tr_pair("OWNED (FREE DEFAULT)", "मुफ्त उपलब्ध")])
				elif GameState.owned_weapons.get(wid, false):
					_add_buy_row("%s — Ammo Pack" % wdef["name_en"], "%s — गोलियां" % wdef["name_hi"], 150, func():
						GameState.weapon_ammo[wid] = GameState.weapon_ammo.get(wid, 0) + int(wdef["mag"]) * 4
						GameState.equip_weapon(wid)
					)
				else:
					_add_buy_row(wdef["name_en"], wdef["name_hi"], int(wdef["price"]), func():
						GameState.unlock_weapon(wid)
						open_shop("gun_shop")
					)
			_add_buy_row("Full Kevlar Armor (+100)", "फुल बुलेटप्रूफ जैकेट (+100)", 300, func(): GameState.add_armor(100.0))
		"settings":
			title_lbl.text = GameState.tr_pair("⚙ SETTINGS — Language & Graphics", "⚙ सेटिंग्स — भाषा और ग्राफ़िक्स")
			_add_toggle_group(GameState.tr_pair("Voiceover & Subtitle Language", "आवाज़ और सबटाइटल भाषा"), [["English", "en"], ["हिन्दी (Hindi)", "hi"]], GameState.language, func(val):
				GameState.set_language(val)
				AudioManager.play_vo("welcome", true)
				open_shop("settings")
			)
			_add_toggle_group(GameState.tr_pair("Graphics Quality", "ग्राफ़िक्स क्वालिटी"), [["Medium", "Medium"], ["High", "High"], ["Ultra", "Ultra"]], GameState.graphics_quality, func(val):
				GameState.set_graphics_quality(val)
				open_shop("settings")
			)
			_add_toggle_group(GameState.tr_pair("Vehicle Steering Mode", "स्टीयरिंग मोड"), [["Buttons", "buttons"], ["Wheel", "wheel"], ["Tilt", "tilt"]], GameState.steering_mode, func(val):
				GameState.steering_mode = val
				open_shop("settings")
			)
		"missions":
			title_lbl.text = GameState.tr_pair("★ STORY MISSIONS (18 Total)", "★ स्टोरी मिशन (कुल 18)")
			if mission_mgr:
				for mid in range(1, 19):
					var meta := mission_mgr.get_mission_meta(mid)
					var reward: int = MissionManager.MISSION_CONFIGS[mid]["reward"]
					var done := " ✓" if GameState.completed_missions.get(str(mid), false) else ""
					var b := Button.new()
					b.text = "#%02d  %s  —  🪙 %d%s" % [mid, GameState.tr_pair(meta["title_en"], meta["title_hi"]), reward, done]
					b.custom_minimum_size = Vector2(780, 46)
					b.alignment = HORIZONTAL_ALIGNMENT_LEFT
					b.pressed.connect(func():
						visible = false
						mission_selected.emit(mid)
					)
					content_box.add_child(b)

func _add_buy_row(en_lbl: String, hi_lbl: String, price: int, on_buy: Callable) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = GameState.tr_pair(en_lbl, hi_lbl)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 19)
	row.add_child(lbl)
	var btn := Button.new()
	btn.text = "🪙 %d" % price
	btn.custom_minimum_size = Vector2(150, 46)
	btn.pressed.connect(func():
		if GameState.spend_coins(price):
			AudioManager.play_sfx("coin", 0.05, 0.0)
			on_buy.call()
			GameState.notify(GameState.tr_pair("Purchased!", "खरीदारी पूरी हुई!"))
		else:
			GameState.notify(GameState.tr_pair("Not enough coins!", "पर्याप्त कॉइन नहीं हैं!"))
	)
	row.add_child(btn)
	content_box.add_child(row)

func _add_info_row(txt: String) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color(0.45, 0.96, 0.58))
	content_box.add_child(lbl)

func _add_toggle_group(header: String, opts: Array, current_val: String, on_pick: Callable) -> void:
	var lbl := Label.new()
	lbl.text = header
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.add_theme_color_override("font_color", Color(0.35, 0.9, 1.0))
	content_box.add_child(lbl)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	content_box.add_child(h)
	for pair in opts:
		var b := Button.new()
		b.text = ("● " if pair[1] == current_val else "") + pair[0]
		b.custom_minimum_size = Vector2(190, 48)
		b.pressed.connect(func(): on_pick.call(pair[1]))
		h.add_child(b)
