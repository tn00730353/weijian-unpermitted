extends SceneTree
## Photographs the old man of the altar portrait: head and shoulders in a dark jacket, grey hair (the MakeHuman model, tools/make_person.py),
## soft studio light against a plain backdrop. tools/make_portrait.py turns it into the aged,
## mosaicked 遺照 texture. Run under xvfb with --resolution 512x660; OUT=path.png.

func _initialize() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.56, 0.58)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.62)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	w.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.45, -0.55, 0)
	key.light_energy = 1.5
	key.shadow_enabled = true
	w.add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.9, 1.7, -1.4)
	fill.omni_range = 5.0
	fill.light_energy = 0.6
	w.add_child(fill)
	var me := Node3D.new()
	w.add_child(me)
	var person: GDScript = load("res://scripts/person.gd")
	person.build(me, 1, "elder")
	var eyes: Vector3 = person._v(person.points("elder")["eyes"])
	var cam := Camera3D.new()
	cam.fov = 15.5
	w.add_child(cam)
	cam.current = true
	cam.look_at_from_position(Vector3(0.0, eyes.y + 0.02, -1.45), Vector3(0, eyes.y - 0.07, 0))
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("OUT"))
	quit(0)
