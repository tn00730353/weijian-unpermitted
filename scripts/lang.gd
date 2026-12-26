extends RefCounted
## The words on the screen in the player's language. The game is written in 繁體中文: that text is
## itself the key, and lang/ja.json, lang/en.json and lang/ko.json hold the other three (a text
## with no translation is shown as it is). What is written inside the building (couplets, charms,
## papers, plates) stays Chinese; for a paper, lang/papers.json says what stands on it.
##
## L.t("第 %d 樓") % n   for what is put together while playing
## L.t(text)             where a finished text reaches the screen (saying it twice does no harm)

const CODES := ["zh", "ja", "en", "ko"]
const NAMES := ["繁體中文", "日本語", "English", "한국어"]     # each in its own words
const FONTS := {"zh": "res://fonts/WeijianSans.ttf", "ja": "res://fonts/WeijianJP.ttf", "en": "res://fonts/WeijianJP.ttf", "ko": "res://fonts/WeijianKR.ttf"}

static var code := "zh"        # the words
static var voice := ""         # the spoken lines: "" is the original, or ja / en / ko
static var _d := {}
static var _papers := {}
static var _begun := false

## What the device speaks, for a first start. (Run from the editor or the tests: Chinese.)
static func of_device() -> String:
	if not OS.has_feature("template"):
		return "zh"
	var l := OS.get_locale_language()
	if l in ["zh", "yue", "nan"]:
		return "zh"
	return l if l in ["ja", "ko"] else "en"

## Before anything is on the screen: the language saved in the settings, or the device's.
static func begin() -> void:
	if _begun:
		return
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	voice = str(cf.get_value("s", "voice_lang", ""))
	use(str(cf.get_value("s", "lang", "")))

static func use(c: String) -> void:
	if not c in CODES:
		c = of_device()
	if _begun and c == code:
		return
	_begun = true
	code = c
	_d = {}
	_papers = {}
	if c != "zh":
		_d = _read("res://lang/%s.json" % c)
		_papers = _read("res://lang/papers.json")
	_font(c)

static func _read(p: String) -> Dictionary:
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		push_warning("lang: %s missing" % p)
		return {}
	var got = JSON.parse_string(f.get_as_text())
	return got if got is Dictionary else {}

## Japanese and Korean have shapes of their own for the same characters, so each has its own font;
## whatever it lacks comes from the Chinese one.
static func _font(c: String) -> void:
	var th := ThemeDB.get_default_theme()
	if th == null:
		return
	var zh: Font = load(FONTS.zh)
	var f := zh
	if c != "zh" and ResourceLoader.exists(FONTS[c]):
		var v := FontVariation.new()
		v.base_font = load(FONTS[c])
		v.fallbacks = [zh]
		f = v
	th.default_font = f
	ThemeDB.fallback_font = f

static func t(s: String) -> String:
	return str(_d.get(s, s)) if code != "zh" and s != "" else s

static func latin() -> bool:
	return code == "en"

## Words are set apart by spaces: a line may only break there.
static func wrap_mode() -> TextServer.AutowrapMode:
	return TextServer.AUTOWRAP_WORD_SMART if code in ["en", "ko"] else TextServer.AUTOWRAP_ARBITRARY

static func floor_name(f: int, floors: int) -> String:
	if f >= floors:
		return t("頂樓")
	return t("一樓") if f == 0 else t("%d 樓") % (f + 1)

const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

static func date(d: Dictionary) -> String:
	match code:
		"ja":
			return "%d年%d月%d日" % [int(d.year), int(d.month), int(d.day)]
		"en":
			return "%d %s %d" % [int(d.day), MONTHS[int(d.month) - 1], int(d.year)]
		"ko":
			return "%d년 %d월 %d일" % [int(d.year), int(d.month), int(d.day)]
	return "民國%d年%d月%d日" % [int(d.year) - 1911, int(d.month), int(d.day)]

## A date written on a form (民國83年3月2日), as it is said in the player's language.
static func date_of(s: String) -> String:
	var n := RegEx.create_from_string("^民國(\\d+)年(\\d+)月(\\d+)日$").search(s)
	if code == "zh" or n == null:
		return s
	return date({"year": int(n.get_string(1)) + 1911, "month": int(n.get_string(2)), "day": int(n.get_string(3))})

## A chip's name: only 天璣 (Dimensity) is Chinese.
static func chip(s: String) -> String:
	return s if code == "zh" else s.replace("天璣", "Dimensity").replace("／", " / ")

## What stands on a sheet, for a reader who cannot read it: one text for each look at it.
static func paper(doc: String, step: int) -> String:
	if code == "zh" or not _papers.has(doc):
		return ""
	var pages: Array = _papers[doc].get(code, [])
	return str(pages[step]) if step < pages.size() else ""

## The voice file of a line: the chosen language's when there is one, or the original.
static func voice_file(id: String) -> String:
	if voice != "":
		var p := "res://voice_%s/%s.ogg" % [voice, id]
		if ResourceLoader.exists(p):
			return p
	for ext in [".wav", ".ogg"]:
		var q := "res://voice/%s%s" % [id, ext]
		if ResourceLoader.exists(q):
			return q
	return ""

## A spoken line's subtitle. The dubs say the year the western way (二〇二六年), so beside one of them
## the Chinese subtitle says it so too, not 民國一一五年 while the voice says something else.
const DIGITS := "〇一二三四五六七八九"

static func said(id: String, s: String) -> String:
	if code != "zh" or voice == "" or not voice_file(id).begins_with("res://voice_%s/" % voice):
		return s
	var m := RegEx.create_from_string("民國([〇一二三四五六七八九十]+)年").search(s)
	if m == null:
		return s
	var w := m.get_string(1)
	var n := 0
	if "十" in w:
		n = maxi(1, DIGITS.find(w.get_slice("十", 0)) if not w.begins_with("十") else 1) * 10
		n += maxi(0, DIGITS.find(w.get_slice("十", 1))) if not w.ends_with("十") else 0
	else:
		for ch in w:
			n = n * 10 + DIGITS.find(ch)
	var y := ""
	for ch in str(n + 1911):
		y += DIGITS[int(ch)]
	return s.replace(m.get_string(0), y + "年")

static func has_voice(c: String) -> bool:
	return c == "" or ResourceLoader.exists("res://voice_%s/n_intro1.ogg" % c)
