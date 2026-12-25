extends RefCounted
## The browser version runs only at its own addresses (project setting weijian/homes; the build adds
## the address it is put up at). Copied to another site it shows this notice in place of the game.

static func homes() -> PackedStringArray:
	return ProjectSettings.get_setting("weijian/homes", PackedStringArray())

## At one of the addresses, or at a name under one (a preview of a new version).
static func allowed(host: String) -> bool:
	host = host.to_lower().trim_suffix(".")
	for h in homes():
		if host == h or host.ends_with("." + h):
			return true
	return false

static func at_home() -> bool:
	if not OS.has_feature("web"):
		return true
	var place: JavaScriptObject = JavaScriptBridge.get_interface("location")
	return place != null and allowed(str(place.hostname))

static func notice(to: Control) -> void:
	for c in to.get_children():
		c.queue_free()
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	to.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 26)
	to.add_child(box)
	var lines := [
		["盜用者小心受到懲罰", 76, Color(0.81, 0.21, 0.13)],     # zh only
		["違建 UNPERMITTED　遊戲製作　Dylan Liao", 28, Color(0.93, 0.9, 0.82)],     # zh only
		["This is a copy put up without permission. The real one is here:", 24, Color(0.6, 0.57, 0.5)],
		["https://" + homes()[0] if homes().size() > 0 else "", 28, Color(0.93, 0.9, 0.82)],
	]
	for line in lines:
		var l := Label.new()
		l.text = line[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", line[1])
		l.add_theme_color_override("font_color", line[2])
		box.add_child(l)
