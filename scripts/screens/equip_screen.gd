extends Control
## Equipo actual e inventario.

var main: Node
var args: Dictionary = {}
var body: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	UI.background(self, Color("#12141a"))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var root := UI.vbox(12)
	margin.add_child(root)
	var top := UI.hbox(12)
	root.add_child(top)
	top.add_child(UI.button("  ← Volver  ", func(): main.goto("town")))
	top.add_child(UI.label("Equipo e inventario", 32, UI.GOLD))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	body = UI.vbox(8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	_refresh()


func _item_text(iid: String) -> String:
	var it: Dictionary = Data.items[iid]
	var stat := ""
	if it["slot"] == "weapon":
		stat = "%s · P.Atk %d · M.Atk %d · Vel %d" % [WTYPE.get(it["wtype"], it["wtype"]), it["patk"], it["matk"], it["spd"]]
	elif it["slot"] == "shield":
		stat = "Escudo %d" % it.get("shield", 0)
	elif it.get("mdef", 0) > 0:
		stat = "M.Def %d" % it["mdef"]
	else:
		stat = "%sP.Def %d" % [ATYPE.get(it.get("atype", ""), ""), it["pdef"]]
	return "[%s] %s · %s" % [it["grade"], it["name"], stat]


const WTYPE := {"SWORD": "Espada", "BLUNT": "Contundente", "DAGGER": "Daga", "BOW": "Arco", "POLE": "Lanza",
	"BIGSWORD": "Espada 2M", "BIGBLUNT": "Contundente 2M", "DUAL": "Duales", "DUALFIST": "Puños", "FIST": "Puños",
	"RAPIER": "Estoque", "ANCIENTSWORD": "Espada antigua", "CROSSBOW": "Ballesta", "DUALDAGGER": "Dagas duales"}
const ATYPE := {"HEAVY": "Pesada · ", "LIGHT": "Ligera · ", "MAGIC": "Túnica · "}


func _refresh() -> void:
	for ch in body.get_children():
		ch.queue_free()
	var st: Dictionary = Data.compute_stats()
	body.add_child(UI.label("Nivel %d · P.Atk %d · M.Atk %d · P.Def %d · M.Def %d · Vel.Atk %d" % [Data.save["level"], st["patk"], st["matk"], st["pdef"], st["mdef"], st["atk_spd"]], 20, UI.GOLD_LIGHT))
	body.add_child(UI.label("El tipo de arma cambia tu ataque y tus skills: espada/contundente → Power Strike, daga → Mortal Blow, arco → Power Shot.", 15, UI.DIM))
	body.add_child(UI.label("Equipado", 24, UI.GOLD))
	for slot in Data.SLOTS:
		var iid: String = Data.save["equip"].get(slot, "")
		if iid == "" and slot in ["ear2", "finger2", "shield", "neck", "ear1", "finger1"]:
			continue
		var txt: String = "%s: %s" % [Data.SLOT_NAMES[slot], _item_text(iid) if Data.items.has(iid) else "—"]
		var col: Color = UI.grade_color(Data.items[iid]["grade"]) if Data.items.has(iid) else UI.DIM
		body.add_child(UI.icon_label(Data.item_icon(iid), txt, 20, col, 36))

	body.add_child(UI.label("Inventario", 24, UI.GOLD))
	var inv: Array = Data.save["inventory"]
	if inv.is_empty():
		body.add_child(UI.label("Vacío. Los monstruos sueltan equipo NG, D (Lv 20), B (Lv 52) y S (Lv 76).", 18, UI.DIM))
	for i in inv.size():
		var iid: String = inv[i]
		if not Data.items.has(iid):
			continue
		var row := UI.hbox(10)
		body.add_child(row)
		var l := UI.icon_label(Data.item_icon(iid), _item_text(iid), 20, UI.grade_color(Data.items[iid]["grade"]), 36)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var b := UI.button("Equipar", _equip.bind(iid), 18, 46)
		if not Data.can_equip(iid):
			b.text = "Lv %d" % Data.GRADE_LEVEL[Data.items[iid]["grade"]]
			b.disabled = true
		row.add_child(b)
		var sell_price := _sell_price(iid)
		row.add_child(UI.button("Vender %s" % UI.fmt(sell_price), _sell.bind(i), 18, 46))


func _sell_price(iid: String) -> int:
	return max(1, int(Data.items[iid]["price"]) / 20)


func _equip(iid: String) -> void:
	Data.equip(iid)
	_refresh()


func _sell(idx: int) -> void:
	var inv: Array = Data.save["inventory"]
	if idx < 0 or idx >= inv.size():
		return
	var iid: String = inv[idx]
	inv.remove_at(idx)
	Data.save["adena"] += _sell_price(iid)
	Data.save_game()
	_refresh()
