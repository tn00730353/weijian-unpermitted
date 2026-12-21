extends RefCounted
## Furniture no free model gets right, built here and handed to building.gd as if it were one of
## the fetched models (MatLib.hd_scene), so it is fitted, collided and made interactive the same way.
##
## 衣櫥: the two-door wardrobe of a 1970s Taiwanese flat. Front at +Z, 1 m wide, 2 m tall, 0.58 m
## deep, standing on y = 0.
##   style 0: dark teak, a full-length mirror on the right door, two drawers in the base
##   style 1: red lacquered, panelled doors under a top cupboard (天花櫃), brass knobs

static func wardrobe(lib, style: int) -> PackedScene:
	var root := Node3D.new()
	root.name = "Wardrobe%d" % style
	var b := MeshBuilder.new(lib)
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
	_contents(b, W, Z0, ZF, door_lo, rail_y, shelves, style)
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
		b = MeshBuilder.new(lib)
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
	var cloth := ["CurtainBlue", "Fabric", "CurtainBeige", "Quilt", "CurtainGreen", "Linen"]
	var x := -W + 0.07
	var k := style * 2
	while x < -0.03:
		var key: String = cloth[k % cloth.size()]
		var long: float = [0.86, 0.55, 0.72, 0.47, 0.8, 0.6][k % 6]     # a dress, shirts, a coat...
		var th: float = [0.016, 0.026, 0.02, 0.03][k % 4]
		# the wire hanger: a hook over the rail, the shoulders
		b.cyl("Chrome", Vector3(x, rail_y + 0.012, zc), Vector3(x, rail_y - 0.03, zc), 0.0025, 4)
		b.cyl("Chrome", Vector3(x, rail_y - 0.03, zc), Vector3(x, rail_y - 0.07, zc - 0.2), 0.0025, 4)
		b.cyl("Chrome", Vector3(x, rail_y - 0.03, zc), Vector3(x, rail_y - 0.07, zc + 0.2), 0.0025, 4)
		# the garment: shoulders, then the body a little wider at the hem
		b.box(key, Vector3(x - th * 0.7, rail_y - 0.09, zc - 0.17), Vector3(x + th * 0.7, rail_y - 0.065, zc + 0.17))
		b.box(key, Vector3(x - th, rail_y - 0.09 - long, zc - 0.21), Vector3(x + th, rail_y - 0.09, zc + 0.21))
		# the collar, and the sleeve hanging down the front edge
		b.box("Black" if k % 2 == 0 else "Linen", Vector3(x - th * 0.8, rail_y - 0.1, zc - 0.03), Vector3(x + th * 0.8, rail_y - 0.065, zc + 0.03))
		b.box(key, Vector3(x - th * 1.15, rail_y - 0.1 - long * 0.7, zc + 0.15), Vector3(x + th * 1.15, rail_y - 0.1, zc + 0.215))
		x += 0.07
		k += 1
	# folded clothes on the shelves, a mothball tin and a shoe box at the bottom
	var floor_y := lo
	var tops: Array = [floor_y]
	tops.append_array(shelves)
	for i in tops.size():
		var y0: float = tops[i]
		if i == 0:
			b.box("Cardboard", Vector3(0.07, y0, Z0 + 0.05), Vector3(0.4, y0 + 0.13, ZF - 0.06))
			b.box("CurtainRed", Vector3(0.07, y0 + 0.13, Z0 + 0.06), Vector3(0.4, y0 + 0.135, ZF - 0.07))
			continue
		var n := 3 + (i + style) % 3
		var y := y0
		for j in n:
			var key: String = cloth[(i * 3 + j + style) % cloth.size()]
			var inset := 0.006 * ((j * 7) % 3)
			b.box(key, Vector3(0.08 + inset, y, Z0 + 0.06 + inset), Vector3(0.36 - inset, y + 0.045, ZF - 0.06))
			y += 0.045
		if i == 1:
			b.cyl("PlasticYellow", Vector3(0.42, y0, zc), Vector3(0.42, y0 + 0.09, zc), 0.03, 12)
	# the 平安符: a small red pouch on a red string off the end of the rail
	var px := -0.01
	b.cyl("PaintRed", Vector3(px, rail_y, zc + 0.05), Vector3(px, rail_y - 0.12, zc + 0.05), 0.0015, 4)
	b.box("CurtainRed", Vector3(px - 0.022, rail_y - 0.18, zc + 0.045), Vector3(px + 0.022, rail_y - 0.12, zc + 0.055))
	b.box("PaintYellow", Vector3(px - 0.014, rail_y - 0.165, zc + 0.0555), Vector3(px + 0.014, rail_y - 0.13, zc + 0.0565))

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
