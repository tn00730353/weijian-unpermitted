extends CharacterBody3D
## The surveyor (稽查員). Rangefinder, flashlight, spray can, the permit drawing.

signal caught_by_resident

const L := preload("res://scripts/lang.gd")
const WALK := 2.6
const RUN := 4.4
const CROUCH := 1.3
const JUMP := 3.6
const EYE := 1.6
const EYE_CROUCH := 1.05
const STEP := 0.34                 # kerbs, door sills, a step down to the road: walked up, not jumped

var building: Node3D
var hud: CanvasLayer
var mobile := false

var cam: Camera3D
var head: Node3D
var flash: SpotLight3D
var laser: MeshInstance3D
var laser_dot: MeshInstance3D
var heart: AudioStreamPlayer
var hands: Node3D                  # the first-person hands and what they hold (hands.gd)
var shape: CapsuleShape3D

var yaw := 0.0
var pitch := 0.0
var mouse_sens := 0.0025
var sens_mult := 1.0
var invert_y := false
var touch_move := Vector2.ZERO     # set by the HUD joystick
var touch_look := Vector2.ZERO     # accumulated by the HUD look pad
var crouching := false
var crouch_toggled := false        # phones: 蹲 is a tap to toggle
var want_jump := false             # phones: 跳 sets this, the next physics tick jumps
var flashlight_on := true
var ranging := false
var range_info := {}               # what the rangefinder is reading this frame
var fear := 0.0
## The heartbeat is quiet while you walk the building; it comes in hard only when something has
## just shown itself (spike()), holds a few seconds with your breathing, then lets go.
var breath: AudioStreamPlayer
const BodySounds := preload("res://scripts/body_sounds.gd")
var _beats: Array = []
var _inhales: Array = []
var _exhales: Array = []
var _beat_t := 0.0          # seconds to the next heartbeat
var _breath_t := 0.0        # seconds to the next half of a breath
var _breath_in := true
var _body_rng := RandomNumberGenerator.new()
var _spike_hold := 0.0      # seconds of pounding heart left
var _spike_level := 0.0     # 0..1, how loud it is right now
var _spike_rate := 1.0      # playback rate: the nearer the thing, the faster (about 110 to 148 bpm)
var roll := 0.0                  # the camera tips over (the true ending)
var frozen := true                 # until the title screen is dismissed
var _step_t := 0.0
var _bob := 0.0
var _grace := 0.0
var _flash_flicker := 0.0
var _flash_dim := 1.0             # where the sagging cells are heading, and where they are
var _flash_k := 1.0
var _flash_out := 0.0             # the torch dies for a moment (scares.gd)
var _last_floor := 0
## 坐: sitting on a chair, a stool, the sofa. The body goes onto the seat and the eye down to a
## seated height; any move (or 互動 again) stands you up where you were.
var seated := false
var _sit_t := 0.0                 # 0 standing .. 1 sat down
var _sit_from := Vector3.ZERO     # where you stood
var _sit_to := Vector3.ZERO       # on the seat (feet on the floor in front of it)
var _sit_eye := EYE
var _seat_yaw := 0.0              # the way the seat faces
var _seat_turn := 0.0             # the way your knees point (a stool turns with you)
var _seat_h := 0.45
var _seat_backed := false
var _yaw_from := 0.0
var _pitch_from := 0.0
var _lap: Node3D                  # your own body from the chest down, seen when you look down
var _lap_sk: Skeleton3D
var _lap_pose := -1.0
const Person := preload("res://scripts/person.gd")
const L_VIEW := 1 << 17           # hands.gd: seen by your own eyes only, never in a mirror

func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | 2
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.35
	var cs := CollisionShape3D.new()
	shape = CapsuleShape3D.new()
	shape.radius = 0.28
	shape.height = 1.75
	cs.shape = shape
	cs.position.y = 0.875
	add_child(cs)

	head = Node3D.new()
	head.position.y = EYE
	add_child(head)
	cam = Camera3D.new()
	cam.fov = 72.0
	cam.near = 0.04
	cam.far = 220.0
	head.add_child(cam)
	cam.current = true
	# The body moves on physics ticks and is drawn in between them (physics interpolation),
	# so the camera follows the interpolated body every rendered frame: smooth at 90, 120, 144 Hz.
	cam.top_level = true
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	flash = SpotLight3D.new()
	flash.position = Vector3(0.13, -0.11, -0.05)
	flash.light_color = Color(1.0, 0.93, 0.8)
	flash.light_energy = _flash_e
	flash.spot_range = 20.0
	# a real torch: a hot middle, the reflector's brighter ring round it and a soft dim spill out
	# to the edge (not one flat disc with a hard rim), from a picture of the beam (_beam_tex)
	flash.spot_angle = 36.0
	flash.spot_angle_attenuation = 1.0
	if not mobile:
		flash.light_projector = _beam_tex()
	else:
		set_beam(false)
	flash.spot_attenuation = 1.2
	flash.shadow_enabled = true
	flash.shadow_bias = 0.04
	flash.light_volumetric_fog_energy = 2.5
	flash.light_size = 0.0 if mobile else 0.03
	# the light that comes back off the walls reaches into the shadows: a pitch-black, knife-edged
	# one stood behind every chair like a second chair cut out of black card
	flash.shadow_opacity = 0.7
	flash.shadow_blur = 1.4
	cam.add_child(flash)
	# what the lit wall or floor throws back into the room (no shadow of its own)
	bounce = OmniLight3D.new()
	bounce.light_color = Color(1.0, 0.9, 0.76)
	bounce.light_energy = 0.0
	bounce.light_specular = 0.0
	bounce.omni_range = 5.5
	bounce.omni_attenuation = 1.0
	bounce.shadow_enabled = false
	bounce.light_volumetric_fog_energy = 0.0
	bounce.top_level = true
	bounce.set_meta("free", true)      # not one of the building's lamps
	add_child(bounce)

	hands = preload("res://scripts/hands.gd").new()
	hands.player = self
	cam.add_child(hands)

	# the red laser of the rangefinder
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(1, 0.08, 0.05, 0.55)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lm.emission_enabled = true
	lm.emission = Color(1, 0.05, 0.03)
	lm.emission_energy_multiplier = 3.0
	laser = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0018; cm.bottom_radius = 0.0018; cm.height = 1.0; cm.radial_segments = 4; cm.rings = 1
	laser.mesh = cm
	laser.material_override = lm
	laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	laser.top_level = true
	laser.visible = false
	add_child(laser)
	laser_dot = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.012; sm.height = 0.024; sm.radial_segments = 6; sm.rings = 3
	laser_dot.mesh = sm
	laser_dot.material_override = lm
	laser_dot.top_level = true
	laser_dot.visible = false
	laser_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(laser_dot)
	var dl := OmniLight3D.new()
	dl.light_color = Color(1, 0.1, 0.05)
	dl.light_energy = 0.25
	dl.omni_range = 0.6
	laser_dot.add_child(dl)

	# the heart and the breathing are made here, beat by beat and breath by breath, each one a
	# little different (a looped recording repeated itself and started over at every scare)
	heart = AudioStreamPlayer.new()
	heart.bus = "SFX"
	heart.max_polyphony = 2
	add_child(heart)
	breath = AudioStreamPlayer.new()
	breath.bus = "SFX"
	add_child(breath)
	var br := RandomNumberGenerator.new()
	br.seed = 1977
	for k in 4:
		_beats.append(BodySounds.beat(br))
		_inhales.append(BodySounds.breath(br, true))
		_exhales.append(BodySounds.breath(br, false))

func place(t: Transform3D) -> void:
	seated = false
	_sit_t = 0.0
	global_position = t.origin
	yaw = t.basis.get_euler().y
	pitch = 0.0
	velocity = Vector3.ZERO
	_apply_look()
	snap()

func _apply_look() -> void:
	if seated and _seat_backed and _sit_t >= 1.0:
		yaw = _seat_yaw + clampf(wrapf(yaw - _seat_yaw, -PI, PI), -SEAT_TURN, SEAT_TURN)
	rotation = Vector3(0, yaw, 0)
	head.rotation = Vector3(pitch, 0, 0)

## Camera at the interpolated eye position, looking where the player looks right now.
func _sync_cam(interpolated: bool = true) -> void:
	var t := get_global_transform_interpolated() if interpolated and is_inside_tree() else global_transform
	var yb := Basis(Vector3.UP, yaw)
	cam.global_transform = Transform3D(yb * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll), t.origin + yb * head.position)

func _process(_dt: float) -> void:
	# touch look every rendered frame, not every physics tick
	if touch_look != Vector2.ZERO and not frozen:
		yaw -= touch_look.x * 0.005 * sens_mult
		pitch = clampf(pitch - touch_look.y * 0.005 * sens_mult * (-1.0 if invert_y else 1.0), -1.2 if seated else -1.45, 1.45)
		touch_look = Vector2.ZERO
		_apply_look()
	_sync_cam()

## After a jump in position (spawn, respawn, tests): no gliding from the old place.
func snap() -> void:
	reset_physics_interpolation()
	_sync_cam(false)

func _unhandled_input(e: InputEvent) -> void:
	if frozen:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= e.relative.x * mouse_sens * sens_mult
		pitch = clampf(pitch - e.relative.y * mouse_sens * sens_mult * (-1.0 if invert_y else 1.0), -1.2 if seated else -1.45, 1.45)
		_apply_look()
	elif e.is_action_pressed("flashlight"):
		toggle_flashlight()
	elif e.is_action_pressed("spray"):
		spray()
	elif e.is_action_pressed("interact"):
		open()
	elif e.is_action_pressed("plan"):
		if hud:
			hud.toggle_plan()

func toggle_flashlight() -> void:
	flashlight_on = not flashlight_on
	if building:
		building.play_2d("Click", -8.0, 1.0 if flashlight_on else 0.85)

## Old single button: spray when the rangefinder is up, otherwise open doors (tests, gamepads).
func use() -> void:
	if ranging:
		spray()
	else:
		open()

## 噴漆: spray 拆 on what is in front of you. The rangefinder does not have to be up.
func spray() -> void:
	if frozen or building == null or building.papers.reading():
		return
	if hands:
		hands.spray()
	var hit := _ray(2.6, 2)
	# an altar, a tablet, a family photo: in front of the wall, and the paint goes on them
	var h1 := _ray(2.6, 1)
	if not h1.is_empty() and h1.collider and (h1.collider.has_meta("egg") or h1.collider.has_meta("scare")):
		if hit.is_empty() or cam.global_position.distance_to(h1.position) < cam.global_position.distance_to(hit.position):
			hit = h1
	if hit.is_empty():
		_say(L.t("太遠了，走近一點再噴。"), 1.6)
		return
	var msg: String = building.spray(hit.position, hit.normal, hit.collider)
	if msg != "":
		_say(msg, 3.5)

## 互動: doors, gates, the things you can pick up or ask.
func open() -> void:
	if frozen or building == null:
		return
	if building.papers.reading():
		building.papers.next()      # the same sheet closer, the next one, and then back it goes
		return
	if seated:
		stand_up()
		return
	var h := _ray(2.2, 1 | 2)
	if not h.is_empty():
		var r = building.interact(h.collider)
		if r is String and r != "":
			_say(r, 2.5)
			return
		if r != null:
			return
	# no door or story thing: the furniture and everything else in the flats
	var it := _thing(h)
	if not it.is_empty():
		var line: String = building.things.use(it)
		if line != "":
			_say(line, 3.2)
		return
	var w := _ray(1.3, 2)          # a bare wall within arm's reach: knock on it
	if not w.is_empty():
		var k: String = building.spoken.knock(w)
		if k != "":
			_say(k, 2.4)

## The ordinary thing (things.gd) in the line of sight, not behind whatever the ray hit.
func _thing(h: Dictionary) -> Dictionary:
	if building == null or building.things == null:
		return {}
	var from := cam.global_position
	var wall_d: float = from.distance_to(h.position) if not h.is_empty() else INF
	return building.things.pick(from, -cam.global_transform.basis.z, 2.2, wall_d)

const USE_NAMES := {"mailbox": "信箱", "intercom": "對講機", "meter": "水錶", "peephole": "門上的貓眼",
	"newspaper": "舊報紙", "photo": "全家福", "tablet": "神主牌", "roofmirror": "鏡子",
	"shrine": "擲筊問神", "envelope": "紅包", "save": "稽查日誌（存檔）", "tv": "電視",
	"charms": "門上的符", "wallclock": "掛鐘", "rice": "地上那碗飯"}

## What 互動 would do with what is in front of you, for the hint under the crosshair ("" if nothing).
func use_hint() -> String:
	if building == null or building.papers.reading():
		return ""
	if seated:
		return L.t("站起來")
	var h := _ray(2.2, 1 | 2)
	if h.is_empty() or h.collider == null:
		var t0 := _thing(h)
		return building.things.hint(t0) if not t0.is_empty() else ""
	var c: Object = h.collider
	for k in ["egg", "scare"]:
		if c.has_meta(k):
			return USE_NAMES.get(str(c.get_meta(k)), "看看")
	if c.has_meta("save"):
		return USE_NAMES.save
	if c.has_meta("door"):
		var d: Dictionary = building.doors[c.get_meta("door")]
		return (L.t("關上%s") if d.open else L.t("打開%s")) % L.t("鐵門" if d.gate else "門")
	var t := _thing(h)
	return building.things.hint(t) if not t.is_empty() else ""

## The things you sit on that have a back: you sit facing the way they do.
const SEAT_BACKS := ["SoftSofa", "Sofa", "Sofa2", "Sofa3", "Armchair", "PlasticChair", "DeskChair"]

## Sit down on what this box is (things.gd "sit"): on the middle of the seat, or on a long sofa the
## place nearest you. On a chair with a back you turn round and sit against it; on a stool or a
## bench you keep facing the way you came from it.
func sit_on(bb: AABB, node: Node3D = null, kind: String = "") -> void:
	if seated or frozen:
		return
	var floor_y := global_position.y
	var backed: bool = node != null and kind in SEAT_BACKS
	var seat_h: float = bb.size.y if (bb.size.y < 0.55 and not backed) else clampf(bb.size.y * 0.5, 0.36, 0.46)
	var c := bb.get_center()
	var me := Vector3(global_position.x - c.x, 0.0, global_position.z - c.z)
	var front := me.normalized() if me.length() > 0.01 else Vector3(-sin(yaw), 0, -cos(yaw))
	if backed:
		front = node.global_basis.z
		front.y = 0.0
		front = front.normalized()
	else:
		# square to the seat: a bench is sat on across its length
		front = Vector3(signf(front.x), 0, 0) if absf(front.x) / maxf(bb.size.x, 0.1) > absf(front.z) / maxf(bb.size.z, 0.1) else Vector3(0, 0, signf(front.z))
	var side := Vector3(front.z, 0, -front.x)
	var half := (absf(side.x) * bb.size.x + absf(side.z) * bb.size.z) * 0.5
	var deep := (absf(front.x) * bb.size.x + absf(front.z) * bb.size.z) * 0.5
	c += side * clampf(me.dot(side), -maxf(0.0, half - 0.36), maxf(0.0, half - 0.36))
	c += front * (0.02 if backed and deep < 0.36 else minf(0.06, deep * 0.2))
	_seat_yaw = atan2(-front.x, -front.z)
	_seat_turn = _seat_yaw
	_seat_h = bb.position.y + seat_h - floor_y
	_seat_backed = backed
	_sit_from = global_position
	# the eye is a little ahead of the hips, about 0.75 m above the seat
	_sit_to = Vector3(c.x, floor_y, c.z) + front * 0.1
	_sit_eye = clampf(_seat_h + 0.75, 0.85, 1.35)
	_yaw_from = yaw
	_pitch_from = pitch
	seated = true
	velocity = Vector3.ZERO
	crouch_toggled = false

func stand_up() -> void:
	if not seated:
		return
	seated = false

## How far the head is below standing height (the reflection sits down by as much).
func seat_drop() -> float:
	return (EYE - head.position.y) if (seated or _sit_t > 0.0) else 0.0

## Sitting down and getting up: the body slides onto the seat (no collisions, the seat is a box
## you are inside), the eye goes down; getting up it all goes back where you stood.
func _update_seat(dt: float) -> void:
	_sit_t = move_toward(_sit_t, 1.0 if seated else 0.0, dt / 0.5)
	var e := _sit_t * _sit_t * (3.0 - 2.0 * _sit_t)
	global_position = _sit_from.lerp(_sit_to, e)
	velocity = Vector3.ZERO
	head.position.y = lerpf(EYE, _sit_eye, e)
	head.position.x = 0.0
	if seated and _sit_t < 1.0:
		# you turn round as you go down, and end up looking out from the seat, not at it
		yaw = lerp_angle(_yaw_from, _seat_yaw if _seat_backed else yaw, e) if _seat_backed else yaw
		pitch = lerpf(_pitch_from, clampf(_pitch_from, -0.22, 0.3), e)
	if not _seat_backed:
		# knees swing round after you on a stool
		var off := wrapf(yaw - _seat_turn, -PI, PI)
		var lag := 0.6 if pitch > -0.5 else 0.15
		if absf(off) > lag:
			_seat_turn += (off - signf(off) * lag) * minf(1.0, dt * 6.0)
	_update_lap(e)
	if not seated and _sit_t <= 0.0:
		global_position = _sit_from
		snap()

## Where your body is while seated (the reflection uses it too): feet-origin of the person model.
func seat_root() -> Transform3D:
	var e := _sit_t * _sit_t * (3.0 - 2.0 * _sit_t)
	var fr := Vector3(-sin(_seat_turn), 0, -cos(_seat_turn))
	var turn := lerp_angle(yaw, _seat_turn, e)
	var at := global_position - fr * (0.1 * e)
	at.y += (_seat_h + 0.1 - Person.HIP) * e
	return Transform3D(Basis(Vector3.UP, turn), at)

func seat_pose() -> Dictionary:
	var e := _sit_t * _sit_t * (3.0 - 2.0 * _sit_t)
	return {"sit": e, "hip": _seat_h + 0.1}

## Your own chest, lap, legs and shoes on the chair: without them a chair you sit on looks empty.
## The body sits a little behind the eyes, as yours does when you bend your head to look at it.
const LAP_BACK := 0.1
const LAP_LEAN := 0.3
var _lap_twist := 0.0
## On a chair with a back you can look over your shoulder, not turn your head right round.
const SEAT_TURN := 1.5
func _update_lap(e: float) -> void:
	if e <= 0.0:
		if _lap:
			_lap.visible = false
		_lap_pose = -1.0
		return
	if _lap == null:
		_lap = Node3D.new()
		_lap.name = "Lap"
		_lap.top_level = true
		add_child(_lap)
		Person.build(_lap, L_VIEW)
		var sks := _lap.find_children("*", "Skeleton3D", true, false)
		if sks.is_empty():
			return
		_lap_sk = sks[0]
		Person.lap_only(_lap, L_VIEW)
	_lap.visible = _lap_sk != null
	_lap.global_transform = seat_root().translated_local(Vector3(0, 0, LAP_BACK))
	# the chest turns part of the way with the head
	var twist := clampf(wrapf(yaw - _seat_turn, -PI, PI), -SEAT_TURN, SEAT_TURN) * 0.62 * e
	if _lap_sk and _lap_sk.is_inside_tree() and (absf(_lap_pose - e) > 0.0005 or absf(_lap_twist - twist) > 0.03):
		_lap_pose = e
		_lap_twist = twist
		var live := seat_pose()
		live["r_down"] = true
		var torso := Basis(Vector3.UP, twist) * Basis(Vector3.RIGHT, -LAP_LEAN * e)
		live["torso"] = torso
		if e > 0.5:
			# the left hand lies on its thigh, wherever the shoulder has gone (skeleton space: the
			# model faces +z)
			var hip := _lap_sk.get_bone_global_rest(_lap_sk.find_bone("Bip01 L Thigh")).origin
			var sp := _lap_sk.get_bone_global_rest(_lap_sk.find_bone("Bip01 Spine")).origin
			var arm := _lap_sk.get_bone_global_rest(_lap_sk.find_bone("Bip01 L UpperArm")).origin - sp
			var th := _lap_sk.get_bone_global_pose(_lap_sk.find_bone("Bip01 L Thigh")).origin
			var kn := _lap_sk.get_bone_global_pose(_lap_sk.find_bone("Bip01 L Calf")).origin
			var slope := (kn.y - th.y) / maxf(kn.z - th.z, 0.1)          # the thigh of the pose before this one
			live["l_wrist"] = Vector3(hip.x + 0.05, hip.y + 0.15 + slope * 0.25, 0.25) - (torso * arm - arm)
			live["l_dir"] = Vector3(-0.2, -0.06 + slope, 1.0)
			live["l_curl"] = 0.12
		Person.pose_live(_lap_sk, live)
	if _lap_sk:
		# the left hand is in one place at a time: holding something, or on the knee
		var busy: bool = hands != null and hands.left.visible and (hands.torch_hand == "L" or hands.plan_up() or hands.throwing())
		_lap_sk.set_bone_pose_scale(_lap_sk.find_bone("Bip01 L Forearm"), Vector3.ONE * (0.001 if busy else 1.0))

## 蹲 on phones: one tap down, one tap up.
func toggle_crouch() -> void:
	crouch_toggled = not crouch_toggled

## 跳 on phones.
func jump() -> void:
	want_jump = true

func _say(t: String, s: float) -> void:
	if hud:
		hud.show_message(t, s)

func _ray(dist: float, mask: int, areas: bool = false) -> Dictionary:
	var from := cam.global_position
	var to := from - cam.global_transform.basis.z * dist
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	q.collide_with_areas = areas
	q.hit_from_inside = false
	return get_world_3d().direct_space_state.intersect_ray(q)

func _physics_process(dt: float) -> void:
	if frozen:
		velocity = Vector3.ZERO
		return
	# move
	var inp := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if touch_move.length() > 0.05:
		inp = touch_move.limit_length(1.0)
	if seated or _sit_t > 0.0:
		# sat down: a push on the stick or a jump stands you up
		if seated and (inp.length() > 0.3 or want_jump or Input.is_action_just_pressed("jump")):
			stand_up()
		want_jump = false
		_update_seat(dt)
		_update_tools(dt)
		_update_fear(dt)
		return
	crouching = Input.is_action_pressed("crouch") or crouch_toggled
	var sprint := Input.is_action_pressed("sprint") and not crouching
	var spd := CROUCH if crouching else (RUN if sprint else WALK)
	if ranging:
		spd = minf(spd, 1.6)
	var dir := (transform.basis * Vector3(inp.x, 0, inp.y))
	dir.y = 0.0
	if not is_on_floor():
		velocity.y -= 9.8 * dt
	elif (Input.is_action_just_pressed("jump") or want_jump) and not crouching:
		velocity.y = JUMP
	if want_jump and crouch_toggled:
		crouch_toggled = false     # 跳 while crouched: stand up first
	want_jump = false
	var target := dir * spd
	var acc := 10.0 if is_on_floor() else 2.0
	velocity.x = move_toward(velocity.x, target.x, acc * spd * dt)
	velocity.z = move_toward(velocity.z, target.z, acc * spd * dt)
	var before := global_position
	var was_floor := is_on_floor()
	var want := Vector3(velocity.x, 0.0, velocity.z) * dt
	move_and_slide()
	if was_floor and velocity.y <= 0.01:
		_step_up(before, want)
	# crouch height and head bob
	var eye := EYE_CROUCH if crouching else EYE
	var hv := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and hv > 0.3:
		_bob += dt * hv * 3.2
		_step_t -= dt * hv
		if _step_t <= 0.0:
			_step_t = 1.25 if not sprint else 1.5
			if building:
				building.play_at(building.step_key(global_position), global_position, (-4.0 if sprint else -9.0) if not crouching else -19.0, randf_range(0.92, 1.06))
	else:
		_bob = lerpf(_bob, roundf(_bob / PI) * PI, dt * 6.0)
	head.position.y = lerpf(head.position.y, eye + sin(_bob * 2.0) * 0.03 * minf(hv / 2.0, 1.0), dt * 10.0)
	head.position.x = cos(_bob) * 0.025 * minf(hv / 2.0, 1.0)
	# fell off something? back to the stairs
	if global_position.y < -6.0:
		respawn()
	_update_tools(dt)
	_update_fear(dt)
	if building:
		var f: int = building.floor_at(global_position.y + 0.3)
		if f != _last_floor:
			_last_floor = f
			if hud:
				hud.floor_changed(f)
	if _grace > 0.0:
		_grace -= dt

## Blocked by something low (a kerb, a sill)? Try the same move a step higher, then settle down
## onto what is there. Only for ledges up to STEP high, with floor on top and headroom above.
func _step_up(before: Vector3, want: Vector3) -> void:
	var wl := want.length()
	if wl < 0.0005:
		return
	var moved := global_position - before
	moved.y = 0.0
	if moved.length() > wl * 0.7:
		return
	var t := global_transform
	t.origin = before
	var col := KinematicCollision3D.new()
	# headroom: how far up we can go
	var up := STEP
	if test_move(t, Vector3(0, STEP, 0), col):
		up = col.get_travel().y - 0.01
	if up < 0.05:
		return
	t.origin += Vector3(0, up, 0)
	# reach over the ledge: at least the capsule's radius, so we come down on top of it
	var fwd := want.normalized() * maxf(wl, 0.06)
	if test_move(t, fwd, col):
		return
	t.origin += fwd
	if not test_move(t, Vector3(0, -up - 0.02, 0), col):
		return    # nothing to stand on up there: it was not a step
	if col.get_normal().angle_to(Vector3.UP) > floor_max_angle:
		return
	var land := t.origin + col.get_travel()
	if land.y - before.y < 0.02:
		return    # no higher than before: move_and_slide was right, it is a wall
	global_position = land + Vector3(0, 0.005, 0)
	velocity.y = 0.0
	apply_floor_snap()

func current_floor() -> int:
	return _last_floor

const FLASH_E := 6.5
var _flash_e := FLASH_E

## The torch beam drawn from the projector picture (computers, and 極致 on a phone), or, without
## it, from the cone's own falloff (Godot: brightness = 1 - rim^a, so a < 1 is bright in the
## middle and fades well before the edge): one less texture atlas in a phone's light pass.
func set_beam(projector: bool) -> void:
	if projector:
		if flash.light_projector == null:
			flash.light_projector = _beam_tex()
		flash.spot_angle = 36.0
		flash.spot_angle_attenuation = 1.0
		_flash_e = FLASH_E
	else:
		flash.light_projector = null
		flash.spot_angle = 43.0
		flash.spot_angle_attenuation = 1.8     # falls off to nothing: no hard disc on the wall
		_flash_e = FLASH_E * 1.5

## The torch's beam as the projector picture: brightness across the cone, 0 at the middle and 1 at
## the rim of spot_angle. A bright middle to about a third, a faint bright ring where the reflector focuses,
## then the spill falling off smoothly to nothing, a touch warmer as it fades.
static func _beam_tex() -> ImageTexture:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			var hot := 1.0 - smoothstep(0.34, 0.6, r) * 0.65
			var ring := exp(-pow((r - 0.5) / 0.06, 2.0)) * 0.1
			var spill := 1.0 - smoothstep(0.55, 1.0, r)
			var v := clampf(minf(hot, 1.0) * spill + ring, 0.0, 1.0)
			var warm := smoothstep(0.3, 0.9, r)
			img.set_pixel(x, y, Color(v, v * (1.0 - 0.06 * warm), v * (1.0 - 0.16 * warm)))
	return ImageTexture.create_from_image(img)

# ------------------------------------------------------------------------------------------
# flashlight + rangefinder
# ------------------------------------------------------------------------------------------

var bounce: OmniLight3D
var _bounce_t := 0.0
var _bounce_d := 3.0
var _flash_near := 1.0

func _update_bounce(dt: float) -> void:
	bounce.visible = flash.visible
	if not flash.visible:
		return
	var from := cam.global_position
	var dir := -cam.global_basis.z
	_bounce_t -= dt
	if _bounce_t <= 0.0 and is_inside_tree():
		_bounce_t = 0.1
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 9.0)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		_bounce_d = from.distance_to(hit.position) if not hit.is_empty() else 9.0
	var at := from + dir * clampf(_bounce_d - 0.7, 0.25, 0.3 + _bounce_d * 0.6)
	bounce.global_position = at if bounce.light_energy <= 0.0 else bounce.global_position.lerp(at, minf(1.0, dt * 9.0))
	# strongest a step or two away; far off, the light is spread too thin to come back
	bounce.light_energy = flash.light_energy * (0.095 if mobile else 0.07) * (1.0 - smoothstep(4.0, 9.0, _bounce_d))

func _update_tools(dt: float) -> void:
	# flashlight: brown-outs when the resident is close
	var e := _flash_e if flashlight_on else 0.0
	if flashlight_on and fear > 0.35:
		# the cells sag and pick up again, slowly: a torch that blinked every frame looked broken
		_flash_flicker -= dt
		if _flash_flicker <= 0.0:
			_flash_dim = randf_range(0.5, 0.75) if _flash_dim == 1.0 else 1.0
			_flash_flicker = randf_range(0.35, 0.8) if _flash_dim < 1.0 else randf_range(1.2, lerpf(7.0, 2.5, fear))
	elif _flash_dim < 1.0:
		_flash_dim = 1.0
	_flash_k = move_toward(_flash_k, _flash_dim, dt * 1.8)
	e *= _flash_k
	if _flash_out > 0.0:
		_flash_out -= dt
		e *= 0.03 if _flash_out > 0.15 else 0.5
	# up close the eye stops down: a wall an arm away was burnt out to white
	_flash_near = lerpf(_flash_near, lerpf(0.36, 1.0, smoothstep(0.5, 3.6, _bounce_d)), minf(1.0, dt * 5.0))
	flash.light_energy = lerpf(flash.light_energy, e * _flash_near, minf(1.0, dt * 14.0))
	flash.visible = flash.light_energy > 0.02
	_update_bounce(dt)

	ranging = Input.is_action_pressed("range") or (hud != null and hud.touch_range)
	range_info = {}
	if not ranging and building and building.eggs:
		building.eggs.range_released()
	if not ranging or building == null:
		laser.visible = false
		laser_dot.visible = false
		return
	var from := cam.global_position
	var fwd := -cam.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 40.0, 2 | 4)
	q.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var emit := global_position + Vector3(0, head.position.y - 0.25, 0) + global_transform.basis.x * 0.2
	if hands and hands.rangefinder.visible:
		emit = hands.rangefinder.to_global(Vector3(0.01, 0.006, -0.078))
	if hit.is_empty():
		range_info = {"ok": false}
		_draw_laser(emit, from + fwd * 40.0, false)
		return
	var p: Vector3 = hit.position
	_draw_laser(emit, p, true)
	var measured := Vector2(p.x - from.x, p.z - from.z).length()
	var info := {"ok": true, "measured": measured, "plan": -1.0, "diff": 0.0, "mismatch": false, "ghost": false, "steep": false}
	if building.eggs:
		# a false reading must never cover a real clue, so work out first whether this is one
		var clue := false
		if not (hit.collider is Area3D):
			var pd0 := _plan_distance(Vector2(from.x, from.z), Vector2(fwd.x, fwd.z).normalized(), current_floor())
			clue = pd0 < 0.0 or pd0 - measured > 0.25
		var fake: float = building.eggs.range_hook(hit, measured, current_floor(), dt, clue)
		if fake >= 0.0:
			info.fake = true
			info.measured = fake
			range_info = info
			return
	if hit.collider is Area3D:
		info.ghost = true
		range_info = info
		return
	var f := current_floor()
	var fhm: float = building.floor_height_m()
	var f_lo: float = f * fhm - 0.3
	var f_hi: float = (f + 1) * fhm
	if absf(fwd.y) > 0.75 or p.y < f_lo or p.y > f_hi:
		info.steep = true
		range_info = info
		return
	var pd := _plan_distance(Vector2(from.x, from.z), Vector2(fwd.x, fwd.z).normalized(), f)
	info.plan = pd
	if pd < 0.0:
		info.mismatch = true
		info.diff = measured
	else:
		info.diff = pd - measured
		# along a wall at a slant its half thickness reads as much more
		var slant := clampf(absf((hit.normal as Vector3).dot(fwd)), 0.3, 1.0)
		info.mismatch = info.diff * slant > 0.25
	range_info = info

func _draw_laser(a: Vector3, b: Vector3, dot: bool) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.01:
		laser.visible = false
		return
	laser.visible = true
	laser.global_position = a + d * 0.5
	var y := d / L
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	laser.global_transform.basis = Basis(x, y * L, z)
	laser_dot.visible = dot
	laser_dot.global_position = b - d.normalized() * 0.01

var _caps: Array = []
var _caps_f := -99

## Distance along a horizontal ray to the nearest wall drawn on the permit plan for this floor.
func _plan_distance(o: Vector2, d: Vector2, f: int) -> float:
	var best := -1.0
	if f != _caps_f:
		# a wall has a thickness: seen end on (the wall between the two flights, a door's reveal)
		# it is its end you measure, so every line of the drawing gets one
		_caps_f = f
		_caps = building.plan_for(f) + building.plan_sills.filter(func(q): return q[0] == f)
		for seg: Array in _caps.duplicate():
			var along: Vector2 = (seg[2] - seg[1]).normalized() * 0.01
			var side := along.orthogonal().normalized() * 0.09
			_caps.append([f, seg[1] - side - along, seg[1] + side - along])
			_caps.append([f, seg[2] - side + along, seg[2] + side + along])
	for seg in _caps:
		var a: Vector2 = seg[1]
		var b: Vector2 = seg[2]
		var e := b - a
		var den := d.cross(e)
		if absf(den) < 1e-6:
			continue
		var w := a - o
		var t := w.cross(e) / den
		var u := w.cross(d) / den
		if t > 0.0 and u >= -0.02 and u <= 1.02:
			if best < 0.0 or t < best:
				best = t
	return best

# ------------------------------------------------------------------------------------------
# fear, getting caught
# ------------------------------------------------------------------------------------------

func _update_fear(dt: float) -> void:
	# nothing hunts you here: the building's unease (scares.gd) sets the heartbeat
	var target := 0.0
	if building and building.scares:
		target = building.scares.unease
	fear = move_toward(fear, target, dt * (0.8 if target > fear else 0.25))
	# the event-driven heartbeat: fade in fast (0.25 s), hold, fade out slowly (1.5 s), then stop
	if _spike_hold > 0.0:
		_spike_hold -= dt
		_spike_level = move_toward(_spike_level, 1.0, dt / 0.25)
	else:
		_spike_level = move_toward(_spike_level, 0.0, dt / 1.5)
	var lv := _spike_level
	if lv > 0.01 and not _beats.is_empty():
		# about 110 to 148 beats a minute, never quite even
		_beat_t -= dt
		if _beat_t <= 0.0:
			var bpm := 117.0 * _spike_rate
			_beat_t = 60.0 / bpm * _body_rng.randf_range(0.95, 1.05)
			heart.stream = _beats[_body_rng.randi() % _beats.size()]
			heart.pitch_scale = _body_rng.randf_range(0.95, 1.05)
			heart.volume_db = lerpf(-40.0, 0.0, lv) + _body_rng.randf_range(-1.5, 1.0)
			heart.play()
		# breathing through the mouth, quicker the worse it is: in, a catch, out, a pause
		_breath_t -= dt
		if _breath_t <= 0.0:
			var fast := clampf((_spike_rate - 0.94) / 0.32, 0.0, 1.0)
			var src: Array = _inhales if _breath_in else _exhales
			var w: AudioStreamWAV = src[_body_rng.randi() % src.size()]
			var pitch := _body_rng.randf_range(0.94, 1.06) * lerpf(1.0, 1.12, fast)
			breath.stream = w
			breath.pitch_scale = pitch
			breath.volume_db = lerpf(-40.0, -7.0, lv) + _body_rng.randf_range(-2.0, 0.5)
			breath.play()
			var gap := _body_rng.randf_range(0.05, 0.2) if _breath_in else _body_rng.randf_range(0.15, 0.7) * lerpf(1.0, 0.45, fast)
			_breath_t = w.get_length() / pitch + gap
			_breath_in = not _breath_in
	else:
		_beat_t = 0.0
		_breath_t = 0.0
		_breath_in = true
	if hud:
		hud.set_fear(fear)

func can_be_caught() -> bool:
	return not frozen and _grace <= 0.0

func caught() -> void:
	if not can_be_caught():
		return
	frozen = true
	_grace = 6.0
	if building:
		building.play_2d("Stinger", 0.0)
	caught_by_resident.emit()

## Torch dies for a few seconds, then stutters back.
func flash_out(seconds: float) -> void:
	_flash_out = maxf(_flash_out, seconds)
	if seconds > 0.3:
		spike(0.6)

## Something just showed itself. strength 0..1 (how close, how bad): sets the pace and how long
## the pounding heart and the breathing last (4 to 8 s).
func spike(strength: float = 1.0) -> void:
	strength = clampf(strength, 0.0, 1.0)
	_spike_hold = maxf(_spike_hold, lerpf(4.0, 8.0, strength))
	_spike_rate = maxf(_spike_rate if _spike_level > 0.05 else 0.0, lerpf(0.94, 1.26, strength))

## The heart and the breathing are going (between two beats too).
func heart_playing() -> bool:
	return _spike_level > 0.01

## Everything goes quiet at once (the true ending).
func hush() -> void:
	_spike_hold = 0.0
	_spike_level = 0.0
	heart.stop()
	breath.stop()

func spiking() -> bool:
	return _spike_level > 0.05

## After the "you're now a resident" screen: back to the stair landing of this floor.
func respawn() -> void:
	if building == null:
		return
	var f := current_floor()
	var p: Vector3 = building.landing(f)
	seated = false
	_sit_t = 0.0
	global_position = p
	velocity = Vector3.ZERO
	yaw = PI * 0.5
	pitch = 0.0
	_apply_look()
	snap()
	_grace = 6.0
	flashlight_on = true
	frozen = false
	if building:
		building.story.emit("respawn")
