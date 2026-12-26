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
		if web:
			v.fullscreen = false      # only a press on the button fills the screen, never the page itself
		if old_ver < 6 and int(v.fps) == 60:
			v.fps = 0   # build 6: high refresh screens run at their full rate unless the player caps it
		if old_ver < 9 and mobile and not web:
			set_preset(2)   # build 28: the phone's 高 is full quality again
		if old_ver < 10 and web:
			# build 37: a browser that saved 高 before could not run it; start it light again
			var w := defaults()
			for k in ["quality", "shadows", "fog", "gi", "ssao", "reflections", "scale", "fps", "shadow_q", "lights", "mirror"]:
				v[k] = w[k]
		if old_ver < 11:
			# build 46: shadows and lighting got levels of their own; start them where the old
			# switches stood
			var q := int(v.quality)
			v.shadow_q = 0 if not bool(v.shadows) else (3 if q == 3 or (q == 2 and not mobile) else maxi(1, q))
			v.lights = [0, 1, 1 if mobile else 2, 2][clampi(q, 0, 3)]
			v.mirror = 0 if web or q == 0 else (1 if q < 3 else 2)
	v.ver = 12

## 快速設定: from the best picture at a calm frame rate to a plain picture as fast as it goes.
## The player can still change every line afterwards (then none of them is lit).
const MODES := ["best", "high", "balance", "smooth", "fast"]
const MODE_NAMES := ["最高畫質", "高畫質", "平衡", "流暢", "極速"]
const FAST_LINES := 760.0      # 極速: the 3D picture has about this many lines, whatever the screen has

func set_mode(m: String) -> void:
	match m:
		"best":
			set_preset(3 if mobile else 2)
			v.shadow_q = 3; v.lights = 2; v.mirror = 2; v.fps = 30
		"high":
			set_preset(2)
			v.fps = 0
		"balance":
			set_preset(1)
			v.fps = 60
		"smooth":
			set_preset(0)
			v.fps = 0
		"fast":
			# 144 or 165 frames a second: 6 ms for a whole picture. Every light still lights; no
			# shadows, no glow, and only as many dots as a graphics core of 2025 fills in that time
			# (the words and buttons keep the screen's full sharpness)
			set_preset(0)
			v.fps = 0
			v.scale = snappedf(clampf(FAST_LINES / _lines(), 0.4, 0.55), 0.01)

## Which of them the settings stand at now ("" when it is the player's own mix).
func mode() -> String:
	var keep := v.duplicate()
	var found := ""
	for m: String in MODES:
		v = keep.duplicate()
		set_mode(m)
		var same := true
		for k: String in ["quality", "shadow_q", "lights", "mirror", "fog", "gi", "ssao", "reflections", "fps"]:
			same = same and str(v[k]) == str(keep[k])
		if same and absf(float(v.scale) - float(keep.scale)) < 0.01:
			found = m
			break
	v = keep
	return found

func defaults() -> Dictionary:
	if web:
		# a browser (above all a phone's) shares the device with everything else open: low, a
		# smaller picture and 30 frames a second, so it runs everywhere; 設定 can raise them
		var w := _base()
		w.quality = 0; w.shadows = false; w.shadow_q = 0; w.lights = 0; w.mirror = 0; w.fog = true; w.gi = false; w.ssao = false; w.reflections = false
		w.scale = 0.6; w.fps = 30
		return w
	return _base()

func _base() -> Dictionary:
	var d := {
		"quality": 2,                      # 0 low, 1 medium, 2 high: phones start on high as well
		"scale": 1.0,                      # 3D render scale
		"dyn": true,                       # hold the frame rate: a slightly smaller 3D picture while frames drop
		"aa": 0,                           # phone: 0 by the quality and the screen, 2 or 4 samples when chosen
		"brightness": 0.0,                 # -1 .. 1
		"shadows": true,                   # follows shadow_q (0 = none)
		"shadow_q": 2 if mobile else 3,    # 0 off, 1 the torch only, 2 and the lamps near you, 3 and every object's
		"lights": 1 if mobile else 2,      # lighting effects: 0 plain, 1 glow and surface relief, 2 everything
		"mirror": 1,                       # the mirrors' picture: 0 rough, 1 normal, 2 fine
		"fog": true,
		"gi": true,                        # desktop only: SDFGI + SSIL
		"ssao": true,                      # desktop only
		"reflections": true,               # desktop only: SSR
		"fps": 0,                          # 0 = as fast as the screen refreshes, -1 = no limit at all
		"vsync": true,
		"ver": 12,
		"fov": 72.0,
		"sens": 1.0,
		"invert_y": false,
		"vol_master": 0.9,
		"vol_sfx": 1.0,
		"vol_voice": 1.0,
		"subtitles": true,
		"load_note": true,                 # say so when the device cannot keep up (hud.gd)
		"show_fps": false,                 # a frame-rate counter in the corner
		"metalfx": true,                   # Mac with an Apple chip: MetalFX builds the full picture
		"crashes": 0,                      # times in a row the game did not close normally (main.gd)
		"fullscreen": false,               # browser and computer: the game fills the whole screen
		"lang": "",                        # zh, ja, en, ko ("" = what the device speaks)
		"voice_lang": "",                  # the spoken lines: "" = the original, or ja, en, ko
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
			v.shadow_q = 0; v.lights = 0; v.mirror = 0
		1:
			v.shadows = true; v.fog = true; v.gi = false; v.ssao = true; v.reflections = false
			v.scale = 0.8 if mobile else 1.0
			v.shadow_q = 1; v.lights = 1; v.mirror = 0 if mobile else 1
		2, 3:
			# 3 is 極致 on a phone (models' shadows, one more lamp shadow, the torch's beam picture);
			# on a computer 高 already has all of it
			v.shadows = true; v.fog = true; v.gi = true; v.ssao = true; v.reflections = true
			v.scale = 1.0
			v.shadow_q = 3 if q == 3 or not mobile else 2
			v.lights = 2 if q == 3 or not mobile else 1
			v.mirror = 2 if q == 3 else 1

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
			# (the voices bring their own dark with them: tools/haunt.py)
			rv.room_size = 0.6
			rv.wet = 0.18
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
	if mobile and not web:
		ScreenRate.ask(maxf(0.0, float(v.fps)))
	_main = main
	rush = 0
	if main == null or not main.is_inside_tree():
		return
	# a device without Vulkan draws through OpenGL, and there Godot 4.6 falls over on this building's
	# shadows (it crashes in the first picture): none of them on such a device
	if not web and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		v.shadow_q = 0
	v.shadows = int(v.shadow_q) > 0
	var sq := int(v.shadow_q)
	var li := int(v.lights)
	var vp: Viewport = main.get_viewport()
	# how sharp and how soft the shadows are drawn
	if DisplayServer.get_name() != "headless":
		vp.positional_shadow_atlas_size = [1024, 2048, 4096, 4096 if mobile else 8192][sq]
		RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][sq])
	_dyn_now = 1.0
	_dyn_base = -1.0
	_mac(vp)
	vp.scaling_3d_scale = clampf(float(v.scale) * _fx, 0.4, 1.0)
	var env: Environment = main.env
	if env:
		env.tonemap_exposure = 0.9 * (1.0 + 0.55 * float(v.brightness))
		if mobile:
			env.fog_enabled = bool(v.fog)
			env.glow_enabled = li > 0
		else:
			env.volumetric_fog_enabled = bool(v.fog)
			env.fog_enabled = false
			env.sdfgi_enabled = bool(v.gi)
			env.ssil_enabled = bool(v.gi)
			env.ssao_enabled = bool(v.ssao)
			env.ssr_enabled = bool(v.reflections)
			env.glow_enabled = li > 0
	if mobile:
		vp.msaa_3d = aa_for(int(v.quality), int(v.aa), _short_side())
	else:
		vp.use_taa = int(v.quality) > 0 and _fx_mode != 2       # (MetalFX smooths the edges itself)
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
		if l == main.player.flash and mobile and sq >= 1:
			want = true
		l.shadow_enabled = want and bool(v.shadows)
	# after a crash on a phone the heaviest things go first: the moving lamp shadows, then 4x MSAA
	var crashed := int(v.get("crashes", 0))
	if main.building:
		main.building.near_shadows_on = sq >= 2 and not (mobile and crashed >= 1)
	if main.building:
		main.building.set_ultra(mobile and sq >= 3)
		if main.building.lib and mobile:
			main.building.lib.set_fine(li >= 1 and not web and int(v.get("crashes", 0)) == 0)
		if main.building.eggs and main.building.eggs.mirrors:
			main.building.eggs.mirrors.set_res([360, 720, 1080][clampi(int(v.mirror), 0, 2)] if not web else [270, 360, 720][clampi(int(v.mirror), 0, 2)])
	if mobile and main.player and main.player.flash:
		main.player.set_beam(li >= 2)
	if mobile and crashed >= 2:
		vp.msaa_3d = Viewport.MSAA_2X if int(v.quality) > 0 else Viewport.MSAA_DISABLED
	if main.player:
		main.player.cam.fov = float(v.fov)
		main.player.sens_mult = float(v.sens)
		main.player.invert_y = bool(v.invert_y)
	if main.hud:
		main.hud.subtitles_on = bool(v.subtitles)
		main.hud.show_fps = bool(v.show_fps)

# ---- a Mac with an Apple chip (M4, M5, M6 and their Pro and Max) ----
const Device := preload("res://scripts/device_info.gd")
const ScreenRate := preload("res://scripts/screen_rate.gd")
var _fx := 1.0           # how much of the screen's lines are drawn before MetalFX fills in the rest
var _fx_mode := 0        # 0 none, 1 MetalFX spatial, 2 MetalFX temporal

## Which MetalFX this machine has: 0 none (not a Mac, an Intel one, or not on Metal), 1, 2.
static func metalfx() -> int:
	if OS.get_name() != "macOS" or DisplayServer.get_name() == "headless":
		return 0
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		return 0
	if rd.has_feature(RenderingDevice.SUPPORTS_METALFX_TEMPORAL):
		return 2
	return 1 if rd.has_feature(RenderingDevice.SUPPORTS_METALFX_SPATIAL) else 0

## The share of the screen's lines to draw. A screen with no more lines than the chip's own number
## is drawn in full.
static func fx_share(gen: int, size: int, lines: int) -> float:
	if gen <= 0 or lines <= 0:
		return 1.0
	var k := clampf(float(Device.apple_lines(gen, size)) / lines, 0.55, 1.0)
	return 1.0 if k > 0.94 else k

## Every effect stays on; only how the picture is put together changes. MetalFX draws fewer dots and
## builds the full Retina picture from this frame and the ones before, and the bounced light is
## worked out at half size on the plain chips (it is soft all over: the eye cannot tell).
func _mac(vp: Viewport) -> void:
	_fx = 1.0
	_fx_mode = 0
	if mobile or web or OS.get_name() != "macOS" or DisplayServer.get_name() == "headless":
		return
	var chip: Array = Device.apple_chip(RenderingServer.get_video_adapter_name())
	if chip[0] == 0:
		chip = Device.apple_chip(OS.get_processor_name())
	RenderingServer.gi_set_use_half_resolution(chip[0] > 0 and chip[1] == 0)
	if bool(v.metalfx):
		_fx_mode = metalfx()
	if _fx_mode > 0:
		var s := DisplayServer.window_get_size()
		_fx = fx_share(chip[0], chip[1], mini(s.x, s.y))
	vp.scaling_3d_mode = [Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_METALFX_SPATIAL, Viewport.SCALING_3D_MODE_METALFX_TEMPORAL][_fx_mode]

## The settings with the 3D picture's real size, for the load estimate.
func drawn() -> Dictionary:
	var d := v.duplicate()
	d.scale = float(v.scale) * _fx
	return d

## The screen's short side in dots.
static func _lines() -> int:
	if DisplayServer.get_name() == "headless":
		return 1080
	var s := DisplayServer.window_get_size()
	return maxi(1, mini(s.x, s.y))

func _short_side() -> int:
	return int(_lines() * clampf(float(v.scale), 0.4, 1.0))

## Edge smoothing on a phone. On 高 four samples, but two on a screen drawn 1300 lines or finer:
## its dots are too small to tell, and four samples no longer fit such a picture in the tile
## memory of an Adreno or Immortalis core, which then draws everything over again in more pieces.
static func aa_for(q: int, chosen: int, lines: int) -> Viewport.MSAA:
	if chosen == 2:
		return Viewport.MSAA_2X
	if chosen == 4:
		return Viewport.MSAA_4X
	if q <= 0:
		return Viewport.MSAA_DISABLED
	return Viewport.MSAA_4X if q >= 3 or (q == 2 and lines < 1300) else Viewport.MSAA_2X

# ---- 穩定影格率: the 3D picture a step smaller while the frames drop, back when there is room ----
const DYN_LOW := 0.8               # never under four fifths of the chosen resolution
var _dyn_now := 1.0
var _dyn_t := 0.0
var _dyn_n := 0
var _dyn_good := 0.0
var _dyn_wait := 6.0
var _dyn_base := -1.0              # the frame rate before the last step down, until it is judged

## Called every frame with the frame's real length. Returns true when the size changed.
## Choosing 144, 165 or 無上限 on a phone or tablet says that the rate comes first: then the step
## under four fifths is not the end. The costly things go one after another (rush 1 the lamps'
## shadows and 4x edges, 2 the moon's shadow and the rest of the edges, 3 the torch's shadow and the
## glow), then the picture down to a bit over half; and they come back, one at a time, with room.
var rush := 0
var _rush_from := 0.0              # no stepping back up before this (seconds of play)
var _clock := 0.0
var _main: Node

func rushing() -> bool:
	return mobile and not web and int(v.fps) in [144, 165, -1]

func _dyn_floor() -> float:
	return 0.55 if rushing() and rush >= 3 else DYN_LOW

func _set_rush(n: int) -> void:
	rush = clampi(n, 0, 3)
	if _main == null or not is_instance_valid(_main) or not _main.is_inside_tree():
		return
	var sq := int(v.shadow_q)
	var crashed := int(v.get("crashes", 0))
	var vp: Viewport = _main.get_viewport()
	var aa := aa_for(int(v.quality), int(v.aa), _short_side())
	if crashed >= 2 or rush == 1:
		aa = mini(aa, Viewport.MSAA_2X) as Viewport.MSAA
	vp.msaa_3d = aa if rush < 2 else Viewport.MSAA_DISABLED
	if _main.building:
		_main.building.near_shadows_on = sq >= 2 and crashed < 1 and rush < 1
	if _main.moon:
		_main.moon.shadow_enabled = bool(v.shadows) and rush < 2
	if _main.player and _main.player.flash:
		_main.player.flash.shadow_enabled = sq >= 1 and bool(v.shadows) and rush < 3
	if _main.env:
		_main.env.glow_enabled = int(v.lights) > 0 and rush < 3

func hold_rate(vp: Viewport, dt: float, target: float) -> bool:
	_clock += dt
	if rushing():
		target = minf(target, maxf(Device.screen_hz(), 60.0))    # never more than the system lets the screen do
	if not bool(v.dyn):
		if _dyn_now < 1.0:
			return _dyn_set(vp, 1.0)
		return false
	if dt > 0.4:
		_dyn_t = 0.0; _dyn_n = 0        # a loading hitch or the app coming back, not the picture
		return false
	if _dyn_wait > 0.0:
		_dyn_wait -= dt
		return false
	_dyn_t += dt
	_dyn_n += 1
	if _dyn_t < 1.0:
		return false
	var got := _dyn_n / _dyn_t
	_dyn_t = 0.0
	_dyn_n = 0
	if _dyn_base > 0.0:
		var gained := got / _dyn_base
		_dyn_base = -1.0
		if gained < 1.04 and rushing() and rush < 3:
			_dyn_wait = 0.8
			_rush_from = _clock + 45.0
			_set_rush(rush + 1)
			return true
		if gained < 1.04:
			# not the picture's size that holds it back: give the sharpness back and leave it so
			_dyn_wait = 90.0
			return _dyn_set(vp, minf(1.0, _dyn_now + 0.1))
	if rushing() and got < target * 0.93 and _dyn_now <= DYN_LOW + 0.01 and rush < 3:
		_dyn_good = 0.0
		_dyn_wait = 0.8
		_rush_from = _clock + 45.0
		_set_rush(rush + 1)
		return true
	if got < target * 0.93 and _dyn_now > _dyn_floor() + 0.01:
		_dyn_good = 0.0
		_dyn_base = got
		_dyn_wait = 0.6
		return _dyn_set(vp, maxf(_dyn_floor(), _dyn_now - 0.1))
	if got > target * 0.96:
		_dyn_good += 1.0
		if _dyn_good >= 12.0 and _dyn_now < 1.0:
			_dyn_good = 0.0
			_dyn_wait = 1.0
			return _dyn_set(vp, minf(1.0, _dyn_now + 0.1))
		if rush > 0 and _dyn_good >= 20.0 and _clock > _rush_from:
			_dyn_good = 0.0
			_dyn_wait = 1.0
			_rush_from = _clock + 45.0
			_set_rush(rush - 1)
			return true
	else:
		_dyn_good = 0.0
	return false

func _dyn_set(vp: Viewport, k: float) -> bool:
	_dyn_now = k
	vp.scaling_3d_scale = clampf(float(v.scale) * _fx * k, 0.4, 1.0)
	return true
