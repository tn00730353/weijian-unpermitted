extends SceneTree
## Close-ups of small props in the level: slippers by the 2F doors, a door lock, the living-room
## altar, a locked gate's padlock (SHOT_DIR=..., under xvfb). Lit by a lamp at the camera.
func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	main.hud.title_layer.hide()
	main.hud.hide()
	var b = main.building
	main.player.global_position = b.landing(1)
	main.player.snap()
	for i in 20:
		await process_frame
	var cam := Camera3D.new()
	cam.fov = 40
	cam.near = 0.02
	cam.cull_mask &= ~(1 << 17)   # not the first-person hands, which hang wherever the player stands
	root.add_child(cam)
	cam.current = true
	var lamp := OmniLight3D.new()
	lamp.omni_range = 9.0
	lamp.light_energy = 1.6
	lamp.shadow_enabled = true
	cam.add_child(lamp)
	lamp.position = Vector3(0.15, 0.2, 0)
	var z: float = b.FH
	var views := {
		"slippers": [b.G(300, -60, z + 70), b.G(350, -110, z)],
		"slippers2": [b.G(300, 60, z + 70), b.G(350, 110, z)],
		"door_lock": [b.G(395, -105, z + 125), b.G(382, -158, z + 105)],
		"door_lock_in": [b.G(395, -215, z + 125), b.G(382, -158, z + 105)],
		"altar": [b.G(360, b.UY(1, 290), z + 160), b.G(360, b.UY(1, 400), z + 95)],
		"gate": [b.G(450, -50, z + 125), b.G(402, -80, z + 98)],
		"toilet": [b.G(1120, b.UY(1, 300), z + 150), b.G(1205, b.UY(1, 400), z + 40)],
		"tub": [b.G(1150, b.UY(1, 330), z + 160), b.G(1055, b.UY(1, 350), z + 30)],
		"basin": [b.G(1130, b.UY(1, 230), z + 150), b.G(1210, b.UY(1, 158), z + 85)],
		"bed": [b.G(680, b.UY(1, 250), z + 150), b.G(890, b.UY(1, 395), z + 40)],
		"bedpillow": [b.G(760, b.UY(1, 300), z + 110), b.G(960, b.UY(1, 395), z + 45)],
		"bed2": [b.G(1500, b.UY(-1, 260), z + 140), b.G(1670, b.UY(-1, 395), z + 40)],
	}
	var rz0: float = b.floors * b.FH
	views["roof_a"] = [b.G(200, b.UY(-1, 300), rz0 + 170), b.G(500, b.UY(-1, 400), rz0)]
	views["roof_b"] = [b.G(200, b.UY(1, 250), rz0 + 170), b.G(600, b.UY(1, 330), rz0 + 40)]
	views["roof_shack"] = [b.G(420, b.UY(1, 200), rz0 + 160), b.G(600, b.UY(1, 190), rz0 + 100)]
	views["roof_growth"] = [b.G(700, b.UY(-1, 430), rz0 + 170), b.G(950, b.UY(-1, 290), rz0 + 100)]
	views["meter"] = [b.G(170, -60, 165), b.G(285, -110, 155)]
	views["meter_far"] = [b.G(60, 60, 170), b.G(290, -110, 140)]
	views["roof_line"] = [b.G(330, b.UY(1, 300), rz0 + 150), b.G(330, b.UY(1, 120), rz0 + 140)]
	for f in [1, 2, 3]:
		for sd in [-1, 1]:
			var zz: float = f * b.FH
			views["flat_%d_%d" % [f, sd]] = [b.G(560, b.UY(sd, 120), zz + 165), b.G(60, b.UY(sd, 330), zz + 90)]
			views["dine_%d_%d" % [f, sd]] = [b.G(40, b.UY(sd, 90), zz + 165), b.G(520, b.UY(sd, 330), zz + 40)]
			views["room_%d_%d" % [f, sd]] = [b.G(990, b.UY(sd, 250), zz + 175), b.G(640, b.UY(sd, 420), zz + 20)]
			views["back_%d_%d" % [f, sd]] = [b.G(1785, b.UY(sd, 250), zz + 175), b.G(1530, b.UY(sd, 430), zz + 20)]
			views["tv_%d_%d" % [f, sd]] = [b.G(185, b.UY(sd, 230), zz + 140), b.G(182, b.UY(sd, 35), zz + 90)]
			views["rack_%d_%d" % [f, sd]] = [b.G(300, b.UY(sd, 260), zz + 150), b.G(530, b.UY(sd, 405), zz + 110)]
			views["kit_%d_%d" % [f, sd]] = [b.G(1275, b.UY(sd, 290), zz + 170), b.G(1460, b.UY(sd, 430), zz + 60)]
	# the toilet all the way round, on both sides of the building, from standing and crouching height
	for sd in [-1, 1]:
		var tc: Vector3 = b.G(1205, b.UY(sd, b.UW - 45.0), z + 35)
		for k in 6:
			var a := -PI * 0.5 + PI * (k / 5.0)
			var out_dir: Vector3 = (b.G(1205, b.UY(sd, 0.0), z) - b.G(1205, b.UY(sd, b.UW), z)).normalized()
			var side := Vector3(1, 0, 0)
			var d := (out_dir * cos(a) + side * sin(a)).normalized()
			views["toilet_%s_%d" % ["A" if sd < 0 else "B", k]] = [tc + d * 0.95 + Vector3.UP * (1.25 if k % 2 == 0 else 0.55), tc]
	if OS.get_environment("GROWTH_ON") != "":
		for m in b.growth:
			b._set_growth(m, true)
		var rzz: float = b.floors * b.FH
		for k in b.growth_rects.size():
			var g: Array = b.growth_rects[k]
			var mid: float = (g[0] + g[1]) * 0.5
			views["growth_door_%d" % k] = [b.G(mid - 60, b.UY(g[4], g[3] + 110), rzz + 160), b.G(mid, b.UY(g[4], g[3]), rzz + 100)]
		var g0: Array = b.growth_rects[0]
		views["growth_walk"] = [b.G(g0[0] - 60, b.UY(g0[4], g0[3] + 60), rzz + 165), b.G(b.DEPTH - 60, b.UY(g0[4], g0[3] + 20), rzz + 110)]
	if OS.get_environment("TV_ON") != "":
		for tv in b.eggs.tv_sets:
			b.eggs._tv_power(tv, true)
			(tv.mat as ShaderMaterial).set_shader_parameter("snow", 0.12)
	var out := OS.get_environment("SHOT_DIR")
	var only := OS.get_environment("ONLY")
	for k in views:
		if only != "" and not str(k).begins_with(only.split(",")[0]) and not (only.find(",") > 0 and str(k).begins_with(only.split(",")[1])):
			continue
		cam.look_at_from_position(views[k][0], views[k][1])
		for i in 10:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [out, k])
	quit(0)
