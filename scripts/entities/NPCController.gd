extends CharacterBody3D
class_name NPCController
## Rigged AI NPC controller for civilians, shopkeepers, police officers, soldiers,
## gang enemies, and Mission Bosses! Supports patrol, chase, flank, shoot, hit react, death, coin drops.

signal killed(npc: NPCController)

var visual: CharacterVisual
var archetype: String = "civilian_m"
var is_hostile: bool = false
var is_police: bool = false
var is_boss: bool = false
var is_dead: bool = false
var max_hp: float = 80.0
var hp: float = 80.0
var reward_coins: int = 80
var shoot_cd: float = 1.2
var wander_dir: Vector3 = Vector3.FORWARD
var wander_timer: float = 2.0
var home_pos: Vector3 = Vector3.ZERO
var player_ref: Node3D
var effects_ref: EffectsManager
var mission_tag: String = ""

func setup(arch: String, pos: Vector3, player: Node3D, effects: EffectsManager, hostile: bool = false, boss: bool = false, tag: String = "") -> void:
	archetype = arch
	home_pos = pos
	global_position = pos
	player_ref = player
	effects_ref = effects
	is_hostile = hostile
	is_police = (arch == "police" or arch == "soldier")
	is_boss = boss
	mission_tag = tag
	max_hp = 520.0 if boss else (140.0 if arch in ["enemy_heavy", "soldier"] else 75.0)
	hp = max_hp
	reward_coins = 600 if boss else (120 if hostile else 40)

	add_to_group("npcs")
	collision_layer = 8
	collision_mask = 1 | 2

	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42 if not boss else 0.58
	cap.height = 1.85 if not boss else 2.25
	cs.shape = cap
	cs.position.y = cap.height * 0.5
	add_child(cs)

	visual = CharacterVisual.new()
	add_child(visual)
	visual.setup(arch)
	if boss:
		visual.scale = Vector3(1.22, 1.22, 1.22)
	if hostile or is_police:
		visual.equip_weapon("ak47" if boss or arch in ["soldier", "enemy_heavy"] else "usp")

func _physics_process(dt: float) -> void:
	if is_dead:
		return
	shoot_cd = maxf(0.0, shoot_cd - dt)
	if not is_on_floor():
		velocity.y -= 20.0 * dt

	var active_aggro := is_hostile or (is_police and GameState.wanted_stars > 0)
	if active_aggro and is_instance_valid(player_ref):
		var to_p := player_ref.global_position - global_position
		var dist := to_p.length()
		var flat_dir := Vector3(to_p.x, 0, to_p.z).normalized()
		rotation.y = lerp_angle(rotation.y, atan2(-flat_dir.x, -flat_dir.z), dt * 8.0)

		if dist > 18.0 and dist < 140.0:
			velocity.x = flat_dir.x * (5.8 if not is_boss else 4.8)
			velocity.z = flat_dir.z * (5.8 if not is_boss else 4.8)
			visual.play_anim("run")
		else:
			velocity.x = move_toward(velocity.x, 0.0, dt * 16.0)
			velocity.z = move_toward(velocity.z, 0.0, dt * 16.0)
			visual.play_anim("aim")

		if dist < 52.0 and shoot_cd <= 0.0 and effects_ref:
			shoot_cd = 0.65 if is_boss else randf_range(0.85, 1.5)
			visual.play_anim("shoot")
			var muzzle := global_position + Vector3(0, 1.35, 0) + flat_dir * 0.6
			var aim_pt := player_ref.global_position + Vector3(0, 1.0, 0)
			effects_ref.spawn_tracer(muzzle, aim_pt, Color(1.0, 0.35, 0.2), 0.05, 0.08)
			AudioManager.play_sfx("gun_pistol", 0.12, -12.0)
			if dist < 46.0 and randf() < (0.48 if is_boss else 0.3):
				if player_ref.has_method("apply_damage"):
					player_ref.apply_damage(9.0 if is_boss else 4.5)
	else:
		# Peaceful civilian / shopkeeper patrol
		wander_timer -= dt
		if wander_timer <= 0.0:
			wander_timer = randf_range(2.5, 5.5)
			var ang := randf_range(0.0, TAU)
			wander_dir = Vector3(sin(ang), 0, cos(ang))
		if global_position.distance_to(home_pos) > 38.0:
			wander_dir = (home_pos - global_position).normalized()
			wander_dir.y = 0
		velocity.x = wander_dir.x * 2.2
		velocity.z = wander_dir.z * 2.2
		rotation.y = lerp_angle(rotation.y, atan2(-wander_dir.x, -wander_dir.z), dt * 4.0)
		visual.play_anim("walk")

	move_and_slide()

func apply_damage(dmg: float, _impulse_dir: Vector3 = Vector3.ZERO) -> void:
	if is_dead:
		return
	hp -= dmg
	if not is_hostile and not is_police:
		is_hostile = true # Fight back or alert police!
		GameState.add_wanted(1)
	if hp <= 0.0:
		is_dead = true
		collision_layer = 0
		visual.play_anim("death")
		# Ragdoll-like tip fall for instant visceral feedback
		var tw := create_tween()
		tw.tween_property(visual, "rotation:x", -1.4, 0.35)
		GameState.add_coins(reward_coins)
		AudioManager.play_sfx("coin", 0.08, -8.0)
		killed.emit(self)
		get_tree().create_timer(12.0).timeout.connect(queue_free)
	else:
		visual.play_anim("hit")
