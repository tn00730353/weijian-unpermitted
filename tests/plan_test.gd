extends SceneTree
## The permit drawing against the building itself: on every floor, stand in the stair hall and in
## the arcade, sweep the rangefinder's ray right round at eye height, and nothing that was built
## by the drawing may be reported as nearer than it is drawn (a false 不符).

func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	var b: Node3D = main.building
	var p: CharacterBody3D = main.player
	for i in 10:
		await physics_frame
	var space := p.get_world_3d().direct_space_state
	var fails := 0
	var n := 0
	for spot: Array in [[330, 0, 0], [350, 60, 0], [770, 0, 0], [350, 0, 1], [350, 0, 2], [350, 0, 3]]:
		var f: int = spot[2]
		var at: Vector3 = b.G(spot[0], spot[1], f * b.FH + 150)
		for k in 72:
			var d := Vector3(cos(TAU * k / 72.0), 0, sin(TAU * k / 72.0))
			var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + d * 12.0, 2))
			if h.is_empty() or b.anomaly_of(h.collider) >= 0:
				continue
			n += 1
			var m := Vector2(h.position.x - at.x, h.position.z - at.z).length()
			var pd: float = p._plan_distance(Vector2(at.x, at.z), Vector2(d.x, d.z), f)
			if pd < 0.0 or (pd - m) * clampf(absf(h.normal.dot(d)), 0.3, 1.0) > 0.25:
				fails += 1
				print("  FAIL floor %d at (%d, %d) heading %d: %.2f m measured, drawing %.2f m, %s" % [f + 1, spot[0], spot[1], k * 5, m, pd, h.collider.name])
	print("%d walls measured" % n)
	if n < 150:
		fails += 1
	# the ground floor drawing: the wall behind the stairs is whole
	var back := 0.0
	for s: Array in b.plan_for(0):
		if absf(s[1].y + 8.06) < 0.02 and absf(s[2].y + 8.06) < 0.02:
			back += absf(s[1].x - s[2].x)
	print("  wall behind the stairs on 壹層平面圖: %.2f m" % back)
	if back < 2.95:
		fails += 1
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
