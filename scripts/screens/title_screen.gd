extends Control

var main: Node
var args: Dictionary = {}
var confirm_delete := false
var new_btn: Button


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	UI.background(self)
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	add_child(center)
	var v := UI.vbox(14)
	v.custom_minimum_size = Vector2(460, 0)
	center.add_child(v)

	v.add_child(UI.label("LINEAGE II", 64, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UI.label("S U R V I V O R S", 30, UI.GOLD_LIGHT, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UI.label("Crónica High Five · v" + Data.VERSION, 18, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 24)
	v.add_child(sp)

	if Data.save.get("has_char", false):
		var s: Dictionary = Data.save
		var cname: String = Data.classes.get(s["class_id"], {}).get("name", "?")
		v.add_child(UI.button("Continuar · %s (%s Lv %d)" % [s["name"], cname, s["level"]], func(): main.goto("town")))
		new_btn = UI.button("Nuevo personaje (borra el actual)", _on_new)
		v.add_child(new_btn)
	else:
		v.add_child(UI.button("Nuevo personaje", func(): main.goto("create")))

	if OS.get_name() != "Android" and OS.get_name() != "iOS":
		v.add_child(UI.button("Salir", func(): get_tree().quit()))

	var foot := UI.label("Fangame sin fines de lucro. Lineage II es marca de NCSoft.", 14, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(foot)


func _on_new() -> void:
	if not confirm_delete:
		confirm_delete = true
		new_btn.text = "¿Seguro? Toca otra vez para borrar"
		return
	Data.delete_character()
	main.goto("create")
