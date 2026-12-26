extends Control
## Settings / pause menu. Works with a mouse, a gamepad and fingers (big rows, big buttons).

const L := preload("res://scripts/lang.gd")
signal closed

var settings: GameSettings
var main: Node
var in_game := false
var touch_ui := false
var _list: VBoxContainer
var _scroll: ScrollContainer
var _title: Label
var _resume: Button
var _home: Button
var _home_armed_ms := -100000
var _rows := {}          # key -> control, so presets can refresh the switches
var _fs := 22
var _opened_frame := -1
var _opened_ms := 0

func _init(s: GameSettings, m: Node, touch: bool) -> void:
	settings = s
	main = m
	touch_ui = touch
	_fs = 26 if touch else 22
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = FolkUI.theme()

## Paused in the game: the building stays behind the menu, out of focus.
const BLUR := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 6.0;
	vec3 c = vec3(0.0);
	for (int i = -2; i <= 2; i++) {
		for (int j = -2; j <= 2; j++) {
			c += textureLod(screen_tex, SCREEN_UV + vec2(float(i), float(j)) * px, 3.0).rgb;
		}
	}
	c /= 25.0;
	COLOR = vec4(c * 0.42, 1.0);
}
"""
var _bg: ColorRect
var _outer: MarginContainer

## Room for the camera hole and the rounded corners (left, top, right, bottom): the backdrop
## reaches the very edge, the words and buttons keep clear of it.
func inset(m: Vector4) -> void:
	if _outer == null:
		return
	var side := 20.0 if touch_ui else 120.0
	_outer.add_theme_constant_override("margin_left", roundi(side + m.x))
	_outer.add_theme_constant_override("margin_right", roundi(side + m.z))
	_outer.add_theme_constant_override("margin_top", roundi(28.0 + m.y))
	_outer.add_theme_constant_override("margin_bottom", roundi(20.0 + m.w))

var _blur: ShaderMaterial

func _ready() -> void:
	_bg = ColorRect.new()
	_bg.color = Color(0.02, 0.02, 0.02, 0.97)
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_bg)
	var sh := Shader.new()
	sh.code = BLUR
	_blur = ShaderMaterial.new()
	_blur.shader = sh
	var outer := MarginContainer.new()
	_outer = outer
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		outer.add_theme_constant_override("margin_" + side, 48 if touch_ui else 120)
	outer.add_theme_constant_override("margin_top", 28)
	outer.add_theme_constant_override("margin_bottom", 20)
	if not touch_ui:
		# a pair of couplets in the margins, where there is room for them: 上聯 on the right
		for side in [-1, 1]:
			var cp := FolkUI.Couplet.new("國泰民安" if side < 0 else "風調雨順", 58, 300)     # zh only
			cp.set_anchors_preset(Control.PRESET_CENTER_LEFT if side < 0 else Control.PRESET_CENTER_RIGHT)
			cp.offset_left = 30 if side < 0 else -88
			cp.offset_right = cp.offset_left + 58
			cp.offset_top = -150
			cp.offset_bottom = 150
			add_child(cp)
	add_child(outer)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	outer.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_title = Label.new()
	_title.text = L.t("設定")
	_title.add_theme_font_size_override("font_size", _fs + 14)
	_title.add_theme_color_override("font_color", Color(0.95, 0.94, 0.9))
	head.add_child(_title)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	_home = _button("回主畫面", _home_pressed)
	_home.custom_minimum_size.x = 190 if touch_ui else 150
	head.add_child(_home)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(14, 0)
	head.add_child(gap2)
	_resume = _button("繼續", _close_pressed)
	head.add_child(_resume)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_scroll = scroll
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)
	_build_rows()
	inset(Vector4.ZERO)

func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = L.t(t)
	b.add_theme_font_size_override("font_size", _fs)
	b.custom_minimum_size = Vector2(150 if touch_ui else 120, 64 if touch_ui else 44)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	return b

func _section(t: String) -> void:
	var l := Label.new()
	l.text = L.t(t)
	l.add_theme_font_size_override("font_size", _fs + 2)
	l.add_theme_color_override("font_color", Color(0.75, 0.74, 0.7))
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_list.add_child(l)
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.18)
	line.custom_minimum_size = Vector2(0, 2)
	_list.add_child(line)

func _row(label: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	h.custom_minimum_size = Vector2(0, 64 if touch_ui else 44)
	var l := Label.new()
	l.text = L.t(label)
	l.add_theme_font_size_override("font_size", _fs)
	l.add_theme_color_override("font_color", Color(0.9, 0.9, 0.86))
	l.custom_minimum_size = Vector2(240 if touch_ui else 260, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	_list.add_child(h)
	return h

func _choice(key: String, label: String, names: Array, values: Array, after: Callable = Callable()) -> void:
	var h := _row(label)
	var group := ButtonGroup.new()
	var btns: Array = []
	for i in names.size():
		var b := Button.new()
		b.text = L.t(names[i])
		b.toggle_mode = true
		b.button_group = group
		b.add_theme_font_size_override("font_size", _fs)
		var bw := (110 if touch_ui else 96) if names.size() <= 4 else (84 if touch_ui else 74)
		b.custom_minimum_size = Vector2(bw, 56 if touch_ui else 40)
		b.button_pressed = settings.v[key] == values[i]
		var val = values[i]
		b.pressed.connect(func():
			settings.v[key] = val
			if after.is_valid():
				after.call(val)
			_changed())
		h.add_child(b)
		btns.append(b)
	_rows[key] = {"kind": "choice", "btns": btns, "values": values}

func _toggle(key: String, label: String) -> void:
	var h := _row(label)
	var c := CheckButton.new()
	c.button_pressed = bool(settings.v[key])
	c.text = L.t("開") if c.button_pressed else L.t("關")
	c.add_theme_font_size_override("font_size", _fs)
	c.toggled.connect(func(on: bool):
		settings.v[key] = on
		c.text = L.t("開") if on else L.t("關")
		_changed())
	h.add_child(c)
	_rows[key] = {"kind": "toggle", "ctl": c}

func _slider(key: String, label: String, lo: float, hi: float, step: float, fmt: Callable) -> void:
	var h := _row(label)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(settings.v[key])
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(0, 48 if touch_ui else 32)
	var val := Label.new()
	val.text = fmt.call(s.value)
	val.add_theme_font_size_override("font_size", _fs)
	val.custom_minimum_size = Vector2(90, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(x: float):
		settings.v[key] = x
		val.text = fmt.call(x)
		_changed())
	h.add_child(s)
	h.add_child(val)
	_rows[key] = {"kind": "slider", "ctl": s, "val": val, "fmt": fmt}

const Device := preload("res://scripts/device_info.gd")
var _load_label: Label
var _load_t := 0.0

## 快速設定: five mixes from the best picture (at 30 frames) to the plainest and fastest.
func _mode_row() -> void:
	var h := _row("快速設定")
	var btns: Array = []
	for i in GameSettings.MODES.size():
		var b := Button.new()
		b.text = L.t(GameSettings.MODE_NAMES[i])
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", _fs)
		b.custom_minimum_size = Vector2(118 if touch_ui else 100, 56 if touch_ui else 40)
		var m: String = GameSettings.MODES[i]
		b.pressed.connect(func():
			settings.set_mode(m)
			_refresh()
			_changed())
		h.add_child(b)
		btns.append(b)
	_rows["_mode"] = {"kind": "mode", "btns": btns}
	_note("最高畫質：全部開到最滿，30 FPS。流暢：畫面精簡，影格數跟著螢幕衝到最高。極速：給 144、165Hz 的螢幕，3D 畫面再縮小，全力衝影格率。下面每一項也都可以自己調。")

func _note(t: String) -> Label:
	var l := Label.new()
	l.text = L.t(t)
	l.add_theme_font_size_override("font_size", _fs - 5)
	l.add_theme_color_override("font_color", Color(0.72, 0.71, 0.66))
	l.autowrap_mode = L.wrap_mode()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(l)
	return l

## 裝置負載: the chip, its class, and what the settings are expected to ask of it.
func _update_load() -> void:
	if _load_label == null:
		return
	var d: Dictionary = Device.find(settings.mobile)
	var l: float = Device.load_of(settings.drawn(), d.tier, settings.mobile)
	var w: Array = Device.load_word(l)
	var name_: String = L.chip(d.chip)
	if d.gpu != "" and d.gpu != d.chip:
		name_ += "　" + str(d.gpu)
	_load_label.text = L.t("你的裝置：%s（%s）\n預估負載：約 %d%%，%s　目前 %d FPS（螢幕 %d Hz）") % [name_, L.t(Device.CLASS_NAMES[d.tier]), roundi(l * 100.0), L.t(w[0]), Engine.get_frames_per_second(), roundi(Device.screen_hz())]
	if settings.mobile and not settings.web:
		# what the screen can do, and what the system lets this game have right now
		var g: Array = GameSettings.ScreenRate.granted()
		if g[0] > 0.0:
			_load_label.text += L.t("\n螢幕最高 %d Hz，系統目前給 %d Hz") % [roundi(g[0]), roundi(g[1])]
			if g[1] < g[0] - 2.0 and int(settings.v.fps) in [0, -1, 144, 165]:
				_load_label.text += L.t("。要更高，請到系統設定的「更新率」選最高，並允許這個遊戲使用")
	_load_label.add_theme_color_override("font_color", w[1])

func _process(dt: float) -> void:
	if not visible:
		return
	_load_t -= dt
	if _load_t <= 0.0:
		_load_t = 0.5
		_update_load()

func _pct(x: float) -> String:
	return "%d%%" % roundi(x * 100.0)

## The words on the screen, and the voices: each language in its own words.
func _language_rows() -> void:
	_section("語言")
	var h := _row("介面與字幕")
	for i in L.CODES.size():
		var b := _pick_button(L.NAMES[i], h)
		b.button_pressed = L.code == L.CODES[i]
		b.pressed.connect(func() -> void:
			if main and main.hud:
				main.hud.set_language(L.CODES[i]))
	_voice_row = _row("語音")
	_voice_btns = []
	for i in L.CODES.size():
		var c: String = "" if i == 0 else L.CODES[i]
		if not L.has_voice(c) and not Packs.can_get("voice_" + c):
			continue
		var b := _pick_button(L.t("原音") if i == 0 else L.NAMES[i], _voice_row)
		b.set_meta("voice", c)
		b.pressed.connect(_pick_voice.bind(c))
		_voice_btns.append(b)
	_voice_note = _note("原音：旁白和主任說國語，住戶說台語。選別的語言，整棟樓的人都會換成那個語言的配音，連住戶和新娘也是。")
	_show_voice()

func _pick_button(t: String, h: HBoxContainer) -> Button:
	var b := Button.new()
	b.text = t
	b.toggle_mode = true
	b.add_theme_font_size_override("font_size", _fs)
	b.custom_minimum_size = Vector2(130 if touch_ui else 112, 56 if touch_ui else 40)
	h.add_child(b)
	return b

const Packs := preload("res://shell/packs.gd")
var _voice_row: HBoxContainer
var _voice_btns: Array = []
var _voice_note: Label
var _voice_get: Node

func _show_voice() -> void:
	for b in _voice_btns:
		b.set_pressed_no_signal(b.get_meta("voice") == L.voice)

## Another language for the spoken lines. In the small app its voices are fetched now, once.
func _pick_voice(c: String) -> void:
	if not L.has_voice(c):
		_show_voice()
		if _voice_get != null:
			return
		_voice_get = Packs.new()
		add_child(_voice_get)
		_voice_get.progress.connect(func(got: int, all: int) -> void:
			_voice_note.text = L.t("下載語音包　%d%%") % (100 * got / maxi(1, all)))
		var ok: bool = await _voice_get.fetch(["voice_" + c])
		_voice_get.queue_free()
		_voice_get = null
		_voice_note.text = L.t("語音包下載好了。") if ok else L.t("下載不了語音包。請檢查網路，再按一次。")
		if not ok or not L.has_voice(c):
			return
	L.voice = c
	settings.v.voice_lang = c
	settings.save()
	_show_voice()

## Built again in another language; where the list stood, and whether it is open, stay.
func relang() -> void:
	var was: int = _scroll.scroll_vertical if _scroll else 0
	for c in get_children():
		if c != _voice_get:
			c.free()
	_rows.clear()
	_ready()
	if main and main.hud:
		inset(main.hud.safe_margins)
	if visible:
		_words(in_game)
		_refresh()
		await get_tree().process_frame
		_scroll.scroll_vertical = was

func _build_rows() -> void:
	var m := settings.mobile
	_language_rows()
	_section("畫面")
	_load_label = _note("")
	_mode_row()
	if m:
		# 極致: the furniture casts shadows and the torch has its full beam; heavier on the phone
		_choice("quality", "畫質", ["低", "中", "高", "極致"], [0, 1, 2, 3], _on_preset)
	else:
		_choice("quality", "畫質", ["低", "中", "高"], [0, 1, 2], _on_preset)
	if Packs.here() and not Packs.read("want.json").get("hd", false):
		var h := _row("4K 材質")
		var b := _button("下載完整畫質", func() -> void: pass)
		h.add_child(b)
		var n := _note("現在是基本版。按一下，下次打開 App 時會接著下載 4K 材質和精細模型。")
		b.pressed.connect(func() -> void:
			var w := Packs.read("want.json")
			w["hd"] = true
			Packs.write("want.json", w)
			b.disabled = true
			n.text = L.t("好了。把 App 關掉再打開，就會開始下載。"))
	_slider("scale", "解析度", 0.4, 1.0, 0.05, _pct)
	_toggle("dyn", "穩定影格率")
	_note("影格數掉下來時，把 3D 畫面暫時縮小一點（最多到八成），順了再變回來。關掉就固定在上面的解析度。")
	if settings.metalfx() > 0:
		_toggle("metalfx", "MetalFX 升頻")
		_note("Apple 晶片專用：先畫少一點的點，再由 MetalFX 補成螢幕的完整解析度，特效都保留。關掉就每一點都直接畫，最吃效能。")
	if m and not settings.web:
		_choice("aa", "邊緣平滑", ["自動", "2x", "4x"], [0, 2, 4])
	_slider("brightness", "亮度", -1.0, 1.0, 0.05, func(x: float) -> String: return "%+d" % roundi(x * 10.0))
	_choice("shadow_q", "陰影", ["關", "低", "中", "高"], [0, 1, 2, 3])
	_choice("lights", "光線效果", ["精簡", "標準", "完整"], [0, 1, 2])
	_choice("mirror", "鏡面反射", ["低", "中", "高"], [0, 1, 2])
	_toggle("fog", "霧氣")
	if not m:
		_toggle("gi", "全域照明")
		_toggle("ssao", "環境光遮蔽")
		_toggle("reflections", "地面反光")
	# 跟螢幕: as fast as the screen refreshes (60, 90, 120, 144, 165 Hz...); 無上限: no cap and no
	# vertical sync, as many frames as the device can draw. A browser always paces to the screen.
	if settings.web:
		_choice("fps", "影格率上限", ["30", "60", "90", "120", "144", "165", "跟螢幕"], [30, 60, 90, 120, 144, 165, 0])
	else:
		_choice("fps", "影格率上限", ["30", "60", "90", "120", "144", "165", "跟螢幕", "無上限"], [30, 60, 90, 120, 144, 165, 0, -1])
	if m and not settings.web:
		_note("跟螢幕：畫質照上面的設定。選 144、165 或無上限：影格率優先，跟不上時會先收掉陰影和邊緣平滑，再縮小 3D 畫面，有餘裕就加回來（要開著「穩定影格率」）。")
	if not m:
		_toggle("vsync", "垂直同步")
	_slider("fov", "視野", 55.0, 100.0, 1.0, func(x: float) -> String: return "%d°" % roundi(x))
	_toggle("show_fps", "顯示影格數")
	_toggle("load_note", "負載通知")
	if settings.web or not m:
		# in a browser: the page goes full screen (the browser asks to confirm; Esc leaves it)
		_toggle("fullscreen", "瀏覽器全螢幕" if settings.web else "全螢幕")
	_section("操作")
	_slider("sens", "視角靈敏度", 0.3, 2.5, 0.05, func(x: float) -> String: return "%.2f" % x)
	_toggle("invert_y", "上下反轉")
	_section("聲音")
	_slider("vol_master", "總音量", 0.0, 1.0, 0.05, _pct)
	_slider("vol_sfx", "音效", 0.0, 1.0, 0.05, _pct)
	_slider("vol_voice", "對話語音", 0.0, 1.0, 0.05, _pct)
	_toggle("subtitles", "字幕")
	_report_row()
	var reset := _button("恢復預設", _reset)
	_list.add_child(reset)

## Where a problem is reported: the form on the game's site, opened with the version and the device
## filled in. (lang/site.json is written by the build; a game run from the project has none.)
func _report_row() -> void:
	var site := {}
	if FileAccess.file_exists("res://lang/site.json"):
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://lang/site.json"))
		site = d if d is Dictionary else {}
	if str(site.get("report", "")) == "":
		return
	_section("回報問題")
	var h := _row(L.t("版本 %d") % int(site.get("build", 0)))
	h.add_child(_button("打開回報頁面", func() -> void: OS.shell_open(report_url(site))))
	_note("會用瀏覽器打開官網的表單，版本和裝置型號已經填好，寫下遇到的問題再送出就可以。")

func report_url(site: Dictionary) -> String:
	var on: String = "Web" if settings.web else {"Windows": "Windows", "macOS": "Mac"}.get(OS.get_name(), "Android")
	var info: Dictionary = preload("res://scripts/device_info.gd").find(settings.mobile)
	var what: Array = [OS.get_model_name(), info.get("chip", ""), info.get("gpu", ""), OS.get_name() + " " + OS.get_version()]
	what = what.filter(func(x): return str(x).strip_edges() != "" and str(x) != "GenericDevice")
	var where: String = str(site.report) + ("" if L.code == "zh" else L.code + "/")
	return "%s?v=%d&on=%s&d=%s#report" % [where, int(site.get("build", 0)), on, " / ".join(PackedStringArray(what)).left(120).uri_encode()]

func _on_preset(q) -> void:
	settings.set_preset(int(q))
	_refresh()

func _refresh() -> void:
	for key in _rows:
		var r: Dictionary = _rows[key]
		match r.kind:
			"mode":
				var now := settings.mode()
				for i in r.btns.size():
					r.btns[i].set_pressed_no_signal(GameSettings.MODES[i] == now)
			"choice":
				for i in r.btns.size():
					r.btns[i].set_pressed_no_signal(settings.v[key] == r.values[i])
			"toggle":
				r.ctl.set_pressed_no_signal(bool(settings.v[key]))
				r.ctl.text = L.t("開") if r.ctl.button_pressed else L.t("關")
			"slider":
				r.ctl.set_value_no_signal(float(settings.v[key]))
				r.val.text = r.fmt.call(float(settings.v[key]))

func _reset() -> void:
	var lang := [settings.v.lang, settings.v.voice_lang]      # the language is not a matter of taste
	settings.v = settings.defaults()
	settings.v.lang = lang[0]
	settings.v.voice_lang = lang[1]
	_refresh()
	_changed()

func _changed() -> void:
	settings.apply(main)
	settings.save()
	var r: Dictionary = _rows["_mode"]
	var now := settings.mode()
	for i in r.btns.size():
		r.btns[i].set_pressed_no_signal(GameSettings.MODES[i] == now)
	_update_load()

func _words(game_running: bool) -> void:
	if _bg:
		_bg.material = _blur if game_running else null
	_title.text = L.t("暫停") if game_running else L.t("設定")
	_resume.text = L.t("繼續") if game_running else L.t("返回")
	_home.visible = game_running
	_home.text = L.t("回主畫面")
	_home_armed_ms = -100000

func open(game_running: bool) -> void:
	in_game = game_running
	if _bg:
		_bg.material = _blur if game_running else null
	_words(game_running)
	_refresh()
	visible = true
	_opened_frame = Engine.get_process_frames()
	_opened_ms = Time.get_ticks_msec()
	if game_running:
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_resume.grab_focus()

## Back to the title screen. The night so far is written in the logbook first (the title's 繼續
## picks it up again), and it takes a second press, so a stray tap does not end the game.
func _home_pressed() -> void:
	if Time.get_ticks_msec() - _opened_ms < 400:
		return
	if Time.get_ticks_msec() - _home_armed_ms > 3000:
		_home_armed_ms = Time.get_ticks_msec()
		_home.text = L.t("再按一次確定")
		return
	if main and "saver" in main and main.saver:
		main.saver.save()
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://loading.tscn")

## The finger that tapped 暫停 can land on 繼續 as the menu appears; ignore that tap.
func _close_pressed() -> void:
	if Time.get_ticks_msec() - _opened_ms < 400:
		return
	_close()

func _close() -> void:
	visible = false
	if in_game:
		get_tree().paused = false
		if not touch_ui:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()

func _input(e: InputEvent) -> void:
	if visible and Engine.get_process_frames() != _opened_frame and (e.is_action_pressed("pause") or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START)):
		_close()
		get_viewport().set_input_as_handled()
