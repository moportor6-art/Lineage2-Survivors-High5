extends Node2D
## Personaje del jugador: movimiento, ataque automático, skills con MP y pociones.

const ATTACK_RANGE := 110.0
const ARC_RADIUS := 95.0
const ARC_DEG := 130.0
const POTION_HEAL := 0.35
const POTION_CD := 8.0
const POTION_THRESHOLD := 0.45

var battle: Node2D
var stats: Dictionary = {}
var hp := 100.0
var mp := 40.0
var radius := 14.0
var facing := Vector2.RIGHT
var atk_t := 0.4
var skills: Array = []
var skill_t: Dictionary = {}
var swing_t := 0.0
var swing_dir := Vector2.RIGHT
var hurt_flash := 0.0
var potions := 10
var potion_t := 0.0
var dead := false
var invincible := false   # solo para pruebas
var color := Color("#4f8de0")
var walk := 0.0


func setup(b: Node2D) -> void:
	battle = b
	color = Color(Data.classes[Data.save["class_id"]].get("color", "#4f8de0"))
	refresh_stats(true)


func refresh_stats(full_heal: bool) -> void:
	var s: Dictionary = Data.compute_stats()
	var bl: Dictionary = battle.blessings
	s["patk"] *= 1.0 + bl["patk"]
	s["max_hp"] *= 1.0 + bl["max_hp"]
	s["speed"] *= 1.0 + bl["speed"]
	s["atk_speed"] *= 1.0 + bl["atk_speed"]
	s["mp_regen"] *= 1.0 + bl["mp_regen"]
	s["crit"] += bl["crit"]
	s["cdr"] = bl["cdr"]
	stats = s
	skills = Data.unlocked_skills()
	for sid in skills:
		if not skill_t.has(sid):
			skill_t[sid] = 0.6
	if full_heal:
		hp = s["max_hp"]
		mp = s["max_mp"]
	else:
		hp = min(hp, s["max_hp"])
		mp = min(mp, s["max_mp"])


func _process(delta: float) -> void:
	if dead:
		return
	var input: Vector2 = battle.hud.get_move_vector()
	if battle.autopilot:
		input = battle.autopilot_vector()
	position += input * stats["speed"] * delta
	if input.length() > 0.1:
		facing = input.normalized()
		walk += delta * 12.0

	hp = min(stats["max_hp"], hp + stats["hp_regen"] * delta)
	mp = min(stats["max_mp"], mp + stats["mp_regen"] * delta)
	swing_t = max(0.0, swing_t - delta)
	hurt_flash = max(0.0, hurt_flash - delta)

	# ataque básico: tajo en arco hacia el enemigo más cercano
	atk_t -= delta
	if atk_t <= 0.0:
		var e = battle.nearest_enemy(position, ATTACK_RANGE)
		if e != null:
			swing_dir = (e["pos"] - position).normalized()
			facing = swing_dir
			swing_t = 0.18
			battle.hit_arc(position, swing_dir, ARC_RADIUS, ARC_DEG, 1.0, 140.0)
			battle.add_fx("arc", position, swing_dir, Color(1, 1, 1, 0.8), ARC_RADIUS, 0.18)
			Audio.sfx("sword_mid_%d" % randi_range(1, 3), -7.0, 0.07)
			atk_t = 0.85 / stats["atk_speed"]
		else:
			atk_t = 0.1

	# skills automáticas (gastan MP)
	for sid in skills:
		skill_t[sid] -= delta
		if skill_t[sid] > 0.0:
			continue
		var sk: Dictionary = Data.skills[sid]
		if mp < float(sk["mp"]):
			continue
		if _cast(sk):
			Audio.sfx(sk.get("sfx", ""), -2.0, 0.1)
			mp -= float(sk["mp"])
			skill_t[sid] = float(sk["cooldown"]) * (1.0 - stats["cdr"])
		else:
			skill_t[sid] = 0.15

	# poción automática
	potion_t = max(0.0, potion_t - delta)
	if potions > 0 and potion_t <= 0.0 and hp < stats["max_hp"] * POTION_THRESHOLD:
		potions -= 1
		potion_t = POTION_CD
		var heal: float = stats["max_hp"] * POTION_HEAL
		hp = min(stats["max_hp"], hp + heal)
		battle.float_text(position + Vector2(0, -30), "+%d" % int(heal), Color("#7dff7d"), 22)
		battle.hud.message("Usaste Healing Potion. (%d restantes)" % potions)
		Audio.sfx("potion", -4.0, 0.3)
	queue_redraw()


func _cast(sk: Dictionary) -> bool:
	var col := Color(sk.get("color", "#ffffff"))
	match sk["kind"]:
		"strike":
			var e = battle.nearest_enemy(position, float(sk.get("range", 95)))
			if e == null:
				return false
			var dir: Vector2 = (e["pos"] - position).normalized()
			facing = dir
			swing_dir = dir
			swing_t = 0.22
			battle.damage_enemy(e, float(sk["power"]), float(sk.get("crit_bonus", 0.0)), dir, float(sk.get("knockback", 0)))
			battle.add_fx("impact", e["pos"], dir, col, 34.0, 0.3)
			battle.float_text(position + Vector2(0, -34), sk["name"], col, 16)
			return true
		"aoe":
			var r := float(sk.get("radius", 150))
			if battle.nearest_enemy(position, r * 0.8) == null:
				return false
			battle.hit_circle(position, r, float(sk["power"]), float(sk.get("knockback", 0)))
			battle.add_fx("ring", position, Vector2.ZERO, col, r, 0.35)
			battle.float_text(position + Vector2(0, -34), sk["name"], col, 16)
			return true
	return false


func take_damage(raw: float) -> void:
	if dead or invincible:
		return
	var dmg: float = raw * 40.0 / (40.0 + stats["pdef"])
	dmg = max(1.0, dmg * randf_range(0.9, 1.1))
	hp -= dmg
	hurt_flash = 0.15
	Audio.sfx("MHFighter_Dmg_1", -8.0, 0.6)
	battle.float_text(position + Vector2(randf_range(-10, 10), -24), str(int(dmg)), Color("#ff6b5a"), 18)
	if hp <= 0.0:
		hp = 0.0
		dead = true
		battle.on_player_dead()


func _draw() -> void:
	var bob := sin(walk) * 2.0
	draw_set_transform(Vector2(0, 14), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 14, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var body := color
	if hurt_flash > 0.0:
		body = body.lerp(Color(1, 0.3, 0.3), 0.7)
	if dead:
		body = Color(0.3, 0.3, 0.3)
	# cuerpo y cabeza
	draw_circle(Vector2(0, 2 + bob), 13, body.darkened(0.25))
	draw_circle(Vector2(0, -2 + bob), 11, body)
	draw_circle(Vector2(0, -14 + bob), 7, Color("#f0c9a0"))
	draw_arc(Vector2(0, -2 + bob), 11, 0, TAU, 24, UI.GOLD.darkened(0.2), 2.0)
	# espada
	var ang := facing.angle()
	if swing_t > 0.0:
		ang = swing_dir.angle() + lerp(-1.1, 1.1, 1.0 - swing_t / 0.2)
	var hand := Vector2(0, -2 + bob) + Vector2.from_angle(ang) * 10.0
	var tip := hand + Vector2.from_angle(ang) * 26.0
	draw_line(hand, tip, Color("#dfe6ee"), 4.0)
	draw_line(hand - Vector2.from_angle(ang + PI / 2) * 6, hand + Vector2.from_angle(ang + PI / 2) * 6, UI.GOLD, 3.0)
