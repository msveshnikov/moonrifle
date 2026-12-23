extends Node
## Autoload "Sfx": sounds, Felix's voice, ambience and music. Files are found by name: assets/audio/sfx/<name>[_1.._9].(ogg|mp3|wav);
## several takes are chosen at random. Music: assets/audio/music/<theme>[_n].(mp3|ogg), themes menu, castle, forest, fight, boss, dawn.

const DIR := "res://assets/audio/"
const EXT := ["mp3", "ogg", "wav"]
const RESUME_MS := 60000
## Places without a piece of their own (files <theme>_1.ogg come first as soon as they exist): [the theme whose pieces are played, how fast
## and low, muffled above this many Hz (0 = not), room]. Slower is lower too, so a wood becomes a swamp and a waltz a graveyard.
const MOODS := {"thicket": ["forest", 0.93, 0.0, 0.2], "swamp": ["forest", 0.8, 2600.0, 0.4], "heart": ["menu", 0.78, 4200.0, 0.55], "last": ["boss", 1.0, 0.0, 0.0],
	"mother": ["castle", 0.86, 3600.0, 0.5], "credits": ["dawn", 0.92, 0.0, 0.2]}

var streams := {}                          ## name -> [AudioStream]
var music := {}                            ## theme -> [path]
var theme := ""
var track := ""                            ## path of the piece that plays
var _left := {}                            ## theme -> [track, position, when it was interrupted]
var _pool: Array[AudioStreamPlayer] = []
var _pool3: Array[AudioStreamPlayer3D] = []
var _mus: Array[AudioStreamPlayer] = []
var _cur := 0
var _fades := [null, null]                 ## the running fade of each of the two players
var heard: Array[String] = []              ## the last pieces, "theme path", for the tests
var _amb: AudioStreamPlayer
var _amb_name := ""
var _voice: AudioStreamPlayer
var _loops := {}
var _low: AudioEffectLowPassFilter
var _room: AudioEffectReverb
var missing := {}
var played := {}                           ## counts, for the autotest


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in ["Music", "SFX", "Voice"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	_low = AudioEffectLowPassFilter.new()
	_low.resonance = 0.3
	_room = AudioEffectReverb.new()
	_room.room_size = 0.85
	_room.damping = 0.6
	for e: AudioEffect in [_low, _room]:
		AudioServer.add_bus_effect(AudioServer.get_bus_index("Music"), e)
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	for i in 18:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 7.0
		p.max_distance = 60.0
		p.attenuation_filter_cutoff_hz = 8000
		add_child(p)
		_pool3.append(p)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		p.volume_db = -60.0
		add_child(p)
		_mus.append(p)
		p.finished.connect(_music_end.bind(i))
	_amb = AudioStreamPlayer.new()
	_amb.bus = "SFX"
	add_child(_amb)
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Voice"
	add_child(_voice)
	for f in ResourceLoader.list_directory(DIR + "sfx"):
		if f.get_extension() in EXT:
			streams.get_or_add(_base(f), []).append(load(DIR + "sfx/" + f))
	for f in ResourceLoader.list_directory(DIR + "music"):
		if f.get_extension() in EXT:
			music.get_or_add(_base(f), []).append(DIR + "music/" + f)
	Game.settings_changed.connect(_volumes)
	_volumes()


static func _base(f: String) -> String:
	var b := f.get_basename()
	var cut := b.rfind("_")
	return b.left(cut) if cut > 0 and b.substr(cut + 1).is_valid_int() else b


func _volumes() -> void:
	for k in [["Master", "master"], ["Music", "music"], ["SFX", "sfx"], ["Voice", "voice"]]:
		var v: float = Game.settings[k[1]]
		var i := AudioServer.get_bus_index(k[0])
		AudioServer.set_bus_mute(i, v < 0.01)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.01)))


func pick(n: String) -> AudioStream:
	played[n] = int(played.get(n, 0)) + 1
	if not streams.has(n):
		if not missing.has(n):
			missing[n] = true
			push_warning("no sound: " + n)
		return null
	var l: Array = streams[n]
	return l[randi() % l.size()]


func play(n: String, db := 0.0, pitch := 1.0) -> void:
	var st := pick(n)
	if st == null:
		return
	for p in _pool:
		if not p.playing:
			p.stream = st
			p.volume_db = db
			p.pitch_scale = pitch
			p.play()
			return


func play_at(n: String, at: Vector3, db := 0.0, pitch := 1.0) -> void:
	var st := pick(n)
	if st == null:
		return
	for p in _pool3:
		if not p.playing:
			p.stream = st
			p.global_position = at + Vector3.UP
			p.volume_db = db
			p.pitch_scale = pitch * randf_range(0.95, 1.05)
			p.play()
			return


func step(at: Vector3, world: Node, speed: float) -> void:
	var ground: String = world.get("ground") if "ground" in world else "stone"
	play_at("step_" + ground, at, -12.0 + minf(speed, 6.0), randf_range(0.92, 1.08))


## A looping sound that belongs to a node (the cauldron, a hearth); it goes away with the node.
func loop_on(node: Node3D, n: String, db := 0.0, reach := 14.0) -> void:
	var st := pick(n)
	if st == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = looped(st)
	p.bus = "SFX"
	p.volume_db = db
	p.unit_size = 3.0
	p.max_distance = reach
	p.autoplay = true
	node.add_child(p)


static func looped(st: AudioStream) -> AudioStream:
	st = st.duplicate()
	if st is AudioStreamMP3 or st is AudioStreamOggVorbis:
		st.loop = true
	elif st is AudioStreamWAV:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = int(st.get_length() * st.mix_rate)
	return st


func ambience(n: String, db := -8.0) -> void:
	if n == _amb_name:
		return
	_amb_name = n
	_amb.stop()
	if n == "":
		return
	var st := pick(n)
	if st:
		_amb.stream = looped(st)
		_amb.volume_db = db
		_amb.play()


## Felix's recording of a line, its length in seconds or 0.
func voice(id: String) -> float:
	var p := DIR + "voice/%s/%s.mp3" % [Game.lang(), id]
	if not ResourceLoader.exists(p):
		return 0.0
	_voice.stream = load(p)
	_voice.play()
	return _voice.stream.get_length()


## Nobody speaks any more: a scene was skipped.
func hush() -> void:
	_voice.stop()


# ------------------------------------------------------------------ music
func set_theme(t: String) -> void:
	if t == theme:
		return
	if _mus[_cur].playing:
		_left[theme] = [track, _mus[_cur].get_playback_position(), Time.get_ticks_msec()]
	theme = t
	_next_track(1.6 if t in ["fight", "boss", "last"] else 3.0)


func _next_track(fade: float) -> void:
	var mood: Array = MOODS.get(theme, []) if not music.has(theme) else []
	var list: Array = music.get(theme, music.get(mood[0] if mood else "castle", []))
	_colour(mood)
	var old := _mus[_cur]
	_fade(_cur, -60.0, fade)
	get_tree().create_timer(fade, true, false, true).timeout.connect(func():
		if old != _mus[_cur]:
			old.stop())
	_cur = 1 - _cur
	var p := _mus[_cur]
	p.stop()
	if list.is_empty():
		return
	var from := 0.0
	var old_track := track
	track = list[randi() % list.size()]
	if _left.has(theme) and Time.get_ticks_msec() - int(_left[theme][2]) < RESUME_MS:
		track = _left[theme][0]                      # back from a short fight: the piece goes on where it was
		from = _left[theme][1]
	elif list.size() > 1:
		while track == old_track:                    # never the same one twice in a row
			track = list[randi() % list.size()]
	_left.erase(theme)
	p.stream = load(track)
	p.volume_db = -40.0
	p.pitch_scale = float(mood[1]) if mood else 1.0
	p.play(from)
	_fade(_cur, -4.0, fade * 0.6)
	heard.append(theme + " " + track.get_file())
	if heard.size() > 40:
		heard.pop_front()


## One fade at a time: an old one that still runs would silence a player that is needed again.
func _fade(i: int, db: float, sec: float) -> void:
	if _fades[i]:
		_fades[i].kill()
	_fades[i] = create_tween()
	_fades[i].tween_property(_mus[i], "volume_db", db, sec)


## For the tests: the piece is nearly over.
func near_end() -> void:
	_mus[_cur].seek(_mus[_cur].stream.get_length() - 0.4)


## The room the music sounds in. In a browser the pieces are only slower: there the bus has no effects.
func _colour(mood: Array) -> void:
	var b := AudioServer.get_bus_index("Music")
	AudioServer.set_bus_effect_enabled(b, 0, mood and float(mood[2]) > 0.0)
	AudioServer.set_bus_effect_enabled(b, 1, mood and float(mood[3]) > 0.0)
	if mood:
		_low.cutoff_hz = maxf(float(mood[2]), 200.0)
		_room.wet = float(mood[3]) * 0.5
		_room.dry = 1.0 - float(mood[3]) * 0.35


func _music_end(i: int) -> void:
	if i == _cur:
		_left.erase(theme)
		_next_track(1.0)
