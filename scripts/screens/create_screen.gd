extends Control

var main: Node
var args: Dictionary = {}
var name_edit: LineEdit
var selected := "human_fighter"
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
	for cid in Data.classes.keys():
		var c: Dictionary = Data.classes[cid]
		var txt: String = "%s\n%s" % [c["name"], c["race"]]
		if not c.get("playable", false):
			txt = "%s\n(llega en v%s)" % [c["name"], c.get("version", "?")]
		var b := UI.button(txt, _select.bind(cid), 17, 72)
		b.custom_minimum_size.x = 230
		b.disabled = not c.get("playable", false)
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
	var lines: Array = ["%s · %s" % [c["name"], c["race"]]]
	var skill_names: Array = []
	for sid in c.get("skills", []):
		skill_names.append("%s (Lv %d)" % [Data.skills[sid]["name"], int(Data.skills[sid]["unlock"])])
	lines.append("Skills: " + ", ".join(skill_names))
	lines.append("Profesiones: Lv 20 Warrior / Knight / Rogue (v0.4) → Lv 40 → Lv 76")
	info.text = "\n".join(lines)
	for k in class_buttons.keys():
		class_buttons[k].modulate = Color(1, 1, 1) if k == cid else Color(0.75, 0.75, 0.75)


func _create() -> void:
	var n := name_edit.text.strip_edges()
	if n == "":
		n = "Aden"
	Data.new_character(n, selected)
	main.goto("town")
