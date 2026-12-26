extends Node
## The small app's downloads. The app itself holds only shell/ ; everything else comes as packs
## (.pck files) that tools/packs.py cut out of the full game and the build put beside the release.
##
##   user://packs/have.json   what is here and complete: {pack id: file name}
##   user://packs/want.json   what the player asked for: {"hd": true, "voices": ["ja"]}
##
## A pack is fetched in pieces of a few MB, several at once. Each piece is checked against its
## SHA-256 before it is written, and a map of the pieces is kept beside the file, so a download
## that stops (the network, the battery, another app) goes on from there. have.json changes only
## when everything asked for is complete: an update that stops half way leaves the old game whole.
##
## The versions that hold the whole game (Windows, Mac, the offline app) use the same packs to stay
## up to date: res://shell/bundled.json says which packs they were made of, and only what has
## changed since is fetched, noted in full.json and opened over their own files.
##
## This file is also in the packs themselves and stays the same script while the app runs:
## raise API here and in tools/packs.py if an old app could not read the new packs.

signal progress(got: int, all: int)

const API := 2                 # 2: the packs are locked, and only an engine with the key opens them
## The finished versions have a repository of their own; until it has one, the game's.
const RELEASES := ["https://github.com/tn00730353/weijian-releases/releases/latest/download/",
	"https://github.com/tn00730353/weijian-unpermitted/releases/latest/download/"]
const BUNDLED := "res://shell/bundled.json"
const DIR := "user://packs"
const WORKERS := 4
const STALL_S := 12.0
const TRIES := 6
const GIVE_UP_S := 40.0         # nothing at all has come for so long: say so, and offer to try again

static var manifest := {}

var why := ""              # what went wrong: "net", "space", "api", "disk"
var _stop := false
var _queue: Array = []
var _got := 0              # bytes written
var _live := {}            # request -> bytes of the piece on its way
var _all := 0
var _files := {}           # pack id -> {f, map, left, urls}
var _busy := 0

## Time that this app was really running. On a phone everything stands still while another app is in
## front: that time must not count as silence from the network.
var _now := 0
var _tick := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tick = Time.get_ticks_msec()

func _process(_dt: float) -> void:
	var t := Time.get_ticks_msec()
	_now += mini(t - _tick, 1000)
	_tick = t

static func here() -> bool:
	return OS.has_feature("shell") or OS.has_environment("WEIJIAN_PACKS") and not full()

## The whole game is in here, and it knows which packs that is.
static func full() -> bool:
	return not OS.has_feature("shell") and FileAccess.file_exists(BUNDLED)

static var _bundled := {}

static func bundled() -> Dictionary:
	if _bundled.is_empty() and full():
		var d = JSON.parse_string(FileAccess.get_file_as_string(BUNDLED))
		_bundled = d if d is Dictionary else {}
	return _bundled

static func have_name() -> String:
	return "full.json" if full() else "have.json"

static func here_now() -> Dictionary:
	return read(have_name())

## The build this game stands at: its own, or the one it was brought up to.
static func build() -> int:
	return maxi(int(bundled().get("build", 0)), int(here_now().get("_build", 0)))

## Textures are packed otherwise for a computer than for a phone.
static func _list_name() -> String:
	return {"Windows": "packs-win.json", "macOS": "packs-mac.json"}.get(OS.get_name(), "packs.json")

## A whole game that is itself newer than what was fetched for an older one: that goes.
static func settle() -> void:
	var have := here_now()
	if have.is_empty() or int(have.get("_build", 0)) <= int(bundled().get("build", 0)):
		if DirAccess.dir_exists_absolute(DIR):
			if not have.is_empty():
				DirAccess.remove_absolute(DIR.path_join(have_name()))
			tidy(true)

static func can_get(_id: String) -> bool:
	return here()

static func read(name_: String) -> Dictionary:
	var f := FileAccess.open(DIR.path_join(name_), FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}

## Written whole beside the old one, then put in its place.
static func write(name_: String, d: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var p := DIR.path_join(name_)
	var f := FileAccess.open(p + ".new", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d))
	var ok := f.get_error() == OK
	f.close()
	return ok and DirAccess.rename_absolute(p + ".new", p) == OK

static func file_of(p: Dictionary) -> String:
	return "%s.%s.pck" % [p.id, str(p.sha).left(12)]

## The packs the player's choice stands for, out of the manifest.
static func wanted(want: Dictionary) -> Array:
	var out: Array = []
	if full():
		return missing(manifest.get("packs", []))
	for p in manifest.get("packs", []):
		match str(p.group):
			"game":
				out.append(p)
			"hd":
				if want.get("hd", false):
					out.append(p)
			_:
				if str(p.group).trim_prefix("voice_") in want.get("voices", []):
					out.append(p)
	return out

static func missing(packs: Array) -> Array:
	var have := here_now()
	var own: Dictionary = bundled().get("packs", {})
	return packs.filter(func(p): return not (not have.has(p.id) and own.get(p.id, "") == p.sha) and (have.get(p.id, "") != file_of(p) or not FileAccess.file_exists(DIR.path_join(file_of(p)))))

static func size_of(packs: Array) -> int:
	var n := 0
	for p in packs:
		n += int(p.size)
	return n

func stop() -> void:
	_stop = true

## The list of the newest packs. (seconds: how long a slow network may take)
func look(seconds := 15.0) -> bool:
	var from: Array = [OS.get_environment("WEIJIAN_PACKS")] if OS.has_environment("WEIJIAN_PACKS") else RELEASES.map(func(r): return r + _list_name())
	var h := HTTPRequest.new()
	add_child(h)
	h.timeout = seconds
	var ok := false
	for url: String in from:
		if ok or h.request(url) != OK:
			continue
		var r: Array = await h.request_completed
		if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200:
			var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
			if d is Dictionary and d.has("packs"):
				manifest = d
				ok = true
	h.queue_free()
	why = "" if ok else "net"
	if ok and int(manifest.get("api", 1)) > API:
		why = "api"
		return false
	return ok

## Voices or the like for a game that is already running: fetched, and opened at once.
func fetch(groups: Array) -> bool:
	if manifest.is_empty() and not await look():
		return false
	var packs: Array = manifest.packs.filter(func(p): return p.group in groups)
	if packs.is_empty() or not await get_packs(packs):
		return false
	var want := read("want.json")
	for g in groups:
		var c := str(g).trim_prefix("voice_")
		var v: Array = want.get("voices", [])
		if not c in v:
			v.append(c)
		want["voices"] = v
	write("want.json", want)
	for p in packs:
		if not ProjectSettings.load_resource_pack(DIR.path_join(file_of(p)), true):
			return false
	return true

func get_packs(packs: Array) -> bool:
	var todo := missing(packs)
	DirAccess.make_dir_recursive_absolute(DIR)
	why = ""
	_stop = false
	_queue = []
	_files = {}
	_live = {}
	_all = size_of(todo)
	_got = 0
	var need := 0
	for p in todo:
		var path := DIR.path_join(file_of(p))
		var n: int = p.chunks.size()
		var map := PackedByteArray()
		if FileAccess.file_exists(path + ".part") and FileAccess.file_exists(path + ".map"):
			map = FileAccess.get_file_as_bytes(path + ".map")
		if map.size() != n:
			map.resize(n)
			map.fill(0)
			FileAccess.open(path + ".part", FileAccess.WRITE)
		var f := FileAccess.open(path + ".part", FileAccess.READ_WRITE)
		if f == null:
			why = "disk"
			return false
		_files[p.id] = {"p": p, "f": f, "map": map, "path": path, "url": "", "url_t": 0}
		for i in n:
			var len_ := _len(p, i)
			if map[i] == 1:
				_got += len_
			else:
				need += len_
				_queue.append([p.id, i, 0])
	var room := DirAccess.open(DIR)
	if room and room.get_space_left() > 0 and room.get_space_left() < need + 150_000_000:
		why = "space"
		return false
	DisplayServer.screen_set_keep_on(true)
	progress.emit(_got, _all)
	_busy = WORKERS
	_good_ms = _now
	for i in WORKERS:
		_work()
	while _busy > 0:
		await get_tree().process_frame
		var n := _got
		for h in _live:
			n += h.get_downloaded_bytes()
		progress.emit(mini(n, _all), _all)
	DisplayServer.screen_set_keep_on(false)
	for id in _files:
		_files[id].f.close()
	if why != "" or _stop:
		return false
	for id in _files:
		var fl: Dictionary = _files[id]
		if DirAccess.rename_absolute(fl.path + ".part", fl.path) != OK:
			why = "disk"
			return false
		DirAccess.remove_absolute(fl.path + ".map")
	var have := here_now()
	# a pack that the newest game no longer has would be opened over it with old things
	var known: Array = manifest.packs.map(func(p): return p.id)
	for id in have.keys():
		if not id in known:
			have.erase(id)
	for p in packs:
		have[p.id] = file_of(p)
	if full():
		have["_build"] = int(manifest.get("build", 0))
	if not write(have_name(), have):
		why = "disk"
		return false
	return true

static func _len(p: Dictionary, i: int) -> int:
	return mini(int(p.chunk), int(p.size) - i * int(p.chunk))

var _good_ms := 0

func _work() -> void:
	var h := HTTPRequest.new()
	# (not on threads of its own: giving up a request whose server has gone silent then waits for
	# its thread, and the whole app with it)
	h.download_chunk_size = 1048576
	add_child(h)
	while not _queue.is_empty() and why == "" and not _stop:
		var job: Array = _queue.pop_front()
		if await _piece(h, job[0], job[1]):
			_good_ms = _now
			continue
		if why != "" or _stop:
			break
		job[2] += 1
		if job[2] >= TRIES or _now - _good_ms > GIVE_UP_S * 1000.0 and not _live.keys().any(func(o: HTTPRequest) -> bool: return o.get_downloaded_bytes() > 0):
			why = "net"
			break
		_queue.append(job)
		var until := _now + int(minf(pow(2.0, job[2] - 1), 15.0) * 1000.0)
		while _now < until and why == "" and not _stop:
			await get_tree().process_frame
	h.queue_free()
	_busy -= 1

func _piece(h: HTTPRequest, id: String, i: int) -> bool:
	var fl: Dictionary = _files[id]
	var p: Dictionary = fl.p
	var url := await _where(h, fl)
	if url == "":
		return false
	var from := i * int(p.chunk)
	var n := _len(p, i)
	var r := await _ask(h, url, ["Range: bytes=%d-%d" % [from, from + n - 1]], true)
	if r.is_empty() or r[0] != HTTPRequest.RESULT_SUCCESS or not r[1] in [200, 206]:
		fl.url = ""              # the address may have run out: ask for it again
		return false
	var body: PackedByteArray = r[3]
	if r[1] == 200 and body.size() == int(p.size) and int(p.size) > n:
		body = body.slice(from, from + n)
	if body.size() != n or _sha(body) != p.chunks[i]:
		return false
	var f: FileAccess = fl.f
	f.seek(from)
	f.store_buffer(body)
	f.flush()
	if f.get_error() != OK:
		why = "disk"
		return false
	fl.map[i] = 1
	var m := FileAccess.open(fl.path + ".map", FileAccess.WRITE)
	if m:
		m.store_buffer(fl.map)
		m.close()
	_got += n
	return true

static func _sha(b: PackedByteArray) -> String:
	var c := HashingContext.new()
	c.start(HashingContext.HASH_SHA256)
	c.update(b)
	return c.finish().hex_encode()

## The release's address leads on to a storage server, with a key that is good for some minutes.
## It is asked once for each file, not once for each piece.
func _where(h: HTTPRequest, fl: Dictionary) -> String:
	if fl.url != "" and Time.get_ticks_msec() - fl.url_t < 240_000:
		return fl.url
	var url: String = str(manifest.base) + str(fl.p.file)
	h.max_redirects = 0
	var r := await _ask(h, url, ["Range: bytes=0-0"], false)
	h.max_redirects = 8
	if r.is_empty():
		return ""
	var at := url
	if r[1] in [301, 302, 303, 307, 308]:
		at = ""
		for line in r[2]:
			if str(line).to_lower().begins_with("location:"):
				at = str(line).substr(9).strip_edges()
	elif not r[1] in [200, 206]:
		return ""
	fl.url = at
	fl.url_t = Time.get_ticks_msec()
	return at

## One request, given up when nothing has come for a while. ([] = no answer)
func _ask(h: HTTPRequest, url: String, head: Array, count: bool) -> Array:
	var box := {"r": []}
	var done := func(a: int, b: int, c: PackedStringArray, d: PackedByteArray) -> void: box.r = [a, b, c, d]
	h.request_completed.connect(done, CONNECT_ONE_SHOT)
	if h.request(url, PackedStringArray(head)) != OK:
		h.request_completed.disconnect(done)
		return []
	if count:
		_live[h] = true
	var last := -1
	var t := _now
	while box.r.is_empty():
		await get_tree().process_frame
		var n := h.get_downloaded_bytes()
		if n != last:
			last = n
			t = _now
		if _now - t > STALL_S * 1000.0 or _stop or why != "":
			break
	_live.erase(h)
	if box.r.is_empty():
		h.cancel_request()
		if h.request_completed.is_connected(done):
			h.request_completed.disconnect(done)
	return box.r

## Files of older versions, and of downloads that no longer count.
static func tidy(keep_parts := false) -> void:
	var keep: Array = here_now().values().map(func(v): return str(v)) + ["have.json", "want.json", "full.json"]
	for n in DirAccess.get_files_at(DIR):
		if n in keep or keep_parts and (n.ends_with(".part") or n.ends_with(".map")):
			continue
		DirAccess.remove_absolute(DIR.path_join(n))

## What was fetched since this whole game was made. Should any of it be gone, the game starts as it
## was made, and the next start asks again.
static func open_full() -> void:
	var have := here_now()
	have.erase("_build")
	var files: Array = have.values().map(func(v): return DIR.path_join(str(v)))
	if not files.all(func(f): return FileAccess.file_exists(f)):
		DirAccess.remove_absolute(DIR.path_join(have_name()))
		return
	for f in files:
		if not ProjectSettings.load_resource_pack(f, true):
			push_warning("packs: %s does not open" % f)
			DirAccess.remove_absolute(DIR.path_join(have_name()))
			return

## Every pack that is here, opened over the app's own files.
static func open_all(want: Dictionary) -> bool:
	var have := read("have.json")
	for id in have.duplicate():
		var g := group_of(id)
		if g == "hd" and not want.get("hd", false):
			continue
		if not FileAccess.file_exists(DIR.path_join(have[id])) or not ProjectSettings.load_resource_pack(DIR.path_join(have[id]), true):
			have.erase(id)
			write("have.json", have)
			return false
	return have.has("core")

static func group_of(id: String) -> String:
	return "hd" if id.begins_with("hd") else id if id.begins_with("voice_") else "game"
