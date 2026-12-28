class_name Sfx
extends Node
## Plays the short sounds, and the two loops (saw, flames) while a weapon works.

const NAMES := ["fusil", "roquettes", "explosion", "touche", "casse", "scie", "flammes", "clic", "pose", "gagne", "perdu"]
var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _loops := {}
var _last := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES:
		_streams[n] = load("res://sounds/%s.wav" % n)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for n in ["scie", "flammes"]:
		var s: AudioStreamWAV = _streams[n].duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = s.data.size() / 2
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_db = -14.0
		add_child(p)
		_loops[n] = p


func play(n: String, pitch := 1.0, db := -6.0) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_last.get(n, -1000)) < 45:
		return
	_last[n] = now
	for p in _pool:
		if not p.playing:
			p.stream = _streams[n]
			p.pitch_scale = pitch
			p.volume_db = db
			p.play()
			return


func loop(n: String, on: bool) -> void:
	var p: AudioStreamPlayer = _loops[n]
	if on != p.playing:
		if on:
			p.play()
		else:
			p.stop()
