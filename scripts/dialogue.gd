extends Node
## Spoken lines: the supervisor on the walkie-talkie and the resident's whispers.
## Text lives in res://dialogue/lines.json; voices (if built) in res://voice/<id>.wav.
## Every line is also shown as a subtitle.

const L := preload("res://scripts/lang.gd")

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
var _ghost2d: AudioStreamPlayer3D   # at your ear, when nobody is to be seen
var _ear := 0.0
var _ear_to := 0.0
var _air: AudioStreamPlayer        # the open channel under a voice on the radio
var _air_t := 0.0
var _air_gust := 0.0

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
	_air = AudioStreamPlayer.new()
	_air.bus = "Radio"
	add_child(_air)
	_ghost2d = AudioStreamPlayer3D.new()
	_ghost2d.bus = "Ghost"
	_ghost2d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	_ghost2d.panning_strength = 1.6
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
	if name == "near" or name.begins_with("idle"):
		# one at random, never twice in a row
		var pool := lines.filter(func(l): return not played.get(l.id, false) or l.get("repeat", false))
		if pool.is_empty():
			return
		var pick: Dictionary = pool[randi() % pool.size()]
		if queue.has(pick):
			return
		if name != "near":
			played[pick.id] = true
		queue.append(pick)
		_last_remark = _clock
		return
	for l in lines:
		if played.get(l.id, false) and not l.get("repeat", false):
			continue
		played[l.id] = true
		queue.append(l)
	_last_remark = _clock

# ---- 主任 keeps an eye on you: what he says depends on the floor and on what you do ----

var _clock := 0.0
var _last_remark := -100.0
var _watch_t := 0.0
var _sat := 0.0
var _dark := 0.0
var _ran := 0.0
var _wrong := 0
var _top := 0             # the highest floor reached so far
var _rummaged := 0

## A remark about something small you did: only when he is not already talking, not two close
## together (a remark that has to wait is dropped, he would be talking about the past), never
## after the story has ended.
func remark(name: String, gap: float = 14.0) -> bool:
	if building == null or building.finished or not by_event.has(name):
		return false
	if building.eggs and building.eggs.ending != "":
		return false
	if _busy > 0.0 or not queue.is_empty() or _clock - _last_remark < gap:
		return false
	for l in by_event[name]:
		if not played.get(l.id, false):
			event(name)
			return true
	return false

## Something you did (building.did): "sit", "radio", "fan", "cloth", "open", "wrong", ...
func did(what: String) -> void:
	match what:
		"open":
			_rummaged += 1
			if _rummaged >= 8:
				remark("do_rummage")
		"wrong":
			_wrong += 1
			get_tree().create_timer(2.5).timeout.connect(func(): remark("do_wrong" if _wrong < 3 else "do_wrong2", 4.0))
		_:
			get_tree().create_timer(1.8).timeout.connect(func(): remark("do_" + what))

## Twice a second: the things that take a while (sitting on, standing in the dark, running).
func _watch(dt: float) -> void:
	var sec := 0.5
	_watch_t -= dt
	if _watch_t > 0.0:
		return
	_watch_t = sec
	var f: int = player.current_floor()
	if f > _top:
		_top = f
	elif _top >= 2 and f <= _top - 2:
		if remark("do_back"):
			_top = f
	_sat = _sat + sec if player.seated else 0.0
	if _sat > 40.0:
		remark("do_sit_long")
	elif _sat > 3.0:
		remark("do_sit")
	_dark = _dark + sec if not player.flashlight_on and not building.papers.reading() else 0.0
	if _dark > 25.0:
		remark("do_dark")
	var on_stairs: bool = not player.frozen and player.is_on_floor() and Vector2(player.velocity.x, player.velocity.z).length() > 3.0 and absf(player.get_real_velocity().y) > 0.6
	_ran = _ran + sec if on_stairs else maxf(0.0, _ran - sec * 0.2)
	if _ran > 4.0:
		remark("do_run")
	if building.papers.read.size() >= 18:
		remark("do_many", 20.0)

func _voice(id: String) -> AudioStream:
	var p := L.voice_file(id)
	return load(p) if p != "" else null

func _say(l: Dictionary) -> void:
	var sp: Dictionary = speakers.get(l.speaker, {})
	var stream := _voice(l.id)
	var secs: float = 1.6 + L.t(l.text).length() * (0.2 if not L.code in ["en", "ko"] else (0.075 if L.code == "en" else 0.13))
	if stream:
		secs = stream.get_length() + 0.7
		# the speaker's pitch is already in the recording (tools/make_voices.py keeps the timing)
		var pitch := 1.0
		if sp.get("bus", "") == "Radio":
			_open_channel(secs)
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
				# behind one shoulder, and by the last word behind the other
				_ear = -1.0 if randf() < 0.5 else 1.0
				_ear_to = -_ear
				_at_ear(0.0)
				_ghost2d.play()
	if hud:
		var who: String = sp.get("label", l.speaker)
		if who == "主任":
			who = "主任（無線電）"
		hud.subtitle(who, L.said(l.id, l.text), secs)
	_busy = secs + 0.4

## The key goes down, the channel hisses under him and gusts now and then, the key comes up.
func _open_channel(secs: float) -> void:
	if building == null:
		return
	building.play_2d("Squelch", -13.0, randf_range(0.9, 1.1))
	if building.sounds.has("TVStatic"):
		_air.stream = building.sounds["TVStatic"]
		_air.volume_db = -50.0
		_air.play(randf() * _air.stream.get_length() * 0.95)
		_air_t = secs - 0.35
		_air_gust = randf_range(0.6, 2.0)

func _update_air(dt: float) -> void:
	if _air_t <= 0.0:
		return
	_air_t -= dt
	if _air_t <= 0.0 or not _radio.playing and _air_t < 0.3:
		_air_t = 0.0
		_air.stop()
		if building and not building.finished:
			building.play_2d("Squelch", -17.0, randf_range(1.0, 1.2))
		return
	_air_gust -= dt
	if _air_gust < -0.28:
		_air_gust = randf_range(0.8, 3.2)
	_air.volume_db = move_toward(_air.volume_db, -17.0 if _air_gust < 0.0 else -29.0, dt * 90.0)

func _at_ear(dt: float) -> void:
	if player == null or not player.cam.is_inside_tree():
		return
	_ear = move_toward(_ear, _ear_to, dt * 0.45)
	var t: Transform3D = player.cam.global_transform
	_ghost2d.global_position = t.origin + t.basis.x * _ear * 0.3 + t.basis.z * 0.28

func _process(dt: float) -> void:
	_clock += dt
	if _ghost2d and _ghost2d.playing:
		_at_ear(dt)
	_update_air(dt)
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
	if _idle > 110.0 and not building.finished and not building.papers.reading():
		_idle = 0.0
		# he knows which floor you are on
		if not remark("idle_%d" % player.current_floor(), 0.0):
			event("idle")
	_watch(dt)
	# the resident mutters when it is close and you can't see it
	_near_cd -= dt
	var r: Node3D = building.resident
	if _near_cd <= 0.0 and r and is_instance_valid(r) and r.is_inside_tree():
		if r.global_position.distance_to(player.global_position) < 7.0:
			_near_cd = randf_range(25.0, 45.0)
			event("near")
