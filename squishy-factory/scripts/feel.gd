class_name Feel
extends RefCounted
## The feel of a squishy through the phone's motor. While a finger works on it, the motor beats: fast and
## strong as the dent sinks or the finger slides, then slower and softer while the squishy rises back.
##
## A phone's motor needs some 30 ms and half its strength before a hand notices anything, and each new
## vibration cuts the one before. So beats are never weaker than FLOOR nor closer than their own length,
## and the material is told by their rhythm, which phones without a strength setting play as well.

## Android decides by the kind of vibration: one that is not marked (Godot's own) counts as touch feedback,
## which many people have switched off. So the motor is reached directly and told this is a game.
const CHANNELS := ["game", "alarm", "touch"]
const FLOOR := .5
const REST := .1             # a dent this shallow is no longer felt
var log_to = null            # tests: an Array that receives [milliseconds, strength]
var channel := "game"
var _wait := 0.0             # until the next beat, seconds
var _was := 0.0
var _slide := 0.0
var _motor = null            # android.os.Vibrator
var _effects = null           # android.os.VibrationEffect
var _marks := {}              # channel -> what kind of vibration it is
var _facts := PackedStringArray()


func _init() -> void:
	if OS.has_feature("android") and not OS.has_feature("web"):
		_find_motor()


func _find_motor() -> void:
	var runtime = Engine.get_singleton("AndroidRuntime")
	var version = JavaClassWrapper.wrap("android.os.Build$VERSION")
	if runtime == null or version == null:
		_facts.append("accès direct impossible")
		return
	var sdk := int(version.get("SDK_INT"))
	var app = runtime.getApplicationContext()
	_facts.append("Android %d" % sdk)
	var motor = app.callv("getSystemService", ["vibrator"])
	if motor == null:
		_facts.append("pas de moteur trouvé")
		return
	_facts.append("moteur présent" if motor.callv("hasVibrator", []) else "aucun moteur de vibration")
	var settings = JavaClassWrapper.wrap("android.provider.Settings$System")
	if settings:
		var touch = settings.callv("getInt", [app.callv("getContentResolver", []), "haptic_feedback_enabled", 1])
		_facts.append("retour tactile coupé" if touch is int and touch == 0 else "retour tactile actif")
	var power = app.callv("getSystemService", ["power"])
	if power and power.callv("isPowerSaveMode", []):
		_facts.append("économie d'énergie active")
	# A phone whose own class shows its private `vibrate` hides the public one from Godot.
	var own: JavaClass = motor.get_java_class()
	if sdk < 26 or own.get_java_class_name() != "android.os.Vibrator" and own.has_java_method("vibrate"):
		_facts.append("accès direct impossible")
		return
	_effects = JavaClassWrapper.wrap("android.os.VibrationEffect")
	# usages: a game, then an alarm
	if sdk >= 33:
		var kinds = JavaClassWrapper.wrap("android.os.VibrationAttributes")
		_marks = {"game": kinds.callv("createForUsage", [19]), "alarm": kinds.callv("createForUsage", [17])}
	else:
		for k in [["game", 14], ["alarm", 4]]:
			var b = JavaClassWrapper.wrap("android.media.AudioAttributes$Builder").callv("AudioAttributes$Builder", [])
			if b:
				b.callv("setUsage", [k[1]])
				_marks[k[0]] = b.callv("build", [])
	if _effects:
		_motor = motor


## What the phone says about its motor, for the vibration card.
func report() -> String:
	return "Ton téléphone dit : " + ", ".join(_facts) + "." if _facts else "Les vibrations marchent dans l'appli Android."


## One long, strong buzz nobody can miss.
func test() -> void:
	_buzz(700, 1)


## One knock (a finger lands, a pleat, a crack in the wax).
func tap(ms := 35, force := .8) -> void:
	_buzz(ms, force)
	_wait = ms / 1000.0 + .02


func slide(points: float) -> void:
	_slide += points


## Every frame while slime runs out of the tap.
func hum(dt: float) -> void:
	_wait -= dt
	if _wait <= 0:
		_beat(30, .1, .07)


## Every frame, with the depth of the dent under the finger and whether it is still held.
func follow(depth: float, held: bool, dt: float) -> void:
	_wait -= dt
	var speed := (depth - _was) / maxf(dt, .001)
	_was = depth
	if _wait > 0:
		return
	if held:
		# sinking, or dragging the gel along; a finger that rests feels nothing
		var f := clampf(maxf(speed * .3, _slide / 25), 0, 1)
		_slide = 0
		if f > .08:
			_beat(40, f, .025)
	elif depth > REST:
		_beat(35, depth, lerpf(.16, .04, clampf(depth * 1.6, 0, 1)))


func _beat(ms: int, f: float, gap: float) -> void:
	_buzz(ms, lerpf(FLOOR, 1, f))
	_wait = ms / 1000.0 + gap


func _buzz(ms: int, force: float) -> void:
	if log_to != null:
		log_to.append([ms, force])
	force = clampf(force, FLOOR, 1)
	if channel != "touch" and _motor and _marks.get(channel):
		var effect = _effects.callv("createOneShot", [ms, roundi(force * 255)])
		if effect:
			_motor.callv("vibrate", [effect, _marks[channel]])
			return
	Input.vibrate_handheld(ms, force)
