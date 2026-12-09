extends Node
## Autoload "Data": datos reales de L2 High Five (data/gen, generados con tools/build_data.py),
## motor de stats con las fórmulas de L2 y la partida guardada.

const SAVE_PATH := "user://save.json"
const SETTINGS_PATH := "user://settings.json"
const REPO := "moportor6-art/lineage2-survivors-high5"
const MAX_LEVEL := 85
const XP_RATE := 1.0
const ADENA_RATE := 1.0
const SLOTS := ["weapon", "shield", "head", "chest", "legs", "gloves", "feet", "neck", "ear1", "ear2", "finger1", "finger2"]
const SLOT_NAMES := {"weapon": "Arma", "shield": "Escudo", "head": "Casco", "chest": "Torso", "legs": "Piernas",
	"gloves": "Guantes", "feet": "Botas", "neck": "Collar", "ear1": "Arete", "ear2": "Arete", "finger1": "Anillo", "finger2": "Anillo"}
## Grados que usa el juego y nivel mínimo (Expertise de High Five).
const GRADE_LEVEL := {"NG": 1, "D": 20, "B": 52, "S": 76}
## Skills del árbol que no sirven en un survivor.
const IGNORED_SKILLS := [1320, 1322, 239, 226, 1321, 248, 1368, 1312]

var classes: Dictionary = {}
var skills: Dictionary = {}
var items: Dictionary = {}
var npcs: Dictionary = {}
var tables: Dictionary = {}
var zones: Dictionary = {}
var world: Dictionary = {}
var sprites: Dictionary = {}
var _sprite_tex: Dictionary = {}
const WORLD_PPU := 2.3   # píxeles del mundo por unidad de L2 al dibujar sprites
var save: Dictionary = {}
var settings: Dictionary = {"music": true, "sfx": true, "camera": 0}
var VERSION: String = str(ProjectSettings.get_setting("application/config/version", "0.0"))
var _icon_cache: Dictionary = {}
var _stats_cache: Dictionary = {}
var migrated_from := ""


func _ready() -> void:
	classes = _load_json("res://data/gen/classes.json")
	skills = _load_json("res://data/gen/skills.json")
	items = _load_json("res://data/gen/items.json")
	npcs = _load_json("res://data/gen/npcs.json")
	tables = _load_json("res://data/gen/tables.json")
	zones = _load_json("res://data/zones.json")
	world = _load_json("res://data/gen/world.json")
	for f in ["res://data/gen/sprites.json", "res://data/gen/sprites_player.json"]:
		if FileAccess.file_exists(f):
			var sd := _load_json(f)
			for k in sd.keys():
				sprites[k] = sd[k]
	_setup_input()
	_load_settings()
	load_game()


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


## WASD además de flechas para jugar en PC.
func _setup_input() -> void:
	var keys := {"ui_left": KEY_A, "ui_right": KEY_D, "ui_up": KEY_W, "ui_down": KEY_S}
	for action in keys.keys():
		var ev := InputEventKey.new()
		ev.physical_keycode = keys[action]
		InputMap.action_add_event(action, ev)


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


# ---------------------------------------------------------------- iconos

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


# ---------------------------------------------------------------- guardado

func default_save() -> Dictionary:
	return {
		"version": VERSION, "has_char": false, "name": "", "class_id": "",
		"level": 1, "xp": 0, "adena": 0, "equip": {}, "inventory": [],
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
	_migrate()


## Partidas de la 0.1/0.2: los objetos y la clase cambiaron a los datos reales.
func _migrate() -> void:
	if not save.get("has_char", false):
		return
	if classes.has(str(save["class_id"])):
		return
	migrated_from = str(save.get("version", "0.2"))
	save["class_id"] = "0"
	save["xp"] = 0
	save["level"] = clampi(int(save["level"]), 1, 20)
	save["inventory"] = []
	save["equip"] = {}
	_give_start_equip()
	save_game()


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
	_give_start_equip()
	save_game()
	invalidate()


func _give_start_equip() -> void:
	for iid in classes[str(save["class_id"])].get("start", []):
		var sid := str(int(iid))
		if not items.has(sid):
			continue
		save["inventory"].append(sid)
		auto_equip_if_better(sid, false)


func delete_character() -> void:
	save = default_save()
	save_game()


# ---------------------------------------------------------------- experiencia

func exp_total(level: int) -> int:
	return int(tables["exp"].get(str(level), 0))


func xp_to_next(level: int) -> int:
	if level >= MAX_LEVEL:
		return 1
	return max(1, exp_total(level + 1) - exp_total(level))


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
	if ups > 0:
		invalidate()
	return ups


## Penalización de muerte: 4% de la XP del nivel. Lucky la evita hasta Lv 9.
func death_penalty() -> int:
	if int(save["level"]) <= 9 and learned_skills().has("194"):
		return 0
	var lost := int(xp_to_next(save["level"]) * 0.04)
	lost = min(lost, int(save["xp"]))
	save["xp"] -= lost
	return lost


# ---------------------------------------------------------------- equipo

func item_grade_ok(item_id: String) -> bool:
	if not items.has(item_id):
		return false
	return save["level"] >= int(GRADE_LEVEL.get(items[item_id]["grade"], 1))


func can_equip(item_id: String) -> bool:
	return item_grade_ok(item_id)


func slot_for(item_id: String) -> String:
	var s: String = items[item_id]["slot"]
	if s == "ear":
		return "ear2" if save["equip"].get("ear1", "") != "" and save["equip"].get("ear2", "") == "" else "ear1"
	if s == "finger":
		return "finger2" if save["equip"].get("finger1", "") != "" and save["equip"].get("finger2", "") == "" else "finger1"
	return s


func equip(item_id: String) -> void:
	var inv: Array = save["inventory"]
	var idx := inv.find(item_id)
	if idx == -1:
		return
	var it: Dictionary = items[item_id]
	var slot := slot_for(item_id)
	inv.remove_at(idx)
	_unequip(slot)
	if it.get("two_hand", false):
		_unequip("shield")
	if slot == "shield":
		var w: String = save["equip"].get("weapon", "")
		if w != "" and items.get(w, {}).get("two_hand", false):
			_unequip("weapon")
	if it.get("full", false):
		_unequip("legs")
	if slot == "legs":
		var c: String = save["equip"].get("chest", "")
		if c != "" and items.get(c, {}).get("full", false):
			_unequip("chest")
	save["equip"][slot] = item_id
	invalidate()
	save_game()


func _unequip(slot: String) -> void:
	var cur: String = save["equip"].get(slot, "")
	if cur != "":
		save["inventory"].append(cur)
	save["equip"].erase(slot)


func item_value(item_id: String) -> float:
	var it: Dictionary = items[item_id]
	return float(it.get("patk", 0)) * 2.0 + float(it.get("matk", 0)) * 0.5 + float(it.get("pdef", 0)) + float(it.get("mdef", 0))


## Equipa automáticamente si es mejor que lo actual (sin cambiar de tipo de arma).
func auto_equip_if_better(item_id: String, do_save: bool = true) -> bool:
	if not can_equip(item_id):
		return false
	var it: Dictionary = items[item_id]
	var slot := slot_for(item_id)
	var cur: String = save["equip"].get(slot, "")
	# cambia de tipo de arma solo si la nueva es claramente mejor (25% más)
	if slot == "weapon" and cur != "" and items[cur]["wtype"] != it["wtype"] and item_value(item_id) < item_value(cur) * 1.25:
		return false
	if slot == "shield":
		var w: String = save["equip"].get("weapon", "")
		if w != "" and items[w].get("two_hand", false):
			return false
	if cur == "" or item_value(item_id) > item_value(cur):
		equip(item_id)
		return true
	if not do_save:
		return false
	return false


func weapon_type() -> String:
	var w: String = save["equip"].get("weapon", "")
	return items[w]["wtype"] if items.has(w) else "FIST"


func armor_type() -> String:
	var c: String = save["equip"].get("chest", "")
	return items[c].get("atype", "NONE") if items.has(c) else "NONE"


# ---------------------------------------------------------------- skills

## Skills aprendidas: id -> nivel (la más alta permitida por el nivel del personaje).
func learned_skills() -> Dictionary:
	var out := {}
	var lv := int(save["level"])
	var cid := str(save["class_id"])
	while classes.has(cid):
		for s in classes[cid].get("tree", []):
			var sid := str(int(s[0]))
			if int(s[0]) in IGNORED_SKILLS or not skills.has(sid):
				continue
			if int(s[2]) <= lv and int(s[1]) > int(out.get(sid, 0)):
				out[sid] = int(s[1])
		cid = str(int(classes[cid]["parent"]))
	return out


func skill_level_data(sid: String, lvl: int) -> Dictionary:
	var arr: Array = skills[sid]["lv"]
	return arr[clampi(lvl - 1, 0, arr.size() - 1)]


## Skills activas que se pueden usar con el arma actual.
func active_skills() -> Array:
	var out: Array = []
	var wt := weapon_type()
	var ls := learned_skills()
	for sid in ls.keys():
		var sk: Dictionary = skills[sid]
		if sk["op"] != "A1" and sk["op"] != "A2":
			continue
		var w: Array = sk.get("weapon", [])
		if w.size() > 0 and not w.has(wt):
			continue
		if not _is_usable_effect(sk):
			continue
		out.append(sid)
	out.sort()
	return out


func passive_skills() -> Array:
	var out: Array = []
	var ls := learned_skills()
	for sid in ls.keys():
		if skills[sid]["op"] == "P":
			out.append(sid)
	out.sort()
	return out


const USABLE_EFFECTS := ["PhysicalDamage", "FatalBlow", "MagicalDamage", "EnergyAttack", "Buff", "Heal", "HealPercent"]


func _is_usable_effect(sk: Dictionary) -> bool:
	if str(sk["name"]).begins_with("Aura Bird"):
		return false
	for e in sk.get("effects", []):
		if e in USABLE_EFFECTS:
			return true
	return false


# ---------------------------------------------------------------- stats (fórmulas de L2)

func invalidate() -> void:
	_stats_cache = {}


func _bonus(stat: String, value: int) -> float:
	var arr: Array = tables["stat_bonus"].get(stat, [])
	if arr.is_empty():
		return 1.0
	return float(arr[clampi(value, 0, arr.size() - 1)])


## Aplica modificadores [stat, op, val, condiciones] a un diccionario de multiplicadores/sumas.
func collect_mods(mods: Array, acc: Dictionary) -> void:
	var wt := weapon_type()
	var at := armor_type()
	for m in mods:
		var kinds: Array = m[3]
		if kinds.size() > 0 and not (kinds.has(wt) or kinds.has(at)):
			continue
		var stat: String = m[0]
		var v := float(m[2]) if m[2] != null else 0.0
		var e: Dictionary = acc.get(stat, {"add": 0.0, "mul": 1.0})
		match m[1]:
			"add": e["add"] += v
			"sub": e["add"] -= v
			"mul": e["mul"] *= v
			"div": e["mul"] /= max(0.0001, v)
		acc[stat] = e


func apply_mod(acc: Dictionary, stat: String, base: float) -> float:
	if not acc.has(stat):
		return base
	return base * acc[stat]["mul"] + acc[stat]["add"]


## Stats del personaje con equipo y pasivas (sin bonos temporales de la partida).
func compute_stats() -> Dictionary:
	if not _stats_cache.is_empty():
		return _stats_cache.duplicate()
	var c: Dictionary = classes[str(save["class_id"])]
	var t: Dictionary = c["tpl"]
	var lv := int(save["level"])
	var lm := (lv + 89.0) / 100.0
	var lrow: Array = t["lvl"][clampi(lv - 1, 0, t["lvl"].size() - 1)]
	var eq: Dictionary = save["equip"]
	var w: Dictionary = items.get(eq.get("weapon", ""), {})
	var str_b := _bonus("STR", int(t["STR"]))
	var con_b := _bonus("CON", int(t["CON"]))
	var dex_b := _bonus("DEX", int(t["DEX"]))
	var int_b := _bonus("INT", int(t["INT"]))
	var men_b := _bonus("MEN", int(t["MEN"]))
	var wit_b := _bonus("WIT", int(t["WIT"]))

	var s := {}
	s["max_hp"] = float(lrow[0]) * con_b
	s["max_mp"] = float(lrow[1]) * men_b
	s["hp_regen"] = float(lrow[3]) * con_b * lm / 3.0
	s["mp_regen"] = float(lrow[4]) * men_b * lm / 3.0
	s["patk"] = float(w.get("patk", t["pAtk"])) * str_b * lm
	s["matk"] = float(w.get("matk", t["mAtk"])) * int_b * int_b * lm * lm
	s["atk_spd"] = float(w.get("spd", t["pAtkSpd"])) * dex_b
	s["cast_spd"] = 333.0 * wit_b
	s["crit"] = float(w.get("crit", t["crit"])) * dex_b * 10.0
	s["crit_dmg"] = 2.0
	s["speed"] = float(t["run"]) * dex_b
	s["evasion"] = sqrt(float(t["DEX"])) * 6.0 + lv
	s["range"] = float(w.get("range", 20))
	# defensa: cada parte usa el objeto equipado o la base desnuda de la clase
	var base_pdef: Dictionary = t["pDef"]
	var pdef := 0.0
	var part_slot := {"chest": "chest", "legs": "legs", "head": "head", "feet": "feet", "gloves": "gloves"}
	var full: bool = items.get(eq.get("chest", ""), {}).get("full", false)
	for part in part_slot.keys():
		var iid: String = eq.get(part, "")
		if part == "legs" and full:
			continue
		if items.has(iid):
			pdef += float(items[iid].get("pdef", 0))
		else:
			pdef += float(base_pdef.get(part, 0))
	pdef += float(base_pdef.get("underwear", 0)) + float(base_pdef.get("cloak", 0))
	if items.has(eq.get("shield", "")):
		s["shield"] = float(items[eq["shield"]].get("shield", 0))
	s["pdef"] = pdef * lm
	var base_mdef: Dictionary = t["mDef"]
	var mdef := 0.0
	var jewel := {"neck": "neck", "rear": "ear1", "lear": "ear2", "rfinger": "finger1", "lfinger": "finger2"}
	for part in jewel.keys():
		var iid: String = eq.get(jewel[part], "")
		mdef += float(items[iid].get("mdef", 0)) if items.has(iid) else float(base_mdef.get(part, 0))
	s["mdef"] = mdef * men_b * lm

	# pasivas (lo importante del juego)
	var acc := {}
	var ls := learned_skills()
	for sid in ls.keys():
		if skills[sid]["op"] == "P":
			collect_mods(skill_level_data(sid, ls[sid])["mods"], acc)
	s = apply_mods_to_stats(s, acc)
	s["mystic"] = c.get("mystic", false)
	_stats_cache = s
	return s.duplicate()


## Traduce los nombres de stat de L2 a los del juego.
const STAT_MAP := {"pAtk": "patk", "mAtk": "matk", "pDef": "pdef", "mDef": "mdef", "maxHp": "max_hp",
	"maxMp": "max_mp", "pAtkSpd": "atk_spd", "mAtkSpd": "cast_spd", "rCrit": "crit", "cAtk": "crit_dmg",
	"runSpd": "speed", "regHp": "hp_regen", "regMp": "mp_regen", "rEvas": "evasion", "sDef": "shield"}


func apply_mods_to_stats(s: Dictionary, acc: Dictionary) -> Dictionary:
	for l2stat in acc.keys():
		var k: String = STAT_MAP.get(l2stat, "")
		if k == "" or not s.has(k):
			continue
		s[k] = apply_mod(acc, l2stat, float(s[k]))
	return s



# ---------------------------------------------------------------- sprites 3D renderizados

func sprite_tex(key: String) -> Texture2D:
	if _sprite_tex.has(key):
		return _sprite_tex[key]
	var path := "res://assets/sprites/%s.webp" % key
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_sprite_tex[key] = t
	return t


## Atlas del Human Fighter según armadura del torso y tipo de arma.
func player_sprite_key() -> String:
	var c: String = save["equip"].get("chest", "")
	var look := "ng_light"
	if items.has(c):
		var g: String = items[c]["grade"]
		var heavy: bool = items[c].get("atype", "") == "HEAVY"
		if g == "NG":
			look = "ng_heavy" if heavy else "ng_light"
		else:
			look = "d_heavy" if heavy else "d_light"
	var wt := weapon_type()
	var group := "1hs"
	match wt:
		"BIGSWORD", "BIGBLUNT", "ANCIENTSWORD": group = "2hs"
		"POLE": group = "pole"
		"BOW", "CROSSBOW": group = "bow"
		"FIST", "DUALFIST": group = "hand"
	var key := "hf_%s_%s" % [look, group]
	return key if sprites.has(key) else ""


## Dibuja un fotograma de un atlas: dir 0..7 (0 = derecha, sentido horario), anim y tiempo.
func draw_sprite(ci: CanvasItem, key: String, pos: Vector2, dir_vec: Vector2, anim: String, t: float, scale_mult: float = 1.0, modulate: Color = Color.WHITE) -> bool:
	var meta: Dictionary = sprites.get(key, {})
	if meta.is_empty():
		return false
	var tex := sprite_tex(str(meta.get("file", key)))
	if tex == null:
		return false
	var anims: Dictionary = meta["anims"]
	if not anims.has(anim):
		anim = "wait" if anims.has("wait") else anims.keys()[0]
	var a: Dictionary = anims[anim]
	var n := int(a["n"])
	var f := int(t * float(a["fps"]))
	f = f % n if a["loop"] else mini(f, n - 1)
	var ang := fposmod(rad_to_deg(dir_vec.angle()), 360.0)
	var d := int(round(ang / 45.0)) % 8
	var cell := float(meta["cell"])
	var s: float = WORLD_PPU / float(meta["px_per_unit"]) * scale_mult
	var src := Rect2(d * cell, (int(a["row"]) + f) * cell, cell, cell)
	var size := Vector2(cell, cell) * s
	ci.draw_texture_rect_region(tex, Rect2(pos - size * 0.5, size), src, modulate)
	return true


func anim_length(key: String, anim: String) -> float:
	var a: Dictionary = sprites.get(key, {}).get("anims", {}).get(anim, {})
	if a.is_empty():
		return 0.0
	return float(a["n"]) / float(a["fps"])
