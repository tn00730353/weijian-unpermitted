class_name FolkUI
extends RefCounted
## 民俗介面元素，全部在執行時畫出來，不用外部圖檔：
##  - 紅紙（春聯）：按鈕、樓層牌
##  - 金紙：選到的選項、段落標題
##  - 符令：黃符紙配朱砂框，結局卡、教學卡、設定
##  - 印章：朱紅方章

const RED := Color(0.6, 0.06, 0.05)
const RED_HI := Color(0.74, 0.1, 0.07)
const RED_LO := Color(0.4, 0.03, 0.03)
const GOLD := Color(0.93, 0.74, 0.3)
const GOLD_INK := Color(1.0, 0.86, 0.5)
const TALISMAN := Color(0.92, 0.79, 0.43)    # 黃符紙
const CINNABAR := Color(0.72, 0.09, 0.05)    # 朱砂
const INK := Color(0.13, 0.07, 0.04)         # 墨

static var _tex := {}
static var _theme: Theme

## Paper with grain and fibres, a double border and small fret corners (回紋), as a 9-patch texture.
static func paper(key: String, base: Color, border: Color, flecks: Color = Color(0, 0, 0, 0), alpha: float = 1.0) -> ImageTexture:
	if _tex.has(key):
		return _tex[key]
	var s := 96
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	for y in s:
		for x in s:
			var n := rng.randf_range(-0.035, 0.035)
			# fibres run along the sheet
			n += sin(float(x) * 0.9 + sin(float(y) * 0.13) * 6.0) * 0.012
			var c := Color(base.r + n, base.g + n, base.b + n * 0.6, alpha)
			if flecks.a > 0.0 and rng.randf() < 0.025:
				c = c.lerp(flecks, 0.6)
			img.set_pixel(x, y, c)
	# soft darkened edge, like paper that has been handled
	for y in s:
		for x in s:
			var e := mini(mini(x, y), mini(s - 1 - x, s - 1 - y))
			if e < 3:
				var c := img.get_pixel(x, y)
				img.set_pixel(x, y, c.darkened(0.25 - e * 0.06))
	var lines := [[5, 2], [10, 1]]
	for ln in lines:
		var o: int = ln[0]
		for w in ln[1]:
			var a: int = o + w
			for i in range(a, s - a):
				img.set_pixel(i, a, border)
				img.set_pixel(i, s - 1 - a, border)
				img.set_pixel(a, i, border)
				img.set_pixel(s - 1 - a, i, border)
	# fret corners: a small square spiral in each corner, between the two lines
	for cx in [0, 1]:
		for cy in [0, 1]:
			for p in [Vector2i(13, 13), Vector2i(14, 13), Vector2i(15, 13), Vector2i(16, 13), Vector2i(16, 14), Vector2i(16, 15), Vector2i(16, 16), Vector2i(15, 16), Vector2i(14, 16), Vector2i(14, 15)]:
				var px: int = p.x if cx == 0 else s - 1 - p.x
				var py: int = p.y if cy == 0 else s - 1 - p.y
				img.set_pixel(px, py, border)
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	return t

static func box(tex: Texture2D, margin: int = 20, pad: Vector4 = Vector4(16, 8, 16, 8)) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = margin
	sb.texture_margin_right = margin
	sb.texture_margin_top = margin
	sb.texture_margin_bottom = margin
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	return sb

static func red_paper(pad: Vector4 = Vector4(18, 8, 18, 8)) -> StyleBoxTexture:
	return box(paper("red", RED, GOLD, GOLD), 20, pad)

static func gold_paper(pad: Vector4 = Vector4(18, 8, 18, 8)) -> StyleBoxTexture:
	return box(paper("gold", Color(0.86, 0.66, 0.26), CINNABAR, Color(1, 0.92, 0.6)), 20, pad)

static func talisman(pad: Vector4 = Vector4(28, 24, 28, 24), alpha: float = 1.0) -> StyleBoxTexture:
	return box(paper("talisman%.2f" % alpha, TALISMAN, CINNABAR, Color(0.75, 0.6, 0.3), alpha), 22, pad)

## Dark lacquer with a thin gold line, for panels over the game where the text must stay readable.
static func lacquer(pad: Vector4 = Vector4(26, 12, 18, 12)) -> StyleBoxTexture:
	return box(paper("lacquer", Color(0.08, 0.035, 0.03), Color(GOLD, 0.8), Color(0, 0, 0, 0), 0.82), 20, pad)

## Buttons are plain and flat: dark glass with a thin light edge and light lettering, the way a
## phone draws them; a chosen option is filled light with dark lettering. (The folk-paper look is
## kept for signs and labels, not for things you press.)
static func flat(bg: Color, edge: Color, pad: Vector4 = Vector4(20, 8, 20, 8)) -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.bg_color = bg
	f.border_color = edge
	f.set_border_width_all(2)
	f.set_corner_radius_all(12)
	f.content_margin_left = pad.x
	f.content_margin_top = pad.y
	f.content_margin_right = pad.z
	f.content_margin_bottom = pad.w
	f.anti_aliasing = true
	return f

static func theme(font_size: int = 22) -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	var pad := Vector4(20, 8, 20, 8)
	var ink := Color(0.93, 0.92, 0.89)
	t.set_stylebox("normal", "Button", flat(Color(0.05, 0.05, 0.06, 0.72), Color(1, 1, 1, 0.38), pad))
	t.set_stylebox("hover", "Button", flat(Color(0.16, 0.16, 0.17, 0.82), Color(1, 1, 1, 0.6), pad))
	t.set_stylebox("pressed", "Button", flat(Color(0.92, 0.91, 0.87, 0.95), Color(1, 1, 1, 0.9), pad))
	t.set_stylebox("hover_pressed", "Button", flat(Color(0.96, 0.95, 0.92, 0.97), Color(1, 1, 1, 0.95), pad))
	t.set_stylebox("disabled", "Button", flat(Color(0.05, 0.05, 0.06, 0.4), Color(1, 1, 1, 0.15), pad))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color(1, 1, 1, 0.85)
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(14)
	focus.set_expand_margin_all(4)
	t.set_stylebox("focus", "Button", focus)
	t.set_color("font_color", "Button", ink)
	t.set_color("font_hover_color", "Button", Color(1, 1, 1))
	t.set_color("font_focus_color", "Button", ink)
	t.set_color("font_pressed_color", "Button", Color(0.08, 0.08, 0.09))
	t.set_color("font_hover_pressed_color", "Button", Color(0.08, 0.08, 0.09))
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.55, 0.55))
	t.set_constant("outline_size", "Button", 0)
	# switches and sliders in the settings
	t.set_color("font_color", "CheckButton", Color(0.75, 0.75, 0.73))
	# a switch stays dark glass when on (its knob shows the state), so the 開 stays readable
	for st in ["pressed", "hover_pressed"]:
		t.set_stylebox(st, "CheckButton", flat(Color(0.12, 0.12, 0.13, 0.85), Color(1, 1, 1, 0.75), pad))
	t.set_stylebox("normal", "CheckButton", flat(Color(0.05, 0.05, 0.06, 0.72), Color(1, 1, 1, 0.38), pad))
	t.set_stylebox("hover", "CheckButton", flat(Color(0.16, 0.16, 0.17, 0.82), Color(1, 1, 1, 0.6), pad))
	t.set_color("font_pressed_color", "CheckButton", Color(1, 1, 1))
	t.set_color("font_hover_color", "CheckButton", Color(1, 1, 1))
	t.set_color("font_hover_pressed_color", "CheckButton", Color(1, 1, 1))
	t.set_color("font_focus_color", "CheckButton", Color(0.95, 0.94, 0.9))
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.2, 0.2, 0.21)
	track.border_color = Color(1, 1, 1, 0.3)
	track.set_border_width_all(1)
	track.set_corner_radius_all(3)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.9, 0.89, 0.85)
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var bar := StyleBoxFlat.new()
	bar.bg_color = Color(1, 1, 1, 0.35)
	bar.set_corner_radius_all(4)
	t.set_stylebox("grabber", "VScrollBar", bar)
	t.set_stylebox("grabber_highlight", "VScrollBar", bar)
	t.set_stylebox("grabber_pressed", "VScrollBar", bar)
	var lane := StyleBoxFlat.new()
	lane.bg_color = Color(0, 0, 0, 0.25)
	lane.set_corner_radius_all(4)
	t.set_stylebox("scroll", "VScrollBar", lane)
	_theme = t
	return t


## A red square seal (印章) with up to four characters, slightly crooked, ink uneven.
class Seal extends Control:
	var text := "稽查"     # zh only
	var ink := FolkUI.CINNABAR
	var tilt := -0.08
	var _noise: PackedFloat32Array

	func _init(t: String = "稽查", sz: float = 64.0, angle: float = -0.08) -> void:     # zh only
		text = t
		tilt = angle
		custom_minimum_size = Vector2(sz, sz)
		size = Vector2(sz, sz)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(t)
		for i in 60:
			_noise.append(rng.randf())

	func _draw() -> void:
		var s := minf(size.x, size.y)
		draw_set_transform(size * 0.5, tilt, Vector2.ONE)
		var r := Rect2(Vector2(-s, -s) * 0.5, Vector2(s, s))
		var col := Color(ink, 0.88)
		draw_rect(r, col, false, maxf(2.0, s * 0.07))
		draw_rect(r.grow(-s * 0.1), Color(col, 0.18))
		var font := get_theme_default_font()
		var chars := text.split("")
		var n := chars.size()
		# read top to bottom, right column first, as seals are
		var cols := 1 if n <= 1 else 2
		var rows := ceili(float(n) / cols)
		var cell := Vector2((s * 0.8) / cols, (s * 0.8) / rows)
		var fs := int(minf(cell.x, cell.y) * 0.92)
		for i in n:
			var cx: int = cols - 1 - int(i / rows)
			var cy: int = i % rows
			var c := Vector2(-s * 0.4 + (cx + 0.5) * cell.x, -s * 0.4 + (cy + 0.5) * cell.y)
			var w := font.get_string_size(chars[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			draw_string(font, c + Vector2(-w.x * 0.5, fs * 0.36), chars[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		# worn spots where the ink did not take
		for i in 12:
			var p := Vector2(_noise[i * 3] - 0.5, _noise[i * 3 + 1] - 0.5) * s * 0.9
			draw_circle(p, 1.0 + _noise[i * 3 + 2] * s * 0.035, Color(FolkUI.TALISMAN, 0.35))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A vertical strip of red paper with gold characters: a door couplet (春聯).
class Couplet extends Control:
	const BRUSH := preload("res://fonts/WeijianBrush.ttf")     # only the characters of the couplets
	var text := ""
	var ink := FolkUI.GOLD_INK

	func _init(t: String = "", w: float = 74.0, h: float = 520.0) -> void:
		text = t
		custom_minimum_size = Vector2(w, h)
		size = Vector2(w, h)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var tex := FolkUI.paper("red", FolkUI.RED, FolkUI.GOLD, FolkUI.GOLD)
		draw_style_box(FolkUI.box(tex, 20), Rect2(Vector2.ZERO, size))
		var font: Font = BRUSH
		var chars := text.split("")
		if chars.is_empty():
			return
		var fs := int(minf(size.x * 0.76, (size.y - 40.0) / chars.size() * 0.94))
		var step := (size.y - 40.0) / chars.size()
		for i in chars.size():
			var w := font.get_string_size(chars[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var y := 20.0 + step * (i + 0.5) + fs * 0.36
			draw_string(font, Vector2((size.x - w.x) * 0.5 + 1.5, y + 1.5), chars[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.15, 0.0, 0.0, 0.6))
			draw_string(font, Vector2((size.x - w.x) * 0.5, y), chars[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


## 橫批: the short strip over the door, read from right to left.
class Banner extends Couplet:
	func _draw() -> void:
		draw_style_box(FolkUI.box(FolkUI.paper("red", FolkUI.RED, FolkUI.GOLD, FolkUI.GOLD), 20), Rect2(Vector2.ZERO, size))
		var chars := text.split("")
		var step := (size.x - 36.0) / maxi(1, chars.size())
		var fs := int(minf(size.y * 0.74, step * 0.9))
		for i in chars.size():
			var w := BRUSH.get_string_size(chars[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var at := Vector2(size.x - 18.0 - step * (i + 0.5) - w.x * 0.5, size.y * 0.5 + fs * 0.36)
			draw_string(BRUSH, at + Vector2(1.5, 1.5), chars[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.15, 0.0, 0.0, 0.6))
			draw_string(BRUSH, at, chars[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


## A diamond of red paper (斗方) with one character, as pasted on doors at New Year.
class Diamond extends Control:
	var text := "福"     # zh only

	func _init(t: String = "福", sz: float = 90.0) -> void:     # zh only
		text = t
		custom_minimum_size = Vector2(sz, sz)
		size = Vector2(sz, sz)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := minf(size.x, size.y)
		var c := size * 0.5
		var h := s * 0.5
		var pts := PackedVector2Array([c + Vector2(0, -h), c + Vector2(h, 0), c + Vector2(0, h), c + Vector2(-h, 0)])
		draw_colored_polygon(pts, FolkUI.RED)
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(c + (p - c) * 0.86)
		inner.append(inner[0])
		draw_polyline(inner, FolkUI.GOLD, maxf(1.5, s * 0.025))
		var font := get_theme_default_font()
		var fs := int(s * 0.46)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, c + Vector2(-w.x * 0.5, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, FolkUI.GOLD_INK)


## A yellow talisman (符令): 敕令 at the head, a brushed 符 faint
## behind, and the text in cinnabar. Used behind the ending cards.
class Talisman extends Control:
	var head := "敕令"     # zh only
	var stroke := true
	var _line: Texture2D = load("res://textures/T_Fu_Line.png")

	func _init(h: String = "敕令") -> void:     # zh only
		head = h
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_style_box(FolkUI.talisman(), Rect2(Vector2.ZERO, size))
		var font := get_theme_default_font()
		var fs := int(clampf(size.x * 0.14, 22.0, 54.0))
		var chars := head.split("")
		for i in chars.size():
			var w := font.get_string_size(chars[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			draw_string(font, Vector2((size.x - w.x) * 0.5, 34.0 + fs * (i + 0.95)), chars[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, FolkUI.CINNABAR)
		# the pattern behind the words, faint
		if stroke:
			var h := size.y - 30.0
			var w := h * _line.get_width() / _line.get_height()
			draw_texture_rect(_line, Rect2((size.x - w) * 0.5, 15.0, w, h), false, Color(FolkUI.CINNABAR, 0.15))
