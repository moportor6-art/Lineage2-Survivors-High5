extends Control

var main: Node
var args: Dictionary = {}
var name_edit: LineEdit
var selected := "0"
## Clases base de High Five: id -> versión en que llegan ("" = jugable)
const BASE := {"0": "", "10": "0.8", "18": "0.8", "25": "0.8", "31": "0.8", "38": "0.8", "44": "0.8", "49": "0.8", "53": "0.8", "123": "0.8", "124": "0.8"}
var info: Label
var class_buttons := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.background(self)
	Audio.music("CT_Human")
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 30)
	add_child(margin)
	var v := UI.vbox(12)
	margin.add_child(v)

	v.add_child(UI.label("Creación de personaje", 34, UI.GOLD))
	var row := UI.hbox(12)
	v.add_child(row)
	row.add_child(UI.label("Nombre:", 22))
	name_edit = LineEdit.new()
	name_edit.text = "Aden"
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(300, 50)
	name_edit.add_theme_font_size_override("font_size", 22)
	row.add_child(name_edit)

	v.add_child(UI.label("Elige raza y clase base:", 20, UI.DIM))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for cid in BASE.keys():
		var c: Dictionary = Data.classes[cid]
		var playable: bool = BASE[cid] == ""
		var txt: String = "%s\n%s" % [c["name"], c["race"]]
		if not playable:
			txt = "%s\n(llega en v%s)" % [c["name"], BASE[cid]]
		var b := UI.button(txt, _select.bind(cid), 17, 72)
		b.custom_minimum_size.x = 230
		b.disabled = not playable
		grid.add_child(b)
		class_buttons[cid] = b

	info = UI.label("", 18, UI.TEXT)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(info)
	var bottom := UI.hbox(12)
	v.add_child(bottom)
	bottom.add_child(UI.button("  Volver  ", func(): main.goto("title")))
	bottom.add_child(UI.button("  Crear personaje  ", _create))
	_select(selected)


func _select(cid: String) -> void:
	selected = cid
	var c: Dictionary = Data.classes[cid]
	var t: Dictionary = c["tpl"]
	var lines: Array = ["%s · %s" % [c["name"], c["race"]]]
	lines.append("STR %d  DEX %d  CON %d  INT %d  WIT %d  MEN %d" % [t["STR"], t["DEX"], t["CON"], t["INT"], t["WIT"], t["MEN"]])
	var names: Array = []
	var seen := {}
	for s in c.get("tree", []):
		var sid := str(int(s[0]))
		if seen.has(sid) or int(s[0]) in Data.IGNORED_SKILLS or not Data.skills.has(sid):
			continue
		seen[sid] = true
		if Data.skills[sid]["name"].begins_with("Expertise") or Data.skills[sid]["name"].begins_with("Aura Bird"):
			continue
		names.append("%s (Lv %d)" % [Data.skills[sid]["name"], int(s[2])])
	lines.append("Skills: " + ", ".join(names))
	lines.append("Profesiones: Lv 20 Warrior / Human Knight / Rogue (v0.7) → Lv 40 → Lv 76")
	info.text = "\n".join(lines)
	for k in class_buttons.keys():
		class_buttons[k].modulate = Color(1, 1, 1) if k == cid else Color(0.75, 0.75, 0.75)


func _create() -> void:
	var n := name_edit.text.strip_edges()
	if n == "":
		n = "Aden"
	Data.new_character(n, selected)
	main.goto("town")
