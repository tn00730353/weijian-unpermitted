extends SceneTree
## 《拆除完畢》 the way a player gets it: take the newest room down on the roof, then really walk
## down every flight of stairs to the street. The card has to come, and nothing may block the way.
## Run with: --fixed-fps 60 -s tests/ne_walk_test.gd -- --touch

var main: Node
var b: Node3D
var p: CharacterBody3D
var e: Node3D
var fails := 0

func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func hflat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func walk_to(target: Vector3, secs: float, tol: float = 0.35) -> bool:
	var last := p.global_position
	var still := 0
	for i in int(secs * 60.0):
		var d := hflat(target - p.global_position)
		if d.length() < tol:
			p.touch_move = Vector2.ZERO
			return true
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

## What stands in the way: the doors near where he got stuck, and what he stands on.
func _blocker(target: Vector3) -> void:
	for i in b.doors.size():
		var d: Dictionary = b.doors[i]
		if d.hinge.global_position.distance_to(p.global_position) < 3.0:
			print("    door %d open=%s alpha=%.2f lock=%d gate=%s rot=%.1f pos=%s" % [i, d.open, d.alpha, d.lock, d.gate, rad_to_deg(d.hinge.rotation.y), d.hinge.global_position])
	var dn := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 0.5, p.global_position - Vector3.UP, 0xFFFF, [p.get_rid()]))
	print("    under: ", dn.get("collider"), " ", dn.get("position"))

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	b = main.building
	p = main.player
	e = b.eggs
	main.hud._start()
	main.hud.title_layer.hide()
	if b.scares:
		b.scares.set_process(false)
		b.scares.set_physics_process(false)
	Engine.max_fps = 0
	await frames(10)
	for i in b.anomalies.size():
		if not b.anomalies[i].final:
			b.anomalies[i].marked = true      # as the spray does
			b._clear(i)
	await frames(60)
	var fi := -1
	for i in b.anomalies.size():
		if b.anomalies[i].final:
			fi = i
	# on the roof, by the newest room, when it comes down
	p.global_position = b.landing(b.floors)
	p.velocity = Vector3.ZERO
	p.snap()
	await frames(30)
	b.anomalies[fi].marked = true
	b._clear(fi)
	await frames(60 * 8)
	check(e.ending == "NE", "the newest room comes down: NE (%s)" % e.ending)
	check(not p.frozen, "you can move after it comes down")
	if main.hud.touch_ui:
		check(main.hud.touch.visible, "on a phone the stick and buttons stay, to walk down with")
	var rz: float = b.floors * b.FH
	print("  roof start ", p.global_position)
	var ok := true
	for f in range(b.floors, 0, -1):
		var z: float = f * b.FH
		var legs := [b.G(380, 80, z + 5), b.G(750, 80, z - 155), b.G(750, -80, z - 155), b.G(380, -80, z - b.FH + 5)]
		for leg in legs:
			if not await walk_to(leg, 12.0):
				print("  STUCK going to ", leg, " at ", p.global_position, " floor ", f)
				_blocker(leg)
				ok = false
				break
		if not ok:
			break
	check(ok, "walks all the way down from the roof (now %s)" % str(p.global_position))
	var t := 0.0
	while t < 20.0 and not (e._end_box.modulate.a > 0.95):
		await frames(30)
		t += 0.5
	check(e._end_box.modulate.a > 0.95 and e._end_title.text == "《拆除完畢》", "the card comes at the bottom: %s" % e._end_title.text)
	if main.hud.touch_ui:
		check(not main.hud.touch.visible, "the card: the controls go")
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
