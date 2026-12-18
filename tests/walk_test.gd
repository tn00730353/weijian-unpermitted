extends SceneTree
## Nowhere you can walk into and not walk out of again.
## 1. Round trips that matter: the arcade to the road and back, the arcade to the stair foot and back,
##    up the first flight to the 2F landing and down again.
## 2. A search over the street, the arcade, the stairwell and every flat: from each open spot the
##    surveyor walks a few steps in four directions; wherever that took him down a ledge or a step,
##    he has to be able to walk straight back. Spots he can't leave at all are reported too.
## Run with: --fixed-fps 60 -s tests/walk_test.gd   (fixed fps: as fast as the machine can, same physics)

var main: Node
var b: Node3D
var p: CharacterBody3D
var fails := 0
var space: PhysicsDirectSpaceState3D
var probe := CapsuleShape3D.new()

func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func hflat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

## Put him somewhere, facing yaw; true if he stands on a floor there.
func put(pos: Vector3, yaw: float = 0.0) -> bool:
	p.frozen = false
	p.touch_move = Vector2.ZERO
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.yaw = yaw
	p._apply_look()
	p.snap()
	await frames(6)
	return p.is_on_floor() and absf(p.global_position.y - pos.y) < 0.4

## Walk toward a point for up to `secs`; true once within `tol` m of it (horizontally).
func walk_to(target: Vector3, secs: float, tol: float = 0.35) -> bool:
	var n := int(secs * 60.0)
	var last := p.global_position
	var still := 0
	for i in n:
		p.frozen = false
		var d := hflat(target - p.global_position)
		if d.length() < tol:
			p.touch_move = Vector2.ZERO
			return true
		# like a player: stuck against something low for a moment, jump
		if hflat(p.global_position - last).length() < 0.004:
			still += 1
			if still > 15 and p.is_on_floor():
				p.jump()
				still = 0
		else:
			still = 0
		last = p.global_position
		p.yaw = atan2(-d.x, -d.y)
		p._apply_look()
		p.touch_move = Vector2(0, -1)
		await physics_frame
	p.touch_move = Vector2.ZERO
	return hflat(target - p.global_position).length() < tol

## Walk straight on along yaw for secs; returns the lowest height reached on the way.
func walk_dir(yaw: float, secs: float) -> float:
	var low := p.global_position.y
	for i in int(secs * 60.0):
		p.frozen = false
		p.yaw = yaw
		p._apply_look()
		p.touch_move = Vector2(0, -1)
		await physics_frame
		low = minf(low, p.global_position.y)
	p.touch_move = Vector2.ZERO
	await frames(3)
	return low

func free_spot(pos: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = probe
	q.transform = Transform3D(Basis(), pos + Vector3(0, 0.95, 0))
	q.collision_mask = 1 | 2
	return space.intersect_shape(q, 1).is_empty()

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	b = main.building
	p = main.player
	main.hud._start()
	main.hud.title_layer.hide()
	probe.radius = 0.27
	probe.height = 1.6
	space = b.get_world_3d().direct_space_state
	if b.scares:
		b.scares.set_process(false)
		b.scares.set_physics_process(false)
	Engine.max_fps = 0                  # the game's frame cap would make this test sleep
	await frames(10)

	# --- 1. the round trips -----------------------------------------------------------
	var arcade: Vector3 = b.G(150, -60, 2)
	var road: Vector3 = b.G(-200, -60, -13)
	var foot: Vector3 = b.G(360, 60, 2)
	var land2: Vector3 = b.landing(1)
	check(await put(arcade, PI), "stands in the arcade")
	check(await walk_to(road, 6.0), "walks off the arcade onto the road")
	check(await walk_to(arcade, 6.0), "walks back up the kerb into the arcade")
	check(await walk_to(foot, 6.0), "walks into the stairwell")
	check(await walk_to(arcade, 6.0), "walks out of the stairwell into the arcade")
	check(await walk_to(b.G(-30, 530, -13), 8.0), "steps down to the road beside the scooters")
	check(await walk_to(b.G(150, 530, 2), 6.0), "and back up under the arcade")
	await put(foot, 0.0)
	# up the first flight: in along x, up to the mid landing, round, up to 2F
	var ok := await walk_to(b.G(420, -80, 5), 5.0)
	ok = ok and await walk_to(b.G(750, -80, 160), 8.0)
	ok = ok and await walk_to(b.G(750, 80, 160), 4.0)
	ok = ok and await walk_to(b.G(380, 80, 315), 8.0)
	check(ok, "climbs the stairs to 2F (now %s)" % str(p.global_position))
	ok = await walk_to(b.G(750, 80, 160), 8.0)
	ok = ok and await walk_to(b.G(750, -80, 160), 4.0)
	ok = ok and await walk_to(b.G(380, -80, 5), 8.0)
	ok = ok and await walk_to(foot, 4.0)
	check(ok, "and back down to the stair foot (now %s)" % str(p.global_position))

	# --- 2. the search ------------------------------------------------------------------
	var spots := []
	# street, kerb and arcade, both sides of the entrance
	for x in range(-240, 300, 90):
		for y in range(-760, 761, 110):
			spots.append(Vector3(x, y, 0.0 if x >= 0 else -15.0))
	# the stairwell ground floor
	for x in range(310, 800, 60):
		for y in [-110, -60, 60, 110]:
			spots.append(Vector3(x, y, 0.0))
	# every flat on every floor, and the roof
	for f in range(1, b.floors + 1):
		for x in range(330, 1780, 160):
			for y in range(-560, 561, 140):
				spots.append(Vector3(x, y, f * b.FH))
	var tried := 0
	var stuck := []
	var oneway := []
	for sp in spots:
		var base: Vector3 = sp
		# find the floor under the spot (something may stand there)
		var top: Vector3 = b.G(base.x, base.y, base.z + 60)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top - Vector3(0, 1.2, 0), 1 | 2))
		if hit.is_empty():
			continue
		var start: Vector3 = hit.position + Vector3(0, 0.03, 0)
		if not free_spot(start):
			continue
		if not await put(start):
			continue
		start = p.global_position
		tried += 1
		var moved_any := false
		for k in 4:
			var yaw := k * PI * 0.5 + 0.4
			if not await put(start, yaw):
				break
			var low := await walk_dir(yaw, 0.7)
			var end := p.global_position
			var dist := hflat(end - start).length()
			if dist > 0.12:
				moved_any = true
			if p.global_position.y < start.y - 3.0:
				continue   # fell off the roof or into the light well: respawn handles that
			# came down a ledge or a step on the way? then he must be able to walk straight back
			# (a drop of more than a jump's height is a fall taken on purpose: off a bed, down a light well)
			if start.y - low > 0.06 and start.y - low < 0.6 and dist > 0.3:
				var back := await walk_to(start, 3.5, 0.4)
				if not back and absf(p.global_position.y - start.y) > 0.06:
					oneway.append("%s -> %s" % [str(start.snapped(Vector3.ONE * 0.01)), str(end.snapped(Vector3.ONE * 0.01))])
		if not moved_any:
			stuck.append(str(start.snapped(Vector3.ONE * 0.01)))
	for s in oneway:
		print("  ONE-WAY ", s)
	for s in stuck:
		print("  STUCK   ", s)
	check(tried > 120, "searched %d spots" % tried)
	check(oneway.is_empty(), "no one-way drops (%d)" % oneway.size())
	check(stuck.is_empty(), "no spot he can't walk out of (%d)" % stuck.size())
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
