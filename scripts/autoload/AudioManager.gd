extends Node
## Offline bilingual voiceover & SFX audio manager.
## Instantly swaps active English/Hindi voiceover clips when GameState.language changes.

var vo_player: AudioStreamPlayer
var sfx_pool: Array[AudioStreamPlayer] = []
var engine_player: AudioStreamPlayer
var siren_player: AudioStreamPlayer
var _stream_cache: Dictionary = {}
var _last_vo_id: String = "" # e.g. "m01_brief" or "wanted_high"
var _sfx_idx: int = 0

func _ready() -> void:
	vo_player = AudioStreamPlayer.new()
	vo_player.bus = "Master"
	vo_player.volume_db = 0.0
	add_child(vo_player)

	for i in range(10):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		p.volume_db = -3.0
		add_child(p)
		sfx_pool.append(p)

	engine_player = AudioStreamPlayer.new()
	engine_player.volume_db = -14.0
	add_child(engine_player)

	siren_player = AudioStreamPlayer.new()
	siren_player.volume_db = -10.0
	add_child(siren_player)

	GameState.language_changed.connect(_on_language_changed)

func _load_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path]
	if ResourceLoader.exists(path):
		var st := load(path) as AudioStream
		_stream_cache[path] = st
		return st
	return null

func play_vo(vo_id: String, force_restart: bool = true) -> void:
	_last_vo_id = vo_id
	var path := "res://assets/audio/vo/%s/%s.mp3" % [GameState.language, vo_id]
	var st := _load_stream(path)
	if not st:
		return
	if vo_player.playing and not force_restart:
		return
	vo_player.stream = st
	vo_player.volume_db = linear_to_db(maxf(0.01, GameState.sfx_volume))
	vo_player.play()

func stop_vo() -> void:
	vo_player.stop()

func _on_language_changed(_lang: String) -> void:
	# Immediately switch voiceover if a line was playing!
	if vo_player.playing and _last_vo_id != "":
		play_vo(_last_vo_id, true)

func play_sfx(sfx_name: String, pitch_rand: float = 0.06, vol_db: float = -4.0) -> void:
	var path := "res://assets/audio/sfx/%s.wav" % sfx_name
	var st := _load_stream(path)
	if not st or sfx_pool.is_empty():
		return
	var p := sfx_pool[_sfx_idx % sfx_pool.size()]
	_sfx_idx += 1
	p.stream = st
	p.pitch_scale = randf_range(1.0 - pitch_rand, 1.0 + pitch_rand)
	p.volume_db = vol_db + linear_to_db(maxf(0.05, GameState.sfx_volume))
	p.play()

func update_engine(active: bool, speed_ratio: float) -> void:
	if not active:
		if engine_player.playing:
			engine_player.stop()
		return
	if not engine_player.stream:
		engine_player.stream = _load_stream("res://assets/audio/sfx/engine_loop.wav")
	if engine_player.stream and not engine_player.playing:
		engine_player.play()
	engine_player.pitch_scale = clampf(0.75 + speed_ratio * 1.45, 0.7, 2.3)
	engine_player.volume_db = -14.0 + speed_ratio * 5.0

func set_siren(active: bool) -> void:
	if not active:
		if siren_player.playing:
			siren_player.stop()
		return
	if not siren_player.stream:
		siren_player.stream = _load_stream("res://assets/audio/sfx/siren.wav")
	if siren_player.stream and not siren_player.playing:
		siren_player.play()
