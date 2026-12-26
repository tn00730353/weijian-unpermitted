extends Control
## The first page. In the app that downloads the game inside: choose the language and how much to
## fetch, watch it come down, then the game starts. On later starts, and in the versions that hold
## the whole game from the first, it only looks for a newer version and fetches what has changed.
## It must not load anything of the game: what is loaded before the packs are open would stay
## the app's own copy. So its words and fonts are its own (shell/boot_*.ttf, tools/make_font.py).

const Packs := preload("res://shell/packs.gd")
const LOGO := preload("res://shell/logo.png")
const FONTS := [preload("res://shell/boot_zh.ttf"), preload("res://shell/boot_ja.ttf"), preload("res://shell/boot_ja.ttf"), preload("res://shell/boot_ko.ttf")]
const CODES := ["zh", "ja", "en", "ko"]
const NAMES := ["繁體中文", "日本語", "English", "한국어"]
const CFG := "user://settings.cfg"
const SITE := "https://tn00730353.github.io/weijian-unpermitted/"

const T := {
	"look": ["檢查內容……", "内容を確認しています……", "Checking for content...", "내용을 확인하는 중……"],
	"hello": ["遊戲內容要先下載，只要一次，之後離線也能玩。", "先にゲームの内容をダウンロードします。一度だけで、あとはオフラインでも遊べます。", "The game has to be downloaded first, only once. After that you can play offline.", "먼저 게임 내용을 내려받습니다. 한 번만 받으면 오프라인에서도 할 수 있습니다."],
	"full": ["完整畫質（建議）", "最高画質（おすすめ）", "Full quality (recommended)", "최고 화질 (추천)"],
	"full2": ["4K 材質和精細模型", "4K の質感と精細なモデル", "4K textures and detailed models", "4K 질감과 정밀한 모델"],
	"base": ["先玩基本版", "まず基本版で遊ぶ", "Start with the basic version", "기본판으로 먼저 하기"],
	"base2": ["故事一樣完整，材質較簡單。之後可以在設定裡補", "物語は同じ。質感は簡素。あとから設定で追加できます", "The whole story with simpler textures. Add the rest later in the settings", "이야기는 똑같고 질감은 간소함. 나중에 설정에서 추가 가능"],
	"voice": ["配音語言（可不選，原音一定有）", "吹き替え（任意。オリジナル音声は必ず入ります）", "Dubbed voices (optional; the original is always included)", "더빙 (선택 사항, 원음은 항상 포함)"],
	"go": ["開始下載　%s", "ダウンロード開始　%s", "Download  %s", "내려받기 시작  %s"],
	"wifi": ["檔案較大，建議用 Wi-Fi。中斷了會從斷掉的地方接著下載。", "サイズが大きいので Wi-Fi をおすすめします。途中で切れても、続きから再開します。", "This is a large download, so Wi-Fi is best. If it is interrupted, it goes on from where it stopped.", "용량이 크니 Wi-Fi를 권합니다. 끊겨도 이어서 받습니다."],
	"getting": ["下載中　%d%%", "ダウンロード中　%d%%", "Downloading  %d%%", "내려받는 중  %d%%"],
	"rate": ["%s / %s　　每秒 %s　　大約還要 %s", "%s / %s　　毎秒 %s　　残り約 %s", "%s / %s    %s per second    about %s left", "%s / %s    초당 %s    약 %s 남음"],
	"min": ["%d 分鐘", "%d 分", "%d min", "%d분"],
	"sec": ["%d 秒", "%d 秒", "%d s", "%d초"],
	"open": ["請讓這個畫面開著，螢幕不會自動關掉。", "この画面を開いたままにしてください。画面は自動で消えません。", "Please keep this page open. The screen will stay on.", "이 화면을 켜 두세요. 화면은 저절로 꺼지지 않습니다."],
	"net": ["連不上網路，下載停在這裡。已經下載的都還在。", "ネットワークにつながりません。ここまでの分は残っています。", "No connection. What has been downloaded so far is kept.", "네트워크에 연결할 수 없습니다. 받은 부분은 그대로 있습니다."],
	"space": ["空間不夠，請先清出 %s，再按一次。", "空き容量が足りません。%s 空けてから、もう一度押してください。", "Not enough free space. Please free up %s, then try again.", "저장 공간이 부족합니다. %s를 비운 뒤 다시 눌러 주세요."],
	"disk": ["寫不進儲存空間，請檢查剩餘容量，再按一次。", "保存できません。空き容量を確認して、もう一度押してください。", "Could not write to storage. Check the free space, then try again.", "저장할 수 없습니다. 남은 공간을 확인하고 다시 눌러 주세요."],
	"api": ["新內容需要新版的 App，請重新下載安裝。", "新しい内容には新しいアプリが必要です。もう一度ダウンロードしてインストールしてください。", "The new content needs a newer app. Please download and install it again.", "새 내용에는 새 앱이 필요합니다. 다시 내려받아 설치해 주세요."],
	"site": ["打開下載頁", "ダウンロードページを開く", "Open the download page", "다운로드 페이지 열기"],
	"again": ["再試一次", "もう一度", "Try again", "다시 시도"],
	"new": ["有新內容（%s）", "新しい内容があります（%s）", "New content is available (%s)", "새 내용이 있습니다 (%s)"],
	"rest": ["還有內容沒下載完（%s）", "まだダウンロードが残っています（%s）", "Some content is still to be downloaded (%s)", "아직 받지 않은 내용이 있습니다 (%s)"],
	"update": ["現在下載", "今すぐダウンロード", "Download now", "지금 내려받기"],
	"later": ["先玩", "先に遊ぶ", "Play first", "먼저 하기"],
	"back": ["暫停下載", "一時停止", "Pause", "일시 정지"],
	"start": ["準備進入……", "まもなく始まります……", "Starting...", "곧 시작합니다……"],
	"credit": ["遊戲製作　Dylan Liao", "制作　Dylan Liao", "A game by Dylan Liao", "제작  Dylan Liao"],
}

var lang := 0
var want := {"hd": true, "voices": []}
var _box: VBoxContainer
var _packs: Node
var _bar: ColorRect
var _bar_w := 900.0
var _big: Label
var _small: Label
var _go: Button
var _t0 := 0
var _marks: Array = []       # [ms, bytes] of the last seconds, for the speed
var _got := 0
var _all := 0
var _page := ""

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.022)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_box = VBoxContainer.new()
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.offset_left = 130
	_box.offset_right = -130
	_box.offset_top = 24
	_box.offset_bottom = -24
	_box.add_theme_constant_override("separation", 14)
	add_child(_box)
	_packs = Packs.new()
	add_child(_packs)
	_packs.progress.connect(func(g: int, a: int) -> void:
		_got = g
		_all = a)
	var cf := ConfigFile.new()
	cf.load(CFG)
	var c := str(cf.get_value("s", "lang", ""))
	if not c in CODES:
		var l := OS.get_locale_language()
		c = "zh" if l in ["zh", "yue", "nan"] else l if l in CODES else "en"
	lang = CODES.find(c)
	var had := Packs.read("want.json")
	if not had.is_empty():
		want = had
		want["voices"] = had.get("voices", [])
		want["hd"] = had.get("hd", false)
	_begin()

func s(k: String) -> String:
	return T[k][lang]

## Whole games: a pack without a file has changed too, but is only to be had with a new download.
func _begin_full() -> void:
	Packs.settle()
	_message("look")
	if not await _packs.look(5.0):
		if _packs.why == "api":
			_whole()
		else:
			_start()
		return
	var todo := Packs.wanted(want) if int(Packs.manifest.get("build", 0)) > Packs.build() else []
	if todo.is_empty():
		_start()
	elif todo.any(func(p): return str(p.file) == ""):
		_whole()
	else:
		_offer(todo)

func _whole() -> void:
	_clear("whole")
	_text(s("api"), 28)
	var h := _line(24)
	var b := _button(s("site"), h, func() -> void: OS.shell_open(str(Packs.manifest.get("site", SITE))), true, true)
	b.custom_minimum_size = Vector2(380, 74)
	_button(s("later"), h, _start).custom_minimum_size = Vector2(320, 74)

func _begin() -> void:
	if not Packs.here():
		if Packs.full():
			_begin_full()
		else:
			_start()
		return
	var ready_ := Packs.read("have.json").has("core")
	_message("look")
	# with a game that can be played, a slow or missing network must not hold it up
	var ok: bool = await _packs.look(5.0 if ready_ else 20.0)
	if ready_:
		var todo := Packs.missing(Packs.wanted(want)) if ok else []
		if todo.is_empty():
			_start()
		else:
			_offer(todo)
	elif ok:
		_choose()
	else:
		_failed()

# ------------------------------------------------------------------ pieces of a page

func _clear(page: String) -> void:
	_page = page
	for c in _box.get_children():
		c.queue_free()
		_box.remove_child(c)
	_bar = null
	var th := Theme.new()
	th.default_font = FONTS[lang]
	theme = th
	var logo := TextureRect.new()
	logo.texture = LOGO
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(0, 216)
	_box.add_child(logo)

func _text(t: String, sz: int, c := Color(0.86, 0.84, 0.78)) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if lang >= 2 else TextServer.AUTOWRAP_ARBITRARY
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	_box.add_child(l)
	return l

func _face(on: bool, hot := false) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Color(0.55, 0.12, 0.09) if hot else Color(0.2, 0.17, 0.13) if on else Color(0.09, 0.09, 0.095)
	b.border_color = Color(0.85, 0.66, 0.36) if on else Color(1, 1, 1, 0.14)
	b.set_border_width_all(2)
	b.set_corner_radius_all(10)
	b.content_margin_left = 24
	b.content_margin_right = 24
	b.content_margin_top = 10
	b.content_margin_bottom = 10
	return b

func _button(t: String, into: Node, cb: Callable, on := false, hot := false, sz := 28) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_size_override("font_size", sz)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, _face(on or st == "pressed", hot))
	b.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	b.custom_minimum_size = Vector2(0, 64)
	b.pressed.connect(cb)
	into.add_child(b)
	return b

func _line(gap := 16) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", gap)
	_box.add_child(h)
	return h

func _languages() -> void:
	var h := _line()
	for i in CODES.size():
		var b := _button(NAMES[i], h, func() -> void:
			if i == lang:
				return
			lang = i
			_save_lang()
			if _page == "choose":
				_choose()
			elif _page == "failed":
				_failed(), i == lang, false, 24)
		b.add_theme_font_override("font", FONTS[i])
		b.custom_minimum_size = Vector2(170, 54)

func _save_lang() -> void:
	var cf := ConfigFile.new()
	cf.load(CFG)
	cf.set_value("s", "lang", CODES[lang])
	if not cf.has_section_key("s", "ver"):
		cf.set_value("s", "ver", 12)
	cf.save(CFG)

static func bytes(n: float) -> String:
	if n >= 1_000_000_000.0:
		return "%.2f GB" % (n / 1_000_000_000.0)
	return "%.1f MB" % (n / 1_000_000.0) if n < 9_950_000.0 else "%d MB" % roundi(n / 1_000_000.0)

# ------------------------------------------------------------------ the pages

func _message(k: String) -> void:
	_clear("message")
	_text(s(k), 26, Color(0.62, 0.6, 0.54))

func _choose() -> void:
	_clear("choose")
	_languages()
	_text(s("hello"), 24)
	var h := _line(24)
	for hd in [true, false]:
		var n := Packs.size_of(Packs.missing(Packs.wanted({"hd": hd, "voices": []})))
		var b := _button("", h, func() -> void:
			want.hd = hd
			_choose(), want.hd == hd)
		b.custom_minimum_size = Vector2(610, 150)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.offset_left = 20
		v.offset_right = -20
		b.add_child(v)
		var keep := _box
		_box = v
		_text(s("full" if hd else "base") + "　" + bytes(n), 30, Color(0.97, 0.94, 0.86)).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_text(s("full2" if hd else "base2"), 20, Color(0.72, 0.7, 0.64)).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box = keep
	var dubs: Array = Packs.manifest.packs.filter(func(p): return str(p.group).begins_with("voice_"))
	if not dubs.is_empty():
		_text(s("voice"), 20, Color(0.72, 0.7, 0.64))
		var vh := _line()
		for p in dubs:
			var c := str(p.group).trim_prefix("voice_")
			var on: bool = c in want.voices
			var b := _button(NAMES[CODES.find(c)] + "　" + bytes(p.size), vh, func() -> void:
				if c in want.voices:
					want.voices.erase(c)
				else:
					want.voices.append(c)
				_choose(), on, false, 22)
			b.add_theme_font_override("font", FONTS[CODES.find(c)])
			b.custom_minimum_size = Vector2(230, 50)
	var g := _line()
	_go = _button(s("go") % bytes(Packs.size_of(Packs.missing(Packs.wanted(want)))), g, _download, true, true, 32)
	_go.custom_minimum_size = Vector2(520, 78)
	_text(s("wifi"), 19, Color(0.6, 0.58, 0.52))

func _offer(todo: Array) -> void:
	_clear("offer")
	# asked for but never here: the rest of a choice; here in an older form: something new
	var have := Packs.read("have.json")
	var old := Packs.full() or todo.any(func(p): return have.has(p.id))
	_text(s("new" if old else "rest") % bytes(Packs.size_of(todo)), 30)
	var h := _line(24)
	_button(s("update"), h, _download, true, true).custom_minimum_size = Vector2(320, 74)
	_button(s("later"), h, _start).custom_minimum_size = Vector2(320, 74)

func _failed() -> void:
	_clear("failed")
	var playable := Packs.full() or Packs.read("have.json").has("core")
	if not playable:
		_languages()
	var k: String = _packs.why if _packs.why != "" else "net"
	var need := Packs.size_of(Packs.missing(Packs.wanted(want))) + 200_000_000
	_text(s(k) % bytes(need) if k == "space" else s(k), 28)
	var h := _line(24)
	_button(s("again"), h, func() -> void:
		if Packs.manifest.is_empty() or k == "api":
			_begin()
		else:
			_download(), true, true).custom_minimum_size = Vector2(320, 74)
	if playable:
		_button(s("later"), h, _start).custom_minimum_size = Vector2(320, 74)

func _download() -> void:
	_save_lang()
	if not Packs.full():
		Packs.write("want.json", want)
	if want.voices.size() > 0:
		_dub()
	_clear("download")
	_big = _text(s("getting") % 0, 34)
	var back := ColorRect.new()
	back.color = Color(1, 1, 1, 0.12)
	back.custom_minimum_size = Vector2(_bar_w, 10)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_box.add_child(back)
	_bar = ColorRect.new()
	_bar.color = Color(0.78, 0.2, 0.14)
	_bar.size = Vector2(0, 10)
	back.add_child(_bar)
	_small = _text(" ", 22, Color(0.72, 0.7, 0.64))
	_text(s("open"), 20, Color(0.6, 0.58, 0.52))
	var stop := _button(s("back"), _line(), func() -> void: _packs.stop(), false, false, 24)
	stop.custom_minimum_size = Vector2(240, 60)
	_marks = []
	_got = 0
	_all = 0
	var ok: bool = await _packs.get_packs(Packs.wanted(want))
	if ok:
		Packs.tidy()
		_start()
	elif _packs.why == "":
		# stopped by the player
		if Packs.full() or Packs.read("have.json").has("core"):
			_offer(Packs.missing(Packs.wanted(want)))
		else:
			_choose()
	else:
		_failed()

## The voices of the chosen language are heard from the first word on.
func _dub() -> void:
	# (of several, the one that goes with the words; a single one was chosen to be heard)
	var c: String = CODES[lang] if CODES[lang] in want.voices else str(want.voices[0]) if want.voices.size() == 1 else ""
	if c == "":
		return
	var cf := ConfigFile.new()
	cf.load(CFG)
	if not cf.has_section_key("s", "voice_lang"):
		cf.set_value("s", "voice_lang", c)
		cf.save(CFG)

func _process(_dt: float) -> void:
	if _bar == null or _all <= 0:
		return
	var part := float(_got) / float(_all)
	_bar.size = Vector2(_bar_w * part, 10)
	_big.text = s("getting") % int(part * 100.0)
	var now := Time.get_ticks_msec()
	if _marks.is_empty() or now - _marks[-1][0] >= 500:
		_marks.append([now, _got])
		if _marks.size() > 20:
			_marks.pop_front()
		var dt: float = (_marks[-1][0] - _marks[0][0]) / 1000.0
		var speed: float = maxf(0.0, _marks[-1][1] - _marks[0][1]) / dt if dt > 0.0 else 0.0
		var left := "……"
		if speed > 1000.0:
			var sec := (_all - _got) / speed
			left = s("min") % ceili(sec / 60.0) if sec > 90.0 else s("sec") % ceili(sec)
		_small.text = s("rate") % [bytes(_got), bytes(_all), bytes(speed), left]

func _start() -> void:
	_message("start")
	# the page is on the screen before the packs are opened
	await get_tree().process_frame
	await get_tree().process_frame
	if not Packs.here():
		Packs.open_full()
	elif not Packs.open_all(want):
		# a file is gone or broken: fetch what is missing
		_packs.why = "net"
		if await _packs.look(20.0):
			_download()
		else:
			_failed()
		return
	get_tree().change_scene_to_file("res://loading.tscn")
