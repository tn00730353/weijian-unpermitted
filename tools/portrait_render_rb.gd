extends SceneTree
## Photographs one Microsoft Rocketbox avatar (MIT) for an altar portrait: head and shoulders,
## arms at the sides, soft studio light against a plain backdrop. tools/make_portrait.py turns
## the picture into an aged, mosaicked 遺照. The avatar is not shipped, only the photograph.
## Run under xvfb with --resolution 512x660; RBDIR=res://dir/with/a.fbx (+ body_color.png, ...),
## OUT=path.png, GREY=0..1 (how grey to make the hair).

func _tex(p: String) -> Texture2D:
	return load(p) as Texture2D if ResourceLoader.exists(p) else null

func _initialize() -> void:
	var dir := OS.get_environment("RBDIR")
	var grey := float(OS.get_environment("GREY")) if OS.get_environment("GREY") != "" else 0.0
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
	key.rotation = Vector3(-0.45, -0.55 + PI, 0)
	key.light_energy = 1.5
	key.shadow_enabled = true
	w.add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-0.9, 1.7, 1.4)
	fill.omni_range = 5.0
	fill.light_energy = 0.6
	w.add_child(fill)
	var who: Node3D = (load(dir + "a.fbx") as PackedScene).instantiate()
	w.add_child(who)
	var mats := {}
	for part in ["body", "head"]:
		var m := StandardMaterial3D.new()
		m.albedo_texture = _tex(dir + part + "_color.png")
		var n := _tex(dir + part + "_normal.png")
		if n:
			m.normal_enabled = true
			m.normal_texture = n
		m.roughness = 0.7
		mats[part] = m
	var hair := StandardMaterial3D.new()
	hair.albedo_texture = _tex(dir + "opacity_color.png")
	hair.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	hair.cull_mode = BaseMaterial3D.CULL_DISABLED
	hair.roughness = 0.85
	hair.albedo_color = Color(1, 1, 1).lerp(Color(4.0, 4.0, 4.0), grey)
	mats["opacity"] = hair
	var none := StandardMaterial3D.new()        # props that do not belong in a 1970s photograph
	none.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	none.albedo_color = Color(0, 0, 0, 0)
	mats["stetoskop"] = none
	var sk: Skeleton3D = null
	for c in who.find_children("*", "", true, false):
		if c is Skeleton3D:
			sk = c
		elif c is MeshInstance3D:
			var mi: MeshInstance3D = c
			for i in mi.mesh.get_surface_count():
				var nm: String = mi.mesh.surface_get_name(i)
				for part: String in mats:
					if nm.ends_with(part):
						mi.set_surface_override_material(i, mats[part])
	for c in who.find_children("*", "AnimationPlayer", true, false):
		c.queue_free()
	var person: GDScript = load("res://scripts/person.gd")
	await process_frame
	person._rb_pose(sk, true)
	var head: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bip01 Head"))).origin
	var eyes_y := head.y + 0.07
	var cam := Camera3D.new()
	cam.fov = 21.0
	w.add_child(cam)
	cam.current = true
	cam.look_at_from_position(Vector3(head.x, eyes_y + 0.0, 1.45), Vector3(head.x, eyes_y - 0.105, 0))
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("OUT"))
	quit(0)
