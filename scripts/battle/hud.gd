extends CanvasLayer
## HUD de combate: barras HP/MP/XP, skills, mensajes del sistema, joystick,
## pausa y elección de bendición al subir de nivel.

const JOY_R := 70.0

var battle: Node2D
var root: Control
var font: Font
var joy_active := false
var joy_index := -1
var joy_origin := Vector2.ZERO
var joy_pos := Vector2.ZERO
var messages: Array = []
var bless_open := false
var overlay: Control = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = ThemeDB.fallback_font
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.draw.connect(_draw_hud)
	add_child(root)
	var pause := UI.button("II", _open_pause, 22, 56)
	pause.custom_minimum_size = Vector2(56, 56)
	pause.anchor_left = 1.0
	pause.anchor_right = 1.0
	pause.offset_left = -72
	pause.offset_right = -16
	pause.offset_top = 14
	pause.offset_bottom = 70
	root.add_child(pause)
	# botón de cámara: cada toque pasa al siguiente modo
	var camb := UI.button("", _cycle_camera, 22, 56)
	camb.icon = _camera_icon()
	camb.expand_icon = true
	camb.anchor_left = 1.0
	camb.anchor_right = 1.0
	camb.offset_left = -136
	camb.offset_right = -80
	camb.offset_top = 14
	camb.offset_bottom = 70
	root.add_child(camb)


var toast := ""
var toast_t := 0.0


func _cycle_camera() -> void:
	if battle.finished:
		return
	toast = "Cámara: " + battle.cycle_camera()
	toast_t = 1.4


## Icono de cámara dibujado por código (sin depender de fuentes con emoji).
func _camera_icon() -> Texture2D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var col := UI.GOLD_LIGHT
	for x in range(5, 23):
		for y in range(10, 25):
			if x == 5 or x == 22 or y == 10 or y == 24:
				img.set_pixel(x, y, col)
	for x in range(22, 29):
		for y in range(12, 23):
			if y - 12 >= (x - 22) * 0.4 and 22 - y >= (x - 22) * 0.4:
				img.set_pixel(x, y, col)
	for a in 24:
		var v := Vector2(13.5, 17) + Vector2.from_angle(a * TAU / 24.0) * 4.0
		img.set_pixel(int(v.x), int(v.y), col)
	return ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	toast_t = max(0.0, toast_t - delta)
	for m in messages:
		m["t"] += delta
	messages = messages.filter(func(m): return m["t"] < 8.0)
	root.queue_redraw()


func message(text: String, color: Color = UI.SYS) -> void:
	messages.append({"text": text, "color": color, "t": 0.0})
	if messages.size() > 6:
		messages.pop_front()


# ---------------------------------------------------------------- joystick

func _input(event: InputEvent) -> void:
	if get_tree().paused or overlay != null:
		joy_active = false
		return
	var vs := root.size
	if event is InputEventScreenTouch:
		if event.pressed and not joy_active and event.position.x < vs.x * 0.65 and event.position.y > 120:
			joy_active = true
			joy_index = event.index
			joy_origin = event.position
			joy_pos = event.position
		elif not event.pressed and event.index == joy_index:
			joy_active = false
	elif event is InputEventScreenDrag and joy_active and event.index == joy_index:
		joy_pos = event.position


func get_move_vector() -> Vector2:
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if joy_active:
		var d := joy_pos - joy_origin
		if d.length() > 8.0:
			v = d.limit_length(JOY_R) / JOY_R
	return v


# ---------------------------------------------------------------- menús

func _make_overlay() -> VBoxContainer:
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var p := UI.panel(Vector2(520, 0))
	center.add_child(p)
	var v := UI.vbox(12)
	p.add_child(v)
	return v


func _close_overlay() -> void:
	if overlay:
		overlay.queue_free()
		overlay = null
	get_tree().paused = false


func _open_pause() -> void:
	if overlay != null or battle.finished:
		return
	get_tree().paused = true
	var v := _make_overlay()
	v.add_child(UI.label("Pausa", 34, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UI.label("Lo que ganaste se conserva si te retiras.", 18, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UI.button("Continuar", _close_overlay))
	v.add_child(UI.button("Retirarse a la aldea", func():
		_close_overlay()
		battle.finish("retreat")))


func show_blessings(options: Array) -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null
	bless_open = true
	get_tree().paused = true
	var v := _make_overlay()
	v.add_child(UI.label("¡Nivel %d!" % Data.save["level"], 34, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UI.label("Elige una bendición para esta cacería", 18, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	for b in options:
		v.add_child(UI.button("%s — %s" % [b["name"], b["desc"]], _pick.bind(b), 22, 64))


func _pick(b: Dictionary) -> void:
	_close_overlay()
	bless_open = false
	battle.apply_blessing(b)


# ---------------------------------------------------------------- dibujo

func _bar(pos: Vector2, size: Vector2, frac: float, col: Color, text: String) -> void:
	root.draw_rect(Rect2(pos, size), Color(0, 0, 0, 0.7))
	root.draw_rect(Rect2(pos, Vector2(size.x * clampf(frac, 0, 1), size.y)), col)
	root.draw_rect(Rect2(pos, size), Color(0.6, 0.5, 0.3, 0.8), false, 1.0)
	_text(pos + Vector2(0, size.y - 3), text, 14, Color.WHITE, size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _text(pos: Vector2, text: String, size: int, col: Color, width: float = -1, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	root.draw_string_outline(font, pos, text, align, width, size, 4, Color(0, 0, 0, 0.9))
	root.draw_string(font, pos, text, align, width, size, col)


func _draw_hud() -> void:
	if battle == null or battle.player == null:
		return
	var vs := root.size
	var pl = battle.player
	var st: Dictionary = pl.stats

	# ficha arriba a la izquierda
	root.draw_rect(Rect2(Vector2(12, 12), Vector2(310, 104)), Color(0.05, 0.04, 0.07, 0.75))
	root.draw_rect(Rect2(Vector2(12, 12), Vector2(310, 104)), UI.GOLD.darkened(0.3), false, 1.5)
	_text(Vector2(22, 36), "Lv %d  %s" % [Data.save["level"], Data.save["name"]], 18, UI.GOLD_LIGHT)
	_bar(Vector2(22, 46), Vector2(290, 18), pl.hp / st["max_hp"], Color("#b8322a"), "%d / %d" % [pl.hp, st["max_hp"]])
	_bar(Vector2(22, 68), Vector2(290, 14), pl.mp / st["max_mp"], Color("#2a5fb8"), "%d / %d" % [pl.mp, st["max_mp"]])
	var pot := Data.icon("etc_lesser_potion_red_i00")
	if pot:
		root.draw_texture_rect(pot, Rect2(Vector2(22, 88), Vector2(22, 22)), false)
	_text(Vector2(50, 106), "x%d" % pl.potions, 16, Color("#9fe08a"))

	# tiempo y jefe
	var t := int(battle.time)
	var dur := int(battle.zone["duration"])
	_text(Vector2(0, 40), "%d:%02d" % [t / 60, t % 60], 30, Color.WHITE if t < dur else Color("#ff8a6a"), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	var boss = battle.boss
	if boss != null and not boss["dead"]:
		var w := 420.0
		_text(Vector2(0, 66), boss["name"], 16, Color("#ff9a7a"), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
		_bar(Vector2((vs.x - w) / 2.0, 72), Vector2(w, 14), boss["hp"] / boss["max_hp"], Color("#c0302a"), "")

	# adena y kills arriba a la derecha
	_text(Vector2(vs.x - 470, 36), UI.fmt(int(Data.save["adena"])), 20, UI.GOLD, 290, HORIZONTAL_ALIGNMENT_RIGHT)
	var ad := Data.icon("etc_adena_i00")
	if ad:
		root.draw_texture_rect(ad, Rect2(Vector2(vs.x - 174, 16), Vector2(24, 24)), false)
	_text(Vector2(vs.x - 470, 60), "Kills %s" % UI.fmt(battle.kills), 17, UI.TEXT, 290, HORIZONTAL_ALIGNMENT_RIGHT)

	# barra de XP abajo
	var need := float(Data.xp_to_next(Data.save["level"]))
	var frac := float(Data.save["xp"]) / need
	root.draw_rect(Rect2(Vector2(0, vs.y - 10), Vector2(vs.x, 10)), Color(0, 0, 0, 0.7))
	root.draw_rect(Rect2(Vector2(0, vs.y - 10), Vector2(vs.x * frac, 10)), Color("#c9a24a"))
	_text(Vector2(0, vs.y - 14), "XP %.2f%%" % (frac * 100.0), 14, Color.WHITE, vs.x, HORIZONTAL_ALIGNMENT_CENTER)

	# skills activas abajo a la derecha (iconos reales)
	var i := 0
	for sid in pl.skills:
		var sk: Dictionary = Data.skills[sid]
		var lvd: Dictionary = Data.skill_level_data(sid, pl.skill_lv.get(sid, 1))
		var pos := Vector2(vs.x - 84 - i * 76, vs.y - 96)
		var tex := Data.skill_icon(sid)
		if tex:
			root.draw_texture_rect(tex, Rect2(pos, Vector2(68, 68)), false)
		else:
			root.draw_rect(Rect2(pos, Vector2(68, 68)), Color(0.2, 0.2, 0.25))
			_text(pos + Vector2(0, 42), sk["name"].substr(0, 2), 22, Color.WHITE, 68, HORIZONTAL_ALIGNMENT_CENTER)
		root.draw_rect(Rect2(pos, Vector2(68, 68)), UI.GOLD, false, 2.0)
		var cd: float = pl.skill_t.get(sid, 0.0)
		if cd > 0.0:
			var full: float = max(float(lvd["reuse"]) / 1000.0, 1.0) * pl.SKILL_CD_FACTOR * (1.0 - st["cdr"])
			var k := clampf(cd / full, 0.0, 1.0)
			root.draw_rect(Rect2(pos, Vector2(68, 68 * k)), Color(0, 0, 0, 0.6))
		elif pl.mp < float(lvd["mp"]):
			root.draw_rect(Rect2(pos, Vector2(68, 68)), Color(0, 0, 0.3, 0.5))
		_text(pos + Vector2(0, 64), "%d MP" % int(lvd["mp"]), 12, Color("#9ec3ff"), 68, HORIZONTAL_ALIGNMENT_CENTER)
		i += 1
	# auto-buffs activos con su icono (arriba, bajo la ficha)
	var bx := 14.0
	for sid in pl.buffs.keys():
		var tex := Data.skill_icon(sid)
		if tex:
			root.draw_texture_rect(tex, Rect2(Vector2(bx, 124), Vector2(28, 28)), false)
			_text(Vector2(bx, 162), "%d" % int(pl.buffs[sid]), 12, Color.WHITE, 28, HORIZONTAL_ALIGNMENT_CENTER)
			bx += 32.0

	# mensajes del sistema (estilo chat de L2)
	var y := vs.y - 30
	for idx in range(messages.size() - 1, -1, -1):
		var m: Dictionary = messages[idx]
		var c: Color = m["color"]
		c.a = clampf(8.0 - m["t"], 0.0, 1.0)
		_text(Vector2(14, y), m["text"], 15, c)
		y -= 20

	# aviso del modo de cámara
	if toast_t > 0.0:
		var c := Color(1, 1, 1, clampf(toast_t, 0.0, 1.0))
		_text(Vector2(0, vs.y * 0.3), toast, 30, c, vs.x, HORIZONTAL_ALIGNMENT_CENTER)

	# joystick
	if joy_active:
		root.draw_circle(joy_origin, JOY_R, Color(1, 1, 1, 0.08))
		root.draw_arc(joy_origin, JOY_R, 0, TAU, 32, Color(1, 1, 1, 0.3), 2.0)
		var knob := joy_origin + (joy_pos - joy_origin).limit_length(JOY_R)
		root.draw_circle(knob, 26, Color(0.8, 0.65, 0.3, 0.5))
