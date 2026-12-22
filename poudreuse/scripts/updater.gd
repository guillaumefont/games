class_name Updater
extends Node
## The map's update button, as in Zinc (Guillaume, 2026-12-20: "add such a button").
## CHECK FOR UPDATES asks update.json (as boot.gd does at launch) and says what it found; only
## then does the button become UPDATE TO BUILD n, which installs it: a game pack for this app
## restarts the app (the launch check then downloads and loads it), a newer app (new shell)
## opens the APK download, the web page reloads. Never in store builds.

signal changed                  # label or note changed

var note := ""
var checking := false
var found := {}                 # a newer build the last check found, waiting for UPDATE
var before_restart := Callable()   # called before the app restarts (saves)


static func available() -> bool:
	return not OS.has_feature("store")


func label() -> String:
	if checking:
		return "CHECKING…"
	if not found.is_empty():
		return "UPDATE TO BUILD %d" % int(found.build)
	return "CHECK FOR UPDATES"


## The build number running now: a downloaded game pack's, else the APK's own.
static func running_build() -> int:
	var id := str(ProjectSettings.get_setting("application/config/version", ""))
	var n := id.get_slice(" ", 0).substr(1)
	var own := int(ProjectSettings.get_setting("poudreuse/build", 0))
	return maxi(own, int(n) if id.begins_with("b") and n.is_valid_int() else 0)


func tap() -> void:
	if checking:
		return
	if found.is_empty():
		await check()
	else:
		install()


## Looks for a newer build and reports it; installs nothing.
func check() -> void:
	var base := str(ProjectSettings.get_setting("poudreuse/update_url", ""))
	var fallback := str(ProjectSettings.get_setting("poudreuse/update_fallback_url", ""))
	if base == "":
		_note("This build has no update source (built outside CI).")
		return
	checking = true
	_note("Checking for updates…")
	var remote := await _fetch(base)
	if remote.is_empty() and fallback != "" and fallback != base:
		remote = await _fetch(fallback)
	checking = false
	found = {}
	if remote.is_empty():
		_note("Can't reach the update server. Check the connection and try again.")
	elif int(remote.get("build", 0)) <= running_build():
		_note("Up to date: build %d is the latest." % running_build())
	else:
		found = remote
		_note("Build %d is available (you have %d)." % [int(remote.build), running_build()]
			+ ("" if OS.has_feature("web") or same_shell(remote) else " It needs a new app download."))


func install() -> void:
	var latest := int(found.get("build", 0))
	if OS.has_feature("web"):
		_note("Reloading into build %d…" % latest)
		JavaScriptBridge.eval("location.reload()")
	elif same_shell(found):
		_note("Restarting to install build %d…" % latest)
		if before_restart.is_valid():
			before_restart.call()
		await get_tree().create_timer(0.8).timeout
		OS.set_restart_on_exit(true)
		get_tree().quit()
	else:
		_note("Downloading build %d; open the file to install it." % latest)
		OS.shell_open(str(found._base) + str(found.get("apk", "poudreuse.apk")) + "?b=%d" % latest)


static func same_shell(remote: Dictionary) -> bool:
	var shell := str(ProjectSettings.get_setting("poudreuse/shell", ""))
	return shell != "" and str(remote.get("shell", "")) == shell


func _note(t: String) -> void:
	note = t
	changed.emit()


## update.json from `base`, with `_base` added; {} on any failure. Same request as boot.gd.
func _fetch(base: String) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 6.0
	add_child(http)
	if http.request(base + "update.json?t=%d" % int(Time.get_unix_time_from_system())) != OK:
		http.queue_free()
		return {}
	var r: Array = await http.request_completed
	http.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		return {}
	var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	if not (d is Dictionary) or not d.has("build"):
		return {}
	d["_base"] = base
	return d
