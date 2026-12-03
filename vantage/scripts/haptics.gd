class_name Haptics
extends RefCounted
## Short vibrations on the moments worth feeling (Guillaume, 2026-12-02: "haptics on hits, boss sections
## breaking off and the fortress kill"): a tap when the ship is hit, a thump when a boss section breaks
## off, a long rumble when the fortress's reactor goes. Phones only (Android, iOS, the web build in
## Android browsers); a no-op elsewhere. Switched on or off in the hangar, next to the voice.

## kind -> [milliseconds, strength 0..1]
const PULSES := {
	"hit": [70, 0.55],        # the ship takes a hit
	"down": [380, 1.0],       # the ship is shot down
	"section": [160, 0.85],   # a boss section breaks off
	"boss": [320, 1.0],       # the mid-boss's heart goes
	"fortress": [700, 1.0],   # the fortress's reactor goes
}

static var on := true
## The pulses sent, oldest first (read by the tests).
static var felt: Array[String] = []
static var _busy_until := 0


## Sends one pulse, unless switched off or a longer one is still running (a light tap never cuts
## the fortress's rumble short).
static func pulse(kind: String) -> void:
	if not on or not PULSES.has(kind):
		return
	var ms := int(PULSES[kind][0])
	var now := Time.get_ticks_msec()
	if now + ms < _busy_until:
		return
	_busy_until = now + ms
	felt.append(kind)
	Input.vibrate_handheld(ms, float(PULSES[kind][1]))


## Forgets what was sent (tests).
static func reset() -> void:
	felt.clear()
	_busy_until = 0
