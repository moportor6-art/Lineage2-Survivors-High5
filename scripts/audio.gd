extends Node
## Autoload "Audio": música de fondo y efectos con los sonidos reales del cliente.

const POOL_SIZE := 14

var music_player: AudioStreamPlayer
var pool: Array = []
var next_idx := 0
var last_play: Dictionary = {}
var cache: Dictionary = {}
var current_music := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	music_player = AudioStreamPlayer.new()
	music_player.volume_db = -8.0
	add_child(music_player)
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)


func _settings() -> Dictionary:
	return Data.settings


func _load(path: String) -> AudioStream:
	if cache.has(path):
		return cache[path]
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		s = load(path)
	cache[path] = s
	return s


## Reproduce un efecto. min_gap evita que el mismo sonido se apile cientos de veces.
func sfx(name: String, volume_db: float = 0.0, min_gap: float = 0.05, pitch_var: float = 0.06) -> void:
	if not _settings().get("sfx", true):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(last_play.get(name, -10.0)) < min_gap:
		return
	last_play[name] = now
	var s := _load("res://assets/sfx/%s.wav" % name)
	if s == null:
		return
	var p: AudioStreamPlayer = null
	for cand in pool:
		if not cand.playing:
			p = cand
			break
	if p == null:
		p = pool[next_idx]
		next_idx = (next_idx + 1) % POOL_SIZE
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_var, 1.0 + pitch_var)
	p.play()


func music(name: String) -> void:
	if name == current_music and music_player.playing:
		return
	current_music = name
	if not _settings().get("music", true) or name == "":
		music_player.stop()
		return
	var s := _load("res://assets/music/%s.ogg" % name)
	if s == null:
		music_player.stop()
		return
	if s is AudioStreamOggVorbis:
		s.loop = true
	music_player.stream = s
	music_player.play()


func refresh_music() -> void:
	var n := current_music
	current_music = ""
	music(n)
