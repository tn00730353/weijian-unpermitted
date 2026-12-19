extends SceneTree
## Pictures of the woman in red (scripts/ghost.gd) lit by a torch from the camera: far down a
## corridor, mid-way, and right in your face. SHOT_DIR=..., under xvfb.
func _initialize() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.01, 0.01, 0.012)
	env.environment.ambient_light_color = Color(0.2, 0.22, 0.25)
	env.environment.ambient_light_energy = 0.15
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	w.add_child(env)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(10, 20)
	floor_.mesh = pm
	w.add_child(floor_)
	var g: GDScript = load("res://scripts/ghost.gd")
	var her: Node3D = g.build(w, 1)
	var cam := Camera3D.new()
	cam.fov = 70
	w.add_child(cam)
	cam.current = true
	var torch := SpotLight3D.new()
	torch.light_energy = 5.5
	torch.spot_range = 20
	torch.spot_angle = 24
	torch.shadow_enabled = true
	cam.add_child(torch)
	torch.position = Vector3(0.18, -0.16, -0.05)
	var out := OS.get_environment("SHOT_DIR")
	her.rotation.y = PI
	for i in 3:
		await process_frame
	for v in [["far", 6.0, 0.0], ["mid", 2.6, 0.0], ["close", 0.0, 0.0], ["side", 2.2, 1.3]]:
		var f: Vector3 = g.face(her)
		var at := Vector3(v[2], 1.6, -float(v[1]) if v[1] > 0.0 else 0.0)
		g.bow(her, v[0] != "close")
		g.light_face(her, 2.2 if v[0] == "close" else 0.0)
		f = g.face(her)
		if v[0] == "close":
			at = f + Vector3(0.05, 0.03, 0.55)
		her.rotation.y = PI
		cam.look_at_from_position(Vector3(at.x, at.y, at.z if v[0] == "close" else float(v[1])), f if v[0] != "far" else Vector3(0, 1.3, 0))
		for i in 6:
			await process_frame
		root.get_texture().get_image().save_png("%s/ghost_%s.png" % [out, v[0]])
	quit(0)
