extends SceneTree
func _initialize() -> void:
	root.transparent_bg = true
	root.msaa_3d = Viewport.MSAA_4X
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0, 0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.2, 0.16)
	env.environment.ambient_light_energy = 0.12
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	w.add_child(env)
	var g: GDScript = load("res://scripts/ghost.gd")
	var her: Node3D = g.build(w, 1)
	var cam := Camera3D.new()
	cam.fov = 17
	w.add_child(cam)
	cam.current = true
	for i in 3:
		await process_frame
	var out := OS.get_environment("SHOT_DIR")
	g.bow(her, true)
	var n := 0
	for ang in [-0.5]:
		her.rotation = Vector3(0, PI + ang, 0)
		for i in 4:
			await process_frame
		var f: Vector3 = g.face(her)
		cam.look_at_from_position(Vector3(f.x, f.y - 0.02, 2.2), Vector3(f.x, f.y - 0.06, 0))
		for c in w.get_children():
			if c is Light3D:
				c.free()
		var a := SpotLight3D.new()
		a.light_color = Color(0.95, 0.97, 1.0)
		a.light_energy = 5.0
		a.light_size = 0.2
		a.spot_range = 6
		a.spot_angle = 26
		a.shadow_enabled = true
		w.add_child(a)
		a.look_at_from_position(f + Vector3(-0.55, 0.75, 1.5), f)
		for side in [-1.0, 1.0]:
			var b := OmniLight3D.new()
			b.light_color = Color(1.0, 0.14, 0.06)
			b.light_energy = 1.6
			b.omni_range = 4
			w.add_child(b)
			b.position = f + Vector3(side * 0.55, 0.15, -0.75)
		for i in 5:
			await process_frame
		root.get_texture().get_image().save_png("%s/her.png" % out)
		n += 1
	quit(0)
