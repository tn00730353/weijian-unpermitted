extends Node3D
## The radio-cassette recorders (收錄音機) in the flats: 互動 puts a tape on, again for the next song,
## and after the last one switches it off. While one plays it is the music of the whole building,
## louder the nearer you are, and the night outside steps back. The songs are the game's own
## (tools/make_songs.py): instrumentals in the manner of old Taiwanese songs, nobody's copyright.

const L := preload("res://scripts/lang.gd")
const SONGS := [
	["Song_1", "〈巷尾的燈〉", "卡帶轉了起來。是一首圓舞曲，小提琴拉得很慢，像有人在空房間裡跳舞。"],
	["Song_2", "〈雨停彼暝〉", "換了一首。喇叭聲悶悶的，像隔著一道牆在吹。"],
	["Song_3", "〈樓頂的月〉", "月琴，彈的人很慢。\n唱到一半，有個女人跟著哼了起來。"],
	["Song_4", "（標籤是空白的）", "標籤上什麼都沒寫。是第一首……可是調子不太對。"],
]
const BESIDE := 31.0       # how far into the blank tape she stops to breathe

var building
var song := -1             # -1: off
var at: Vector3 = Vector3.ZERO
var _pl: AudioStreamPlayer3D
var _lamp: OmniLight3D
var _quiet := 0.0
var _said := false
var _t := 0.0
var _gap := -1.0          # between two songs

func _ready() -> void:
	_pl = AudioStreamPlayer3D.new()
	_pl.bus = "SFX"
	_pl.unit_size = 9.0
	_pl.max_db = 0.0
	_pl.panning_strength = 0.55
	_pl.attenuation_filter_cutoff_hz = 9000.0
	add_child(_pl)
	# (stop() does not say finished: only a song that came to its end does)
	_pl.finished.connect(func(): _gap = 3.0)
	_lamp = OmniLight3D.new()       # the dial lights up
	_lamp.light_color = Color(1.0, 0.72, 0.36)
	_lamp.light_energy = 0.35
	_lamp.omni_range = 0.9
	_lamp.shadow_enabled = false
	_lamp.visible = false
	add_child(_lamp)
	set_process(false)

func playing() -> bool:
	return song >= 0

func _here(it: Dictionary) -> bool:
	return playing() and at.distance_to((it.bb as AABB).get_center()) < 0.5

func hint(it: Dictionary) -> String:
	if not _here(it):
		return "打開收錄音機"
	return "換下一首歌" if song < SONGS.size() - 1 else "關掉收錄音機"

func press(it: Dictionary) -> String:
	if _here(it):
		if song == SONGS.size() - 1:
			off()
			return "你按下停止。\n整棟樓安靜得太快了。"
		return _play(song + 1)
	at = (it.bb as AABB).get_center()
	return _play(maxi(song, 0))        # one that plays elsewhere stops: the same song goes on here

func _play(i: int) -> String:
	var s: AudioStream = load("res://audio/radio/%s.ogg" % SONGS[i][0])
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = false
	_gap = -1.0
	song = i
	_t = 0.0
	_said = false
	_pl.global_position = at
	_pl.stream = s
	_pl.volume_db = -5.0
	_pl.play()
	# in front of the dial, on the side the room is
	_lamp.global_position = at + Vector3(0.0, 0.05, 0.0) + _front() * 0.2
	_lamp.visible = true
	_night(-15.0)
	set_process(true)
	return "%s\n%s" % [L.t(SONGS[i][1]), L.t(SONGS[i][2])]

func _front() -> Vector3:
	var p = building.player if "player" in building else null
	if p == null:
		return Vector3.ZERO
	var d: Vector3 = p.global_position - at
	d.y = 0.0
	return d.normalized()

func off() -> void:
	song = -1
	_pl.stop()
	_lamp.visible = false
	_night(-6.0)
	set_process(false)

## The insects and the street, further away while there is music.
func _night(db: float) -> void:
	building.night(db)

func _process(dt: float) -> void:
	if _gap > 0.0:
		# the tape runs on for a moment, then the next song; after the blank one it clicks off
		_gap -= dt
		if building.finished or (building.eggs and building.eggs.ending != ""):
			_gap = -1.0
		elif _gap <= 0.0:
			if song == SONGS.size() - 1:
				building.play_at("Click", at, -4.0, 0.8)
				off()
			else:
				_play((song + 1) % (SONGS.size() - 1))
		return
	if not _pl.playing:
		# an ending has silenced the house: stay off
		_quiet += dt
		if _quiet > 0.5:
			song = -1
			_lamp.visible = false
			set_process(false)
		return
	_quiet = 0.0
	_t += dt
	# under a voice it steps back, so every word can be heard
	var talk := false
	var m := building.get_parent() as Node
	var d = m.get("dialogue") if m else null
	if d:
		talk = float(d._busy) > 0.0
	_pl.volume_db = move_toward(_pl.volume_db, -15.0 if talk else -5.0, dt * 24.0)
	if song == SONGS.size() - 1 and not _said and _t > BESIDE:
		_said = true
		var p = building.player if "player" in building else null
		if p and p.has_method("_say"):
			building.play_at("Whisper", p.global_position - (-p.global_basis.z) * 0.8 + Vector3.UP * 1.5, -6.0, 0.85)
			p._say("哼歌的聲音停下來換氣。\n換氣聲不是從收錄音機裡來的。", 4.5)
