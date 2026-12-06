extends Control
## Aldea (hub): info del personaje y acceso a zona, equipo y NPCs.

var main: Node
var args: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.background(self, Color("#12141a"))
	Audio.music("NT_Speaking")
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var root := UI.vbox(14)
	margin.add_child(root)
	root.add_child(UI.label("Aldea de la Isla Parlante", 34, UI.GOLD))
	if Data.migrated_from != "":
		root.add_child(UI.label("v%s: el juego ahora usa los datos reales de High Five. Tu personaje conserva nombre, nivel (máx. 20) y adena, con equipo inicial nuevo." % Data.VERSION, 16, UI.SYS))
		Data.migrated_from = ""

	var cols := UI.hbox(24)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(cols)

	# --- ficha del personaje
	var p := UI.panel(Vector2(460, 0))
	cols.add_child(p)
	var info := UI.vbox(6)
	p.add_child(info)
	var s: Dictionary = Data.save
	var st: Dictionary = Data.compute_stats()
	var c: Dictionary = Data.classes[s["class_id"]]
	info.add_child(UI.label(s["name"], 30, UI.GOLD_LIGHT))
	info.add_child(UI.label("%s · %s" % [c["name"], c["race"]], 20, UI.DIM))
	info.add_child(UI.label("Nivel %d" % s["level"], 24))
	var pct := 100.0 * float(s["xp"]) / float(Data.xp_to_next(s["level"]))
	info.add_child(UI.label("XP %.2f%%" % pct, 18, UI.DIM))
	var bar := ProgressBar.new()
	bar.max_value = 100
	bar.value = pct
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	info.add_child(bar)
	info.add_child(UI.icon_label(Data.icon("etc_adena_i00"), "Adena: %s" % UI.fmt(s["adena"]), 22, UI.GOLD, 28))
	info.add_child(UI.label("HP %d   MP %d" % [st["max_hp"], st["max_mp"]], 19))
	info.add_child(UI.label("P.Atk %d   M.Atk %d   Vel.Atk %d" % [st["patk"], st["matk"], st["atk_spd"]], 17))
	info.add_child(UI.label("P.Def %d   M.Def %d   Crítico %d" % [st["pdef"], st["mdef"], st["crit"] / 10.0], 17))
	var wid: String = s["equip"].get("weapon", "")
	if Data.items.has(wid):
		info.add_child(UI.icon_label(Data.item_icon(wid), "%s [%s]" % [Data.items[wid]["name"], Data.items[wid]["grade"]], 18, UI.grade_color(Data.items[wid]["grade"]), 32))
	var ls := Data.learned_skills()
	for group in [["Activas", Data.active_skills()], ["Pasivas", Data.passive_skills()]]:
		var skrow := UI.hbox(6)
		skrow.add_child(UI.label(group[0] + ":", 15, UI.DIM))
		for sid in group[1]:
			if Data.skills[sid]["name"].begins_with("Expertise"):
				continue
			var ic := UI.icon_rect(Data.skill_icon(sid), 30)
			ic.tooltip_text = "%s Lv %d" % [Data.skills[sid]["name"], ls[sid]]
			skrow.add_child(ic)
		info.add_child(skrow)
	var stats: Dictionary = s["stats"]
	info.add_child(UI.label("Cacerías %d · Victorias %d · Muertes %d · Kills %s" % [stats["runs"], stats["victories"], stats["deaths"], UI.fmt(int(stats["kills"]))], 15, UI.DIM))

	# --- NPCs
	var npcs := UI.vbox(12)
	npcs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(npcs)
	npcs.add_child(UI.button("Ir a cazar: Isla Parlante (10 min)", func(): main.goto("battle", {"zone": "talking_island"}), 24, 70))
	npcs.add_child(UI.button("Equipo e inventario", func(): main.goto("equip")))
	npcs.add_child(UI.button("Skills y pasivas", func(): main.goto("skills")))
	var buffer := UI.button("Buffer · buffs permanentes por nivel (v0.6)", Callable())
	buffer.disabled = true
	npcs.add_child(buffer)
	var smith := UI.button("Herrero · Enchant de armas y armaduras (v0.6)", Callable())
	smith.disabled = true
	npcs.add_child(smith)
	var shop := UI.button("Tienda · pociones y Soulshots (v0.6)", Callable())
	shop.disabled = true
	npcs.add_child(shop)
	var master := UI.button("Maestro de clase · 1ª profesión Lv 20 (v0.7)", Callable())
	master.disabled = true
	npcs.add_child(master)
	npcs.add_child(UI.button("Menú principal", func(): main.goto("title")))
