extends SceneTree
## Headless smoke test: builds the level, measures every hidden wall, sprays it, and plays to the ending.

var main: Node
var b: Node3D
var p: CharacterBody3D
var fails := 0

func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	b = main.building
	p = main.player
	print("build ms: ", Time.get_ticks_msec() - t0)
	var meshes := 0
	var lights := 0
	for n in b.find_children("*", "MeshInstance3D", true, false):
		meshes += 1
	for n in b.find_children("*", "Light3D", true, false):
		lights += 1
	print("mesh instances: ", meshes, "  lights: ", lights, "  doors: ", b.doors.size())
	main.hud._start()
	await frames(10)
	# the player stands on the arcade floor
	await frames(60)
	check(p.is_on_floor(), "player lands on the arcade floor (y=%.2f)" % p.global_position.y)
	# a normal wall should match the plan: stand in 2F unit B living room, look at the facade
	p.global_position = b.G(300, b.UY(1, 225), 310 + 2)
	p.yaw = -PI * 0.5   # facing plan +Y: the party wall
	p.pitch = 0.0
	p._apply_look()
	Input.action_press("range")
	await frames(30)
	check(p.range_info.get("ok", false) and not p.range_info.get("mismatch", true), "party wall matches the plan: %s" % str(p.range_info))
	# stairs: walk up from the ground floor
	Input.action_release("range")
	# every hidden wall
	var order := []
	for i in b.anomalies.size():
		if not b.anomalies[i].final:
			order.append(i)
	order.append(b.anomalies.size() - 1)
	for i in order:
		var a: Dictionary = b.anomalies[i]
		if a.final:
			await frames(30)
			check(b.growth[b.growth.size() - 1].visible, "the last rooftop room has appeared")
		var c: Vector3 = a.center
		var spot := _find_spot(i, c)
		check(spot != Vector3.INF, "found a place to stand in front of anomaly %d (floor %d type %d)" % [i, a.floor, a.type])
		if spot == Vector3.INF:
			continue
		p.global_position = spot
		p.velocity = Vector3.ZERO
		var look := c - (spot + Vector3(0, 1.6, 0))
		p.yaw = atan2(-look.x, -look.z)
		p.pitch = 0.0
		p._apply_look()
		Input.action_press("range")
		await frames(20)
		check(p.range_info.get("mismatch", false), "rangefinder flags anomaly %d: %s" % [i, str(p.range_info)])
		p.use()
		Input.action_release("range")
		await create_timer(2.2).timeout
		check(a.cleared, "anomaly %d cleared" % i)
		if not a.final:
			check(b.growth_shown >= b.cleared_count, "rooftop grew to %d" % b.growth_shown)
	check(b.finished, "ending started")
	await create_timer(3.0).timeout
	check(b.dawn > 0.1, "dawn rising (%.2f)" % b.dawn)
	# doors: the 2F gate should be open now
	var g2_open := false
	for d in b.doors:
		if d.gate and d.lock == 1:
			g2_open = d.open
	check(g2_open, "2F stair gate opened")
	print("FAILS: ", fails)
	quit(1 if fails > 0 else 0)

func _find_spot(idx: int, c: Vector3) -> Vector3:
	var space := p.get_world_3d().direct_space_state
	for dist in [1.4, 1.0, 1.8, 0.7]:
		for dir in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
			var eye: Vector3 = c + dir * dist
			eye.y = c.y + 0.3
			var q := PhysicsRayQueryParameters3D.create(eye, c, 2)
			var h := space.intersect_ray(q)
			if h.is_empty() or not h.collider.has_meta("anomaly") or h.collider.get_meta("anomaly") != idx:
				continue
			var down := PhysicsRayQueryParameters3D.create(eye, eye - Vector3(0, 2.6, 0), 1)
			var fh := space.intersect_ray(down)
			if fh.is_empty():
				continue
			# not inside furniture: something at chest height?
			var chest := PhysicsRayQueryParameters3D.create(fh.position + Vector3(0, 1.0, 0), fh.position + Vector3(0, 0.05, 0), 1)
			var ch := space.intersect_ray(chest)
			if not ch.is_empty() and ch.position.y > fh.position.y + 0.1:
				continue
			return fh.position + Vector3(0, 0.05, 0)
	return Vector3.INF
