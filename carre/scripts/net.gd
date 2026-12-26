class_name Net
extends Node
## The line to the race server (`server/`): who is at the gate, when to go, where the others are.
## Without a server, or without a connection, races are against bots and nothing else changes.

signal room(you: int, seats: Array, host: int)
signal soon(seconds: float)
signal go
signal word(a: Array)
signal lost

## The deployed server, e.g. "wss://carre-race.<account>.workers.dev". Empty: not online yet.
const URL := ""
const RETRY := 5.0
const RATE := 1.0 / 12.0        # how often riders say where they are (s)

var url := URL
var on := false                 # in a room or about to be
var _track := ""
var _ws: WebSocketPeer
var _wait := 0.0
var _owed := 0.0


func start(track: int) -> void:
	if OS.get_environment("CARRE_SERVER") != "":
		url = OS.get_environment("CARRE_SERVER")
	_track = str(track)
	set_process(url != "")
	if url != "":
		_dial()


func _dial() -> void:
	_ws = WebSocketPeer.new()
	_wait = RETRY
	if _ws.connect_to_url(url + "/race?track=" + _track) != OK:
		_ws = null


## Out of the waiting room: off riding somewhere else.
func leave() -> void:
	if _ws:
		_ws.close()
		_ws = null
	on = false
	set_process(false)


func open() -> bool:
	return _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


## Sit in a waiting room, for the next race.
func join() -> void:
	_say({"t": "join"})


func call_ready() -> void:
	_say({"t": "ready"})


func _say(m: Variant) -> void:
	if open():
		_ws.send_text(JSON.stringify(m))


## Tells the others about the riders of this phone, a few times a second.
func tell(race: Race, dt: float) -> void:
	_owed += dt
	if not open() or _owed < RATE:
		return
	_owed = fmod(_owed, RATE)
	for i in Race.SEATS:
		if race.here(i):
			_say(race.pack(i))


func _process(dt: float) -> void:
	if _ws:
		_ws.poll()
		while _ws.get_available_packet_count() > 0:
			_hear(_ws.get_packet().get_string_from_utf8())
		var s := _ws.get_ready_state()
		if s == WebSocketPeer.STATE_OPEN and not on:
			on = true
			join()
		elif s == WebSocketPeer.STATE_CLOSED:
			_ws = null
			_wait = RETRY
			if on:
				on = false
				lost.emit()
	else:
		_wait -= dt
		if _wait <= 0.0:
			_dial()


func _hear(text: String) -> void:
	var m = JSON.parse_string(text)
	if m is Array:
		word.emit(m)
	elif m is Dictionary:
		match m.get("t"):
			"room":
				var seats = m.get("seats")
				var you := int(m.get("you", -1))
				if seats is Array and seats.size() == Race.SEATS and you >= 0 and you < Race.SEATS:
					room.emit(you, seats, int(m.get("host", 0)))
			"soon":
				soon.emit(float(m.get("in", 0.0)) / 1000.0)
			"go":
				go.emit()
