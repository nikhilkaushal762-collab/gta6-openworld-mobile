extends Node3D
class_name TrafficManager
## Spawns parked landmark vehicles (showroom supercars, police cruisers, fire trucks, ambulances,
## tanks, fighter jets, airliners, prop planes, helicopters) plus ambient roaming NPCs & patrolling police.

var effects_ref: EffectsManager
var player_ref: PlayerController
var spawned_vehicles: Array[Node3D] = []
var patrol_police: Array[NPCController] = []

func populate_world(effects: EffectsManager, player: PlayerController, world: WorldManager) -> void:
	effects_ref = effects
	player_ref = player

	# 1. Starter supercar right beside player spawn!
	var sp: Vector2 = WorldMath.LANDMARKS["spawn"]
	_spawn_ground_vehicle("muscle_car", Vector3(sp.x + 8.0, WorldMath.get_terrain_height(sp.x + 8.0, sp.y), sp.y + 4.0), 90.0)
	_spawn_ground_vehicle("suv_rally", Vector3(sp.x - 10.0, WorldMath.get_terrain_height(sp.x - 10.0, sp.y), sp.y + 8.0), 45.0)

	# 2. Car Dealership Showroom (stealable supercars trigger police wanted stars!)
	var showroom_ids := ["supercar_white", "supercar_classic", "coupe_sport"]
	for i in range(world.showroom_spots.size()):
		var xf := world.showroom_spots[i]
		_spawn_ground_vehicle(showroom_ids[i % showroom_ids.size()], xf.origin, 180.0, true)

	# 3. Police Station Cruisers
	var ps: Vector2 = WorldMath.LANDMARKS["police_station"]
	_spawn_ground_vehicle("police_cruiser", Vector3(ps.x + 18, 4.8, ps.y - 10), 90.0)
	_spawn_ground_vehicle("police_suv", Vector3(ps.x + 18, 4.8, ps.y + 10), 90.0)

	# 4. Fire Station Fire Trucks
	var fs: Vector2 = WorldMath.LANDMARKS["fire_station"]
	_spawn_ground_vehicle("fire_truck", Vector3(fs.x - 16, 4.9, fs.y - 8), -90.0)
	_spawn_ground_vehicle("fire_truck", Vector3(fs.x - 16, 4.9, fs.y + 8), -90.0)

	# 5. Hospital Ambulances
	var hp: Vector2 = WorldMath.LANDMARKS["hospital"]
	_spawn_ground_vehicle("ambulance", Vector3(hp.x - 10, 4.8, hp.y + 20), 0.0)
	_spawn_ground_vehicle("ambulance", Vector3(hp.x + 10, 4.8, hp.y + 20), 0.0)

	# 6. Ambient city sedans, taxis, luxury cars
	_spawn_ground_vehicle("sedan_luxury", Vector3(160, 4.8, 300), 90.0)
	_spawn_ground_vehicle("sedan_taxi", Vector3(260, 4.8, 300), -90.0)
	_spawn_ground_vehicle("sedan_civil", Vector3(0, 4.8, 460), 0.0)
	_spawn_ground_vehicle("suv_rally", Vector3(-1060, WorldMath.get_terrain_height(-1060, -280) + 1.0, -280), 40.0)
	_spawn_ground_vehicle("suv_rally", Vector3(880, WorldMath.get_terrain_height(880, -1060) + 1.0, -1060), 180.0)

	# 7. Airport Aircraft (Airliner + Prop Plane + Helicopter!)
	var ry := WorldMath.RUNWAY_Y
	_spawn_aircraft("prop_plane", Vector3(-780, ry + 0.3, 1280), -90.0)
	_spawn_aircraft("airliner", Vector3(-560, ry + 0.3, 1280), -90.0)
	_spawn_aircraft("helicopter", Vector3(-620, ry + 0.3, 1245), 0.0)

	# 8. Military Base Tanks, APCs, Tactical 4x4, Fighter Jets!
	var mc := WorldMath.MIL_BASE_CENTER
	var my := WorldMath.MIL_BASE_Y
	_spawn_ground_vehicle("tank_heavy", Vector3(mc.x - 25, my + 1.0, mc.y - 20), 0.0)
	_spawn_ground_vehicle("apc_armored", Vector3(mc.x + 25, my + 1.0, mc.y - 20), 0.0)
	_spawn_ground_vehicle("suv_military", Vector3(mc.x, my + 1.0, mc.y + 15), 180.0)
	_spawn_aircraft("fighter_jet", Vector3(mc.x - 80, my + 0.3, mc.y + 70), -90.0)
	_spawn_aircraft("stealth_jet", Vector3(mc.x + 40, my + 0.3, mc.y + 70), -90.0)

	# 9. Spawn lively rigged NPCs across city & landmarks (all 12 archetypes represented!)
	var npc_placements := [
		["civilian_m", Vector2(140, 280), false],
		["civilian_f", Vector2(165, 290), false],
		["civilian_m", Vector2(210, 320), false],
		["civilian_f", Vector2(240, 280), false],
		["shopkeeper", Vector2(205, 420), false],
		["shopkeeper", Vector2(346, 410), false],
		["worker", Vector2(60, 176), false],
		["doctor", Vector2(-120, 204), false],
		["police", Vector2(-22, 340), false],
		["police", Vector2(-16, 355), false],
		["police", Vector2(190, 290), false],
		["soldier", mc + Vector2(-40, 110), true],
		["soldier", mc + Vector2(40, 110), true],
		["hazmat", mc + Vector2(70, -40), true],
		["enemy_heavy", Vector2(520, 560), true],
		["gang_enforcer", Vector2(505, 550), true],
	]
	for item in npc_placements:
		var arch: String = item[0]
		var p2: Vector2 = item[1]
		var hostile: bool = item[2]
		var npc := NPCController.new()
		add_child(npc)
		npc.setup(arch, Vector3(p2.x, WorldMath.get_terrain_height(p2.x, p2.y) + 0.2, p2.y), player_ref, effects_ref, hostile, false)
		if arch == "police":
			patrol_police.append(npc)

func _spawn_ground_vehicle(spec_id: String, pos: Vector3, yaw_deg: float, is_showroom: bool = false) -> BaseVehicle:
	var v := BaseVehicle.new()
	add_child(v)
	v.setup(spec_id, effects_ref, is_showroom)
	v.global_position = pos
	v.rotation_degrees.y = yaw_deg
	spawned_vehicles.append(v)
	return v

func _spawn_aircraft(spec_id: String, pos: Vector3, yaw_deg: float) -> AircraftController:
	var a := AircraftController.new()
	add_child(a)
	a.setup(spec_id, effects_ref)
	a.global_position = pos
	a.rotation_degrees.y = yaw_deg
	spawned_vehicles.append(a)
	return a

func get_nearest_vehicle(from_pos: Vector3, max_dist: float = 9.5) -> Node3D:
	var best: Node3D = null
	var best_d := max_dist
	for v in spawned_vehicles:
		if not is_instance_valid(v) or v.get("is_wrecked"):
			continue
		var d := from_pos.distance_to(v.global_position)
		if d < best_d:
			best_d = d
			best = v
	return best
