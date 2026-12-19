extends SceneTree
## Nothing crowds the way through a flat: every room door can swing open over empty floor,
## the corridor is clear, and from the front door you can walk to the corridor.

var fails := 0

func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		fails += 1

func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var b: Node3D = main.building
	main.hud._start()
	for i in 10:
		await physics_frame
	var space: PhysicsDirectSpaceState3D = b.get_world_3d().direct_space_state
	var zones := []
	for f in [1, 2, 3]:
		for s in [-1, 1]:
			for r in [612.0, 1012.0, 1262.0, 1512.0]:
				zones.append(["%dF%s door %d" % [f + 1, "A" if s < 0 else "B", int(r)], f, s, r + 34, r + 106, 136.0, 200.0])
			zones.append(["%dF%s corridor" % [f + 1, "A" if s < 0 else "B"], f, s, 640.0, 1480.0, 30.0, 110.0])
			zones.append(["%dF%s front door to corridor" % [f + 1, "A" if s < 0 else "B"], f, s, 330.0, 590.0, 24.0, 96.0])
	for zn in zones:
		var f: int = zn[1]
		var s: int = zn[2]
		var z0: float = f * b.FH
		var a: Vector3 = b.G(zn[3], b.UY(s, zn[5]), z0 + 25)
		var c: Vector3 = b.G(zn[4], b.UY(s, zn[6]), z0 + 170)
		var lo := a.min(c)
		var hi := a.max(c)
		var box := BoxShape3D.new()
		box.size = hi - lo
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = box
		q.transform = Transform3D(Basis(), (lo + hi) * 0.5)
		q.collision_mask = 1
		var hits := space.intersect_shape(q, 32)
		var bad := []
		for h in hits:
			var o: Object = h.collider
			if o is Node and (o.has_meta("door") or o.has_meta("egg") or o.has_meta("scare") or o.has_meta("save")):
				continue
			if o is CharacterBody3D:
				continue
			var tr: Transform3D = PhysicsServer3D.body_get_shape_transform(h.rid, h.shape)
			var sh: Shape3D = null
			if o is CollisionObject3D:
				sh = o.shape_owner_get_shape(o.shape_find_owner(h.shape), 0)
			var at: Vector3 = (o.global_transform * tr).origin if o is Node3D else tr.origin
			var tag := "x%d o%d z%d" % [int(-at.z * 100), int(absf(at.x * 100) - b.SH), int(at.y * 100) % int(b.FH)]
			if sh is BoxShape3D:
				tag += " %s" % str((sh as BoxShape3D).size * 100)
			if not tag in bad:
				bad.append(tag)
		if not bad.is_empty():
			var ri := space.get_rest_info(q)
			if ri.has("point"):
				var pt: Vector3 = ri.point
				bad.append("touch x%d o%d z%d" % [int(-pt.z * 100), int(absf(pt.x * 100) - b.SH), int(pt.y * 100 - z0)])
		check(bad.is_empty(), "%s is clear %s" % [zn[0], "" if bad.is_empty() else str(bad)])
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
