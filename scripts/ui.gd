class_name UI
## Ayudas para construir la interfaz por código con estilo L2 (oscuro y dorado).

const GOLD := Color("#c9a24a")
const GOLD_LIGHT := Color("#e8cf8a")
const BG := Color("#0e0f14")
const PANEL := Color(0.08, 0.07, 0.10, 0.92)
const TEXT := Color("#e6e1d3")
const DIM := Color("#8a8578")
const SYS := Color("#9fe08a")


static func label(text: String, size: int = 20, color: Color = TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 4)
	l.horizontal_alignment = align
	return l


static func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


static func button(text: String, cb: Callable, size: int = 22, min_h: int = 58) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", GOLD_LIGHT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", DIM)
	b.add_theme_stylebox_override("normal", _box(Color("#1d1a22"), GOLD.darkened(0.3)))
	b.add_theme_stylebox_override("hover", _box(Color("#2a2531"), GOLD))
	b.add_theme_stylebox_override("pressed", _box(Color("#3a3142"), GOLD_LIGHT))
	b.add_theme_stylebox_override("disabled", _box(Color("#141317"), Color("#3a3640")))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(_click)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func _click() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root.has_node("Audio"):
		tree.root.get_node("Audio").sfx("click_01", -6.0, 0.03, 0.0)


## Icono del cliente dentro de la interfaz.
static func icon_rect(tex: Texture2D, px: int = 40) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return t


## Fila: icono + texto.
static func icon_label(tex: Texture2D, text: String, size: int = 20, color: Color = TEXT, px: int = 36) -> HBoxContainer:
	var h := hbox(8)
	if tex:
		h.add_child(icon_rect(tex, px))
	var l := label(text, size, color)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h


static func panel(min_size: Vector2 = Vector2.ZERO) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = min_size
	var sb := _box(PANEL, GOLD.darkened(0.2))
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	p.add_theme_stylebox_override("panel", sb)
	return p


static func background(parent: Control, color: Color = BG) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


static func vbox(sep: int = 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func grade_color(grade: String) -> Color:
	match grade:
		"D": return Color("#7fb5ff")
		"B": return Color("#d08cff")
		"S": return Color("#ffb347")
	return TEXT


static func fmt(n: int) -> String:
	var s := str(abs(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
