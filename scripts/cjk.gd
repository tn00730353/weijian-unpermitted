extends RefCounted
## Line breaking for Chinese: a line never starts with 。，」 and never ends with 「（.

const NO_START := "。，、；：？！」』）》…—,.!?)"
const NO_END := "「『（《("

static func wrap(text: String, font: Font, size: int, width: float) -> String:
	if font == null or width < size * 4.0:
		return text
	var out: PackedStringArray = []
	for para: String in text.split("\n"):
		var line := ""
		var i := 0
		while i < para.length():
			# one Chinese character, or a whole run of Latin letters and digits
			var tok := para[i]
			i += 1
			if tok.unicode_at(0) < 0x250 and tok != " ":
				while i < para.length() and para.unicode_at(i) < 0x250 and para[i] != " ":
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
	return "\n".join(out)
