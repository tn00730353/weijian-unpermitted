extends RefCounted
## Asking Android for the screen's fastest mode. A tablet or phone with a 120, 144 or 165 Hz screen
## keeps an app it does not know at 60 or 120 unless the app says how fast its picture is
## (Surface.setFrameRate, Android 11 and up). The player's own setting still decides: 跟螢幕 asks
## for all of it, a cap asks for the cap. Everywhere but Android this does nothing.

static var said := 0.0           # what was last asked for, for the settings page

## hz: the rate to ask for, 0 for the fastest the screen has.
static func ask(hz: float) -> void:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return
	var rt = Engine.get_singleton("AndroidRuntime")
	var act = rt.getActivity()
	if act == null:
		return
	var top := hz
	if top <= 0.0:
		top = fastest(act)
	if top <= 0.0:
		return
	var view = _surface_view(act.getWindow().getDecorView(), 0)
	if view == null:
		return
	var holder = view.getHolder()
	var surface = holder.getSurface() if holder else null
	if surface == null or not surface.has_java_method("setFrameRate") or not surface.isValid():
		return
	surface.setFrameRate(top, 0)     # 0: FRAME_RATE_COMPATIBILITY_DEFAULT
	said = top

## The highest refresh rate among the screen's modes.
static func fastest(act) -> float:
	var disp = act.getWindowManager().getDefaultDisplay()
	if disp == null:
		return 0.0
	var best := 0.0
	var rates = disp.getSupportedRefreshRates()
	if rates is PackedFloat32Array or rates is Array:
		for r in rates:
			best = maxf(best, float(r))
	return best if best > 0.0 else float(disp.getRefreshRate())

## The view the game is drawn on, somewhere under the window's root.
static func _surface_view(v, depth: int):
	if v == null or depth > 8:
		return null
	if v.has_java_method("getHolder"):
		return v
	if v.has_java_method("getChildAt"):
		for i in int(v.getChildCount()):
			var f = _surface_view(v.getChildAt(i), depth + 1)
			if f != null:
				return f
	return null
