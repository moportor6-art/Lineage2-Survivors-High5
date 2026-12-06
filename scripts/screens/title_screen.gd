extends Control

var main: Node
var args: Dictionary = {}
var confirm_delete := false
var new_btn: Button
var update_box: VBoxContainer
var music_btn: Button
var sfx_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.background(self)
	Audio.music("S_Theme")
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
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

	var opts := UI.hbox(10)
	music_btn = UI.button("", _toggle.bind("music"), 18, 48)
	sfx_btn = UI.button("", _toggle.bind("sfx"), 18, 48)
	music_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opts.add_child(music_btn)
	opts.add_child(sfx_btn)
	v.add_child(opts)
	_update_toggle_text()

	update_box = UI.vbox(6)
	v.add_child(update_box)
	var up = load("res://scripts/updater.gd").new()
	up.update_found.connect(_on_update)
	add_child(up)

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


func _toggle(key: String) -> void:
	Data.settings[key] = not Data.settings.get(key, true)
	Data.save_settings()
	_update_toggle_text()
	if key == "music":
		Audio.refresh_music()


func _update_toggle_text() -> void:
	music_btn.text = "Música: " + ("Sí" if Data.settings.get("music", true) else "No")
	sfx_btn.text = "Sonidos: " + ("Sí" if Data.settings.get("sfx", true) else "No")


func _on_update(version: String, url: String) -> void:
	update_box.add_child(UI.label("¡Hay una versión nueva: v%s!" % version, 20, UI.SYS, HORIZONTAL_ALIGNMENT_CENTER))
	update_box.add_child(UI.button("Descargar e instalar v%s" % version, func(): OS.shell_open(url)))
