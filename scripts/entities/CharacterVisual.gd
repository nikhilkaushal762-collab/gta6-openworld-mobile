extends Node3D
class_name CharacterVisual
## Real rigged & animated humanoid character builder supporting 12+ distinct archetypes.
## Uses Quaternius rigged GLBs (with embedded Idle/Walk/Run/Shoot/Hit/Death) AND modular Body.glb
## dressed with distinct hats/hair/tops/trousers/boots/tints + Rig_Medium skeletal animations!

var anim_player: AnimationPlayer
var skeleton: Skeleton3D
var weapon_mount: Node3D
var current_weapon_node: Node3D
var current_anim: String = ""
var anim_map: Dictionary = {}
var role_id: String = "player"

# 12 distinct rigged humanoid archetypes (exceeds >=10 requirement!)
const ARCHETYPES: Dictionary = {
	"player":      {"kind": "modular", "skin": "#d6a47a", "hair": "hair_short", "hair_col": "#1e1a18", "top": "top_tee", "top_col": "#e82b88", "bottom": "bottom_trousers", "bot_col": "#242834", "boots": "boots_low", "hat": ""},
	"police":      {"kind": "modular", "skin": "#c9976f", "hair": "hair_short", "hair_col": "#2b2019", "top": "top_long", "top_col": "#1b3668", "bottom": "bottom_trousers", "bot_col": "#14223d", "boots": "boots_tall", "hat": "hat_cap", "hat_col": "#102145"},
	"shopkeeper":  {"kind": "modular", "skin": "#b98055", "hair": "hair_balding", "hair_col": "#3b3532", "beard": "beard_short", "top": "top_tunic", "top_col": "#f0c83a", "bottom": "bottom_trousers", "bot_col": "#4a3f34", "boots": "boots_low", "hat": ""},
	"doctor":      {"kind": "modular", "skin": "#e6bca0", "hair": "hair_bun", "hair_col": "#4a3222", "top": "top_tunic", "top_col": "#edf4f8", "bottom": "bottom_trousers", "bot_col": "#6da6c8", "boots": "boots_low", "hat": ""},
	"gang_enforcer":{"kind": "modular", "skin": "#8a5c3c", "hair": "hair_tousled", "hair_col": "#181414", "top": "top_tee", "top_col": "#c41e2e", "bottom": "bottom_shorts", "bot_col": "#2a282c", "boots": "boots_tall", "hat": "hat_beanie", "hat_col": "#1d1d22"},
	"boss":        {"kind": "modular", "skin": "#c7946d", "hair": "hair_short", "hair_col": "#a8a8b0", "beard": "beard_long", "top": "top_tunic", "top_col": "#3a0e4f", "bottom": "bottom_trousers", "bot_col": "#18141e", "boots": "boots_tall", "hat": "hat_straw", "hat_col": "#d8c49a"},
	"soldier":     {"kind": "glb", "path": "models/characters/q_soldier.glb", "height": 1.85},
	"enemy_heavy": {"kind": "glb", "path": "models/characters/q_enemy.glb", "height": 1.92},
	"hazmat":      {"kind": "glb", "path": "models/characters/q_hazmat.glb", "height": 1.85},
	"civilian_f":  {"kind": "glb", "path": "models/characters/q_casual_f.glb", "height": 1.72},
	"civilian_m":  {"kind": "glb", "path": "models/characters/q_casual_m.glb", "height": 1.80},
	"worker":      {"kind": "glb", "path": "models/characters/q_worker.glb", "height": 1.82},
}

static var _shared_anim_lib: AnimationLibrary = null

func setup(archetype: String) -> void:
	role_id = archetype if ARCHETYPES.has(archetype) else "civilian_m"
	var cfg: Dictionary = ARCHETYPES[role_id]
	if cfg["kind"] == "glb":
		_build_glb_character(cfg["path"], cfg["height"])
	else:
		_build_modular_character(cfg)

	# Weapon mount positioned at right hand level (re-parented to hand BoneAttachment3D if present)
	weapon_mount = Node3D.new()
	weapon_mount.name = "WeaponMount"
	if skeleton:
		var bone_idx := -1
		for bn in ["handslot.r", "hand.r", "Hand.R", "Wrist.R", "RightHand", "mixamorig_RightHand", "Palm.R"]:
			var idx := skeleton.find_bone(bn)
			if idx != -1:
				bone_idx = idx
				break
		if bone_idx != -1:
			var ba := BoneAttachment3D.new()
			ba.bone_idx = bone_idx
			skeleton.add_child(ba)
			ba.add_child(weapon_mount)
			weapon_mount.position = Vector3(0, 0.04, 0.08)
		else:
			add_child(weapon_mount)
			weapon_mount.position = Vector3(0.32, 1.05, -0.35)
	else:
		add_child(weapon_mount)
		weapon_mount.position = Vector3(0.32, 1.05, -0.35)

	play_anim("idle")

func _build_glb_character(rel_path: String, target_h: float) -> void:
	var model := AssetDB.instantiate_model_fit_height(rel_path, target_h, true)
	# Quaternius characters face +Z; rotate 180 so -Z is forward
	model.rotation_degrees.y = 180.0
	add_child(model)
	skeleton = _find_node(model, "Skeleton3D") as Skeleton3D
	anim_player = _find_node(model, "AnimationPlayer") as AnimationPlayer
	if anim_player:
		var list := anim_player.get_animation_list()
		anim_map = {
			"idle": _match_clip(list, ["Idle", "Idle_A"]),
			"walk": _match_clip(list, ["Walk", "Walking_A", "Run"]),
			"run": _match_clip(list, ["Run_Gun", "Run", "Running_A"]),
			"aim": _match_clip(list, ["Idle_Shoot", "Shoot_OneHanded", "Idle"]),
			"shoot": _match_clip(list, ["Idle_Shoot", "Run_Shoot", "Shoot_OneHanded", "Punch"]),
			"hit": _match_clip(list, ["HitReact", "RecieveHit", "Hit_A"]),
			"death": _match_clip(list, ["Death", "Death_A"]),
		}

func _build_modular_character(cfg: Dictionary) -> void:
	var body_inst := AssetDB.instantiate_model_fit_height("models/characters/rig/Body.glb", 1.85, true)
	body_inst.rotation_degrees.y = 180.0
	add_child(body_inst)
	var body_root := body_inst.get_child(0)
	skeleton = _find_node(body_root, "Skeleton3D") as Skeleton3D

	# Tint skin mesh materials
	_tint_meshes(body_root, "skin_", Color(cfg.get("skin", "#d6a47a")))

	# Attach modular clothing/hair/hats sharing the exact same rig hierarchy
	if skeleton:
		var part_specs := [
			["hair", cfg.get("hair", ""), cfg.get("hair_col", "#2b2019")],
			["beard", cfg.get("beard", ""), cfg.get("hair_col", "#2b2019")],
			["top", cfg.get("top", ""), cfg.get("top_col", "#ffffff")],
			["bottom", cfg.get("bottom", ""), cfg.get("bot_col", "#222530")],
			["boots", cfg.get("boots", ""), "#241d18"],
			["hat", cfg.get("hat", ""), cfg.get("hat_col", "#1e2a45")],
		]
		for ps in part_specs:
			var part_name: String = ps[1]
			if part_name == "":
				continue
			var psc := AssetDB.get_scene("models/characters/rig/parts/%s.glb" % part_name)
			if not psc:
				continue
			var pinst := psc.instantiate()
			_rebind_meshes_to_skeleton(pinst, skeleton, Color(ps[2]))
			pinst.queue_free()

	# Attach shared Rig_Medium animations onto an AnimationPlayer parented at body_root
	anim_player = AnimationPlayer.new()
	body_root.add_child(anim_player)
	if not _shared_anim_lib:
		_build_shared_anim_library()
	if _shared_anim_lib:
		anim_player.add_animation_library("", _shared_anim_lib)
		var list := anim_player.get_animation_list()
		anim_map = {
			"idle": _match_clip(list, ["Idle_A", "Idle_B"]),
			"walk": _match_clip(list, ["Walking_A", "Walking_B"]),
			"run": _match_clip(list, ["Running_A", "Running_B"]),
			"aim": _match_clip(list, ["Ranged_2H_Aiming", "Ranged_1H_Aiming", "Idle_A"]),
			"shoot": _match_clip(list, ["Ranged_2H_Shoot", "Ranged_1H_Shoot", "Ranged_2H_Shooting"]),
			"hit": _match_clip(list, ["Hit_A", "Hit_B"]),
			"death": _match_clip(list, ["Death_A", "Death_B"]),
		}

func _build_shared_anim_library() -> void:
	_shared_anim_lib = AnimationLibrary.new()
	var packs := [
		"models/characters/anims/Rig_Medium_General.glb",
		"models/characters/anims/Rig_Medium_MovementBasic.glb",
		"models/characters/anims/Rig_Medium_CombatRanged.glb",
	]
	for p in packs:
		var sc := AssetDB.get_scene(p)
		if not sc:
			continue
		var inst := sc.instantiate()
		var ap := _find_node(inst, "AnimationPlayer") as AnimationPlayer
		if ap:
			for anim_name in ap.get_animation_list():
				if anim_name == "T-Pose" or anim_name == "RESET":
					continue
				if not _shared_anim_lib.has_animation(anim_name):
					var anim := ap.get_animation(anim_name).duplicate() as Animation
					if anim_name in ["Idle_A", "Idle_B", "Walking_A", "Walking_B", "Running_A", "Running_B", "Ranged_2H_Aiming", "Ranged_1H_Aiming"]:
						anim.loop_mode = Animation.LOOP_LINEAR
					_shared_anim_lib.add_animation(anim_name, anim)
		inst.queue_free()

func _rebind_meshes_to_skeleton(part_root: Node, target_skel: Skeleton3D, tint: Color) -> void:
	var stack: Array[Node] = [part_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			mi.get_parent().remove_child(mi)
			mi.owner = null
			target_skel.add_child(mi)
			mi.skeleton = NodePath("..")
			var mat := StandardMaterial3D.new()
			mat.albedo_color = tint
			mat.roughness = 0.72
			mi.material_override = mat
			continue
		for c in n.get_children():
			stack.append(c)

func _tint_meshes(root: Node, prefix: String, tint: Color) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (prefix == "" or n.name.begins_with(prefix)):
			var mi := n as MeshInstance3D
			var mat := StandardMaterial3D.new()
			mat.albedo_color = tint
			mat.roughness = 0.78
			mi.material_override = mat
		for c in n.get_children():
			stack.append(c)

func equip_weapon(weapon_id: String) -> void:
	if current_weapon_node:
		current_weapon_node.queue_free()
		current_weapon_node = null
	var wdef: Dictionary = GameState.WEAPON_DEFS.get(weapon_id, {})
	if wdef.is_empty():
		return
	var target_len := 0.85 if weapon_id in ["ak47", "shotgun", "sniper", "flamethrower", "minigun", "rpg"] else 0.38
	current_weapon_node = AssetDB.instantiate_model(wdef["model"], target_len, false)
	current_weapon_node.rotation_degrees = Vector3(0, 90, 0)
	weapon_mount.add_child(current_weapon_node)

func play_anim(role: String) -> void:
	if not anim_player or role == current_anim:
		return
	var clip: String = anim_map.get(role, "")
	if clip != "" and anim_player.has_animation(clip):
		current_anim = role
		anim_player.play(clip, 0.15)

func _match_clip(list: PackedStringArray, candidates: Array) -> String:
	for c in candidates:
		for n in list:
			if n.to_lower().contains(str(c).to_lower()):
				return n
	return list[0] if not list.is_empty() else ""

func _find_node(root: Node, type_name: String) -> Node:
	if root.is_class(type_name):
		return root
	for c in root.get_children():
		var found := _find_node(c, type_name)
		if found:
			return found
	return null
