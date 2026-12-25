extends RefCounted
## What this device is, and how hard the chosen graphics settings are on it: the chip (SoC) by its
## model number or its graphics core, a class for it, and an estimate of the load. The menu shows
## it (settings_menu.gd) and the game says so once when the frames really drop (hud.gd).

## 晶片型號 -> [name, class]. Class 1 入門, 2 中階, 3 高階, 4 旗艦, 5 頂級旗艦.
const CHIPS := {
	"SM8975": ["Snapdragon 8 Elite Extreme Gen 6", 5], "SM8950": ["Snapdragon 8 Elite Gen 6", 5],
	"SM8850": ["Snapdragon 8 Elite Gen 5", 4], "SM8845": ["Snapdragon 8 Gen 5", 4], "SM8750": ["Snapdragon 8 Elite", 4],
	"SM8735": ["Snapdragon 8s Gen 4", 4], "SM8650": ["Snapdragon 8 Gen 3", 4], "SM8635": ["Snapdragon 8s Gen 3", 3],
	"SM8550": ["Snapdragon 8 Gen 2", 4], "SM8475": ["Snapdragon 8+ Gen 1", 3], "SM8450": ["Snapdragon 8 Gen 1", 3],
	"SM8350": ["Snapdragon 888", 3], "SM8250": ["Snapdragon 865/870", 3], "SM8150": ["Snapdragon 855", 2],
	"SM7675": ["Snapdragon 7+ Gen 3", 3], "SM7475": ["Snapdragon 7+ Gen 2", 3], "SM7550": ["Snapdragon 7 Gen 3", 2],
	"SM7450": ["Snapdragon 7 Gen 1", 2], "SM7435": ["Snapdragon 7s Gen 2", 2], "SM7325": ["Snapdragon 778G", 2],
	"SM6450": ["Snapdragon 6 Gen 1", 2], "SM6375": ["Snapdragon 695", 1], "SM4450": ["Snapdragon 4 Gen 2", 1],
	"MT6993": ["天璣 9500", 4], "MT6991": ["天璣 9400／9400+", 4], "MT6989": ["天璣 9300", 4], "MT6985": ["天璣 9200", 4],
	"MT6983": ["天璣 9000", 3], "MT6899": ["天璣 8400", 3], "MT6897": ["天璣 8300", 3], "MT6895": ["天璣 8100", 3],
	"MT6893": ["天璣 1200", 2], "MT6886": ["天璣 7200", 2], "MT6878": ["天璣 7300", 2], "MT6877": ["天璣 1080", 2],
	"MT6835": ["天璣 6100", 1], "MT6833": ["天璣 700", 1], "MT6789": ["Helio G99", 1], "MT6769": ["Helio G85", 1],
	"S5E9955": ["Exynos 2500", 4], "S5E9945": ["Exynos 2400", 4], "S5E9925": ["Exynos 2200", 3], "S5E8845": ["Exynos 1480", 2],
	"S5E8835": ["Exynos 1380", 2], "S5E8825": ["Exynos 1280", 1],
	"GS101": ["Google Tensor", 3], "GS201": ["Google Tensor G2", 3], "ZUMA": ["Google Tensor G3", 3],
}
const CLASS_NAMES := ["未知", "入門", "中階", "高階", "旗艦", "頂級旗艦"]
## About how many full-resolution pictures of ordinary cost each class draws in a second, over 60.
const POWER := [1.2, 0.55, 1.0, 1.7, 2.9, 3.6]

static var _found := {}

## {chip, gpu, tier}. Asked once: on Android the chip's model number is a system property.
static func find(mobile: bool) -> Dictionary:
	if not _found.is_empty():
		return _found
	var gpu := RenderingServer.get_video_adapter_name()
	var chip := OS.get_processor_name()
	var tier := 0
	if OS.get_name() == "Android":
		for prop: String in ["ro.soc.model", "ro.board.platform"]:
			var out: Array = []
			if OS.execute("getprop", [prop], out) != 0 or out.is_empty():
				continue
			var got := str(out[0]).strip_edges().to_upper()
			for k: String in CHIPS:
				if got.begins_with(k):
					chip = CHIPS[k][0]
					tier = CHIPS[k][1]
			if tier > 0:
				break
			if got != "" and chip == "":
				chip = got
	if tier == 0:
		tier = tier_of_gpu(gpu, mobile)
	_found = {"chip": chip if chip != "" else gpu, "gpu": gpu, "tier": tier}
	return _found

## Bounced light in real time writes into its pictures from many threads at once. A Mac on an older
## macOS (before 14) or an older graphics core cannot, and the game closed itself on the first picture.
static func can_bounce_light() -> bool:
	var rd := RenderingServer.get_rendering_device()
	return rd == null or rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_R32_UINT, RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_ATOMIC_BIT)

## The class by the graphics core's name, for a chip that is not in the table.
static func tier_of_gpu(gpu: String, mobile: bool) -> int:
	var g := gpu.to_lower()
	var num := 0
	var rx := RegEx.create_from_string("(\\d{2,4})")
	var hit := rx.search(g)
	if hit:
		num = int(hit.get_string(1))
	if g.contains("adreno"):
		if num >= 845 and num < 900:
			return 5
		return 4 if num >= 740 else (3 if num >= 650 else (2 if num >= 618 else 1))
	if g.contains("immortalis"):
		return 4
	if g.contains("mali"):
		if g.contains("-g") and num >= 100:
			return 3 if num >= 710 else (2 if num >= 610 else 1)
		return 2 if num >= 76 else 1
	if g.contains("xclipse"):
		return 4 if num >= 940 else 3
	if g.contains("apple"):
		return 5 if apple_chip(gpu)[0] >= 4 else 4
	if g.contains("llvmpipe") or g.contains("swiftshader") or g.contains("software"):
		return 1
	if not mobile:
		return 4 if (g.contains("rtx") or g.contains("radeon rx") or g.contains("geforce")) else 3
	return 0

## [generation, size] of a Mac's chip out of its name: "Apple M4 Pro" -> [4, 1]. Size 0 is the plain
## chip, 1 Pro, 2 Max, 3 Ultra; generation 0 is no M chip at all.
static func apple_chip(name: String) -> Array:
	var hit := RegEx.create_from_string("(?i)apple m(\\d+)(?: (pro|max|ultra))?").search(name)
	if hit == null:
		return [0, 0]
	return [int(hit.get_string(1)), maxi(0, ["", "pro", "max", "ultra"].find(hit.get_string(2).to_lower()))]

## How many lines the 3D picture is really drawn with before MetalFX builds the screen's own number
## out of it and the frames before. A Retina screen has 1900 to 2200 lines and refreshes 120 times a
## second: drawn in full, with light bouncing in real time, no plain chip keeps up.
static func apple_lines(gen: int, size: int) -> int:
	var l: int = [1260, 1500, 1840, 2160][clampi(size, 0, 3)]
	if gen <= 3:
		return int(l * 0.86)
	return int(l * (1.0 + 0.06 * mini(gen - 4, 3)))

## The frame rate the settings ask for.
static func target_fps(v: Dictionary) -> float:
	var f := int(v.fps)
	if f > 0:
		return float(f)
	var hz := screen_hz()
	return hz if f == 0 else maxf(hz, 120.0)

## How often the screen refreshes now.
static func screen_hz() -> float:
	var hz := DisplayServer.screen_get_refresh_rate() if DisplayServer.get_name() != "headless" else 60.0
	return hz if is_finite(hz) and hz >= 30.0 and hz <= 500.0 else 60.0

## 0..: how much of the device the settings are expected to take (1 = all of it).
static func load_of(v: Dictionary, tier: int, mobile: bool) -> float:
	var sc := float(v.scale)
	var cost := 0.35 + 0.65 * sc * sc
	cost *= 1.0 + [0.0, 0.12, 0.26, 0.45][clampi(int(v.shadow_q), 0, 3)]
	cost *= 1.0 + [0.0, 0.14, 0.3][clampi(int(v.lights), 0, 2)]
	cost *= [0.8, 0.95, 1.1, 1.2][clampi(int(v.quality), 0, 3)]
	cost *= 1.0 + [0.0, 0.05, 0.1][clampi(int(v.mirror), 0, 2)]
	if bool(v.fog):
		cost *= 1.04 if mobile else 1.15
	return cost * (target_fps(v) / 60.0) / float(POWER[clampi(tier, 0, 5)])

## The load in a word and a colour.
static func load_word(l: float) -> Array:
	if l < 0.45:
		return ["輕鬆", Color(0.6, 0.9, 0.6)]
	if l < 0.8:
		return ["適中", Color(0.85, 0.9, 0.6)]
	if l < 1.15:
		return ["偏高，裝置可能會發熱", Color(1.0, 0.78, 0.4)]
	return ["過高，可能達不到這個影格率", Color(1.0, 0.5, 0.42)]
