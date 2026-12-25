extends Control
## The loading page: shown the moment the game opens (and on the way back to the title).
## Every texture, model and sound is read on worker threads while a bar fills, so the screen
## never sits black; then the building is put up and the title appears.

const DIRS := ["res://textures", "res://hd", "res://assets", "res://audio", "res://voice", "res://fonts"]
const EXT := ["png", "jpg", "jpeg", "webp", "tga", "glb", "gltf", "fbx", "obj", "wav", "ogg", "mp3", "ttf", "otf"]
const PARALLEL := 6
const NEXT := "res://main.tscn"
const L := preload("res://scripts/lang.gd")
const Guard := preload("res://scripts/guard.gd")

var _todo: Array = []
var _busy: Array = []
var _total := 0
var _done := 0
var _shown := 0.0
var _t := 0.0
var _stage := 0          # 0 reading, 1 building
var _bar: ColorRect
var _bar_bg: ColorRect
var _pct: Label
var _title: TextureRect
var _keep: Array = []

func _ready() -> void:
	L.begin()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	if not Guard.at_home():
		set_process(false)
		Guard.notice(self)
		return
	_title = TextureRect.new()
	_title.texture = load("res://textures/T_Logo.png")
	_title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_title.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_title.set_anchors_preset(Control.PRESET_CENTER)
	_title.offset_left = -300
	_title.offset_right = 300
	_title.offset_top = -350
	_title.offset_bottom = 40
	add_child(_title)
	_bar_bg = ColorRect.new()
	_bar_bg.color = Color(1, 1, 1, 0.12)
	add_child(_bar_bg)
	_bar = ColorRect.new()
	_bar.color = Color(0.78, 0.2, 0.14)
	add_child(_bar)
	_pct = _label(L.t("載入中……"), 30, Color(0.6, 0.57, 0.5))
	_pct.offset_top = 90
	_pct.offset_bottom = 150
	if get_tree().root.has_node("Preloaded"):
		pass   # already read once: straight to the building
	else:
		for d in DIRS:
			_scan(d)
		if _todo.size() < 20:
			_listed()
	_total = _todo.size()

func _label(t: String, sz: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.offset_left = -600
	l.offset_right = 600
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	add_child(l)
	return l

func _scan(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for n in ResourceLoader.list_directory(dir):
		var path := dir.path_join(n.trim_suffix("/"))
		if n.ends_with("/"):
			_scan(path)
		elif n.get_extension().to_lower() in EXT:
			_todo.append(path)

## The small app: should the folders of the downloaded packs not show, tools/packs.py left a list.
func _listed() -> void:
	for path in FileAccess.get_file_as_string("res://files.txt").split("\n", false):
		var p := "res://" + path
		if path.get_extension().to_lower() in EXT and not p in _todo and DIRS.any(func(d): return p.begins_with(d + "/")) and ResourceLoader.exists(p):
			_todo.append(p)

func _process(dt: float) -> void:
	_t += dt
	# in a browser a file read on a worker thread waits a whole frame for the main thread to take
	# each texture (minutes for the whole game), so there they are read here instead, as many as
	# fit in a slice of each frame, and the bar still moves between slices
	if OS.has_feature("web"):
		var t0 := Time.get_ticks_msec()
		while not _todo.is_empty() and Time.get_ticks_msec() - t0 < 40:
			var r := ResourceLoader.load(_todo.pop_back())
			if r != null:
				_keep.append(r)
			_done += 1
	# keep a few files in flight at once
	while _busy.size() < PARALLEL and not _todo.is_empty():
		var p: String = _todo.pop_back()
		if ResourceLoader.load_threaded_request(p) == OK:
			_busy.append(p)
		else:
			_done += 1
	for p in _busy.duplicate():
		var st := ResourceLoader.load_threaded_get_status(p)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_keep.append(ResourceLoader.load_threaded_get(p))   # held, so the game finds it cached
		_busy.erase(p)
		_done += 1
	var want := 1.0 if _total == 0 else float(_done) / float(_total)
	_shown = move_toward(_shown, want, dt * 1.5)
	var w := minf(size.x * 0.5, 720.0)
	var c := size * 0.5
	_bar_bg.position = Vector2(c.x - w * 0.5, c.y + 60)
	_bar_bg.size = Vector2(w, 3)
	_bar.position = _bar_bg.position
	_bar.size = Vector2(w * (_shown * 0.9 + (0.1 if _stage == 1 else 0.0)), 3)
	# the title flickers like the stairwell tube
	_title.modulate.a = 0.75 + 0.25 * sin(_t * 2.3) * sin(_t * 7.1)
	if _stage == 0:
		_pct.text = L.t("載入中　%d%%") % int(_shown * 90.0)
		if _todo.is_empty() and _busy.is_empty() and _shown >= 0.999:
			_stage = 1
			# held by a node beside the scenes, so the game finds every file cached, and it is
			# let go in order when the game quits
			var hold := Node.new()
			hold.name = "Preloaded"
			hold.set_meta("res", _keep)
			get_tree().root.add_child(hold)
			_pct.text = L.t("載入中　%d%%") % 90
			# the page stands still from here: the building goes up, and the first time the graphics
			# core also has to get every surface ready
			var note := _label(L.t("正在把房子蓋起來。第一次打開會比較久，請不要關掉。"), 20, Color(0.5, 0.48, 0.43))
			note.offset_top = 150
			note.offset_bottom = 190
			_go.call_deferred()

## Two frames so the page is on screen, then the building goes up (a few seconds on a phone).
func _go() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(NEXT)
