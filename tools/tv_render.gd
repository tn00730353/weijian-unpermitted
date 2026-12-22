extends SceneTree
## Films the two pieces of television that are made in the game itself: the security camera on the
## 4F corridor (the inspector with his back to it; the woman in red nearer in every picture) and
## her face. Run under xvfb at 512x384 with OUT=dir; tools/make_tv.py cuts the pictures together.
func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start(); main.hud.title_layer.hide(); main.hud.hide()
	var out := OS.get_environment("OUT")
	var b = main.building
	var p = main.player
	p.frozen = true
	var z: float = 3 * b.FH
	var G: GDScript = load("res://scripts/ghost.gd")
	p.global_position = b.G(1000, b.UY(1, 64), z + 2); p.snap()
	p.yaw = PI; p.pitch = -0.1; p._apply_look()
	p.yaw = 0.0; p._apply_look()
	p.hands.hide()
	p.flashlight_on = true
	var cam := Camera3D.new()
	cam.fov = 66
	cam.cull_mask = (1 << 20) - 1
	root.add_child(cam)
	cam.look_at_from_position(b.G(640, b.UY(1, 100), z + 262), b.G(1250, b.UY(1, 62), z + 70))
	cam.make_current()
	var lamp := OmniLight3D.new()
	lamp.light_energy = 0.9
	lamp.omni_range = 7.0
	lamp.set_meta("free", true)
	root.add_child(lamp)
	lamp.global_position = b.G(860, b.UY(1, 66), z + 250)
	var lamp2 := lamp.duplicate() as OmniLight3D
	root.add_child(lamp2)
	lamp2.light_energy = 0.7
	lamp2.global_position = b.G(1450, b.UY(1, 66), z + 250)
	var her: Node3D = G.build(main, 1)
	var far := [0.0, 1690.0, 1690.0, 1540.0, 1390.0, 1250.0, 1130.0, 1062.0]
	for i in 8:
		her.visible = i > 0
		if i > 0:
			her.global_position = b.G(far[i], b.UY(1, 66 + (i % 3) * 5), z + 2)
			her.rotation.y = 0.0
			G.bow(her, i < 7)
		for k in 20 if i == 0 else 8:
			await process_frame
		root.get_texture().get_image().save_png("%s/tv5_%d.png" % [out, i])
	# the face: the torch from below, right at the glass
	her.global_position = b.G(1130, b.UY(1, 66), z + 2)
	G.bow(her, false)
	G.light_face(her, 1.4)
	for k in 3:
		await process_frame
	var f: Vector3 = G.face(her)
	var fwd := (cam.global_position - f)
	fwd.y = 0
	fwd = -her.global_basis.z
	cam.fov = 40
	for i in 4:
		cam.look_at_from_position(f + fwd * (0.62 - 0.07 * i) + Vector3(0.012 * (i % 2), -0.03, 0), f + Vector3(0.006 * i, 0.0, 0), Vector3(0.05 * (i % 2) - 0.02, 1, 0).normalized())
		for k in 4:
			await process_frame
		root.get_texture().get_image().save_png("%s/tv7_%d.png" % [out, i])
	quit(0)
