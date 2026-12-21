extends Node3D
## The surveyor's own two hands, in front of the camera: they raise the rangefinder while 測距 is
## held, shake and point the spray can for 噴漆, hold the permit drawing up low in front of you
## like a sheet of paper (you can still see where you're going over it), and cup the two moon
## blocks at an altar, lift them and drop them on the floor (擲筊), one continuous movement.
## Drawn on their own layer (mirrors and the peephole don't see them), with a depth squeeze so
## they never sink into a wall you stand against.

const L_VIEW := 1 << 17
const REST_R := Vector3(0.24, -0.62, -0.26)
const REST_L := Vector3(-0.24, -0.62, -0.26)

var player: Node3D
var hud: Node

var _skin: StandardMaterial3D
var _sleeve: StandardMaterial3D
var right: Node3D
var left: Node3D
var _fingers := {}          # hand -> {sk: Skeleton3D, rest: {bone name: rest pose}}

var rangefinder: Node3D
var _screen: Label3D
var can: Node3D
var _mist: CPUParticles3D
var sheet: Node3D
var _paper: MeshInstance3D
var _paper_mat: StandardMaterial3D

var _item := ""             # what the right hand holds now: "", "range", "spray", "thing" (picked up, things.gd)
var torch: Node3D           # the flashlight, always in some hand (or clipped to the shirt)
var torch_lens: MeshInstance3D
var torch_hand := "R"       # "R", "L", or "vest" (switched off, or both hands full)
var plan_hand := "R"        # which hand holds the drawing while it is up
var _vest: Node3D
var _ho_t := -1.0           # a hand-off of the torch in progress
var _ho_from := ""
var _ho_to := ""
const TORCH_R := Vector3(-0.03, 0.012, -0.02)
var _spray_t := -1.0
var _spray_ms := 0
var _jiao_ms := 0
var _plan_w := 0.0

# 擲筊
var _jiao_t := -1.0
var _jiao_blocks: Array = []       # [node, final Transform3D, start, velocity, spin axis, landed]
var _jiao_done: Callable
var _jiao_at := Vector3.ZERO
var _jiao_T := 0.62

func _mat(c: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.use_z_clip_scale = true
	m.z_clip_scale = 0.3
	return m

func _mi(mesh: Mesh, m: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.layers = L_VIEW
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = maxf(h, r * 2.0 + 0.001)
	c.radial_segments = 12
	c.rings = 4
	return c

## A hand at its node's origin: the palm faces in (toward the middle of the screen), fingers point
## forward (-z) and curl inward, the thumb on top; the sleeve runs back and down to the elbow.
func _hand(side: float) -> Node3D:
	var h := Node3D.new()
	add_child(h)
	# the forearm: carries straight on out of the wrist, then away under the bottom of the screen
	var fwd := Vector3(side * 0.14, -0.2, 0.97).normalized()
	# the model's wrist section (measured from its vertices, z 0.05-0.07): centred at x = side*0.0087,
	# y = 0.012, 3.75 cm thick (x) and 5.25 cm wide (y). The arm is a round limb squashed to 0.7 in x
	# about the hand's origin, so its centre is set at x / 0.7 and it is made a millimetre fuller
	# than the wrist all round: the wrist bone used to poke out of its side as a dark ridge.
	var w0 := Vector3(side * 0.0087 / 0.7, 0.012, 0.05)
	var w1 := w0 + Vector3(0, 0.001, 0.034)
	var limb: Mesh = load("res://scripts/person.gd")._limb([[w0 - Vector3(0, 0, 0.03), 0.0235], [w0, 0.0278], [w1, 0.0296], [w1 + fwd * 0.12, 0.031], [w1 + fwd * 0.5, 0.038]], 24)
	var am := _mi(limb, _sleeve, Vector3.ZERO, h)
	am.scale = Vector3(0.7, 1.0, 1.0)
	# short sleeves and a bare wrist: the old wristwatch strap stood off the arm as a black band
	# the hand itself: a modelled, skinned human hand (WebXR hand model, MIT) posed bone by bone
	var model: Node3D = load("res://assets/hands/%s.glb" % ("right" if side > 0.0 else "left")).instantiate()
	h.add_child(model)
	# model space: fingers along -Y, thumb toward -Z, palm toward -X (right) / +X (left)
	var B := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
	model.transform = Transform3D(B, -(B * Vector3(side * 0.03, 0.0, 0.022)))
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		mi.material_override = _skin
		mi.layers = L_VIEW
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rest := {}
	for i in sk.get_bone_count():
		rest[sk.get_bone_name(i)] = sk.get_bone_global_rest(i)
	_fingers[h] = {"sk": sk, "rest": rest}
	h.set_meta("side", side)
	h.position = REST_R if side > 0.0 else REST_L
	return h

## grip 0 = open flat hand, 1 = a fist round something thick.
func _curl(h: Node3D, grip: float, thumb: float, instant: bool = false) -> void:
	var d: Dictionary = _fingers[h]
	var sk: Skeleton3D = d.sk
	# fingers close round a grip and open again over a fifth of a second, not in one frame
	if not instant and d.has("g"):
		var k_s := 1.0 - exp(-11.0 * get_process_delta_time())
		grip = lerpf(float(d.g), grip, k_s)
		thumb = lerpf(float(d.t), thumb, k_s)
	d["g"] = grip
	d["t"] = thumb
	var spread := [0.0, 0.0, 0.05, 0.12]
	var k := 0
	for f in ["index-finger", "middle-finger", "ring-finger", "pinky-finger"]:
		var g: float = grip * (1.0 + float(spread[k]))
		_chain(sk, d.rest, [f + "-metacarpal", f + "-phalanx-proximal", f + "-phalanx-intermediate", f + "-phalanx-distal", f + "-tip"],
			[0.0, 0.15 + g * 1.2, 0.12 + g * 1.45, 0.08 + g * 0.95, 0.0])
		k += 1
	_chain(sk, d.rest, ["thumb-metacarpal", "thumb-phalanx-proximal", "thumb-phalanx-distal", "thumb-tip"],
		[thumb * 0.3, 0.1 + thumb * 0.55, 0.1 + thumb * 0.75, 0.0])

## Bend a finger: every joint turns about its own x axis (positive = toward the palm), carrying the
## joints beyond it (the model's bones are stored flat, so the chain is walked here).
func _chain(sk: Skeleton3D, rest: Dictionary, names: Array, ang: Array) -> void:
	var prev_n := Transform3D()
	var prev_r := Transform3D()
	for k in names.size():
		var i := sk.find_bone(names[k])
		if i < 0:
			continue
		var r: Transform3D = rest[names[k]]
		var n := r if k == 0 else prev_n * (prev_r.affine_inverse() * r)
		n = n * Transform3D(Basis(Vector3.RIGHT, -float(ang[k])), Vector3.ZERO)
		sk.set_bone_pose_position(i, n.origin)
		sk.set_bone_pose_rotation(i, n.basis.get_rotation_quaternion())
		prev_n = n
		prev_r = r

func _ready() -> void:
	_skin = _mat(Color(0.66, 0.49, 0.39), 0.62)   # the same skin as the body in the mirror
	_skin.subsurf_scatter_enabled = false
	_sleeve = _skin   # short-sleeved uniform shirt: the forearm is bare
	right = _hand(1.0)
	left = _hand(-1.0)
	_curl(right, 0.2, 0.2, true)
	_curl(left, 0.2, 0.2, true)
	_build_rangefinder()
	_build_can()
	_build_sheet()
	_build_torch()

func _build_rangefinder() -> void:
	rangefinder = Node3D.new()
	right.add_child(rangefinder)
	rangefinder.position = Vector3(-0.034, 0.012, -0.03)
	var body := BoxMesh.new()
	body.size = Vector3(0.042, 0.11, 0.032)
	var yellow := _mat(Color(0.86, 0.62, 0.08), 0.5)
	var b := _mi(body, yellow, Vector3.ZERO, rangefinder)
	b.rotation.x = -PI * 0.5 + 0.12
	var bumper := BoxMesh.new()
	bumper.size = Vector3(0.046, 0.024, 0.036)
	var black := _mat(Color(0.05, 0.05, 0.055), 0.6)
	_mi(bumper, black, Vector3(0, 0.002, -0.055), rangefinder)
	_mi(bumper, black, Vector3(0, -0.004, 0.05), rangefinder)
	# the lens and the laser window at the front
	var lens := CylinderMesh.new()
	lens.top_radius = 0.007; lens.bottom_radius = 0.007; lens.height = 0.004
	var glass := _mat(Color(0.05, 0.06, 0.08), 0.1, 0.5)
	var l1 := _mi(lens, glass, Vector3(-0.009, 0.006, -0.074), rangefinder)
	l1.rotation.x = PI * 0.5
	var red := _mat(Color(0.6, 0.02, 0.02), 0.2)
	red.emission_enabled = true
	red.emission = Color(1.0, 0.05, 0.03)
	var l2 := _mi(lens, red, Vector3(0.01, 0.006, -0.074), rangefinder)
	l2.rotation.x = PI * 0.5
	l2.scale = Vector3(0.6, 1.0, 0.6)
	# the screen on top, lit, showing the reading
	var scr := QuadMesh.new()
	scr.size = Vector2(0.03, 0.036)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.55, 0.75, 0.55)
	sm.emission_enabled = true
	sm.emission = Color(0.25, 0.4, 0.25)
	sm.use_z_clip_scale = true
	sm.z_clip_scale = 0.3
	var sq := _mi(scr, sm, Vector3(0, 0.0185, -0.012), rangefinder)
	sq.rotation.x = -PI * 0.5 + 0.12
	_screen = Label3D.new()
	_screen.text = "--.--"
	_screen.font_size = 64
	_screen.pixel_size = 0.00018
	_screen.modulate = Color(0.05, 0.1, 0.05)
	_screen.outline_size = 0
	_screen.no_depth_test = false
	_screen.layers = L_VIEW
	_screen.position = Vector3(0, 0.0192, -0.012)
	_screen.rotation.x = -PI * 0.5 + 0.12
	rangefinder.add_child(_screen)
	for k in 3:
		var key := BoxMesh.new()
		key.size = Vector3(0.008, 0.003, 0.006)
		_mi(key, black, Vector3(-0.012 + k * 0.012, 0.0175, 0.022), rangefinder)
	rangefinder.visible = false

func _build_can() -> void:
	can = Node3D.new()
	right.add_child(can)
	can.position = Vector3(-0.036, 0.0, -0.035)
	var red := _mat(Color(0.66, 0.08, 0.06), 0.35, 0.4)
	var body := CylinderMesh.new()
	body.top_radius = 0.032; body.bottom_radius = 0.032; body.height = 0.17; body.radial_segments = 20
	_mi(body, red, Vector3(0, 0.0, 0), can)
	var label := CylinderMesh.new()
	label.top_radius = 0.0325; label.bottom_radius = 0.0325; label.height = 0.07; label.radial_segments = 20
	_mi(label, _mat(Color(0.9, 0.88, 0.82), 0.6), Vector3(0, -0.02, 0), can)
	var shoulder := SphereMesh.new()
	shoulder.radius = 0.032; shoulder.height = 0.03; shoulder.radial_segments = 20; shoulder.rings = 6
	shoulder.is_hemisphere = true
	var steel := _mat(Color(0.75, 0.75, 0.74), 0.3, 0.9)
	_mi(shoulder, steel, Vector3(0, 0.085, 0), can).scale = Vector3(1, 0.8, 1)
	var cap := CylinderMesh.new()
	cap.top_radius = 0.009; cap.bottom_radius = 0.01; cap.height = 0.016
	_mi(cap, _mat(Color(0.95, 0.95, 0.93), 0.5), Vector3(0, 0.104, 0), can)
	var nozzle := BoxMesh.new()
	nozzle.size = Vector3(0.006, 0.005, 0.004)
	_mi(nozzle, _mat(Color(0.1, 0.1, 0.1), 0.5), Vector3(0, 0.106, -0.01), can)
	_mist = CPUParticles3D.new()
	can.add_child(_mist)
	_mist.position = Vector3(0, 0.106, -0.014)
	_mist.emitting = false
	_mist.amount = 40
	_mist.lifetime = 0.45
	_mist.local_coords = false
	_mist.direction = Vector3(0, 0, -1)
	_mist.spread = 9.0
	_mist.initial_velocity_min = 2.2
	_mist.initial_velocity_max = 3.0
	_mist.damping_min = 4.0
	_mist.damping_max = 6.0
	_mist.gravity = Vector3(0, -0.2, 0)
	_mist.scale_amount_min = 0.5
	_mist.scale_amount_max = 1.6
	var pq := QuadMesh.new()
	pq.size = Vector2(0.03, 0.03)
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.albedo_color = Color(0.75, 0.08, 0.05, 0.22)
	pmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pq.material = pmat
	_mist.mesh = pq
	_mist.layers = L_VIEW | 1
	can.visible = false

func _build_sheet() -> void:
	sheet = Node3D.new()
	add_child(sheet)
	_paper = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.3, 0.42)
	_paper.mesh = q
	_paper_mat = StandardMaterial3D.new()
	_paper_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paper_mat.albedo_color = Color(0.86, 0.86, 0.82)
	_paper_mat.use_z_clip_scale = true
	_paper_mat.z_clip_scale = 0.3
	_paper_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paper.material_override = _paper_mat
	_paper.layers = L_VIEW
	_paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.add_child(_paper)
	# a little curl at the bottom edge, where the paper was rolled up
	var roll := CylinderMesh.new()
	roll.top_radius = 0.008; roll.bottom_radius = 0.008; roll.height = 0.3; roll.radial_segments = 10
	var rm := _mi(roll, _mat(Color(0.75, 0.74, 0.68), 0.95), Vector3(0, -0.21, 0.006), sheet)
	rm.rotation.z = PI * 0.5
	sheet.position = Vector3(-0.05, -0.75, -0.42)
	sheet.visible = false

func _build_torch() -> void:
	torch = Node3D.new()
	var body := CylinderMesh.new()
	body.top_radius = 0.013; body.bottom_radius = 0.012; body.height = 0.15; body.radial_segments = 14
	var black := _mat(Color(0.04, 0.04, 0.045), 0.45, 0.3)
	var b := _mi(body, black, Vector3(0, 0, 0.01), torch)
	b.rotation.x = PI * 0.5
	var head := CylinderMesh.new()
	head.top_radius = 0.021; head.bottom_radius = 0.014; head.height = 0.04; head.radial_segments = 14
	var hm := _mi(head, _mat(Color(0.55, 0.55, 0.56), 0.3, 0.9), Vector3(0, 0, -0.08), torch)
	hm.rotation.x = -PI * 0.5
	var lens := CylinderMesh.new()
	lens.top_radius = 0.019; lens.bottom_radius = 0.019; lens.height = 0.002; lens.radial_segments = 14
	var lm := _mat(Color(1.0, 0.95, 0.8), 0.1)
	lm.emission_enabled = true
	lm.emission = Color(1.0, 0.92, 0.75)
	lm.emission_energy_multiplier = 3.0
	torch_lens = _mi(lens, lm, Vector3(0, 0, -0.101), torch)
	torch_lens.rotation.x = PI * 0.5
	var sw := BoxMesh.new()
	sw.size = Vector3(0.008, 0.004, 0.012)
	_mi(sw, _mat(Color(0.6, 0.05, 0.03), 0.5), Vector3(0, 0.014, 0.0), torch)
	for g in torch.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	right.add_child(torch)
	torch.position = TORCH_R
	_vest = Node3D.new()
	add_child(_vest)
	_vest.position = Vector3(0.09, -0.52, -0.12)

## Right-handed: one thing in hand is always in the right hand. The torch, alone, is in the right;
## take out something else (the rangefinder, the can, the drawing) and the torch goes over to the
## left so the right takes the new thing. With the torch and two other things the torch is clipped
## to the shirt pocket and lights from the chest; switched off, it is put away there.
## tool: the right hand has (or is getting) the rangefinder or the can.
func _torch_want(plan: bool, tool: bool) -> String:
	if not player.flashlight_on:
		return "vest"
	if tool and plan:
		return "vest"
	if tool or plan:
		return "L"
	return "R"

func _torch_parent(h: String) -> Node3D:
	return left if h == "L" else (right if h == "R" else _vest)

func _place_torch(h: String) -> void:
	var gt := torch.global_transform
	torch.get_parent().remove_child(torch)
	_torch_parent(h).add_child(torch)
	torch.global_transform = gt
	torch_hand = h

## Hands busy passing the torch: they meet in front of the chest (or one goes to the pocket),
## the torch changes hands halfway, and each hand is let go as soon as it has done its part, so
## the right can already be bringing up the rangefinder while the left settles the torch.
## Returns [right busy, left busy].
const HO_SWAP := 0.24
const HO_END := 0.46
func _update_handoff(dt: float, sway: Vector3) -> Array:
	if _ho_t < 0.0:
		return [false, false]
	_ho_t += dt
	var meet := _ho_from != "vest" and _ho_to != "vest"
	if _ho_t >= HO_SWAP and torch_hand != _ho_to:
		_place_torch(_ho_to)
	# a hand is busy while it still has the torch, or is the one taking it
	var busy_r := torch_hand == "R" or _ho_to == "R"
	var busy_l := torch_hand == "L" or _ho_to == "L"
	if meet:
		if busy_r:
			_approach(right, Vector3(0.035, -0.2, -0.3) + sway * 0.4, Vector3(0.3, 0.2, 0.0), dt, 18.0)
		if busy_l:
			_approach(left, Vector3(-0.035, -0.2, -0.3) + sway * 0.4, Vector3(0.3, -0.2, 0.0), dt, 18.0)
	elif _ho_t < HO_SWAP:
		var pocket_hand := _ho_to if _ho_from == "vest" else _ho_from
		var hn: Node3D = right if pocket_hand == "R" else left
		_approach(hn, _vest.position + Vector3(0.0, 0.06, -0.03), Vector3(0.6, 0.0, 0.0), dt, 18.0)
	# the torch settles into its new grip
	var want_local := Vector3.ZERO
	var want_rot := Vector3.ZERO
	match torch_hand:
		"R": want_local = TORCH_R
		"L": want_local = Vector3(-TORCH_R.x, TORCH_R.y, TORCH_R.z)
		_: want_rot = Vector3(-1.2, 0.0, 0.0)
	_approach(torch, want_local, want_rot, dt, 18.0)
	# to or from the pocket: once the torch has changed places the hand goes on its way with it
	if not meet and _ho_t >= HO_SWAP:
		busy_r = false
		busy_l = false
	if _ho_t >= HO_END:
		_ho_t = -1.0
		torch.position = want_local
		torch.rotation = want_rot
	return [busy_r, busy_l]

## The torch in hand, raised in front: where the flashlight beam comes from.
func torch_tip() -> Vector3:
	return torch_lens.global_position + torch.global_basis * Vector3(0, 0, -0.03)

func set_plan_texture(t: Texture2D) -> void:
	_paper_mat.albedo_texture = t
	_paper_mat.albedo_color = Color(1, 1, 1)

const PLAN_TOP := -0.12   # where the drawing's top edge is on screen (-1 bottom, 1 top): below the
                          # middle, so the crosshair, the beam and the rangefinder's dot stay clear of it
const PLAN_BOT := -0.99   # the bottom edge just in sight: the whole drawing can be read
const PLAN_TILT := 0.38   # tilted back, top away from you, like a clipboard held to read

## Holding the drawing like a sheet of paper: pinched at a lower corner, the thumb flat on the
## front, the fingers behind it. The hand (palm inward, thumb up when at rest) is turned about the
## sheet's own left-right line so the thumb comes in front and the fingers go up behind the paper,
## and rolled so they point in toward the middle of the sheet. The point between the thumb and the
## index finger is put on the paper's edge. Returns [position, euler] in the camera's space.
## grip: where on the sheet (x is mirrored for the left hand), the roll toward the middle of the
## sheet, a turn about its up line (shows the back of the hand), the tilt that brings the thumb
## to the front, and how much the fingers and the thumb bend.
var grip := {"at": Vector2(0.14, -0.18), "roll": 0.0, "yaw": 0.0, "tilt": 1.3, "fingers": 0.4, "thumb": 0.6}

func _sheet_grip(h: Node3D) -> Array:
	var side: float = h.get_meta("side")
	var roll: float = grip.roll
	var hl := Basis(Vector3.BACK, roll * side) * Basis(Vector3.UP, float(grip.yaw) * side) * Basis(Vector3.RIGHT, float(grip.tilt))
	var b: Basis = sheet.transform.basis * hl
	var crotch := _crotch(h)
	var at: Vector3 = sheet.transform * Vector3(grip.at.x * side, grip.at.y, 0.0)
	return [at - b * crotch, b.get_euler()]

## Where the web of the hand is (between thumb and index finger, a little off the palm), in the
## hand's own space, from the model's bones at rest.
func _crotch(h: Node3D) -> Vector3:
	if h.has_meta("crotch"):
		return h.get_meta("crotch")
	var d: Dictionary = _fingers[h]
	var sk: Skeleton3D = d.sk
	var to_h: Transform3D = h.global_transform.affine_inverse() * sk.global_transform
	var a: Vector3 = to_h * (d.rest["index-finger-phalanx-proximal"] as Transform3D).origin
	var t: Vector3 = to_h * (d.rest["thumb-phalanx-proximal"] as Transform3D).origin
	var c := a.lerp(t, 0.45)
	h.set_meta("crotch", c)
	return c

func _things() -> Node:
	var b = player.building if player and "building" in player else null
	return b.things if b and "things" in b else null

## Where a picked-up thing is held now (camera space), or null.
func _held_point() -> Variant:
	var t := _things()
	return t.held_point() if t else null

func _held_grip() -> String:
	var t := _things()
	return t.held_grip() if t and t.has_method("held_grip") else ""

## Inside the right fist, where the torch is gripped (world space), and the line the fist closes
## round: a handle held there runs along it.
func grip_point() -> Array:
	return [right.global_transform * TORCH_R, (right.global_basis * Vector3.BACK).normalized()]

## The middle of the right palm, just above the skin (world space), and the way the palm faces.
func palm_top() -> Array:
	if not right.has_meta("palm"):
		var d: Dictionary = _fingers[right]
		var sk: Skeleton3D = d.sk
		var to_h: Transform3D = right.global_transform.affine_inverse() * sk.global_transform
		var w: Vector3 = to_h * (d.rest["wrist"] as Transform3D).origin
		var m: Vector3 = to_h * (d.rest["middle-finger-phalanx-proximal"] as Transform3D).origin
		right.set_meta("palm", w.lerp(m, 0.6) + Vector3(-0.022, 0, 0))   # the palm faces -x
	var up: Vector3 = (right.global_basis * Vector3(-1, 0, 0)).normalized()
	return [right.global_transform * (right.get_meta("palm") as Vector3), up]

## How far the drawing is up, eased (0 down, 1 held up in front).
func _plan_e() -> float:
	return _plan_w * _plan_w * (3.0 - 2.0 * _plan_w)

func plan_up() -> bool:
	return hud != null and hud.plan_view != null and hud.plan_view.visible

## 噴漆 pressed: the can comes up, a shake, a push forward with the mist.
func spray() -> void:
	_spray_t = 0.0
	_spray_ms = Time.get_ticks_msec()

## 擲筊: blocks are two Node3D already in the scene; finals their resting transforms on the floor;
## done is called once both have come to rest.
func throw_blocks(blocks: Array, finals: Array, at: Vector3, done: Callable) -> void:
	for it in _jiao_blocks:
		if is_instance_valid(it[0]) and it[0].get_parent() == self:
			it[0].queue_free()
	_jiao_blocks.clear()
	for k in blocks.size():
		var n: Node3D = blocks[k]
		var gt: Transform3D = n.global_transform
		n.get_parent().remove_child(n)
		add_child(n)
		n.top_level = false
		_jiao_blocks.append([n, finals[k], Vector3.ZERO, Vector3.ZERO, Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), false, gt])
		for c in n.get_children():
			if c is GeometryInstance3D:
				(c as GeometryInstance3D).layers = 1
	_jiao_t = 0.0
	_jiao_ms = Time.get_ticks_msec()
	_jiao_at = at
	_jiao_done = done

func throwing() -> bool:
	return _jiao_t >= 0.0

## Move a hand (or what it holds) toward a pose like an arm does: a critically damped spring, so
## it sets off gently, travels, and slows into place without a jolt at the start or an overshoot
## at the end (the old exponential chase jumped to full speed on the first frame). rate keeps its
## old meaning: higher is quicker.
var _spring := {}   # node -> [linear velocity, angular velocity]

func _approach(n: Node3D, pos: Vector3, rot: Vector3, dt: float, rate: float) -> void:
	var w := rate * 0.75
	var st: Array = _spring.get(n, [Vector3.ZERO, Vector3.ZERO])
	var v: Vector3 = st[0]
	var av: Vector3 = st[1]
	var q1 := Quaternion.from_euler(rot)
	# small steps, so a long frame (a hitch while loading) cannot make the spring overshoot
	var left_t := minf(dt, 0.1)
	while left_t > 0.0:
		var h := minf(left_t, 1.0 / 120.0)
		left_t -= h
		v += ((pos - n.position) * w * w - v * 2.0 * w) * h
		n.position += v * h
		var dq := (q1 * n.quaternion.inverse()).normalized()
		if dq.w < 0.0:
			dq = -dq
		var ang := dq.get_angle()
		var err := dq.get_axis() * ang if ang > 1e-5 else Vector3.ZERO
		av += (err * w * w - av * 2.0 * w) * h
		var a_len := av.length() * h
		if a_len > 1e-7:
			n.quaternion = (Quaternion(av.normalized(), a_len) * n.quaternion).normalized()
	_spring[n] = [v, av]

func _process(dt: float) -> void:
	if player == null:
		return
	var t := Time.get_ticks_msec() * 0.001
	var sway := Vector3(sin(t * 1.3) * 0.003, sin(t * 2.1) * 0.003, 0.0)
	var vel: Vector3 = player.velocity if "velocity" in player else Vector3.ZERO
	var spd := Vector2(vel.x, vel.z).length()
	sway += Vector3(sin(t * 8.0) * 0.006, absf(sin(t * 8.0)) * -0.008, 0.0) * clampf(spd / 3.0, 0.0, 1.0)

	if _jiao_t >= 0.0:
		_update_jiao(dt, sway)
		return

	# what the right hand should hold
	var want := ""
	if _spray_t >= 0.0:
		want = "spray"
	elif player.ranging:
		want = "range"
	# something picked up to look at (things.gd) sits on the right palm, like any other thing
	var held = _held_point()
	if held != null and want == "":
		want = "thing"
	var plan := plan_up()
	# the torch goes back to the right hand only once the right has put its tool away
	var tool := want != "" or _item != ""
	plan_hand = "L" if tool else "R"
	var tw := _torch_want(plan, tool)
	if tw != torch_hand and _ho_t < 0.0:
		_ho_t = 0.0
		_ho_from = torch_hand
		_ho_to = tw
	var busy: Array = _update_handoff(dt, sway)
	var busy_r: bool = busy[0]
	var busy_l: bool = busy[1]
	if busy_r:
		pass
	elif want != _item:
		# swap down out of sight, then come back up with the other thing
		_approach(right, REST_R, Vector3.ZERO, dt, 14.0)
		if right.position.distance_to(REST_R) < 0.08:
			_item = want
	var rp := REST_R
	var rr := Vector3.ZERO
	match _item:
		"thing":
			var gm := _held_grip()
			if gm == "top":
				# a fist round the handle, the thing hanging under it (things.gd: grip_point())
				rp = Vector3(0.08, -0.07, -0.37)
				rr = Vector3(0.05, 0.12, 0.0)
			elif gm == "side":
				# the handle gripped upright like a mug's, the jug to the left of the hand
				rp = Vector3(0.12, -0.13, -0.38)
				rr = Vector3(PI * 0.5, 0.0, 0.0)
			else:
				# palm up, a little tipped toward you, the thumb to the outside: what was picked up
				# sits on the palm (things.gd puts it on palm_top())
				rp = Vector3(0.05, -0.15, -0.32)
				rr = Vector3(0.45, 0.0, -PI * 0.5)
		"range":
			rp = Vector3(0.12, -0.115, -0.31)
			rr = Vector3(0.12, 0.1, 0.0)
		"spray":
			if _spray_t >= 0.0 and want == "spray":
				_spray_t += dt
			var s := maxf(_spray_t, 0.0)
			rp = Vector3(0.15, -0.15, -0.36)
			rr = Vector3(0.0, 0.1, 0.0)
			if s < 0.32:
				rp.y += sin(s * 50.0) * 0.022   # the shake, the ball rattling inside
			elif s < 0.95:
				rp += Vector3(-0.02, 0.03, -0.06)
				rr = Vector3(0.1, 0.18, 0.0)
			if _spray_t >= 1.2:
				_spray_t = -1.0
			_mist.emitting = _spray_t >= 0.32 and _spray_t < 0.9
		"":
			if _plan_w > 0.01 and plan_hand == "R" and torch_hand != "R":
				# the drawing pinched at its right edge, low down, clear of what is drawn
				var g: Array = _sheet_grip(right)
				rp = REST_R.lerp(g[0], _plan_e())
				rr = Vector3.ZERO.lerp(g[1], _plan_e())
			elif torch_hand == "R":
				# the torch held low on the right, pointing where you look
				rp = Vector3(0.13, -0.17, -0.33)
				rr = Vector3(0.08, 0.05, 0.0)
	if want == _item and not busy_r:
		_approach(right, rp + sway, rr, dt, 12.0)
	rangefinder.visible = _item == "range"
	can.visible = _item == "spray"
	var r_grip := (_item != "" and _item != "thing") or torch_hand == "R"
	var r_plan := plan and plan_hand == "R" and not r_grip
	# on the paper: the fingers lightly bent behind it, the thumb nearly straight on the front
	if _item == "thing" and _held_grip() in ["top", "side"]:
		_curl(right, 0.95, 0.8)
	elif _item == "thing":
		_curl(right, 0.5, 0.35)
	else:
		_curl(right, 0.95 if r_grip else (float(grip.fingers) if r_plan else 0.2), 0.8 if r_grip else (float(grip.thumb) if r_plan else 0.3))
	if _item == "range" and player.range_info.get("ok", false):
		_screen.text = "%.2f" % float(player.range_info.get("measured", 0.0))
	elif _item == "range":
		_screen.text = "--.--"

	# the drawing in the left hand, low and tilted back, so the hallway stays in view over it
	_plan_w = move_toward(_plan_w, 1.0 if plan else 0.0, dt * 3.5)
	var e := _plan_w * _plan_w * (3.0 - 2.0 * _plan_w)
	sheet.visible = _plan_w > 0.01
	# held low like a clipboard and tilted back a little: the whole sheet fills the lower half of
	# the screen (its top edge just below the middle, PLAN_TOP), and the way ahead, the crosshair
	# and the torch's beam stay in view above it. Solved for this field of view: the top and bottom edges land on PLAN_TOP / PLAN_BOT.
	var cam_n: Camera3D = get_parent() as Camera3D
	var half := tan(deg_to_rad((cam_n.fov if cam_n else 75.0) * 0.5))
	var hh := 0.21                      # half the sheet's height
	var ca := cos(PLAN_TILT)
	var sa := sin(PLAN_TILT)
	var zc := (2.0 * hh * ca - (PLAN_TOP + PLAN_BOT) * half * hh * sa) / ((PLAN_TOP - PLAN_BOT) * half)
	var yc := PLAN_TOP * half * (zc + hh * sa) - hh * ca
	sheet.position = Vector3(-0.004, lerpf(-0.75, yc, e), lerpf(-0.36, -zc, e)) + sway * 0.4
	sheet.rotation = Vector3(lerpf(-1.2, -PLAN_TILT, e), lerpf(0.0, 0.03, e), 0.015)
	var lp := REST_L
	var lr := Vector3.ZERO
	if torch_hand == "L":
		# the torch held low on the left, pointing where you look
		lp = Vector3(-0.13, -0.17, -0.33)
		lr = Vector3(0.08, -0.05, 0.0)
	elif _plan_w > 0.01 and plan_hand == "L":
		# pinched at its left edge, low down, clear of the drawing
		var g: Array = _sheet_grip(left)
		lp = REST_L.lerp(g[0], e)
		lr = Vector3.ZERO.lerp(g[1], e)
	if not busy_l:
		_approach(left, lp + sway * 0.8, lr, dt, 14.0)
	var l_plan := plan and plan_hand == "L"
	_curl(left, 0.95 if torch_hand == "L" else (float(grip.fingers) if l_plan else 0.2), 0.8 if torch_hand == "L" else (float(grip.thumb) if l_plan else 0.2))
	# the beam comes from the torch, wherever it is now
	if player.flash:
		var cam2: Node3D = get_parent()
		var tip: Vector3 = cam2.to_local(torch_tip())
		player.flash.position = player.flash.position.lerp(tip, 1.0 - exp(-20.0 * dt))
		var lm := torch_lens.material_override as StandardMaterial3D
		lm.emission_energy_multiplier = 3.0 if player.flash.visible else 0.0
		# off, the glass is just glass over a dark reflector (the mirror's copy shares this material)
		lm.albedo_color = Color(1.0, 0.95, 0.8) if player.flash.visible else Color(0.16, 0.16, 0.15)

func _update_jiao(dt: float, sway: Vector3) -> void:
	_jiao_t += dt
	if torch_hand != "vest":
		# both hands for the blocks: the torch goes in the shirt pocket first
		_ho_t = -1.0
		_place_torch("vest")
		torch.position = Vector3.ZERO
		torch.rotation = Vector3(-1.2, 0.0, 0.0)
	var t := _jiao_t
	rangefinder.visible = false
	can.visible = false
	sheet.visible = false
	var cam: Node3D = get_parent()
	# 1: the hands come together in front of the chest, the blocks between the palms, and bow three
	#    times as you ask; 2: they lift and open, and the blocks drop to the floor
	var pr := Vector3(0.034, -0.1, -0.3)
	var pl := Vector3(-0.034, -0.1, -0.3)
	var rot_r := Vector3(0.2, 0.0, 0.0)
	var rot_l := Vector3(0.2, 0.0, 0.0)
	if t < 0.25:
		pass
	elif t < 1.15:
		var b := sin((t - 0.25) / 0.9 * PI * 3.0) * 0.025
		pr.y += b
		pl.y += b
	elif t < 1.45:
		var u := (t - 1.15) / 0.3
		pr += Vector3(0.0, 0.07 * u, -0.04 * u)
		pl += Vector3(0.0, 0.07 * u, -0.04 * u)
	else:
		var u2 := clampf((t - 1.45) / 0.25, 0.0, 1.0)
		pr += Vector3(0.05 * u2, 0.07 - 0.12 * u2, -0.04 - 0.05 * u2)
		pl += Vector3(-0.05 * u2, 0.07 - 0.12 * u2, -0.04 - 0.05 * u2)
		rot_r = Vector3(0.2 - 0.9 * u2, 0.0, -0.5 * u2)
		rot_l = Vector3(0.2 - 0.9 * u2, 0.0, 0.5 * u2)
		if t > 2.1:
			pr = REST_R
			pl = REST_L
	_approach(right, pr + sway * 0.5, rot_r, dt, 16.0)
	_approach(left, pl + sway * 0.5, rot_l, dt, 16.0)
	# your eyes follow the blocks down to the floor
	if t > 1.3 and t < 2.6 and "pitch" in player:
		var cam3: Node3D = get_parent()
		var d: Vector3 = _jiao_at - cam3.global_position
		var tp := atan2(d.y, Vector2(d.x, d.z).length())
		var ty := atan2(-d.x, -d.z)
		var kk := 1.0 - exp(-3.2 * dt)
		player.pitch = lerp_angle(player.pitch, clampf(tp, -1.3, 0.2), kk)
		player.yaw = lerp_angle(player.yaw, ty, kk * 0.5)
		player._apply_look()
	var cupped := t < 1.5
	_curl(right, 0.55 if cupped else 0.15, 0.5)
	_curl(left, 0.55 if cupped else 0.15, 0.5)
	var release := 1.5
	for k in _jiao_blocks.size():
		var it: Array = _jiao_blocks[k]
		var n: Node3D = it[0]
		if not is_instance_valid(n):
			continue
		if t < release:
			# held between the palms, flat faces together
			var mid: Vector3 = (right.position + left.position) * 0.5 + Vector3(0, 0.0, -0.025)
			n.position = mid + Vector3((k - 0.5) * 0.012, 0, 0)
			n.rotation = Vector3(0, 0, (k - 0.5) * 2.0 * PI * 0.5)
			n.scale = Vector3.ONE * 0.8
			continue
		if it[5]:
			continue
		if it[2] == Vector3.ZERO:
			# let go: from here on the block lives in the world and falls onto its final spot
			var g: Transform3D = n.global_transform
			remove_child(n)
			player.get_parent().add_child(n)
			n.global_transform = g
			n.scale = Vector3.ONE
			var p0: Vector3 = g.origin
			var p1: Vector3 = (it[1] as Transform3D).origin + Vector3(0, 0.03, 0)
			var T := _jiao_T + k * 0.05
			it[2] = p0
			it[3] = (p1 - p0) / T - 0.5 * Vector3(0, -9.8, 0) * T
			it[6] = T
		var ft: float = t - release
		var T2: float = it[6]
		if ft < T2:
			n.global_position = it[2] + it[3] * ft + 0.5 * Vector3(0, -9.8, 0) * ft * ft
			n.rotate(it[4], dt * 14.0)
		else:
			# the clack on the floor, a small hop, then it lies as it fell
			var st: float = ft - T2
			var fin: Transform3D = it[1]
			var hop := maxf(0.0, sin(clampf(st / 0.18, 0.0, 1.0) * PI)) * 0.025
			var k2 := clampf(st / 0.22, 0.0, 1.0)
			n.global_position = fin.origin + Vector3(0, hop, 0)
			n.quaternion = n.quaternion.slerp(fin.basis.get_rotation_quaternion(), k2)
			if st >= 0.22:
				n.global_transform = fin
				it[5] = true
			if not n.has_meta("clacked"):
				n.set_meta("clacked", true)
				if player.building:
					player.building.play_at("WoodDrop", fin.origin, -6.0 - k * 3.0, randf_range(0.95, 1.15))
	var all_down := _jiao_blocks.size() > 0
	for it in _jiao_blocks:
		all_down = all_down and it[5]
	if all_down and t > 2.3:
		_jiao_t = -1.0
		_jiao_blocks.clear()
		if _jiao_done.is_valid():
			_jiao_done.call()
	if cam == null:
		return
