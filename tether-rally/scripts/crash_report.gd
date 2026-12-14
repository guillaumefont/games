# Crash report from the phone (Guillaume, 2026-12-14: the games "quite frequently" crash when
# the app opens, and he would rather copy a log in the app than take an Android bug report).
#
# A crash at launch leaves nothing the game itself can write, but Android remembers why the
# app's last processes ended (ActivityManager.getHistoricalProcessExitReasons, Android 11+).
# For a native crash it keeps the tombstone (signal, the crashing thread's backtrace and the
# process's last log lines, a protobuf), for an ANR the thread dump. This reads them through
# JavaClassWrapper (no Android plugin, so it lives in the game data and updates itself), turns
# them into plain text and the home page offers it on a slip: "crash report · tap to copy".
# A crash is offered once; after copying (or if it is older than the last one copied) it stays
# quiet until the next one.
#   godot --headless --path . --script tests/crash_report_test.gd
extends RefCounted

const SEEN := "user://crash_seen.cfg"
const MAX_EXITS := 8        # recent exits listed at the top of the report
const MAX_FRAMES := 48      # frames of the crashing thread
const MAX_LOG := 120        # last log lines kept from the tombstone
const MAX_ANR_LINES := 160

# ApplicationExitInfo.REASON_*
const REASONS := {
	0: "unknown", 1: "exit self", 2: "signaled", 3: "low memory", 4: "crash (java)",
	5: "crash (native)", 6: "ANR (not responding)", 7: "initialization failure",
	8: "permission change", 9: "excessive resource usage", 10: "user requested",
	11: "user stopped", 12: "dependency died", 13: "other", 14: "freezer",
	15: "package state change", 16: "package updated",
}
const CRASHES := [4, 5, 6, 7]

static var _cache := {}     # this launch's look at the exits: { "ts", "text" } or {}
static var _looked := false

# ---------------------------------------------------------------- what the home page asks
# The newest crash not copied yet: { "ts": ms, "text": report } or {}. Reads Android once a launch.
static func pending() -> Dictionary:
	if not _looked:
		_looked = true
		_cache = gather()
	if _cache.is_empty() or int(_cache["ts"]) <= seen_ts():
		return {}
	return _cache

static func seen_ts() -> int:
	var c := ConfigFile.new()
	c.load(SEEN)
	return int(c.get_value("crash", "ts", 0))

static func mark_seen(ts: int) -> void:
	var c := ConfigFile.new()
	c.load(SEEN)
	c.set_value("crash", "ts", ts)
	c.save(SEEN)

# Copies the report and remembers it was taken.
static func copy(rep: Dictionary) -> void:
	DisplayServer.clipboard_set(str(rep.get("text", "")))
	mark_seen(int(rep.get("ts", 0)))

# ---------------------------------------------------------------- reading Android
# The newest crash among the app's recent exits, as a report. {} off Android, before Android 11,
# or when none of the recent exits was a crash.
static func gather() -> Dictionary:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return {}
	var version = JavaClassWrapper.wrap("android.os.Build$VERSION")
	var sdk := int(version.SDK_INT) if version else 0
	if sdk < 30:
		return {}
	var rt = Engine.get_singleton("AndroidRuntime")
	var ctx = rt.getApplicationContext()
	if ctx == null:
		return {}
	var am = ctx.getSystemService("activity")
	if am == null:
		return {}
	var list = am.getHistoricalProcessExitReasons(ctx.getPackageName(), 0, MAX_EXITS)
	if list == null:
		return {}
	var exits: Array = []
	var crash = null
	for i in int(list.size()):
		var e = list.get(i)
		if e == null:
			continue
		var x := {
			"ts": int(e.getTimestamp()), "reason": int(e.getReason()), "status": int(e.getStatus()),
			"description": str(e.getDescription()) if e.getDescription() != null else "",
			"importance": int(e.getImportance()), "pss_kb": int(e.getPss()), "rss_kb": int(e.getRss()),
		}
		exits.append(x)
		if crash == null and x["reason"] in CRASHES:
			crash = e
			x["newest_crash"] = true
	if crash == null:
		return {}
	var c: Dictionary = exits.filter(func(x): return x.has("newest_crash"))[0]
	var trace := PackedByteArray()
	if int(c["reason"]) == 6 or (int(c["reason"]) == 5 and sdk >= 31):
		trace = _read_trace(crash, sdk)
	var build := android_build(sdk)
	return { "ts": int(c["ts"]), "text": compose(build, exits, c, trace) }

static func _read_trace(e, sdk: int) -> PackedByteArray:
	var s = e.getTraceInputStream()
	if s == null:
		return PackedByteArray()
	var out := PackedByteArray()
	if sdk >= 33:
		var b = s.readAllBytes()
		if b is PackedByteArray:
			out = b
	else:   # Android 12: FileUtils.copy into a byte stream
		var bos = JavaClassWrapper.wrap("java.io.ByteArrayOutputStream").ByteArrayOutputStream()
		JavaClassWrapper.wrap("android.os.FileUtils").copy(s, bos)
		var b = bos.toByteArray()
		if b is PackedByteArray:
			out = b
	s.close()
	return out

static func android_build(sdk: int) -> Dictionary:
	var b = JavaClassWrapper.wrap("android.os.Build")
	var v = JavaClassWrapper.wrap("android.os.Build$VERSION")
	if b == null or v == null:
		return { "sdk": sdk }
	return { "maker": str(b.MANUFACTURER), "model": str(b.MODEL), "soc": str(b.SOC_MODEL) if sdk >= 31 else "",
		"android": str(v.RELEASE), "sdk": sdk }

# ---------------------------------------------------------------- the text
static func _time(ms: int) -> String:
	if ms <= 0:
		return "?"
	# the phone's local time: what Guillaume sees on his clock when it crashed
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	return Time.get_datetime_string_from_unix_time(ms / 1000 + bias, true)

static func reason_name(r: int) -> String:
	return REASONS.get(r, "reason %d" % r)

static func compose(build: Dictionary, exits: Array, crash: Dictionary, trace: PackedByteArray) -> String:
	var L: PackedStringArray = []
	L.append("Tether Rally crash report")
	L.append("game: %s, engine %s, %s renderer" % [_game_build(), Engine.get_version_info().get("string", "?"), _renderer()])
	L.append("gpu: %s / %s" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name()])
	if not build.is_empty():
		L.append("phone: %s %s%s, Android %s (SDK %d)" % [build.get("maker", ""), build.get("model", ""),
			(" (" + str(build["soc"]) + ")") if str(build.get("soc", "")) not in ["", "unknown"] else "",
			build.get("android", "?"), int(build.get("sdk", 0))])
	L.append("copied: " + _time(int(Time.get_unix_time_from_system() * 1000.0)))
	L.append("")
	L.append("Recent exits, newest first:")
	for x in exits:
		var line := "  %s  %s" % [_time(int(x["ts"])), reason_name(int(x["reason"]))]
		if int(x["status"]) != 0:
			line += "  status %d" % int(x["status"])
		if str(x["description"]) != "":
			line += "  \"%s\"" % str(x["description"]).left(160)
		line += "  importance %d, pss %d MB" % [int(x["importance"]), int(x["pss_kb"]) / 1024]
		if x.has("newest_crash"):
			line += "   <- this report"
		L.append(line)
	L.append("")
	L.append("Crash at %s: %s" % [_time(int(crash["ts"])), reason_name(int(crash["reason"]))])
	if int(crash["reason"]) == 5:
		L.append_array(tombstone_text(trace) if trace.size() > 0 else PackedStringArray(["(no tombstone: Android 12+ keeps it)"]))
	elif int(crash["reason"]) == 6:
		var t := trace.get_string_from_utf8().split("\n")
		L.append_array(t.slice(0, MAX_ANR_LINES))
		if t.size() > MAX_ANR_LINES:
			L.append("... (%d more lines)" % (t.size() - MAX_ANR_LINES))
	else:
		L.append("(Android keeps no trace for this kind of exit)")
	return "\n".join(L)

static func _game_build() -> String:
	var su = Engine.get_main_loop().root.get_node_or_null("/root/SelfUpdate") if Engine.get_main_loop() is SceneTree else null
	if su and "running" in su and int(su.running) > 0:
		return "build %d" % int(su.running)
	return "dev build"

static func _renderer() -> String:
	return str(RenderingServer.get_current_rendering_method())

# ---------------------------------------------------------------- the tombstone (protobuf)
# Fields from AOSP system/core/debuggerd/proto/tombstone.proto.
static func tombstone_text(data: PackedByteArray) -> PackedStringArray:
	var L: PackedStringArray = []
	var t := _fields(data, 0, data.size())
	var tid := int(_one(t, 6, 0))
	L.append("pid %d, tid %d, %s, up %d s" % [int(_one(t, 5, 0)), tid, _str(data, _one(t, 9, null)), int(_one(t, 20, 0))])
	var sig = _one(t, 10, null)
	if sig != null:
		var s := _fields(data, sig.x, sig.y)
		var line := "signal %d (%s), code %d (%s)" % [int(_one(s, 1, 0)), _str(data, _one(s, 2, null)), int(_one(s, 3, 0)), _str(data, _one(s, 4, null))]
		if int(_one(s, 8, 0)) != 0:
			line += ", fault addr 0x%x" % int(_one(s, 9, 0))
		L.append(line)
	var abort := _str(data, _one(t, 14, null))
	if abort != "":
		L.append("abort: " + abort)
	for c in _all(t, 15):
		L.append("cause: " + _str(data, _one(_fields(data, c.x, c.y), 1, null)))
	L.append("fingerprint: " + _str(data, _one(t, 2, null)))
	# threads: map<uint32, Thread>; the crashing one first, then only the names of the others
	var others: PackedStringArray = []
	for entry in _all(t, 16):
		var kv := _fields(data, entry.x, entry.y)
		var th = _one(kv, 2, null)
		if th == null:
			continue
		var f := _fields(data, th.x, th.y)
		var id := int(_one(f, 1, 0))
		var name := _str(data, _one(f, 2, null))
		if id != tid:
			others.append("%d %s" % [id, name])
			continue
		L.append("")
		L.append("Crashing thread %d \"%s\":" % [id, name])
		for n in _all(f, 7):
			L.append("  note: " + _str(data, n))
		var frames := _all(f, 4)
		for i in mini(frames.size(), MAX_FRAMES):
			L.append("  " + frame_text(data, i, frames[i]))
		if frames.size() > MAX_FRAMES:
			L.append("  ... %d more frames" % (frames.size() - MAX_FRAMES))
	if not others.is_empty():
		L.append("")
		L.append("Other threads: " + ", ".join(others))
	# the process's last log lines (logcat), oldest first
	var logs: PackedStringArray = []
	for buf in _all(t, 18):
		var b := _fields(data, buf.x, buf.y)
		for m in _all(b, 2):
			var g := _fields(data, m.x, m.y)
			var pr := int(_one(g, 4, 0))
			logs.append("%s %s/%s: %s" % [_str(data, _one(g, 1, null)), "VDIWEF".substr(clampi(pr - 2, 0, 5), 1),
				_str(data, _one(g, 5, null)), _str(data, _one(g, 6, null)).strip_edges().left(400)])
	if not logs.is_empty():
		L.append("")
		L.append("Last log lines:")
		if logs.size() > MAX_LOG:
			L.append("  ... %d earlier lines" % (logs.size() - MAX_LOG))
		for l in logs.slice(maxi(0, logs.size() - MAX_LOG)):
			L.append("  " + l)
	return L

static func frame_text(data: PackedByteArray, i: int, span: Vector2i) -> String:
	var f := _fields(data, span.x, span.y)
	var s := "#%02d pc %016x  %s" % [i, int(_one(f, 1, 0)), _str(data, _one(f, 6, null))]
	var fn := _str(data, _one(f, 4, null))
	if fn != "":
		s += " (%s+%d)" % [fn, int(_one(f, 5, 0))]
	var bid := _str(data, _one(f, 8, null))
	if bid != "":
		s += " (BuildId: %s)" % bid
	return s

# A protobuf message's fields between `from` and `to`: field number -> list of values (an int
# for numbers, a Vector2i(start, end) span for strings and sub-messages). Stops at bad data.
static func _fields(data: PackedByteArray, from: int, to: int) -> Dictionary:
	var out := {}
	var p := from
	while p < to:
		var k := _varint(data, p, to)
		if k[1] < 0:
			break
		p = k[1]
		var key: int = k[0]
		var num := key >> 3
		var v = null
		match key & 7:
			0:
				var r := _varint(data, p, to)
				if r[1] < 0:
					break
				v = r[0]; p = r[1]
			1:
				if p + 8 > to:
					break
				v = data.decode_u64(p); p += 8
			2:
				var r := _varint(data, p, to)
				if r[1] < 0 or r[0] < 0 or r[1] + r[0] > to:
					break
				v = Vector2i(r[1], r[1] + r[0]); p = r[1] + r[0]
			5:
				if p + 4 > to:
					break
				v = data.decode_u32(p); p += 4
			_:
				break
		if not out.has(num):
			out[num] = []
		out[num].append(v)
	return out

# [value, next position], next = -1 on bad data
static func _varint(data: PackedByteArray, p: int, to: int) -> Array:
	var v := 0
	var shift := 0
	while p < to and shift < 64:
		var b := data[p]
		p += 1
		v |= (b & 0x7f) << shift
		if b < 0x80:
			return [v, p]
		shift += 7
	return [0, -1]

static func _one(f: Dictionary, num: int, default):
	return f[num][0] if f.has(num) else default

static func _all(f: Dictionary, num: int) -> Array:
	return f.get(num, [])

static func _str(data: PackedByteArray, span) -> String:
	if not (span is Vector2i):
		return ""
	return data.slice(span.x, span.y).get_string_from_utf8()
