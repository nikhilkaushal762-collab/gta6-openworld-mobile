extends Control
class_name OutcomeOverlay
## Bold full-screen GTA-style "RESPECT" (mission pass) and "BUSTED" (fail/death) overlays!

signal retry_requested
signal respawn_requested
signal continue_requested

var bg_rect: ColorRect
var banner_lbl: Label
var detail_lbl: Label
var btn_primary: Button
var btn_secondary: Button
var mode: String = ""

func _ready() -> void:
	anchors_preset = Control.PRESET_FULL_RECT
	visible = false

	bg_rect = ColorRect.new()
	bg_rect.anchors_preset = Control.PRESET_FULL_RECT
	add_child(bg_rect)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.position = Vector2(-320, -170)
	vbox.custom_minimum_size = Vector2(640, 340)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	add_child(vbox)

	banner_lbl = Label.new()
	banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_lbl.add_theme_font_size_override("font_size", 82)
	vbox.add_child(banner_lbl)

	detail_lbl = Label.new()
	detail_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail_lbl.add_theme_font_size_override("font_size", 24)
	vbox.add_child(detail_lbl)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 20)
	vbox.add_child(btns)

	btn_primary = Button.new()
	btn_primary.custom_minimum_size = Vector2(220, 56)
	btn_primary.pressed.connect(func():
		visible = false
		if mode == "respect":
			continue_requested.emit()
		else:
			retry_requested.emit()
	)
	btns.add_child(btn_primary)

	btn_secondary = Button.new()
	btn_secondary.custom_minimum_size = Vector2(220, 56)
	btn_secondary.pressed.connect(func():
		visible = false
		respawn_requested.emit()
	)
	btns.add_child(btn_secondary)

func show_respect(title: String, reward: int, bonus: int) -> void:
	mode = "respect"
	visible = true
	bg_rect.color = Color(0.08, 0.04, 0.14, 0.82)
	banner_lbl.text = "RESPECT"
	banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.16))
	detail_lbl.text = "%s\n+🪙 %d   |   Speed Bonus: +🪙 %d" % [title, reward, bonus]
	btn_primary.text = GameState.tr_pair("CONTINUE", "आगे बढ़ें")
	btn_secondary.visible = false

func show_busted(title: String) -> void:
	mode = "busted"
	visible = true
	bg_rect.color = Color(0.22, 0.02, 0.04, 0.86)
	banner_lbl.text = "BUSTED"
	banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.18, 0.22))
	detail_lbl.text = "%s\n%s" % [title, GameState.tr_pair("You went down hard.", "आप पकड़े गए।")]
	btn_primary.text = GameState.tr_pair("RETRY", "फिर कोशिश करें")
	btn_secondary.text = GameState.tr_pair("HOSPITAL", "अस्पताल")
	btn_secondary.visible = true
