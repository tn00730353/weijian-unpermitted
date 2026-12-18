extends Control
## Settings / pause menu. Works with a mouse, a gamepad and fingers (big rows, big buttons).

signal closed

var settings: GameSettings
var main: Node
var in_game := false
var touch_ui := false
var _list: VBoxContainer
var _title: Label
var _resume: Button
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

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.02, 0.97)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var outer := MarginContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		outer.add_theme_constant_override("margin_" + side, 48 if touch_ui else 120)
	outer.add_theme_constant_override("margin_top", 28)
	outer.add_theme_constant_override("margin_bottom", 20)
	add_child(outer)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	outer.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_title = Label.new()
	_title.text = "設定"
	_title.add_theme_font_size_override("font_size", _fs + 14)
	_title.add_theme_color_override("font_color", Color(0.85, 0.12, 0.08))
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_resume = _button("繼續", _close_pressed)
	head.add_child(_resume)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)
	_build_rows()

func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_size_override("font_size", _fs)
	b.custom_minimum_size = Vector2(150 if touch_ui else 120, 64 if touch_ui else 44)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	return b

func _section(t: String) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", _fs + 2)
	l.add_theme_color_override("font_color", Color(0.95, 0.85, 0.6))
	_list.add_child(l)
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.15)
	line.custom_minimum_size = Vector2(0, 2)
	_list.add_child(line)

func _row(label: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	h.custom_minimum_size = Vector2(0, 64 if touch_ui else 44)
	var l := Label.new()
	l.text = label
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
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = group
		b.add_theme_font_size_override("font_size", _fs)
		var bw := (110 if touch_ui else 96) if names.size() <= 4 else (84 if touch_ui else 74)
		b.custom_minimum_size = Vector2(bw, 56 if touch_ui else 40)
		b.button_pressed = settings.v[key] == values[i]
		var on := StyleBoxFlat.new()
		on.bg_color = Color(0.55, 0.07, 0.05)
		on.set_corner_radius_all(6)
		b.add_theme_stylebox_override("pressed", on)
		b.add_theme_stylebox_override("hover_pressed", on)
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
	c.text = "開" if c.button_pressed else "關"
	c.add_theme_font_size_override("font_size", _fs)
	c.toggled.connect(func(on: bool):
		settings.v[key] = on
		c.text = "開" if on else "關"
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

func _pct(x: float) -> String:
	return "%d%%" % roundi(x * 100.0)

func _build_rows() -> void:
	var m := settings.mobile
	_section("畫面")
	_choice("quality", "畫質", ["低", "中", "高"], [0, 1, 2], _on_preset)
	_slider("scale", "解析度", 0.5, 1.0, 0.05, _pct)
	_slider("brightness", "亮度", -1.0, 1.0, 0.05, func(x: float) -> String: return "%+d" % roundi(x * 10.0))
	_toggle("shadows", "陰影")
	_toggle("fog", "霧氣")
	if not m:
		_toggle("gi", "全域光照")
		_toggle("ssao", "環境光遮蔽")
		_toggle("reflections", "地面反光")
	_choice("fps", "幀率上限", ["30", "60", "90", "120", "144", "跟螢幕"], [30, 60, 90, 120, 144, 0])
	if not m:
		_toggle("vsync", "垂直同步")
	_slider("fov", "視野", 55.0, 100.0, 1.0, func(x: float) -> String: return "%d°" % roundi(x))
	_section("操作")
	_slider("sens", "視角靈敏度", 0.3, 2.5, 0.05, func(x: float) -> String: return "%.2f" % x)
	_toggle("invert_y", "上下反轉")
	_section("聲音")
	_slider("vol_master", "總音量", 0.0, 1.0, 0.05, _pct)
	_slider("vol_sfx", "音效", 0.0, 1.0, 0.05, _pct)
	_slider("vol_voice", "對話語音", 0.0, 1.0, 0.05, _pct)
	_toggle("subtitles", "字幕")
	var reset := _button("恢復預設", _reset)
	_list.add_child(reset)

func _on_preset(q) -> void:
	settings.set_preset(int(q))
	_refresh()

func _refresh() -> void:
	for key in _rows:
		var r: Dictionary = _rows[key]
		match r.kind:
			"choice":
				for i in r.btns.size():
					r.btns[i].set_pressed_no_signal(settings.v[key] == r.values[i])
			"toggle":
				r.ctl.set_pressed_no_signal(bool(settings.v[key]))
				r.ctl.text = "開" if r.ctl.button_pressed else "關"
			"slider":
				r.ctl.set_value_no_signal(float(settings.v[key]))
				r.val.text = r.fmt.call(float(settings.v[key]))

func _reset() -> void:
	settings.v = settings.defaults()
	_refresh()
	_changed()

func _changed() -> void:
	settings.apply(main)
	settings.save()

func open(game_running: bool) -> void:
	in_game = game_running
	_title.text = "暫停" if game_running else "設定"
	_resume.text = "繼續" if game_running else "返回"
	_refresh()
	visible = true
	_opened_frame = Engine.get_process_frames()
	_opened_ms = Time.get_ticks_msec()
	if game_running:
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_resume.grab_focus()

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
