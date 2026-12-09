extends Node2D
## Partida (cacería) estilo survivor. Enemigos, drops y efectos son diccionarios
## dibujados por capas para aguantar cientos de monstruos en el móvil.

const PlayerScript := preload("res://scripts/battle/player.gd")
const HudScript := preload("res://scripts/battle/hud.gd")
const TILE := 128.0
const SEP_CELL := 40.0
const MOB_HP_FACTOR := 0.4

const BLESSINGS := [
	{"key": "patk", "amount": 0.12, "name": "Furia", "desc": "+12% P.Atk"},
	{"key": "max_hp", "amount": 0.15, "name": "Vitalidad", "desc": "+15% HP máx."},
	{"key": "speed", "amount": 0.08, "name": "Ligereza", "desc": "+8% velocidad"},
	{"key": "atk_speed", "amount": 0.12, "name": "Frenesí", "desc": "+12% vel. de ataque"},
	{"key": "cdr", "amount": 0.08, "name": "Concentración", "desc": "-8% recarga de skills"},
	{"key": "mp_regen", "amount": 0.30, "name": "Claridad", "desc": "+30% regen. de MP"},
	{"key": "crit", "amount": 0.05, "name": "Precisión", "desc": "+5% crítico"},
	{"key": "magnet", "amount": 0.40, "name": "Codicia", "desc": "+40% radio de recogida"},
]

var main: Node
var args: Dictionary = {}

var zone_id := "talking_island"
var zone: Dictionary = {}
var player: Node2D
var hud: CanvasLayer
var cam: Camera2D
var ground: Node2D
var ground_rect: ColorRect = null
var terrain: Dictionary = {}
var mask_imgs: Array = []
const MASK_PX := 10.0   # píxeles del mundo por píxel de la máscara de terreno
const CAMERA_MODES := ["Centrada", "Suave", "Adelantada", "Cerca", "Lejos", "Inclinada"]
var cam_offset := Vector2.ZERO
var drops_layer: Node2D
var enemy_layer: Node2D
var top_layer: Node2D
var fx_layer: Node2D
var fx_tex: Dictionary = {}

var enemies: Array = []
var corpses: Array = []
var drops: Array = []
var arrows: Array = []
var fx: Array = []
var texts: Array = []

var time := 0.0
var spawn_acc := 0.0
var kills := 0
var xp_gained := 0
var adena_gained := 0
var levels_gained := 0
var items_found: Array = []
var miniboss_spawned := false
var boss_spawned := false
var boss = null
var victory_t := -1.0
var finished := false
var pending_blessings := 0
var blessings := {"patk": 0.0, "max_hp": 0.0, "speed": 0.0, "atk_speed": 0.0, "cdr": 0.0, "mp_regen": 0.0, "crit": 0.0, "magnet": 0.0}
var autopilot := false   # pruebas automáticas
var font: Font


func _ready() -> void:
	font = ThemeDB.fallback_font
	zone_id = args.get("zone", "talking_island")
	zone = Data.zones[zone_id]
	autopilot = args.get("autopilot", false)

	ground = Node2D.new()
	ground.draw.connect(_draw_ground)
	add_child(ground)
	_setup_terrain()
	drops_layer = Node2D.new()
	drops_layer.draw.connect(_draw_drops)
	add_child(drops_layer)
	enemy_layer = Node2D.new()
	enemy_layer.draw.connect(_draw_enemies)
	add_child(enemy_layer)

	hud = HudScript.new()
	hud.battle = self
	add_child(hud)

	player = PlayerScript.new()
	add_child(player)
	player.setup(self)
	player.invincible = args.get("invincible", false)
	cam = Camera2D.new()
	player.add_child(cam)
	if terrain.size() > 0:
		player.position = Vector2(terrain["start"][0], terrain["start"][1]) * MASK_PX
	apply_camera()

	fx_layer = Node2D.new()
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	fx_layer.material = add_mat
	fx_layer.draw.connect(_draw_fx)
	add_child(fx_layer)
	top_layer = Node2D.new()
	top_layer.draw.connect(_draw_top)
	add_child(top_layer)

	Data.save["stats"]["runs"] = int(Data.save["stats"]["runs"]) + 1
	Audio.music("B01_F")
	hud.message("Entraste a %s. ¡Sobrevive %d minutos!" % [zone["name"], int(zone["duration"]) / 60])


# ================================================================ bucle

func _process(delta: float) -> void:
	if finished:
		return
	time += delta
	_update_spawns(delta)
	_update_enemies(delta)
	_update_arrows(delta)
	_update_drops(delta)
	_update_fx(delta)
	enemies = enemies.filter(func(e): return not e["dead"])
	if victory_t >= 0.0:
		victory_t -= delta
		if victory_t < 0.0:
			finish("victory")
	_update_camera(delta)
	if ground_rect:
		var vis := visible_size() + Vector2(256, 256)
		ground_rect.position = cam.get_screen_center_position() - vis * 0.5
		ground_rect.size = vis
		(ground_rect.material as ShaderMaterial).set_shader_parameter("t", time)
	else:
		ground.queue_redraw()
	drops_layer.queue_redraw()
	enemy_layer.queue_redraw()
	top_layer.queue_redraw()
	fx_layer.queue_redraw()


func view_size() -> Vector2:
	return visible_size()


## Tamaño visible del mundo según el zoom de la cámara.
func visible_size() -> Vector2:
	var z: Vector2 = cam.zoom if cam else Vector2.ONE
	return get_viewport_rect().size / z


# ================================================================ terreno real

func _setup_terrain() -> void:
	var tid: String = zone.get("terrain", "")
	var wz: Dictionary = Data.world.get("zones", {}).get(tid, {})
	if wz.is_empty():
		return
	terrain = wz
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/battle/ground.gdshader")
	for i in wz["masks"].size():
		var tex: Texture2D = load("res://assets/terrain/" + wz["masks"][i])
		mat.set_shader_parameter("m%d" % (i + 1), tex)
		mask_imgs.append(tex.get_image())
	mat.set_shader_parameter("base_tex", load("res://assets/terrain/%s.png" % wz["base"]))
	for i in wz["layers"].size():
		mat.set_shader_parameter("l%d" % i, load("res://assets/terrain/%s.png" % wz["layers"][i]))
	mat.set_shader_parameter("mask_world", 1024.0 * MASK_PX)
	mat.set_shader_parameter("sea", wz["sea"])
	ground_rect = ColorRect.new()
	ground_rect.material = mat
	ground_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground_rect.z_index = -10
	add_child(ground_rect)
	ground.visible = false


## ¿Hay tierra en esta posición? (en zonas con mar no se puede caminar sobre el agua)
func is_land(p: Vector2) -> bool:
	if terrain.is_empty() or not terrain["sea"]:
		return true
	var mx := int(p.x / MASK_PX)
	var my := int(p.y / MASK_PX)
	if mx < 0 or my < 0 or mx >= 1024 or my >= 1024:
		return false
	# canal G de la tercera máscara = tierra (suavizada)
	return mask_imgs[2].get_pixel(mx, my).g > 0.5


# ================================================================ cámara

func apply_camera() -> void:
	var mode := int(Data.settings.get("camera", 0)) % CAMERA_MODES.size()
	cam.offset = Vector2.ZERO
	cam.position_smoothing_enabled = mode != 0
	cam.position_smoothing_speed = 3.0 if mode == 1 else 8.0
	match mode:
		3: cam.zoom = Vector2(1.3, 1.3)
		4: cam.zoom = Vector2(0.7, 0.7)
		5: cam.zoom = Vector2(1.0, 0.78)
		_: cam.zoom = Vector2.ONE


func cycle_camera() -> String:
	var mode := (int(Data.settings.get("camera", 0)) + 1) % CAMERA_MODES.size()
	Data.settings["camera"] = mode
	Data.save_settings()
	apply_camera()
	return CAMERA_MODES[mode]


func _update_camera(delta: float) -> void:
	var mode := int(Data.settings.get("camera", 0))
	var target := Vector2.ZERO
	if mode == 2:
		target = player.facing * 140.0
	elif mode == 5:
		target = Vector2(0, -40)
	cam_offset = cam_offset.lerp(target, clampf(delta * 3.0, 0.0, 1.0))
	cam.offset = cam_offset


# ================================================================ spawns

func _current_wave() -> Dictionary:
	for w in zone["waves"]:
		if time >= float(w["from"]) and time < float(w["to"]):
			return w
	return zone["waves"][-1]


func _update_spawns(delta: float) -> void:
	var w := _current_wave()
	spawn_acc += float(w["rate"]) * delta
	while spawn_acc >= 1.0:
		spawn_acc -= 1.0
		if enemies.size() < int(w["max"]):
			var pool: Array = w["npcs"]
			spawn_enemy(str(int(pool[randi() % pool.size()])), _edge_pos())
	var mb: Dictionary = zone.get("miniboss", {})
	if not miniboss_spawned and mb.size() > 0 and time >= float(mb["at"]):
		miniboss_spawned = true
		var e := spawn_enemy(str(int(mb["npc"])), _edge_pos(), mb)
		hud.message("¡%s ha aparecido!" % e["name"], Color("#ffb060"))
	var bd: Dictionary = zone.get("boss", {})
	if not boss_spawned and bd.size() > 0 and time >= float(bd["at"]):
		boss_spawned = true
		boss = spawn_enemy(str(int(bd["npc"])), _edge_pos(), bd)
		Audio.music("BS01_A")
		hud.message("¡El jefe %s ha aparecido! Derrótalo para ganar." % boss["name"], Color("#ff7060"))


func _edge_pos() -> Vector2:
	var half := view_size() * 0.5
	var r := half.length() + 60.0
	var p := Vector2.ZERO
	for k in 8:
		p = player.position + Vector2.from_angle(randf() * TAU) * r
		if is_land(p):
			return p
	return p


## Escala un stat real del monstruo de su nivel al nivel efectivo (curvas medianas del datapack).
func _scale(stat: String, base_lvl: int, eff_lvl: int) -> float:
	var c: Array = Data.tables["curves"][stat]
	var a: float = c[clampi(base_lvl - 1, 0, c.size() - 1)]
	var b: float = c[clampi(eff_lvl - 1, 0, c.size() - 1)]
	return b / max(a, 0.001)


func spawn_enemy(nid: String, pos: Vector2, boss_def: Dictionary = {}) -> Dictionary:
	var d: Dictionary = Data.npcs[nid]
	var plv := int(Data.save["level"])
	var base_lvl := int(d["lvl"])
	# si el jugador supera la zona, los monstruos suben con él (2 niveles por debajo)
	var eff := maxi(base_lvl, plv - 2)
	var minutes := time / 60.0
	var lm := (eff + 89.0) / 100.0
	var is_boss := boss_def.size() > 0
	# en un survivor los monstruos caen en 2-4 golpes, no en 10 como en el MMO
	var hp: float = float(d["hp"]) * _scale("hp", base_lvl, eff) * (1.0 + minutes * 0.06) * MOB_HP_FACTOR
	var atk: float = float(d["patk"]) * _scale("patk", base_lvl, eff) * lm * (1.0 + minutes * 0.04)
	var pdef: float = float(d["pdef"]) * _scale("pdef", base_lvl, eff) * lm
	var mdef: float = float(d["mdef"]) * _scale("mdef", base_lvl, eff) * lm
	var xp: float = float(d["exp"]) * _scale("exp", base_lvl, eff) * Data.XP_RATE
	if is_boss:
		hp *= float(boss_def.get("hp_mult", 20))
		atk *= float(boss_def.get("atk_mult", 1.5))
		if boss_def.get("raid", false):
			# raid boss real: su XP de raid es para un grupo; aquí da un 30% del nivel
			xp = Data.xp_to_next(plv) * 0.3
		else:
			xp = max(xp, Data.tables["curves"]["exp"][eff - 1] * Data.XP_RATE) * float(boss_def.get("hp_mult", 20)) * 0.5
	var look: Array = zone.get("look", {}).get(d["name"], ["beast", "#888888", ""])
	var ad: Array = d["adena"]
	if int(ad[1]) <= 0:
		ad = [eff * 6, eff * 10]
	var adena_mult: float = Data.ADENA_RATE * _scale("exp", base_lvl, eff)
	var e := {
		"id": nid, "name": d["name"], "lvl": eff, "pos": pos,
		"hp": hp, "max_hp": hp, "atk": atk, "pdef": pdef, "mdef": mdef,
		"speed": float(d["run"]) * 0.9 * randf_range(0.92, 1.08),
		"radius": clampf(float(d["radius"]) * 1.3, 9.0, 24.0) * (1.6 if is_boss else 1.0),
		"xp": int(xp), "adena": [int(ad[0] * adena_mult), int(ad[1] * adena_mult)],
		"color": Color(look[1]), "shape": look[0], "sfx": look[2],
		"ranged": d.get("atype", "") == "BOW", "keep": 210.0,
		"atk_cd": clampf(500.0 / max(float(d["aspd"]), 50.0) * 0.8, 0.6, 2.5),
		"shoot_t": randf_range(0.5, 2.0),
		"boss": is_boss, "flash": 0.0, "knock": Vector2.ZERO, "hit_t": 0.3,
		"dead": false, "face": 1.0, "anim": randf() * TAU,
		"spr": ("npc_%s" % nid) if Data.sprites.has("npc_%s" % nid) else "", "atime": randf() * 2.0,
		"atk_t": 0.0, "dirv": Vector2.RIGHT,
	}
	enemies.append(e)
	return e


# ================================================================ enemigos

func _update_enemies(delta: float) -> void:
	var ppos: Vector2 = player.position
	var far := view_size().length() * 0.9 + 200.0
	var grid := {}
	for i in enemies.size():
		var e: Dictionary = enemies[i]
		var key := Vector2i(floori(e["pos"].x / SEP_CELL), floori(e["pos"].y / SEP_CELL))
		if grid.has(key):
			grid[key].append(i)
		else:
			grid[key] = [i]
	for i in enemies.size():
		var e: Dictionary = enemies[i]
		if e["dead"]:
			continue
		var to: Vector2 = ppos - e["pos"]
		var dist := to.length()
		var dir := to / dist if dist > 0.01 else Vector2.RIGHT
		var mv := dir
		if e["ranged"]:
			if dist < e["keep"] * 0.75:
				mv = -dir
			elif dist < e["keep"]:
				mv = dir.orthogonal() * 0.6
			e["shoot_t"] -= delta
			if e["shoot_t"] <= 0.0 and dist < e["keep"] + 160.0:
				e["shoot_t"] = e["atk_cd"] * 1.6
				arrows.append({"pos": e["pos"], "vel": dir * 300.0, "dmg": e["atk"], "life": 2.5})
				Audio.sfx("orc_archer_Atk", -12.0, 0.3)
				e["atk_t"] = 0.5
				e["atime"] = 0.0
		e["pos"] += (mv * e["speed"] + e["knock"]) * delta
		e["knock"] = e["knock"].move_toward(Vector2.ZERO, 900.0 * delta)
		e["face"] = -1.0 if to.x < 0 else 1.0
		e["anim"] += delta * 8.0
		e["atime"] += delta
		e["atk_t"] = max(0.0, e["atk_t"] - delta)
		var want: Vector2 = dir if (e["ranged"] or dist < e["radius"] + player.radius + 30.0) else mv
		e["dirv"] = e["dirv"].lerp(want, clampf(delta * 8.0, 0.0, 1.0))
		e["flash"] = max(0.0, e["flash"] - delta)
		var key := Vector2i(floori(e["pos"].x / SEP_CELL), floori(e["pos"].y / SEP_CELL))
		if grid.has(key):
			for j in grid[key]:
				if j == i:
					continue
				var o: Dictionary = enemies[j]
				var diff: Vector2 = e["pos"] - o["pos"]
				var min_d: float = e["radius"] + o["radius"]
				var dl := diff.length()
				if dl < min_d and dl > 0.01:
					e["pos"] += diff / dl * (min_d - dl) * 0.5
		if dist > far and not e["boss"]:
			e["pos"] = _edge_pos()
		# golpe cuerpo a cuerpo según su velocidad de ataque real
		if dist < e["radius"] + player.radius + 4.0:
			e["hit_t"] -= delta
			if e["hit_t"] <= 0.0:
				player.take_damage(e["atk"])
				e["hit_t"] = e["atk_cd"]
				e["atk_t"] = 0.5
				e["atime"] = 0.0
		else:
			e["hit_t"] = min(e["hit_t"] + delta, 0.3)


func _update_arrows(delta: float) -> void:
	for a in arrows:
		a["pos"] += a["vel"] * delta
		a["life"] -= delta
		if a.get("mine", false):
			for e in enemies:
				if not e["dead"] and a["pos"].distance_to(e["pos"]) < e["radius"] + 6.0:
					damage_enemy(e, 0.0, 0.0, a["vel"].normalized(), 60.0)
					a["life"] = 0.0
					break
		elif a["pos"].distance_to(player.position) < player.radius + 5.0:
			player.take_damage(a["dmg"])
			a["life"] = 0.0
	arrows = arrows.filter(func(a): return a["life"] > 0.0)


func shoot_arrow(origin: Vector2, dir: Vector2, _power: float) -> void:
	arrows.append({"pos": origin, "vel": dir * 750.0, "dmg": 0.0, "life": 0.9, "mine": true})


func nearest_enemy(from: Vector2, max_range: float):
	var best = null
	var best_d := max_range * max_range
	for e in enemies:
		if e["dead"]:
			continue
		var r: float = e["radius"]
		var d: float = from.distance_squared_to(e["pos"]) - r * r
		if d < best_d:
			best_d = d
			best = e
	return best


## Golpe con la fórmula física de L2: 70 × (P.Atk + poder) / P.Def.
func damage_enemy(e: Dictionary, power: float, crit_bonus: float = 0.0, kdir: Vector2 = Vector2.ZERO, knock: float = 0.0, mult: float = 1.0) -> void:
	if e["dead"]:
		return
	var st: Dictionary = player.stats
	var crit: bool = randf() < st["crit"] / 1000.0 + crit_bonus
	var dmg: float = 70.0 * (st["patk"] + power) / max(e["pdef"], 1.0) * mult * randf_range(0.9, 1.1)
	if crit:
		dmg *= st["crit_dmg"]
		add_fx("hit", e["pos"], Vector2.ZERO, Color(1, 0.9, 0.6), 22.0, 0.25)
	_apply_damage(e, dmg, crit, kdir, knock)


## Daño mágico de L2: 91 × √M.Atk × poder / M.Def.
func damage_enemy_magic(e: Dictionary, power: float, kdir: Vector2 = Vector2.ZERO) -> void:
	if e["dead"]:
		return
	var dmg: float = 91.0 * sqrt(max(player.stats["matk"], 1.0)) * power / max(e["mdef"], 1.0) * randf_range(0.9, 1.1)
	var crit := randf() < 0.05
	if crit:
		dmg *= 2.0
	_apply_damage(e, dmg, crit, kdir, 100.0)


func damage_enemy_skill(e: Dictionary, power: float, magic: bool, blow: bool, kdir: Vector2) -> void:
	if magic:
		damage_enemy_magic(e, power, kdir)
	elif blow:
		damage_enemy(e, power, 0.35, kdir, 120.0, 1.5)
	else:
		damage_enemy(e, power, 0.0, kdir, 260.0)


func _apply_damage(e: Dictionary, dmg: float, crit: bool, kdir: Vector2, knock: float) -> void:
	e["hp"] -= dmg
	e["flash"] = 0.12
	e["knock"] += kdir * knock * (0.12 if e["boss"] else 1.0)
	var col := Color("#ffe066") if crit else Color.WHITE
	float_text(e["pos"] + Vector2(randf_range(-8, 8), -e["radius"] - 6), str(int(dmg)) + ("!" if crit else ""), col, 22 if crit else 17)
	if e["hp"] <= 0.0:
		_kill(e)


func hit_arc(origin: Vector2, dir: Vector2, radius: float, arc_deg: float, power: float, crit_bonus: float, knock: float) -> void:
	var half := deg_to_rad(arc_deg) * 0.5
	for e in enemies:
		if e["dead"]:
			continue
		var to: Vector2 = e["pos"] - origin
		if to.length() - e["radius"] > radius:
			continue
		if to.length() > 1.0 and absf(dir.angle_to(to)) > half:
			continue
		damage_enemy(e, power, crit_bonus, to.normalized(), knock)


func hit_circle_skill(origin: Vector2, radius: float, power: float, magic: bool, blow: bool) -> void:
	for e in enemies:
		if e["dead"]:
			continue
		var to: Vector2 = e["pos"] - origin
		if to.length() - e["radius"] <= radius:
			damage_enemy_skill(e, power, magic, blow, to.normalized())


func _kill(e: Dictionary) -> void:
	e["dead"] = true
	kills += 1
	if e["spr"] != "":
		corpses.append({"spr": e["spr"], "pos": e["pos"], "dir": e["dirv"], "t": 0.0,
			"len": Data.anim_length(e["spr"], "death") + 0.8})
	if e["sfx"] != "":
		Audio.sfx(e["sfx"], 0.0 if e["boss"] else -9.0, 0.07)
	if e["spr"] == "":
		add_fx("death", e["pos"], Vector2.ZERO, e["color"], e["radius"], 0.35)
	elif e["boss"]:
		add_fx("boom", e["pos"], Vector2.ZERO, Color(1, 0.8, 0.5), e["radius"] * 4.0, 0.7)
	var ad: Array = e["adena"]
	var amount := randi_range(int(ad[0]), int(ad[1]))
	if e["boss"]:
		for k in 8:
			_add_drop("adena", e["pos"] + Vector2.from_angle(k * TAU / 8.0) * 30.0, amount / 8, "")
	elif randf() < 0.7:
		_add_drop("adena", e["pos"], amount, "")
	gain_xp(e["xp"])
	_roll_loot(e)
	if boss != null and is_same(e, boss):
		var bonus := 300 + int(Data.save["level"]) * 60
		adena_gained += bonus
		Data.save["adena"] = int(Data.save["adena"]) + bonus
		hud.message("¡Derrotaste a %s! Bono de victoria: %s adena." % [e["name"], UI.fmt(bonus)], UI.GOLD)
		Audio.music("")
		Audio.sfx("quest_fanfare_1", 0.0, 1.0, 0.0)
		victory_t = 3.0


## Grado del botín según el nivel del monstruo (High Five: D desde 20, B desde 52, S desde 76).
func _grade_for(lvl: int) -> String:
	if lvl >= 76:
		return "S"
	if lvl >= 52:
		return "B"
	if lvl >= 20:
		return "D"
	return "NG"


var _loot_pools: Dictionary = {}


func _pool(grade: String) -> Array:
	if not _loot_pools.has(grade):
		var arr: Array = []
		for iid in Data.items.keys():
			var it: Dictionary = Data.items[iid]
			if it["grade"] == grade and int(it.get("drop", 1)) == 1:
				arr.append(iid)
		_loot_pools[grade] = arr
	return _loot_pools[grade]


func _roll_loot(e: Dictionary) -> void:
	var chance: float = float(zone.get("loot_chance", 0.005))
	if not e["boss"] and randf() >= chance:
		return
	var grade := _grade_for(int(e["lvl"]) + (4 if e["boss"] else 0))
	# un poco de suerte: a veces sale del grado siguiente
	if randf() < 0.08:
		grade = {"NG": "D", "D": "B", "B": "S", "S": "S"}[grade]
	var pool := _pool(grade)
	if pool.is_empty():
		return
	var n := 2 if is_same(e, boss) else 1
	for k in n:
		_add_drop("item", e["pos"] + Vector2(randf_range(-14, 14), 12), 0, pool[randi() % pool.size()])


# ================================================================ drops y XP

func _add_drop(kind: String, pos: Vector2, value: int, iid: String) -> void:
	drops.append({"kind": kind, "pos": pos, "value": max(1, value), "iid": iid, "t": 0.0, "pull": false})


func _update_drops(delta: float) -> void:
	var magnet: float = 120.0 * (1.0 + blessings["magnet"])
	for d in drops:
		d["t"] += delta
		var to: Vector2 = player.position - d["pos"]
		var dist := to.length()
		if dist < magnet:
			d["pull"] = true
		if d["pull"]:
			d["pos"] += to.normalized() * min(dist, 480.0 * delta)
		if dist < player.radius + 8.0:
			_pickup(d)
			d["t"] = -1.0
	drops = drops.filter(func(d): return d["t"] >= 0.0)


func _pickup(d: Dictionary) -> void:
	if d["kind"] == "adena":
		adena_gained += d["value"]
		Data.save["adena"] = int(Data.save["adena"]) + d["value"]
		Audio.sfx("itemdrop_etc_money", -16.0, 0.08)
	else:
		var iid: String = d["iid"]
		var it: Dictionary = Data.items[iid]
		items_found.append(iid)
		Audio.sfx("itemdrop_weapon_sword", 0.0, 0.1, 0.0)
		Data.save["inventory"].append(iid)
		hud.message("Obtuviste %s [%s]." % [it["name"], it["grade"]], UI.grade_color(it["grade"]))
		if Data.auto_equip_if_better(iid):
			hud.message("Te equipaste %s automáticamente." % it["name"], UI.SYS)
			player.refresh_stats(false)
		Data.save_game()


func gain_xp(amount: int) -> void:
	xp_gained += amount
	var before := Data.learned_skills()
	var ups := Data.add_xp(amount)
	if ups <= 0:
		return
	levels_gained += ups
	pending_blessings += ups
	player.refresh_stats(true)
	add_fx("levelup", player.position, Vector2.ZERO, Color(0.8, 0.9, 1.0), 90.0, 0.8)
	hud.message("¡Subiste al nivel %d!" % Data.save["level"], UI.GOLD)
	Audio.sfx("levelup", 0.0, 0.3, 0.0)
	var now := Data.learned_skills()
	for sid in now.keys():
		if not before.has(sid) and not Data.skills[sid]["name"].begins_with("Expertise"):
			hud.message("Aprendiste la skill %s." % Data.skills[sid]["name"], UI.SYS)
	Data.save_game()
	if not hud.bless_open:
		_offer_blessing()


func _offer_blessing() -> void:
	if pending_blessings <= 0 or finished:
		return
	var pool := BLESSINGS.duplicate()
	pool.shuffle()
	if autopilot:
		apply_blessing(pool[0])
		return
	hud.show_blessings(pool.slice(0, 3))


func apply_blessing(b: Dictionary) -> void:
	blessings[b["key"]] += float(b["amount"])
	pending_blessings -= 1
	var old_max: float = player.stats["max_hp"]
	player.refresh_stats(false)
	if b["key"] == "max_hp":
		player.hp += player.stats["max_hp"] - old_max
	if pending_blessings > 0:
		_offer_blessing()


# ================================================================ fin

func on_player_dead() -> void:
	hud.message("Has caído en combate...", Color("#ff6b5a"))
	Audio.sfx("MHFighter_Death", 0.0, 1.0, 0.0)
	Audio.music("")
	await get_tree().create_timer(1.5).timeout
	finish("death")


func finish(outcome: String) -> void:
	if finished:
		return
	finished = true
	var xp_lost := 0
	var st: Dictionary = Data.save["stats"]
	if outcome == "death":
		xp_lost = Data.death_penalty()
		st["deaths"] = int(st["deaths"]) + 1
	elif outcome == "victory":
		st["victories"] = int(st["victories"]) + 1
	st["kills"] = int(st["kills"]) + kills
	Data.save_game()
	main.goto("results", {
		"outcome": outcome, "time": time, "kills": kills, "xp": xp_gained,
		"levels": levels_gained, "adena": adena_gained, "items": items_found, "xp_lost": xp_lost,
	})


## Movimiento automático para pruebas: huye de los enemigos cercanos.
func autopilot_vector() -> Vector2:
	var push := Vector2.ZERO
	for e in enemies:
		var to: Vector2 = player.position - e["pos"]
		var d := to.length()
		if d < 70.0 and d > 0.1:
			push += to / d * (70.0 - d)
	if push.length() < 25.0:
		var e = nearest_enemy(player.position, 2000.0)
		if e != null:
			return (e["pos"] - player.position).normalized() * 0.7
		return Vector2.ZERO
	return push.normalized()


# ================================================================ efectos

func add_fx(kind: String, pos: Vector2, dir: Vector2, color: Color, radius: float, dur: float) -> void:
	fx.append({"kind": kind, "pos": pos, "dir": dir, "color": color, "radius": radius, "dur": dur, "t": 0.0})


func float_text(pos: Vector2, text: String, color: Color, size: int = 17) -> void:
	if texts.size() > 120:
		texts.pop_front()
	texts.append({"pos": pos, "text": text, "color": color, "size": size, "t": 0.0})


func _update_fx(delta: float) -> void:
	for f in fx:
		f["t"] += delta
	fx = fx.filter(func(f): return f["t"] < f["dur"])
	for c in corpses:
		c["t"] += delta
	corpses = corpses.filter(func(c): return c["t"] < c["len"])
	if corpses.size() > 80:
		corpses = corpses.slice(corpses.size() - 80)
	for t in texts:
		t["t"] += delta
		t["pos"].y -= 40.0 * delta
	texts = texts.filter(func(t): return t["t"] < 0.8)


# ================================================================ dibujo

func _cell_hash(x: int, y: int) -> int:
	return absi((x * 73856093) ^ (y * 19349663)) % 1000


func _draw_ground() -> void:
	var c1 := Color(zone.get("ground", "#2e4527"))
	var c2 := Color(zone.get("ground_alt", "#2a3f24"))
	var half := view_size() * 0.5 + Vector2(TILE, TILE)
	var cpos: Vector2 = player.position
	var x0 := floori((cpos.x - half.x) / TILE)
	var x1 := floori((cpos.x + half.x) / TILE)
	var y0 := floori((cpos.y - half.y) / TILE)
	var y1 := floori((cpos.y + half.y) / TILE)
	for gx in range(x0, x1 + 1):
		for gy in range(y0, y1 + 1):
			var h := _cell_hash(gx, gy)
			var base := c1 if (h % 3) != 0 else c2
			var o := Vector2(gx * TILE, gy * TILE)
			ground.draw_rect(Rect2(o, Vector2(TILE, TILE)), base)
			# matas de pasto y piedras deterministas
			for k in 3:
				var hk := _cell_hash(gx * 7 + k, gy * 13 - k)
				var p := o + Vector2(float(hk % 113), float((hk / 7) % 113)) + Vector2(8, 8)
				if hk % 5 == 0:
					ground.draw_circle(p, 4.0, Color(0.45, 0.45, 0.42, 0.6))
				else:
					var gcol := base.lightened(0.15)
					ground.draw_line(p, p + Vector2(-3, -7), gcol, 2.0)
					ground.draw_line(p, p + Vector2(2, -8), gcol, 2.0)
					ground.draw_line(p, p + Vector2(5, -5), gcol, 2.0)


func _draw_drops() -> void:
	for d in drops:
		var p: Vector2 = d["pos"]
		var bob := sin(d["t"] * 5.0) * 2.0
		if d["kind"] == "adena":
			drops_layer.draw_circle(p + Vector2(0, bob), 5.0, Color("#e8c048"))
			drops_layer.draw_arc(p + Vector2(0, bob), 5.0, 0, TAU, 12, Color("#8a6a18"), 1.5)
		else:
			var gc := UI.grade_color(Data.items[d["iid"]]["grade"])
			var glow := 0.5 + 0.5 * sin(d["t"] * 4.0)
			drops_layer.draw_circle(p, 18.0, Color(gc.r, gc.g, gc.b, 0.15 + 0.15 * glow))
			var tex := Data.item_icon(d["iid"])
			var rect := Rect2(p - Vector2(13, 13) + Vector2(0, bob), Vector2(26, 26))
			if tex:
				drops_layer.draw_texture_rect(tex, rect, false)
			else:
				drops_layer.draw_rect(rect, Color("#3a2a1a"))
			drops_layer.draw_rect(rect, gc, false, 2.0)


func _draw_enemies() -> void:
	# cadáveres con su animación de muerte real
	for c in corpses:
		var fade := clampf((c["len"] - c["t"]) / 0.8, 0.0, 1.0)
		Data.draw_sprite(enemy_layer, c["spr"], c["pos"], c["dir"], "death", c["t"], 1.0, Color(1, 1, 1, fade))
	var sorted_e := enemies.duplicate()
	sorted_e.sort_custom(func(a, b): return a["pos"].y < b["pos"].y)
	for e in sorted_e:
		if e["spr"] != "":
			_draw_enemy_sprite(e)
			continue
		var p: Vector2 = e["pos"]
		var r: float = e["radius"]
		var col: Color = e["color"]
		if e["flash"] > 0.0:
			col = col.lerp(Color.WHITE, 0.7)
		var f: float = e["face"]
		var step := sin(e["anim"]) * 1.5
		# sombra
		enemy_layer.draw_set_transform(p + Vector2(0, r * 0.8), 0.0, Vector2(1.0, 0.4))
		enemy_layer.draw_circle(Vector2.ZERO, r, Color(0, 0, 0, 0.3))
		enemy_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		match e["shape"]:
			"beast":
				enemy_layer.draw_set_transform(p + Vector2(0, step * 0.5), 0.0, Vector2(1.25, 0.9))
				enemy_layer.draw_circle(Vector2.ZERO, r, col)
				enemy_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				var head := p + Vector2(f * r * 0.95, -r * 0.35)
				enemy_layer.draw_circle(head, r * 0.55, col.darkened(0.1))
				enemy_layer.draw_circle(head + Vector2(f * r * 0.2, -r * 0.1), r * 0.12, Color.BLACK)
				enemy_layer.draw_line(head + Vector2(-f * r * 0.2, -r * 0.4), head + Vector2(-f * r * 0.1, -r * 0.85), col.darkened(0.3), 3.0)
			"imp":
				enemy_layer.draw_circle(p + Vector2(0, step), r, col)
				enemy_layer.draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.6, -r * 0.6 + step), p + Vector2(-r * 0.9, -r * 1.4 + step), p + Vector2(-r * 0.2, -r * 0.8 + step)]), col.darkened(0.3))
				enemy_layer.draw_colored_polygon(PackedVector2Array([p + Vector2(r * 0.6, -r * 0.6 + step), p + Vector2(r * 0.9, -r * 1.4 + step), p + Vector2(r * 0.2, -r * 0.8 + step)]), col.darkened(0.3))
				enemy_layer.draw_circle(p + Vector2(f * r * 0.35, -r * 0.15 + step), r * 0.2, Color("#ffe14d"))
			_:
				enemy_layer.draw_circle(p + Vector2(0, r * 0.15 + step), r * 0.9, col.darkened(0.2))
				enemy_layer.draw_circle(p + Vector2(0, -r * 0.7 + step), r * 0.5, col)
				enemy_layer.draw_circle(p + Vector2(f * r * 0.2, -r * 0.75 + step), r * 0.1, Color("#ff4030"))
				var hand := p + Vector2(f * r * 0.9, 0)
				if e["ranged"]:
					var a0 := -PI / 2 if f > 0 else PI / 2
					enemy_layer.draw_arc(hand, r * 0.7, a0, a0 + PI, 10, Color("#8a6a3a"), 2.5)
				else:
					enemy_layer.draw_line(hand, hand + Vector2(f * r * 0.3, -r * 1.1), Color("#b8b8c0"), 3.0)
		if e["boss"]:
			enemy_layer.draw_arc(p, r + 6.0, 0, TAU, 32, Color(1, 0.3, 0.2, 0.7), 3.0)
			enemy_layer.draw_string_outline(font, p + Vector2(-80, -r - 22), e["name"], HORIZONTAL_ALIGNMENT_CENTER, 160, 16, 4, Color.BLACK)
			enemy_layer.draw_string(font, p + Vector2(-80, -r - 22), e["name"], HORIZONTAL_ALIGNMENT_CENTER, 160, 16, Color("#ff9a7a"))
		if e["hp"] < e["max_hp"]:
			var w := r * 2.0
			var bp := p + Vector2(-r, -r - 12)
			enemy_layer.draw_rect(Rect2(bp, Vector2(w, 4)), Color(0, 0, 0, 0.7))
			enemy_layer.draw_rect(Rect2(bp, Vector2(w * clampf(e["hp"] / e["max_hp"], 0, 1), 4)), Color("#d23a2a"))


func _draw_top() -> void:
	for a in arrows:
		var p: Vector2 = a["pos"]
		var dir: Vector2 = a["vel"].normalized()
		top_layer.draw_line(p - dir * 12.0, p, Color("#d8c8a0"), 2.0)
		top_layer.draw_circle(p, 2.5, Color("#f0f0f0"))
	for f in fx:
		if _fx_texture(f["kind"]) != null:
			continue
		var k: float = f["t"] / f["dur"]
		var c: Color = f["color"]
		c.a *= 1.0 - k
		match f["kind"]:
			"arc":
				var a0: float = f["dir"].angle() - deg_to_rad(65)
				var a1: float = f["dir"].angle() + deg_to_rad(65)
				top_layer.draw_arc(f["pos"], f["radius"] * (0.7 + 0.3 * k), a0, a1, 16, c, 6.0 * (1.0 - k) + 1.0)
			"ring":
				top_layer.draw_arc(f["pos"], f["radius"] * (0.3 + 0.7 * k), 0, TAU, 40, c, 8.0 * (1.0 - k) + 1.0)
			"impact":
				for i in 6:
					var ang := i * TAU / 6.0 + k
					top_layer.draw_line(f["pos"] + Vector2.from_angle(ang) * f["radius"] * k * 0.3, f["pos"] + Vector2.from_angle(ang) * f["radius"] * (0.4 + k), c, 3.0)
			"death":
				top_layer.draw_circle(f["pos"], f["radius"] * (1.0 + k), Color(c.r, c.g, c.b, 0.35 * (1.0 - k)))
	for t in texts:
		var a := 1.0 - clampf((t["t"] - 0.5) / 0.3, 0.0, 1.0)
		var col: Color = t["color"]
		col.a = a
		top_layer.draw_string_outline(font, t["pos"] - Vector2(60, 0), t["text"], HORIZONTAL_ALIGNMENT_CENTER, 120, t["size"], 4, Color(0, 0, 0, a))
		top_layer.draw_string(font, t["pos"] - Vector2(60, 0), t["text"], HORIZONTAL_ALIGNMENT_CENTER, 120, t["size"], col)



## Monstruo con su modelo real de L2 (sprite renderizado en 8 direcciones).
func _draw_enemy_sprite(e: Dictionary) -> void:
	var p: Vector2 = e["pos"]
	var r: float = e["radius"]
	var bs := 1.35 if e["boss"] else 1.0
	enemy_layer.draw_set_transform(p + Vector2(0, 2), 0.0, Vector2(1.0, 0.45))
	enemy_layer.draw_circle(Vector2.ZERO, r * 1.1, Color(0, 0, 0, 0.32))
	enemy_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var anim := "run"
	if e["atk_t"] > 0.0:
		anim = "atk"
	var mod := Color(1, 1, 1)
	if e["flash"] > 0.0:
		mod = Color(2.2, 2.2, 2.2)
	Data.draw_sprite(enemy_layer, e["spr"], p, e["dirv"], anim, e["atime"], bs, mod)
	var meta: Dictionary = Data.sprites[e["spr"]]
	var top: float = float(meta["cell"]) * Data.WORLD_PPU / float(meta["px_per_unit"]) * 0.42 * bs
	if e["boss"]:
		enemy_layer.draw_arc(p, r + 6.0, 0, TAU, 32, Color(1, 0.3, 0.2, 0.6), 3.0)
		enemy_layer.draw_string_outline(font, p + Vector2(-80, -top - 10), e["name"], HORIZONTAL_ALIGNMENT_CENTER, 160, 16, 4, Color.BLACK)
		enemy_layer.draw_string(font, p + Vector2(-80, -top - 10), e["name"], HORIZONTAL_ALIGNMENT_CENTER, 160, 16, Color("#ff9a7a"))
	if e["hp"] < e["max_hp"]:
		var w := maxf(r * 2.0, 24.0)
		var bp := p + Vector2(-w / 2, -top)
		enemy_layer.draw_rect(Rect2(bp, Vector2(w, 4)), Color(0, 0, 0, 0.7))
		enemy_layer.draw_rect(Rect2(bp, Vector2(w * clampf(e["hp"] / e["max_hp"], 0, 1), 4)), Color("#d23a2a"))



## Efectos con texturas reales del cliente (LineageEffectsTextures), mezcla aditiva.
const FX_FILES := {"arc": "slash", "impact": "spark", "ring": "ring", "boom": "boom", "hit": "hit", "levelup": "blue_ring", "buff": "circle"}


func _fx_texture(kind: String) -> Texture2D:
	if not FX_FILES.has(kind):
		return null
	if not fx_tex.has(kind):
		var path := "res://assets/fx/%s.png" % FX_FILES[kind]
		fx_tex[kind] = load(path) if ResourceLoader.exists(path) else null
	return fx_tex[kind]


func _draw_fx() -> void:
	for f in fx:
		var tex := _fx_texture(f["kind"])
		if tex == null:
			continue
		var k: float = f["t"] / f["dur"]
		var c: Color = f["color"]
		c.a = 1.0 - k
		var r: float = f["radius"]
		var pos: Vector2 = f["pos"]
		match f["kind"]:
			"arc":
				var ang: float = f["dir"].angle()
				fx_layer.draw_set_transform(pos + f["dir"] * r * 0.45, ang, Vector2.ONE)
				var sz := Vector2(r * 0.7, r * 1.5)
				fx_layer.draw_texture_rect(tex, Rect2(-sz * 0.5, sz), false, c)
			"ring", "levelup":
				var s := r * 2.0 * (0.35 + 0.75 * k)
				fx_layer.draw_set_transform(pos, 0.0, Vector2(1.0, 0.6))
				fx_layer.draw_texture_rect(tex, Rect2(Vector2(-s, -s) * 0.5, Vector2(s, s)), false, c)
			"buff":
				var s2 := r * 2.2
				fx_layer.draw_set_transform(pos, k * 2.0, Vector2(1.0, 0.55))
				fx_layer.draw_texture_rect(tex, Rect2(Vector2(-s2, -s2) * 0.5, Vector2(s2, s2)), false, c)
			_:
				var s3 := r * 2.0 * (0.6 + 0.6 * k)
				fx_layer.draw_set_transform(pos, k * 1.5, Vector2.ONE)
				fx_layer.draw_texture_rect(tex, Rect2(Vector2(-s3, -s3) * 0.5, Vector2(s3, s3)), false, c)
		fx_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
