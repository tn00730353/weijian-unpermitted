extends SceneTree
## A picture of the 2F peephole eye (SHOT_DIR=..., under xvfb).
func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	main.hud.title_layer.hide()
	main.player.global_position = main.building.landing(1)
	main.player.snap()
	for i in 30:
		await process_frame
	main.building.eggs._start_peephole()
	var out := OS.get_environment("SHOT_DIR")
	for at in [3.6, 4.6, 5.6]:
		while main.building.eggs._peep_t < at and main.building.eggs._peep_t >= 0.0:
			await process_frame
		root.get_texture().get_image().save_png("%s/eye_%.1f.png" % [out, at])
	quit(0)
