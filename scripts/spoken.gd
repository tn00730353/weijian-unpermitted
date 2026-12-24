extends Node3D
## What the supervisor and the people of the house talk about, there to be found:
##   - 「跟著電線走，會走出來」: the wire he nailed up on 4F, from the back rooms to the stairs
##   - 「有一道牆，敲起來是空的」: knock on a wall with 互動, and the false ones answer
##   - 「要是聽到車衣服的聲音」: 3F at night, until you come near the machine
##   - 「頂樓的鐵皮會叫」: gusts under the tin sheets
##   - 「頂樓那邊的燈，剛剛自己亮了」: the bulb of the old shack, dark until then
##   - 「牆壁裡面有光」: a line of light along the foot of the walls that are not on the plan
##   - 「拆除隊四點就到」: their excavator is on the road already, nobody in it
##   - 「紅色的衣服不要碰」: the red dress by the sewing table, a name tag pinned on it
##   - 「門口那個拆字，是誰寫的」: painted by the stair door long before you came
##   - 「你一跑，後面的也會跟著跑」: stop running on the stairs, and listen
##   - 「阿嬤還在睡，你敲小聲一點」: the quilt in the old couple's room rises and falls
##   - 「你這樣，它會痛」: paint on a wall that is lawful

const WIRE_H := 222.0          # over the doors of 4F, cm
const Small := preload("res://scripts/small_things.gd")

var building: Node3D
var _b: MeshBuilder
var _wire := PackedVector3Array()     # its corners in plan cm, for the tests
var _sew_t := 25.0
var _tin_t := 6.0
var _run_t := 0.0
var _after := -1.0
var _after_n := 0
var _after_at := Vector3.ZERO
var _shack := {}               # the flicker entry of the bulb in the tin shack
var _shack_base := 0.0
var _shack_glow := 0.0
var _hurts: Array = []         # decals that seep: [decal, seconds]
var _asleep: Node3D            # the quilt of 2F 之1 with nobody under it
var _asleep_b := Basis.IDENTITY
var _breath := 0.0
var _knocked_empty := false
var digger_lamps: StandardMaterial3D

func G(x: float, y: float, z: float) -> Vector3:
	return building.G(x, y, z)

func _ready() -> void:
	_b = MeshBuilder.new(building.lib)
	for s: int in [-1, 1]:
		_run_wire(s)
	_hall_wire()
	_dress()
	_excavator()
	for body in _b.finalize(self):
		pass
	_light_in_the_walls()
	# painted long ago, half washed off: whose hand it was nobody knows
	building.decal("T_Spray_D.png", 285, 131, 86, Vector3(-1, 0, 0), 62, 62, 0.62, true)
	building.decal("T_Spray_D.png", 590, -150, building.FH + 215, Vector3(0, 1, 0), 60, 60, 0.55, true)
	for fl: Dictionary in building.flickers:
		if fl.light == building.shack_light:
			_shack = fl
			_shack_base = fl.base
			_shack_glow = fl.glow_base
	_shack_dark(building.cleared_count < 4)
	for q in building.quilts:
		if q != null and building.floor_at(q.global_position.y + 0.3) == 1 and q.global_position.x < 0.0 and _asleep == null:
			_asleep = q
			_asleep_b = q.basis
			if building.mobile:
				for g in q.find_children("*", "GeometryInstance3D", true, false):
					g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	building.story.connect(_heard)

# ---------------- the wire ----------------

## Along a line of corners (plan cm): the cable, sagging a little between its clips.
func _cable(P: Array, out: Vector3) -> void:
	for i in P.size() - 1:
		var a: Vector3 = P[i]
		var c: Vector3 = P[i + 1]
		var L := a.distance_to(c)
		var n := maxi(1, roundi(L / 46.0))
		var flat := absf(a.z - c.z) < absf(a.x - c.x) + absf(a.y - c.y)
		for k in n:
			var p := a.lerp(c, float(k) / n)
			var q := a.lerp(c, float(k + 1) / n)
			var last := p
			var sub := 4 if flat else 1
			for j in sub:
				var u := float(j + 1) / sub
				var r := p.lerp(q, u) - Vector3(0, 0, 1.1 * 4.0 * u * (1.0 - u) if flat else 0.0)
				_b.cyl("Black", G(last.x, last.y, last.z), G(r.x, r.y, r.z), 0.0045, 6, 0, false)
				last = r
			# the clip: a white plastic saddle and its nail
			var w := G(p.x, p.y, p.z)
			_b.box("PaintWhite", w - Vector3(0.008, 0.008, 0.008), w + Vector3(0.008, 0.008, 0.008), 0)
		_wire.append(a)
	_wire.append(P[-1])
	var e: Vector3 = P[-1]
	_b.sphere("Black", G(e.x, e.y, e.z), 0.006)

func _run_wire(s: int) -> void:
	var z0: float = 3 * building.FH
	var z := z0 + WIRE_H
	var u := func(o: float) -> float: return building.UY(s, o)
	# from the back room, out over its door, down the length of the corridor
	_cable([Vector3(1790, u.call(119.2), z), Vector3(612, u.call(119.2), z)], Vector3.ZERO)
	# through the wall into the front room, round to the front door and over it
	_cable([Vector3(599.2, u.call(119.2), z), Vector3(599.2, u.call(12.8), z), Vector3(350, u.call(12.8), z), Vector3(350, u.call(12.8), z + 40)], Vector3.ZERO)
	for q: Array in [[612.4, 119.2, 1.0], [599.6, 119.2, -1.0]]:      # the porcelain tube it goes through
		_b.cyl("White", G(q[0], u.call(q[1]), z), G(q[0] + q[2] * 1.6, u.call(q[1]), z), 0.011, 12)
	_b.cyl("White", G(350, u.call(12.2), z + 40), G(350, u.call(14.0), z + 40), 0.011, 12)
	_b.cyl("White", G(350, u.call(-1.6), z + 40), G(350, u.call(0), z + 40), 0.011, 12)
	for x: float in [700.0, 1130.0, 1500.0]:
		building._thing("Wire", G(x - 40, u.call(112), z - 12), G(x + 40, u.call(120), z + 8))
	building._thing("Wire", G(410, u.call(12), z - 12), G(520, u.call(22), z + 8))

## Both flats' wires meet on the landing and go down the stairs together, to the switch on 3F.
func _hall_wire() -> void:
	var z0: float = 3 * building.FH
	var z := z0 + WIRE_H
	var y := 149.2
	_cable([Vector3(350, -y, z + 40), Vector3(300.8, -y, z + 40), Vector3(300.8, y, z + 40), Vector3(396, y, z + 40),
		Vector3(396, y, z), Vector3(700, y, z - 155), Vector3(799.2, y, z - 155), Vector3(799.2, -y, z - 155), Vector3(700, -y, z - 155),
		Vector3(440, -y, z - 289)], Vector3.ZERO)
	_cable([Vector3(350, y, z + 38.6), Vector3(394, y, z + 38.6)], Vector3.ZERO)
	# the knife switch it ends in: a porcelain base on a board, two blades, its handle up
	var c := Vector3(430, -y, z - 302)
	_b.box("Wood", G(c.x - 11, -150, c.z - 15).min(G(c.x + 11, -148, c.z + 15)), G(c.x - 11, -150, c.z - 15).max(G(c.x + 11, -148, c.z + 15)), 0)
	_b.box("White", G(c.x - 6, -148, c.z - 11).min(G(c.x + 6, -145.6, c.z + 11)), G(c.x - 6, -148, c.z - 11).max(G(c.x + 6, -145.6, c.z + 11)), 0)
	for k: float in [-2.6, 2.6]:
		_b.box("Brass", G(c.x + k - 0.8, -145.6, c.z - 9).min(G(c.x + k + 0.8, -143.6, c.z + 7)), G(c.x + k - 0.8, -145.6, c.z - 9).max(G(c.x + k + 0.8, -143.6, c.z + 7)), 0)
	_b.cyl("Black", G(c.x - 4.6, -142.8, c.z + 8), G(c.x + 4.6, -142.8, c.z + 8), 0.011, 12)
	building._thing("Wire", G(c.x - 14, -150, c.z - 18), G(c.x + 14, -140, c.z + 20))

# ---------------- the red dress ----------------

func _dress() -> void:
	if building.sewing_at.is_empty():
		return
	var q: Dictionary = building.sewing_at[0]
	# on a nail in the wall between the sewing table and the bedroom door, facing the room
	var at: Vector3 = building.G(596, building.UY(q.s, 196), q.z0 + 176)
	_b.place(Transform3D(Basis(Vector3.UP, 0.0), at))       # its front toward the street (+Z)
	Small.red_dress(_b)
	_b.place(Transform3D.IDENTITY)
	building._thing("RedDress", building.G(576, building.UY(q.s, 170), q.z0 + 60), building.G(600, building.UY(q.s, 222), q.z0 + 182))

# ---------------- the excavator ----------------

func _beam(key: String, a: Vector3, c: Vector3, w: float, h0: float, h1: float) -> void:
	# a welded box arm from a to c, w wide, h0 deep at a and h1 at c
	var d := (c - a).normalized()
	var side := d.cross(Vector3.UP).normalized()
	var up := side.cross(d).normalized()
	var P := []
	for e: Array in [[a, h0], [c, h1]]:
		for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			P.append(e[0] + side * k.x * w * 0.5 + up * k.y * float(e[1]) * 0.5)
	var mid := (a + c) * 0.5
	for f: Array in [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [0, 1, 2, 3], [4, 5, 6, 7]]:
		var p0: Vector3 = P[f[0]]
		var p1: Vector3 = P[f[1]]
		var p2: Vector3 = P[f[2]]
		var p3: Vector3 = P[f[3]]
		var n := (p1 - p0).cross(p2 - p0).normalized()
		if n.dot((p0 + p2) * 0.5 - mid) < 0.0:
			n = -n
		_b.face(key, p0, p1, p2, p3, n, (p1 - p0).normalized(), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))

func _bx(key: String, lo: Vector3, hi: Vector3, layer: int = 0) -> void:
	_b.box(key, lo.min(hi), lo.max(hi), layer)

## 怪手: a small yellow one, parked across the lane with its arm folded and the bucket on the road.
## Its own space: metres, standing on y = 0, the arm toward +Z.
func _excavator() -> void:
	var at := Transform3D(Basis(Vector3.UP, 0.62), G(-330, -640, -15))
	_b.place(at)
	# tracks: rubber belts round a sprocket, an idler and rollers
	for sx: float in [-0.86, 0.86]:
		for k in 26:
			# the belt, link by link, round the two ends
			var t := float(k) / 26.0
			var L := 1.9
			var r := 0.33
			var per := 2.0 * L + TAU * r
			var d := t * per
			var p := Vector3.ZERO
			var ang := 0.0
			if d < L:
				p = Vector3(0, 2.0 * r, -L * 0.5 + d); ang = 0.0
			elif d < L + PI * r:
				ang = (d - L) / r
				p = Vector3(0, r + r * cos(ang), L * 0.5 + r * sin(ang))
			elif d < 2.0 * L + PI * r:
				p = Vector3(0, 0, L * 0.5 - (d - L - PI * r)); ang = PI
			else:
				ang = PI + (d - 2.0 * L - PI * r) / r
				p = Vector3(0, r + r * cos(ang), -L * 0.5 + r * sin(ang))
			_b.place(at * Transform3D(Basis(Vector3.RIGHT, ang), p + Vector3(sx, 0.02, 0)))
			_b.box("Rubber", Vector3(-0.2, -0.035, -0.118), Vector3(0.2, 0.01, 0.118), 0)
			_b.box("Rubber", Vector3(-0.2, 0.0, -0.03), Vector3(0.2, 0.03, 0.03), 0)
		_b.place(at)
		for z: float in [-0.95, 0.95]:
			_b.cyl("Iron", Vector3(sx - 0.15, 0.35, z), Vector3(sx + 0.15, 0.35, z), 0.27, 18)
			_b.cyl("PaintYellow", Vector3(sx - 0.17, 0.35, z), Vector3(sx + 0.17, 0.35, z), 0.13, 14)
		for z: float in [-0.5, -0.17, 0.17, 0.5]:
			_b.cyl("Iron", Vector3(sx - 0.14, 0.13, z), Vector3(sx + 0.14, 0.13, z), 0.095, 12)
		_bx("PaintYellow", Vector3(sx - 0.12, 0.22, -0.86), Vector3(sx + 0.12, 0.47, 0.86))
	_bx("Iron", Vector3(-0.72, 0.3, -0.45), Vector3(0.72, 0.5, 0.45))
	_b.cyl("Black", Vector3(0, 0.5, 0), Vector3(0, 0.72, 0), 0.48, 24)
	# the house on its turntable: engine cover, counterweight, cab
	_b.place(at * Transform3D(Basis(Vector3.UP, 0.34), Vector3.ZERO))
	var h: Transform3D = _b.xf
	Small._rb(_b, "PaintYellow", Vector3(-1.02, 0.72, -1.25), Vector3(1.02, 0.96, 0.95), 0.06)
	Small._rb(_b, "PaintYellow", Vector3(-1.0, 0.96, -1.2), Vector3(1.0, 1.52, -0.18), 0.12)
	Small._rb(_b, "Black", Vector3(-0.98, 0.76, -1.42), Vector3(0.98, 1.44, -1.2), 0.1)
	for k in 7:
		_bx("Black", Vector3(1.0005, 1.08 + k * 0.05, -1.0), Vector3(1.008, 1.11 + k * 0.05, -0.45))
	_b.cyl("Rubber", Vector3(0.62, 1.5, -0.85), Vector3(0.62, 1.86, -0.85), 0.045, 12)
	# the cab on the left: posts, roof, glass, a seat and two levers. No one on the seat.
	var c0 := Vector3(-1.0, 0.96, -0.16)
	var c1 := Vector3(-0.12, 2.42, 0.92)
	for x: float in [c0.x, c1.x - 0.06]:
		for z: float in [c0.z, c1.z - 0.06]:
			_bx("Black", Vector3(x, c0.y, z), Vector3(x + 0.06, c1.y, z + 0.06))
	Small._rb(_b, "PaintYellow", Vector3(c0.x - 0.03, c1.y, c0.z - 0.03), Vector3(c1.x + 0.03, c1.y + 0.1, c1.z + 0.05), 0.05)
	_bx("PaintYellow", Vector3(c0.x + 0.005, c0.y, c1.z - 0.055), Vector3(c1.x - 0.005, c0.y + 0.4, c1.z - 0.005))
	_bx("PaintYellow", Vector3(c0.x + 0.005, c0.y, c0.z + 0.06), Vector3(c0.x + 0.05, c0.y + 0.5, c1.z - 0.06))
	_b.quad("Glass", Vector3((c0.x + c1.x) * 0.5, 1.86, c1.z - 0.03), 0.76, 1.0, Vector3.BACK)
	_b.quad("Glass", Vector3(c0.x + 0.03, 1.94, 0.38), 0.94, 0.9, Vector3.LEFT)
	_b.quad("Glass", Vector3(c1.x - 0.03, 1.7, 0.38), 0.94, 1.4, Vector3.RIGHT)
	Small._rb(_b, "Black", Vector3(-0.8, 1.02, 0.0), Vector3(-0.34, 1.34, 0.42), 0.05)
	Small._rb(_b, "Black", Vector3(-0.8, 1.34, 0.0), Vector3(-0.34, 1.94, 0.12), 0.05)
	for x: float in [-0.86, -0.28]:
		_b.cyl("Steel", Vector3(x, 1.0, 0.48), Vector3(x, 1.5, 0.54), 0.012, 8)
		_b.sphere("Black", Vector3(x, 1.52, 0.542), 0.03)
	# boom, stick and bucket, with the rams that move them
	var p0 := Vector3(0.18, 1.02, 0.86)
	var p1 := Vector3(0.18, 2.95, 2.0)
	var p2 := Vector3(0.18, 2.72, 3.25)
	var p3 := Vector3(0.18, 0.98, 2.62)
	_beam("PaintYellow", p0, p1, 0.26, 0.3, 0.44)
	_beam("PaintYellow", p1 - (p2 - p1).normalized() * 0.1, p2, 0.255, 0.42, 0.26)
	_beam("PaintYellow", p2 + (p2 - p3).normalized() * 0.42, p3, 0.2, 0.26, 0.2)
	for q: Array in [[p0 + Vector3(0, 0.02, 0.24), p0.lerp(p1, 0.62) + Vector3(0, -0.1, 0.24)], [p1 + Vector3(0, 0.36, -0.12), p2 + Vector3(0, 0.44, 0.02)], [p2 + Vector3(0, 0.1, 0.22), p3 + Vector3(0, 0.36, 0.2)]]:
		var a: Vector3 = q[0]
		var e: Vector3 = q[1]
		for sx: float in [-0.19, 0.19] if q[0].y < 1.5 else [0.0]:
			var o := Vector3(sx, 0, 0)
			_b.cyl("Black", a + o, a.lerp(e, 0.58) + o, 0.052, 14)
			_b.cyl("Chrome", a.lerp(e, 0.56) + o, e + o, 0.03, 12)
	for p: Vector3 in [p0, p1, p2, p3]:
		_b.cyl("Iron", p - Vector3(0.18, 0, 0), p + Vector3(0.18, 0, 0), 0.06, 14)
	# the bucket: a curled plate between two cheeks, five teeth
	var prof := []
	for k in 9:
		var an := lerpf(-0.35, 3.5, k / 8.0)
		prof.append(p3 + Vector3(0, -0.36, -0.16) + Vector3(0, cos(an) * 0.36, sin(an) * -0.36))
	for k in 8:
		var a: Vector3 = prof[k]
		var e: Vector3 = prof[k + 1]
		var m := p3 + Vector3(0, -0.36, -0.16)
		var n := ((a + e) * 0.5 - m).normalized()
		for sgn: float in [1.0, -1.0]:
			var o := n * 0.012 * sgn
			_b.face("Iron", a + o - Vector3(0.36, 0, 0), a + o + Vector3(0.36, 0, 0), e + o + Vector3(0.36, 0, 0), e + o - Vector3(0.36, 0, 0), n * sgn, Vector3.RIGHT, Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.3), Vector2(0, 0.3))
		for sx: float in [-0.36, 0.36]:
			for sgn: float in [1.0, -1.0]:
				var o := Vector3(sx + 0.008 * sgn, 0, 0)
				_b.tri("Iron", m + o, a + o, e + o, Vector3(sgn, 0, 0), Vector3.BACK, Vector2(0.5, 0.5), Vector2(0, 0), Vector2(1, 0))
	var lip: Vector3 = prof[8]
	for k in 5:
		_beam("Steel", lip + Vector3(-0.3 + k * 0.15, 0.03, 0), lip + Vector3(-0.3 + k * 0.15, -0.02, 0.17), 0.06, 0.05, 0.015)
	# its lamps, off: on the boom and on the cab
	var lm := BoxMesh.new()
	lm.size = Vector3(0.15, 0.09, 0.012)
	digger_lamps = StandardMaterial3D.new()
	digger_lamps.albedo_color = Color(0.7, 0.68, 0.6)
	digger_lamps.roughness = 0.2
	digger_lamps.emission_enabled = true
	digger_lamps.emission = Color(1.0, 0.85, 0.6)
	digger_lamps.emission_energy_multiplier = 0.0
	for p: Vector3 in [Vector3(-0.8, 2.36, 0.985), Vector3(-0.32, 2.36, 0.985)]:
		_bx("Black", p - Vector3(0.09, 0.06, 0.05), p + Vector3(0.09, 0.06, 0.0))
		var mi := MeshInstance3D.new()
		mi.mesh = lm
		mi.material_override = digger_lamps
		mi.transform = h * Transform3D(Basis.IDENTITY, p + Vector3(0, 0, 0.006))
		add_child(mi)
	_b.place(Transform3D.IDENTITY)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.transform = at
	for q: Array in [[Vector3(0, 0.9, -0.15), Vector3(2.2, 1.9, 2.8)], [Vector3(-0.6, 1.0, 2.2), Vector3(1.6, 2.0, 1.6)]]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = q[1]
		cs.shape = bs
		cs.position = q[0]
		body.add_child(cs)
	add_child(body)
	var o := at.origin
	building.things.add("Excavator", AABB(o - Vector3(1.5, 0, 1.6), Vector3(3.0, 2.5, 3.2)))
	# and its bucket on the road
	building.things.add("Excavator", AABB(at * Vector3(0.18, 0.55, 2.75) - Vector3(0.55, 0.55, 0.55), Vector3(1.1, 1.1, 1.1)))
	# 拒馬 and cones round it
	for q: Array in [[-250.0, -350.0, 0.3], [-430.0, -330.0, -0.2]]:
		_b.place(Transform3D(Basis(Vector3.UP, q[2]), G(q[0], q[1], -15)))
		for sx: float in [-0.62, 0.62]:
			for sz: float in [-0.22, 0.22]:
				_beam("PaintWhite", Vector3(sx, 0.0, sz), Vector3(sx, 0.98, 0.0), 0.04, 0.04, 0.04)
		for k in 8:
			for z: float in [0.78, 0.5]:
				_bx("PaintRed" if k % 2 == 0 else "PaintWhite", Vector3(-0.8 + k * 0.2, z - 0.07, -0.012 - (0.98 - z) * 0.225), Vector3(-0.6 + k * 0.2, z + 0.07, 0.012 + (0.98 - z) * 0.225))
	for q: Array in [[-190.0, -520.0], [-200.0, -760.0], [-520.0, -480.0]]:
		_b.place(Transform3D(Basis(Vector3.UP, q[0]), G(q[0], q[1], -15)))
		_bx("Rubber", Vector3(-0.17, 0, -0.17), Vector3(0.17, 0.025, 0.17))
		_b.lathe("PlasticRed", Vector3(0, 0.025, 0), Vector3.UP, [[0.125, 0.0], [0.092, 0.21]], 20)
		_b.lathe("PaintWhite", Vector3(0, 0.235, 0), Vector3.UP, [[0.093, 0.0], [0.069, 0.15]], 20)
		_b.lathe("PlasticRed", Vector3(0, 0.385, 0), Vector3.UP, [[0.068, 0.0], [0.03, 0.27], [0.024, 0.28], [0.0, 0.28]], 20)
	_b.place(Transform3D.IDENTITY)

# ---------------- light in the walls ----------------

func _light_in_the_walls() -> void:
	var gm: StandardMaterial3D = building.lib.unique_glow("GlowRedDim")
	gm.emission_energy_multiplier *= 0.55
	for a: Dictionary in building.anomalies:
		if a.final:
			continue
		for body in a.bodies:
			for cs in body.find_children("*", "CollisionShape3D", true, false):
				# each slab of it: twelve triangles
				var tri: PackedVector3Array = (cs.shape as ConcavePolygonShape3D).get_faces()
				for k in tri.size() / 36:
					var bb := AABB(tri[k * 36], Vector3.ZERO)
					for q in 36:
						bb = bb.expand(tri[k * 36 + q])
					_foot_light(a.node, gm, bb)

func _foot_light(node: Node3D, gm: Material, bb: AABB) -> void:
	var box := bb.size
	var c := bb.get_center()
	var thin_x := box.x < box.z
	# on the side the corridor or the door is
	var n := Vector3(-signf(c.x), 0, 0) if thin_x else Vector3(0, 0, 1)
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2((box.z if thin_x else box.x) - 0.12, 0.008)
	mi.mesh = qm
	mi.material_override = gm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	mi.global_transform = Transform3D(Basis.looking_at(-n, Vector3.UP), Vector3(c.x, bb.position.y + 0.007, c.z) + n * ((box.x if thin_x else box.z) * 0.5 + 0.002))

# ---------------- what happens ----------------

func _heard(ev: String) -> void:
	match ev:
		"clear_1":
			# 「頂樓好像有人在敲東西」
			for k in 2:
				get_tree().create_timer(3.4 + k * 4.2).timeout.connect(func() -> void:
					building.play_at("Knock", G(900, -300, building.floors * building.FH + 20), 7.0, 0.82))
		"clear_4":
			get_tree().create_timer(5.0).timeout.connect(func() -> void:
				_shack_dark(false)
				digger_lamps.emission_energy_multiplier = 2.4
				building.play_at("Click", building.shack_light.global_position, 2.0, 0.6))

func _shack_dark(dark: bool) -> void:
	if _shack.is_empty():
		return
	_shack.base = 0.0 if dark else _shack_base
	_shack.glow_base = 0.02 if dark else _shack_glow
	_shack.last = -1.0

## 互動 on a bare wall: your knuckles on it. The false ones are hollow.
func knock(hit: Dictionary) -> String:
	if hit.is_empty() or hit.collider == null or absf((hit.normal as Vector3).y) > 0.3:
		return ""
	var idx: int = building.anomaly_of(hit.collider)
	if idx >= 0:
		building.play_at("HollowKnock", hit.position, 0.0, randf_range(0.95, 1.04))
		if not _knocked_empty:
			_knocked_empty = true
			building.did.emit("knock")
		if building.cleared_count >= 1 and randf() < 0.5:
			get_tree().create_timer(1.7).timeout.connect(func() -> void:
				building.play_at("HollowKnock", hit.position - hit.normal * 1.2, -5.0, 0.86))
			return "叩、叩。是空的。\n……裡面也敲了兩下。"
		return "叩、叩。敲起來是空的，後面還有地方。"
	building.play_at("Knock", hit.position, -16.0, 1.7)
	return "叩、叩。實心的。"

## Paint on a wall that is lawful: it hurts.
func hurt(at: Vector3, normal: Vector3) -> void:
	get_tree().create_timer(0.9).timeout.connect(func() -> void:
		building.play_at("Whisper", at, 2.0, 0.55)
		building.play_at("Creak", at, -6.0, 0.5))
	if absf(normal.y) > 0.5 or _hurts.size() >= 5:
		return
	var d := Decal.new()
	d.texture_albedo = building.lib.decal_tex("T_Grime_D.png")
	d.modulate = Color(0.42, 0.02, 0.015, 0.0)
	d.albedo_mix = 1.0
	d.cull_mask = 1
	d.size = Vector3(0.5, 0.2, 0.9)
	var down := Vector3.DOWN
	d.transform = Transform3D(Basis(normal.cross(down).normalized(), normal, down), at + Vector3.DOWN * 0.42)
	d.distance_fade_enabled = true
	d.distance_fade_begin = 9.0
	d.distance_fade_length = 3.0
	add_child(d)
	_hurts.append([d, 0.0])

func _process(dt: float) -> void:
	for h: Array in _hurts:
		if h[1] < 9.0:
			h[1] += dt
			var k := smoothstep(1.0, 9.0, h[1])
			h[0].modulate.a = 0.9 * k
			h[0].size.z = 0.4 + 0.6 * k
	var p = building.player
	if p == null or building.finished or p.frozen:
		return
	if building.eggs and building.eggs.ending != "":
		return
	var f: int = p.current_floor()
	var at: Vector3 = p.global_position
	# in, out, and a long nothing: slower than anyone awake
	if f == 1 and _asleep != null and at.distance_to(_asleep.global_position) < 7.0:
		_breath = fmod(_breath + dt, 6.4)
		var k := smoothstep(0.0, 2.2, _breath) * (1.0 - smoothstep(2.5, 5.2, _breath))
		_asleep.basis = _asleep_b * Basis.from_scale(Vector3(1.0, 1.0 + 0.10 * k, 1.0))
	# someone sewing, two rooms away; nobody when you look
	if f == 2 and not building.sewing_at.is_empty():
		_sew_t -= dt
		if _sew_t <= 0.0:
			var m: Vector3 = building.sewing_at[0].at
			if at.distance_to(m) > 4.5:
				building.play_at("Sewing", m, -2.0, randf_range(0.96, 1.03))
				_sew_t = randf_range(38.0, 80.0)
			else:
				_sew_t = 6.0
	if f >= building.floors:
		_tin_t -= dt
		if _tin_t <= 0.0:
			_tin_t = randf_range(13.0, 30.0)
			building.play_at("TinRattle", G(randf_range(700, 1650), building.UY(1 if randf() < 0.6 else -1, 225), building.floors * building.FH + 240), -3.0, randf_range(0.88, 1.1))
	# running on the stairs: stop, and the last steps are not yours
	var hv := Vector2(p.velocity.x, p.velocity.z).length()
	if hv > 3.0 and absf(p.get_real_velocity().y) > 0.6:
		_run_t = minf(_run_t + dt, 5.0)
		_after = -1.0
		_after_at = at
	elif _run_t > 1.6 and hv < 0.6:
		_run_t = 0.0
		_after = 0.42
		_after_n = 4
	else:
		_run_t = maxf(0.0, _run_t - dt * 0.5)
	if _after >= 0.0 and _after_n > 0:
		_after -= dt
		if _after <= 0.0:
			_after_n -= 1
			_after = 0.31 + 0.05 * (4 - _after_n)
			var behind: Vector3 = p.global_transform.basis.z * (0.9 + 0.75 * _after_n)
			building.play_at(building.step_key(at), at + behind + Vector3.DOWN * 0.2 * _after_n, -4.0, 0.84)
