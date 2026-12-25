extends RefCounted
## Line breaking for Chinese and Japanese: a line never starts with 。，」 and never ends with 「（.
## English and Korean break between words.

const NO_START := "。，、；：？！」』）》…—,.!?)ーっゃゅょッャュョァィゥェォ々"
const NO_END := "「『（《("

static func wrap(text: String, font: Font, size: int, width: float) -> String:
	if font == null or width < size * 4.0:
		return text
	var out: PackedStringArray = []
	for para: String in text.split("\n"):
		var lines := _lines(para, font, size, width)
		# one word left alone on the last line: set the paragraph a little narrower, so it takes
		# company down with it (never at the price of one more line)
		var w := width
		while lines.size() > 1 and lines[-1].length() <= 4 and w > width * 0.7:
			w -= size
			var again := _lines(para, font, size, w)
			if again.size() > lines.size():
				break
			if again[-1].length() > lines[-1].length():
				lines = again
		out.append_array(lines)
	return "\n".join(out)

## Letters that stay together: Latin, and Korean syllables.
static func _runs(c: int) -> bool:
	return c < 0x250 or (c >= 0xAC00 and c < 0xD7A4)

static func _lines(para: String, font: Font, size: int, width: float) -> PackedStringArray:
	var out: PackedStringArray = []
	var line := ""
	var i := 0
	while i < para.length():
		# one Chinese character, or a whole run of Latin letters and digits
		var tok := para[i]
		i += 1
		if _runs(tok.unicode_at(0)) and tok != " ":
			while i < para.length() and _runs(para.unicode_at(i)) and para[i] != " ":
				tok += para[i]
				i += 1
		while i < para.length() and NO_START.contains(para[i]):
			tok += para[i]
			i += 1
		while NO_END.contains(tok[tok.length() - 1]) and i < para.length():
			tok += para[i]
			i += 1
			while i < para.length() and NO_START.contains(para[i]):
				tok += para[i]
				i += 1
		if line != "" and font.get_string_size(line + tok, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			out.append(line.strip_edges(false, true))
			line = tok.strip_edges(true, false)
		else:
			line += tok
	out.append(line)
	return out
