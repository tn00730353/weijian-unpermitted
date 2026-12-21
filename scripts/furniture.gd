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
	b.box(wood, Vector3(-W + 0.01, 0.16, Z0), Vector3(W - 0.01, 1.86, ZF))
	b.box(trim, Vector3(-W - 0.02, 1.86, Z0 - 0.01), Vector3(W + 0.02, 1.9, ZF + 0.035))
	b.box(wood, Vector3(-W - 0.005, 1.9, Z0), Vector3(W + 0.005, 1.95, ZF + 0.02))
	b.box(trim, Vector3(-W - 0.01, 0.16, ZF), Vector3(W + 0.01, 0.175, ZF + 0.025))
	var shadow := "Black"
	var door_lo := 0.42
	var door_hi := 1.82
	if style == 1:
		door_hi = 1.48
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
	# the doors, each with a frame of mouldings round a sunk panel (or the mirror)
	var mirror_rect := Rect2()
	for sx: float in [-1.0, 1.0]:
		var x0 := 0.004 if sx > 0 else -W + 0.02
		var x1 := W - 0.02 if sx > 0 else -0.004
		b.box(wood, Vector3(x0, door_lo, ZF), Vector3(x1, door_hi, ZF + 0.022))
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
	b.box(shadow, Vector3(-0.004, door_lo, ZF - 0.002), Vector3(0.004, door_hi, ZF + 0.004))
	# the keyhole plate on the left door
	b.box("Brass", Vector3(-0.07, 1.04, ZF + 0.022), Vector3(-0.05, 1.09, ZF + 0.026))
	b.box(shadow, Vector3(-0.0625, 1.055, ZF + 0.026), Vector3(-0.0575, 1.075, ZF + 0.028))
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
		q.position = Vector3(mirror_rect.get_center().x, mirror_rect.get_center().y, ZF + 0.0235)
		root.add_child(q)
	for c in root.get_children():
		c.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	return ps
