extends Control
## Resumen al terminar una cacería.

var main: Node
var args: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.background(self)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var p := UI.panel(Vector2(560, 0))
	center.add_child(p)
	var v := UI.vbox(10)
	p.add_child(v)
	var outcome: String = args.get("outcome", "retreat")
	var title := "Retirada"
	var col := UI.GOLD_LIGHT
	if outcome == "victory":
		title = "¡Victoria!"
		col = UI.GOLD
	elif outcome == "death":
		title = "Has muerto"
		col = Color("#ff6b5a")
	v.add_child(UI.label(title, 44, col, HORIZONTAL_ALIGNMENT_CENTER))
	var t := int(args.get("time", 0))
	v.add_child(UI.label("Tiempo: %d:%02d" % [t / 60, t % 60], 22))
	v.add_child(UI.label("Monstruos derrotados: %s" % UI.fmt(int(args.get("kills", 0))), 22))
	v.add_child(UI.label("XP obtenida: %s" % UI.fmt(int(args.get("xp", 0))), 22))
	if int(args.get("levels", 0)) > 0:
		v.add_child(UI.label("Niveles subidos: +%d (ahora Lv %d)" % [args["levels"], Data.save["level"]], 22, UI.SYS))
	v.add_child(UI.icon_label(Data.icon("etc_adena_i00"), "Adena: +%s" % UI.fmt(int(args.get("adena", 0))), 22, UI.GOLD, 28))
	if outcome == "victory":
		v.add_child(UI.label("Bono de victoria incluido", 16, UI.DIM))
	if int(args.get("xp_lost", 0)) > 0:
		v.add_child(UI.label("Penalización de muerte: -%s XP" % UI.fmt(int(args["xp_lost"])), 18, Color("#ff8a7a")))
	var found: Array = args.get("items", [])
	if found.size() > 0:
		v.add_child(UI.label("Objetos encontrados:", 22, UI.GOLD))
		for iid in found:
			v.add_child(UI.icon_label(Data.item_icon(iid), "[%s] %s" % [Data.items[iid]["grade"], Data.items[iid]["name"]], 20, UI.grade_color(Data.items[iid]["grade"]), 32))
	v.add_child(UI.button("Volver a la aldea", func(): main.goto("town")))
