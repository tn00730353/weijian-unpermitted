extends SceneTree
## Every easter egg and scare, the way a person reaches it: find a spot to stand within arm's
## reach, check the capsule fits there, aim at the thing and press 互動 (the real ray), and say
## what came back. With SHOT_DIR set (under xvfb) a picture of what the player sees at each one.

var main: Node
var b: Node3D
var p: CharacterBody3D
var fails := 0
var _blockers := {}

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _shape_center(n: Node) -> Vector3:
	for c in n.get_children():
		if c is CollisionShape3D:
			return (c as CollisionShape3D).global_position
	return (n as Node3D).global_position

func _fits(space: PhysicsDirectSpaceState3D, foot: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.27
	cap.height = 1.6
	q.shape = cap
	q.transform = Transform3D(Basis(), foot + Vector3.UP * 0.9)
	q.collision_mask = 1 | 2
	return space.intersect_shape(q, 1).is_empty()

func _floor_below(space: PhysicsDirectSpaceState3D, at: Vector3) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 2.6, 1 | 2)
	var h := space.intersect_ray(q)
	if h.is_empty() or h.normal.y < 0.7:
		return null
	return h.position

## The best place to stand: on a floor, the body fits, the ray from the eye hits the thing first.
func _spot(space: PhysicsDirectSpaceState3D, body: Node, c: Vector3) -> Variant:
	var best: Variant = null
	var best_d := 99.0
	for r in [0.75, 0.95, 1.2, 1.45, 1.7]:
		for k in 24:
			var a := TAU * k / 24.0
			var probe := Vector3(c.x + cos(a) * r, c.y, c.z + sin(a) * r)
			var f: Variant = _floor_below(space, probe)
			if f == null:
				continue
			var foot: Vector3 = f
			if c.y - foot.y > 2.3 or c.y - foot.y < -0.3:
				continue
			if not _fits(space, foot):
				continue
			for eye in [1.6, 1.05]:
				var e: Vector3 = foot + Vector3.UP * eye
				if e.distance_to(c) > 2.1:
					continue
				var q := PhysicsRayQueryParameters3D.create(e, c + (c - e).normalized() * 0.05, 1 | 2)
				var h := space.intersect_ray(q)
				if eye > 1.5 and not h.is_empty() and h.collider != body:
					var nm: String = str(h.collider.name) + "/" + str(h.collider.get_parent().name) + str(h.collider.get_meta("egg", h.collider.get_meta("scare", "")))
					_blockers[nm] = _blockers.get(nm, 0) + 1
				if not h.is_empty() and h.collider == body:
					var d: float = e.distance_to(c) + (5.0 if eye < 1.5 else 0.0)
					if d < best_d:
						best_d = d
						best = [foot, eye]
	return best

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	b = main.building
	p = main.player
	p.frozen = false
	await frames(20)
	# the save files this test writes are not the player's
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	var out := OS.get_environment("SHOT_DIR")
	if out != "":
		main.hud.title_layer.hide()
	var space := p.get_world_3d().direct_space_state
	var found := []
	for n in b.find_children("*", "StaticBody3D", true, false):
		var tag := ""
		if n.has_meta("egg"):
			tag = str(n.get_meta("egg"))
		elif n.has_meta("scare"):
			tag = "scare:" + str(n.get_meta("scare"))
		elif n.has_meta("save"):
			tag = "save:%d" % int(n.get_meta("save"))
		if tag != "" and (n as Node3D).is_visible_in_tree() and (n as CollisionObject3D).collision_layer != 0:
			found.append([tag, n])
	print("eggs and scares in the level: %d" % found.size())
	var idx := 0
	for it in found:
		var tag: String = it[0]
		var body: Node = it[1]
		var c := _shape_center(body)
		_blockers.clear()
		var s: Variant = _spot(space, body, c)
		idx += 1
		if s == null:
			print("  FAIL %-16s at %s: nowhere to stand and reach it" % [tag, c])
			fails += 1
			continue
		var foot: Vector3 = s[0]
		var eye: float = s[1]
		if eye < 1.5:
			# nobody crouches to press a button on an altar: it has to work standing
			print("  FAIL %-16s only reachable crouched; standing, the ray hits: %s" % [tag, _blockers])
			fails += 1
		p.crouch_toggled = eye < 1.5
		p.global_position = foot
		p.velocity = Vector3.ZERO
		var d := c - (foot + Vector3.UP * eye)
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		p._apply_look()
		p.snap()
		await frames(30)
		var h: Dictionary = p._ray(2.2, 1 | 2)
		var ok: bool = not h.is_empty() and h.collider == body
		var hint: String = p.use_hint()
		if ok and hint == "":
			print("  FAIL %-16s no 互動 hint while looking at it" % tag)
			fails += 1
		var msg := ""
		if ok:
			msg = str(b.interact(h.collider))
			# the moon blocks are thrown by the hands first (rendered runs): the answer comes later
			while p.hands and p.hands.throwing():
				await process_frame
			if msg == "" and tag == "scare:shrine":
				msg = main.hud.msg_label.text
		print("  %s %-16s stand %s %s [%s] -> %s" % ["ok  " if ok else "FAIL", tag, foot, "crouched" if eye < 1.5 else "", hint, msg.replace("\n", " ")])
		if not ok:
			fails += 1
			print("       ray hit: %s" % (str(h.collider.name) + " " + str(h.collider.get_meta("egg", "")) if not h.is_empty() else "nothing"))
		if out != "":
			await process_frame
			await process_frame
			root.get_texture().get_image().save_png("%s/reach_%02d_%s.png" % [out, idx, tag.replace(":", "_")])
		if b.eggs and b.eggs._paper:
			b.eggs._paper.hide()
		p.frozen = false
		p.crouch_toggled = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
