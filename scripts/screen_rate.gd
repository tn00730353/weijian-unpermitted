extends RefCounted
## Asking Android for the screen's fastest mode. A tablet or phone with a 120, 144 or 165 Hz screen
## keeps an app it does not know at 60 or 120 unless the app says how fast its picture is. Two asks,
## both allowed to every app:
##   - the window's preferredDisplayModeId and preferredRefreshRate (what the system's own rate
##     choice starts from; without it many systems stop at 120)
##   - Surface.setFrameRate, Android 11 and up; from Android 12 with CHANGE_FRAME_RATE_ALWAYS, so
##     that a mode which needs a real switch of the panel is not passed over
## The player's own setting still decides: 跟螢幕 asks for all of it, a cap asks for the cap.
## Whether the system grants it is the system's business; granted() reads what it gave, and the
## settings page says so. Everywhere but Android this does nothing.

const FIXED_SOURCE := 0          # Surface.FRAME_RATE_COMPATIBILITY_DEFAULT
const ALWAYS := 1                # Surface.CHANGE_FRAME_RATE_ALWAYS

static var said := 0.0           # what was last asked for, for the settings page
static var _window_said := -1.0
static var _keep: Array = []     # the runnable handed to Android's own thread, until it has run

static func _activity():
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return null
	return Engine.get_singleton("AndroidRuntime").getActivity()

## hz: the rate to ask for, 0 for the fastest the screen has.
static func ask(hz: float) -> void:
	var act = _activity()
	if act == null:
		return
	var top := hz
	if top <= 0.0:
		top = fastest(act)
	if top <= 0.0:
		return
	_ask_window(act, top)
	var view = _surface_view(act.getWindow().getDecorView(), 0)
	if view == null:
		return
	var holder = view.getHolder()
	var surface = holder.getSurface() if holder else null
	if surface == null or not surface.has_java_method("setFrameRate") or not surface.isValid():
		return
	if _api() >= 31:
		surface.setFrameRate(top, FIXED_SOURCE, ALWAYS)
	else:
		surface.setFrameRate(top, FIXED_SOURCE)
	said = top

static func _api() -> int:
	var v = JavaClassWrapper.wrap("android.os.Build$VERSION")
	var n = v.get("SDK_INT") if v else null
	return int(n) if n != null else 0

## The window's own wish. Its two public fields are set through reflection (the bridge calls
## methods but does not write fields), and the window takes them on Android's own thread.
static func _ask_window(act, hz: float) -> void:
	if is_equal_approx(_window_said, hz):
		return
	var rt = Engine.get_singleton("AndroidRuntime")
	if not rt.has_method("createRunnableFromGodotCallable"):
		return
	var win = act.getWindow()
	var lp = win.getAttributes()
	var kls = JavaClassWrapper.wrap("java.lang.Class")
	if lp == null or kls == null:
		return
	var type = kls.forName("android.view.WindowManager$LayoutParams")
	if type == null:
		return
	var id := mode_for(act, hz)
	var f_mode = type.getField("preferredDisplayModeId")
	var f_rate = type.getField("preferredRefreshRate")
	if f_mode == null or f_rate == null:
		return
	if id > 0:
		f_mode.setInt(lp, id)
	f_rate.setFloat(lp, hz)
	_window_said = hz
	var run = rt.createRunnableFromGodotCallable(func() -> void: win.setAttributes(lp))
	_keep = [run, win, lp]
	act.runOnUiThread(run)

## The id of the screen mode at this rate and the size in use now; the nearest above it if none is
## exactly that. 0 when the system does not say.
static func mode_for(act, hz: float) -> int:
	var disp = act.getWindowManager().getDefaultDisplay()
	var now = disp.getMode() if disp else null
	var modes = disp.getSupportedModes() if disp else null
	if now == null or not modes is Array:
		return 0
	var w := int(now.getPhysicalWidth())
	var h := int(now.getPhysicalHeight())
	var id := 0
	var best := 1e9
	for m in modes:
		if m == null or int(m.getPhysicalWidth()) != w or int(m.getPhysicalHeight()) != h:
			continue
		var r := float(m.getRefreshRate())
		var off := absf(r - hz) + (100.0 if r < hz - 1.0 else 0.0)
		if off < best:
			best = off
			id = int(m.getModeId())
	return id

## What the screen can do and what it is doing now: [fastest, now], zeros when not on Android.
static func granted() -> Array:
	var act = _activity()
	if act == null:
		return [0.0, 0.0]
	var disp = act.getWindowManager().getDefaultDisplay()
	return [fastest(act), float(disp.getRefreshRate()) if disp else 0.0]

## The highest refresh rate among the screen's modes.
static func fastest(act) -> float:
	var disp = act.getWindowManager().getDefaultDisplay()
	if disp == null:
		return 0.0
	var best := 0.0
	var modes = disp.getSupportedModes()
	if modes is Array:
		for m in modes:
			if m != null:
				best = maxf(best, float(m.getRefreshRate()))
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
