extends Node3D
## A sound that goes on for as long as you stay: the night outside, wind, a dripping pipe, a tube's
## hum. A recording looped as it is gives itself away: the same drop falls at the same place every
## few seconds and you hear where it joins. Here two players take turns: each plays a stretch from
## somewhere else in the recording, and one is brought in under the other before that one leaves.
## So it has no beginning, no seam and no beat of its own.
## level is the volume it is meant to have; change that, not the players'.

var level := 0.0:
	set(v):
		level = v
		if _pl.size() == 2:
			_mix()
var drift := 0.012         # how much the pitch may differ from one stretch to the next
var _pl: Array = []
var _on := 0
var _left := 0.0           # until the next stretch comes in
var _fade := 0.0           # how long the change takes, and how far along it is
var _k := 1.0
var _over := false

## a: an AudioStreamPlayer or AudioStreamPlayer3D, set up and not yet in the tree.
func start(a: Node, db: float) -> void:
	_pl = [a, a.duplicate()]
	for p in _pl:
		p.autoplay = false
		add_child(p)
	level = db

func _ready() -> void:
	if _pl.is_empty():
		return
	_fade = minf(2.5, _length() * 0.25)
	_k = 1.0
	_mix()
	_go(_pl[0])

func _length() -> float:
	return maxf(0.5, (_pl[0].stream as AudioStream).get_length())

func _go(p: Node) -> void:
	p.pitch_scale = 1.0 + randf_range(-drift, drift)
	p.play(randf() * _length() * 0.98)
	# (the recording joins up with itself, so a stretch may run past its end)
	_left = clampf(_length() * randf_range(0.5, 0.95), _fade * 2.0, 40.0)

func _mix() -> void:
	_pl[_on].volume_db = level + linear_to_db(maxf(sin(_k * PI * 0.5), 0.001))
	_pl[1 - _on].volume_db = level + linear_to_db(maxf(cos(_k * PI * 0.5), 0.001))

func _process(dt: float) -> void:
	if _over or _pl.is_empty():
		return
	if not _pl[_on].playing:
		# silenced from outside (an ending stops every sound in the house): leave it so
		_over = true
		_pl[1 - _on].stop()
		return
	if _k < 1.0:
		_k = minf(1.0, _k + dt / _fade)
		_mix()
		if _k >= 1.0:
			_pl[1 - _on].stop()
		return
	_left -= dt
	if _left <= 0.0:
		_on = 1 - _on
		_k = 0.0
		_mix()
		_go(_pl[_on])

func hush() -> void:
	_over = true
	for p in _pl:
		p.stop()
