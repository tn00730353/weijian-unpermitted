extends Node
## Spoken lines: the supervisor on the walkie-talkie and the resident's whispers.
## Text lives in res://dialogue/lines.json; voices (if built) in res://voice/<id>.wav.
## Every line is also shown as a subtitle.

var hud: CanvasLayer
var building: Node3D
var player: CharacterBody3D
var speakers := {}
var by_event := {}        # event -> [line dicts]
var played := {}          # id -> true
var queue: Array = []
var _busy := 0.0
var _idle := 0.0
var _near_cd := 20.0
var _cleared_seen := 0
var _radio: AudioStreamPlayer
var _ghost: AudioStreamPlayer3D
var _ghost2d: AudioStreamPlayer

func _ready() -> void:
	var f := FileAccess.open("res://dialogue/lines.json", FileAccess.READ)
	if f == null:
		push_warning("dialogue: lines.json missing")
		return
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	speakers = data.get("speakers", {})
	for l in data.get("lines", []):
		var ev: String = l.event
		if not by_event.has(ev):
			by_event[ev] = []
		by_event[ev].append(l)
	_radio = AudioStreamPlayer.new()
	_radio.bus = "Radio"
	add_child(_radio)
	_ghost2d = AudioStreamPlayer.new()
	_ghost2d.bus = "Ghost"
	add_child(_ghost2d)
	_ghost = AudioStreamPlayer3D.new()
	_ghost.bus = "Ghost"
	_ghost.max_distance = 18.0
	_ghost.unit_size = 4.0
	add_child(_ghost)

## Something happened in the game; say the lines that belong to it.
func event(name: String) -> void:
	if not by_event.has(name):
		return
	var lines: Array = by_event[name]
	if name == "near" or name == "idle":
		# one at random, never twice in a row
		var pool := lines.filter(func(l): return not played.get(l.id, false) or l.get("repeat", false))
		if pool.is_empty():
			return
		var pick: Dictionary = pool[randi() % pool.size()]
		if queue.has(pick):
			return
		queue.append(pick)
		return
	for l in lines:
		if played.get(l.id, false) and not l.get("repeat", false):
			continue
		played[l.id] = true
		queue.append(l)

func _voice(id: String) -> AudioStream:
	for ext in [".wav", ".ogg"]:
		var p := "res://voice/%s%s" % [id, ext]
		if ResourceLoader.exists(p):
			return load(p)
	return null

func _say(l: Dictionary) -> void:
	var sp: Dictionary = speakers.get(l.speaker, {})
	var stream := _voice(l.id)
	var secs: float = 1.6 + l.text.length() * 0.2
	if stream:
		secs = stream.get_length() + 0.7
		# the speaker's pitch is already in the recording (tools/make_voices.py keeps the timing)
		var pitch := 1.0
		if sp.get("bus", "") == "Radio":
			if building:
				building.play_2d("Click", -12.0, 1.8)
			_radio.stream = stream
			_radio.pitch_scale = pitch
			_radio.play()
		else:
			var r: Node3D = building.resident if building else null
			if r and is_instance_valid(r) and r.is_inside_tree():
				_ghost.global_position = r.global_position + Vector3(0, 1.4, 0)
				_ghost.stream = stream
				_ghost.pitch_scale = pitch
				_ghost.play()
			else:
				_ghost2d.stream = stream
				_ghost2d.pitch_scale = pitch
				_ghost2d.play()
	if hud:
		var who: String = sp.get("label", l.speaker)
		if who == "主任":
			who = "主任（無線電）"
		hud.subtitle(who, l.text, secs)
	_busy = secs + 0.4

func _process(dt: float) -> void:
	if _busy > 0.0:
		_busy -= dt
	elif not queue.is_empty():
		_say(queue.pop_front())
	if building == null or player == null or not hud or not hud.started:
		return
	# progress check: nudge the player if nothing has been cleared for a while
	if building.cleared_count != _cleared_seen:
		_cleared_seen = building.cleared_count
		_idle = 0.0
	_idle += dt
	if _idle > 150.0 and not building.finished:
		_idle = 0.0
		event("idle")
	# the resident mutters when it is close and you can't see it
	_near_cd -= dt
	var r: Node3D = building.resident
	if _near_cd <= 0.0 and r and is_instance_valid(r) and r.is_inside_tree():
		if r.global_position.distance_to(player.global_position) < 7.0:
			_near_cd = randf_range(25.0, 45.0)
			event("near")
