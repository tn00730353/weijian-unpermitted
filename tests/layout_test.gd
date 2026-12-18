extends SceneTree
## Nothing out of place: every imported prop stands on something and stays out of the walls;
## every parked scooter has both wheels on the ground. Then the folk-horror events run once.

var main: Node
var b: Node3D
var p: CharacterBody3D
var fails := 0
var warns := 0

func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	b = main.building
	p = main.player
	main.hud._start()
	await frames(20)
	var space: PhysicsDirectSpaceState3D = b.get_world_3d().direct_space_state
	var floating := 0
	var in_wall := 0
	for e in b.placed_props:
		var bb: AABB = e.bb
		var name: String = e.name
		# resting: a ray from just above the bottom must meet a surface within 4 cm below it
		var c := bb.get_center()
		var hit_any := false
		for off in [Vector3.ZERO, Vector3(bb.size.x * 0.3, 0, 0), Vector3(-bb.size.x * 0.3, 0, 0), Vector3(0, 0, bb.size.z * 0.3), Vector3(0, 0, -bb.size.z * 0.3)]:
			var from: Vector3 = Vector3(c.x, bb.position.y + 0.01, c.z) + off
			var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 0.05, 0), 1 | 2)
			if not space.intersect_ray(q).is_empty():
				hit_any = true
				break
		if not hit_any:
			# or it sits on another prop (fruit on a plate, the top apple on the others)
			var foot := AABB(Vector3(bb.position.x + bb.size.x * 0.25, bb.position.y - 0.03, bb.position.z + bb.size.z * 0.25),
				Vector3(bb.size.x * 0.5, 0.04, bb.size.z * 0.5))
			for o in b.placed_props:
				if o != e and (o.bb as AABB).intersects(foot) and (o.bb as AABB).position.y < bb.position.y - 0.005:
					hit_any = true
					break
		if not hit_any:
			# or it hangs: a ray from just under its top meets the ceiling within 4 cm above
			for off in [Vector3.ZERO, Vector3(bb.size.x * 0.2, 0, 0), Vector3(0, 0, bb.size.z * 0.2)]:
				var top: Vector3 = Vector3(c.x, bb.end.y - 0.01, c.z) + off
				var uq := PhysicsRayQueryParameters3D.create(top, top + Vector3(0, 0.05, 0), 1 | 2)
				if not space.intersect_ray(uq).is_empty():
					hit_any = true
					break
		if not hit_any:
			floating += 1
			print("  FLOAT %s at %s (bottom %.2f)" % [name, str(c), bb.position.y])
		# walls: the prop's box, 4 cm in from every side, must not cut into a wall
		var shape := BoxShape3D.new()
		shape.size = (bb.size - Vector3(0.08, 0.08, 0.08)).max(Vector3(0.01, 0.01, 0.01))
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = shape
		sq.transform = Transform3D(Basis(), c + Vector3(0, 0.02, 0))
		sq.collision_mask = 2
		var hits := space.intersect_shape(sq, 4)
		if not hits.is_empty():
			in_wall += 1
			print("  WALL  %s at %s size %s" % [name, str(c), str(bb.size)])
	check(floating == 0, "%d props, none floating (%d)" % [b.placed_props.size(), floating])
	check(in_wall == 0, "no prop cuts into a wall (%d)" % in_wall)
	# scooters: wheels on the ground
	var Scooter = load("res://scripts/scooter.gd")
	var sc := 0
	var bad := 0
	for n in b.get_children():
		if n is MeshInstance3D and (n as MeshInstance3D).mesh and Scooter._meshes.values().has((n as MeshInstance3D).mesh):
			sc += 1
			var mi := n as MeshInstance3D
			# where each tyre meets the road, in the scooter's own frame (plan cm -> local m)
			for fx in [-62.0, 66.0]:
				var contact: Vector3 = mi.global_transform * Scooter.P(fx, 0, 0)
				var q := PhysicsRayQueryParameters3D.create(contact + Vector3(0, 0.03, 0), contact - Vector3(0, 0.3, 0), 1)
				q.exclude = []
				var h := space.intersect_ray(q)
				var gap: float = 9.0 if h.is_empty() else contact.y - (h.position as Vector3).y
				if absf(gap) > 0.025:
					bad += 1
					print("  SCOOTER wheel off the ground at %s (gap %.3f m)" % [str(contact), gap])
	check(sc > 0 and bad == 0, "%d scooters, all on the ground (%d off)" % [sc, bad])

	# --- the folk-horror events ---------------------------------------------------------
	var s = b.scares
	check(s != null and s.envelope != null, "red envelope is on the 2F floor")
	# walk onto 3F: the blackout, then 4F: phone and paper effigies
	p.global_position = b.landing(2)
	p.snap()
	await frames(9 * 60)
	check(s.done.has("blackout"), "3F blackout happened")
	p.global_position = b.landing(3)
	p.snap()
	await frames(6 * 60)
	check(s.done.has("phone") and s.effigies.size() == 2, "4F phone and the paper effigies")
	for e in s.effigies:
		var bn: Node3D = e[0]
		var q := PhysicsRayQueryParameters3D.create(bn.global_position + Vector3(0, 0.05, 0), bn.global_position - Vector3(0, 0.1, 0), 1)
		check(not space.intersect_ray(q).is_empty(), "effigy stands on the floor at %s" % str(bn.global_position))
	# moon blocks at an altar
	var altars := b.find_children("*", "StaticBody3D", true, false).filter(func(n): return n.has_meta("scare") and n.get_meta("scare") == "shrine")
	check(altars.size() > 0, "%d altars can be asked" % altars.size())
	if altars.size() > 0:
		var r: Variant = b.interact(altars[0])
		check(r is String and "筊" in r, "擲筊 gives an answer: %s" % str(r).replace("\n", " "))
	# last: picking up the envelope is BE-1 《入贅》
	if s and s.envelope:
		var msg1: Variant = b.interact(s.envelope)
		var msg2: Variant = b.interact(s.envelope)
		check(msg1 is String and "紅包" in msg1, "first touch warns about the envelope")
		check(s.took_envelope and msg2 is String and msg2 != "", "second touch picks it up")
		await frames(10)
		check(b.eggs.ending == "BE1" and p.frozen, "picking it up starts 《入贅》")
	check(s.unease > 0.0, "unease rises (%.2f)" % s.unease)
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
