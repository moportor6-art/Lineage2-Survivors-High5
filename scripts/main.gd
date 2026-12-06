extends Node
## Cambia entre pantallas: título, creación, aldea, equipo, combate y resultados.

const SCREENS := {
	"title": "res://scripts/screens/title_screen.gd",
	"create": "res://scripts/screens/create_screen.gd",
	"town": "res://scripts/screens/town_screen.gd",
	"equip": "res://scripts/screens/equip_screen.gd",
	"skills": "res://scripts/screens/skills_screen.gd",
	"worldmap": "res://scripts/screens/worldmap_screen.gd",
	"battle": "res://scripts/battle/battle.gd",
	"results": "res://scripts/screens/results_screen.gd",
}

var current: Node = null


func _ready() -> void:
	RenderingServer.set_default_clear_color(UI.BG)
	var uargs := OS.get_cmdline_user_args()
	if uargs.has("--shots"):
		_shots()
		return
	if uargs.has("--autotest"):
		var zid := "talking_island"
		for a in uargs:
			if a.begins_with("--zone="):
				zid = a.substr(7)
		_autotest(uargs.has("--invincible"), zid)
		return
	goto("title")


## Prueba automática: crea personaje, juega una cacería sola y sale.
## Uso: godot --headless -- --autotest [--invincible]
func _autotest(invincible: bool, zid: String = "talking_island") -> void:
	Data.new_character("Test", "0")
	if zid != "talking_island":
		Data.add_xp(Data.exp_total(16))
		for iid in Data.items.keys():
			if Data.items[iid]["name"] == "Falchion":
				Data.save["inventory"].append(iid)
				Data.equip(iid)
	Engine.time_scale = 8.0
	goto("battle", {"zone": zid, "autopilot": true, "invincible": invincible})
	while current != null and current.get("zone_id") != null:
		await get_tree().create_timer(5.0).timeout
		if current and current.get("time") != null:
			print("t=%d lv=%d kills=%d enemies=%d hp=%d" % [current.time, Data.save["level"], current.kills, current.enemies.size(), current.player.hp])
	print("RESULT level=%d adena=%d inv=%s equip=%s stats=%s" % [Data.save["level"], Data.save["adena"], Data.save["inventory"], Data.save["equip"], Data.save["stats"]])
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()


func goto(screen: String, args: Dictionary = {}) -> void:
	get_tree().paused = false
	if current:
		current.queue_free()
		current = null
	var s: Node = load(SCREENS[screen]).new()
	s.set("main", self)
	s.set("args", args)
	add_child(s)
	current = s


## Capturas de pantalla para revisar la interfaz (pruebas).
func _shots() -> void:
	Data.new_character("Aden", "0")
	Data.save["inventory"] += ["2", "128", "352"]
	Data.add_xp(400000)
	Data.invalidate()
	for scr in []:
		goto(scr)
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/shot_%s.png" % scr)
	for zid in ["talking_island", "ruins_of_agony"]:
		for cmode in [0, 5]:
			Data.settings["camera"] = cmode
			goto("battle", {"zone": zid, "autopilot": true, "invincible": true})
			await get_tree().create_timer(12.0).timeout
			get_viewport().get_texture().get_image().save_png("/tmp/shot_%s_%d.png" % [zid, cmode])
	Data.settings["camera"] = 0
	get_tree().quit()
