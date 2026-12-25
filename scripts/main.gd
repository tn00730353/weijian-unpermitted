extends Node3D
## 違建 Unpermitted — entry point. Sets up input, the night, the building, the player and the HUD.

const L := preload("res://scripts/lang.gd")
const Guard := preload("res://scripts/guard.gd")
const BuildingScript := preload("res://scripts/building.gd")
const PlayerScript := preload("res://scripts/player.gd")
const HudScript := preload("res://scripts/hud.gd")
const Device := preload("res://scripts/device_info.gd")
const DialogueScript := preload("res://scripts/dialogue.gd")

const SKY := """
shader_type sky;
uniform float dawn = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	// night: near-black zenith, a dirty orange glow of the city on the horizon
	vec3 n_top = vec3(0.004, 0.006, 0.016);
	vec3 n_hor = vec3(0.07, 0.045, 0.035);
	vec3 night = mix(n_hor, n_top, smoothstep(-0.02, 0.45, h));
	// stars, few and faint (it's Kaohsiung): round points of uneven size, none in the light the sky gives.
	// They keep still: with TIME in here the sky's light on every surface was worked out anew each frame
	if (!AT_CUBEMAP_PASS && h > 0.08) {
		vec2 g = vec2(atan(d.x, d.z) * 40.0, h * 62.0);
		vec2 cell = floor(g);
		float s = hash(cell);
		if (s > 0.952) {
			vec2 at = vec2(0.25) + 0.5 * vec2(hash(cell + 3.7), hash(cell + 9.1));
			vec2 off = (fract(g) - at) * vec2(sqrt(max(1.0 - h * h, 0.02)) / 40.0, 1.0 / 62.0);
			float big = hash(cell + 17.3);
			float star = smoothstep(0.0018, 0.0003, length(off)) * mix(0.18, 0.95, big * big);
			night += mix(vec3(1.0, 0.86, 0.7), vec3(0.8, 0.88, 1.0), hash(cell + 5.5)) * star * smoothstep(0.08, 0.4, h);
		}
	}
	// moon
	float m = smoothstep(0.9992, 0.9996, dot(d, normalize(LIGHT0_DIRECTION)));
	night += vec3(0.75, 0.8, 0.95) * m * 2.0;
	night += vec3(0.05, 0.06, 0.09) * pow(max(dot(d, normalize(LIGHT0_DIRECTION)), 0.0), 40.0);
	// dawn
	vec3 d_top = vec3(0.26, 0.38, 0.55);
	vec3 d_hor = vec3(0.95, 0.62, 0.45);
	vec3 day = mix(d_hor, d_top, smoothstep(-0.05, 0.5, h));
	vec3 c = mix(night, day, dawn);
	if (h < 0.0) c *= mix(0.4, 0.7, dawn);
	COLOR = c;
}
"""

var building: Node3D
var player: CharacterBody3D
var hud: CanvasLayer
var env: Environment
var sky_mat: ShaderMaterial
var _dawn_shown := 0.0
var moon: DirectionalLight3D
var mobile := false
var settings: GameSettings
var dialogue: Node
var saver: Node

func _ready() -> void:
	L.begin()
	mobile = OS.has_feature("mobile") or RenderingServer.get_current_rendering_method() != "forward_plus"
	if OS.has_feature("web"):
		# a browser runs everything on one thread: half the physics steps (the motion is
		# interpolated, so it looks the same), and a slow frame never piles up more catch-up steps
		Engine.physics_ticks_per_second = 30
		Engine.max_physics_steps_per_frame = 2
	# a phone's browser runs the web build: it gets the same on-screen sticks as the APK
	var web_phone := OS.has_feature("web_android") or OS.has_feature("web_ios")
	var touch_ui := OS.has_feature("mobile") or web_phone or DisplayServer.is_touchscreen_available() and OS.has_feature("android")
	if "--touch" in OS.get_cmdline_user_args():
		touch_ui = true
	_setup_input(touch_ui)
	GameSettings.ensure_buses()
	settings = GameSettings.new(mobile)
	_crash_check()
	_setup_environment()

	if not Guard.at_home():
		return
	building = BuildingScript.new()
	building.name = "Building"
	building.neighbourhood = true
	add_child(building)
	building.build(mobile)
	if OS.get_name() == "macOS":
		# another window size or screen: MetalFX starts from another number of lines
		get_viewport().size_changed.connect(func() -> void: settings._mac(get_viewport()); settings._dyn_set(get_viewport(), settings._dyn_now))

	player = PlayerScript.new()
	player.name = "Player"
	player.building = building
	player.mobile = mobile
	add_child(player)
	player.place(building.spawn_point())
	building.player = player

	hud = HudScript.new()
	hud.building = building
	hud.player = player
	hud.mobile = mobile
	hud.touch_ui = touch_ui
	hud.settings = settings
	hud.main_node = self
	add_child(hud)
	player.hud = hud
	settings.apply(self)

	dialogue = DialogueScript.new()
	dialogue.name = "Dialogue"
	dialogue.hud = hud
	dialogue.building = building
	dialogue.player = player
	add_child(dialogue)
	building.story.connect(dialogue.event)
	building.did.connect(dialogue.did)

	saver = preload("res://scripts/save_game.gd").new()
	saver.name = "Save"
	saver.building = building
	saver.player = player
	saver.hud = hud
	saver.dialogue = dialogue
	add_child(saver)
	building.saver = saver
	# a wall coming down is written in the book by itself
	building.story.connect(func(ev: String): if ev.begins_with("clear_"): saver.save())
	_place_books.call_deferred()
	if mobile:
		_cull_far()
	if OS.has_feature("web") and DisplayServer.get_name() != "headless":
		_warm_shaders()

	if "--autostart" in OS.get_cmdline_user_args():
		hud._start()

## In a browser every material's shader is compiled the first time it is drawn, and each one
## stops the game for a moment: walking into a new room stuttered. So before the title, behind a
## black cover, a camera looks round every floor, the stairwell and each flat once, and the
## browser compiles them while nothing is being played.
func _warm_shaders() -> void:
	var cover := CanvasLayer.new()
	cover.layer = 120
	add_child(cover)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.add_child(bg)
	var l := Label.new()
	l.text = L.t("載入中　%d%%") % 95
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.offset_left = -300
	l.offset_right = 300
	l.offset_top = 60
	l.offset_bottom = 120
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", Color(0.6, 0.57, 0.5))
	bg.add_child(l)
	var cam := Camera3D.new()
	cam.fov = 100.0
	cam.far = 60.0
	add_child(cam)
	var before := get_viewport().get_camera_3d()
	cam.current = true
	var spots: Array = []
	for f in building.floors + 1:
		var z: float = f * 310.0 + 160.0
		spots.append(Vector3(300, 0, z))
		spots.append(Vector3(900, 0, z))
		for s: int in [-1, 1]:
			spots.append(Vector3(300, s * 375.0, z))
			spots.append(Vector3(1100, s * 440.0, z))
			spots.append(Vector3(1650, s * 440.0, z))
	var t0 := Time.get_ticks_msec()
	for sp: Vector3 in spots:
		if Time.get_ticks_msec() - t0 > (4000 if OS.has_feature("web") else 12000):
			break   # a slow phone: the rest compile as they come
		cam.global_position = building.G(sp.x, sp.y, sp.z)
		for k in 4:
			cam.rotation = Vector3(-0.25, k * PI * 0.5, 0.0)
			await get_tree().process_frame
	cam.queue_free()
	if before:
		before.current = true
	cover.queue_free()

## On a phone, only what is near is drawn: pieces of the building, lamps and stains further
## than a room or two away are skipped (it is night: you would not see them in the dark anyway).
func _cull_far() -> void:
	for n in building.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g is MeshInstance3D and (g as MeshInstance3D).mesh:
			var sz: Vector3 = (g as MeshInstance3D).mesh.get_aabb().size
			if maxf(sz.x, maxf(sz.y, sz.z)) > 16.0:
				continue   # the street, the neighbours' walls: they stay
		elif not (g is MeshInstance3D or g is MultiMeshInstance3D or g is Label3D):
			continue
		if g.visibility_range_end == 0.0:
			g.visibility_range_end = 34.0
			g.visibility_range_end_margin = 2.0
	for l in building.find_children("*", "OmniLight3D", true, false):
		var o := l as OmniLight3D
		o.distance_fade_enabled = true
		o.distance_fade_begin = 22.0
		o.distance_fade_length = 4.0
	for d in building.find_children("*", "Decal", true, false):
		var dc := d as Decal
		dc.distance_fade_enabled = true
		dc.distance_fade_begin = 16.0
		dc.distance_fade_length = 3.0

func _place_books() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	saver.build_books()

func _setup_input(touch_ui: bool) -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "sprint": [KEY_SHIFT], "crouch": [KEY_CTRL, KEY_C],
		"flashlight": [KEY_F], "interact": [KEY_E], "spray": [KEY_Q], "plan": [KEY_TAB, KEY_M],
		"pause": [KEY_ESCAPE], "range": [KEY_R],
	}
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k in keys[a]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(a, ev)
	# Android's back button pauses (and closes the menu) instead of quitting
	var back := InputEventKey.new()
	back.keycode = KEY_BACK
	InputMap.action_add_event("pause", back)
	# On phones a tap is also turned into a mouse click (so menus work);
	# keep clicks from firing the rangefinder or the spray there.
	if not touch_ui:
		var rmb := InputEventMouseButton.new()
		rmb.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("range", rmb)
		var lmb := InputEventMouseButton.new()
		lmb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("spray", lmb)
	# gamepad, for the Mac
	for pair in [["jump", JOY_BUTTON_A], ["interact", JOY_BUTTON_X], ["spray", JOY_BUTTON_RIGHT_SHOULDER], ["flashlight", JOY_BUTTON_Y], ["plan", JOY_BUTTON_BACK], ["sprint", JOY_BUTTON_LEFT_STICK], ["crouch", JOY_BUTTON_B]]:
		var jb := InputEventJoypadButton.new()
		jb.button_index = pair[1]
		InputMap.action_add_event(pair[0], jb)
	var lt := InputEventJoypadMotion.new()
	lt.axis = JOY_AXIS_TRIGGER_LEFT
	lt.axis_value = 1.0
	InputMap.action_add_event("range", lt)
	for pair in [["move_left", JOY_AXIS_LEFT_X, -1.0], ["move_right", JOY_AXIS_LEFT_X, 1.0], ["move_forward", JOY_AXIS_LEFT_Y, -1.0], ["move_back", JOY_AXIS_LEFT_Y, 1.0]]:
		var jm := InputEventJoypadMotion.new()
		jm.axis = pair[1]
		jm.axis_value = pair[2]
		InputMap.action_add_event(pair[0], jm)

func _amb() -> float:
	return 0.4 if mobile else 0.55

## A flag file is there while the game runs and goes when it closes or goes to the background.
## Found at start, the last run ended in a crash: count it, so settings can drop the heaviest
## effects on a phone (settings.gd). A run that closes normally clears the count.
const RUN_FLAG := "user://running.flag"

func _crash_check() -> void:
	# (a browser tab is simply shut: that is no crash)
	if FileAccess.file_exists(RUN_FLAG) and not OS.has_feature("web"):
		settings.v.crashes = mini(int(settings.v.get("crashes", 0)) + 1, 3)
		if mobile and int(settings.v.quality) == 3:
			settings.set_preset(2)   # 極致 was too much for this phone: back to 高
		print("違建: the last run did not close normally (%d in a row)" % settings.v.crashes)
	settings.save()
	_set_running(true)

func _set_running(on: bool) -> void:
	if on:
		var f := FileAccess.open(RUN_FLAG, FileAccess.WRITE)
		if f:
			f.store_string("1")
	elif FileAccess.file_exists(RUN_FLAG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RUN_FLAG))

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_PREDELETE:
			_set_running(false)
			# a normal close after a good stretch of play: the crashes were something else
			if settings and int(settings.v.get("crashes", 0)) > 0 and Time.get_ticks_msec() > 10 * 60 * 1000:
				settings.v.crashes = 0
				settings.save()
		NOTIFICATION_APPLICATION_RESUMED:
			_set_running(true)
			# the picture's surface is made anew when the app comes back: ask for its rate again
			if settings and settings.mobile and not settings.web:
				get_tree().create_timer(1.0).timeout.connect(func() -> void: GameSettings.ScreenRate.ask(maxf(0.0, float(settings.v.fps))))

func _setup_environment() -> void:
	env = Environment.new()
	var sh := Shader.new()
	sh.code = SKY
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = sh
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	# the phone renderer has no GI or ambient occlusion to darken the rooms away from the windows,
	# so less of the night sky reaches into them: otherwise every far wall is evenly grey-lit
	env.ambient_light_energy = _amb()
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.9
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.88
	env.adjustment_contrast = 1.06
	if not mobile:
		# Forward+ on the Mac: real-time global illumination, volumetric fog, screen-space effects
		env.sdfgi_enabled = Device.can_bounce_light()
		env.sdfgi_use_occlusion = true
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 0.12
		env.sdfgi_energy = 1.2
		env.sdfgi_bounce_feedback = 0.6
		env.ssao_enabled = true
		env.ssao_radius = 1.2
		env.ssao_intensity = 2.2
		env.ssil_enabled = true
		env.ssil_intensity = 1.2
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.022
		env.volumetric_fog_albedo = Color(0.75, 0.72, 0.68)
		env.volumetric_fog_emission = Color(0.006, 0.005, 0.004)
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_length = 48.0
		env.volumetric_fog_ambient_inject = 0.15
		env.volumetric_fog_sky_affect = 0.25
	else:
		env.fog_enabled = true
		# a cool, near-black haze: the old brown one laid a muddy veil over every dark corner
		env.fog_light_color = Color(0.02, 0.02, 0.024)
		env.fog_density = 0.02
		env.fog_sky_affect = 0.3
		env.ssao_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	moon = DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-38, 140, 0)
	moon.light_color = Color(0.62, 0.72, 1.0)
	moon.light_energy = 0.32
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0 if not mobile else 40.0
	# indoors the moon only matters through the windows: two splits are plenty on a phone
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if not mobile else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.light_volumetric_fog_energy = 0.6
	moon.shadow_blur = 1.5
	add_child(moon)

	if not mobile:
		get_viewport().use_taa = true
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	else:
		get_viewport().msaa_3d = Viewport.MSAA_4X
		get_viewport().scaling_3d_scale = 1.0

var _moon_in := false
var _moon_t := 0.0

func _process(dt: float) -> void:
	if building == null:
		return
	if settings and hud and hud.started and DisplayServer.get_name() != "headless":
		settings.hold_rate(get_viewport(), dt, Device.target_fps(settings.v))
	if player:
		# up in the flats the moon comes in at the windows and no further: one short pass of it
		# (two on a computer) instead of two (four) long ones, every frame
		var fl: int = building.floor_at(player.global_position.y + 0.3)
		var inside: bool = fl >= 1 and fl < building.floors
		_moon_t = 0.0 if inside == _moon_in else _moon_t + dt
		if _moon_t > 0.6:
			_moon_t = 0.0
			_moon_in = inside
			if mobile:
				# (still finer on the floor than the long one is outside: 18 m over 2048 dots)
				RenderingServer.directional_shadow_atlas_set_size(2048 if inside else 4096, true)
				moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if inside else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				moon.directional_shadow_max_distance = 18.0 if inside else 40.0
			else:
				moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if inside else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				moon.directional_shadow_max_distance = 30.0 if inside else 60.0
	var d: float = building.dawn
	if d != _dawn_shown:
		_dawn_shown = d
		sky_mat.set_shader_parameter("dawn", d)
	if d > 0.0:
		moon.light_energy = lerpf(0.32, 1.6, d)
		moon.light_color = Color(0.62, 0.72, 1.0).lerp(Color(1.0, 0.78, 0.6), d)
		moon.rotation_degrees.x = lerpf(-38.0, -14.0, d)
		env.ambient_light_energy = lerpf(_amb(), 1.4, d)
		if not mobile:
			env.volumetric_fog_density = lerpf(0.022, 0.012, d)
			env.volumetric_fog_albedo = Color(0.75, 0.72, 0.68).lerp(Color(1.0, 0.85, 0.75), d)
