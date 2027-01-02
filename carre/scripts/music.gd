class_name Music
extends Node
## The music (Guillaume, 2026-12-30: "add music", "Chill électro", "two music moods, roaming and attack challenge"). `tools/music.py` makes
## it: roaming in two layers, its air always there and its beat coming in with speed, and the attack, which takes over in a challenge. All
## three run together on the same beat, so one turns into the other without a stumble. Off for good with a button on the map.

const LOUD := -7.0                    # dB, of all of it: the edges and the wind stay in front
const SILENT := -60.0

var on := true
var _player: AudioStreamPlayer
var _all := AudioStreamSynchronized.new()
var _much := [0.0, 0.0, 0.0]          # how much of each layer is heard, 0 .. 1


func _ready() -> void:
	_all.stream_count = 3
	for i in 3:
		var s := AudioStreamOggVorbis.load_from_buffer(FileAccess.get_file_as_bytes("res://assets/music_%d.bin" % i))
		if s == null:
			return
		s.loop = true
		_all.set_sync_stream(i, s)
		_all.set_sync_stream_volume(i, SILENT)
	_player = AudioStreamPlayer.new()
	_player.stream = _all
	_player.volume_db = LOUD
	add_child(_player)


## `speed` in m/s; `race`: a challenge is under way.
func tick(dt: float, speed: float, race: bool) -> void:
	if _player == null:
		return
	if not on:
		if _player.playing:
			_player.stop()
		return
	if not _player.playing:
		_player.play()
	var want := [0.0, 0.0, 1.0] if race else [1.0, smoothstep(5.0, 13.0, speed), 0.0]
	for i in 3:
		var takes := 0.7 if race else 3.0          # the attack comes at the flags, all else takes its time
		_much[i] = move_toward(_much[i], want[i], dt / takes)
		_all.set_sync_stream_volume(i, maxf(linear_to_db(maxf(_much[i], 0.0001)), SILENT))
