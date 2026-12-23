extends Node
## Deterministic 4 km x 4 km multi-biome world math, heightfield, road network,
## rail & metro loops, airport runway, and interactive landmark registry.

const WORLD_HALF: float = 2000.0
const WORLD_SIZE: float = 4000.0
const CHUNK_SIZE: float = 500.0
const CHUNK_COUNT: int = 8 # 8x8 = 4000m x 4000m
const SEA_LEVEL: float = -3.0

# Biome enum
enum Biome { CITY, DESERT, SNOW, MOUNTAIN }

# Key interactive landmarks (exact X, Z coordinates)
# Main Tropical/Neon Coastal Metropolis around (200, 350)
# Satellite Coastal City around (-850, 950)
# Desert Region around (-1100, -300)
# Snow & Ice Region around (950, -1100)
# Mountain Region around (1150, 200)
const LANDMARKS: Dictionary = {
	"spawn": Vector2(120, 260),
	"car_dealership": Vector2(280, 180),
	"car_garage": Vector2(60, 160),
	"food_hub": Vector2(190, 420),
	"gun_shop": Vector2(360, 410),
	"police_station": Vector2(-40, 340),
	"fire_station": Vector2(440, 260),
	"hospital": Vector2(-120, 180),
	"downtown_plaza": Vector2(180, 260),
	"boss_compound": Vector2(520, 560),
	"satellite_city": Vector2(-880, 920),
	"airport": Vector2(-620, 1280),
	"desert_outpost": Vector2(-1080, -280),
	"desert_mesa": Vector2(-1480, -900),
	"snow_station": Vector2(880, -1080),
	"ice_lake": Vector2(520, -1260),
	"mountain_pass": Vector2(1180, 120),
	"mountain_summit": Vector2(1460, -260),
	"military_base": Vector2(-1180, -1280),
	"dock_warehouse": Vector2(300, 960),
}

# Airport runway: straight flat strip along X axis from x=-1020 to x=-220 at z=1280
const RUNWAY_START := Vector2(-1020.0, 1280.0)
const RUNWAY_END := Vector2(-220.0, 1280.0)
const RUNWAY_WIDTH: float = 34.0
const RUNWAY_Y: float = 4.0

# Military Base fenced compound
const MIL_BASE_CENTER := Vector2(-1180.0, -1280.0)
const MIL_BASE_HALF := Vector2(190.0, 150.0)
const MIL_BASE_Y: float = 12.0

# 5 Inter-City Train stations (loop around entire 4km world!)
const TRAIN_LOOP: Array[Vector2] = [
	Vector2(200, 680),      # 0: Main City Central
	Vector2(-880, 740),     # 1: Satellite City West
	Vector2(-1320, -240),   # 2: Desert Outpost
	Vector2(-460, -1020),   # 3: North Junction
	Vector2(820, -960),     # 4: Snow Station
	Vector2(1040, -120),    # 5: Mountain Tunnel
	Vector2(760, 560),      # 6: Harbor East
]
const TRAIN_STATIONS: Array[Dictionary] = [
	{"name_en": "Vice Central", "name_hi": "वाइस सेंट्रल", "pos": Vector2(200, 680)},
	{"name_en": "West Bay City", "name_hi": "वेस्ट बे सिटी", "pos": Vector2(-880, 740)},
	{"name_en": "Desert Depot", "name_hi": "डेज़र्ट डिपो", "pos": Vector2(-1320, -240)},
	{"name_en": "Alpine Frost", "name_hi": "अल्पाइन फ्रॉस्ट", "pos": Vector2(820, -960)},
	{"name_en": "Summit Gate", "name_hi": "समिट गेट", "pos": Vector2(1040, -120)},
]

# 5 Metro stations inside the Main Metropolis
const METRO_LOOP: Array[Vector2] = [
	Vector2(180, 220),    # 0: Downtown Core
	Vector2(480, 320),    # 1: Neon Strip East
	Vector2(420, 780),    # 2: Beachfront Pier
	Vector2(-120, 680),   # 3: Airport Shuttle Plaza
	Vector2(-180, 220),   # 4: Hospital / Precinct
]
const METRO_STATIONS: Array[Dictionary] = [
	{"name_en": "Downtown Core", "name_hi": "डाउनटाउन कोर", "pos": Vector2(180, 220)},
	{"name_en": "Neon Strip", "name_hi": "नियॉन स्ट्रिप", "pos": Vector2(480, 320)},
	{"name_en": "Beachfront", "name_hi": "बीचफ्रंट", "pos": Vector2(420, 780)},
	{"name_en": "Airport Link", "name_hi": "एयरपोर्ट लिंक", "pos": Vector2(-120, 680)},
	{"name_en": "Medical Hub", "name_hi": "मेडिकल हब", "pos": Vector2(-180, 220)},
]

# Primary highway segments (start, end, width)
const ROAD_SEGMENTS: Array[Dictionary] = [
	# Main city grid (elevated smoothly at y=4.0)
	{"a": Vector2(-300, 140), "b": Vector2(620, 140), "w": 16.0, "type": "city"},
	{"a": Vector2(-300, 300), "b": Vector2(620, 300), "w": 18.0, "type": "city"},
	{"a": Vector2(-300, 460), "b": Vector2(620, 460), "w": 16.0, "type": "city"},
	{"a": Vector2(-300, 640), "b": Vector2(620, 640), "w": 16.0, "type": "city"},
	{"a": Vector2(-240, 20), "b": Vector2(-240, 840), "w": 16.0, "type": "city"},
	{"a": Vector2(0, 20), "b": Vector2(0, 840), "w": 18.0, "type": "city"},
	{"a": Vector2(220, 20), "b": Vector2(220, 1020), "w": 18.0, "type": "city"},
	{"a": Vector2(400, 20), "b": Vector2(400, 840), "w": 16.0, "type": "city"},
	{"a": Vector2(580, 20), "b": Vector2(580, 840), "w": 16.0, "type": "city"},
	# Coastal highway to Satellite City & Airport
	{"a": Vector2(-240, 640), "b": Vector2(-880, 920), "w": 16.0, "type": "highway"},
	{"a": Vector2(-880, 920), "b": Vector2(-620, 1220), "w": 16.0, "type": "highway"},
	{"a": Vector2(-880, 720), "b": Vector2(-880, 1120), "w": 14.0, "type": "city"},
	{"a": Vector2(-1060, 920), "b": Vector2(-680, 920), "w": 14.0, "type": "city"},
	# Canyon bridge highway to Desert Outpost & Military Base
	{"a": Vector2(-240, 140), "b": Vector2(-680, -80), "w": 14.0, "type": "bridge"},
	{"a": Vector2(-680, -80), "b": Vector2(-1080, -280), "w": 14.0, "type": "desert"},
	{"a": Vector2(-1080, -280), "b": Vector2(-1480, -900), "w": 14.0, "type": "desert"},
	{"a": Vector2(-1080, -280), "b": Vector2(-1180, -1130), "w": 14.0, "type": "desert"},
	{"a": Vector2(-1080, -280), "b": Vector2(-880, 740), "w": 14.0, "type": "desert"},
	# Northern Highway across Snow & Ice Region
	{"a": Vector2(-1180, -1130), "b": Vector2(520, -1200), "w": 14.0, "type": "snow"},
	{"a": Vector2(520, -1200), "b": Vector2(880, -1080), "w": 14.0, "type": "ice"},
	{"a": Vector2(0, 20), "b": Vector2(180, -680), "w": 14.0, "type": "highway"},
	{"a": Vector2(180, -680), "b": Vector2(880, -1080), "w": 14.0, "type": "ice"},
	# Winding Mountain Switchback Road to Summit & back to Main City
	{"a": Vector2(580, 140), "b": Vector2(960, 180), "w": 14.0, "type": "mountain"},
	{"a": Vector2(960, 180), "b": Vector2(1180, 120), "w": 14.0, "type": "mountain"},
	{"a": Vector2(1180, 120), "b": Vector2(1380, -40), "w": 14.0, "type": "mountain"},
	{"a": Vector2(1380, -40), "b": Vector2(1460, -260), "w": 14.0, "type": "mountain"},
	{"a": Vector2(1460, -260), "b": Vector2(1160, -680), "w": 14.0, "type": "mountain"},
	{"a": Vector2(1160, -680), "b": Vector2(880, -1080), "w": 14.0, "type": "snow"},
]

# Smooth deterministic value noise (no external dependency needed)
static func _hash2(ix: int, iz: int) -> float:
	var n := ix * 374761393 + iz * 668265263
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0x7FFFFFFF) / 2147483647.0

static func noise2(x: float, z: float) -> float:
	var ix := int(floor(x))
	var iz := int(floor(z))
	var fx := x - float(ix)
	var fz := z - float(iz)
	var u := fx * fx * (3.0 - 2.0 * fx)
	var v := fz * fz * (3.0 - 2.0 * fz)
	var a := _hash2(ix, iz)
	var b := _hash2(ix + 1, iz)
	var c := _hash2(ix, iz + 1)
	var d := _hash2(ix + 1, iz + 1)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)

static func fbm(x: float, z: float, octaves: int = 3) -> float:
	var val := 0.0
	var amp := 0.5
	var freq := 1.0
	var norm := 0.0
	for _i in range(octaves):
		val += noise2(x * freq, z * freq) * amp
		norm += amp
		freq *= 2.05
		amp *= 0.5
	return val / maxf(norm, 0.0001)

static func dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)

## Returns normalized biome weights Vector4(city, desert, snow, mountain) summing to 1.0
static func get_biome_weights(x: float, z: float) -> Color:
	var p := Vector2(x, z)
	# Soft radial + quadrant weights
	var w_city := clampf(1.0 - maxf(0.0, p.distance_to(Vector2(180, 420)) - 520.0) / 550.0, 0.0, 1.0)
	var w_sat := clampf(1.0 - maxf(0.0, p.distance_to(Vector2(-820, 960)) - 340.0) / 380.0, 0.0, 1.0)
	w_city = maxf(w_city, w_sat)

	var w_desert := clampf((-x - 180.0) / 520.0, 0.0, 1.0) * clampf((400.0 - z) / 620.0, 0.0, 1.0)
	var w_snow := clampf((-z - 320.0) / 520.0, 0.0, 1.0) * clampf((x + 380.0) / 700.0, 0.0, 1.0)
	var w_mtn := clampf((x - 420.0) / 480.0, 0.0, 1.0) * clampf(1.0 - absf(z + 40.0) / 920.0, 0.0, 1.0)

	# Keep city plateaus dominant in town areas
	w_desert *= (1.0 - w_city * 0.9)
	w_snow *= (1.0 - w_city * 0.9)
	w_mtn *= (1.0 - w_city * 0.9)

	var total := w_city + w_desert + w_snow + w_mtn
	if total < 0.001:
		w_city = 1.0
		total = 1.0
	return Color(w_city / total, w_desert / total, w_snow / total, w_mtn / total)

static func get_biome(x: float, z: float) -> Biome:
	var w := get_biome_weights(x, z)
	if w.a >= w.r and w.a >= w.g and w.a >= w.b:
		return Biome.MOUNTAIN
	if w.b >= w.r and w.b >= w.g:
		return Biome.SNOW
	if w.g >= w.r:
		return Biome.DESERT
	return Biome.CITY

static func is_icy_surface(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	if p.distance_to(LANDMARKS["ice_lake"]) < 185.0:
		return true
	var w := get_biome_weights(x, z)
	return w.b > 0.55

static func get_terrain_height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var w := get_biome_weights(x, z)

	# Base biome raw heights
	var h_city := 4.0
	# Beach slope down to ocean on far south (z > 1020) except airport peninsula
	if z > 1020.0 and p.distance_to(Vector2(-620, 1280)) > 480.0:
		h_city = lerpf(4.0, -9.0, clampf((z - 1020.0) / 380.0, 0.0, 1.0))

	# Desert rolling dunes + rocky mesa bumps
	var dune := sin(x * 0.018 + fbm(x * 0.003, z * 0.003, 2) * 3.5) * 7.5
	var h_desert := 10.0 + dune + fbm(x * 0.005, z * 0.005, 3) * 18.0
	if p.distance_to(LANDMARKS["desert_mesa"]) < 150.0:
		var t_mesa := clampf(1.0 - p.distance_to(LANDMARKS["desert_mesa"]) / 150.0, 0.0, 1.0)
		h_desert += smoothstep(0.0, 0.45, t_mesa) * 24.0

	# Snow & Ice rolling alpine hills + frozen flat lake
	var h_snow := 18.0 + fbm(x * 0.0045 + 11.0, z * 0.0045 - 7.0, 3) * 44.0
	if p.distance_to(LANDMARKS["ice_lake"]) < 210.0:
		var t_lake := smoothstep(140.0, 210.0, p.distance_to(LANDMARKS["ice_lake"]))
		h_snow = lerpf(14.0, h_snow, t_lake)

	# Mountain steep ridges & uneven rocky terrain up to ~115m
	var ridge := absf(fbm(x * 0.0038 + 5.0, z * 0.0038 + 3.0, 4) - 0.5) * 2.0
	var h_mtn := 20.0 + (1.0 - ridge) * 72.0 + fbm(x * 0.015, z * 0.015, 2) * 16.0

	var h := h_city * w.r + h_desert * w.g + h_snow * w.b + h_mtn * w.a

	# Flatten key urban/airport/military/station plateaus cleanly
	h = _flatten_rect(h, p, Vector2(180, 420), Vector2(460, 420), 140.0, 4.0)
	h = _flatten_rect(h, p, Vector2(-880, 920), Vector2(220, 200), 110.0, 4.0)
	h = _flatten_rect(h, p, Vector2(-620, 1280), Vector2(460, 110), 90.0, RUNWAY_Y)
	h = _flatten_rect(h, p, MIL_BASE_CENTER, MIL_BASE_HALF + Vector2(30, 30), 85.0, MIL_BASE_Y)
	h = _flatten_circle(h, p, LANDMARKS["desert_outpost"], 95.0, 75.0, 12.0)
	h = _flatten_circle(h, p, LANDMARKS["snow_station"], 95.0, 75.0, 20.0)
	h = _flatten_circle(h, p, LANDMARKS["dock_warehouse"], 90.0, 70.0, 4.0)
	h = _flatten_circle(h, p, LANDMARKS["mountain_summit"], 75.0, 80.0, 56.0)
	h = _flatten_circle(h, p, LANDMARKS["mountain_pass"], 65.0, 70.0, 38.0)

	# Slight natural canyon dip right underneath the canyon arch bridge so bridge stands visibly above it
	var d_bridge := dist_to_segment(p, Vector2(-240, 140), Vector2(-680, -80))
	if d_bridge < 95.0 and p.x < -310.0 and p.x > -610.0:
		var t_br := clampf(1.0 - d_bridge / 95.0, 0.0, 1.0)
		h = lerpf(h, -6.0, smoothstep(0.0, 0.65, t_br))

	# Smooth road bed grade so roads never clip weirdly into steep hills
	for seg in ROAD_SEGMENTS:
		if seg["type"] == "bridge":
			continue
		var d := dist_to_segment(p, seg["a"], seg["b"])
		var rw: float = seg["w"]
		if d < rw + 14.0:
			var blend := clampf(1.0 - maxf(0.0, d - rw * 0.65) / (rw * 0.35 + 14.0), 0.0, 1.0)
			if seg["type"] == "city":
				h = lerpf(h, 4.0, blend)
			elif seg["type"] == "highway":
				h = lerpf(h, maxf(4.0, h * 0.35 + 4.0), blend * 0.7)
			elif seg["type"] == "ice":
				h = lerpf(h, 14.0, blend * 0.85)
			else:
				# Keep gentle natural bumps on offroad/mountain/desert roads for suspension feel!
				h += sin(x * 0.14 + z * 0.11) * 0.12 * blend

	# Subtle ocean boundary walls far beyond playable rim
	if absf(x) > 1860.0 or absf(z) > 1860.0:
		var edge_d := maxf(absf(x), absf(z)) - 1860.0
		h = lerpf(h, -12.0, clampf(edge_d / 140.0, 0.0, 1.0))
	return h

static func get_road_surface_height(x: float, z: float) -> float:
	# Canyon bridge deck stays elevated smoothly across the dip
	var p := Vector2(x, z)
	var a := Vector2(-240, 140)
	var b := Vector2(-680, -80)
	if dist_to_segment(p, a, b) < 12.0:
		var t := clampf((p - a).dot(b - a) / maxf((b - a).length_squared(), 1.0), 0.0, 1.0)
		return lerpf(4.0, 12.0, t) + sin(t * PI) * 5.0
	return get_terrain_height(x, z)

static func _flatten_rect(h: float, p: Vector2, c: Vector2, half: Vector2, feather: float, target_h: float) -> float:
	var dx := maxf(0.0, absf(p.x - c.x) - half.x)
	var dz := maxf(0.0, absf(p.y - c.y) - half.y)
	var d := sqrt(dx * dx + dz * dz)
	if d >= feather:
		return h
	var t := 1.0 - smoothstep(0.0, feather, d)
	return lerpf(h, target_h, t)

static func _flatten_circle(h: float, p: Vector2, c: Vector2, r: float, feather: float, target_h: float) -> float:
	var d := p.distance_to(c)
	if d >= r + feather:
		return h
	if d <= r:
		return target_h
	var t := 1.0 - smoothstep(r, r + feather, d)
	return lerpf(h, target_h, t)

static func get_biome_fog_color(biome: Biome, day_factor: float) -> Color:
	# day_factor: 0 = midnight, 1 = noon
	var night_col := Color(0.05, 0.06, 0.14)
	match biome:
		Biome.CITY:
			return night_col.lerp(Color(0.68, 0.72, 0.86), day_factor) # Tropical neon haze
		Biome.DESERT:
			return night_col.lerp(Color(0.88, 0.72, 0.50), day_factor) # Heat shimmer amber
		Biome.SNOW:
			return night_col.lerp(Color(0.82, 0.89, 0.96), day_factor) # Crisp icy fog
		Biome.MOUNTAIN:
			return night_col.lerp(Color(0.56, 0.68, 0.84), day_factor) # High-altitude blue mist
	return night_col.lerp(Color(0.65, 0.74, 0.88), day_factor)

static func sample_closed_loop(loop: Array[Vector2], t_norm: float) -> Dictionary:
	var count := loop.size()
	var total := 0.0
	var segs: Array[float] = []
	for i in range(count):
		var l := loop[i].distance_to(loop[(i + 1) % count])
		segs.append(l)
		total += l
	var dist := fposmod(t_norm, 1.0) * total
	var acc := 0.0
	for i in range(count):
		if acc + segs[i] >= dist or i == count - 1:
			var local_t := clampf((dist - acc) / maxf(segs[i], 0.001), 0.0, 1.0)
			var a := loop[i]
			var b := loop[(i + 1) % count]
			var pos2 := a.lerp(b, local_t)
			var dir2 := (b - a).normalized()
			return {"pos": pos2, "dir": dir2, "seg": i}
		acc += segs[i]
	return {"pos": loop[0], "dir": Vector2.RIGHT, "seg": 0}
