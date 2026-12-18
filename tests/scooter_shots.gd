extends SceneTree
## Close-up pictures of one scooter (and its helmet) from four sides. SHOT_DIR=... under xvfb.

func _initialize() -> void:
	var out := OS.get_environment("SHOT_DIR")
	var root3 := Node3D.new()
	root.add_child(root3)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.33, 0.35)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.62)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	root3.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	root3.add_child(sun)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(8, 8)
	floor.mesh = pm
	root3.add_child(floor)
	var Sc = load("res://scripts/scooter.gd")
	var paint := int(OS.get_environment("PAINT")) if OS.get_environment("PAINT") != "" else 3
	var mi: MeshInstance3D = Sc.place(root3, Vector3.ZERO, 1.0, paint, false)
	var rng := RandomNumberGenerator.new()
	Sc.place_helmet(mi, int(OS.get_environment("HELMET")) if OS.get_environment("HELMET") != "" else 0, OS.get_environment("HANG") == "", rng)
	var cam := Camera3D.new()
	cam.fov = 28
	root3.add_child(cam)
	cam.current = true
	var views := {"side_r": Vector3(3.6, 0.8, 0), "side_l": Vector3(-3.6, 0.8, 0), "front3q": Vector3(2.2, 1.3, -2.6), "rear3q": Vector3(-2.2, 1.5, 2.6), "top": Vector3(0.6, 3.6, 0.3), "helmet": Vector3(0.9, 1.25, 0.9), "helmet_b": Vector3(-0.9, 1.15, -0.3), "helmet_s": Vector3(0.05, 1.0, 1.4)}
	for k in views:
		cam.look_at_from_position(views[k], Vector3(0, 0.88, 0.45) if k.begins_with("helmet") else Vector3(0, 0.55, 0))
		for i in 8:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [out, k])
	quit(0)
