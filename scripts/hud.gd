extends CanvasLayer
## Everything on screen: title, objective, rangefinder readout, the permit plan,
## the caught screen, the ending, and the touch controls on phones.

const L := preload("res://scripts/lang.gd")
var building: Node3D
var player: CharacterBody3D
var mobile := false
var touch_ui := false
var touch_range := false
var started := false

var root: Control
var vignette: ColorRect
var vig_mat: ShaderMaterial
var objective: Label
var floor_label: Label
var range_label: Label
var hint_label: Label
var msg_label: Label
var crosshair: Label
var use_hint: Label        # what 互動 would do with the thing you are looking at
var use_target := ""
var _hint_t := 0.0
var plan_view: Control
var plan_vp: SubViewport
var caught_layer: ColorRect
var caught_label: Label
var title_layer: ColorRect
var end_layer: ColorRect
var end_label: Label
var touch: Control
var menu: Control
var settings: GameSettings
var main_node: Node
var subtitles_on := true
var show_fps := false
var fps_label: Label
var sub_label: Label
var _sub_t := 0.0

# opening story, played after 開始 and before the player can move
var INTRO := [
	{"id": "n_intro1", "head": "高雄市苓雅區　永泰街七十七號"},
	{"id": "n_intro2", "head": ""},
	{"id": "n_intro3", "head": ""},
	{"id": "n_intro4", "head": ""},
	{"id": "n_intro5", "head": ""},
	{"id": "n_intro6", "head": "", "red": true},
]
var intro_layer: ColorRect
var _intro_head: Label
var _intro_text: Label
var _intro_i := -1
var _intro_t := 0.0
var _intro_voice: AudioStreamPlayer
var _intro_inner: Control

var _msg_t := 0.0
var safe_margins := Vector4.ZERO      # left, top, right, bottom in canvas units (notch, rounded corners)
var safe_override := Vector4(-1, -1, -1, -1)   # tests set this to fake a notch
var _obj_t := 0.0
var _ending := false
# how-to-play cards: each stays up until you've done what it asks
var tut_panel: Control
var tut_label: Label
var tut_step := -1
var _tut_t := 0.0
var _tut_seen_mismatch := false
var _tut_plan_opened := false
var _tut_shown := ""
var _tut_age := 0.0

const VIGNETTE := """
shader_type canvas_item;
uniform float fear = 0.0;
uniform float dawn = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = UV - 0.5;
	float r = length(uv * vec2(1.0, 0.75));
	float v = smoothstep(0.32, 0.9, r);
	float a = v * (0.45 + 0.5 * fear) * (1.0 - dawn * 0.8);
	float n = hash(floor(UV * vec2(480.0, 270.0)) + vec2(TIME * 37.0, TIME * 11.0));
	vec3 c = mix(vec3(0.0), vec3(0.16, 0.0, 0.0), fear);
	COLOR = vec4(c, clamp(a + (n - 0.5) * 0.06 * (0.3 + fear), 0.0, 1.0));
}
"""

func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = FolkUI.theme()
	add_child(root)

	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = VIGNETTE
	vig_mat = ShaderMaterial.new()
	vig_mat.shader = sh
	vignette.material = vig_mat
	root.add_child(vignette)

	use_hint = _label("", 19, Color(1, 0.95, 0.82, 0.92))
	use_hint.set_anchors_preset(Control.PRESET_CENTER)
	use_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_offsets(use_hint, Vector2(-160, 22), Vector2(320, 30))
	crosshair = _label("·", 30, Color(1, 1, 1, 0.55))
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_offsets(crosshair, Vector2(-20, -24), Vector2(40, 40))

	# the floor number sits on a scrap of red paper, like the numbers painted on stair landings
	floor_label = _label("", 26, Color(0.95, 0.94, 0.9))
	floor_label.add_theme_stylebox_override("normal", FolkUI.flat(Color(0.05, 0.05, 0.06, 0.6), Color(1, 1, 1, 0.3), Vector4(16, 4, 16, 6)))
	floor_label.position = Vector2(22, 16)
	fps_label = _label("", 20, Color(0.75, 0.95, 0.7))
	fps_label.position = Vector2(120, 22)
	fps_label.visible = false
	objective = _label("", 19, Color(0.94, 0.92, 0.86, 0.92))
	objective.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	objective.add_theme_constant_override("shadow_offset_x", 1)
	objective.add_theme_constant_override("shadow_offset_y", 1)
	objective.position = Vector2(28, 72)
	objective.size = Vector2(720, 80)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	range_label = _label("", 24, Color(1, 0.9, 0.85))
	range_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	range_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_offsets(range_label, Vector2(-450, -150), Vector2(900, 40))
	hint_label = _label("", 18, Color(1, 0.75, 0.7))
	hint_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_offsets(hint_label, Vector2(-450, -110), Vector2(900, 30))

	msg_label = _label("", 24, Color(0.96, 0.94, 0.88))
	msg_label.set_anchors_preset(Control.PRESET_CENTER)
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# on a touch screen it stands above the middle: under it the subtitle keeps clear of the buttons
	_offsets(msg_label, Vector2(-500, -200 if touch_ui else 60), Vector2(1000, 160))
	if touch_ui:
		msg_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	msg_label.add_theme_constant_override("shadow_offset_x", 2)
	msg_label.add_theme_constant_override("shadow_offset_y", 2)

	for l: Label in [use_hint, objective, range_label, hint_label, msg_label]:
		_readable(l)

	# how-to-play cards: dark lacquer so the words stay readable, with a red talisman tab 須知
	var tp := Panel.new()
	tp.add_theme_stylebox_override("panel", FolkUI.lacquer())
	tut_panel = tp
	tut_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tut_panel.position = Vector2(20, 150)
	tut_panel.size = Vector2(640, 160)
	tut_panel.visible = false
	root.add_child(tut_panel)
	var tab := FolkUI.Couplet.new("須知", 38, 160)     # zh only
	tab.position = Vector2(0, 0)
	tut_panel.add_child(tab)
	tut_label = _label("", 18, Color(0.97, 0.95, 0.88), tut_panel)
	tut_label.position = Vector2(52, 12)
	tut_label.size = Vector2(576, 136)
	tut_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# the permit drawing is drawn onto a sheet of paper the left hand holds up (hands.gd)
	plan_vp = SubViewport.new()
	plan_vp.size = Vector2i(840, 1170)
	plan_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	plan_vp.transparent_bg = false
	add_child(plan_vp)
	plan_view = PlanView.new()
	plan_view.hud = self
	plan_view.in_hand = true
	plan_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	plan_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plan_view.visible = false
	plan_vp.add_child(plan_view)
	if player and player.hands:
		player.hands.hud = self
		player.hands.set_plan_texture(plan_vp.get_texture())

	if touch_ui:
		touch = TouchPad.new()
		touch.hud = self
		touch.set_anchors_preset(Control.PRESET_FULL_RECT)
		touch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		touch.visible = false
		root.add_child(touch)

	caught_layer = ColorRect.new()
	caught_layer.color = Color(0, 0, 0, 0)
	caught_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	caught_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(caught_layer)
	caught_label = _label("", 34, Color(0.85, 0.1, 0.08), caught_layer)
	caught_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	caught_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caught_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caught_label.modulate.a = 0.0

	end_layer = ColorRect.new()
	end_layer.color = Color(0.92, 0.88, 0.8, 0)
	end_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(end_layer)
	end_label = _label("", 30, Color(0.12, 0.1, 0.08), end_layer)
	end_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	end_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_label.modulate.a = 0.0

	sub_label = _label("", 24, Color(1, 1, 1))
	sub_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_offsets(sub_label, Vector2(-560, -250 if touch_ui else -210), Vector2(1120, 90))
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	sub_label.add_theme_constant_override("shadow_offset_x", 2)
	sub_label.add_theme_constant_override("shadow_offset_y", 2)
	sub_label.add_theme_constant_override("shadow_outline_size", 6)

	_build_title()
	_build_intro()
	if settings:
		var MenuScript := load("res://scripts/settings_menu.gd")
		menu = MenuScript.new(settings, main_node, touch_ui)
		root.add_child(menu)
		menu.closed.connect(_on_menu_closed)

	get_viewport().size_changed.connect(update_safe_area)
	update_safe_area()

	if building:
		building.message.connect(show_message)
		building.ending_started.connect(_on_ending)
		building.story.connect(_on_story)
	if player:
		player.caught_by_resident.connect(_on_caught)

## Keep text and buttons clear of notches, punch holes and rounded corners, on any screen shape.
## The dark backdrops still reach the very edge of the screen.
func update_safe_area() -> void:
	var m := Vector4.ZERO
	if safe_override.x >= 0.0:
		m = safe_override
	elif DisplayServer.get_name() != "headless" and touch_ui:
		var win := Vector2(DisplayServer.window_get_size())
		var wpos := Vector2(DisplayServer.window_get_position())
		var safe := Rect2(DisplayServer.get_display_safe_area())
		var k := get_viewport().get_visible_rect().size / win if win.x > 0.0 and win.y > 0.0 else Vector2.ONE
		if win.x > 0.0 and win.y > 0.0 and safe.size.x > 0.0:
			m = Vector4(maxf(safe.position.x - wpos.x, 0.0) * k.x, maxf(safe.position.y - wpos.y, 0.0) * k.y,
				maxf(wpos.x + win.x - safe.end.x, 0.0) * k.x, maxf(wpos.y + win.y - safe.end.y, 0.0) * k.y)
		# the camera hole itself, wherever the phone says it is (some phones leave it out of the safe area)
		for cut in DisplayServer.get_display_cutouts():
			var r := Rect2(cut)
			r.position -= wpos
			var pad := 12.0
			if r.get_center().x < win.x * 0.5 and r.size.y < win.y * 0.8:
				m.x = maxf(m.x, (r.end.x + pad) * k.x)
			elif r.get_center().x >= win.x * 0.5 and r.size.y < win.y * 0.8:
				m.z = maxf(m.z, (win.x - r.position.x + pad) * k.x)
			if r.get_center().y < win.y * 0.5 and r.size.x < win.x * 0.8 and r.size.y < win.y * 0.3:
				m.y = maxf(m.y, (r.end.y + pad) * k.y)
		# Turning the phone round moves the hole to the other side; and some phones report nothing.
		# Keep the same room on both long edges, at least as much as a typical punch-hole camera needs.
		var vw := get_viewport().get_visible_rect().size.x
		var side := maxf(maxf(m.x, m.z), vw * 0.045)
		m = Vector4(side, maxf(m.y, 8.0), side, maxf(m.w, 10.0))
	if m == safe_margins and root.offset_left == m.x:
		return
	safe_margins = m
	root.offset_left = m.x
	root.offset_top = m.y
	root.offset_right = -m.z
	root.offset_bottom = -m.w
	for c in [vignette, caught_layer, end_layer, title_layer, intro_layer, menu]:
		if c:
			(c as Control).offset_left = -m.x
			(c as Control).offset_top = -m.y
			(c as Control).offset_right = m.z
			(c as Control).offset_bottom = m.w
	# what stands on those full-screen backdrops keeps clear of the camera as well
	if menu:
		menu.inset(m)
	for cp in _title_couplets:
		var right: bool = cp[1] > 0
		_offsets(cp[0], Vector2(-108 - m.z if right else 32 + m.x, -250), Vector2(76, 500))
	if _lang_row and is_instance_valid(_lang_row):
		_lang_row.position = Vector2(32 + m.x, 24 + m.y)
	if _title_by:
		_offsets(_title_by, Vector2(-300, -54 - m.w), Vector2(600, 30))
	if _intro_inner:
		_intro_inner.offset_left = m.x
		_intro_inner.offset_top = m.y
		_intro_inner.offset_right = -m.z
		_intro_inner.offset_bottom = -m.w

## Place an anchored control by its offsets from the anchor (position would be in parent pixels).
func _offsets(c: Control, off: Vector2, sz: Vector2) -> void:
	c.offset_left = off.x
	c.offset_top = off.y
	c.offset_right = off.x + sz.x
	c.offset_bottom = off.y + sz.y

func _label(t: String, size: int, c: Color, parent: Control = null) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent else root).add_child(l)
	return l

const CJK := preload("res://scripts/cjk.gd")
const Device := preload("res://scripts/device_info.gd")

## Words over the game: a dark outline, so they read over a lit wall as well as in the dark.
func _readable(l: Label) -> void:
	l.add_theme_constant_override("outline_size", 7)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.02, 0.85))

## text broken into lines for l the way Chinese is set: no 。 alone at the start of a line.
func _fit(l: Label, text: String, width: float) -> String:
	return CJK.wrap(text, l.get_theme_font("font"), l.get_theme_font_size("font_size"), width)

## 裝置負載通知: the frames have stayed far below what was asked for. Said twice at most, with
## minutes between, and never when switched off (設定 → 負載通知).
var _slow_t := 0.0
var _slow_n := 0
var _slow_sum := 0.0
var _slow_said := 0
var _slow_wait := 25.0

func _watch_load(dt: float) -> void:
	if not started or _ending or settings == null or not bool(settings.v.get("load_note", true)) or _slow_said >= 2 or dt > 0.5:
		return
	_slow_wait -= dt
	if _slow_wait > 0.0:
		return
	_slow_sum += dt
	_slow_n += 1
	if _slow_sum < 12.0:
		return
	var got := _slow_n / _slow_sum
	_slow_sum = 0.0
	_slow_n = 0
	if got >= minf(Device.target_fps(settings.v) * 0.7, 42.0):
		return
	var mode: String = settings.mode()
	if mode == "smooth" and float(settings.v.scale) <= 0.55:
		return
	_slow_said += 1
	_slow_wait = 180.0
	var d: Dictionary = Device.find(mobile)
	show_message(L.t("裝置負載過高：%s 目前約 %d FPS。\n可以到「設定」把快速設定改成「%s」。") % [L.chip(d.chip), roundi(got), L.t("流暢" if mode == "balance" or got < 24.0 else "平衡")], 7.0)

func _build_title() -> void:
	title_layer = ColorRect.new()
	title_layer.color = Color(0.0, 0.0, 0.0, 0.82)
	title_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(title_layer)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	_offsets(box, Vector2(-550, -345), Vector2(1100, 640))
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	title_layer.add_child(box)
	# a door couplet on either side, and the cross banner above, as on any old flat's door
	for side in [-1, 1]:
		var cp := FolkUI.Couplet.new("向陽門第春常在" if side > 0 else "積善人家慶有餘", 76, 500)     # zh only
		cp.set_anchors_preset(Control.PRESET_CENTER_RIGHT if side > 0 else Control.PRESET_CENTER_LEFT)
		_offsets(cp, Vector2(-132 if side > 0 else 56, -250), Vector2(76, 500))
		cp.rotation = 0.012 * side
		_title_couplets.append([cp, side])
		title_layer.add_child(cp)
	var banner := FolkUI.Banner.new("五福臨門", 270, 62)     # zh only
	banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(banner)
	# the game's own lettering (tools/logo): brush writing
	var logo := TextureRect.new()
	logo.texture = load("res://textures/T_Logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	logo.custom_minimum_size = Vector2(436, 276)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(logo)
	var seal := FolkUI.Seal.new("違建查報", 66, -0.12)     # zh only
	seal.position = Vector2(452, 34)
	logo.add_child(seal)
	var story := _label(L.t("高雄苓雅　永泰街七十七號"), 24, Color(0.9, 0.88, 0.82), box)
	story.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var ctl := ""
	if touch_ui:
		ctl = L.t("左邊拖動：走路　右邊拖動：看　「跳」「蹲」在旁邊\n點一下「測距」拿起測距儀（再點一下收起來）對牆，數字跟建照圖不一樣就按「噴漆」；開門、神桌、信箱、對講機這些都按「互動」\n地上的紅包不要撿")
	else:
		ctl = L.t("WASD 移動　滑鼠 看　Shift 跑　Ctrl 蹲　空白鍵 跳\n按住右鍵 測距　左鍵或 Q 噴漆　E 互動　F 手電筒　Tab 建照圖\n地上的紅包不要撿")
	var c := _label(ctl, 18, Color(0.7, 0.7, 0.66), box)
	c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART     # a longer language never pushes the title aside
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 28)
	box.add_child(row)
	var pairs := [[L.t("開始"), _start_intro], [L.t("設定"), _open_menu_title]]
	var sv: Dictionary = preload("res://scripts/save_game.gd").info()
	if not sv.is_empty():
		pairs.push_front([L.t("繼續"), _continue])
	for pair in pairs:
		var b := Button.new()
		b.text = L.t(pair[0])
		b.add_theme_font_size_override("font_size", 28)
		b.custom_minimum_size = Vector2(200, 72)
		b.pressed.connect(pair[1])
		row.add_child(b)
	_web_full_button(title_layer)
	_language_buttons(title_layer)
	var go := _label(L.t("點「開始」，或點畫面任何地方") if touch_ui else L.t("點滑鼠或按空白鍵開始"), 20, Color(1, 1, 1), box)
	go.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# who made it, at the foot of the title, inside the safe area
	var by := _label(L.t("遊戲製作　Dylan Liao"), 18, Color(0.78, 0.74, 0.66), title_layer)
	by.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	by.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_offsets(by, Vector2(-300, -64), Vector2(600, 30))
	_title_by = by
	# (the label's own, so it ends with it: an endless tween whose label is gone never leaves its
	# loop in a release build, and choosing a language stopped the game for good)
	var tw := go.create_tween().set_loops()
	tw.tween_property(go, "modulate:a", 0.25, 0.9)
	tw.tween_property(go, "modulate:a", 1.0, 0.9)

## In a browser, one button on the title makes the page fill the screen, and only pressing it does:
## the game never asks for it by itself. (A browser that cannot do it, an iPhone's, gets no button.)
var _full_btn: Button

func _web_full_button(to: Control) -> void:
	if not OS.has_feature("web"):
		return
	# (asked for by name: the site's rules let no text be run as a script)
	var page: JavaScriptObject = JavaScriptBridge.get_interface("document")
	if page == null or not (page.fullscreenEnabled or page.webkitFullscreenEnabled):
		return
	_full_btn = Button.new()
	_full_btn.text = L.t("全螢幕")
	_full_btn.add_theme_font_size_override("font_size", 24)
	_full_btn.focus_mode = Control.FOCUS_NONE
	_full_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_offsets(_full_btn, Vector2(-212, 28), Vector2(184, 60))
	_full_btn.pressed.connect(func() -> void:
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		if menu and menu.settings:
			menu.settings.v.fullscreen = not full)
	to.add_child(_full_btn)
	# (Esc or a swipe leaves full screen without the game being asked)
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	t.timeout.connect(func() -> void:
		_full_btn.text = L.t("離開全螢幕") if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN else L.t("全螢幕"))
	_full_btn.add_child(t)

## 繁體中文, 日本語, English, 한국어 in the corner of the title, each in its own words, so whoever
## opens the game finds theirs without reading another.
var _lang_row: HBoxContainer

func _language_buttons(to: Control) -> void:
	if settings == null:
		return
	_lang_row = HBoxContainer.new()
	_lang_row.add_theme_constant_override("separation", 8)
	to.add_child(_lang_row)
	_lang_row.position = Vector2(32 + safe_margins.x, 24 + safe_margins.y)
	for i in L.CODES.size():
		var c: String = L.CODES[i]
		var b := Button.new()
		b.text = L.NAMES[i]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 20)
		b.custom_minimum_size = Vector2(112, 56 if touch_ui else 42)
		b.modulate.a = 1.0 if c == L.code else 0.55
		b.pressed.connect(set_language.bind(c))
		_lang_row.add_child(b)

## Everything on the screen in another language, at once; the building stands as it is.
func set_language(c: String) -> void:
	if c == L.code:
		return
	L.use(c)
	if settings:
		settings.v.lang = c
		settings.save()
	_relang.call_deferred()

func _relang() -> void:
	var i := title_layer.get_index()
	var shown := title_layer.visible
	_title_couplets.clear()
	title_layer.free()
	_build_title()
	root.move_child(title_layer, i)
	title_layer.visible = shown and not started
	i = intro_layer.get_index()
	intro_layer.free()
	_intro_voice.free()
	_build_intro()
	root.move_child(intro_layer, i)
	if menu:
		menu.relang()
	_tut_shown = ""
	msg_label.text = ""
	_msg_t = 0.0
	_sub_t = 0.0
	sub_label.text = ""
	_obj_t = 0.0
	safe_margins.x += 1.0        # (so that the new pieces are put clear of the camera too)
	update_safe_area()
	plan_view.queue_redraw()
	if plan_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		plan_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

## The title's 開始: play the opening story, then the game.
func _start_intro() -> void:
	if started or _intro_i >= 0:
		return
	if menu and menu.visible:
		return
	_intro_i = 0
	title_layer.hide()
	intro_layer.show()
	_show_card()

func _build_intro() -> void:
	# the story text lives with the other lines, in dialogue/lines.json
	var f := FileAccess.open("res://dialogue/lines.json", FileAccess.READ)
	if f:
		var data = JSON.parse_string(f.get_as_text())
		if data is Dictionary:
			var by_id := {}
			for l in data.get("lines", []):
				by_id[l.id] = l.text
			for c in INTRO:
				c["text"] = by_id.get(c.id, "")
	intro_layer = ColorRect.new()
	intro_layer.color = Color(0, 0, 0, 1)
	intro_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	intro_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	intro_layer.visible = false
	root.add_child(intro_layer)
	intro_layer.gui_input.connect(_on_intro_input)
	_intro_head = _label("", 22, Color(0.62, 0.6, 0.55), intro_layer)
	_intro_head.set_anchors_preset(Control.PRESET_CENTER)
	_intro_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_offsets(_intro_head, Vector2(-640, -170), Vector2(1280, 40))
	_intro_text = _label("", 36, Color(0.92, 0.9, 0.85), intro_layer)
	_intro_text.set_anchors_preset(Control.PRESET_CENTER)
	_intro_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_intro_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_offsets(_intro_text, Vector2(-640, -120), Vector2(1280, 240))
	_intro_inner = Control.new()
	_intro_inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	_intro_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro_layer.add_child(_intro_inner)
	var hint := _label(L.t("點畫面看下一段") if touch_ui else L.t("點滑鼠或按空白鍵看下一段"), 18, Color(0.5, 0.5, 0.48), _intro_inner)
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_offsets(hint, Vector2(-400, -70), Vector2(800, 30))
	var skip := Button.new()
	skip.text = L.t("跳過")
	skip.add_theme_font_size_override("font_size", 24)
	skip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_offsets(skip, Vector2(-190, 30), Vector2(150, 64))
	skip.pressed.connect(_end_intro)
	_intro_inner.add_child(skip)
	_intro_voice = AudioStreamPlayer.new()
	_intro_voice.bus = "Voice"
	add_child(_intro_voice)

func _show_card() -> void:
	if _intro_i >= INTRO.size():
		_end_intro()
		return
	var c: Dictionary = INTRO[_intro_i]
	_intro_head.text = L.t(c.head)
	_intro_text.text = L.t(L.said(c.id, c.text))
	_intro_text.add_theme_color_override("font_color", Color(0.86, 0.1, 0.07) if c.get("red", false) else Color(0.92, 0.9, 0.85))
	_intro_text.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_intro_text, "modulate:a", 1.0, 0.8)
	_intro_t = 2.4 + c.text.length() * 0.14
	_intro_voice.stop()
	var vp := L.voice_file(c.id)
	if vp != "":
		var st: AudioStream = load(vp)
		_intro_voice.stream = st
		_intro_voice.play()
		_intro_t = 1.3   # pause after the voice ends

func _next_card() -> void:
	if _intro_i < 0:
		return
	_intro_i += 1
	_show_card()

func _on_intro_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_next_card()
		get_viewport().set_input_as_handled()

func _end_intro() -> void:
	if _intro_i < 0:
		return
	_intro_i = -1
	_intro_voice.stop()
	var tw := create_tween()
	tw.tween_property(intro_layer, "modulate:a", 0.0, 1.0)
	tw.tween_callback(intro_layer.hide)
	_start()

## Straight into the game (after the story, or from tests).
func _start() -> void:
	if started:
		return
	started = true
	_intro_i = -1
	if intro_layer:
		intro_layer.hide()
	var tw := title_layer.create_tween()       # gone with it, if the language changes meanwhile
	tw.tween_property(title_layer, "modulate:a", 0.0, 1.2)
	tw.tween_callback(title_layer.hide)
	if touch:
		touch.visible = true
	if not touch_ui:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if player:
		player.frozen = false
	if building:
		get_tree().create_timer(3.0).timeout.connect(func(): building.story.emit("start"))
	show_message(L.t("騎樓下面就是樓梯間。\n建照圖在身上（%s）。") % L.t("點「建照圖」" if touch_ui else "按 Tab"), 6.0)

## The title's 繼續: straight back to the last page of the 稽查日誌 (save_game.gd).
func _continue() -> void:
	if started or _intro_i >= 0 or (menu and menu.visible):
		return
	tut_step = 6
	_start()
	var ok: bool = main_node != null and main_node.saver != null and main_node.saver.restore()
	if ok:
		var f: int = player.current_floor()
		show_message(L.t("你翻開稽查日誌，接著上次簽名的地方做下去。\n（%s）") % L.floor_name(f, building.floors), 5.0)

func _open_menu_title() -> void:
	if menu:
		touch_hidden(true)
		menu.open(false)

func open_pause() -> void:
	if menu and not menu.visible and not _ending:
		touch_hidden(true)
		menu.open(true)
		if building and building.eggs:
			building.eggs.on_pause(true)

func touch_hidden(h: bool) -> void:
	if touch:
		touch.visible = not h and started

func _on_menu_closed() -> void:
	touch_hidden(false)
	if building and building.eggs and started:
		building.eggs.on_pause(false)

func _unhandled_input(e: InputEvent) -> void:
	# a tap or click on the title screen (outside the buttons) starts the game
	if not started and _intro_i < 0 and not (menu and menu.visible):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_start_intro()
			get_viewport().set_input_as_handled()

## Keys that must never start the game or turn a page: volume, media, the power and home keys.
static func _is_system_key(e: InputEventKey) -> bool:
	var k: int = e.keycode if e.keycode != KEY_NONE else e.physical_keycode
	return k in [KEY_VOLUMEUP, KEY_VOLUMEDOWN, KEY_VOLUMEMUTE, KEY_MEDIAPLAY, KEY_MEDIASTOP, KEY_MEDIAPREVIOUS,
		KEY_MEDIANEXT, KEY_MEDIARECORD, KEY_STANDBY, KEY_HOMEPAGE, KEY_MENU, KEY_UNKNOWN, KEY_NONE]

## On the title and the story, which keys count as "next": only a deliberate one on a keyboard
## (Space, Enter) or a pad button. On phones nothing but a tap on the screen does.
func _is_next_key(e: InputEvent) -> bool:
	if touch_ui:
		return false
	if e is InputEventKey and e.pressed and not e.echo and not _is_system_key(e):
		return e.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]
	if e is InputEventJoypadButton and e.pressed:
		return e.button_index in [JOY_BUTTON_A, JOY_BUTTON_START]
	return false

func _input(e: InputEvent) -> void:
	if menu and menu.visible:
		return
	if _intro_i >= 0:
		if e is InputEventKey and e.pressed and not e.echo and not touch_ui and e.physical_keycode == KEY_ESCAPE:
			_end_intro()
			get_viewport().set_input_as_handled()
		elif _is_next_key(e):
			_next_card()
			get_viewport().set_input_as_handled()
		elif e is InputEventKey or e is InputEventJoypadButton:
			get_viewport().set_input_as_handled()   # volume keys and the like: swallowed, nothing happens
		return
	if not started:
		if _is_next_key(e):
			_start_intro()
			get_viewport().set_input_as_handled()
		elif e is InputEventKey and not e.is_action("pause"):
			get_viewport().set_input_as_handled()
		return
	if e.is_action_pressed("pause") or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START):
		open_pause()
		get_viewport().set_input_as_handled()
		return
	if touch_ui:
		return
	if e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _ending:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()

func show_message(t: String, seconds: float = 3.0) -> void:
	msg_label.text = _fit(msg_label, L.t(t), 980.0)
	_msg_t = seconds
	msg_label.modulate.a = 1.0

## One line of dialogue on screen (the voice, if any, plays separately).
func subtitle(speaker: String, text: String, seconds: float) -> void:
	if not subtitles_on:
		return
	_sub_words = (L.t("%s：%s") % [L.t(speaker), L.t(text)]) if speaker != "" else L.t(text)
	if _sub_strip:
		sub_label.text = _fit(sub_label, _sub_words, _strip_width())
	else:
		_place_sub()
	sub_label.modulate.a = 1.0
	_sub_t = seconds

var _sub_words := ""

## Along the bottom under a paper: as wide as fits left of the 互動 button.
func _strip_width() -> float:
	if touch_ui and touch:
		for b in touch._buttons():
			if b.id == "use":
				return clampf((b.c.x - b.r - 12.0 - root.size.x * 0.5) * 2.0, 480.0, 1100.0)
	return 1100.0

## The subtitle in its place: under the middle of the screen, or along the top while the drawing is
## up. On a touch screen it takes the widest lines that touch none of the round buttons, whatever
## the shape of the screen and however long the language makes the sentence.
func _place_sub() -> void:
	var font := sub_label.get_theme_font("font")
	var fs := sub_label.get_theme_font_size("font_size")
	var room := root.size
	var foot := 160.0 if touch_ui else 120.0
	var best := ""
	var top := 60.0 if _sub_top else room.y - foot
	if touch_ui and touch:
		var discs: Array = touch._buttons()
		for up in ([0.0] if _sub_top else [0.0, 40.0, 80.0, 120.0, 160.0, 200.0, 240.0]):
			for w in [1100.0, 920.0, 780.0, 660.0, 560.0, 460.0]:
				var t := _fit(sub_label, _sub_words, w)
				var ls := t.split("\n")
				var wide := 0.0
				for l in ls:
					wide = maxf(wide, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
				var high := ls.size() * (font.get_height(fs) + 3.0)
				var y: float = 60.0 if _sub_top else room.y - foot - up - high
				var box := Rect2(room.x * 0.5 - wide * 0.5, y, wide, high)
				var clear := ls.size() <= 4
				for b in discs:
					var near := Vector2(clampf(b.c.x, box.position.x, box.end.x), clampf(b.c.y, box.position.y, box.end.y))
					if near.distance_to(b.c) < b.r + 8.0:
						clear = false
				if clear:
					best = t
					top = y
					break
			if best != "":
				break
	if best == "":
		best = _fit(sub_label, _sub_words, 1100.0)
		if not _sub_top:
			top = room.y - foot - 90.0
	sub_label.text = best
	if _sub_top:
		sub_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_offsets(sub_label, Vector2(-560, top), Vector2(1120, 90))
	else:
		sub_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_offsets(sub_label, Vector2(-560, top - room.y), Vector2(1120, 90))

func floor_changed(f: int) -> void:
	_obj_t = 0.0
	if building and started:
		building.story.emit("floor_%d" % f)
	if plan_view.visible:
		plan_view.queue_redraw()

func toggle_plan() -> void:
	plan_view.visible = not plan_view.visible
	plan_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if plan_view.visible else SubViewport.UPDATE_ONCE
	if plan_view.visible:
		_tut_plan_opened = true
	if building:
		building.play_2d("Click", -14.0, 1.4)
	plan_view.queue_redraw()

func set_fear(f: float) -> void:
	vig_mat.set_shader_parameter("fear", f)

var _safe_poll := 0.0
var _title_couplets: Array = []
var _title_by: Label
var _sub_top := false
var _sub_strip := false

func _process(dt: float) -> void:
	if fps_label:
		fps_label.visible = show_fps and started
		if fps_label.visible:
			fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	_watch_load(dt)
	if touch_ui and safe_override.x < 0.0:
		_safe_poll -= dt
		if _safe_poll <= 0.0:
			_safe_poll = 0.5
			update_safe_area()
	if building:
		vig_mat.set_shader_parameter("dawn", building.dawn)
	if _msg_t > 0.0:
		_msg_t -= dt
		if _msg_t < 1.0:
			msg_label.modulate.a = maxf(_msg_t, 0.0)
	if _sub_t > 0.0:
		_sub_t -= dt
		sub_label.modulate.a = clampf(_sub_t / 0.6, 0.0, 1.0)
	_obj_t -= dt
	if _obj_t <= 0.0 and building and player:
		_obj_t = 0.5
		var f: int = player.current_floor()
		floor_label.text = L.floor_name(f, building.floors)
		objective.text = L.t(building.objective(f))
		if building.eggs:
			var ft: String = building.eggs.floor_text(player.global_position.y)
			if ft != "":
				floor_label.text = L.t(ft)
			var ob: String = building.eggs.objective_text()
			if ob != "":
				objective.text = L.t(ob)
	if plan_view.visible:
		plan_view.queue_redraw()
	_update_range()
	_update_tutorial(dt)
	var paper_up: bool = player != null and player.building != null and player.building.papers.reading()
	crosshair.visible = started and not _ending and not plan_view.visible and not paper_up
	# with the drawing held up, the words move off it: subtitles go to the top of the screen and
	# the 互動 hint waits until the drawing is lowered
	var plan_up := plan_view.visible or paper_up
	if plan_up != _sub_top and not paper_up:
		_sub_top = plan_up
		if plan_up:
			# the range reading too: it sat across the bottom of the drawing
			range_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
			_offsets(range_label, Vector2(-450, 150), Vector2(900, 40))
		else:
			range_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
			_offsets(range_label, Vector2(-450, -150), Vector2(900, 40))
		_place_sub()
	use_hint.visible = not plan_up
	_hint_t -= dt
	if _hint_t <= 0.0:
		_hint_t = 0.1
		use_target = player.use_hint() if player and started and not _ending and not player.frozen else ""
		if use_target == "":
			use_hint.text = ""
		else:
			use_hint.text = (L.t("「互動」：%s") if touch_ui else L.t("E：%s")) % L.t(use_target)
		if touch:
			touch.queue_redraw()
	# a paper held up is read by itself: the job's own notes wait under it
	floor_label.visible = started and not paper_up
	objective.visible = started and not paper_up and not (plan_up and _sub_t > 0.0)     # the words are up there
	msg_label.visible = not paper_up
	range_label.visible = not paper_up
	hint_label.visible = not paper_up
	if paper_up:
		tut_panel.visible = false
	# what he says about it goes on the dark strip along the bottom, above its title
	if paper_up != _sub_strip:
		_sub_strip = paper_up
		if paper_up:
			sub_label.text = _fit(sub_label, _sub_words, _strip_width())
			sub_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
			_offsets(sub_label, Vector2(-560, -92), Vector2(1120, 46))
		else:
			_sub_top = not plan_view.visible      # put back where it belongs next frame
	if paper_up:
		player.building.papers.strip(_sub_t > 0.0, sub_label.get_line_count(), safe_margins.w)
	# the story waits on each card until you tap: it never turns the page by itself

func _on_story(ev: String) -> void:
	if ev == "mismatch":
		_tut_seen_mismatch = true

## What each card says, with the keys or buttons for this device.
func _tut_text(i: int) -> String:
	var k := func(keys: String, btn: String) -> String: return L.t("「%s」") % L.t(btn) if touch_ui else L.t(keys)
	match i:
		0:
			return L.t("怎麼玩 1/6\n你是市府的違建稽查員。明天一早要拆樓，今晚要把每一層量完。\n先爬樓梯上到二樓。")
		1:
			return L.t("怎麼玩 2/6\n打開建照圖（%s）。圖上畫的是合法的牆，圖上沒有的就是違建。") % k.call("Tab", "建照圖")
		2:
			return L.t("怎麼玩 3/6\n%s拿起測距儀對著牆。量到的距離比建照圖短，代表中間多了一面牆，畫面下方會變紅。") % L.t("點一下「測距」（再點一下收起來）" if touch_ui else "按住右鍵")
		3:
			return L.t("怎麼玩 4/6\n走到那面多出來的牆前面，噴上「拆」（%s）。") % k.call("左鍵或 Q", "噴漆")
		4:
			return L.t("怎麼玩 5/6\n看到神桌可以擲筊問神（%s）。\n地上的紅包不要撿。") % k.call("E", "互動")
		5:
			return L.t("怎麼玩 6/6\n一層的違建都拆完，往上的鐵門就會打開。最後要到頂樓。")
	return ""

func _update_tutorial(dt: float) -> void:
	if not started or _ending or building == null or player == null:
		tut_panel.visible = false
		return
	var f: int = player.current_floor()
	if tut_step < 0:
		tut_step = 0
	var done := false
	match tut_step:
		0:
			done = f >= 1
		1:
			done = _tut_plan_opened
		2:
			done = _tut_seen_mismatch or building.cleared_count > 0
		3:
			done = building.cleared_count > 0
		4:
			_tut_t += dt
			done = _tut_t > 16.0
		5:
			_tut_t += dt
			done = _tut_t > 12.0 or f >= 2
		_:
			tut_panel.visible = false
			return
	if done:
		tut_step += 1
		_tut_t = 0.0
		if tut_step <= 5:
			building.play_2d("Click", -16.0, 1.6)
	if tut_step > 5:
		tut_panel.visible = false
		return
	var t := _tut_text(tut_step)
	if _tut_shown != t:
		_tut_shown = t
		tut_label.text = _fit(tut_label, t, tut_label.size.x - 8.0)
		_tut_age = 0.0
		# the card is as tall as its words
		var lines := tut_label.text.count("\n") + 1
		tut_panel.size.y = maxf(160.0, 30.0 + lines * tut_label.get_theme_font("font").get_height(tut_label.get_theme_font_size("font_size")) * 1.12)
		tut_label.size.y = tut_panel.size.y - 24.0
	tut_panel.visible = true
	# read once, it goes; it comes back for a while if a minute later you still have not done it
	_tut_age += dt
	if _tut_age > 90.0:
		_tut_age = 0.0
	tut_panel.modulate.a = move_toward(tut_panel.modulate.a, 1.0 if _tut_age < 18.0 else 0.0, dt * 1.5)

func _update_range() -> void:
	if player == null or not player.ranging or _ending:
		range_label.text = ""
		hint_label.text = ""
		return
	var r: Dictionary = player.range_info
	var red := Color(1.0, 0.25, 0.2)
	var ok := Color(0.75, 1.0, 0.8)
	if r.is_empty() or not r.get("ok", false):
		range_label.text = L.t("測距　---")
		range_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
		hint_label.text = ""
		return
	var m: float = r.measured
	if r.get("fake", false):
		# 0.15 m: something is standing right in front of the laser
		range_label.text = L.t("測距 %.2f m") % m
		range_label.add_theme_color_override("font_color", red)
		hint_label.text = ""
		return
	if r.ghost:
		range_label.text = L.t("測距 %.2f m　｜　那裡什麼都沒有") % m
		range_label.add_theme_color_override("font_color", red)
		hint_label.text = L.t("……雷射打到了什麼。")
		return
	if r.steep:
		range_label.text = L.t("測距 %.2f m") % m
		range_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
		hint_label.text = L.t("對準牆面，平著量。")
		return
	if r.plan < 0.0:
		range_label.text = L.t("測距 %.2f m　｜　圖上 沒有牆") % m
	else:
		range_label.text = L.t("測距 %.2f m　｜　圖上 %.2f m　｜　差 %.2f m") % [m, r.plan, r.diff]
	if r.mismatch:
		if building:
			building.story.emit("mismatch")
		range_label.add_theme_color_override("font_color", red)
		hint_label.text = (L.t("與建照圖不符。") + (L.t("點「噴漆」噴上拆") if touch_ui else L.t("按左鍵噴上「拆」"))) if m < 2.6 else L.t("與建照圖不符。走近一點。")
	else:
		range_label.add_theme_color_override("font_color", ok)
		hint_label.text = L.t("符合建照圖")

func _on_caught() -> void:
	if building:
		building.story.emit("caught")
	var f: int = player.current_floor() if player else 0
	caught_label.text = L.t("你已被登記為本戶住戶\n\n高雄市苓雅區永泰街七十七號%s") % (L.t("頂樓") if f >= building.floors else L.t("%d樓") % (f + 1))
	var tw := create_tween()
	tw.tween_interval(0.7)    # its face first (scares.gd), then the dark
	tw.tween_property(caught_layer, "color:a", 1.0, 0.35)
	tw.parallel().tween_property(caught_label, "modulate:a", 1.0, 0.8)
	tw.tween_interval(2.8)
	tw.tween_callback(func(): player.respawn())
	tw.tween_property(caught_label, "modulate:a", 0.0, 0.6)
	tw.parallel().tween_property(caught_layer, "color:a", 0.0, 1.4)

func _on_ending() -> void:
	# with the easter eggs loaded they say which ending this is (eggs._begin): in 《拆除完畢》 you
	# still walk all the way down, so the controls must stay
	if building == null or building.eggs == null:
		begin_ending()

## An ending has started (eggs.gd draws the rest): the controls go away. walk_out: the case is
## closed but you still have to walk down the stairs yourself, so the stick and the buttons stay
## (on a phone there is no other way to move) until the card comes.
func begin_ending(walk_out: bool = false) -> void:
	if walk_out:
		plan_view.visible = false
		if tut_panel:
			tut_panel.visible = false
		range_label.text = ""
		return
	_ending = true
	if touch:
		touch.visible = false
	plan_view.visible = false
	if tut_panel:
		tut_panel.visible = false
	range_label.text = ""
	hint_label.text = ""


func _final_card() -> void:
	end_label.text = L.t("違　建\n\n感謝遊玩")
	end_label.add_theme_color_override("font_color", Color(0.6, 0.06, 0.04))


# ==========================================================================================
# the permit drawing (建照圖) for the floor you're on
# ==========================================================================================

class PlanView extends Control:
	var hud
	var in_hand := false   # drawn onto the paper in the left hand: the whole viewport is the sheet

	## A hand-drawn red person, the way an inspector marks something to come down.
	func _red_figure(c: Vector2, s: float) -> void:
		var red := Color(0.8, 0.05, 0.04, 0.9)
		var h := s * 1.1
		var w := 2.2
		var j := func(v: Vector2) -> Vector2:
			return v + Vector2(sin(v.y * 0.7) * 1.2, cos(v.x * 0.9) * 1.0)
		draw_arc(c + Vector2(0, -h * 0.42), h * 0.13, 0.2, TAU + 0.1, 18, red, w)
		draw_line(j.call(c + Vector2(0, -h * 0.29)), j.call(c + Vector2(0.5, h * 0.12)), red, w)
		draw_line(j.call(c + Vector2(0, -h * 0.2)), j.call(c + Vector2(-h * 0.22, -h * 0.02)), red, w)
		draw_line(j.call(c + Vector2(0, -h * 0.2)), j.call(c + Vector2(h * 0.22, h * 0.0)), red, w)
		draw_line(j.call(c + Vector2(0.5, h * 0.12)), j.call(c + Vector2(-h * 0.16, h * 0.46)), red, w)
		draw_line(j.call(c + Vector2(0.5, h * 0.12)), j.call(c + Vector2(h * 0.15, h * 0.47)), red, w)
		draw_string(get_theme_default_font(), c + Vector2(h * 0.24, -h * 0.25), "待拆", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, red)     # zh only

	func _draw() -> void:
		if hud == null or hud.building == null or hud.player == null:
			return
		var b = hud.building
		var p = hud.player
		var f: int = p.current_floor()
		var vs := size
		var r := Rect2(Vector2(30, 34), Vector2(vs.x - 60, vs.y - 34 - 222))
		# an old print: yellowed, folded in four, a ruled border with the wide binding edge
		draw_rect(Rect2(Vector2.ZERO, vs), PAPER)
		for k: float in [0.0, 5.0]:
			var fold := Color(0.58, 0.56, 0.48, 0.45) if k == 0.0 else Color(0.9, 0.89, 0.8, 0.5)
			draw_line(Vector2(0, vs.y * 0.5 + k), Vector2(vs.x, vs.y * 0.5 + k), fold, 4.0)
			draw_line(Vector2(vs.x * 0.5 + k, 0), Vector2(vs.x * 0.5 + k, vs.y), fold, 3.0)
		draw_rect(Rect2(Vector2(24, 24), vs - Vector2(48, 48)), INK, false, 3.4)
		draw_rect(Rect2(Vector2(12, 12), vs - Vector2(24, 24)), Color(INK, 0.5), false, 1.2)
		# plan coordinates: Godot x in [-6, 6], z in [-18, 0]. The drawing turns with you, the way
		# you'd hold a map (where you face is up), and the whole floor always fits on the sheet:
		# the scale is worked out from the turned outline, so nothing is ever cut off. The title
		# block, the area table and the stamps belong to the sheet and stay put.
		var pp: Vector3 = p.global_position
		var fwd: Vector3 = -p.global_transform.basis.z
		var dir := Vector2(fwd.x, fwd.z).normalized()
		var th := -PI * 0.5 - atan2(dir.y, dir.x)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		# (with room round the building for the grid's bubbles and the dimension strings)
		for corner: Vector2 in [Vector2(-7.0, 2.7), Vector2(7.7, 2.7), Vector2(7.7, -18.5), Vector2(-7.0, -18.5)]:
			var q := Vector2(corner.x, corner.y + 9.0).rotated(th)
			lo = lo.min(q)
			hi = hi.max(q)
		_s = minf(r.size.x / (hi.x - lo.x), r.size.y / (hi.y - lo.y))
		_th = th
		_centre = r.get_center() - (lo + hi) * 0.5 * _s
		var s := _s
		var ink := INK
		if f >= b.floors:
			_axes(false)
			_walls(b.plan_for(f))
			_word(560, 0, "樓梯間", 22)
			_word(900, -380, "屋頂平臺", 26)
			_word(900, 380, "屋頂平臺", 26)
			_word(1300, 0, "天井", 20)
			_stairs(false, true)
		elif f <= 0:
			_axes(true)
			_ground(b.plan_for(0))
		else:
			_axes(false)
			_storey(b.plan_for(f))
		# marked walls
		for a in b.anomalies:
			if a.marked and a.floor == f:
				var c: Vector3 = a.center
				var q := _at(Vector2(c.x, c.z))
				draw_line(q + Vector2(-10, -10), q + Vector2(10, 10), Color(0.85, 0.05, 0.05), 4.0, true)
				draw_line(q + Vector2(-10, 10), q + Vector2(10, -10), Color(0.85, 0.05, 0.05), 4.0, true)
		# someone drew a figure on the drawing, in red: 待拆
		if b.eggs:
			var mk: Dictionary = b.eggs.plan_mark_for(f)
			if not mk.is_empty() and r.has_point(_at(mk.pos)):
				_red_figure(_at(mk.pos), s * 1.15)
		# you: a red arrow where you stand, always pointing up the sheet
		var me := _at(Vector2(pp.x, pp.z)).clamp(r.position + Vector2(18, 26), r.end - Vector2(18, 18))
		_north(Vector2(r.position.x + 34, r.end.y - 52))
		var red := Color(0.85, 0.1, 0.05)
		draw_colored_polygon(PackedVector2Array([me + Vector2(0, -24), me + Vector2(15, 15), me + Vector2(0, 6), me + Vector2(-15, 15)]), red)
		_title_block(b, f, Rect2(24, vs.y - 214, vs.x - 48, 190))

	const INK := Color(0.09, 0.15, 0.42, 0.96)
	const PAPER := Color(0.8, 0.79, 0.7)
	var _s := 40.0
	var _th := 0.0
	var _centre := Vector2.ZERO

	## Godot (x, z) on the sheet.
	func _at(v: Vector2) -> Vector2:
		return _centre + (Vector2(v.x, v.y + 9.0) * _s).rotated(_th)

	## Plan centimetres (x into the building from the street, y to its right) on the sheet.
	func _c(x: float, y: float) -> Vector2:
		return _at(Vector2(y * 0.01, -x * 0.01))

	func _ln(x0: float, y0: float, x1: float, y1: float, w: float = 1.6, a: float = 1.0) -> void:
		draw_line(_c(x0, y0), _c(x1, y1), Color(INK, INK.a * a), w, true)

	## 點鏈線 (long, dot, long): centre lines and boundaries.
	func _chain(x0: float, y0: float, x1: float, y1: float, w: float = 1.2, a: float = 0.55) -> void:
		var p0 := _c(x0, y0)
		var p1 := _c(x1, y1)
		var n := p0.distance_to(p1)
		var u := (p1 - p0) / maxf(n, 0.001)
		var at := 0.0
		while at < n:
			draw_line(p0 + u * at, p0 + u * minf(at + 20.0, n), Color(INK, a), w, true)
			if at + 27.0 < n:
				draw_line(p0 + u * (at + 25.0), p0 + u * (at + 28.0), Color(INK, a), w, true)
			at += 33.0

	func _dash(x0: float, y0: float, x1: float, y1: float, w: float = 1.4) -> void:
		draw_dashed_line(_c(x0, y0), _c(x1, y1), INK, w, 9.0, true, true)

	## A word standing upright on the sheet, on a patch of clear paper.
	func _word(x: float, y: float, t: String, fs: int, col: Color = INK) -> void:
		_text(_c(x, y), t, fs, col, 0.0, true)

	## A smaller word set above or below another on the sheet, however the drawing is turned.
	func _note(x: float, y: float, down: float, t: String, fs: int) -> void:
		_text(_c(x, y) + Vector2(0, down), t, fs, INK, 0.0, true)

	## A word written along the front of the house.
	func _along(x: float, y: float, t: String, fs: int) -> void:
		var a := (_c(x, 100) - _c(x, 0)).angle()
		if absf(wrapf(a, -PI, PI)) > PI * 0.5 + 0.01:
			a += PI
		_text(_c(x, y), t, fs, INK, a, true)

	func _text(at: Vector2, t0: String, fs: int, col: Color, turn: float = 0.0, clear: bool = false) -> void:
		var font := get_theme_default_font()
		var t := L.t(t0)
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if t != t0:
			# in another language the word keeps to about the room the Chinese one had
			var room := maxf(font.get_string_size(t0, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 1.35, fs * 2.6)
			if w > room:
				fs = maxi(int(fs * 0.6), int(fs * room / w))
				w = font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_set_transform(at, turn)
		if clear:
			draw_rect(Rect2(-w * 0.5 - 3, -fs * 0.55, w + 6, fs * 1.1), Color(PAPER, 0.85))
		draw_string(font, Vector2(-w * 0.5, fs * 0.37), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		draw_set_transform(Vector2.ZERO)

	## Walls as they are drawn on a permit drawing: two lines, the thickness between them hatched.
	func _walls(segs: Array) -> void:
		var w := maxf(_s * 0.17, 6.0)
		for sg in segs:
			var a := _at(sg[1])
			var c := _at(sg[2])
			var u := (c - a).normalized() * 1.0
			draw_line(a - u, c + u, INK, w)
		for sg in segs:
			var a := _at(sg[1])
			var c := _at(sg[2])
			var u := (c - a).normalized()
			draw_line(a + u * 0.6, c - u * 0.6, Color(0.55, 0.58, 0.64), w - 3.6)

	func _bubble(x: float, y: float, t: String) -> void:
		var c := _c(x, y)
		draw_circle(c, 14.0, PAPER)
		draw_arc(c, 14.0, 0, TAU, 28, INK, 1.8, true)
		_text(c, t, 17, INK)

	## The column grid and the dimension strings (公分), along one side and across the front.
	func _axes(street: bool) -> void:
		var xs := [0, 300, 606, 1006, 1256, 1506, 1800]
		var ys := [-600, -150, 150, 600]
		for i in xs.size():
			_chain(xs[i], -645, xs[i], 640)
			_bubble(xs[i], -665, str(i + 1))
		for i in ys.size():
			_chain(-60, ys[i], 1815, ys[i])
			_bubble(-175, ys[i], "ABCD"[i])
		for i in xs.size() - 1:
			_dim(xs[i], 672, xs[i + 1], 672, str(xs[i + 1] - xs[i]))
		_dim(0, 735, 1800, 735, "1800")
		for i in 3:
			_dim(-95, ys[i], -95, ys[i + 1], str(ys[i + 1] - ys[i]))
		if not street:
			_along(-225, 0, "永泰街側", 17)

	func _dim(x0: float, y0: float, x1: float, y1: float, t: String) -> void:
		var a := _c(x0, y0)
		var c := _c(x1, y1)
		draw_line(a, c, Color(INK, 0.8), 1.3, true)
		var tick := Vector2(7, -7).rotated((c - a).angle())
		for e: Vector2 in [a, c]:
			draw_line(e - tick, e + tick, INK, 2.0, true)
		var ang := (c - a).angle()
		if absf(wrapf(ang, -PI, PI)) > PI * 0.5 + 0.01:
			ang += PI
		_text((a + c) * 0.5, t, 17, INK, ang, true)

	## A door: the leaf standing open and the quarter circle it sweeps.
	func _door(hx: float, hy: float, along: Vector2, into: Vector2, w: float) -> void:
		var h := _c(hx, hy)
		var leaf := _c(hx + into.x * w, hy + into.y * w)
		var shut := _c(hx + along.x * w, hy + along.y * w)
		draw_line(h, leaf, INK, 2.4, true)
		var a0 := (leaf - h).angle()
		var a1 := a0 + wrapf((shut - h).angle() - a0, -PI, PI)
		draw_arc(h, h.distance_to(leaf), a0, a1, 14, Color(INK, 0.75), 1.3, true)

	## A window in a wall: three thin lines across the opening.
	func _window(x0: float, y0: float, x1: float, y1: float) -> void:
		var n := Vector2(y1 - y0, x1 - x0).normalized() * 6.0
		for k: float in [-1.0, 0.0, 1.0]:
			_ln(x0 + n.x * k, y0 + n.y * k, x1 + n.x * k, y1 + n.y * k, 1.4)

	func _stairs(up: bool, down: bool) -> void:
		for i in 11:
			_ln(400 + 30 * i, -142, 400 + 30 * i, -8, 1.2, 0.85)
			_ln(400 + 30 * i, 8, 400 + 30 * i, 142, 1.2, 0.85)
		for y: float in [-8.0, 8.0]:
			_ln(400, y, 700, y, 1.4)
		if up:
			_arrow([Vector2(385, -75), Vector2(750, -75), Vector2(750, 75), Vector2(430, 75)])
			_word(372, -75, "上", 19)
			# the break line: the flight is cut here, a metre and a half up
			_ln(560, -142, 600, -80, 1.8)
			_ln(600, -80, 575, -68, 1.8)
			_ln(575, -68, 615, -8, 1.8)
		if down:
			_word(372, 75, "下", 19)

	func _arrow(pts: Array) -> void:
		for i in pts.size() - 1:
			_ln(pts[i].x, pts[i].y, pts[i + 1].x, pts[i + 1].y, 1.8)
		var e := _c(pts[-1].x, pts[-1].y)
		var d := (e - _c(pts[-2].x, pts[-2].y)).normalized()
		draw_colored_polygon(PackedVector2Array([e, e - d * 13 + d.orthogonal() * 5, e - d * 13 - d.orthogonal() * 5]), INK)

	## 壹層: the arcade with its columns, the building line and the street, two shops behind roller
	## shutters, the stair hall between them.
	func _ground(segs: Array) -> void:
		# the street
		_chain(0, -640, 0, 640, 2.4, 0.9)
		_ln(-60, -620, -60, 620, 1.2, 0.7)
		_word(-28, -470, "建築線", 17)
		_along(-232, 0, "永泰街　八公尺計畫道路", 18)
		_walls(segs)
		# what is not a wall you can measure but is on every ground floor plan: the shells of the two
		# shops with their back rooms, the wall behind the stairs, the wall of the back yard
		var shells: Array = []
		var wall := func(x0: float, y0: float, x1: float, y1: float) -> void:
			shells.append([0, Vector2(y0 * 0.01, -x0 * 0.01), Vector2(y1 * 0.01, -x1 * 0.01)])
		for sd: float in [-1.0, 1.0]:
			wall.call(300, sd * 594, 1794, sd * 594)                # the party wall
			wall.call(812, sd * 156, 1090, sd * 156)                # along the yard, a door in it
			wall.call(1180, sd * 156, 1794, sd * 156)
			wall.call(1794, sd * 594, 1794, sd * 45)                # the back wall, a gate in the middle
			wall.call(1400, sd * 156, 1400, sd * 300)               # the back rooms
			wall.call(1400, sd * 380, 1400, sd * 594)
			wall.call(1400, sd * 420, 1500, sd * 420)               # the lavatory, a door in its side
			wall.call(1575, sd * 420, 1794, sd * 420)
			wall.call(1640, sd * 420, 1640, sd * 594)
		_walls(shells)
		for sd: float in [-1.0, 1.0]:
			# 柱: 50 x 50, solid
			for y: float in [150.0, 575.0]:
				for x: float in [25.0, 303.0, 1006.0, 1770.0]:
					var pts := PackedVector2Array()
					var k := 1.0 if x < 100.0 else 0.6
					for q: Vector2 in [Vector2(-25, -25), Vector2(25, -25), Vector2(25, 25), Vector2(-25, 25)]:
						pts.append(_c(x + q.x * k, sd * y + q.y * k))
					draw_colored_polygon(pts, INK)
			_dash(300, sd * 175, 300, sd * 560, 2.0)
			_dash(309, sd * 175, 309, sd * 560, 1.2)
			_word(335, sd * 440, "鐵捲門", 16)
			_door(1400, sd * 300, Vector2(0, sd), Vector2(-1, 0), 80)      # to the store room
			_door(1500, sd * 420, Vector2(1, 0), Vector2(0, -sd), 75)      # to the lavatory
			_door(1090, sd * 156, Vector2(1, 0), Vector2(0, sd), 90)       # to the yard
			_door(1794, sd * 45, Vector2(0, -sd), Vector2(-1, 0), 45)      # the gate, two leaves
			_window(1794, sd * 200, 1794, sd * 380)
			_window(1794, sd * 470, 1794, sd * 550)
			_window(860, sd * 156, 960, sd * 156)
			_window(1230, sd * 156, 1350, sd * 156)
			# 廁所: a squat pan in its own stall, a basin outside it
			_oval(1720, sd * 510, 30, 14)
			_box(1450, sd * 545, 1500, sd * 588)
			_oval(1475, sd * 566, 15, 13)
			_word(1575, sd * 520, "廁所", 17)
			_word(1690, sd * 290, "倉庫", 20)
			# 流理臺 along the back of the shop
			_box(1200, sd * 540, 1380, sd * 588)
			_oval(1330, sd * 564, 22, 15)
			_word(1290, sd * 480, "茶水", 16)
			_word(760, sd * 375, "店舖", 28)
			_note(760, sd * 375, 26, "49.23 m²", 15)
			_note(760, sd * 375, -28, "機車行" if sd > 0.0 else "五金行", 18)
			_word(1000, sd * 440, "FL +15", 14)
			_word(175, sd * 375, "騎樓", 26)
			_note(175, sd * 375, 23, "淨寬 250", 14)
			# the gutter along the arcade and round the yard
			_dash(12, sd * 178, 12, sd * 550, 1.2)
			_dash(830, sd * 134, 1775, sd * 134, 1.2)
		_word(150, 0, "騎樓", 22)
		_window(806, -100, 806, 100)
		# 化糞池 under the back yard, dashed because it is under the floor
		for e: Array in [[1220, -100, 1220, 100], [1440, -100, 1440, 100], [1220, -100, 1440, -100], [1220, 100, 1440, 100], [1330, -100, 1330, 100]]:
			_dash(e[0], e[1], e[2], e[3])
		_oval(1275, 0, 16, 16)
		_word(1385, 0, "化糞池", 17)
		# the water main comes in to a tank below, the pump beside it
		_box(850, -105, 960, 20)
		_ln(850, -105, 960, 20, 1.0, 0.7)
		_ln(960, -105, 850, 20, 1.0, 0.7)
		_note(905, -42, 0, "蓄水池", 14)
		_oval(900, 72, 20, 20)
		_note(900, 72, -19, "抽水機", 13)
		_word(1590, 0, "後院", 22)
		_note(1590, 0, 21, "GL ±0", 14)
		_along(1838, 0, "後巷（防火間隔）", 15)
		_stairs(true, false)
		_word(340, 0, "樓梯間", 16)
		# the meters by the door, the letter boxes on the stairwell wall
		_box(279, -147, 288, -113)
		_word(248, -205, "電錶", 16)
		_box(450, 122, 610, 146)
		_word(530, 215, "信箱", 16)
		# where the section is cut: 甲－甲
		for x: float in [-30.0, 1830.0]:
			_ln(x, -375, x + (35.0 if x < 0.0 else -35.0), -375, 3.0)

	## 指北: it turns with the drawing (the house sits north of the street).
	func _north(at: Vector2) -> void:
		var u := (_c(100, 0) - _c(0, 0)).normalized()
		draw_arc(at, 17, 0, TAU, 28, INK, 1.4, true)
		draw_colored_polygon(PackedVector2Array([at + u * 24, at - u * 14 + u.orthogonal() * 8, at - u * 8]), INK)
		draw_polyline(PackedVector2Array([at + u * 24, at - u * 14 - u.orthogonal() * 8, at - u * 8]), INK, 1.4, true)
		_text(at + u * 34, "北", 15, INK, 0.0, true)

	func _box(x0: float, y0: float, x1: float, y1: float) -> void:
		_ln(x0, y0, x1, y0); _ln(x1, y0, x1, y1); _ln(x1, y1, x0, y1); _ln(x0, y1, x0, y0)

	func _oval(x: float, y: float, rx: float, ry: float) -> void:
		var pts := PackedVector2Array()
		for i in 21:
			pts.append(_c(x + cos(TAU * i / 20.0) * rx, y + sin(TAU * i / 20.0) * ry))
		draw_polyline(pts, INK, 1.6, true)

	## A floor of two flats.
	func _storey(segs: Array) -> void:
		_walls(segs)
		_stairs(true, true)
		_word(350, 0, "樓梯間", 18)
		_word(145, 0, "天井", 20)
		_word(1300, 0, "天井", 20)
		_window(294, -90, 294, 90)
		for sd: float in [-1.0, 1.0]:
			_window(8, sd * 230, 8, sd * 530)
			_window(1792, sd * 350, 1792, sd * 530)
			for w: Array in [[80, 220], [1060, 1140], [1300, 1440], [1600, 1700]]:
				_window(w[0], sd * 156, w[1], sd * 156)
			_door(310, sd * 158, Vector2(1, 0), Vector2(0, sd), 80)
			for x: float in [612.0, 1012.0, 1262.0, 1512.0]:
				_door(x + 30, sd * 276, Vector2(1, 0), Vector2(0, sd), 80)
			_word(330, sd * 400, "客廳", 26)
			_word(850, sd * 440, "臥室", 24)
			_word(1130, sd * 370, "浴廁", 20)
			_word(1385, sd * 420, "廚房", 20)
			_word(1660, sd * 440, "臥室", 24)
			_word(1180, sd * 215, "走道", 17)
			# 浴廁 and 廚房 fittings
			_oval(1215, sd * 500, 24, 16)
			_box(1020, sd * 440, 1090, sd * 585)
			_box(1440, sd * 330, 1494, sd * 585)
			_oval(1467, sd * 520, 17, 24)

	## The frame's foot: who drew it, what it is, the areas, the approval stamp.
	func _title_block(b, f: int, r: Rect2) -> void:
		var thin := Color(INK, 0.8)
		draw_rect(r, PAPER)
		draw_rect(r, INK, false, 2.6)
		var name: String = "屋頂平面圖" if f >= b.floors else (["壹層平面圖", "貳層平面圖", "參層平面圖", "肆層平面圖", "伍層平面圖"][clampi(f, 0, 4)])
		var x1 := r.position.x + r.size.x * 0.36
		var x2 := r.position.x + r.size.x * 0.73
		for x: float in [x1, x2]:
			draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), thin, 1.6)
		# 面積計算表
		var y := r.position.y
		_text(Vector2((r.position.x + x1) * 0.5, y + 19), "面積計算表（平方公尺）", 18, INK)
		var rows := [["基地面積", "216.00"], ["壹層面積", "150.36"], ["騎樓面積", "36.00"], ["貳至肆層　每層", "177.72"], ["屋頂突出物", "26.30"]]
		for i in rows.size():
			var yy := y + 38 + i * 30.4
			draw_line(Vector2(r.position.x, yy), Vector2(x1, yy), Color(INK, 0.55), 1.0)
			draw_string(get_theme_default_font(), Vector2(r.position.x + 12, yy + 22), L.t(rows[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, INK)
			draw_string(get_theme_default_font(), Vector2(x1 - 92, yy + 22), rows[i][1], HORIZONTAL_ALIGNMENT_RIGHT, 80, 18, INK)
		# the drawing's own name
		var mid := (x1 + x2) * 0.5
		_text(Vector2(mid, y + 22), "建造執照附圖", 20, INK)
		draw_line(Vector2(x1, y + 40), Vector2(x2, y + 40), thin, 1.2)
		_text(Vector2(mid, y + 73), name, 36, INK)
		draw_line(Vector2(x1, y + 104), Vector2(x2, y + 104), thin, 1.2)
		_text(Vector2(mid, y + 123), "永泰街七十七號　四層公寓新建工程", 16, INK)
		draw_line(Vector2(x1, y + 140), Vector2(x2, y + 140), thin, 1.2)
		_text(Vector2(mid - 60, y + 165), "比例 1/100", 19, INK)
		_text(Vector2(mid + 78, y + 165), L.t("圖號 A-%d") % (clampi(f, 0, 9) + 1), 19, INK)
		# 核准: the round stamp and the architect's seal, in red, not quite straight
		var red := Color(0.76, 0.1, 0.08, 0.85)
		var c := Vector2(x2 + 78, y + 72)
		draw_arc(c, 54, 0, TAU, 48, red, 3.6, true)
		draw_arc(c, 47, 0, TAU, 48, red, 1.4, true)
		_text(c + Vector2(0, -24), "工務局", 18, red, -0.12)     # zh only
		_text(c, "66.8.12", 21, red, -0.12)
		_text(c + Vector2(0, 25), "核　准", 18, red, -0.12)     # zh only
		draw_set_transform(Vector2(x2 + 172, y + 74), 0.07)
		draw_rect(Rect2(-29, -40, 58, 80), red, false, 3.4)
		for i in 4:
			draw_string(get_theme_default_font(), Vector2(-24 + 26 * (1 - i / 2), -8 + 32 * (i % 2)), "建築師印"[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 23, red)     # zh only
		draw_set_transform(Vector2.ZERO)
		_text(Vector2((x2 + r.end.x) * 0.5, y + 152), "民國六十六年", 18, INK)
		_text(Vector2((x2 + r.end.x) * 0.5, y + 175), "單位：公分", 15, INK)


# ==========================================================================================
# touch controls
# ==========================================================================================

class TouchPad extends Control:
	## Flat, quiet buttons: a dark disc, a thin ring, one word. Laid out from the safe area's
	## own size, so they keep their places on every screen shape and stay off the camera hole.
	var hud
	var stick_id := -1
	var stick_origin := Vector2.ZERO
	var stick_pos := Vector2.ZERO
	var look_id := -1
	var look_last := Vector2.ZERO
	var held := {}         # touch index -> button id
	var _flash := {}       # button id -> seconds left of the tap highlight

	func unit() -> float:
		return clampf(minf(size.y / 8.0, size.x / 13.0), 48.0, 140.0)

	func stick_radius() -> float:
		return unit() * 0.85

	func _buttons() -> Array:
		var s := size
		var u := unit()
		var p := u * 0.3
		var rx := s.x - p
		var by := s.y - p
		# the right thumb rests on 互動 in the corner; what it needs most often sits in an arc
		# round it, one short reach away (噴漆 to the left, 測距 up-left, 跳 straight up), the
		# drawing a little further out; 蹲 by the left thumb; the rare ones along the top
		var all := [
			{"id": "use", "label": "互動", "c": Vector2(rx - 1.1 * u, by - 1.1 * u), "r": u * 0.92},
			{"id": "spray", "label": "噴漆", "c": Vector2(rx - 3.0 * u, by - 0.82 * u), "r": u * 0.72},
			{"id": "range", "label": "測距", "c": Vector2(rx - 2.75 * u, by - 2.62 * u), "r": u * 0.72},
			{"id": "jump", "label": "跳", "c": Vector2(rx - 0.86 * u, by - 3.02 * u), "r": u * 0.66},
			{"id": "plan", "label": "建照圖", "c": Vector2(rx - 4.55 * u, by - 1.55 * u), "r": u * 0.62},
			{"id": "crouch", "label": "蹲", "c": Vector2(p + 0.65 * u, s.y * 0.5 + 0.2 * u), "r": u * 0.6},
			{"id": "menu", "label": "暫停", "c": Vector2(rx - 0.5 * u, p * 0.4 + 0.5 * u), "r": u * 0.48},
			{"id": "flash", "label": "手電筒", "c": Vector2(rx - 1.75 * u, p * 0.4 + 0.5 * u), "r": u * 0.48},
		]
		# reading a paper takes the whole screen: only what is of use there stays
		return [all[0], all[6]] if hud._sub_strip else all

	func _hit(p: Vector2) -> String:
		var best := ""
		var bd := INF
		for b in _buttons():
			var d: float = p.distance_to(b.c) / b.r
			if d < 1.12 and d < bd:
				bd = d
				best = b.id
		return best

	func _input(ev: InputEvent) -> void:
		if not visible:
			return
		var e := make_input_local(ev)   # the pad sits inside the safe area, not at the screen corner
		if e is InputEventScreenTouch:
			if e.pressed:
				var id := _hit(e.position)
				if id != "":
					held[e.index] = id
					_press(id, true)
				elif e.position.x < size.x * 0.45 and stick_id < 0:
					stick_id = e.index
					stick_origin = e.position
					stick_pos = e.position
				elif look_id < 0:
					look_id = e.index
					look_last = e.position
			else:
				if held.has(e.index):
					_press(held[e.index], false)
					held.erase(e.index)
				if e.index == stick_id:
					stick_id = -1
					hud.player.touch_move = Vector2.ZERO
				if e.index == look_id:
					look_id = -1
			queue_redraw()
		elif e is InputEventScreenDrag:
			if e.index == stick_id:
				stick_pos = e.position
				var v: Vector2 = (stick_pos - stick_origin) / stick_radius()
				hud.player.touch_move = v.limit_length(1.0)
				queue_redraw()
			elif e.index == look_id:
				hud.player.touch_look += (e.position - look_last) * 1.4
				look_last = e.position

	func _press(id: String, down: bool) -> void:
		var p = hud.player
		if down:
			_flash[id] = 0.18
		match id:
			"range":
				# a tap raises the rangefinder and a tap lowers it: the thumb is free to aim
				if down: hud.touch_range = not hud.touch_range
			"spray":
				if down: p.spray()
			"use":
				if down: p.open()
			"jump":
				if down: p.jump()
			"flash":
				if down: p.toggle_flashlight()
			"plan":
				if down: hud.toggle_plan()
			"crouch":
				if down: p.toggle_crouch()
			"menu":
				if down:
					held.clear()
					hud.touch_range = false
					stick_id = -1
					look_id = -1
					hud.player.touch_move = Vector2.ZERO
					hud.open_pause()

	func _is_on(id: String) -> bool:
		var p = hud.player
		match id:
			"flash": return p.flashlight_on
			"range": return hud.touch_range
			"crouch": return p.crouch_toggled
			"plan": return hud.plan_view.visible
			"use": return hud.use_target != "" or p.building.papers.reading()
		return false

	func _draw() -> void:
		var font := get_theme_default_font()
		for b in _buttons():
			var down: bool = b.id in held.values() or _flash.get(b.id, 0.0) > 0.0
			var on := _is_on(b.id)
			var fill := Color(1, 1, 1, 0.34) if down else (Color(0.95, 0.9, 0.72, 0.4) if on else Color(0.04, 0.04, 0.05, 0.36))
			draw_circle(b.c, b.r, fill)
			draw_arc(b.c, b.r - 0.75, 0, TAU, 48, Color(1, 1, 1, 0.75 if on or down else 0.42), 1.5, true)
			var text: String = L.t(b.label)
			var fs := int(clampf(b.r * (0.42 if text.length() <= 2 else 0.36), 14.0, 40.0))
			var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			if sz.x > b.r * 1.72:       # a longer word in another language: as large as the button allows
				fs = maxi(11, int(fs * b.r * 1.72 / sz.x))
				sz = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			draw_string(font, b.c + Vector2(-sz.x * 0.5, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.92))
		var R := stick_radius()
		if stick_id >= 0:
			draw_circle(stick_origin, R, Color(0.04, 0.04, 0.05, 0.25))
			draw_arc(stick_origin, R, 0, TAU, 48, Color(1, 1, 1, 0.4), 1.5, true)
			draw_circle(stick_origin + (stick_pos - stick_origin).limit_length(R), R * 0.38, Color(1, 1, 1, 0.32))
		elif not hud._sub_strip:
			var c := Vector2(maxf(size.x * 0.17, unit() * 2.6), size.y - R - unit() * 0.45)
			draw_arc(c, R, 0, TAU, 48, Color(1, 1, 1, 0.2), 1.5, true)

	func _process(dt: float) -> void:
		for k in _flash.keys():
			_flash[k] -= dt
			if _flash[k] <= 0.0:
				_flash.erase(k)
		queue_redraw()
