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
					p.open()
					await frames(3)
					print("  %-12s [%s] -> %s" % [it.name, hint, main.hud.msg_label.text.replace("\n", " ")])
				break
		tried += 1
		if done:
			ok += 1
	var fails := 0
	for k in kinds:
		if not reached.has(k):
			print("  NEVER %-12s (%d placed)" % [k, kinds[k]])
			fails += 1
	print("reached %d / %d" % [ok, tried])
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
