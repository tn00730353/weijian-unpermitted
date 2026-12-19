extends Node3D
## Nothing in this building chases you. What it does instead, the way the old folk stories go:
##  - 2F: a red envelope on the corridor floor. Pick it up and you've said yes to a ghost wedding.
##  - after the first wall comes down: a pair of red plastic slippers that are a little closer
##    every time you look away, and wait for you on the landing of the next floor.
##  - the room you just opened slams its door behind you.
##  - 3F: the power goes. Only the red altar lamps stay on, and somebody is chanting sutras.
##  - 4F: an old phone rings in an empty flat; a pair of paper funeral effigies turn to face you.
##  - every altar you uncover can be asked with moon blocks (擲筊) whether you may go on.
##  - later on: someone runs across the floor above you; joss paper drifts down the stairwell.
##  - 紅衣女, the woman in red (ghost.gd), who does come for you:
##      * once a wall is down, at the far end of a long view: each time the torch dies she is
##        nearer, the last time right in your face, screaming;
##      * in a mirror, standing behind you. Turn round and nobody is there. Look back: she is at
##        your shoulder;
##      * the second room you open: someone is already standing inside, facing the wall.
## `unease` (0..1) drives the heartbeat and the vignette in place of a monster.

var building: Node3D
var unease := 0.0
var _floor_time := 0.0
var _floor := -1
var done := {}
var _slam_t := 0.0
var _above_t := 45.0
var _blackout: Array = []
var _blackout_t := 0.0
var _chant: AudioStreamPlayer3D = null
var _phone: AudioStreamPlayer3D = null
var _phone_t := 0.0
var envelope: StaticBody3D = null
var took_envelope := false
var slippers: Node3D = null
var _slip_floor := -1
var _slip_t := 0.0
var _slip_moves := 0
var _slip_seen := 0.0
var effigies: Array = []        # [Node3D body, Node3D head, turns]
var _eff_hidden := 0.0
var _paper: CPUParticles3D = null
var _yin_streak := 0
var _blocks: Array = []
var silenced := false
const PAPER_RED := Color(0.62, 0.05, 0.05)
const Ghost := preload("res://scripts/ghost.gd")
const L_ME := 1 << 19          # only the mirrors see this layer (eggs.gd)
var bride: Node3D = null       # the corridor one
var _bride_stage := 0
var _bride_seen := 0.0
var _bride_unseen := 0.0
var _bride_busy := false
var _mirror_her: Node3D = null
var _mirror_stage := 0
var _mirror_t := 0.0
var _room_her: Node3D = null
var _room_seen := 0.0

func _player() -> Node3D:
	return building.player if building else null

func _ready() -> void:
	if building:
		_place_envelope()

## The building calls this when the first wall comes down.
func wake() -> void:
	done["awake"] = true
	unease = maxf(unease, 0.35)
	var p := _player()
	if p:
		_spawn_slippers(p.current_floor(), true)

func _process(dt: float) -> void:
	var p := _player()
	if p == null or building == null:
		return
	unease = move_toward(unease, 0.12 if done.has("awake") else 0.0, dt * 0.02)
	if building.finished or silenced:
		unease = move_toward(unease, 0.0, dt * 0.2)
		return
	if p.frozen:
		return
	var f: int = p.current_floor()
	if f != _floor:
		_floor = f
		_floor_time = 0.0
		if slippers and _slip_floor != f and f >= 1 and f < building.floors:
			# they get there first
			get_tree().create_timer(6.0).timeout.connect(func(): _spawn_slippers(_floor, false))
	_floor_time += dt
	if not done.has("blackout") and f == 2 and _floor_time > 7.0:
		_start_blackout(f)
	if not done.has("phone") and f == 3 and _floor_time > 4.0:
		_start_phone(f)
	if not done.has("effigy") and f == 3 and _floor_time > 1.0:
		_place_effigies(f)
	if not done.has("slam") and building.cleared_count >= 1:
		_check_slam(p, dt)
	if building.cleared_count >= 2 and f >= 1 and f < building.floors:
		_above_t -= dt
		if _above_t <= 0.0:
			_above_t = randf_range(45.0, 80.0)
			_run_above(p)
	if building.cleared_count >= 2 and _paper == null:
		_start_paper()
	if Ghost.available():
		if not done.has("bride") and building.cleared_count >= 1 and (f == 1 or f == 2) and _floor_time > 12.0 and _blackout_t <= 0.0:
			_try_bride(p)
		_update_bride(p, dt)
		if not done.has("mirror_her"):
			_update_mirror(p, dt)
		if not done.has("room_her") and building.cleared_count >= 2:
			_place_room_her(p)
		_update_room_her(p, dt)
	_update_slippers(p, dt)
	_update_effigies(p, dt)
	_update_blackout(dt)
	_update_phone(p, dt)

func _bump(a: float) -> void:
	unease = clampf(unease + a, 0.0, 1.0)
	# a real scare (not the slow build-up) sets the heart pounding
	if a >= 0.15 and building.player and building.player.has_method("spike"):
		building.player.spike(a)

## Is a point on screen and not behind a wall?
func _seen(p: Node3D, at: Vector3, cone: float = 0.55) -> bool:
	var cam: Camera3D = p.cam
	var to := at - cam.global_position
	if to.normalized().dot(-cam.global_transform.basis.z) < cone:
		return false
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, at, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.position.distance_to(at) < 0.3

func _flat_mat(c: Color, rough: float = 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func _mi(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

# --- the red envelope -----------------------------------------------------------------------

func _place_envelope() -> void:
	# on the 2F corridor floor, a few steps from the stairwell
	envelope = StaticBody3D.new()
	envelope.collision_layer = 1
	envelope.set_meta("scare", "envelope")
	add_child(envelope)
	envelope.position = building.G(700, building.UY(1, 62), building.FH + 0.3)
	envelope.rotation.y = deg_to_rad(23.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.09, 0.006, 0.17)
	_mi(bm, _flat_mat(PAPER_RED, 0.6), Vector3.ZERO, envelope)
	var gold := BoxMesh.new()
	gold.size = Vector3(0.05, 0.002, 0.05)
	var gm := _flat_mat(Color(0.85, 0.62, 0.15), 0.35)
	gm.metallic = 0.8
	_mi(gold, gm, Vector3(0, 0.004, -0.03), envelope)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.3, 0.12, 0.3)
	cs.shape = sh
	envelope.add_child(cs)

## The player pressed use on one of our things. Returns the message to show.
func use(what: String, body: Node) -> String:
	match what:
		"envelope":
			if not done.has("envelope_warned"):
				done["envelope_warned"] = true
				return "地上有一個紅包，封口沒黏。\n老一輩說路邊的紅包不要撿，撿了就是答應冥婚。\n（再按一次就撿起來）"
			return _take_envelope()
		"shrine":
			return _throw_blocks(body)
	return ""

func _take_envelope() -> String:
	if took_envelope or envelope == null:
		return ""
	took_envelope = true
	var at := envelope.global_position
	envelope.queue_free()
	envelope = null
	_bump(0.45)
	building.play_at("Suona", at + Vector3(0, 2.0, -6.0), -4.0, 1.0)
	building.disturb(at, 12.0, 1.0)
	# the corridor goes wedding-red for a while
	var f: int = building.floor_at(at.y + 0.3)
	for fl in building.flickers:
		var l: Light3D = fl.light
		if is_instance_valid(l) and building.floor_at(l.global_position.y) == f:
			var old := l.light_color
			l.light_color = Color(1.0, 0.18, 0.12)
			get_tree().create_timer(20.0).timeout.connect(func(): if is_instance_valid(l): l.light_color = old)
	# BE-1 《入贅》: picking it up is saying yes (eggs.gd)
	if building.get("eggs"):
		building.eggs.bad_envelope()
	else:
		var p := _player()
		if p:
			get_tree().create_timer(4.0).timeout.connect(func(): _spawn_slippers(p.current_floor(), true))
		building.story.emit("envelope")
	return "紅包裡是一撮頭髮，和一張寫著生辰八字的紅紙。"

# --- slippers that come closer ---------------------------------------------------------------

func _make_slippers() -> Node3D:
	var n := Node3D.new()
	var m := _flat_mat(Color(0.6, 0.06, 0.05), 0.55)
	for s in [-1.0, 1.0]:
		var sole := BoxMesh.new()
		sole.size = Vector3(0.095, 0.022, 0.26)
		_mi(sole, m, Vector3(s * 0.065, 0.011, 0), n)
		var strap := CylinderMesh.new()
		strap.top_radius = 0.05; strap.bottom_radius = 0.05; strap.height = 0.1; strap.radial_segments = 12
		var st := _mi(strap, m, Vector3(s * 0.065, 0.024, -0.06), n)
		st.rotation.z = PI * 0.5
		st.scale = Vector3(0.5, 1.0, 0.6)
	add_child(n)
	return n

## Somewhere on floor f you'll walk past: the landing, facing the corridor.
func _spawn_slippers(f: int, behind_player: bool) -> void:
	if f < 1 or f >= building.floors:
		return
	if slippers == null:
		slippers = _make_slippers()
	var p := _player()
	var pos: Vector3 = building.landing(f)
	if not behind_player and p and p.global_position.distance_to(pos) < 3.5:
		# not while you're standing there: they wait until you've gone a little way
		get_tree().create_timer(3.0).timeout.connect(func(): if p.current_floor() == f: _spawn_slippers(f, false))
		return
	if behind_player and p and p.current_floor() == f:
		var back: Vector3 = p.global_transform.basis.z
		back.y = 0.0
		var from: Vector3 = p.global_position + Vector3.UP * 0.5
		var q := PhysicsRayQueryParameters3D.create(from, from + back.normalized() * 6.0, 1 | 2)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		var d := 6.0 if hit.is_empty() else from.distance_to(hit.position) - 0.5
		pos = p.global_position + back.normalized() * clampf(d, 1.5, 6.0)
	pos.y = _ground(pos)
	slippers.global_position = pos
	if p and Vector2(p.global_position.x - pos.x, p.global_position.z - pos.z).length() > 0.2:
		slippers.look_at(Vector3(p.global_position.x, pos.y, p.global_position.z), Vector3.UP)
	slippers.visible = true
	_slip_floor = f
	_slip_moves = 0
	_slip_seen = 0.0

func _ground(pos: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.0, pos - Vector3.UP * 3.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return pos.y if hit.is_empty() else hit.position.y + 0.002

func _update_slippers(p: Node3D, dt: float) -> void:
	if slippers == null or not slippers.visible or p.current_floor() != _slip_floor:
		return
	var at := slippers.global_position + Vector3.UP * 0.05
	var d := at.distance_to(p.global_position)
	if _seen(p, at):
		_slip_t = 0.0
		if d < 3.0:
			_slip_seen += dt
			if _slip_seen > 1.2 and not done.has("slip_said_%d" % _slip_floor):
				done["slip_said_%d" % _slip_floor] = true
				building.story.emit("near")
				_bump(0.15)
		return
	_slip_t += dt
	if _slip_t < 1.6 or d < 2.0 or _slip_moves >= 6:
		return
	_slip_t = 0.0
	var to := p.global_position - slippers.global_position
	to.y = 0.0
	var step := minf(1.4, to.length() - 1.6)
	if step <= 0.2:
		return
	var target := slippers.global_position + to.normalized() * step
	var q := PhysicsRayQueryParameters3D.create(slippers.global_position + Vector3.UP * 0.15, target + Vector3.UP * 0.15, 1 | 2)
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return
	target.y = _ground(target)
	slippers.global_position = target
	slippers.look_at(Vector3(p.global_position.x, target.y, p.global_position.z), Vector3.UP)
	_slip_moves += 1
	_bump(0.06)
	if randf() < 0.5:
		building.play_at(building.step_key(target), target, -22.0, 1.25)

# --- the door slams behind you -------------------------------------------------------------

func _check_slam(p: Node3D, dt: float) -> void:
	var inside := false
	for a in building.anomalies:
		if a.cleared and not a.final and a.center.distance_to(p.global_position + Vector3.UP) < 2.6:
			inside = true
	_slam_t = _slam_t + dt if inside else 0.0
	if _slam_t < 1.4:
		return
	var best = null
	var bd := 7.0
	for d in building.doors:
		if d.gate or not d.open:
			continue
		var dd: float = d.hinge.global_position.distance_to(p.global_position)
		if dd < bd:
			bd = dd
			best = d
	done["slam"] = true
	if best == null:
		return
	best.open = false
	best.alpha = minf(best.alpha, 0.12)   # it doesn't swing shut, it slams
	building.play_at("DoorSlam", best.hinge.global_position + Vector3(0, 1.0, 0), 4.0, 0.95)
	building.disturb(best.hinge.global_position, 6.0, 0.8)
	_bump(0.3)
	building.story.emit("slam")

# --- 3F: the power goes, the chanting starts --------------------------------------------------

func _start_blackout(f: int) -> void:
	done["blackout"] = true
	var lo: float = f * building.floor_height_m() - 0.5
	var hi: float = (f + 1) * building.floor_height_m()
	for fl in building.flickers:
		var l: Light3D = fl.light
		if not is_instance_valid(l) or l.global_position.y < lo or l.global_position.y > hi:
			continue
		if l.light_color.r > 0.9 and l.light_color.g < 0.4:
			continue    # the red altar lamps stay lit
		_blackout.append([fl, fl.base, fl.glow_base if fl.glow else 0.0, fl.chaos])
		fl.base = 0.0
		fl.chaos = 0.0
		l.light_energy = 0.0
		if fl.glow:
			fl.glow.emission_energy_multiplier = 0.0
			fl.glow_base = 0.0
	_blackout_t = 22.0
	var p := _player()
	building.play_2d("PowerDown", 0.0, 0.8)
	if p.has_method("flash_out"):
		p.flash_out(2.5)
	_bump(0.5)
	if building.sounds.has("Chant"):
		_chant = AudioStreamPlayer3D.new()
		_chant.bus = "SFX"
		_chant.stream = building.sounds["Chant"]
		_chant.volume_db = -4.0
		_chant.max_distance = 26.0
		_chant.unit_size = 5.0
		add_child(_chant)
		_chant.global_position = building.far_point(f) + Vector3.UP * 0.4
		_chant.play()
	building.story.emit("blackout")

func _update_blackout(dt: float) -> void:
	if _blackout_t <= 0.0:
		return
	_blackout_t -= dt
	if _chant and _blackout_t < 3.0:
		_chant.volume_db -= dt * 15.0
	if _blackout_t <= 0.0:
		_end_blackout()

func _end_blackout() -> void:
	_blackout_t = 0.0
	for e in _blackout:
		var fl: Dictionary = e[0]
		fl.base = e[1]
		fl.chaos = maxf(e[3], 0.25)
		if fl.glow:
			fl.glow_base = e[2]
		fl.boost = 1.0
	_blackout.clear()
	if _chant:
		_chant.queue_free()
		_chant = null
	building.play_2d("Click", -4.0, 0.6)

# --- 4F: the phone, and the paper effigies -----------------------------------------------------

func _start_phone(f: int) -> void:
	done["phone"] = true
	if not building.sounds.has("Phone"):
		return
	_phone = AudioStreamPlayer3D.new()
	_phone.bus = "SFX"
	_phone.stream = building.sounds["Phone"]
	_phone.max_distance = 22.0
	_phone.unit_size = 4.0
	add_child(_phone)
	_phone.global_position = building.G(1200, building.UY(1 if randf() < 0.5 else -1, 250), f * building.FH + 90)
	_phone.play()
	_phone_t = 22.0

func _update_phone(p: Node3D, dt: float) -> void:
	if _phone == null:
		return
	_phone_t -= dt
	if not _phone.playing and _phone_t > 0.0:
		_phone.play()
	if _phone_t <= 0.0 or _phone.global_position.distance_to(p.global_position) < 2.2:
		var at := _phone.global_position
		_phone.queue_free()
		_phone = null
		building.play_at("Click", at, 0.0, 0.7)
		_bump(0.2)
		building.story.emit("phone")

## 金童玉女: the paper boy and girl burned at funerals, standing in the corridor facing the wall.
func _make_effigy(robe: Color, girl: bool) -> Array:
	var body := Node3D.new()
	add_child(body)
	var paper := _flat_mat(robe, 0.9)
	var trim := _flat_mat(Color(0.88, 0.68, 0.2), 0.6)
	var face := _flat_mat(Color(0.95, 0.93, 0.88), 0.85)
	var black := _flat_mat(Color(0.02, 0.02, 0.02), 0.7)
	var rouge := _flat_mat(Color(0.9, 0.3, 0.35), 0.8)
	# bamboo-and-paper robe: a cone skirt, a narrower top, long flat sleeves
	var skirt := CylinderMesh.new()
	skirt.top_radius = 0.13; skirt.bottom_radius = 0.24; skirt.height = 0.62; skirt.radial_segments = 10
	_mi(skirt, paper, Vector3(0, 0.31, 0), body)
	var hem := CylinderMesh.new()
	hem.top_radius = 0.242; hem.bottom_radius = 0.245; hem.height = 0.05; hem.radial_segments = 10
	_mi(hem, trim, Vector3(0, 0.03, 0), body)
	var top := CylinderMesh.new()
	top.top_radius = 0.1; top.bottom_radius = 0.135; top.height = 0.36; top.radial_segments = 10
	_mi(top, paper, Vector3(0, 0.8, 0), body)
	var belt := CylinderMesh.new()
	belt.top_radius = 0.137; belt.bottom_radius = 0.137; belt.height = 0.04; belt.radial_segments = 10
	_mi(belt, trim, Vector3(0, 0.63, 0), body)
	for s in [-1.0, 1.0]:
		var sl := BoxMesh.new()
		sl.size = Vector3(0.09, 0.32, 0.06)
		var arm := _mi(sl, paper, Vector3(s * 0.15, 0.78, 0.02), body)
		arm.rotation.z = s * 0.18
		var hand := BoxMesh.new()
		hand.size = Vector3(0.05, 0.05, 0.03)
		_mi(hand, face, Vector3(s * 0.17, 0.6, 0.05), body)
	var head := Node3D.new()
	head.position = Vector3(0, 1.08, 0)
	body.add_child(head)
	var hm := SphereMesh.new()
	hm.radius = 0.1; hm.height = 0.22; hm.radial_segments = 16; hm.rings = 8
	_mi(hm, face, Vector3.ZERO, head)
	# painted face: black eyes, red cheeks, a small red mouth (faces +Z)
	for s in [-1.0, 1.0]:
		var e := SphereMesh.new()
		e.radius = 0.012; e.height = 0.01; e.radial_segments = 8; e.rings = 4
		_mi(e, black, Vector3(s * 0.035, 0.015, 0.092), head)
		var c := SphereMesh.new()
		c.radius = 0.022; c.height = 0.008; c.radial_segments = 8; c.rings = 4
		var ch := _mi(c, rouge, Vector3(s * 0.05, -0.025, 0.083), head)
		ch.rotation.y = s * 0.5
	var mo := SphereMesh.new()
	mo.radius = 0.01; mo.height = 0.006; mo.radial_segments = 8; mo.rings = 4
	_mi(mo, rouge, Vector3(0, -0.05, 0.092), head)
	var hair := SphereMesh.new()
	hair.radius = 0.104; hair.height = 0.13; hair.radial_segments = 16; hair.rings = 6
	_mi(hair, black, Vector3(0, 0.05, -0.012), head)
	if girl:
		for s in [-1.0, 1.0]:
			var bun := SphereMesh.new()
			bun.radius = 0.04; bun.height = 0.08
			_mi(bun, black, Vector3(s * 0.07, 0.1, -0.01), head)
	else:
		var bun := SphereMesh.new()
		bun.radius = 0.045; bun.height = 0.09
		_mi(bun, black, Vector3(0, 0.13, -0.03), head)
	return [body, head, 0]

func _place_effigies(f: int) -> void:
	done["effigy"] = true
	var spots := [building.G(1440, building.UY(-1, 40), f * building.FH), building.G(1440, building.UY(-1, 94), f * building.FH)]
	var k := 0
	for s in spots:
		var e := _make_effigy(Color(0.7, 0.1, 0.08) if k == 0 else Color(0.12, 0.42, 0.3), k == 0)
		var body: Node3D = e[0]
		var pos: Vector3 = s
		pos.y = _ground(pos + Vector3.UP * 0.2)
		body.global_position = pos
		body.rotation.y = PI    # facing the far wall, backs to the stairs
		effigies.append(e)
		k += 1

func _update_effigies(p: Node3D, dt: float) -> void:
	if effigies.is_empty():
		return
	var any_seen := false
	for e in effigies:
		if _seen(p, (e[0] as Node3D).global_position + Vector3.UP * 1.0, 0.5):
			any_seen = true
	if any_seen:
		if _eff_hidden > 2.0:
			# you looked back: they've turned a little further toward you
			_bump(0.12)
			building.play_at("Paper", (effigies[0][0] as Node3D).global_position + Vector3.UP, -10.0, 1.0)
		_eff_hidden = 0.0
		return
	_eff_hidden += dt
	if _eff_hidden > 2.0 and _eff_hidden - dt <= 2.0:
		for e in effigies:
			var body: Node3D = e[0]
			var head: Node3D = e[1]
			e[2] += 1
			var to := p.global_position - body.global_position
			var want := atan2(to.x, to.z)
			if e[2] <= 2:
				head.rotation.y = angle_difference(body.rotation.y, want) * 0.5 * e[2]
			else:
				# the whole body now, and the head a little too far
				body.rotation.y = lerp_angle(body.rotation.y, want, 0.6)
				head.rotation.y = 0.35 * (1.0 if randf() < 0.5 else -1.0)
				head.rotation.z = 0.3

# --- 擲筊: ask the altar -------------------------------------------------------------------------

func _throw_blocks(body: Node) -> String:
	var host: Node3D = (body as Node3D).get_parent()
	var at: Vector3 = host.to_global(body.get_meta("drop_local", (body as Node3D).position))
	var p0 := _player()
	var hands: Node3D = p0.get("hands") if p0 else null
	var animate: bool = hands != null and DisplayServer.get_name() != "headless"
	if animate and hands.throwing():
		return ""
	for b in _blocks:
		if is_instance_valid(b):
			b.queue_free()
	_blocks.clear()
	var r := randf()
	var result := 0 if r < 0.5 else (1 if r < 0.75 else 2)   # 聖筊, 笑筊, 陰筊
	var red := _flat_mat(Color(0.55, 0.06, 0.04), 0.5)
	for k in 2:
		# a crescent of red wood: flat face and round back
		var n := Node3D.new()
		add_child(n)
		var m := SphereMesh.new()
		m.radius = 0.05; m.height = 0.05; m.is_hemisphere = true; m.radial_segments = 12; m.rings = 6
		var mi := _mi(m, red, Vector3.ZERO, n)
		mi.scale = Vector3(0.55, 0.7, 1.6)
		var flat_up: bool = (k == 0) if result == 0 else (result == 1)
		n.global_position = at + Vector3((k - 0.5) * 0.22 + randf_range(-0.04, 0.04), 0.036 if flat_up else 0.002, randf_range(-0.05, 0.05))
		n.rotation = Vector3(PI if flat_up else 0.0, randf_range(-PI, PI), 0)
		_blocks.append(n)
	if animate:
		# the hands cup the blocks, ask, and let them fall; the answer once they lie still
		var finals: Array = []
		for n in _blocks:
			finals.append((n as Node3D).global_transform)
		hands.throw_blocks(_blocks, finals, at, func():
			var msg := _jiao_result(result, at)
			if msg != "" and p0.hud:
				p0.hud.show_message(msg, 3.5))
		return ""
	for k in 3:
		get_tree().create_timer(0.08 + k * 0.13).timeout.connect(func(): building.play_at("WoodDrop", at, -6.0 - k * 4.0, randf_range(0.95, 1.15)))
	return _jiao_result(result, at)

func _jiao_result(result: int, at: Vector3) -> String:
	match result:
		0:
			_yin_streak = 0
			_bump(-0.25)
			if _blackout_t > 0.0:
				_end_blackout()
			return "聖筊，一正一反。\n神明准了。"
		1:
			_yin_streak = 0
			return "笑筊，兩個都是平面朝上。\n神明在笑，再問一次。"
	_yin_streak += 1
	_bump(0.2)
	if _yin_streak >= 3:
		_yin_streak = 0
		building.disturb(at, 14.0, 1.0)
		building.play_at("Thud", at + Vector3.UP * 1.6, 0.0, 0.7)
		var p := _player()
		if p and p.has_method("flash_out"):
			p.flash_out(1.5)
		building.story.emit("yinjiao")
		# BE-3 《大凶》 (eggs.gd)
		if building.get("eggs"):
			building.eggs.bad_blocks(at)
		return "第三次陰筊。\n神桌上的遺照，倒了下來。"
	return "陰筊，兩個都蓋著。\n神明不准。"

# --- someone runs across the floor above; joss paper in the stairwell ---------------------------

func _run_above(p: Node3D) -> void:
	var up: float = building.floor_height_m() - 0.25
	var side: Vector3 = p.global_transform.basis.x
	var start: Vector3 = p.global_position + Vector3(0, up + 1.0, 0) - side * 3.0
	for k in 8:
		var pos := start + side * (k * 0.8)
		get_tree().create_timer(k * 0.26).timeout.connect(func():
			building.play_at(building.step_key(pos - Vector3(0, 0.5, 0)), pos, 2.0, randf_range(0.85, 0.95)))
	get_tree().create_timer(8 * 0.26 + 0.4).timeout.connect(func(): building.play_at("Thud", start + side * 6.4, 0.0, 0.7))
	_bump(0.15)

func _start_paper() -> void:
	_paper = CPUParticles3D.new()
	add_child(_paper)
	_paper.position = building.G(250, 0, building.floors * building.FH)
	var q := QuadMesh.new()
	q.size = Vector2(0.11, 0.11)
	var m := _flat_mat(Color(0.8, 0.64, 0.22), 0.9)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	_paper.mesh = q
	_paper.amount = 14 if building.mobile else 30
	_paper.lifetime = 14.0
	_paper.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_paper.emission_box_extents = Vector3(1.0, 0.2, 1.4)
	_paper.direction = Vector3(0, -1, 0)
	_paper.spread = 25.0
	_paper.gravity = Vector3(0, -0.7, 0)
	_paper.initial_velocity_min = 0.1
	_paper.initial_velocity_max = 0.3
	_paper.angular_velocity_min = -90.0
	_paper.angular_velocity_max = 90.0
	_paper.damping_min = 0.3
	_paper.damping_max = 0.6
	_paper.emitting = true

## The true route: on the roof everything goes quiet but the wind (eggs.gd).
func silence() -> void:
	silenced = true
	if _blackout_t > 0.0:
		_end_blackout()
	if slippers:
		slippers.visible = false
	if _chant:
		_chant.queue_free()
		_chant = null
	if _phone:
		_phone.stop()
	if _paper:
		_paper.emitting = false
	unease = 0.0


# --- 紅衣女: the woman in red ------------------------------------------------------------------

## Where the camera's view runs a long way down a corridor: a spot on the floor 6-9 m off.
func _far_spot(p: Node3D) -> Variant:
	var cam: Camera3D = p.cam
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.5:
		return null
	fwd = fwd.normalized()
	var from: Vector3 = p.global_position + Vector3.UP * 1.0
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 11.0, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var d := 11.0 if hit.is_empty() else from.distance_to(hit.position)
	if d < 6.5:
		return null
	var at := from + fwd * minf(d - 0.8, 9.0)
	at.y = _ground(at)
	if absf(at.y - p.global_position.y) > 0.6:
		return null
	return at

func _face_to(n: Node3D, p: Node3D) -> void:
	var t: Vector3 = p.global_position
	t.y = n.global_position.y
	if t.distance_to(n.global_position) > 0.05:
		n.look_at(t, Vector3.UP)

func _try_bride(p: Node3D) -> void:
	var at = _far_spot(p)
	if at == null:
		return
	done["bride"] = true
	_bride_busy = true
	p.flash_out(0.6)
	building.play_2d("Click", -6.0, 0.5)
	get_tree().create_timer(0.25).timeout.connect(func() -> void:
		bride = Ghost.build(self, 1)
		if bride == null:
			return
		bride.global_position = at
		_face_to(bride, p)
		Ghost.bow(bride, true)
		_bride_stage = 0
		_bride_seen = 0.0
		_bride_unseen = 0.0
		_bride_busy = false
		building.play_at("Breath", at + Vector3.UP * 1.4, -8.0, 0.8)
		_bump(0.25))

func _update_bride(p: Node3D, dt: float) -> void:
	if bride == null or _bride_busy:
		return
	var head: Vector3 = bride.global_position + Vector3.UP * 1.3
	var d := Vector2(bride.global_position.x - p.global_position.x, bride.global_position.z - p.global_position.z).length()
	if _seen(p, head, 0.75):
		_bride_seen += dt
		_bride_unseen = 0.0
	else:
		_bride_unseen += dt
		if _bride_unseen > 9.0:
			bride.queue_free()
			bride = null
			return
	# looked at long enough, or walked up to her: the torch dies and she is nearer
	if _bride_seen > 1.4 or d < 2.2:
		_bride_seen = 0.0
		_bride_busy = true
		_bride_stage += 1
		if _bride_stage >= 3 or d < 2.2:
			_jump(p)
			return
		p.flash_out(0.55)
		_bump(0.2)
		get_tree().create_timer(0.3).timeout.connect(func() -> void:
			if bride == null:
				return
			var to := p.global_position - bride.global_position
			to.y = 0.0
			var nd := maxf(to.length() * 0.45, 2.4)
			var at: Vector3 = p.global_position - to.normalized() * nd
			at.y = _ground(at)
			bride.global_position = at
			_face_to(bride, p)
			_bride_busy = false)

## She is right in front of you, head up, face lit, screaming. Then she is gone.
func _jump(p: Node3D) -> void:
	p.flash_out(0.18)
	get_tree().create_timer(0.12).timeout.connect(func() -> void:
		if bride == null:
			return
		var cam: Camera3D = p.cam
		var fwd := -cam.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		Ghost.bow(bride, false)
		# feet so that her face is 0.45 m in front of the eyes, at eye height
		var face_off: Vector3 = Ghost.face(bride) - bride.global_position
		var want: Vector3 = cam.global_position + fwd * 0.45
		bride.global_position = Vector3(want.x, want.y - face_off.y + 0.02, want.z)
		_face_to(bride, p)
		Ghost.light_face(bride, 1.5)
		building.play_2d("Scream", 6.0, 0.92)
		building.play_2d("Stinger", 4.0)
		_bump(1.0)
		building.story.emit("bride")
		get_tree().create_timer(0.75).timeout.connect(func() -> void:
			p.flash_out(1.3)
			get_tree().create_timer(0.15).timeout.connect(func() -> void:
				if bride:
					bride.queue_free()
					bride = null
				_bride_busy = false)))

## In a mirror: standing behind you. Turn round and nobody is there. Look back: at your shoulder.
func _update_mirror(p: Node3D, dt: float) -> void:
	var eggs = building.get("eggs")
	if eggs == null or eggs.get("mirrors") == null:
		return
	var m = eggs.mirrors.live_one()
	var cam: Camera3D = p.cam
	var looking := false
	if m != null:
		var to: Vector3 = (m.c as Vector3) - cam.global_position
		looking = to.length() < 2.6 and to.normalized().dot(-cam.global_transform.basis.z) > 0.8
	var back := cam.global_transform.basis.z
	back.y = 0.0
	back = back.normalized()
	match _mirror_stage:
		0:
			_mirror_t = _mirror_t + dt if looking and building.cleared_count >= 1 else 0.0
			if _mirror_t > 1.3:
				_mirror_her = Ghost.build(self, L_ME)
				if _mirror_her == null:
					done["mirror_her"] = true
					return
				# a step behind and off to one side, so the mirror shows her past your own shoulder
				var at: Vector3 = p.global_position + back * 1.2 + cam.global_transform.basis.x * 0.55
				at.y = _ground(at)
				_mirror_her.global_position = at
				_face_to(_mirror_her, p)
				Ghost.bow(_mirror_her, true)
				Ghost.light_face(_mirror_her, 1.0)
				building.play_2d("Breath", -12.0, 0.85)
				_bump(0.25)
				_mirror_stage = 1
				_mirror_t = 0.0
		1:
			_mirror_t += dt
			if not looking:
				# you turned round: nobody
				_mirror_her.visible = false
				_mirror_stage = 2
				_mirror_t = 0.0
			elif _mirror_t > 4.0:
				_mirror_stage = 2      # you didn't turn round: she comes anyway
				_mirror_t = 1.0
		2:
			_mirror_t = _mirror_t + dt if looking else 0.0
			if _mirror_t > 0.5:
				var at: Vector3 = p.global_position + back * 0.4 + cam.global_transform.basis.x * 0.3
				at.y = _ground(at)
				_mirror_her.global_position = at
				_face_to(_mirror_her, p)
				Ghost.bow(_mirror_her, false)
				Ghost.light_face(_mirror_her, 2.6)
				_mirror_her.visible = true
				building.play_2d("Scream", 4.0, 1.0)
				building.play_2d("Stinger", 2.0)
				_bump(1.0)
				building.story.emit("mirror_her")
				done["mirror_her"] = true
				var her := _mirror_her
				get_tree().create_timer(0.9).timeout.connect(func() -> void:
					p.flash_out(1.0)
					get_tree().create_timer(0.15).timeout.connect(func() -> void:
						if is_instance_valid(her):
							her.queue_free()))
				_mirror_her = null
				_mirror_stage = 3

## The second room opened: someone already standing in it, face to the wall.
func _place_room_her(p: Node3D) -> void:
	done["room_her"] = true
	var best = null
	for a in building.anomalies:
		if a.cleared and not a.final:
			best = a
	if best == null:
		return
	_room_her = Ghost.build(self, 1)
	if _room_her == null:
		return
	var c: Vector3 = best.center
	var at := c
	at.y = _ground(c + Vector3.UP * 0.5)
	_room_her.global_position = at
	# her back to the way in
	var t: Vector3 = at + (at - p.global_position)
	t.y = at.y
	if t.distance_to(at) > 0.05:
		_room_her.look_at(t, Vector3.UP)
	Ghost.bow(_room_her, true)
	_room_seen = 0.0

func _update_room_her(p: Node3D, dt: float) -> void:
	if _room_her == null:
		return
	if _seen(p, _room_her.global_position + Vector3.UP * 1.2, 0.8):
		_room_seen += dt
		if _room_seen > 1.6 or _room_her.global_position.distance_to(p.global_position) < 1.6:
			var her := _room_her
			_room_her = null
			p.flash_out(0.5)
			_bump(0.5)
			get_tree().create_timer(0.2).timeout.connect(func() -> void:
				if is_instance_valid(her):
					her.queue_free()
				# and now she is behind you
				var cam: Camera3D = p.cam
				building.play_at("Whisper", cam.global_position + cam.global_transform.basis.z * 0.6, -2.0, 0.9))
