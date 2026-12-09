extends Node2D
## Personaje del jugador con stats reales de L2: ataque según el tipo de arma,
## skills reales del árbol de su clase (auto-lanzadas), auto-buffs y pociones.

const UNIT := 2.0           # píxeles por unidad de distancia de L2
const SPEED_PX := 1.15      # píxeles/seg por punto de velocidad de carrera
const ATK_FACTOR := 0.7     # el survivor ataca algo más rápido que el MMO
const SKILL_CD_FACTOR := 0.8
const DMG_TAKEN := 0.55     # daño recibido ajustado al número de monstruos
const POTION_HEAL := 0.35
const POTION_CD := 8.0
const POTION_THRESHOLD := 0.45

## Perfil de ataque por tipo de arma: [ángulo del arco, radio extra, crítico extra]
const WEAPON_PROFILE := {
	"DAGGER": [70.0, 20.0, 0.05], "SWORD": [120.0, 20.0, 0.0], "BLUNT": [120.0, 20.0, 0.0],
	"BIGSWORD": [150.0, 30.0, 0.0], "BIGBLUNT": [150.0, 30.0, 0.0], "DUAL": [130.0, 20.0, 0.0],
	"DUALFIST": [110.0, 15.0, 0.0], "FIST": [100.0, 15.0, 0.0], "POLE": [180.0, 40.0, 0.0],
	"RAPIER": [80.0, 25.0, 0.04], "ANCIENTSWORD": [140.0, 30.0, 0.0],
}

var battle: Node2D
var stats: Dictionary = {}
var hp := 100.0
var mp := 40.0
var radius := 14.0
var facing := Vector2.RIGHT
var atk_t := 0.4
var skills: Array = []
var skill_lv: Dictionary = {}
var skill_t: Dictionary = {}
var buffs: Dictionary = {}      # skill id -> segundos restantes
var swing_t := 0.0
var swing_dir := Vector2.RIGHT
var hurt_flash := 0.0
var potions := 10
var potion_t := 0.0
var dead := false
var invincible := false   # solo para pruebas
var color := Color("#4f8de0")
var walk := 0.0
var wtype := "FIST"
var spr_key := ""
var anim_name := "wait"
var anim_t := 0.0
var action_t := 0.0     # tiempo que queda de la animación de ataque/skill


func setup(b: Node2D) -> void:
	battle = b
	refresh_stats(true)


func refresh_stats(full_heal: bool) -> void:
	var s: Dictionary = Data.compute_stats()
	# auto-buffs activos
	var acc := {}
	var ls := Data.learned_skills()
	for sid in buffs.keys():
		if ls.has(sid):
			Data.collect_mods(Data.skill_level_data(sid, ls[sid])["mods"], acc)
	s = Data.apply_mods_to_stats(s, acc)
	var bl: Dictionary = battle.blessings
	s["patk"] *= 1.0 + bl["patk"]
	s["matk"] *= 1.0 + bl["patk"]
	s["max_hp"] *= 1.0 + bl["max_hp"]
	s["speed"] *= 1.0 + bl["speed"]
	s["atk_spd"] *= 1.0 + bl["atk_speed"]
	s["mp_regen"] *= 1.0 + bl["mp_regen"]
	s["crit"] += bl["crit"] * 1000.0
	s["cdr"] = bl["cdr"]
	stats = s
	wtype = Data.weapon_type()
	spr_key = Data.player_sprite_key()
	skills = Data.active_skills()
	skill_lv = ls
	for sid in skills:
		if not skill_t.has(sid):
			skill_t[sid] = 0.6
	if full_heal:
		hp = s["max_hp"]
		mp = s["max_mp"]
	else:
		hp = min(hp, s["max_hp"])
		mp = min(mp, s["max_mp"])


func is_ranged() -> bool:
	return wtype == "BOW" or wtype == "CROSSBOW"


func attack_reach() -> float:
	if is_ranged():
		return min(stats["range"] * 1.2, 620.0)
	var prof: Array = WEAPON_PROFILE.get(wtype, [120.0, 20.0, 0.0])
	return stats["range"] * UNIT + 30.0 + prof[1]


func _process(delta: float) -> void:
	anim_t += delta
	if dead:
		if anim_name != "death":
			anim_name = "death"
			anim_t = 0.0
		queue_redraw()
		return
	action_t = max(0.0, action_t - delta)
	var input: Vector2 = battle.hud.get_move_vector()
	if battle.autopilot:
		input = battle.autopilot_vector()
	var step: Vector2 = input * stats["speed"] * SPEED_PX * delta
	if battle.is_land(position + step):
		position += step
	elif battle.is_land(position + Vector2(step.x, 0)):
		position.x += step.x
	elif battle.is_land(position + Vector2(0, step.y)):
		position.y += step.y
	if input.length() > 0.1:
		facing = input.normalized()
		walk += delta * 12.0
	if action_t <= 0.0:
		var want := "run" if input.length() > 0.1 else "wait"
		if want != anim_name:
			anim_name = want
			anim_t = 0.0

	hp = min(stats["max_hp"], hp + stats["hp_regen"] * delta)
	mp = min(stats["max_mp"], mp + stats["mp_regen"] * delta)
	swing_t = max(0.0, swing_t - delta)
	hurt_flash = max(0.0, hurt_flash - delta)
	_update_buffs(delta)

	# ataque básico
	atk_t -= delta
	if atk_t <= 0.0:
		var reach := attack_reach()
		var e = battle.nearest_enemy(position, reach)
		if e != null:
			_basic_attack(e, reach)
			atk_t = 500.0 / max(stats["atk_spd"], 50.0) * ATK_FACTOR
		else:
			atk_t = 0.1

	# skills automáticas
	for sid in skills:
		skill_t[sid] -= delta
		if skill_t[sid] > 0.0:
			continue
		var lvd: Dictionary = Data.skill_level_data(sid, skill_lv.get(sid, 1))
		if mp < float(lvd["mp"]):
			continue
		if _cast(sid, lvd):
			mp -= float(lvd["mp"])
			var cd: float = max(float(lvd["reuse"]) / 1000.0, 1.0) * SKILL_CD_FACTOR
			skill_t[sid] = cd * (1.0 - stats["cdr"])
		else:
			skill_t[sid] = 0.2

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


func _play(anim: String) -> void:
	anim_name = anim
	anim_t = 0.0
	action_t = maxf(Data.anim_length(spr_key, anim), 0.25) if spr_key != "" else 0.25


func _basic_attack(e: Dictionary, reach: float) -> void:
	_play("atk")
	var dir: Vector2 = (e["pos"] - position).normalized()
	swing_dir = dir
	facing = dir
	swing_t = 0.18
	if is_ranged():
		battle.shoot_arrow(position, dir, 0.0)
		Audio.sfx("sword_mid_1", -12.0, 0.1, 0.2)
		return
	var prof: Array = WEAPON_PROFILE.get(wtype, [120.0, 20.0, 0.0])
	battle.hit_arc(position, dir, reach, prof[0], 0.0, prof[2], 140.0)
	battle.add_fx("arc", position, dir, Color(1, 1, 1, 0.8), reach, 0.18)
	Audio.sfx("sword_mid_%d" % randi_range(1, 3), -7.0, 0.07)


func _cast(sid: String, lvd: Dictionary) -> bool:
	var sk: Dictionary = Data.skills[sid]
	var effects: Array = sk["effects"]
	var col := Color("#ffd25a")
	var range_px: float = max(float(lvd["range"]) * UNIT + 40.0, attack_reach())
	if effects.has("Buff") and sk["target"] == "SELF":
		if buffs.has(sid):
			return false
		var dur: float = float(lvd["time"]) if float(lvd["time"]) > 0 else 60.0
		buffs[sid] = min(dur, 120.0)
		refresh_stats(false)
		battle.add_fx("buff", position, Vector2.ZERO, Color(0.7, 0.85, 1.0), 50.0, 0.6)
		battle.float_text(position + Vector2(0, -34), sk["name"], Color("#8fd3ff"), 16)
		Audio.sfx("power_strike_cast", -6.0, 0.2)
		return true
	if effects.has("Heal") or effects.has("HealPercent"):
		if hp > stats["max_hp"] * 0.6:
			return false
		var amount: float = float(lvd["power"]) if effects.has("Heal") else stats["max_hp"] * float(lvd["power"]) / 100.0
		hp = min(stats["max_hp"], hp + amount)
		battle.float_text(position + Vector2(0, -30), "+%d" % int(amount), Color("#7dff7d"), 20)
		return true
	var magic: bool = effects.has("MagicalDamage")
	var blow: bool = effects.has("FatalBlow")
	var area: bool = sk["target"] in ["AREA", "AURA", "FRONT_AREA", "BEHIND_AREA", "FRONT_AURA", "BEHIND_AURA"]
	var e = battle.nearest_enemy(position, range_px)
	if e == null:
		return false
	var dir: Vector2 = (e["pos"] - position).normalized()
	facing = dir
	swing_dir = dir
	swing_t = 0.22
	var power := float(lvd["power"])
	_play("skill")
	if area:
		var r: float = max(float(sk.get("aoe", 150)) * UNIT, 120.0)
		var center: Vector2 = position if sk["target"].ends_with("AURA") else e["pos"]
		battle.hit_circle_skill(center, r, power, magic, blow)
		battle.add_fx("ring", center, Vector2.ZERO, col, r, 0.35)
	else:
		battle.damage_enemy_skill(e, power, magic, blow, dir)
		battle.add_fx("impact", e["pos"], dir, Color("#ff5a5a") if blow else col, 34.0, 0.3)
	battle.float_text(position + Vector2(0, -34), sk["name"], col, 16)
	Audio.sfx(_skill_sfx(sid), -2.0, 0.1)
	return true


func _skill_sfx(sid: String) -> String:
	match sid:
		"3": return "power_strike_shot"
		"16": return "mortal_blow_shot"
	return "power_strike_cast"


func _update_buffs(delta: float) -> void:
	var changed := false
	for sid in buffs.keys():
		buffs[sid] -= delta
		if buffs[sid] <= 0.0:
			buffs.erase(sid)
			changed = true
	if changed:
		refresh_stats(false)


func take_damage(raw_patk: float) -> void:
	if dead or invincible:
		return
	var dmg: float = 70.0 * raw_patk / max(stats["pdef"], 1.0) * DMG_TAKEN
	if stats.has("shield") and randf() < 0.2:
		dmg *= 0.3
		battle.float_text(position + Vector2(0, -24), "Bloqueo", Color("#9ec3ff"), 15)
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
	if spr_key != "":
		draw_set_transform(Vector2(0, 2), 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, 16, Color(0, 0, 0, 0.35))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if buffs.size() > 0:
			draw_arc(Vector2.ZERO, 22, 0, TAU, 32, Color(0.55, 0.8, 1.0, 0.45), 2.0)
		var mod := Color(1, 0.55, 0.55) if hurt_flash > 0.0 else Color.WHITE
		Data.draw_sprite(self, spr_key, Vector2.ZERO, facing, anim_name, anim_t, 1.0, mod)
		return
	var bob := sin(walk) * 2.0
	draw_set_transform(Vector2(0, 14), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 14, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var body := color
	if hurt_flash > 0.0:
		body = body.lerp(Color(1, 0.3, 0.3), 0.7)
	if dead:
		body = Color(0.3, 0.3, 0.3)
	if buffs.size() > 0:
		draw_arc(Vector2(0, -2 + bob), 17, 0, TAU, 24, Color(0.55, 0.8, 1.0, 0.35), 2.0)
	draw_circle(Vector2(0, 2 + bob), 13, body.darkened(0.25))
	draw_circle(Vector2(0, -2 + bob), 11, body)
	draw_circle(Vector2(0, -14 + bob), 7, Color("#f0c9a0"))
	draw_arc(Vector2(0, -2 + bob), 11, 0, TAU, 24, UI.GOLD.darkened(0.2), 2.0)
	var ang := facing.angle()
	if swing_t > 0.0 and not is_ranged():
		ang = swing_dir.angle() + lerp(-1.1, 1.1, 1.0 - swing_t / 0.2)
	var hand := Vector2(0, -2 + bob) + Vector2.from_angle(ang) * 10.0
	var steel := Color("#dfe6ee")
	match wtype:
		"BOW", "CROSSBOW":
			draw_arc(hand, 16, ang - 1.2, ang + 1.2, 12, Color("#8a6a3a"), 3.0)
			draw_line(hand + Vector2.from_angle(ang - 1.2) * 16, hand + Vector2.from_angle(ang + 1.2) * 16, Color(1, 1, 1, 0.6), 1.0)
		"DAGGER":
			draw_line(hand, hand + Vector2.from_angle(ang) * 15.0, steel, 3.0)
		"POLE":
			draw_line(hand - Vector2.from_angle(ang) * 10, hand + Vector2.from_angle(ang) * 38.0, Color("#8a6a3a"), 3.0)
			draw_line(hand + Vector2.from_angle(ang) * 32.0, hand + Vector2.from_angle(ang) * 44.0, steel, 4.0)
		"BLUNT", "BIGBLUNT":
			draw_line(hand, hand + Vector2.from_angle(ang) * 22.0, Color("#8a6a3a"), 3.0)
			draw_circle(hand + Vector2.from_angle(ang) * 24.0, 5.0, steel)
		"FIST", "DUALFIST":
			draw_circle(hand, 5.0, steel)
		_:
			var tip := hand + Vector2.from_angle(ang) * (32.0 if wtype == "BIGSWORD" else 26.0)
			draw_line(hand, tip, steel, 4.0)
			draw_line(hand - Vector2.from_angle(ang + PI / 2) * 6, hand + Vector2.from_angle(ang + PI / 2) * 6, UI.GOLD, 3.0)
	if stats.has("shield"):
		draw_circle(Vector2(0, -2 + bob) - Vector2.from_angle(ang) * 9.0, 7.0, Color("#6a5a3a"))
