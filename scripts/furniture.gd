extends RefCounted
## Furniture no free model gets right, built here and handed to building.gd as if it were one of
## the fetched models (MatLib.hd_scene), so it is fitted, collided and made interactive the same way.
##
## 衣櫥: the two-door wardrobe of a 1970s Taiwanese flat. Front at +Z, 1 m wide, 2 m tall, 0.58 m
## deep, standing on y = 0.
##   style 0: dark teak, a full-length mirror on the right door, two drawers in the base
##   style 1: red lacquered, panelled doors under a top cupboard (天花櫃), brass knobs

const Small := preload("res://scripts/small_things.gd")

static func _mb(lib) -> MeshBuilder:
	var b := MeshBuilder.new(lib)
	b.whole = true      # one mesh a material: a piece of furniture is not split at its own middle
	return b

static func wardrobe(lib, style: int) -> PackedScene:
	var root := Node3D.new()
	root.name = "Wardrobe%d" % style
	var b := _mb(lib)
	var wood := "WoodDark" if style == 0 else "RedWood"
	var trim := "Wood" if style == 0 else "WoodDark"
	var W := 0.5
	var Z0 := -0.29
	var ZF := 0.27      # the carcass front; doors stand proud of it
	# four short turned feet, a plinth, the carcass, a moulded cornice and a top cap
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var c := Vector3(sx * (W - 0.06), 0.0, (ZF + Z0) * 0.5 + sz * 0.2)
			b.cyl(trim, c, c + Vector3(0, 0.08, 0), 0.026, 10)
	b.box(wood, Vector3(-W, 0.08, Z0), Vector3(W, 0.16, ZF + 0.01))
	# the carcass: solid round the base drawers (and the top cupboard), hollow behind the doors
	var door_lo := 0.42
	var door_hi := 1.82
	if style == 1:
		door_hi = 1.48
	var IN := "WoodDark" if style == 0 else "Wood"     # the unpainted inside
	b.box(wood, Vector3(-W + 0.01, 0.16, Z0), Vector3(W - 0.01, door_lo, ZF))
	b.box(wood, Vector3(-W + 0.01, door_hi, Z0), Vector3(W - 0.01, 1.86, ZF))
	b.box(wood, Vector3(-W + 0.01, door_lo, Z0), Vector3(-W + 0.03, door_hi, ZF))
	b.box(wood, Vector3(W - 0.03, door_lo, Z0), Vector3(W - 0.01, door_hi, ZF))
	b.box(IN, Vector3(-W + 0.03, door_lo, Z0), Vector3(W - 0.03, door_hi, Z0 + 0.012))
	# a partition: hanging space on the left, shelves on the right
	b.box(IN, Vector3(0.02, door_lo, Z0 + 0.012), Vector3(0.036, door_hi, ZF - 0.01))
	var rail_y := door_hi - 0.07
	b.cyl("Chrome", Vector3(-W + 0.03, rail_y, (Z0 + ZF) * 0.5), Vector3(0.02, rail_y, (Z0 + ZF) * 0.5), 0.009, 8)
	var shelves: Array = [0.78, 1.14] if style == 1 else [0.8, 1.18, 1.52]
	for sy: float in shelves:
		b.box(IN, Vector3(0.036, sy - 0.018, Z0 + 0.012), Vector3(W - 0.03, sy, ZF - 0.01))
	# what is kept inside goes in a node of its own, drawn only while the doors stand open
	var cb := _mb(lib)
	_contents(cb, W, Z0, ZF, door_lo, rail_y, shelves, style)
	b.box(trim, Vector3(-W - 0.02, 1.86, Z0 - 0.01), Vector3(W + 0.02, 1.9, ZF + 0.035))
	b.box(wood, Vector3(-W - 0.005, 1.9, Z0), Vector3(W + 0.005, 1.95, ZF + 0.02))
	b.box(trim, Vector3(-W - 0.01, 0.16, ZF), Vector3(W + 0.01, 0.175, ZF + 0.025))
	var shadow := "Black"
	# the base drawers
	for sx: float in [-1.0, 1.0]:
		var x0 := 0.006 if sx > 0 else -W + 0.02
		var x1 := W - 0.02 if sx > 0 else -0.006
		b.box(wood, Vector3(x0, 0.19, ZF), Vector3(x1, 0.39, ZF + 0.02))
		# a sunk brass pull in the middle of each
		var cx := (x0 + x1) * 0.5
		b.box("Brass", Vector3(cx - 0.05, 0.28, ZF + 0.02), Vector3(cx + 0.05, 0.3, ZF + 0.032))
		b.box("Brass", Vector3(cx - 0.05, 0.28, ZF + 0.02), Vector3(cx - 0.04, 0.3, ZF + 0.04))
		b.box("Brass", Vector3(cx + 0.04, 0.28, ZF + 0.02), Vector3(cx + 0.05, 0.3, ZF + 0.04))
	b.box(shadow, Vector3(-0.006, 0.19, ZF - 0.002), Vector3(0.006, 0.39, ZF + 0.004))
	b.box(shadow, Vector3(-W + 0.02, 0.39, ZF - 0.002), Vector3(W - 0.02, door_lo, ZF + 0.004))
	# the doors, each with a frame of mouldings round a sunk panel (or the mirror), each hung on
	# its own hinge (DoorL / DoorR) so that 打開衣櫃 really swings them open (things.gd)
	var mirror_rect := Rect2()
	var doors := {}
	var outer := b
	for sx: float in [-1.0, 1.0]:
		var x0 := 0.004 if sx > 0 else -W + 0.02
		var x1 := W - 0.02 if sx > 0 else -0.004
		b = _mb(lib)
		doors[sx] = b
		b.box(wood, Vector3(x0, door_lo, ZF), Vector3(x1, door_hi, ZF + 0.022))
		# the inside face
		b.box(IN, Vector3(x0 + 0.01, door_lo + 0.01, ZF - 0.004), Vector3(x1 - 0.01, door_hi - 0.01, ZF))
		var m := 0.055
		if style == 0 and sx > 0:
			mirror_rect = Rect2(x0 + m, door_lo + m + 0.04, (x1 - x0) - 2 * m, (door_hi - door_lo) - 2 * m - 0.08)
		for e: Array in [[x0 + m, x0 + m + 0.016, door_lo + m, door_hi - m], [x1 - m - 0.016, x1 - m, door_lo + m, door_hi - m],
				[x0 + m, x1 - m, door_lo + m, door_lo + m + 0.016], [x0 + m, x1 - m, door_hi - m - 0.016, door_hi - m]]:
			b.box(trim, Vector3(e[0], e[2], ZF + 0.022), Vector3(e[1], e[3], ZF + 0.03))
		if style == 1:
			# a second, smaller panel above the middle rail
			var mid := door_lo + (door_hi - door_lo) * 0.62
			b.box(trim, Vector3(x0 + m, mid, ZF + 0.022), Vector3(x1 - m, mid + 0.016, ZF + 0.03))
		# the handles by the meeting stiles
		var hx := 0.03 * sx
		if style == 0:
			b.cyl("Brass", Vector3(hx, 1.0, ZF + 0.04), Vector3(hx, 1.16, ZF + 0.04), 0.006, 8)
			b.box("Brass", Vector3(hx - 0.006, 0.995, ZF + 0.022), Vector3(hx + 0.006, 1.005, ZF + 0.04))
			b.box("Brass", Vector3(hx - 0.006, 1.155, ZF + 0.022), Vector3(hx + 0.006, 1.165, ZF + 0.04))
		else:
			b.sphere("Brass", Vector3(hx, 0.98, ZF + 0.038), 0.014)
		if sx < 0:
			# the keyhole plate on the left door
			b.box("Brass", Vector3(-0.07, 1.04, ZF + 0.022), Vector3(-0.05, 1.09, ZF + 0.026))
			b.box(shadow, Vector3(-0.0625, 1.055, ZF + 0.026), Vector3(-0.0575, 1.075, ZF + 0.028))
	b = outer
	if style == 1:
		# the top cupboard: two short doors, a rail between it and the wardrobe
		b.box(trim, Vector3(-W + 0.01, door_hi, ZF), Vector3(W - 0.01, door_hi + 0.04, ZF + 0.03))
		b.box(shadow, Vector3(-W + 0.02, door_hi + 0.04, ZF - 0.002), Vector3(W - 0.02, door_hi + 0.045, ZF + 0.004))
		for sx: float in [-1.0, 1.0]:
			var x0 := 0.004 if sx > 0 else -W + 0.02
			var x1 := W - 0.02 if sx > 0 else -0.004
			b.box(wood, Vector3(x0, door_hi + 0.045, ZF), Vector3(x1, 1.84, ZF + 0.022))
			b.box(trim, Vector3(x0 + 0.05, door_hi + 0.09, ZF + 0.022), Vector3(x1 - 0.05, 1.8, ZF + 0.026))
			b.sphere("Brass", Vector3(0.03 * sx, door_hi + 0.2, ZF + 0.034), 0.011)
		b.box(shadow, Vector3(-0.004, door_hi + 0.045, ZF - 0.002), Vector3(0.004, 1.84, ZF + 0.004))
	for body in b.finalize(root, false, true):
		(body as Node).free()    # building.gd gives every prop its own collision box
	var inside := Node3D.new()
	inside.name = "Clothes"
	inside.visible = false
	root.add_child(inside)
	for body in cb.finalize(inside, false, true):
		(body as Node).free()
	_hang_clothes(inside, W, Z0, ZF, rail_y, style)
	var hinge := {}
	for sx: float in [-1.0, 1.0]:
		var pv := Node3D.new()
		pv.name = "DoorR" if sx > 0 else "DoorL"
		hinge[sx] = Vector3(sx * (W - 0.02), 0.0, ZF + 0.011)
		pv.position = hinge[sx]
		root.add_child(pv)
		for body in (doors[sx] as MeshBuilder).finalize(pv, false, true):
			(body as Node).free()
		for c in pv.get_children():
			(c as Node3D).position = -hinge[sx]
		# a 符 pasted inside each door, where only someone who opens it sees it
		_talisman(pv, Vector3(sx * W * 0.5, door_lo + (door_hi - door_lo) * 0.6, ZF - 0.0045) - hinge[sx], Vector3(0, 0, -1), 0 if sx < 0 else 1, 0.075)
	if mirror_rect.size.x > 0.0:
		# the old mirror on the door: silvering gone dark at the edges
		var q := MeshInstance3D.new()
		q.name = "DoorMirror"
		var qm := QuadMesh.new()
		qm.size = mirror_rect.size
		q.mesh = qm
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(0.55, 0.58, 0.6)
		mm.metallic = 1.0
		mm.roughness = 0.12
		mm.metallic_specular = 0.8
		q.material_override = mm
		q.position = Vector3(mirror_rect.get_center().x, mirror_rect.get_center().y, ZF + 0.0235) - hinge[1.0]
		root.get_node("DoorR").add_child(q)
	_own(root, root)
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	return ps

static func _own(n: Node, root: Node) -> void:
	for c in n.get_children():
		c.owner = root
		_own(c, root)

## What is kept inside: clothes on hangers on the left, folded clothes on the shelves, a box of
## mothballs, and a 平安符 pouch hanging off the end of the rail.
static func _contents(b: MeshBuilder, W: float, Z0: float, ZF: float, lo: float, rail_y: float, shelves: Array, style: int) -> void:
	var zc := (Z0 + ZF) * 0.5
	var cloth := ["ClothBlue", "ClothWhite", "ClothCream", "ClothRose", "ClothOlive", "ClothTowel", "ClothGrey", "ClothGreen", "ClothDenim"]
	# (the clothes on the rail are real cloth, hung in _hang_clothes)
	# folded clothes on the shelves, a mothball tin and a shoe box at the bottom
	var floor_y := lo
	var tops: Array = [floor_y]
	tops.append_array(shelves)
	for i in tops.size():
		var y0: float = tops[i]
		if i == 0:
			# a shoe box with its lid on, a towel folded on top; a pair of cloth shoes beside it
			var sbz := ZF - 0.2
			b.box("Cardboard", Vector3(0.06, y0, sbz - 0.15), Vector3(0.26, y0 + 0.1, sbz + 0.15))
			b.box("PaintRed", Vector3(0.056, y0 + 0.075, sbz - 0.154), Vector3(0.264, y0 + 0.108, sbz + 0.154))
			b.quad("Paper", Vector3(0.16, y0 + 0.04, sbz + 0.1505), 0.09, 0.045, Vector3.BACK)
			b.folded("ClothTowel", Vector3(0.16, y0 + 0.108, sbz), Vector3(0.09, 0, 0), Vector3(0, 0, 0.125), 0.05, 8)
			for q in 2:
				Small.slipper(b, Vector3(0.325 + q * 0.09, y0, ZF - 0.17), -1.0 if q == 0 else 1.0, "Black", "Linen", "CurtainRed")
			continue
		# folded clothes in a pile, each its own cloth and thickness, none quite square to the next
		var n := 4 + (i + style) % 3
		var y := y0 + 0.001
		for j in n:
			var key: String = cloth[(i * 4 + j * 2 + style * 3) % cloth.size()]
			var fh := 0.032 + 0.007 * ((j * 5 + i) % 3)
			if y + fh > (float(tops[i + 1]) if i + 1 < tops.size() else rail_y) - 0.05:
				break
			var dx := 0.007 * (((j * 7 + i) % 3) - 1)
			var tw := 0.03 * (((j * 5 + i) % 3) - 1)
			b.folded(key, Vector3(0.215 + dx, y, zc + 0.03), Vector3(0.135 - absf(dx), 0, 0).rotated(Vector3.UP, tw), Vector3(0, 0, 0.17).rotated(Vector3.UP, tw), fh, i * 9 + j + style, j == n - 1 and i != 2)
			y += fh * 0.97
		if i == 1:
			Small.jar(b, Vector3(0.415, y0, zc + 0.12), 0.032, 0.09, "PaintWhite", "PlasticYellow")      # mothballs
	# the 平安符: a small red pouch on a red string off the end of the rail
	var px := -0.01
	b.cyl("PaintRed", Vector3(px, rail_y, zc + 0.05), Vector3(px, rail_y - 0.12, zc + 0.05), 0.0015, 4)
	b.box("CurtainRed", Vector3(px - 0.022, rail_y - 0.18, zc + 0.045), Vector3(px + 0.022, rail_y - 0.12, zc + 0.055))
	b.box("PaintYellow", Vector3(px - 0.014, rail_y - 0.165, zc + 0.0555), Vector3(px + 0.014, rail_y - 0.13, zc + 0.0565))

## Clothes on the rail: real garments (cloth-simulated, tools/make_clothes.py) on wire hangers,
## a T-shirt, trousers over the hanger's bar, a shirt, pressed close together the way a wardrobe
## is, facing the doors. Each wardrobe hangs its own mix in its own colours.
const CLOTH_TEX := {"jersey": ["cotton_jersey", 0.264], "denim": ["denim_fabric_03", 0.271], "slacks": ["poly_wool_herringbone", 0.27]}
static var _cloth_mats := {}

static func _cloth_mat(fabric: String, tint: Color) -> StandardMaterial3D:
	var key := "%s %s" % [fabric, tint.to_html()]
	if _cloth_mats.has(key):
		return _cloth_mats[key]
	var f: Array = CLOTH_TEX[fabric]
	var m := StandardMaterial3D.new()
	var base := "res://assets/clothes/tex/%s_" % f[0]
	m.albedo_texture = load(base + "diff.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(base + "nor.jpg")
	m.roughness_texture = load(base + "rough.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.uv1_scale = Vector3.ONE / float(f[1])
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cloth_mats[key] = m
	return m

static func _hang_clothes(parent: Node3D, W: float, Z0: float, ZF: float, rail_y: float, style: int) -> void:
	var zc := (Z0 + ZF) * 0.5
	var depth := ZF - Z0 - 0.04
	var tints := [Color(1, 1, 1), Color(0.62, 0.74, 0.95), Color(0.95, 0.88, 0.75), Color(0.55, 0.6, 0.48),
		Color(0.85, 0.55, 0.55), Color(0.4, 0.42, 0.5), Color(0.75, 0.15, 0.12)]
	var order := [["shirt_hanger_0", "jersey"], ["trousers_bar_0", "slacks"], ["shirt_hanger_1", "jersey"],
		["trousers_bar_1", "denim"], ["shirt_hanger_0", "slacks"], ["shirt_hanger_1", "jersey"]]
	var wire := StandardMaterial3D.new()
	wire.albedo_color = Color(0.62, 0.63, 0.65)
	wire.metallic = 0.8
	wire.roughness = 0.35
	var x := -W + 0.075
	var k := style * 3
	while x < -0.035:
		var o: Array = order[k % order.size()]
		var file: String = o[0]
		var trousers := file.begins_with("trousers")
		var path := "res://assets/clothes/%s.glb" % file
		var apex := Vector3(x, rail_y - 0.03, zc)
		# the wire hanger: a hook over the rail, the two shoulders, the bar under them
		_wire(parent, wire, apex + Vector3(0, 0.042, 0), apex)
		var sh := 0.19 * minf(1.0, depth / 0.44)
		for sz: float in [-1.0, 1.0]:
			_wire(parent, wire, apex, apex + Vector3(0, -0.075, sz * sh))
		_wire(parent, wire, apex + Vector3(0, -0.075, -sh), apex + Vector3(0, -0.075, sh))
		if ResourceLoader.exists(path):
			var g := (load(path) as PackedScene).instantiate() as Node3D
			# the garment's width (its X) across the wardrobe's depth, a little narrower to fit;
			# pressed against its neighbours: thinner front to back
			var fit := minf(0.95, depth / (0.5 if not trousers else 0.42))
			g.transform = Transform3D(Basis(Vector3(0, 0, 1) * fit, Vector3.UP * fit, Vector3(-1, 0, 0) * 0.55),
				apex + (Vector3(0, -0.075, 0) if trousers else Vector3.ZERO))
			var tint: Color = tints[(k * 3 + style) % tints.size()]
			if style == 1 and k % order.size() == 0:
				tint = Color(0.78, 0.1, 0.08)      # her red wedding dress at the front
			for mi in g.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_override = _cloth_mat(str(o[1]), tint)
			parent.add_child(g)
		x += 0.085
		k += 1

static func _wire(parent: Node3D, m: Material, a: Vector3, b: Vector3) -> void:
	var c := CylinderMesh.new()
	c.top_radius = 0.0022
	c.bottom_radius = 0.0022
	c.height = a.distance_to(b)
	c.radial_segments = 5
	c.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var y := (b - a).normalized()
	var xx := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	mi.transform = Transform3D(Basis(xx, y, xx.cross(y)), (a + b) * 0.5)
	parent.add_child(mi)

## A 符: yellow paper with red brush strokes, pasted flat. kind picks which of two.
static func _talisman(parent: Node3D, at: Vector3, n: Vector3, kind: int, w: float) -> void:
	var q := MeshInstance3D.new()
	q.name = "Fu%d" % kind
	var qm := QuadMesh.new()
	qm.size = Vector2(w, w * 2.9)
	q.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_texture = _fu_tex(kind)
	m.roughness = 0.9
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	q.material_override = m
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = at
	if n.z < 0.0:
		q.rotation.y = PI
	q.rotation.z = 0.04 if kind == 0 else -0.06
	parent.add_child(q)

static var _fu_cache := {}

## The 符 drawn the way they are brushed: three hooks at the head (三清), a seal box, a long
## winding stroke down the middle with loops, a stroke each side, the foot closed off, a stamp.
static func _fu_tex(kind: int) -> ImageTexture:
	if _fu_cache.has(kind):
		return _fu_cache[kind]
	var w := 96
	var h := 280
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + kind * 13
	for y in h:
		for x in w:
			var v := rng.randf_range(-0.03, 0.03)
			img.set_pixel(x, y, Color(0.86 + v, 0.7 + v, 0.22 + v))
	var ink := Color(0.62, 0.06, 0.04)
	var dot := func(cx: float, cy: float, r: float) -> void:
		for yy in range(int(cy - r), int(cy + r) + 1):
			for xx in range(int(cx - r), int(cx + r) + 1):
				if xx >= 0 and xx < w and yy >= 0 and yy < h and Vector2(xx - cx, yy - cy).length() <= r:
					img.set_pixel(xx, yy, ink)
	var line := func(a: Vector2, c: Vector2, r0: float, r1: float) -> void:
		var steps := int(a.distance_to(c)) + 1
		for i in steps + 1:
			var t := float(i) / steps
			var p := a.lerp(c, t)
			dot.call(p.x, p.y, lerpf(r0, r1, t))
	# the head: three hooks
	for i in 3:
		var cx := 26.0 + i * 22.0
		line.call(Vector2(cx - 5, 14), Vector2(cx + 4, 26), 2.6, 1.6)
		line.call(Vector2(cx + 4, 26), Vector2(cx - 2, 32), 1.6, 1.0)
	# the seal box under it, with a stroke through
	line.call(Vector2(20, 42), Vector2(76, 42), 2.4, 2.0)
	line.call(Vector2(20, 42), Vector2(22, 66), 2.2, 1.8)
	line.call(Vector2(76, 42), Vector2(74, 66), 2.2, 1.8)
	line.call(Vector2(22, 66), Vector2(74, 66), 2.0, 2.4)
	line.call(Vector2(30, 54), Vector2(66, 54), 1.6, 1.6)
	# the long winding stroke down the middle, looping
	var p := Vector2(48, 72)
	var yy := 72.0
	while yy < 228.0:
		var nx := 48.0 + sin(yy * (0.09 if kind == 0 else 0.07)) * 15.0
		var q := Vector2(nx, yy + 6.0)
		line.call(p, q, 2.8, 2.6)
		p = q
		yy += 6.0
	# a stroke each side, as in the character beside the main one
	line.call(Vector2(18, 96), Vector2(26, 150), 2.2, 1.2)
	line.call(Vector2(78, 100), Vector2(70, 160), 2.2, 1.2)
	line.call(Vector2(16, 120), Vector2(32, 116), 1.8, 1.8)
	line.call(Vector2(64, 130), Vector2(82, 126), 1.8, 1.8)
	# the foot: closed off with a hooked stroke
	line.call(Vector2(24, 232), Vector2(72, 236), 2.6, 2.0)
	line.call(Vector2(72, 236), Vector2(60, 252), 2.0, 1.2)
	# the red stamp, square, over the middle
	for y in range(156, 182):
		for x in range(34, 62):
			if (x < 37 or x > 58 or y < 159 or y > 178) or (x + y) % 5 == 0:
				img.set_pixel(x, y, Color(0.75, 0.1, 0.06))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_fu_cache[kind] = t
	return t

## A case of drawers and doors (五斗櫃, 床頭櫃, 矮櫃, 碗櫃, a desk's drawers), front at +Z, standing on
## y = 0, centred on x. o holds: w, h, d (metres); wood, trim, inside (material keys); base (height
## of the legs or plinth), legs (true: four square legs, false: a plinth); top (how far the top
## overhangs); rows: from the bottom up, each [weight, [cell, ...]] where a cell is "drawer",
## "door_l" / "door_r" (hinged on its left / right edge), "doors" (a pair) or "open"; fill: what is
## kept in each cell, in the same order (see _stuff); says: what you find, one Array of lines per
## part (a drawer, a door, a pair of doors), in the order they open (from the top down);
## cross: a red cross painted on each door (a 醫藥箱).
## Every drawer is its own node that slides out along +Z and every door its own node hung on its
## hinge (meta "part": which part it belongs to, "kind": "drawer" or "door"), so that 打開 really
## opens one (things.gd), and you see what is inside.
static func case_scene(lib, o: Dictionary) -> PackedScene:
	var root := Node3D.new()
	root.name = str(o.get("name", "Case"))
	var w: float = o.w
	var h: float = o.h
	var d: float = o.d
	var wood: String = o.get("wood", "Wood")
	var trim: String = o.get("trim", "WoodDark")
	var IN: String = o.get("inside", "Wood")
	var base: float = o.get("base", 0.08)
	var legs: bool = o.get("legs", false)
	var over: float = o.get("top", 0.012)
	var knob: String = o.get("knob", "Brass")
	var T := 0.018
	var X0 := -w * 0.5
	var X1 := w * 0.5
	var Z0 := -d * 0.5
	var ZF := d * 0.5 - 0.02 - over      # the carcass front; drawer fronts and doors stand on it
	var b := _mb(lib)
	# legs or a plinth
	if legs:
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var cx := sx * (w * 0.5 - 0.03)
				var cz := (Z0 + 0.03) if sz < 0 else (ZF - 0.03)
				b.box(trim, Vector3(cx - 0.018, 0.0, cz - 0.018), Vector3(cx + 0.018, base, cz + 0.018))
	else:
		b.box("Black", Vector3(X0 + 0.02, 0.0, Z0 + 0.01), Vector3(X1 - 0.02, base, ZF - 0.025))
		b.box(trim, Vector3(X0 + 0.01, 0.0, ZF - 0.03), Vector3(X1 - 0.01, base, ZF - 0.012))
	# the carcass: bottom, sides, back, top
	b.box(wood, Vector3(X0, base, Z0), Vector3(X1, base + T, ZF))
	b.box(wood, Vector3(X0, base + T, Z0), Vector3(X0 + T, h - T, ZF))
	b.box(wood, Vector3(X1 - T, base + T, Z0), Vector3(X1, h - T, ZF))
	b.box(IN, Vector3(X0 + T, base + T, Z0), Vector3(X1 - T, h - T, Z0 + 0.008))
	b.box(wood, Vector3(X0 - over * 0.5, h - T, Z0 - 0.004), Vector3(X1 + over * 0.5, h, ZF + over + 0.02))
	b.box(trim, Vector3(X0 - over * 0.5, h - T - 0.012, ZF + over + 0.008), Vector3(X1 + over * 0.5, h - T, ZF + over + 0.02))
	# the rows and their cells
	var rows: Array = o.rows
	var fill: Array = o.get("fill", [])
	var says: Array = o.get("says", [])
	var tw := 0.0
	for r: Array in rows:
		tw += float(r[0])
	var avail := (h - T) - (base + T) - T * (rows.size() - 1)
	var y := base + T
	var cells: Array = []     # [x0, x1, y0, y1, kind]
	for ri in rows.size():
		var r: Array = rows[ri]
		var rh := avail * float(r[0]) / tw
		var cs: Array = r[1]
		var iw := (X1 - X0 - 2.0 * T - T * (cs.size() - 1)) / cs.size()
		var x := X0 + T
		for ci in cs.size():
			cells.append([x, x + iw, y, y + rh, str(cs[ci])])
			if ci < cs.size() - 1:
				b.box(IN if str(cs[ci]) != "drawer" else wood, Vector3(x + iw, y, Z0 + 0.008), Vector3(x + iw + T, y + rh, ZF))
			x += iw + T
		if ri < rows.size() - 1:
			b.box(wood, Vector3(X0 + T, y + rh, Z0 + 0.008), Vector3(X1 - T, y + rh + T, ZF))
		y += rh + T
	# the parts open from the top down: number them that way
	var order: Array = []
	for i in cells.size():
		order.append(i)
	order.sort_custom(func(a: int, c: int) -> bool:
		return cells[a][2] > cells[c][2] or (is_equal_approx(cells[a][2], cells[c][2]) and cells[a][0] < cells[c][0]))
	var part_of := {}
	var np := 0
	for i: int in order:
		if cells[i][4] != "open":
			part_of[i] = np
			np += 1
	var nd := 0
	for i in cells.size():
		var c: Array = cells[i]
		var x0: float = c[0]
		var x1: float = c[1]
		var y0: float = c[2]
		var y1: float = c[3]
		var kind: String = c[4]
		var stuff: String = str(fill[i]) if i < fill.size() else ""
		var pi: int = part_of.get(i, -1)
		var lines: Array = says[pi] if pi >= 0 and pi < says.size() else []
		match kind:
			"drawer":
				var pv := Node3D.new()
				pv.name = "Drawer%d" % nd
				nd += 1
				pv.set_meta("part", pi)
				pv.set_meta("kind", "drawer")
				pv.set_meta("slide", (ZF - Z0) * 0.72)
				pv.set_meta("says", lines)
				root.add_child(pv)
				var db := _mb(lib)
				var g := 0.003
				db.box(wood, Vector3(x0 + g, y0 + g, ZF), Vector3(x1 - g, y1 - g, ZF + 0.018))
				# a thin bead round the front, as on old drawers
				db.box(trim, Vector3(x0 + g, y1 - g - 0.006, ZF + 0.018), Vector3(x1 - g, y1 - g, ZF + 0.021))
				# the drawer box behind the front: two sides, a back, a bottom
				# the drawer box behind the front, and what is in it: drawn only while it is open
				# (shut, the front hides it), so a room full of chests costs no more to draw
				var ib := _mb(lib)
				var dz0 := Z0 + 0.03
				var top := y1 - 0.018
				ib.box(IN, Vector3(x0 + 0.006, y0 + 0.006, dz0), Vector3(x0 + 0.016, top, ZF))
				ib.box(IN, Vector3(x1 - 0.016, y0 + 0.006, dz0), Vector3(x1 - 0.006, top, ZF))
				ib.box(IN, Vector3(x0 + 0.016, y0 + 0.006, dz0), Vector3(x1 - 0.016, top, dz0 + 0.012))
				ib.box(IN, Vector3(x0 + 0.016, y0 + 0.006, dz0 + 0.012), Vector3(x1 - 0.016, y0 + 0.014, ZF))
				var cx := (x0 + x1) * 0.5
				var cy := (y0 + y1) * 0.5
				_pull(db, knob, cx, cy, ZF + 0.018, x1 - x0)
				# lined with newspaper, as every drawer was
				ib.box("Newspaper", Vector3(x0 + 0.017, y0 + 0.014, dz0 + 0.013), Vector3(x1 - 0.017, y0 + 0.018, ZF - 0.002))
				_stuff(ib, stuff, x0 + 0.02, x1 - 0.02, y0 + 0.018, dz0 + 0.014, ZF - 0.004, top - (y0 + 0.018))
				for body in db.finalize(pv, false, true):
					(body as Node).free()
				_inside(ib, pv, pi)
			"door_l", "door_r", "doors":
				var halves: Array = []
				if kind == "doors":
					var mx := (x0 + x1) * 0.5
					halves = [[x0, mx, -1.0], [mx, x1, 1.0]]
				else:
					halves = [[x0, x1, -1.0 if kind == "door_l" else 1.0]]
				for hv: Array in halves:
					var a0: float = hv[0]
					var a1: float = hv[1]
					var sw: float = hv[2]     # -1: hinged on its left edge, +1: on its right
					var pv := Node3D.new()
					pv.name = "Door%d" % nd
					nd += 1
					pv.set_meta("part", pi)
					pv.set_meta("kind", "door")
					pv.set_meta("swing", sw)
					pv.set_meta("says", lines)
					var hinge := Vector3(a0 if sw < 0 else a1, 0.0, ZF + 0.009)
					pv.position = hinge
					root.add_child(pv)
					var dbd := _mb(lib)
					var g := 0.003
					dbd.box(wood, Vector3(a0 + g, y0 + g, ZF), Vector3(a1 - g, y1 - g, ZF + 0.018))
					dbd.box(IN, Vector3(a0 + 0.012, y0 + 0.012, ZF - 0.004), Vector3(a1 - 0.012, y1 - 0.012, ZF))
					# a raised frame round a sunk panel
					var m := minf(0.035, (a1 - a0) * 0.14)
					for e: Array in [[a0 + m, a0 + m + 0.012, y0 + m, y1 - m], [a1 - m - 0.012, a1 - m, y0 + m, y1 - m],
							[a0 + m, a1 - m, y0 + m, y0 + m + 0.012], [a0 + m, a1 - m, y1 - m - 0.012, y1 - m]]:
						dbd.box(trim, Vector3(e[0], e[2], ZF + 0.018), Vector3(e[1], e[3], ZF + 0.024))
					# the knob by the free edge
					var kx := (a1 - 0.03) if sw < 0 else (a0 + 0.03)
					var ky := y0 + (y1 - y0) * (0.55 if y1 - y0 > 0.3 else 0.5)
					dbd.cyl(knob, Vector3(kx, ky, ZF + 0.018), Vector3(kx, ky, ZF + 0.03), 0.005, 8)
					dbd.sphere(knob, Vector3(kx, ky, ZF + 0.034), 0.011)
					if o.get("cross", false):
						# the red cross painted on a 醫藥箱's door
						var mx := (a0 + a1) * 0.5
						var my := (y0 + y1) * 0.5
						var arm := minf(a1 - a0, y1 - y0) * 0.3
						var bar := arm * 0.34
						dbd.box("PaintRed", Vector3(mx - arm, my - bar, ZF + 0.024), Vector3(mx + arm, my + bar, ZF + 0.029))
						dbd.box("PaintRed", Vector3(mx - bar, my - arm, ZF + 0.0235), Vector3(mx + bar, my + arm, ZF + 0.0285))
					for body in dbd.finalize(pv, false, true):
						(body as Node).free()
					for ch in pv.get_children():
						(ch as Node3D).position = -hinge
				# a shelf half-way up a tall cupboard, and what is kept on both: drawn while it is open
				var ib := _mb(lib)
				if y1 - y0 > 0.36:
					var sy := y0 + (y1 - y0) * 0.5
					ib.box(IN, Vector3(x0, sy - 0.012, Z0 + 0.008), Vector3(x1, sy, ZF - 0.01))
					_stuff(ib, stuff, x0 + 0.015, x1 - 0.015, y0, Z0 + 0.02, ZF - 0.03, sy - 0.012 - y0)
					_stuff(ib, stuff + "+", x0 + 0.015, x1 - 0.015, sy, Z0 + 0.02, ZF - 0.03, y1 - sy)
				else:
					_stuff(ib, stuff, x0 + 0.015, x1 - 0.015, y0, Z0 + 0.02, ZF - 0.03, y1 - y0)
				_inside(ib, root, pi)
			_:
				_stuff(b, stuff, x0 + 0.015, x1 - 0.015, y0, Z0 + 0.02, ZF - 0.01, y1 - y0)
	root.set_meta("parts", np)
	for body in b.finalize(root, false, true):
		(body as Node).free()
	_own(root, root)
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	return ps

## A rice bowl's section (radius, height), out and up its side, then back down inside it.
const BOWL := [[0.0, 0.0], [0.028, 0.0], [0.03, 0.007], [0.046, 0.02], [0.057, 0.044], [0.06, 0.051],
	[0.055, 0.051], [0.052, 0.043], [0.041, 0.022], [0.02, 0.012], [0.0, 0.011]]
## An empty rice-wine bottle (米酒瓶): shoulders, a long neck, the lip.
const BOTTLE := [[0.0, 0.0], [0.03, 0.0], [0.032, 0.006], [0.032, 0.15], [0.028, 0.168], [0.014, 0.19],
	[0.012, 0.205], [0.014, 0.208], [0.0, 0.208]]

## What is behind a part (a drawer's box and contents, a cupboard's shelf and contents), in its own
## node Inside_P<part>, hidden until the part is opened (things.gd shows it).
static func _inside(ib: MeshBuilder, parent: Node3D, part: int) -> void:
	if ib.is_empty():
		return
	var n := Node3D.new()
	n.name = "Inside_P%d" % part
	n.visible = false
	parent.add_child(n)
	for body in ib.finalize(n, false, true):
		(body as Node).free()

## A drawer's pull: a brass bail on two posts on a wide drawer, a round knob on a small one.
static func _pull(b: MeshBuilder, key: String, cx: float, cy: float, z: float, wide: float) -> void:
	if wide > 0.3:
		for sx: float in [-1.0, 1.0]:
			b.box(key, Vector3(cx + sx * 0.04 - 0.006, cy - 0.012, z), Vector3(cx + sx * 0.04 + 0.006, cy + 0.012, z + 0.004))
			b.cyl(key, Vector3(cx + sx * 0.04, cy + 0.004, z + 0.004), Vector3(cx + sx * 0.04, cy + 0.004, z + 0.016), 0.003, 6)
		b.cyl(key, Vector3(cx - 0.042, cy - 0.006, z + 0.016), Vector3(cx + 0.042, cy - 0.006, z + 0.016), 0.0035, 8)
	else:
		b.cyl(key, Vector3(cx, cy, z), Vector3(cx, cy, z + 0.012), 0.005, 8)
		b.sphere(key, Vector3(cx, cy, z + 0.016), 0.011)

## What is kept in a drawer or on a cupboard floor: x0..x1 across, z0..z1 front to back, standing
## on y, room hgt above. A name ending in "+" is the shelf above the first.
static func _stuff(b: MeshBuilder, kind: String, x0: float, x1: float, y: float, z0: float, z1: float, hgt: float) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var W := x1 - x0
	var D := z1 - z0
	var lim := maxf(0.0, hgt - 0.02)
	match kind:
		"bills":
			# a pile of utility bills, each a little askew, the top one stamped 催繳 in red
			for k in 6:
				var dx := sin(k * 1.7) * 0.012
				var dz := cos(k * 2.3) * 0.01
				b.box("Paper" if k % 2 == 0 else "White", Vector3(cx - 0.085 + dx, y + k * 0.0025, cz - 0.06 + dz), Vector3(cx + 0.085 + dx, y + (k + 1) * 0.0025, cz + 0.06 + dz))
			b.box("PaintRed", Vector3(cx + 0.02, y + 0.0152, cz - 0.03), Vector3(cx + 0.06, y + 0.0158, cz + 0.0))
			b.box("Black", Vector3(cx - 0.07, y + 0.0152, cz + 0.02), Vector3(cx + 0.01, y + 0.0156, cz + 0.026))
			b.box("Black", Vector3(cx - 0.07, y + 0.0152, cz + 0.035), Vector3(cx - 0.0, y + 0.0156, cz + 0.041))
			b.box("Rubber", Vector3(cx - 0.03, y, cz - 0.064), Vector3(cx - 0.024, y + 0.017, cz + 0.064))
		"buttons":
			# buttons sorted by colour in rows, as someone who sewed would keep them
			var cols := ["White", "Black", "PlasticRed", "PlasticBlue", "Brass", "PlasticYellow", "Ivory"]
			var n := 0
			var row := 0
			var zz := z0 + 0.03
			while zz < z1 - 0.03 and row < 7:
				var xx := x0 + 0.03
				var key: String = cols[row % cols.size()]
				var r := 0.006 + 0.002 * (row % 3)
				while xx < x1 - 0.03 and n < 120:
					b.cyl(key, Vector3(xx, y, zz), Vector3(xx, y + 0.003, zz), r, 8)
					xx += r * 2.6
					n += 1
				zz += 0.03
				row += 1
		"key":
			# a folded handkerchief, an old key on it tied with red string
			b.box("Linen", Vector3(cx - 0.07, y, cz - 0.06), Vector3(cx + 0.07, y + 0.006, cz + 0.06))
			b.cyl("Brass", Vector3(cx - 0.035, y + 0.006, cz), Vector3(cx - 0.035, y + 0.009, cz), 0.012, 12)
			b.box("Brass", Vector3(cx - 0.024, y + 0.006, cz - 0.003), Vector3(cx + 0.03, y + 0.009, cz + 0.003))
			b.box("Brass", Vector3(cx + 0.018, y + 0.006, cz + 0.003), Vector3(cx + 0.024, y + 0.009, cz + 0.011))
			b.box("Brass", Vector3(cx + 0.026, y + 0.006, cz + 0.003), Vector3(cx + 0.03, y + 0.009, cz + 0.008))
			b.cyl("PaintRed", Vector3(cx - 0.035, y + 0.009, cz - 0.012), Vector3(cx - 0.06, y + 0.009, cz - 0.05), 0.0018, 4)
			b.cyl("PaintRed", Vector3(cx - 0.06, y + 0.009, cz - 0.05), Vector3(cx - 0.02, y + 0.008, cz - 0.055), 0.0018, 4)
		"tooth":
			# a small red paper packet torn open, a milk tooth by it, a reel of thread
			b.box("CurtainRed", Vector3(cx - 0.05, y, cz - 0.03), Vector3(cx + 0.0, y + 0.004, cz + 0.035))
			b.sphere("Ivory", Vector3(cx + 0.03, y + 0.004, cz + 0.01), 0.004)
			b.cyl("WoodDark", Vector3(cx - 0.09, y, cz + 0.02), Vector3(cx - 0.09, y + 0.03, cz + 0.02), 0.012, 10)
			b.cyl("PaintRed", Vector3(cx - 0.09, y + 0.004, cz + 0.02), Vector3(cx - 0.09, y + 0.026, cz + 0.02), 0.0135, 10)
			_stuff(b, "linen", x0, x0 + W * 0.4, y, z0, z1, hgt)
		"linen":
			# folded clothes, a sweater on top
			var n := maxi(1, int(W / 0.2))
			for k in n:
				var xa := x0 + k * (W / n) + 0.01
				var xb := xa + W / n - 0.02
				var hh := 0.0
				var zh := minf((z1 - z0) * 0.5 - 0.015, 0.17)
				for j in 3:
					var t := minf(0.036, lim / 3.0)
					if t <= 0.008:
						break
					b.folded(["ClothRose", "ClothWhite", "ClothBlue", "ClothCream", "ClothOlive", "ClothGrey"][(k * 2 + j) % 6], Vector3((xa + xb) * 0.5, y + hh, cz), Vector3((xb - xa) * 0.5, 0, 0), Vector3(0, 0, zh), t, k * 5 + j, j == 2)
					hh += t * 0.97
		"medicine":
			# a little green bottle of 綠油精, a folded prescription, a strip of pills
			b.cyl("PlasticGreen", Vector3(cx - 0.05, y, cz), Vector3(cx - 0.05, y + 0.05, cz), 0.011, 10)
			b.cyl("PlasticYellow", Vector3(cx - 0.05, y + 0.05, cz), Vector3(cx - 0.05, y + 0.062, cz), 0.006, 8)
			b.box("Paper", Vector3(cx - 0.02, y, cz - 0.04), Vector3(cx + 0.06, y + 0.004, cz + 0.02))
			b.box("Chrome", Vector3(cx + 0.0, y, cz + 0.03), Vector3(cx + 0.07, y + 0.004, cz + 0.06))
			for k in 4:
				b.sphere("White", Vector3(cx + 0.01 + k * 0.016, y + 0.004, cz + 0.045), 0.004)
		"glasses":
			# reading glasses, folded, on their case
			b.box("Felt", Vector3(cx - 0.075, y, cz - 0.025), Vector3(cx + 0.075, y + 0.02, cz + 0.025))
			for sx: float in [-1.0, 1.0]:
				b.cyl("Black", Vector3(cx + sx * 0.03, y + 0.02, cz + 0.05), Vector3(cx + sx * 0.03, y + 0.024, cz + 0.05), 0.022, 16)
				b.cyl("Glass", Vector3(cx + sx * 0.03, y + 0.024, cz + 0.05), Vector3(cx + sx * 0.03, y + 0.025, cz + 0.05), 0.019, 16)
			b.box("Black", Vector3(cx - 0.008, y + 0.022, cz + 0.048), Vector3(cx + 0.008, y + 0.025, cz + 0.052))
			b.box("Black", Vector3(cx - 0.055, y + 0.02, cz + 0.03), Vector3(cx + 0.055, y + 0.024, cz + 0.034))
		"almanac":
			# the 農民曆 lying open, a box of matches
			b.box("PaintRed", Vector3(cx - 0.11, y, cz - 0.075), Vector3(cx + 0.11, y + 0.006, cz + 0.075))
			b.box("Paper", Vector3(cx - 0.105, y + 0.006, cz - 0.07), Vector3(cx - 0.004, y + 0.014, cz + 0.07))
			b.box("Paper", Vector3(cx + 0.004, y + 0.006, cz - 0.07), Vector3(cx + 0.105, y + 0.012, cz + 0.07))
			b.box("Black", Vector3(cx - 0.09, y + 0.0142, cz - 0.05), Vector3(cx - 0.02, y + 0.0146, cz - 0.045))
			b.box("PaintRed", Vector3(cx - 0.09, y + 0.0142, cz - 0.03), Vector3(cx - 0.05, y + 0.0146, cz - 0.02))
			if W > 0.3:
				b.box("PaintYellow", Vector3(cx + 0.14, y, cz), Vector3(cx + 0.19, y + 0.014, cz + 0.035))
		"homework":
			# exercise books, a pencil, an eraser rubbed to a stub
			b.box("PlasticBlue", Vector3(cx - 0.12, y, cz - 0.09), Vector3(cx + 0.03, y + 0.004, cz + 0.08))
			b.box("Paper", Vector3(cx - 0.118, y + 0.004, cz - 0.088), Vector3(cx + 0.028, y + 0.006, cz + 0.078))
			b.box("PaintWhite", Vector3(cx - 0.1, y + 0.006, cz - 0.07), Vector3(cx + 0.05, y + 0.01, cz + 0.095))
			b.box("Black", Vector3(cx - 0.06, y + 0.0101, cz - 0.04), Vector3(cx + 0.02, y + 0.0105, cz - 0.03))
			b.cyl("PaintYellow", Vector3(cx + 0.07, y + 0.004, cz - 0.06), Vector3(cx + 0.08, y + 0.004, cz + 0.08), 0.0035, 6)
			b.box("PlasticPink", Vector3(cx + 0.09, y, cz), Vector3(cx + 0.11, y + 0.01, cz + 0.015))
		"crayons":
			# a cardboard box of crayons, the black one worn shortest
			b.box("Cardboard", Vector3(cx - 0.07, y, cz - 0.05), Vector3(cx + 0.07, y + 0.012, cz + 0.05))
			var cols := ["PlasticRed", "PlasticYellow", "PlasticBlue", "PlasticGreen", "PlasticPink", "Brass", "Black"]
			for k in cols.size():
				var ln := 0.08 if k < 6 else 0.035
				var zz := cz - 0.04 + k * 0.012
				b.cyl(cols[k], Vector3(cx - 0.05, y + 0.016, zz), Vector3(cx - 0.05 + ln, y + 0.016, zz), 0.0045, 6)
		"tapes":
			# cassettes in their cases, one row standing on edge
			var xx := x0 + 0.02
			var k := 0
			while xx < x1 - 0.03 and k < 12:
				b.box("Black", Vector3(xx, y, cz - 0.055), Vector3(xx + 0.017, y + minf(0.07, lim), cz + 0.055))
				b.box("Paper" if k % 5 != 3 else "White", Vector3(xx - 0.0005, y + 0.01, cz + 0.055), Vector3(xx + 0.0175, y + minf(0.06, lim - 0.01), cz + 0.0558))
				xx += 0.02
				k += 1
		"warranty":
			for k in 5:
				b.box("PaintYellow" if k % 2 == 0 else "Paper", Vector3(cx - 0.1 + k * 0.004, y + k * 0.003, cz - 0.07), Vector3(cx + 0.1 + k * 0.004, y + (k + 1) * 0.003, cz + 0.07))
			b.box("PaintRed", Vector3(cx - 0.11, y, cz - 0.01), Vector3(cx + 0.12, y + 0.0165, cz + 0.004))
		"bowls":
			# rice bowls in stacks, plates wrapped one by one in newspaper, a jar of pickles
			var xx := x0 + 0.06
			var k := 0
			while xx < x1 - 0.06:
				if k % 3 == 2:
					for j in mini(4, int(lim / 0.035)):
						b.box("Newspaper", Vector3(xx - 0.05, y + j * 0.035, cz - 0.05), Vector3(xx + 0.05, y + j * 0.035 + 0.032, cz + 0.05))
				else:
					# bowls nested one in another: a foot ring, the flared side, the rim, the inside
					for j in mini(7, int((lim - 0.05) / 0.016) + 1):
						b.lathe("Enamel" if k % 2 == 0 else "White", Vector3(xx, y + j * 0.016, cz), Vector3.UP, BOWL, 18)
				xx += 0.12
				k += 1
		"bowls+":
			# empty rice-wine bottles, washed, and a soy sauce bottle
			var xx := x0 + 0.04
			var k := 0
			while xx < x1 - 0.04 and lim > 0.2:
				b.lathe("Glass", Vector3(xx, y, cz), Vector3.UP, BOTTLE, 14)
				b.cyl("PaintRed" if k % 2 == 0 else "Brass", Vector3(xx, y + 0.208, cz), Vector3(xx, y + 0.22, cz), 0.0135, 10)
				b.box("Paper", Vector3(xx - 0.02, y + 0.05, cz + 0.026), Vector3(xx + 0.02, y + 0.11, cz + 0.031))
				xx += 0.075
				k += 1
		"calendars":
			for k in 6:
				b.box("Paper" if k % 2 == 0 else "White", Vector3(cx - 0.13, y + k * 0.008, cz - 0.09), Vector3(cx + 0.13, y + (k + 1) * 0.008, cz + 0.09))
				b.box("PaintRed", Vector3(cx - 0.13, y + k * 0.008, cz - 0.095), Vector3(cx + 0.13, y + (k + 1) * 0.008 - 0.004, cz - 0.09))
		"joss", "joss+":
			# bundles of 金紙, each tied with a rubber band, the gold square on top
			var xx := x0 + 0.02
			while xx < x1 - 0.12:
				var hh := 0.0
				for j in 3:
					if hh + 0.035 > lim:
						break
					b.box("PaintYellow", Vector3(xx, y + hh, cz - 0.07), Vector3(xx + 0.1, y + hh + 0.035, cz + 0.07))
					b.box("Brass", Vector3(xx + 0.03, y + hh + 0.035, cz - 0.02), Vector3(xx + 0.07, y + hh + 0.0353, cz + 0.02))
					b.box("PaintRed", Vector3(xx + 0.045, y + hh, cz - 0.0705), Vector3(xx + 0.052, y + hh + 0.0352, cz + 0.0705))
					hh += 0.036
				xx += 0.115
		"rice":
			# under the sink: a sack of rice, a bucket, a bottle of bleach
			b.box("Straw", Vector3(x0 + 0.02, y, z0 + 0.04), Vector3(x0 + 0.02 + minf(0.26, W * 0.55), y + minf(0.3, lim), z1 - 0.06))
			b.cyl("PlasticBlue", Vector3(x1 - 0.12, y, cz), Vector3(x1 - 0.12, y + minf(0.22, lim), cz), 0.09, 16)
		"hair":
			# her drawer: hairpins in a tin, a lipstick, a hand mirror face down
			b.cyl("Iron", Vector3(cx - 0.05, y, cz), Vector3(cx - 0.05, y + 0.02, cz), 0.035, 16)
			for k in 6:
				b.box("Black", Vector3(cx - 0.075 + k * 0.009, y + 0.02, cz - 0.015), Vector3(cx - 0.072 + k * 0.009, y + 0.022, cz + 0.02))
			b.cyl("Brass", Vector3(cx + 0.02, y + 0.007, cz - 0.03), Vector3(cx + 0.07, y + 0.007, cz - 0.03), 0.007, 10)
			b.cyl("PaintRed", Vector3(cx + 0.07, y + 0.007, cz - 0.03), Vector3(cx + 0.085, y + 0.007, cz - 0.03), 0.006, 10)
			b.cyl("RedWood", Vector3(cx + 0.04, y, cz + 0.03), Vector3(cx + 0.04, y + 0.012, cz + 0.03), 0.04, 18)
		"letters":
			# letters in their envelopes, tied with a red ribbon
			for k in 7:
				b.box("Paper" if k % 3 else "White", Vector3(cx - 0.08 + k * 0.002, y + k * 0.004, cz - 0.045), Vector3(cx + 0.08 + k * 0.002, y + (k + 1) * 0.004, cz + 0.045))
			b.box("CurtainRed", Vector3(cx - 0.01, y, cz - 0.047), Vector3(cx + 0.01, y + 0.0295, cz + 0.047))
			b.box("CurtainRed", Vector3(cx - 0.082, y, cz - 0.006), Vector3(cx + 0.084, y + 0.0295, cz + 0.006))
		"comb":
			# a pink plastic comb, long black hairs caught in its teeth, a hand mirror face down
			b.box("PlasticPink", Vector3(cx - 0.12, y, cz - 0.03), Vector3(cx + 0.02, y + 0.006, cz - 0.01))
			for k in 14:
				b.box("PlasticPink", Vector3(cx - 0.118 + k * 0.01, y, cz - 0.01), Vector3(cx - 0.114 + k * 0.01, y + 0.005, cz + 0.02))
			for k in 6:
				b.cyl("Black", Vector3(cx - 0.11 + k * 0.02, y + 0.006, cz + 0.0), Vector3(cx - 0.07 + k * 0.025, y + 0.002, cz + 0.07), 0.0009, 3)
			b.cyl("RedWood", Vector3(cx + 0.08, y, cz + 0.03), Vector3(cx + 0.08, y + 0.012, cz + 0.03), 0.04, 18)
			b.box("RedWood", Vector3(cx + 0.075, y, cz - 0.09), Vector3(cx + 0.085, y + 0.012, cz - 0.01))
		"tools":
			# a screwdriver, a coil of wire, fuses in a tin
			b.cyl("PlasticRed", Vector3(cx - 0.09, y + 0.01, cz), Vector3(cx - 0.02, y + 0.01, cz), 0.01, 10)
			b.cyl("Steel", Vector3(cx - 0.02, y + 0.01, cz), Vector3(cx + 0.07, y + 0.01, cz), 0.003, 6)
			b.cyl("Rubber", Vector3(cx + 0.05, y, cz + 0.04), Vector3(cx + 0.05, y + 0.015, cz + 0.04), 0.035, 14)
			b.cyl("TinBlue", Vector3(cx - 0.05, y, cz - 0.045), Vector3(cx - 0.05, y + 0.03, cz - 0.045), 0.025, 12)
		_:
			pass
