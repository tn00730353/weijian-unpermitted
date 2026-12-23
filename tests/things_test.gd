extends SceneTree
## Every ordinary thing in the flats answers 互動: stand where a person would, look at it, check
## the hint under the crosshair and press 互動 (player.open, the real path). Prints what each
## kind says; fails if a kind can never be reached or 互動 errors.

var main: Node
var b: Node3D
var p: CharacterBody3D

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _fits(space: PhysicsDirectSpaceState3D, foot: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.27
	cap.height = 1.6
	q.shape = cap
	q.transform = Transform3D(Basis(), foot + Vector3.UP * 0.9)
	q.collision_mask = 1 | 2
	return space.intersect_shape(q, 1).is_empty()

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	b = main.building
	p = main.player
	p.frozen = false
	await frames(20)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	var space := p.get_world_3d().direct_space_state
	var th: Node = b.things
	print("things: %d" % th.items.size())
	var kinds := {}
	var reached := {}
	for it: Dictionary in th.items:
		kinds[it.name] = kinds.get(it.name, 0) + 1
	var tried := 0
	var ok := 0
	var sits := 0
	var read_ok := {}
	var lifts := 0
	var sit_fails: Array = []
	var lift_fails: Array = []
	for it: Dictionary in th.items:
		var bb: AABB = it.bb
		var c := bb.get_center()
		var done := false
		for r in [0.8, 1.1, 1.4]:
			if done:
				break
			for k in 12:
				var a := TAU * k / 12.0
				var probe := Vector3(c.x + cos(a) * (r + bb.size.x * 0.5), minf(c.y + 0.5, bb.position.y + 0.05), c.z + sin(a) * (r + bb.size.z * 0.5))
				var fh := space.intersect_ray(PhysicsRayQueryParameters3D.create(probe, probe + Vector3.DOWN * 3.0, 1 | 2))
				if fh.is_empty() or fh.normal.y < 0.7 or fh.position.y > c.y + 0.3 or c.y - fh.position.y > 2.8:
					continue
				var foot: Vector3 = fh.position
				if not _fits(space, foot):
					continue
				var e := foot + Vector3.UP * 1.6
				if e.distance_to(c) > 2.1:
					continue
				var d := c - e
				var got: Dictionary = th.pick(e, d.normalized(), 2.2, INF)
				var wh := space.intersect_ray(PhysicsRayQueryParameters3D.create(e, c, 1 | 2))
				if not wh.is_empty() and e.distance_to(wh.position) + 0.06 < th._enter(bb, e, d.normalized()):
					continue
				if got.is_empty() or got != it:
					if OS.get_environment("WHY") == it.name:
						print("    %s at %s: picked %s" % [it.name, c, got.get("name", "nothing")])
					continue
				p.global_position = foot
				p.velocity = Vector3.ZERO
				p.yaw = atan2(-d.x, -d.z)
				p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
				p._apply_look()
				p.snap()
				await frames(2)
				var hint: String = p.use_hint()
				if hint == "":
					continue
				done = true
				reached[it.name] = reached.get(it.name, 0) + 1
				if reached[it.name] == 1:
					var act: String = th.KINDS[it.name][1]
					var n0 = it.node
					var t0: Transform3D = n0.global_transform if n0 != null and is_instance_valid(n0) else Transform3D()
					p.open()
					await frames(3)
					print("  %-12s [%s] -> %s" % [it.name, hint, main.hud.msg_label.text.replace("\n", " ")])
					if act == "read" and b.papers.doc != it.doc:
						sit_fails.append("%s: 互動 did not bring it up" % it.doc)
					if act == "sit":
						# 坐到…上 really sits you down, and any move stands you up where you were
						await frames(40)
						var sat: bool = p.seated and p.head.position.y < 1.4 and bb.grow(0.1).has_point(Vector3(p.global_position.x, c.y, p.global_position.z))
						if not sat:
							sit_fails.append("%s: seated=%s eye=%.2f" % [it.name, p.seated, p.head.position.y])
						if p.use_hint() != "站起來":
							sit_fails.append("%s: hint while seated is %s" % [it.name, p.use_hint()])
						p.touch_move = Vector2(0, -1)
						await frames(2)
						p.touch_move = Vector2.ZERO
						await frames(40)
						if p.seated or p.global_position.distance_to(foot) > 0.05 or absf(p.head.position.y - p.EYE) > 0.05:
							sit_fails.append("%s: did not stand up again (%s)" % [it.name, p.global_position])
						sits += 1
					elif act == "lift" and n0 != null and th.can_hold(it):
						# 拿起…來看 brings it up into the right hand, in front of the eyes, then back
						await frames(55)
						var near: float = p.cam.global_position.distance_to(n0.global_transform * (t0.affine_inverse() * c))
						if near > 0.8 or p.hands._item != "thing":
							lift_fails.append("%s: %.2f m from the eyes, hand holds '%s'" % [it.name, near, p.hands._item])
						await frames(200)
						if not th._held.is_empty() or n0.global_transform.origin.distance_to(t0.origin) > 0.002:
							lift_fails.append("%s: not put back" % it.name)
						lifts += 1
				if it.name == "paper":
					read_ok[it.doc] = true
				b.papers.close()
				break
		tried += 1
		if done:
			ok += 1
	var fails := 0
	for k in kinds:
		if not reached.has(k):
			print("  NEVER %-12s (%d placed)" % [k, kinds[k]])
			fails += 1
	for it: Dictionary in th.items:
		if it.name == "paper" and not read_ok.has(it.doc) and not it.doc in b.papers.F35:
			print("  NEVER paper %s" % it.doc)
			fails += 1
	print("reached %d / %d, %d papers" % [ok, tried, read_ok.size()])
	for f in sit_fails + lift_fails:
		print("  FAIL ", f)
	fails += sit_fails.size() + lift_fails.size()
	print("sat down on %d kinds, picked up %d kinds" % [sits, lifts])
	if sits == 0 or lifts == 0:
		fails += 1
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
