extends SceneTree
## Pictures of the mirrors with a live reflection: the 2F gift mirror, a bathroom mirror, the roof
## mirror, and the gift mirror once you're cursed (SHOT_DIR=..., under xvfb).
var p
func stand(at: Vector3, look: Vector3) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	var d: Vector3 = look - (at + Vector3.UP * p.EYE)
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p._apply_look()
	p.snap()

func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.hud._start()
	main.hud.title_layer.hide()
	main.hud.hide()
	p = main.player
	var b = main.building
	var e = b.eggs
	var out := OS.get_environment("SHOT_DIR")
	var fh: float = b.FH
	var shots := {
		"mirror_gift": [b.G(750, 30, fh + 155), b.G(750, 147, fh + 155 + 140)],
		"mirror_bath": [b.G(1205, b.UY(1, 250), fh), b.G(1210, b.UY(1, 133), fh + 146)],
		"mirror_roof": [e._roof_mirror_c + Vector3(1.3, -1.5, 0.15), e._roof_mirror_c],
	}
	if p.has_method("toggle_flash"):
		pass
	for k in shots:
		stand(shots[k][0], shots[k][1])
		for i in 40:
			await process_frame
		print(k, " live=", e.mirrors.live_one() != null)
		root.get_texture().get_image().save_png("%s/%s.png" % [out, k])
	e.cursed = true
	stand(shots["mirror_gift"][0], shots["mirror_gift"][1])
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png("%s/mirror_cursed.png" % out)
	quit(0)
