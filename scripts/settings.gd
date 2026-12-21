class_name GameSettings
extends RefCounted
## Player settings: graphics, controls, sound and subtitles. Saved to user://settings.cfg.

const PATH := "user://settings.cfg"

var mobile := false
var web := OS.has_feature("web")   # in a browser: start light, everything still adjustable
var v := {}

func _init(is_mobile: bool) -> void:
	mobile = is_mobile
	v = defaults()
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		var old_ver := int(cf.get_value("s", "ver", 0))
		for k in v.keys():
			if cf.has_section_key("s", k):
				v[k] = cf.get_value("s", k)
		if old_ver < 6 and int(v.fps) == 60:
			v.fps = 0   # build 6: high refresh screens run at their full rate unless the player caps it
		if old_ver < 9 and mobile and not web:
			set_preset(2)   # build 28: the phone's 高 is full quality again
		if old_ver < 10 and web:
			# build 37: a browser that saved 高 before could not run it; start it light again
			var w := defaults()
			for k in ["quality", "shadows", "fog", "gi", "ssao", "reflections", "scale", "fps"]:
				v[k] = w[k]
	v.ver = 10

func defaults() -> Dictionary:
	if web:
		# a browser (above all a phone's) shares the device with everything else open: low, a
		# smaller picture and 30 frames a second, so it runs everywhere; 設定 can raise them
		var w := _base()
		w.quality = 0; w.shadows = false; w.fog = true; w.gi = false; w.ssao = false; w.reflections = false
		w.scale = 0.6; w.fps = 30
		return w
	return _base()

func _base() -> Dictionary:
	var d := {
		"quality": 2,                      # 0 low, 1 medium, 2 high: phones start on high as well
		"scale": 1.0,                      # 3D render scale
		"brightness": 0.0,                 # -1 .. 1
		"shadows": true,
		"fog": true,
		"gi": true,                        # desktop only: SDFGI + SSIL
		"ssao": true,                      # desktop only
		"reflections": true,               # desktop only: SSR
		"fps": 0,                          # 0 = as fast as the screen refreshes, -1 = no limit at all
		"vsync": true,
		"ver": 10,
		"fov": 72.0,
		"sens": 1.0,
		"invert_y": false,
		"vol_master": 0.9,
		"vol_sfx": 1.0,
		"vol_voice": 1.0,
		"subtitles": true,
		"show_fps": false,                 # a frame-rate counter in the corner
		"crashes": 0,                      # times in a row the game did not close normally (main.gd)
		"fullscreen": false,               # browser and computer: the game fills the whole screen
	}
	return d

func save() -> void:
	var cf := ConfigFile.new()
	for k in v.keys():
		cf.set_value("s", k, v[k])
	cf.save(PATH)

## A quality preset sets the individual switches; they can still be changed one by one afterwards.
func set_preset(q: int) -> void:
	v.quality = q
	match q:
		0:
			v.shadows = false; v.fog = not mobile; v.gi = false; v.ssao = false; v.reflections = false
			v.scale = 0.6 if mobile else 0.75
		1:
			v.shadows = true; v.fog = true; v.gi = false; v.ssao = true; v.reflections = false
			v.scale = 0.72 if mobile else 1.0
		2, 3:
			# 3 is 極致 on a phone (models' shadows, one more lamp shadow, the torch's beam picture);
			# on a computer 高 already has all of it
			v.shadows = true; v.fog = true; v.gi = true; v.ssao = true; v.reflections = true
			v.scale = 1.0

static func ensure_buses() -> void:
	for pair in [["SFX", "Master"], ["Voice", "Master"], ["Radio", "Voice"], ["Ghost", "Voice"]]:
		if AudioServer.get_bus_index(pair[0]) >= 0:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, pair[0])
		AudioServer.set_bus_send(i, pair[1])
		if pair[0] == "Radio":
			# walkie-talkie: narrow band, a little crunch
			var hp := AudioEffectHighPassFilter.new()
			hp.cutoff_hz = 380.0
			AudioServer.add_bus_effect(i, hp)
			var lp := AudioEffectLowPassFilter.new()
			lp.cutoff_hz = 3200.0
			AudioServer.add_bus_effect(i, lp)
			var ds := AudioEffectDistortion.new()
			ds.mode = AudioEffectDistortion.MODE_CLIP
			ds.drive = 0.25
			ds.post_gain = -2.0
			AudioServer.add_bus_effect(i, ds)
		elif pair[0] == "Ghost":
			var rv := AudioEffectReverb.new()
			rv.room_size = 0.6
			rv.wet = 0.35
			rv.dry = 0.8
			AudioServer.add_bus_effect(i, rv)

func _db(x: float) -> float:
	return linear_to_db(maxf(x, 0.0001))

## Push everything onto the running game. main is scripts/main.gd.
func apply(main: Node) -> void:
	ensure_buses()
	AudioServer.set_bus_volume_db(0, _db(v.vol_master))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), _db(v.vol_sfx))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Voice"), _db(v.vol_voice))
	# -1 is 無上限: no frame cap and vertical sync off (a browser cannot turn its sync off)
	var unlimited := int(v.fps) < 0 and not web
	if int(v.fps) < 0 and web:
		v.fps = 0
	Engine.max_fps = 0 if unlimited else int(v.fps)
	if (web or not mobile) and DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if bool(v.get("fullscreen", false)) else DisplayServer.WINDOW_MODE_WINDOWED
		var now := DisplayServer.window_get_mode()
		var full := now == DisplayServer.WINDOW_MODE_FULLSCREEN or now == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if full != (want == DisplayServer.WINDOW_MODE_FULLSCREEN):
			DisplayServer.window_set_mode(want)
	if not web and DisplayServer.get_name() != "headless":
		var sync := bool(v.get("vsync", true)) if not mobile else true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if unlimited or not sync else DisplayServer.VSYNC_ENABLED)
	if main == null or not main.is_inside_tree():
		return
	var vp: Viewport = main.get_viewport()
	vp.scaling_3d_scale = clampf(float(v.scale), 0.5, 1.0)
	var env: Environment = main.env
	if env:
		env.tonemap_exposure = 0.9 * (1.0 + 0.55 * float(v.brightness))
		if mobile:
			env.fog_enabled = bool(v.fog)
		else:
			env.volumetric_fog_enabled = bool(v.fog)
			env.fog_enabled = false
			env.sdfgi_enabled = bool(v.gi)
			env.ssil_enabled = bool(v.gi)
			env.ssao_enabled = bool(v.ssao)
			env.ssr_enabled = bool(v.reflections)
			env.glow_enabled = int(v.quality) > 0
	if mobile:
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][int(v.quality)]
	else:
		vp.use_taa = int(v.quality) > 0
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if int(v.quality) == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	# shadows: remember which lights had them when the level was built, then switch
	var lights: Array = []
	if main.building:
		lights = main.building.find_children("*", "Light3D", true, false)
	if main.moon:
		lights.append(main.moon)
	if main.player and main.player.flash:
		lights.append(main.player.flash)
	for l in lights:
		if not l.has_meta("built_shadow"):
			l.set_meta("built_shadow", l.shadow_enabled)
		var want: bool = l.get_meta("built_shadow")
		if l == main.player.flash and mobile and int(v.quality) >= 2:
			want = true
		l.shadow_enabled = want and bool(v.shadows)
	# after a crash on a phone the heaviest things go first: the moving lamp shadows, then 4x MSAA
	var crashed := int(v.get("crashes", 0))
	if main.building:
		main.building.near_shadows_on = bool(v.shadows) and int(v.quality) >= 1 and not (mobile and crashed >= 1)
	var ultra := mobile and int(v.quality) == 3 and bool(v.shadows)
	if main.building:
		main.building.set_ultra(ultra)
	if mobile and main.player and main.player.flash:
		main.player.set_beam(ultra)
	if mobile and crashed >= 2:
		vp.msaa_3d = Viewport.MSAA_2X if int(v.quality) > 0 else Viewport.MSAA_DISABLED
	if main.player:
		main.player.cam.fov = float(v.fov)
		main.player.sens_mult = float(v.sens)
		main.player.invert_y = bool(v.invert_y)
	if main.hud:
		main.hud.subtitles_on = bool(v.subtitles)
		main.hud.show_fps = bool(v.show_fps)
