extends SceneTree
## What the player's own hands look like: the rangefinder up, the spray can mid-spray, the permit
## drawing held up, and the moon blocks being thrown at an altar (SHOT_DIR=..., under xvfb).

var main: Node
var p: CharacterBody3D

func frames(n: int) -> void:
	for i in n:
		await process_frame

## run with --fixed-fps 30: game time, not wall time
func secs(s: float) -> void:
	for i in int(s * 30.0):
		await process_frame

func shot(name: String) -> void:
	await process_frame
	print("  item=", p.hands._item, " spray_t=", p.hands._spray_t, " fps=", Engine.get_frames_per_second())
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("SHOT_DIR"), name])
	print("shot ", name)

func look(at: Vector3, target: Vector3, eye: float = 1.6) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	var d := target - (at + Vector3.UP * eye)
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p._apply_look()
	p.snap()

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	main.hud.title_layer.hide()
	p = main.player
	p.frozen = false
	var b = main.building
	await frames(10)
	var z: float = b.FH
	look(b.G(250, -40, z), b.G(600, -150, z + 130))
	await secs(0.8)
	await shot("hands_idle")
	main.hud.touch_range = true
	await secs(0.9)
	await shot("hands_range")
	main.hud.touch_range = false
	await secs(0.6)
	p.spray()
	await secs(0.15)
	await shot("hands_spray_shake")
	await secs(0.35)
	await shot("hands_spray")
	await secs(1.2)
	main.hud.toggle_plan()
	await secs(0.9)
	await shot("hands_plan")
	main.hud.touch_range = true
	await secs(0.9)
	await shot("hands_plan_range")
	if OS.get_environment("HANDS_QUICK") != "":
		quit()
		return
	main.hud.touch_range = false
	main.hud.toggle_plan()
	await secs(0.8)
	# 擲筊 at the 2F altar
	var ask: Node3D = null
	for n in b.find_children("*", "StaticBody3D", true, false):
		if n.has_meta("scare") and n.get_meta("scare") == "shrine":
			ask = n
			break
	var c: Vector3 = ask.global_position
	for ch in ask.get_children():
		if ch is CollisionShape3D:
			c = (ch as CollisionShape3D).global_position
	var best := Vector3.ZERO
	var best_eye := 1.6
	var bd := 99.0
	for r in [0.75, 0.95, 1.2]:
		for k in 24:
			var a := TAU * k / 24.0
			var q: Vector3 = c + Vector3(cos(a), 0, sin(a)) * r
			var hit := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 0.3, q + Vector3.DOWN * 2.0, 1 | 2))
			if hit.is_empty() or hit.normal.y < 0.7:
				continue
			var foot: Vector3 = hit.position
			for eh in [1.6, 1.05]:
				var eye: Vector3 = foot + Vector3.UP * eh
				if eye.distance_to(c) > 2.0:
					continue
				var h2 := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, c + (c - eye).normalized() * 0.05, 1 | 2))
				if not h2.is_empty() and h2.collider == ask and eye.distance_to(c) + (5.0 if eh < 1.5 else 0.0) < bd:
					bd = eye.distance_to(c) + (5.0 if eh < 1.5 else 0.0)
					best = foot
					best_eye = eh
	p.crouch_toggled = best_eye < 1.5
	look(best, c, best_eye)
	await secs(1.5)
	look(best, c, best_eye)
	await secs(0.3)
	var hh: Dictionary = p._ray(2.2, 1 | 2)
	print("cam ", p.cam.global_position, " c ", c, " eye ", best_eye, " d ", p.cam.global_position.distance_to(c))
	print("aim: ", best, " hit ", (hh.collider.get_meta("scare", hh.collider.get_meta("egg", hh.collider.name)) if not hh.is_empty() else "nothing"))
	p.open()
	await process_frame
	print("throwing: ", p.hands.throwing())
	for t in [0.4, 1.0, 1.4, 1.6, 1.85, 2.1, 2.4]:
		while p.hands.throwing() and p.hands._jiao_t < t:
			await process_frame
		await shot("hands_jiao_%02d" % int(t * 10))
	await secs(1.5)
	await shot("hands_jiao_end")
	quit(0)
