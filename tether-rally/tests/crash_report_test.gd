# In-app crash report (Guillaume, 2026-12-14: the games crash "quite frequently" on opening, and
# he would rather copy a log in the app than take an Android bug report). Android's tombstone
# (a protobuf) reads as text with the signal, the crashing thread's frames and the last log
# lines; the home page offers an uncopied crash on a slip, on screen and tappable on a phone,
# and a copied crash is not offered again.
#   godot --headless --path . --script tests/crash_report_test.gd
extends SceneTree

const CrashReport = preload("res://scripts/crash_report.gd")

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func _slip(menu) -> Button:
	for c in menu.body.get_children():
		if c.has_meta("crash_slip") and not c.is_queued_for_deletion():
			return c
	return null

func mouse(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = pos
	e.global_position = pos
	root.push_input(e, true)

func tap(pos: Vector2) -> void:
	mouse(pos, true)
	await frames(1)
	mouse(pos, false)
	await frames(3)

func frames(n := 2) -> void:
	for i in n:
		await process_frame

# ---- a tiny protobuf writer, enough to build a tombstone
static func varint(v: int) -> PackedByteArray:
	var o := PackedByteArray()
	while true:
		var b := v & 0x7f
		v = (v >> 7) & 0x01ffffffffffffff
		if v == 0:
			o.append(b)
			return o
		o.append(b | 0x80)
	return o

static func num(field: int, v: int) -> PackedByteArray:
	return varint(field << 3) + varint(v)

static func msg(field: int, body: PackedByteArray) -> PackedByteArray:
	return varint((field << 3) | 2) + varint(body.size()) + body

static func txt(field: int, s: String) -> PackedByteArray:
	return msg(field, s.to_utf8_buffer())

static func fake_tombstone() -> PackedByteArray:
	var frame := func(pc: int, file: String, fn: String, off: int) -> PackedByteArray:
		return num(1, pc) + num(2, pc + 0x7000000000) + txt(4, fn) + num(5, off) + txt(6, file)
	var crashing := num(1, 4242) + txt(2, "VkThread") \
		+ msg(4, frame.call(0x1234, "/vendor/lib64/hw/vulkan.powervr.so", "IMG_vkCreatePipelineCache", 828)) \
		+ msg(4, frame.call(0xabcd, "/data/app/x/lib/arm64/libgodot_android.so", "RenderingDeviceDriverVulkan::pipeline_cache_create", 96))
	var other := num(1, 4200) + txt(2, "main")
	var log1 := txt(1, "12-14 19:00:01.250") + num(4, 4) + txt(5, "godot") + txt(6, "Godot Engine v4.7.2.stable")
	var log2 := txt(1, "12-14 19:00:01.300") + num(4, 6) + txt(5, "godot") + txt(6, "ERROR: something odd\n")
	var t := num(1, 1) + txt(2, "google/frankel/frankel:16/BD1A/1:user/release-keys") + num(5, 4200) + num(6, 4242) \
		+ txt(9, "io.github.guillaumefont.tetherracing") + num(20, 2) \
		+ msg(10, num(1, 11) + txt(2, "SIGSEGV") + num(3, 1) + txt(4, "SEGV_MAPERR") + num(8, 1) + num(9, 0x28)) \
		+ msg(15, txt(1, "null pointer dereference")) \
		+ msg(16, num(1, 4200) + msg(2, other)) + msg(16, num(1, 4242) + msg(2, crashing)) \
		+ msg(18, txt(1, "main") + msg(2, log1) + msg(2, log2))
	return t

func _init() -> void:
	preload("res://scripts/settings.gd")._load().set_value("options", "tutorial_done", true)
	DirAccess.remove_absolute(CrashReport.SEEN)

	# ---- the tombstone as text
	var lines := CrashReport.tombstone_text(fake_tombstone())
	var text := "\n".join(lines)
	print(text)
	check(text.contains("signal 11 (SIGSEGV), code 1 (SEGV_MAPERR), fault addr 0x28"), "signal, code and fault address")
	check(text.contains("cause: null pointer dereference"), "cause")
	check(text.contains("Crashing thread 4242 \"VkThread\""), "crashing thread picked by tid")
	check(text.contains("#00 pc 0000000000001234  /vendor/lib64/hw/vulkan.powervr.so (IMG_vkCreatePipelineCache+828)"), "first frame: library and function")
	check(text.contains("#01 pc") and text.contains("libgodot_android.so"), "second frame")
	check(text.contains("Other threads: 4200 main"), "other threads named")
	check(text.contains("I/godot: Godot Engine v4.7.2.stable") and text.contains("E/godot: ERROR: something odd"), "last log lines with priority")
	check(text.contains("io.github.guillaumefont.tetherracing"), "command line")
	# damaged data never hangs or throws
	var cut := fake_tombstone().slice(0, 57)
	check(CrashReport.tombstone_text(cut).size() > 0, "a cut tombstone still reads")
	check(CrashReport.tombstone_text(PackedByteArray([0xff, 0xff, 0xff])).size() > 0, "garbage reads as nothing")

	# ---- the whole report
	var exits := [
		{ "ts": 1765738801000, "reason": 5, "status": 11, "description": "crash", "importance": 100, "pss_kb": 300000, "rss_kb": 0, "newest_crash": true },
		{ "ts": 1765738000000, "reason": 10, "status": 0, "description": "", "importance": 400, "pss_kb": 0, "rss_kb": 0 },
	]
	var rep := CrashReport.compose({ "maker": "Google", "model": "Pixel 10 Pro", "soc": "Tensor G5", "android": "16", "sdk": 36 },
		exits, exits[0], fake_tombstone())
	check(rep.begins_with("Tether Rally crash report"), "report title")
	check(rep.contains("phone: Google Pixel 10 Pro (Tensor G5), Android 16 (SDK 36)"), "phone line")
	check(rep.contains("crash (native)  status 11") and rep.contains("<- this report"), "exit list marks the crash")
	check(rep.contains("user requested"), "other exits named")
	check(rep.contains("IMG_vkCreatePipelineCache"), "backtrace in the report")
	var anr := CrashReport.compose({}, [{ "ts": 1, "reason": 6, "status": 0, "description": "", "importance": 100, "pss_kb": 0, "rss_kb": 0, "newest_crash": true }],
		{ "ts": 1, "reason": 6 }, "\"main\" prio=5\n  at Foo.bar".to_utf8_buffer())
	check(anr.contains("ANR") and anr.contains("at Foo.bar"), "ANR trace as text")

	# ---- off Android nothing is read
	check(CrashReport.gather().is_empty(), "nothing to read off Android")

	# ---- seen / pending
	CrashReport._looked = true
	CrashReport._cache = { "ts": 5000, "text": rep }
	check(not CrashReport.pending().is_empty(), "an uncopied crash is pending")
	CrashReport.mark_seen(5000)
	check(CrashReport.pending().is_empty(), "copied: not offered again")
	CrashReport._cache = { "ts": 6000, "text": rep }
	check(not CrashReport.pending().is_empty(), "a newer crash is offered")

	# ---- the home slip, on a phone both ways round
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	var ui = main.ui
	var menu = ui.menu
	ui.loading.visible = false
	ui._uh = 450
	for sz in [Vector2i(2410, 1080), Vector2i(1080, 2410)]:
		DirAccess.remove_absolute(CrashReport.SEEN)
		root.size = sz
		await frames(4)
		menu.show_home()
		await create_timer(1.0).timeout   # the page lands
		await frames(2)
		var slip: Button = _slip(menu)
		check(slip != null, "%s: crash slip on the home page" % sz)
		if slip == null:
			continue
		var r := slip.get_global_rect()
		check(root.get_visible_rect().encloses(r), "%s: slip on screen %s" % [sz, r])
		for c in [menu._page, menu._tabs] + menu.body.get_children().filter(func(c): return c.has_meta("update_slip")):
			if c is Control and c.visible:
				check(not c.get_global_rect().intersects(r), "%s: slip clear of %s" % [sz, c.name])
		await tap(r.get_center())
		check(CrashReport.seen_ts() == 6000, "%s: a tap copies it and marks the crash seen" % sz)
		menu.show_home()
		await frames(3)
		check(_slip(menu) == null, "%s: no slip once copied" % sz)

	DirAccess.remove_absolute(CrashReport.SEEN)
	print("FAILED %d" % fails if fails else "ALL OK")
	quit(1 if fails else 0)
