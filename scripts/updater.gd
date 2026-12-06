extends Node
## Revisa en GitHub Releases si hay una versión nueva del juego.
## Emite update_found(version, url) cuando la última release es más nueva.

signal update_found(version: String, url: String)

var http: HTTPRequest


func _ready() -> void:
	http = HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	http.request_completed.connect(_on_done)
	var err := http.request("https://api.github.com/repos/%s/releases/latest" % Data.REPO,
		["User-Agent: L2Survivors", "Accept: application/vnd.github+json"])
	if err != OK:
		push_warning("No se pudo buscar actualizaciones")


static func is_newer(remote: String, local: String) -> bool:
	var a := remote.trim_prefix("v").split(".")
	var b := local.trim_prefix("v").split(".")
	for i in max(a.size(), b.size()):
		var x: int = a[i].to_int() if i < a.size() else 0
		var y: int = b[i].to_int() if i < b.size() else 0
		if x != y:
			return x > y
	return false


func _on_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary:
		return
	var tag: String = str(data.get("tag_name", ""))
	if tag == "" or not is_newer(tag, Data.VERSION):
		return
	var want := ".apk" if OS.get_name() == "Android" else ".exe"
	var url: String = str(data.get("html_url", ""))
	for a in data.get("assets", []):
		if str(a.get("name", "")).ends_with(want):
			url = str(a.get("browser_download_url", url))
	update_found.emit(tag.trim_prefix("v"), url)
