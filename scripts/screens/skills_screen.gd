extends Control
## Skills aprendidas: activas (con requisitos de arma) y pasivas con sus efectos reales.

var main: Node
var args: Dictionary = {}

const STAT_NAMES := {"pAtk": "P.Atk", "mAtk": "M.Atk", "pDef": "P.Def", "mDef": "M.Def", "maxHp": "HP máx.",
	"maxMp": "MP máx.", "pAtkSpd": "Vel. ataque", "mAtkSpd": "Vel. casteo", "rCrit": "Crítico",
	"cAtk": "Daño crítico", "runSpd": "Velocidad", "regHp": "Regen. HP", "regMp": "Regen. MP",
	"rEvas": "Evasión", "accCombat": "Precisión", "sDef": "Escudo", "rShld": "Bloqueo"}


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
	top.add_child(UI.label("Skills y pasivas", 32, UI.GOLD))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var body := UI.vbox(8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)

	var ls := Data.learned_skills()
	var wt := Data.weapon_type()
	body.add_child(UI.label("Activas (se lanzan solas)", 24, UI.GOLD))
	var any := false
	for sid in ls.keys():
		var sk: Dictionary = Data.skills[sid]
		if sk["op"] == "P" or sk["name"].begins_with("Expertise"):
			continue
		any = true
		var lvd := Data.skill_level_data(sid, ls[sid])
		var req: Array = sk.get("weapon", [])
		var usable := req.is_empty() or req.has(wt)
		var txt := "%s Lv %d · %d MP · recarga %.1fs" % [sk["name"], ls[sid], lvd["mp"], float(lvd["reuse"]) / 1000.0]
		if lvd["power"] > 0:
			txt += " · poder %d" % lvd["power"]
		if not req.is_empty():
			txt += " · arma: " + ", ".join(req)
		body.add_child(UI.icon_label(Data.skill_icon(sid), txt, 18, UI.TEXT if usable else UI.DIM, 36))
	if not any:
		body.add_child(UI.label("Aún no tienes skills activas.", 18, UI.DIM))

	body.add_child(UI.label("Pasivas (siempre activas)", 24, UI.GOLD))
	for sid in Data.passive_skills():
		var sk: Dictionary = Data.skills[sid]
		if sk["name"].begins_with("Expertise"):
			continue
		var lvd := Data.skill_level_data(sid, ls[sid])
		var parts: Array = []
		for m in lvd["mods"]:
			var n: String = STAT_NAMES.get(m[0], m[0])
			var v := float(m[2]) if m[2] != null else 0.0
			var cond: String = (" con " + "/".join(m[3])) if m[3].size() > 0 else ""
			match m[1]:
				"mul": parts.append("%s %+d%%%s" % [n, roundi((v - 1.0) * 100.0), cond])
				"add": parts.append("%s +%s%s" % [n, str(v), cond])
				"sub": parts.append("%s -%s%s" % [n, str(v), cond])
		if parts.is_empty():
			parts.append("efecto especial")
		body.add_child(UI.icon_label(Data.skill_icon(sid), "%s Lv %d · %s" % [sk["name"], ls[sid], ", ".join(parts)], 17, UI.TEXT, 36))
