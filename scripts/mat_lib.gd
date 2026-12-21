class_name MatLib
extends RefCounted
## Material library: every surface in the game comes from here.
## Textures are the project's own (tools/make_textures.py); normal maps are in Godot's OpenGL convention.
## When the build fetched Poly Haven's CC0 scans (tools/fetch_assets.py -> res://hd/), those are used instead.

const TEX := "res://textures/"

# key: [texture base or "", tile size in metres, tint, roughness scale, metallic]
const SURFACES := {
	"Tile2": ["T_Tile2", 0.9, Color(1, 1, 1), 1.0, 0.0],
	"Plaster": ["T_Plaster", 1.6, Color(1, 1, 1), 1.0, 0.0],
	"PlasterGreen": ["T_Plaster", 1.6, Color(0.62, 0.86, 0.72), 1.0, 0.0],
	"PlasterBlue": ["T_Plaster", 1.6, Color(0.66, 0.78, 0.9), 1.0, 0.0],
	"PlasterPink": ["T_Plaster", 1.6, Color(0.95, 0.76, 0.74), 1.0, 0.0],
	"PlasterCream": ["T_Plaster", 1.6, Color(0.98, 0.9, 0.72), 1.0, 0.0],
	"PlasterMint": ["T_Plaster", 1.6, Color(0.78, 0.93, 0.86), 1.0, 0.0],
	"Terrazzo": ["T_Terrazzo", 1.2, Color(1, 1, 1), 0.8, 0.0],
	"Mosaic": ["T_Mosaic", 0.6, Color(1, 1, 1), 0.7, 0.0],
	"TerrazzoWarm": ["T_Terrazzo", 1.2, Color(1.0, 0.86, 0.72), 0.8, 0.0],
	"TerrazzoGreen": ["T_Terrazzo", 1.2, Color(0.8, 0.95, 0.84), 0.8, 0.0],
	"FloorTile": ["T_Tile2", 0.6, Color(0.96, 0.9, 0.82), 0.6, 0.0],
	"WoodDark": ["T_Wood", 1.0, Color(0.55, 0.42, 0.34), 0.9, 0.0],
	"Concrete": ["T_Concrete", 2.2, Color(1, 1, 1), 1.0, 0.0],
	"TinBlue": ["T_TinBlue", 1.2, Color(1, 1, 1), 1.0, 0.3],
	"TinGreen": ["T_TinGreen", 1.2, Color(1, 1, 1), 1.0, 0.3],
	"Wood": ["T_Wood", 1.0, Color(1, 1, 1), 1.0, 0.0],
	"RedWood": ["T_Wood", 1.0, Color(0.78, 0.32, 0.26), 0.7, 0.0],
	"Asphalt": ["T_Asphalt", 3.0, Color(1, 1, 1), 1.0, 0.0],
	"Iron": ["T_Iron", 1.0, Color(1, 1, 1), 1.0, 0.5],
	"Steel": ["T_Iron", 1.0, Color(2.4, 2.4, 2.5), 0.45, 0.85],
	"Shutter": ["T_Shutter", 1.0, Color(1, 1, 1), 1.0, 0.4],
}

# key: [colour, roughness, metallic]
const FLATS := {
	"Black": [Color(0.015, 0.015, 0.016), 0.6, 0.0],
	"TrashPlastic": [Color(0.035, 0.038, 0.042), 0.3, 0.0],   # a black bin bag: shiny, so its folds catch the light
	"Fabric": [Color(0.32, 0.27, 0.24), 1.0, 0.0],
	"Quilt": [Color(0.45, 0.1, 0.13), 0.95, 0.0],
	"White": [Color(0.72, 0.72, 0.69), 0.35, 0.0],
	"PlasticRed": [Color(0.55, 0.03, 0.03), 0.45, 0.0],
	"PlasticBlue": [Color(0.04, 0.16, 0.45), 0.45, 0.0],
	"Paper": [Color(0.66, 0.63, 0.55), 0.95, 0.0],
	"PaintWhite": [Color(0.75, 0.75, 0.72), 0.7, 0.0],
	"PaintYellow": [Color(0.75, 0.55, 0.05), 0.7, 0.0],
	"PaintRed": [Color(0.55, 0.04, 0.03), 0.7, 0.0],
	"Cardboard": [Color(0.46, 0.33, 0.2), 0.95, 0.0],
	"Leaf": [Color(0.06, 0.16, 0.05), 0.8, 0.0],
	"Rubber": [Color(0.03, 0.03, 0.03), 0.85, 0.0],
	"Brass": [Color(0.55, 0.4, 0.15), 0.35, 0.9],
	"CurtainRed": [Color(0.4, 0.07, 0.06), 0.95, 0.0],
	"Straw": [Color(0.52, 0.43, 0.25), 0.85, 0.0],
	"Felt": [Color(0.08, 0.32, 0.18), 0.98, 0.0],
	"Ivory": [Color(0.86, 0.84, 0.74), 0.35, 0.0],
	"TileGreen": [Color(0.18, 0.5, 0.32), 0.4, 0.0],
	"PlasticPink": [Color(0.86, 0.45, 0.55), 0.5, 0.0],
	"PlasticGreen": [Color(0.3, 0.62, 0.36), 0.5, 0.0],
	"PlasticYellow": [Color(0.9, 0.75, 0.2), 0.5, 0.0],
	"Caipo": [Color(0.36, 0.21, 0.08), 0.5, 0.0],        # salted dried radish: amber brown, a little shiny
	"Enamel": [Color(0.82, 0.84, 0.8), 0.3, 0.0],
	"Chrome": [Color(0.8, 0.8, 0.82), 0.18, 1.0],
	"Linen": [Color(0.68, 0.66, 0.6), 0.95, 0.0],
	"Wok": [Color(0.06, 0.055, 0.05), 0.45, 0.7],   # seasoned black steel
	"PillowCase": [Color(0.8, 0.78, 0.72), 0.97, 0.0],
	"PillowPink": [Color(0.78, 0.6, 0.6), 0.97, 0.0],
	"CurtainGreen": [Color(0.15, 0.28, 0.19), 0.95, 0.0],
	"CurtainBeige": [Color(0.58, 0.5, 0.36), 0.95, 0.0],
	"CurtainBlue": [Color(0.12, 0.19, 0.38), 0.95, 0.0],
}

# key: [colour, energy]
const GLOWS := {
	"GlowTube": [Color(0.86, 1.0, 0.93), 6.0],
	"GlowRed": [Color(1.0, 0.06, 0.03), 7.0],
	"GlowRedDim": [Color(1.0, 0.16, 0.06), 1.6],
	"GlowSodium": [Color(1.0, 0.55, 0.18), 8.0],
	"GlowGreen": [Color(0.25, 1.0, 0.45), 5.0],
	"GlowPink": [Color(1.0, 0.22, 0.6), 5.0],
	"GlowWarm": [Color(1.0, 0.72, 0.42), 4.0],
	"WindowWarm": [Color(1.0, 0.62, 0.32), 0.8],
	"WindowCool": [Color(0.45, 0.62, 1.0), 0.55],
	"WindowDim": [Color(0.9, 0.5, 0.25), 0.45],
}

# picture quads: [texture, emissive energy (0 = lit by the scene)]
const PICTURES := {
	"SignScooter": ["T_Sign_Scooter_D.jpg", 2.2],
	"SignBetel": ["T_Sign_Betel_D.jpg", 2.6],
	"PosterLeak": ["T_Sign_Leak_D.jpg", 0.0],
	"Permit": ["T_Permit_D.jpg", 0.0],
	"Couplet": ["T_Couplet_D.jpg", 0.0],
	"Doorplate": ["T_Doorplate_D.jpg", 0.0],
	"Portrait": ["T_Portrait_D.jpg", 0.0],
	"Portrait2": ["T_Portrait2_D.jpg", 0.0],
	"Portrait3": ["T_Portrait3_D.jpg", 0.0],
	"Portrait4": ["T_Portrait4_D.jpg", 0.0],
	"Portrait5": ["T_Portrait5_D.jpg", 0.0],
	"Portrait6": ["T_Portrait6_D.jpg", 0.0],
	"Newspaper": ["T_Newspaper_D.jpg", 0.0],
	"Calendar": ["T_Calendar_D.jpg", 0.0],
	"CalendarNew": ["T_CalendarNew_D.jpg", 0.0],
	"NoticeWater": ["T_Notice_Water_D.jpg", 0.0],
	"NoticeSurvey": ["T_Notice_Survey_D.jpg", 0.0],
	"Flyers": ["T_Flyers_D.png", 0.0],
	"Meter": ["T_Meter_D.jpg", 0.0],
}

const HD_INDEX := "res://hd/index.json"
const NO_HD := ["Steel"]   # stainless water tanks keep the clean procedural metal

var _cache := {}
var _scenes := {}
var mobile := false
var hd := {"textures": {}, "models": {}}

func _init(is_mobile: bool) -> void:
	mobile = is_mobile
	if FileAccess.file_exists(HD_INDEX):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(HD_INDEX))
		if j is Dictionary:
			hd = j
			if not hd.has("textures"):
				hd["textures"] = {}
			if not hd.has("models"):
				hd["models"] = {}

func _hd_tex(key: String) -> Dictionary:
	if not SURFACES.has(key) or key in NO_HD:
		return {}
	var base: String = SURFACES[key][0]
	var t: Variant = hd["textures"].get(base)
	return t if t is Dictionary else {}

func tile(key: String) -> float:
	var h := _hd_tex(key)
	if not h.is_empty():
		return float(h.get("tile", 1.0))
	if SURFACES.has(key):
		return SURFACES[key][1]
	return 1.0

## A Poly Haven model fetched at build time, or null when the build has none.
func hd_scene(name: String) -> PackedScene:
	if _scenes.has(name):
		return _scenes[name]
	var ps: PackedScene = null
	# the wardrobes no free model gets right are built in code (furniture.gd)
	if name == "Wardrobe" or name == "Wardrobe2":
		ps = preload("res://scripts/furniture.gd").wardrobe(self, 0 if name == "Wardrobe" else 1)
		_scenes[name] = ps
		return ps
	var m: Variant = hd["models"].get(name)
	if m is Dictionary and ResourceLoader.exists(str(m.get("file", ""))):
		var r := load(str(m["file"]))
		if r is PackedScene:
			ps = r
	_scenes[name] = ps
	return ps

## A scene built in code (furniture.gd) kept under a name, so prop() fits it like a fetched model.
func add_scene(name: String, ps: PackedScene) -> void:
	_scenes[name] = ps

func has_scene(name: String) -> bool:
	return _scenes.get(name) != null

func hd_count() -> int:
	return hd["textures"].size() + hd["models"].size()

func is_glow(key: String) -> bool:
	return GLOWS.has(key) or (PICTURES.has(key) and PICTURES[key][1] > 0.0)

func _tex(name: String) -> Texture2D:
	var path := TEX + name
	if ResourceLoader.exists(path):
		return load(path)
	return null

func _load_any(path: String) -> Texture2D:
	if path != "" and ResourceLoader.exists(path):
		return load(path)
	return null

func get_mat(key: String) -> Material:
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.resource_name = key
	if SURFACES.has(key):
		var d: Array = SURFACES[key]
		var base: String = d[0]
		m.albedo_texture = _tex(base + "_D.jpg")
		m.albedo_color = d[2]
		m.normal_enabled = true
		m.normal_texture = _tex(base + "_N.png")
		m.normal_scale = 1.0
		m.roughness_texture = _tex(base + "_R.png")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.roughness = d[3]
		m.metallic = d[4]
		m.metallic_specular = 0.5
		var h := _hd_tex(key)
		if not h.is_empty():
			var fl: Dictionary = h.get("files", {})
			var tint: Array = h.get("tint", [1, 1, 1])
			var td := _load_any(str(fl.get("_D", "")))
			if td:
				m.albedo_texture = td
				m.albedo_color = d[2] * Color(float(tint[0]), float(tint[1]), float(tint[2]))
				var tn := _load_any(str(fl.get("_N", "")))
				var tr := _load_any(str(fl.get("_R", "")))
				if tn:
					m.normal_texture = tn
				if tr:
					m.roughness_texture = tr
					m.roughness = 1.0
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	elif FLATS.has(key):
		var f: Array = FLATS[key]
		m.albedo_color = f[0]
		m.roughness = f[1]
		m.metallic = f[2]
	elif GLOWS.has(key):
		var g: Array = GLOWS[key]
		m.albedo_color = Color(0.02, 0.02, 0.02)
		m.emission_enabled = true
		m.emission = g[0]
		m.emission_energy_multiplier = g[1]
	elif PICTURES.has(key):
		var p: Array = PICTURES[key]
		var t := _tex(p[0])
		m.albedo_texture = t
		m.roughness = 0.85
		if p[0].ends_with(".png"):
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.5
		if p[1] > 0.0:
			m.albedo_color = Color(0.15, 0.15, 0.15)
			m.emission_enabled = true
			m.emission_texture = t
			m.emission_energy_multiplier = p[1]
	elif key == "Glass":
		m.albedo_color = Color(0.05, 0.07, 0.08, 0.28)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.05
		m.metallic = 0.3
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	elif key == "Silhouette":
		m.albedo_color = Color(0, 0, 0)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.albedo_color = Color(0.5, 0.5, 0.5)
	if mobile and m.normal_enabled and not (key in ["Tile2", "Terrazzo", "Concrete", "TinBlue", "Plaster", "PlasterGreen"]):
		m.normal_enabled = false   # save bandwidth on phones
	_cache[key] = m
	return m

## Grime and damp decals (projected onto walls and ceilings).
func decal_tex(name: String) -> Texture2D:
	return _tex(name)

## A private copy for something that flickers on its own.
func unique_glow(key: String) -> StandardMaterial3D:
	var m: StandardMaterial3D = get_mat(key).duplicate()
	return m
