extends Node
## Cambia entre pantallas: título, creación, aldea, equipo, combate y resultados.

const SCREENS := {
	"title": "res://scripts/screens/title_screen.gd",
	"create": "res://scripts/screens/create_screen.gd",
	"town": "res://scripts/screens/town_screen.gd",
	"equip": "res://scripts/screens/equip_screen.gd",
	"skills": "res://scripts/screens/skills_screen.gd",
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
		_autotest(uargs.has("--invincible"))
		return
	goto("title")


## Prueba automática: crea personaje, juega una cacería sola y sale.
## Uso: godot --headless -- --autotest [--invincible]
func _autotest(invincible: bool) -> void:
	Data.new_character("Test", "0")
	Engine.time_scale = 8.0
	goto("battle", {"zone": "talking_island", "autopilot": true, "invincible": invincible})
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
	for scr in ["title", "town", "equip", "skills", "create"]:
		goto(scr)
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/shot_%s.png" % scr)
	goto("battle", {"zone": "talking_island", "autopilot": true, "invincible": true})
	current.player.refresh_stats(true)
	await get_tree().create_timer(20.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/shot_battle.png")
	get_tree().quit()
