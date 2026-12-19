extends SceneTree
## Portraits of the player's own body (what the mirrors show): full figure front, back, side,
## and the face close up (SHOT_DIR=..., under xvfb).

func _initialize() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.22, 0.23, 0.25)
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.55)
	env.environment.ambient_light_energy = 0.6
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.5, 0)
	sun.light_energy = 1.4
	w.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-1.0, 1.6, -1.5)
	fill.omni_range = 6.0
	fill.light_energy = 0.8
	w.add_child(fill)
	var me := Node3D.new()
	w.add_child(me)
	load("res://scripts/person.gd").build(me, 1)
	var cam := Camera3D.new()
	cam.fov = 40
	w.add_child(cam)
	cam.current = true
	var out := OS.get_environment("SHOT_DIR")
	var views := {
		"person_front": [Vector3(0.9, 1.2, -3.2), Vector3(0, 0.95, 0)],
		"person_back": [Vector3(-0.6, 1.3, 3.2), Vector3(0, 0.95, 0)],
		"person_side": [Vector3(3.2, 1.2, 0), Vector3(0, 0.95, 0)],
		"person_face": [Vector3(0.2, 1.62, -1.1), Vector3(0, 1.6, 0), 16.0],
		"person_face_side": [Vector3(0.75, 1.62, -0.75), Vector3(0, 1.6, 0), 16.0],
		"person_profile": [Vector3(0.55, 1.58, 0.0), Vector3(0, 1.58, 0)],
		"person_hands": [Vector3(0.5, 1.2, -0.9), Vector3(0, 1.0, -0.15)],
	}
	for k in views:
		cam.fov = views[k][2] if views[k].size() > 2 else 40.0
		cam.look_at_from_position(views[k][0], views[k][1])
		for i in 6:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [out, k])
	quit(0)
