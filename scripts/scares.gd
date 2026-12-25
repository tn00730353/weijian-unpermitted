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

const L := preload("res://scripts/lang.gd")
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
var _phone_gap := 0.0
var _phone_t := 0.0
var envelope: StaticBody3D = null
var took_envelope := false
var slippers: Node3D = null
var _slip_floor := -1
var _slip_t := 0.0
var _slip_moves := 0
var _slip_seen := 0.0
var effigies: Array = []        # [Node3D body, Node3D head, turns, extras]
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
	# real slippers (small_things.gd), red, toes toward -Z
	var b := MeshBuilder.new(building.lib)
	b.whole = true
	preload("res://scripts/small_things.gd").slipper_pair(b, "PaintRed", "Quilt", "PlasticRed")
	for body in b.finalize(n):
		(body as Node).free()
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
		_chant.volume_db = -40.0
		_chant.max_distance = 26.0
		_chant.unit_size = 5.0
		add_child(_chant)
		_chant.global_position = building.far_point(f) + Vector3.UP * 0.4
		_chant.play()
		create_tween().tween_property(_chant, "volume_db", -4.0, 2.5)    # it was already going on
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
	if _phone.playing:
		_phone_gap = randf_range(0.9, 1.6)        # the line's own pause between two rings
	elif _phone_t > 0.0:
		_phone_gap -= dt
		if _phone_gap <= 0.0:
			_phone.play()
	if _phone_t <= 0.0 or _phone.global_position.distance_to(p.global_position) < 2.2:
		var at := _phone.global_position
		_phone.queue_free()
		_phone = null
		building.play_at("Click", at, 0.0, 0.7)
		_bump(0.2)
		building.story.emit("phone")

## 金童玉女: the paper boy and girl burned at funerals, standing in the corridor facing the wall.
## Bamboo frames in stiff folded paper, painted faces, a soul banner and a red lantern. Whenever
## you look away they turn a little more, and later step closer, stopping just out of reach.
const EFF_HEAD_R := 0.088
const EFF_HEAD_H := 0.228
const EFF_EYE_E := 0.13      # eye height on the head (radians of elevation)
const EFF_EYE_A := 0.3       # eye spread (radians of azimuth)
var _eff_t := 0.0
var _eff_near := 0.0
var _eff_light: OmniLight3D = null

## A point on the head's surface (and its outward normal) at azimuth a, elevation e, face at +Z.
func _eff_on_head(a: float, e: float, lift: float = 1.0) -> Array:
	var n := Vector3(cos(e) * sin(a), sin(e), cos(e) * cos(a))
	var p := Vector3(n.x * EFF_HEAD_R, n.y * EFF_HEAD_H * 0.5, n.z * EFF_HEAD_R) * lift
	return [p, Vector3(n.x / EFF_HEAD_R, n.y / (EFF_HEAD_H * 0.5), n.z / EFF_HEAD_R).normalized()]

## The painted face, wrapped round a sphere (u = azimuth, v = top to bottom, face at u = 0.5).
func _eff_face_tex(girl: bool) -> ImageTexture:
	var W := 512
	var H := 256
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var skin := Color(0.95, 0.92, 0.86)
	var hair := Color(0.025, 0.025, 0.03)
	img.fill(skin)
	# the hair: low on the sides and back, a fringe (girl) or a high bald brow (boy) in front
	for x in W:
		var a := absf((float(x) / W - 0.5) * TAU)
		var front := 0.3 if girl else 0.48
		if girl and a < 0.62:
			front = 0.27
		var line := lerpf(front, -0.72, smoothstep(0.85, 1.9, a))
		var row := int(clampf((0.5 - line / PI) * H, 0, H))
		img.fill_rect(Rect2i(x, 0, 1, row), hair)
	# the features: only the front of the head needs a closer look
	var x0 := int(W * (0.5 - 0.15))
	var x1 := int(W * (0.5 + 0.15))
	var y0 := int(H * (0.5 - 0.42 / PI))
	var y1 := int(H * (0.5 + 0.34 / PI))
	var brow := Color(0.12, 0.1, 0.1)
	var lid := Color(0.05, 0.04, 0.04)
	var white := Color(0.99, 0.98, 0.95)
	var blush := Color(0.93, 0.36, 0.42)
	var lip := Color(0.78, 0.04, 0.07)
	for y in range(y0, y1):
		var e := (0.5 - (float(y) + 0.5) / H) * PI
		for x in range(x0, x1):
			var a := ((float(x) + 0.5) / W - 0.5) * TAU
			var c := img.get_pixel(x, y)
			if c.r < 0.2:
				continue    # under the hair
			var s := absf(a)
			# rouge: round cheeks, and a pink wash over the eyelids
			var dc := Vector2((s - 0.42) / 0.19, (e + 0.03) / 0.15).length()
			if dc < 1.0:
				c = c.lerp(blush, 0.62 * (1.0 - smoothstep(0.3, 1.0, dc)))
			var dl := Vector2((s - EFF_EYE_A) / 0.2, (e - EFF_EYE_E - 0.06) / 0.07).length()
			if dl < 1.0:
				c = c.lerp(blush, 0.35 * (1.0 - smoothstep(0.4, 1.0, dl)))
			# willow-leaf brows, thin and high
			var bx := (s - 0.31) / 0.17
			if absf(bx) < 1.0:
				var by := EFF_EYE_E + 0.12 + 0.035 * (1.0 - bx * bx) - 0.02 * bx
				if absf(e - by) < 0.011 * (1.0 - absf(bx) * 0.7):
					c = brow
			# almond eyes: white, a heavy upper lid line flicking up at the outer corner
			var ex := (s - EFF_EYE_A) / 0.135
			if absf(ex) < 1.0:
				var lift := 0.012 * ex
				var top := EFF_EYE_E + lift + 0.034 * (1.0 - ex * ex)
				var bot := EFF_EYE_E + lift - 0.02 * (1.0 - ex * ex)
				if e < top and e > bot:
					c = white
				if e >= top and e < top + 0.016 + 0.01 * maxf(ex, 0.0):
					c = lid
				if e <= bot and e > bot - 0.007:
					c = c.lerp(lid, 0.6)
			if ex >= 1.0 and ex < 1.35:
				var tail := EFF_EYE_E + 0.012 + (ex - 1.0) * 0.06
				if absf(e - tail) < 0.008:
					c = lid
			# a hint of nose, two dots
			if absf(s - 0.035) < 0.012 and absf(e + 0.06) < 0.008:
				c = c.lerp(Color(0.6, 0.35, 0.33), 0.7)
			# a small red mouth, a cherry with a dark parting
			var mx := a / 0.075
			if absf(mx) < 1.0:
				var mh := 0.03 * sqrt(1.0 - mx * mx)
				var mc := -0.17 - 0.008 * mx * mx
				if absf(e - mc) < mh:
					c = lip
					if absf(e - mc) < 0.004:
						c = Color(0.3, 0.0, 0.02)
			# the boy's red forehead dot
			if not girl and Vector2(a / 0.035, (e - 0.37) / 0.035).length() < 1.0:
				c = Color(0.85, 0.05, 0.06)
			# old powder: faint yellowing and water stains
			var stain := sin(a * 23.0 + e * 7.0) * sin(e * 31.0 - a * 5.0)
			if stain > 0.82:
				c = c.lerp(Color(0.78, 0.7, 0.55), (stain - 0.82) * 1.6)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## Folded paper: vertical creases, a printed lattice, gold bands at the hem.
func _eff_paper_tex(base: Color, bands: bool) -> ImageTexture:
	var W := 128
	var H := 256
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(base)
	var gold := Color(0.9, 0.7, 0.25)
	var dark := base.darkened(0.25)
	var light := base.lightened(0.12)
	# each sheet is a little different, and every crease has a light and a dark side
	dark = base.darkened(0.12)
	light = base.lightened(0.06)
	var sheet := W / 8
	for k in 8:
		var shade := 1.0 + (sin(float(k) * 2.7) * 0.03)
		img.fill_rect(Rect2i(k * sheet, 0, sheet, H), Color(base.r * shade, base.g * shade, base.b * shade))
		img.fill_rect(Rect2i(k * sheet, 0, 1, H), dark)
		img.fill_rect(Rect2i(k * sheet + 1, 0, 1, H), light)
	# horizontal seams where the sheets were pasted
	for y in [int(H * 0.34), int(H * 0.62)]:
		img.fill_rect(Rect2i(0, y, W, 1), dark)
	# a printed pattern of little gold coins
	# printed gold roundels, sparse, a ring with a dot
	for y in range(14, int(H * 0.76), 30):
		for x in range(8 + (y / 30 % 2) * 16, W - 4, 32):
			for k in 16:
				var t := float(k) / 16.0 * TAU
				img.set_pixel(x + int(round(cos(t) * 4.0)), y + int(round(sin(t) * 4.0)), gold)
			img.fill_rect(Rect2i(x - 1, y - 1, 2, 2), gold)
	if bands:
		var b0 := int(H * 0.82)
		img.fill_rect(Rect2i(0, b0, W, H - b0), gold)
		img.fill_rect(Rect2i(0, b0 + 4, W, 2), Color(0.1, 0.06, 0.03))
		img.fill_rect(Rect2i(0, H - 8, W, 2), Color(0.1, 0.06, 0.03))
		for x in range(0, W, 8):
			img.fill_rect(Rect2i(x + 2, b0 + 10, 4, 10), base)
			img.fill_rect(Rect2i(x + 3, b0 + 13, 2, 4), gold)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _eff_mat(t: Texture2D, rough: float = 0.92) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.roughness = rough
	# paper glows a little where the torch comes through it
	m.backlight_enabled = true
	m.backlight = Color(0.25, 0.2, 0.15)
	return m

func _eff_cyl(top: float, bot: float, h: float, segs: int, mat: Material, at: Vector3, parent: Node3D) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top; c.bottom_radius = bot; c.height = h; c.radial_segments = segs; c.rings = 1
	var mi := _mi(c, mat, at, parent)
	mi.rotation.y = PI / segs    # a flat face to the front, not a ridge
	return mi

func _eff_box(size: Vector3, mat: Material, at: Vector3, parent: Node3D) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mi(b, mat, at, parent)

## side: which way the boy's banner hangs (away from the girl).
func _make_effigy(robe: Color, girl: bool, side: float = 1.0) -> Array:
	var body := Node3D.new()
	body.name = "Effigy"
	add_child(body)
	var paper := _eff_mat(_eff_paper_tex(robe, true))
	var plain := _eff_mat(_eff_paper_tex(robe, false))
	var inner := _eff_mat(_eff_paper_tex(Color(0.92, 0.82, 0.3) if girl else Color(0.85, 0.15, 0.1), false))
	var gold := _flat_mat(Color(0.88, 0.66, 0.22), 0.45)
	gold.metallic = 0.4
	var skin := _flat_mat(Color(0.95, 0.92, 0.86), 0.85)
	var black := _flat_mat(Color(0.02, 0.02, 0.025), 0.55)
	var wood := _flat_mat(Color(0.28, 0.17, 0.09), 0.8)
	var bamboo := _flat_mat(Color(0.72, 0.62, 0.38), 0.7)
	var red := _flat_mat(Color(0.7, 0.04, 0.04), 0.7)
	# the wooden stand they are lashed to, and the bamboo legs under the hem
	_eff_box(Vector3(0.4, 0.035, 0.32), wood, Vector3(0, 0.0175, 0), body)
	for s in [-1.0, 1.0]:
		var leg := _eff_cyl(0.011, 0.012, 0.16, 6, bamboo, Vector3(s * 0.065, 0.11, 0), body)
		leg.rotation.y = 0.0
		var shoe := _eff_box(Vector3(0.065, 0.045, 0.12), black, Vector3(s * 0.065, 0.057, 0.025), body)
		shoe.rotation.y = s * 0.08
		_eff_box(Vector3(0.067, 0.012, 0.122), skin, Vector3(s * 0.065, 0.041, 0.025), body).rotation.y = s * 0.08
	# the robe: a stiff faceted skirt, a narrower top, sloping shoulders, a gold collar
	_eff_cyl(0.145, 0.215, 0.5, 8, paper, Vector3(0, 0.4, 0), body)
	_eff_cyl(0.152, 0.152, 0.04, 8, gold, Vector3(0, 0.66, 0), body)
	_eff_cyl(0.1, 0.145, 0.34, 8, plain, Vector3(0, 0.84, 0), body)
	_eff_cyl(0.055, 0.1, 0.07, 8, plain, Vector3(0, 1.045, 0), body)
	_eff_cyl(0.05, 0.062, 0.035, 8, gold, Vector3(0, 1.085, 0), body)
	_eff_cyl(0.028, 0.034, 0.1, 8, skin, Vector3(0, 1.13, 0), body)
	# a stiff stand-up paper collar round the neck, the inner colour showing at its edge
	_eff_cyl(0.043, 0.056, 0.055, 10, inner, Vector3(0, 1.128, 0), body)
	_eff_cyl(0.045, 0.045, 0.008, 10, gold, Vector3(0, 1.157, 0), body)
	# the front apron, gold-edged, leaning back with the skirt
	var slope := atan((0.215 - 0.145) / 0.5)
	var apron := _eff_box(Vector3(0.12, 0.44, 0.008), gold, Vector3(0, 0.41, 0.172), body)
	apron.rotation.x = -slope
	var ap2 := _eff_box(Vector3(0.09, 0.4, 0.004), inner, Vector3(0, 0.0, 0.005), apron)
	ap2.rotation = Vector3.ZERO
	# two sash ends hanging from the belt
	for s in [-1.0, 1.0]:
		var sash := _eff_box(Vector3(0.025, 0.2, 0.006), red, Vector3(s * 0.085, 0.55, 0.15), body)
		sash.rotation = Vector3(-slope, 0, s * 0.06)
	# the name pasted on the chest
	var tag := _eff_box(Vector3(0.05, 0.19, 0.003), _flat_mat(Color(0.93, 0.86, 0.6) if girl else Color(0.8, 0.1, 0.08), 0.9), Vector3(0, 0.86, 0.118), body)
	tag.rotation.x = -atan((0.145 - 0.1) / 0.34)
	var name_l := Label3D.new()
	name_l.text = "玉\n女" if girl else "金\n童"     # zh only
	name_l.font = load("res://fonts/WeijianSans.ttf")
	name_l.font_size = 64
	name_l.pixel_size = 0.0011
	name_l.line_spacing = -6
	name_l.modulate = Color(0.08, 0.05, 0.04) if girl else Color(0.95, 0.85, 0.4)
	name_l.outline_size = 0
	name_l.shaded = true
	name_l.double_sided = false
	name_l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	name_l.position = Vector3(0, 0, 0.003)
	tag.add_child(name_l)
	# arms bent forward in the long hanging sleeves, white paper hands
	for s in [-1.0, 1.0]:
		var cap := CapsuleMesh.new()
		cap.radius = 0.038; cap.height = 0.27; cap.radial_segments = 8; cap.rings = 2
		var up := _mi(cap, plain, Vector3(s * 0.15, 0.9, 0.0), body)
		up.rotation.z = s * 0.1
		var fore := CapsuleMesh.new()
		fore.radius = 0.037; fore.height = 0.22; fore.radial_segments = 8; fore.rings = 2
		_mi(fore, plain, Vector3(s * 0.135, 0.765, 0.09), body).rotation.x = PI * 0.5
		# the wide sleeve hangs from the forearm like a stiff paper flag
		var sl := CylinderMesh.new()
		sl.top_radius = 0.075; sl.bottom_radius = 0.115; sl.height = 0.27; sl.radial_segments = 8; sl.rings = 1
		var sleeve := _mi(sl, paper, Vector3(s * 0.145, 0.66, 0.1), body)
		sleeve.scale = Vector3(0.32, 1.0, 1.0)
		sleeve.rotation.z = s * 0.05
		var cuff := CylinderMesh.new()
		cuff.top_radius = 0.042; cuff.bottom_radius = 0.042; cuff.height = 0.025; cuff.radial_segments = 8
		_mi(cuff, gold, Vector3(s * 0.135, 0.765, 0.2), body).rotation.x = PI * 0.5
		var hand := SphereMesh.new()
		hand.radius = 0.03; hand.height = 0.06; hand.radial_segments = 10; hand.rings = 5
		var hm := _mi(hand, skin, Vector3(s * 0.13, 0.765, 0.225), body)
		hm.scale = Vector3(0.9, 1.0, 1.3)
	# the head: a painted face, pupils of their own
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.275, 0)
	body.add_child(head)
	var hs := SphereMesh.new()
	hs.radius = EFF_HEAD_R; hs.height = EFF_HEAD_H; hs.radial_segments = 32; hs.rings = 16
	var face_mat := StandardMaterial3D.new()
	face_mat.albedo_texture = _eff_face_tex(girl)
	face_mat.roughness = 0.6
	var face := _mi(hs, face_mat, Vector3.ZERO, head)
	face.rotation.y = PI     # the sphere's u = 0.5 to the front
	var pupils: Array = []
	var pm := SphereMesh.new()
	pm.radius = 0.0105; pm.height = 0.021; pm.radial_segments = 10; pm.rings = 5
	var eye_mat := _flat_mat(Color(0.01, 0.01, 0.01), 0.15)
	for s in [-1.0, 1.0]:
		var at: Array = _eff_on_head(s * EFF_EYE_A, EFF_EYE_E + 0.005, 0.985)
		var pu := _mi(pm, eye_mat, at[0], head)
		pu.scale = Vector3(1.0, 1.0, 0.55)
		pu.basis = Basis.looking_at(-(at[1] as Vector3)) * Basis.from_scale(Vector3(1.0, 1.1, 0.5))
		pupils.append([pu, s])
	# hair: girl with two side buns and red ribbons, boy with a topknot tied in red
	var hair := SphereMesh.new()
	if girl:
		hair.radius = 0.048; hair.height = 0.085
		for s in [-1.0, 1.0]:
			_mi(hair, black, Vector3(s * 0.075, 0.1, -0.015), head)
			var rib := _eff_box(Vector3(0.012, 0.09, 0.03), red, Vector3(s * 0.105, 0.06, -0.01), head)
			rib.rotation.z = s * 0.3
	else:
		hair.radius = 0.042; hair.height = 0.075
		_mi(hair, black, Vector3(0, 0.135, -0.02), head)
		_eff_cyl(0.025, 0.03, 0.02, 8, red, Vector3(0, 0.105, -0.015), head)
	var extra := {"pupils": pupils, "home": Vector3.ZERO, "step": 0, "tilt": 0.0}
	if girl:
		# a red paper lantern hung from her hand, a candle stub glowing inside
		var hang := Node3D.new()
		hang.position = Vector3(-0.13 * side, 0.765, 0.235)
		body.add_child(hang)
		var cord := CylinderMesh.new()
		cord.top_radius = 0.002; cord.bottom_radius = 0.002; cord.height = 0.12
		_mi(cord, black, Vector3(0, -0.06, 0), hang)
		_eff_cyl(0.028, 0.028, 0.018, 8, gold, Vector3(0, -0.125, 0), hang)
		var lant := SphereMesh.new()
		lant.radius = 0.075; lant.height = 0.17; lant.radial_segments = 16; lant.rings = 8
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(0.75, 0.06, 0.04)
		lm.emission_enabled = true
		lm.emission = Color(1.0, 0.25, 0.08)
		lm.emission_energy_multiplier = 0.8
		lm.roughness = 0.8
		var lmi := _mi(lant, lm, Vector3(0, -0.215, 0), hang)
		lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_eff_cyl(0.028, 0.028, 0.018, 8, gold, Vector3(0, -0.305, 0), hang)
		var tas := CylinderMesh.new()
		tas.top_radius = 0.006; tas.bottom_radius = 0.016; tas.height = 0.1
		_mi(tas, red, Vector3(0, -0.365, 0), hang)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.35, 0.15)
		l.light_energy = 0.4
		l.omni_range = 1.8
		l.shadow_enabled = false
		l.position = Vector3(0, -0.215, 0)
		hang.add_child(l)
		extra["lantern"] = hang
		extra["light"] = l
		extra["lamp"] = lm
	else:
		# a white soul banner on a bamboo pole: paper strip with a fringed tail
		var pole := Node3D.new()
		pole.position = Vector3(-0.13 * side, 0.765, 0.245)
		body.add_child(pole)
		_eff_cyl(0.009, 0.01, 1.45, 6, bamboo, Vector3(0, 0.12, 0), pole)
		var bar := _eff_cyl(0.006, 0.006, 0.22, 6, bamboo, Vector3(-0.1 * side, 0.8, 0), pole)
		bar.rotation = Vector3(0, 0, PI * 0.5)
		var flag := Node3D.new()
		flag.position = Vector3(-0.11 * side, 0.79, 0)
		pole.add_child(flag)
		var strip := QuadMesh.new()
		strip.size = Vector2(0.11, 0.62)
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = _eff_banner_tex()
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		sm.alpha_scissor_threshold = 0.5
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.backlight_enabled = true
		sm.backlight = Color(0.4, 0.4, 0.38)
		sm.roughness = 0.95
		_mi(strip, sm, Vector3(0, -0.31, 0), flag)
		for face_side in [1.0, -1.0]:
			var words := Label3D.new()
			words.text = "接\n引\n西\n方"     # zh only
			words.font = load("res://fonts/WeijianSans.ttf")
			words.font_size = 72
			words.pixel_size = 0.0012
			words.line_spacing = -4
			words.modulate = Color(0.05, 0.04, 0.04)
			words.outline_size = 0
			words.shaded = true
			words.double_sided = false
			words.alpha_cut = Label3D.ALPHA_CUT_DISCARD
			words.position = Vector3(0, -0.27, 0.002 * face_side)
			words.rotation.y = 0.0 if face_side > 0.0 else PI
			flag.add_child(words)
		# streamers of white paper on either side
		for s in [-1.0, 1.0]:
			var st := _eff_box(Vector3(0.012, 0.42, 0.002), _flat_mat(Color(0.97, 0.97, 0.95), 0.95), Vector3(s * 0.07, -0.24, 0), flag)
			st.rotation.z = s * 0.05
		extra["flag"] = flag
	return [body, head, 0, extra]

## The banner's paper: white, a red band at the top, a fringed bottom.
func _eff_banner_tex() -> ImageTexture:
	var W := 32
	var H := 192
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.96, 0.95, 0.92, 1.0))
	# the fringe: cut tongues at the bottom
	for x in W:
		var cut := H - 1 - int(14 + 10 * absf(sin(float(x) * 0.9)))
		if x % 4 == 0:
			cut = H - 30
		img.fill_rect(Rect2i(x, cut, 1, H - cut), Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(1, 0, W - 2, 3), Color(0.8, 0.1, 0.08, 1.0))
	return ImageTexture.create_from_image(img)

func _place_effigies(f: int) -> void:
	done["effigy"] = true
	var spots := [building.G(1440, building.UY(-1, 40), f * building.FH), building.G(1440, building.UY(-1, 94), f * building.FH)]
	for k in 2:
		var pos: Vector3 = spots[k]
		pos.y = _ground(pos + Vector3.UP * 0.2)
		# facing the far wall (rotation PI), so local +x is world -x: hang the boy's banner away from her
		var other: Vector3 = spots[1 - k]
		var side := 1.0 if (other - pos).x < 0.0 else -1.0
		var e := _make_effigy(Color(0.7, 0.1, 0.08) if k == 0 else Color(0.12, 0.42, 0.3), k == 0, side)
		var body: Node3D = e[0]
		body.global_position = pos
		body.rotation.y = PI    # facing the far wall, backs to the stairs
		e[3]["home"] = pos
		effigies.append(e)
	_eff_offerings(f)

## What is set out for them on the floor, between them and the wall they face: two white candles
## (a funeral's colour), a bowl of rice with the chopsticks stood up in it (腳尾飯, the meal for the
## dead), a little heap of burnt 金紙. The candles are the only light at that end: with the torch off
## they stand black against it, their shadows long down the corridor toward you.
var _eff_candles: Array = []    # [OmniLight3D, flame MeshInstance3D, phase]
var _eff_met := false
func _eff_offerings(f: int) -> void:
	var z: float = f * building.FH
	var root := Node3D.new()
	root.name = "EffigyOfferings"
	add_child(root)
	var wax := _flat_mat(Color(0.93, 0.92, 0.88), 0.6)
	var dish := _flat_mat(Color(0.82, 0.8, 0.74), 0.35)
	var rice := _flat_mat(Color(0.95, 0.94, 0.9), 0.9)
	var wood := _flat_mat(Color(0.3, 0.17, 0.08), 0.7)
	var ash := _flat_mat(Color(0.12, 0.11, 0.1), 1.0)
	var gold := _flat_mat(Color(0.8, 0.62, 0.2), 0.7)
	for k in 2:
		var at: Vector3 = building.G(1466, building.UY(-1, 61 + k * 12), z)
		at.y = _ground(at + Vector3.UP * 0.2)
		var c := Node3D.new()
		root.add_child(c)
		c.global_position = at
		_eff_cyl(0.035, 0.035, 0.008, 12, dish, Vector3(0, 0.004, 0), c)
		var h := 0.14 if k == 0 else 0.09          # one has burnt further down than the other
		_eff_cyl(0.011, 0.012, h, 10, wax, Vector3(0, 0.008 + h * 0.5, 0), c)
		# a drip of wax down one side
		_eff_cyl(0.003, 0.004, h * 0.6, 6, wax, Vector3(0.011, 0.008 + h * 0.62, 0), c)
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color(1.0, 0.75, 0.35)
		fm.emission_enabled = true
		fm.emission = Color(1.0, 0.6, 0.22)
		fm.emission_energy_multiplier = 3.0
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var fl := SphereMesh.new()
		fl.radius = 0.006; fl.height = 0.024; fl.radial_segments = 8; fl.rings = 4
		var flame := _mi(fl, fm, Vector3(0, 0.008 + h + 0.014, 0), c)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.62, 0.3)
		l.light_energy = 0.55
		l.omni_range = 3.2
		l.omni_attenuation = 1.4
		l.shadow_enabled = not building.mobile     # a phone keeps its shadows for the lamps nearest you
		l.position = Vector3(0, 0.008 + h + 0.03, 0)
		c.add_child(l)
		_eff_candles.append([l, flame, randf() * 10.0])
	# the bowl of rice, the chopsticks stood straight up in it
	var bat: Vector3 = building.G(1447, building.UY(-1, 67), z)
	bat.y = _ground(bat + Vector3.UP * 0.2)
	var bowl := Node3D.new()
	root.add_child(bowl)
	bowl.global_position = bat
	_eff_cyl(0.058, 0.032, 0.05, 16, dish, Vector3(0, 0.025, 0), bowl)
	var mound := SphereMesh.new()
	mound.radius = 0.05; mound.height = 0.05; mound.radial_segments = 14; mound.rings = 6
	_mi(mound, rice, Vector3(0, 0.05, 0), bowl).scale = Vector3(1.0, 0.7, 1.0)
	for sx in [-1.0, 1.0]:
		var st := _eff_cyl(0.0028, 0.0035, 0.2, 6, wood, Vector3(sx * 0.008, 0.15, 0), bowl)
		st.rotation.z = sx * 0.03
	# a heap of 金紙 burnt to ash on a tin lid, a few sheets not caught
	var hat: Vector3 = building.G(1450, building.UY(-1, 26), z)
	hat.y = _ground(hat + Vector3.UP * 0.2)
	var heap := Node3D.new()
	root.add_child(heap)
	heap.global_position = hat
	_eff_cyl(0.09, 0.09, 0.006, 16, _flat_mat(Color(0.35, 0.35, 0.37), 0.5), Vector3(0, 0.003, 0), heap)
	var hm := SphereMesh.new()
	hm.radius = 0.07; hm.height = 0.05; hm.radial_segments = 12; hm.rings = 5
	_mi(hm, ash, Vector3(0, 0.012, 0), heap).scale = Vector3(1.0, 0.45, 0.9)
	for k in 3:
		var sh := _eff_box(Vector3(0.1, 0.002, 0.09), gold, Vector3(cos(k * 2.1) * 0.13, 0.002, sin(k * 2.1) * 0.12), heap)
		sh.rotation.y = k * 0.9

func _update_candles(dt: float) -> void:
	for c in _eff_candles:
		var l: OmniLight3D = c[0]
		c[2] += dt
		var t: float = c[2]
		var fl := 0.8 + 0.07 * sin(t * 6.1) + 0.03 * sin(t * 13.0 + 0.7) + 0.05 * sin(t * 3.3)
		l.light_energy = 0.8 * fl
		(c[1] as Node3D).scale = Vector3(1.0, 0.85 + 0.3 * fl, 1.0)

## Can an effigy slide straight to `to` without going through anything, and is there floor there?
func _eff_clear(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	for h in [0.3, 1.0]:
		var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * h, to + Vector3.UP * h + (to - from).normalized() * 0.3, 1)
		if not space.intersect_ray(q).is_empty():
			return false
	return absf(_ground(to + Vector3.UP * 0.2) - from.y) < 0.06

func _update_effigies(p: Node3D, dt: float) -> void:
	if effigies.is_empty():
		return
	_eff_t += dt
	_update_candles(dt)
	var cam: Camera3D = p.cam
	var eye := cam.global_position
	var same_floor: bool = p.current_floor() == 3
	# always alive: eyes that follow, a lantern that breathes, a banner stirring in no wind
	for e in effigies:
		var body: Node3D = e[0]
		var head: Node3D = e[1]
		var ex: Dictionary = e[3]
		var local := head.to_local(eye)
		var a := clampf(atan2(local.x, local.z), -1.0, 1.0)
		var el := clampf(atan2(local.y, Vector2(local.x, local.z).length()), -0.6, 0.6)
		for pu in ex["pupils"]:
			var m: MeshInstance3D = pu[0]
			var at: Array = _eff_on_head(pu[1] * EFF_EYE_A + a * 0.085, EFF_EYE_E + 0.005 + el * 0.03, 0.985)
			m.position = at[0]
			m.basis = Basis.looking_at(-(at[1] as Vector3)) * Basis.from_scale(Vector3(1.0, 1.1, 0.5))
		if ex.has("light"):
			var l: OmniLight3D = ex["light"]
			var fl := 0.75 + 0.1 * sin(_eff_t * 4.3) + 0.04 * sin(_eff_t * 11.1 + 1.3)
			if ex.get("gutter", 0.0) > 0.0:
				ex["gutter"] -= dt
				fl *= 0.35 + 0.15 * sin(_eff_t * 9.0)
			l.light_energy = 0.42 * fl
			(ex["lamp"] as StandardMaterial3D).emission_energy_multiplier = 0.9 * fl
			(ex["lantern"] as Node3D).rotation.z = sin(_eff_t * 0.9) * 0.05
		if ex.has("flag"):
			var fg: Node3D = ex["flag"]
			fg.rotation.x = sin(_eff_t * 0.7) * 0.08 + sin(_eff_t * 1.9) * 0.03
		# the head leans over, slowly, when you are this close
		head.rotation.z = lerpf(head.rotation.z, ex["tilt"], minf(dt * 0.8, 1.0))
	var any_seen := false
	var near := 99.0
	for e in effigies:
		var bp := (e[0] as Node3D).global_position
		near = minf(near, Vector2(bp.x - p.global_position.x, bp.z - p.global_position.z).length())
		if _seen(p, bp + Vector3.UP * 1.0, 0.5):
			any_seen = true
	_eff_near -= dt
	if any_seen and same_floor and not _eff_met:
		# the first time you see them: the candles bow, a paper rustle, your heart jumps
		_eff_met = true
		_bump(0.25)
		building.play_at("Stinger" if building.sounds.has("Stinger") else "Paper", (effigies[0][0] as Node3D).global_position + Vector3.UP, -16.0, 0.85)
		for c in _eff_candles:
			(c[0] as OmniLight3D).light_energy = 0.1
	if any_seen and same_floor and near < 1.05 and _eff_near <= 0.0:
		_eff_near = 9.0
		var hd: Node3D = effigies[randi() % 2][1]
		building.play_at("Whisper", hd.global_position, -12.0, 0.8)
		_bump(0.15)
		for e in effigies:
			e[3]["tilt"] = 0.32 * (1.0 if randf() < 0.5 else -1.0)
	if any_seen:
		if _eff_hidden > 2.0:
			# you looked back: they've turned a little further toward you, or come closer
			var moved := false
			for e in effigies:
				if e[3].get("moved", false):
					moved = true
					e[3]["moved"] = false
			var at := (effigies[0][0] as Node3D).global_position + Vector3.UP
			if moved:
				_bump(0.22)
				building.play_at("Creak" if building.sounds.has("Creak") else "Paper", at, -8.0, 0.7)
				for e in effigies:
					if e[3].has("light"):
						e[3]["gutter"] = 1.2
			else:
				_bump(0.12)
			building.play_at("Paper", at, -10.0, 1.0)
		_eff_hidden = 0.0
		return
	_eff_hidden += dt
	if _eff_hidden > 2.0 and _eff_hidden - dt <= 2.0:
		for e in effigies:
			var body: Node3D = e[0]
			var head: Node3D = e[1]
			var ex: Dictionary = e[3]
			e[2] += 1
			var to := p.global_position - body.global_position
			var want := atan2(to.x, to.z)
			if e[2] <= 2:
				head.rotation.y = angle_difference(body.rotation.y, want) * 0.5 * e[2]
			else:
				# the whole body now, and the head a little too far
				body.rotation.y = lerp_angle(body.rotation.y, want, 0.6 if e[2] == 3 else 1.0)
				head.rotation.y = 0.35 * (1.0 if randf() < 0.5 else -1.0)
				ex["tilt"] = 0.3 * signf(head.rotation.y)
				# and from the fourth time, a step: never closer than an arm's length
				var flat := Vector3(to.x, 0.0, to.z)
				if e[2] >= 4 and same_floor and flat.length() > 1.35 and ex["step"] < 6:
					var step := minf(0.4, flat.length() - 1.25)
					var dest := body.global_position + flat.normalized() * step
					if _eff_clear(body.global_position, dest):
						dest.y = _ground(dest + Vector3.UP * 0.2)
						body.global_position = dest
						ex["step"] += 1
						ex["moved"] = true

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
