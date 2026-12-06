extends Node
## Autoload "Data": carga los JSON del juego y maneja la partida guardada.

const SAVE_PATH := "user://save.json"
const SETTINGS_PATH := "user://settings.json"
const REPO := "moportor6-art/lineage2-survivors-high5"
const MAX_LEVEL := 85
const SLOTS := ["weapon", "head", "chest", "legs", "gloves", "feet"]
const SLOT_NAMES := {"weapon": "Arma", "head": "Casco", "chest": "Torso", "legs": "Piernas", "gloves": "Guantes", "feet": "Botas"}
## Nivel mínimo para usar cada grado (como en High Five).
const GRADE_LEVEL := {"NG": 1, "D": 20, "B": 52, "S": 76}

var classes: Dictionary = {}
var skills: Dictionary = {}
var monsters: Dictionary = {}
var items: Dictionary = {}
var zones: Dictionary = {}
var save: Dictionary = {}
var settings: Dictionary = {"music": true, "sfx": true}
var VERSION: String = str(ProjectSettings.get_setting("application/config/version", "0.0"))
var _icon_cache: Dictionary = {}


func _ready() -> void:
	classes = _load_json("res://data/classes.json")
	skills = _load_json("res://data/skills.json")
	monsters = _load_json("res://data/monsters.json")
	items = _load_json("res://data/items.json")
	zones = _load_json("res://data/zones.json")
	_setup_input()
	_load_settings()
	load_game()


func _load_settings() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
		var parsed = JSON.parse_string(f.get_as_text()) if f else null
		if parsed is Dictionary:
			for k in parsed.keys():
				settings[k] = parsed[k]


func save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(settings))


## Icono del cliente (assets/icons/<nombre>.png) o null.
func icon(name: String) -> Texture2D:
	if name == "":
		return null
	if _icon_cache.has(name):
		return _icon_cache[name]
	var path := "res://assets/icons/%s.png" % name
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_icon_cache[name] = t
	return t


func item_icon(item_id: String) -> Texture2D:
	return icon(items.get(item_id, {}).get("icon", ""))


func skill_icon(skill_id: String) -> Texture2D:
	return icon(skills.get(skill_id, {}).get("icon", ""))


## WASD además de flechas para jugar en PC.
func _setup_input() -> void:
	var keys := {"ui_left": KEY_A, "ui_right": KEY_D, "ui_up": KEY_W, "ui_down": KEY_S}
	for action in keys.keys():
		var ev := InputEventKey.new()
		ev.physical_keycode = keys[action]
		InputMap.action_add_event(action, ev)


func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("No se pudo abrir " + path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		return parsed
	push_error("JSON inválido: " + path)
	return {}


# ---------------------------------------------------------------- guardado

func default_save() -> Dictionary:
	return {
		"version": VERSION,
		"has_char": false,
		"name": "",
		"class_id": "",
		"level": 1,
		"xp": 0,
		"adena": 0,
		"equip": {},
		"inventory": [],
		"stats": {"runs": 0, "kills": 0, "victories": 0, "deaths": 0},
	}


func load_game() -> void:
	save = default_save()
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		for k in parsed.keys():
			save[k] = parsed[k]
	save["level"] = int(save["level"])
	save["xp"] = int(save["xp"])
	save["adena"] = int(save["adena"])


func save_game() -> void:
	save["version"] = VERSION
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(save, "\t"))


func new_character(char_name: String, class_id: String) -> void:
	save = default_save()
	save["has_char"] = true
	save["name"] = char_name
	save["class_id"] = class_id
	var start: Dictionary = classes[class_id].get("start_equip", {})
	for slot in start.keys():
		save["equip"][slot] = start[slot]
	save_game()


func delete_character() -> void:
	save = default_save()
	save_game()


# ---------------------------------------------------------------- progreso

func xp_to_next(level: int) -> int:
	return int(60.0 * pow(float(level), 1.9)) + 40


## Suma XP. Devuelve cuántos niveles subió.
func add_xp(amount: int) -> int:
	var ups := 0
	if save["level"] >= MAX_LEVEL:
		return 0
	save["xp"] += amount
	while save["level"] < MAX_LEVEL and save["xp"] >= xp_to_next(save["level"]):
		save["xp"] -= xp_to_next(save["level"])
		save["level"] += 1
		ups += 1
	if save["level"] >= MAX_LEVEL:
		save["xp"] = 0
	return ups


## Penalización de muerte estilo L2: pierdes un % de la XP del nivel actual.
func death_penalty() -> int:
	var lost := int(xp_to_next(save["level"]) * 0.04)
	lost = min(lost, int(save["xp"]))
	save["xp"] -= lost
	return lost


func can_equip(item_id: String) -> bool:
	if not items.has(item_id):
		return false
	return save["level"] >= GRADE_LEVEL.get(items[item_id]["grade"], 1)


func equip(item_id: String) -> void:
	var it: Dictionary = items[item_id]
	var slot: String = it["slot"]
	var inv: Array = save["inventory"]
	var idx := inv.find(item_id)
	if idx == -1:
		return
	inv.remove_at(idx)
	if save["equip"].has(slot) and save["equip"][slot] != "":
		inv.append(save["equip"][slot])
	save["equip"][slot] = item_id
	save_game()


func item_value(item_id: String) -> float:
	var it: Dictionary = items[item_id]
	return float(it.get("patk", 0)) + float(it.get("pdef", 0))


## Si el objeto nuevo es mejor que lo equipado y se puede usar, lo equipa.
func auto_equip_if_better(item_id: String) -> bool:
	if not can_equip(item_id):
		return false
	var slot: String = items[item_id]["slot"]
	var cur: String = save["equip"].get(slot, "")
	if cur == "" or item_value(item_id) > item_value(cur):
		equip(item_id)
		return true
	return false


## Estadísticas del personaje (sin bonos temporales de la partida).
func compute_stats() -> Dictionary:
	var c: Dictionary = classes[save["class_id"]]
	var b: Dictionary = c["base"]
	var g: Dictionary = c["growth"]
	var lv: int = save["level"]
	var s := {
		"max_hp": float(b["hp"]) + float(g["hp"]) * (lv - 1),
		"max_mp": float(b["mp"]) + float(g["mp"]) * (lv - 1),
		"patk": float(b["patk"]) + float(g["patk"]) * (lv - 1),
		"pdef": float(b["pdef"]) + float(g["pdef"]) * (lv - 1),
		"speed": float(b["speed"]),
		"atk_speed": float(b["atk_speed"]),
		"crit": float(b["crit"]),
		"hp_regen": float(b["hp_regen"]) + lv * 0.08,
		"mp_regen": float(b["mp_regen"]) + lv * 0.06,
	}
	for slot in save["equip"].keys():
		var iid: String = save["equip"][slot]
		if items.has(iid):
			s["patk"] += float(items[iid].get("patk", 0))
			s["pdef"] += float(items[iid].get("pdef", 0))
	var patk_pct := 0.0
	var pdef_pct := 0.0
	for p in c.get("passives", []):
		if lv >= int(p["level"]):
			patk_pct += float(p.get("patk_pct", 0.0))
			pdef_pct += float(p.get("pdef_pct", 0.0))
	s["patk"] *= 1.0 + patk_pct
	s["pdef"] *= 1.0 + pdef_pct
	return s


func unlocked_skills() -> Array:
	var out: Array = []
	for sid in classes[save["class_id"]].get("skills", []):
		if skills.has(sid) and save["level"] >= int(skills[sid]["unlock"]):
			out.append(sid)
	return out
