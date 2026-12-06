extends Control
## Mapa del mundo real de Aden (L2_RadarMap del cliente) para elegir zona de caza.

var main: Node
var args: Dictionary = {}

## Zonas que llegarán después: nombre, x, y del mundo de L2 y versión.
const FUTURE := [
	["Cruma Tower", 17192, 114178, "0.9"],
	["Dragon Valley", 73024, 118485, "0.9"],
	["Antharas' Lair", 181323, 114850, "2.0"],
	["Forge of the Gods", 169000, -116000, "1.0"],
]

var map_rect: TextureRect
var info_name: Label
var info_desc: Label
var info_lv: Label
var hunt_btn: Button
var selected := ""
var map_scale := 1.0
var markers := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.background(self, Color("#0b0d12"))
	Audio.music("NT_Speaking")
	var tex: Texture2D = load("res://assets/world/world_map.jpg")
	var vs := get_viewport_rect().size
	map_scale = vs.y / float(tex.get_height())
	map_rect = TextureRect.new()
	map_rect.texture = tex
	map_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_rect.stretch_mode = TextureRect.STRETCH_SCALE
	map_rect.size = Vector2(tex.get_width(), tex.get_height()) * map_scale
	map_rect.position = Vector2.ZERO
	add_child(map_rect)

	for zid in Data.zones.keys():
		var z: Dictionary = Data.zones[zid]
		var wz: Dictionary = Data.world["zones"].get(z.get("terrain", ""), {})
		if wz.is_empty():
			continue
		_marker(zid, z["name"], Vector2(wz["map"][0], wz["map"][1]) * map_scale, true)
	for f in FUTURE:
		_marker("", "%s (v%s)" % [f[0], f[3]], _world_to_map(f[1], f[2]), false)

	# panel de información
	var panel := UI.panel(Vector2(vs.x - map_rect.size.x - 40, 0))
	panel.position = Vector2(map_rect.size.x + 20, 20)
	panel.size = Vector2(vs.x - map_rect.size.x - 40, vs.y - 40)
	add_child(panel)
	var v := UI.vbox(12)
	panel.add_child(v)
	v.add_child(UI.label("Mapa de Aden", 30, UI.GOLD))
	v.add_child(UI.label("Toca una zona del mapa para ver sus datos.", 16, UI.DIM))
	info_name = UI.label("", 26, UI.GOLD_LIGHT)
	v.add_child(info_name)
	info_lv = UI.label("", 18, UI.TEXT)
	v.add_child(info_lv)
	info_desc = UI.label("", 17, UI.TEXT)
	info_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	info_desc.custom_minimum_size = Vector2(300, 0)
	v.add_child(info_desc)
	hunt_btn = UI.button("Cazar aquí (10 min)", _hunt, 24, 70)
	hunt_btn.disabled = true
	v.add_child(hunt_btn)
	v.add_child(UI.button("← Volver a la aldea", func(): main.goto("town")))
	_select(_recommended())


func _world_to_map(x: float, y: float) -> Vector2:
	var w: Dictionary = Data.world
	var px: float = ((x / 32768.0 + w["offset"][0]) * w["px_per_tile"] - w["crop"][0]) * w["scale"]
	var py: float = ((y / 32768.0 + w["offset"][1]) * w["px_per_tile"] - w["crop"][1]) * w["scale"]
	return Vector2(px, py) * map_scale


func _marker(zid: String, text: String, pos: Vector2, active: bool) -> void:
	var b := Button.new()
	b.text = "  " + text
	b.flat = true
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", UI.GOLD_LIGHT if active else UI.DIM)
	b.add_theme_color_override("font_outline_color", Color.BLACK)
	b.add_theme_constant_override("outline_size", 6)
	b.position = pos - Vector2(12, 18)
	b.disabled = not active
	if active:
		b.pressed.connect(_select.bind(zid))
	b.draw.connect(func():
		var c := Color("#ffd25a") if (active and zid == selected) else (Color("#c9a24a") if active else Color(0.5, 0.5, 0.5))
		b.draw_circle(Vector2(12, 18), 9.0, Color(0, 0, 0, 0.6))
		b.draw_circle(Vector2(12, 18), 6.0, c))
	add_child(b)
	if zid != "":
		markers[zid] = b


func _recommended() -> String:
	var lv := int(Data.save["level"])
	var best := "talking_island"
	for zid in Data.zones.keys():
		var r: Array = Data.zones[zid].get("levels", [1, 99])
		if lv >= int(r[0]):
			best = zid
	return best


func _select(zid: String) -> void:
	selected = zid
	var z: Dictionary = Data.zones[zid]
	var r: Array = z.get("levels", [1, 99])
	info_name.text = z["name"]
	var lv := int(Data.save["level"])
	var hint := "Recomendada para ti" if lv >= int(r[0]) and lv <= int(r[1]) + 5 else ("Peligrosa para tu nivel" if lv < int(r[0]) else "Los monstruos subirán a tu nivel")
	info_lv.text = "Niveles %d–%d · %s" % [r[0], r[1], hint]
	info_desc.text = z.get("desc", "")
	hunt_btn.disabled = false
	for k in markers.keys():
		markers[k].queue_redraw()


func _hunt() -> void:
	if selected != "":
		main.goto("battle", {"zone": selected})
