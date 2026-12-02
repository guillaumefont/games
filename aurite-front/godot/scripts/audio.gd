class_name GameAudio
extends Node
## Pre-rendered synth effects (with reverb baked in) and two-layer faction themes that follow the fighting.

const MINGAP := {"gun": .06, "snipe": .1, "small": .07, "shell": .08, "heavy": .1, "mortar": .12, "rocket": .09, "flak": .1, "flame": .12, "arc": .1, "boom": .1, "bigboom": .15, "click": .03, "ack": .12, "ready": .3, "alert": 1.0, "place": .2, "siren": 2.0, "shard": .06, "geode": .12, "burrow": .15, "horn": 1.5, "splash": .15, "whistle": .3, "hit": .09}
const NAMES := ["gun", "snipe", "shell", "heavy", "mortar", "rocket", "flak", "flame", "arc", "small", "boom", "bigboom", "click", "ack", "ack_ashen", "ready", "alert", "place", "siren", "shard", "geode", "burrow", "ack_choir", "horn", "splash", "whistle", "hit"]

var streams := {}
var pool: Array = []
var pi := 0
var last := {}
var muted := false
var music_on := true
var calm: AudioStreamPlayer
var combat: AudioStreamPlayer
var music_level := 0.0
var music_target := 0.0
var intensity := 0.0
var pan_bus := ["SfxL", "SfxC", "SfxR"]
# Announcer (voice alerts, 2026-11-28): one voice per faction, rules in scripts/voice.gd, clips in res://voice/<fac>/.
const Announcer := preload("res://scripts/voice.gd")
const VOICE_DB := -3.0     # overall voice level; the clips are all rendered to the same loudness (-6 before the louder effects)
var voice_on := true
var ann = Announcer.new()
var voice: AudioStreamPlayer
var clips := {}            # key -> stream, for the faction being played
var voice_fac := ""
var sfx_dip := 0.0         # dB the effects drop while a voice speaks, so the louder fights never cover a line

func _ready() -> void:
	# Mix (2026-11-16): effects share one "Sfx" bus with a gentle glue compressor, and the music ducks under
	# busy fighting through a compressor keyed on that bus. 2026-12-02 (review: effects sat far under the music): the
	# effects are rendered near full scale with a snap and a low body (tools/synth.py), play at full level and the
	# glue squeezes less, so a fight is about as loud as the music, which ducks under it.
	var si := AudioServer.bus_count
	AudioServer.add_bus(si); AudioServer.set_bus_name(si, "Sfx"); AudioServer.set_bus_send(si, "Master")
	var glue := AudioEffectCompressor.new(); glue.threshold = -10.0; glue.ratio = 2.0; glue.attack_us = 8000.0; glue.release_ms = 180.0
	AudioServer.add_bus_effect(si, glue)
	for i in 3:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx); AudioServer.set_bus_name(idx, pan_bus[i]); AudioServer.set_bus_send(idx, "Sfx")
		var p := AudioEffectPanner.new(); p.pan = [-0.55, 0.0, 0.55][i]
		AudioServer.add_bus_effect(idx, p)
	var mi := AudioServer.bus_count
	AudioServer.add_bus(mi); AudioServer.set_bus_name(mi, "Music"); AudioServer.set_bus_send(mi, "Master")
	var duck := AudioEffectCompressor.new(); duck.sidechain = &"Sfx"; duck.threshold = -24.0; duck.ratio = 3.0
	duck.attack_us = 15000.0; duck.release_ms = 600.0
	AudioServer.add_bus_effect(mi, duck)
	var vi := AudioServer.bus_count
	AudioServer.add_bus(vi); AudioServer.set_bus_name(vi, "Voice"); AudioServer.set_bus_send(vi, "Master")
	var lim := AudioEffectLimiter.new(); AudioServer.add_bus_effect(0, lim)
	for n in NAMES:
		var path := "res://sfx/%s.wav" % n
		if ResourceLoader.exists(path): streams[n] = load(path)
	for i in 18:
		var p := AudioStreamPlayer.new(); add_child(p); pool.append(p)
	calm = AudioStreamPlayer.new(); calm.bus = "Music"; add_child(calm)
	combat = AudioStreamPlayer.new(); combat.bus = "Music"; add_child(combat)
	calm.finished.connect(_theme_ended)
	calm.volume_db = -80; combat.volume_db = -80
	voice = AudioStreamPlayer.new(); voice.bus = "Voice"; voice.volume_db = VOICE_DB; add_child(voice)

func play(n: String, pan := 0.0, vol := 1.0) -> void:
	if muted: return
	var now := Time.get_ticks_msec() / 1000.0
	if last.has(n) and now - last[n] < MINGAP.get(n, .05): return
	last[n] = now
	if not streams.has(n): return
	var p: AudioStreamPlayer = pool[pi]; pi = (pi + 1) % pool.size()
	p.stream = streams[n]
	p.bus = pan_bus[0] if pan < -0.33 else (pan_bus[2] if pan > 0.33 else pan_bus[1])
	p.volume_db = linear_to_db(max(0.001, vol))
	p.play()

## A new match: the announcer speaks for the player's faction and forgets the last match's cooldowns.
func voice_start(fac: String) -> void:
	ann.reset(); voice.stop()
	if fac == voice_fac: return
	voice_fac = fac; clips.clear()
	for k in Announcer.EV:
		var path := "res://voice/%s/%s.ogg" % [fac, k]
		if ResourceLoader.exists(path): clips[k] = load(path)

## A game event for the announcer (pos: where it happens, for the "under attack" lines).
func say(key: String, pos = null) -> void:
	if muted or not voice_on or not clips.has(key): return
	if ann.request(key, _now(), pos) == "play": _speak(key)

## A story line's voice (res://voice/story/<key>.ogg) on the voice channel, over the announcer. Returns its length.
func story_line(key: String) -> float:
	var path := "res://voice/story/%s.ogg" % key
	if not ResourceLoader.exists(path): return 0.0
	var st := load(path) as AudioStream
	if st == null: return 0.0
	if not muted and voice_on:
		voice.stream = st; voice.play()
		ann.started(_now(), st.get_length())
	return st.get_length()

func _speak(key: String) -> void:
	voice.stream = clips[key]; voice.play()
	ann.started(_now(), clips[key].get_length())

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

## Music (2026-11-30): each faction has its own themes (tools/score.py), which take turns through a match: a theme
## loops until it has played about MUSIC_TURN seconds, then the next one starts. Every theme has a calm and a battle
## layer on one timeline (the battle layer fades in with the fighting); the menu theme is calm only. Campaigns play
## their faction (I Vanguard, II Pact, III Choir), skirmish plays the player's faction, the menus play "menu".
const MUSIC := {"vanguard": ["vanguard_1", "vanguard_2"], "ashen": ["pact_1", "pact_2"], "choir": ["choir_1", "choir_2"], "menu": ["menu"]}
const MUSIC_TURN := 140.0
var music_set := "menu"   # what music_start plays (music_for)
var _set_loaded := ""
var _turn := {}           # group -> index of its theme playing (or to play next)
var _theme_t := 0.0       # seconds the current theme has played

## Picks the music for a faction ("vanguard", "ashen", "choir") or "menu"; music_start plays it.
func music_for(group: String) -> void:
	music_set = group if MUSIC.has(group) else "menu"

func _load_theme(group: String, i: int) -> bool:
	var nm: String = MUSIC[group][i % MUSIC[group].size()]
	if not ResourceLoader.exists("res://music/%s_calm.ogg" % nm): return false
	calm.stop(); combat.stop()
	calm.stream = load("res://music/%s_calm.ogg" % nm)
	var cp := "res://music/%s_combat.ogg" % nm
	combat.stream = load(cp) if ResourceLoader.exists(cp) else null
	_set_loaded = group; _turn[group] = i % MUSIC[group].size(); _theme_t = 0.0
	return true

func music_start() -> void:
	if not music_on: return
	if music_set != _set_loaded:
		# a new match or screen starts on the theme after the one heard last time
		var nxt: int = (_turn[music_set] + 1) if _turn.has(music_set) else 0
		if not _load_theme(music_set, nxt): return
	if calm.stream == null: return
	if not calm.playing:
		calm.play()
		if combat.stream: combat.play()
	music_target = 1.0

## End of one pass of the theme: loop it, or hand over to the faction's next theme once it has had its turn.
func _theme_ended() -> void:
	if music_target <= 0.0 or calm.stream == null: return
	_theme_t += calm.stream.get_length()
	if _theme_t >= MUSIC_TURN and MUSIC[_set_loaded].size() > 1:
		_load_theme(_set_loaded, _turn[_set_loaded] + 1)
	calm.play()
	if combat.stream: combat.play()

func music_stop() -> void:
	music_target = 0.0

func _process(dt: float) -> void:
	var nk: String = ann.poll(_now())
	if nk != "" and clips.has(nk) and not muted and voice_on: _speak(nk)
	# the music dips a little while the announcer speaks
	var dip := 0.6 if voice.playing else 1.0
	sfx_dip = move_toward(sfx_dip, -6.0 if voice.playing else 0.0, dt * (30.0 if voice.playing else 8.0))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Sfx"), sfx_dip)
	music_level = move_toward(music_level, music_target, dt * (0.6 if music_target > music_level else 1.5))
	if calm.playing:
		var w := clampf(intensity * 1.6 - 0.15, 0.0, 1.0)
		calm.volume_db = linear_to_db(max(0.0001, music_level * dip * 0.8 * (1.0 - w * 0.6)))
		combat.volume_db = linear_to_db(max(0.0001, music_level * dip * 0.85 * w))
		# keep the two layers locked together
		if combat.playing and abs(combat.get_playback_position() - calm.get_playback_position()) > 0.08 and calm.get_playback_position() > 0.2:
			combat.seek(calm.get_playback_position())
		if music_level <= 0.0 and music_target <= 0.0:
			calm.stop(); combat.stop()

func set_paused(p: bool) -> void:
	calm.stream_paused = p; combat.stream_paused = p; voice.stream_paused = p
