extends Node
## Autoload "Net": the wire of playing together, over the shared relay. Finds a game where Selena is alone, forms a pair, keeps it, and gives
## it back after a broken line. Knows nothing about the world: see coop.gd. The messages are described in docs/protocol.md.
##
## One lobby (rooms "moonrifle-lob<pv>-<shard>") and one room per pair ("moonrifle-<CODE>"). The host is always Selena, the guest Leo.
## Everything that comes in is checked here for its shape and in coop.gd for its sense.

signal offered(o: Dictionary)              ## guest: a game to join, {id, pid, name}; {} when it has gone
signal looked                              ## guest: nobody plays alone right now, or no connection
signal failed(why: String)                 ## guest: joining came to nothing: taken | none | busy | version | offline
signal welcomed(info: Dictionary)          ## guest: the pair is there, info has the world of the host
signal paired(info: Dictionary)            ## host: the guest is there
signal lost                                ## the line broke; both play on, there are 60 seconds to come back
signal back
signal ended(why: String)                  ## bye | timeout
signal event(k: String, d: Dictionary, ms: int)      ## reliable, in order, exactly once
signal state(d: Dictionary)                ## the hero of the partner, 15 times a second
signal rows(d: Dictionary)                 ## his beasts
signal status                              ## a room opened or closed, for the menus

const SERVER := "wss://maxims.top/village-ws"
const PROTOCOL := 2
## What the two sides compare, NOT the version of the game. 1.4 lets in only who says "1.4", so every later version says it too:
## all versions from 1.4 on play together. Never change it, and never PROTOCOL; new messages must be such that an older side can ignore them.
const SPEAKS := "1.4"
const LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"      # nothing that is easily confused
const FILE := "user://net.json"
const MAX_OUT := 2000

enum { OFF, WAIT, JOIN, PAIR, LOST }

var st := OFF
var hosting := false                       ## a game of Selena runs and could take a guest
var guest := false                         ## this side is Leo
var private := false                       ## a game by code, never offered to strangers
var code := ""
var partner := {}                          ## {id, pid, name}
var available := Callable()                ## host: may somebody come right now?
var world_info := Callable()               ## host: what a guest needs to know
var me := {"pid": "", "banned": [], "last": ""}
var enabled := true
var loading := false                       ## of the partner: he is quiet for longer
var rtt := 0.0
var bytes_out := 0
var bytes_in := 0
var msgs_out := 0
var session := ""                          ## the same on both sides while the pair lives
var weak := false                          ## the partner has been quiet for some seconds

var _cfg := {}
var _server := SERVER
var _prefix := "moonrifle-"
var _lobby: Link
var _shard := 0
var _lobby_at := 0.0                       ## when to try the lobby again
var _lobby_wait := 4.0
var _room: Link
var _look_until := 0.0
var _looking := false
var _offers := []
var _current := {}                         ## the offer on the screen
var _want_at := 0.0
var _deadline := 0.0
var _hello_at := 0.0
var _heard := 0.0
var _lost_at := 0.0
var _retry_at := 0.0
var _hb_at := 0.0
var _closing := 0.0
var _greet := {}                           ## host: a hello that waits until the world is ready
var _out := []                             ## [q, text, sent at]
var _sent_q := 0
var _got_q := 0
var _their_ms := 0
var _their_at := 0.0
var _lates := []
var _offset := INF                         ## smallest seen (our clock - their clock), ms
var _offsets := []
var _delay := 100.0
var _play := 0.0


## One socket in one room.
class Link extends RefCounted:
	var ws := WebSocketPeer.new()
	var room := ""
	var id := 0
	var peers := {}
	var born := 0.0
	var met := INF                             ## when the relay has said welcome: the others can answer only after that
	var dead := false
	func _init(url: String, r: String, now: float) -> void:
		room = r
		born = now
		ws.inbound_buffer_size = 1 << 20
		ws.outbound_buffer_size = 1 << 18
		ws.max_queued_packets = 8192
		dead = ws.connect_to_url(url) != OK
	func close() -> void:
		dead = true
		if ws.get_ready_state() in [WebSocketPeer.STATE_OPEN, WebSocketPeer.STATE_CONNECTING]:
			ws.close()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cfg = coop_data().net
	enabled = Game.flags.has("coop") or not (Game.flags.has("autotest") or Game.flags.has("tour") or Game.flags.has("duel"))
	if Game.flags.has("offline"):
		enabled = false
	_server = str(Game.flags.get("server", _query("server") if _local(_query("server")) else SERVER))
	var test := str(Game.flags.get("net-test", _query("net-test"))).validate_filename().left(8)
	if test != "":
		_prefix = "moonrifle-t%s-" % test
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(_file())) if FileAccess.file_exists(_file()) else null
	if d is Dictionary and d.get("pid") is String and d.get("banned") is Array and d.get("last") is String:
		me = d
	if str(me.pid).length() != 12:
		me.pid = _word(12)
		_remember()


static var _coop := {}
static func coop_data() -> Dictionary:
	if _coop.is_empty():
		_coop = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/coop.json"))
	return _coop


## Two copies of the game on one computer (tests) need two identities.
func _file() -> String:
	return FILE if not Game.flags.has("me") else "user://net_%s.json" % str(Game.flags.me).validate_filename()


func _remember() -> void:
	var f := FileAccess.open(_file(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(me))


static func _local(url: String) -> bool:
	return url.begins_with("ws://127.0.0.1:") or url.begins_with("ws://localhost:")


static func _query(k: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var v: Variant = JavaScriptBridge.eval("new URLSearchParams(location.search).get('%s')||''" % k, true)
	return v if v is String else ""


## The code of a game from the link or the command line, or "".
func invited() -> String:
	return clean_code(str(Game.flags.get("join", _query("join"))))


static func clean_code(c: String) -> String:
	var out := ""
	for x in c.to_upper():
		if x in LETTERS:
			out += x
	return out.left(8) if out.length() >= 4 else ""


static func clean_name(n: String) -> String:
	var out := ""
	for x in n.strip_edges():
		if x in " -_." or (x.to_upper() != x.to_lower()) or x.is_valid_int():
			out += x
	return out.left(16).strip_edges()


func _word(n: int) -> String:
	var r := Crypto.new().generate_random_bytes(n)
	var w := ""
	for b in r:
		w += LETTERS[b % LETTERS.length()]
	return w


static func now() -> float:
	return Time.get_ticks_msec() / 1000.0


func version() -> String:
	return SPEAKS


func _open(room: String) -> Link:
	return Link.new("%s/?room=%s&os=%s&v=moonrifle-%s" % [_server, room.uri_encode(), OS.get_name().to_lower().uri_encode(), version()], room, now())


func paired_up() -> bool:
	return st == PAIR or st == LOST


func connected() -> bool:
	return st == PAIR


# ------------------------------------------------------------------ guest: looking for a game
func look() -> void:
	if not enabled or _looking or st != OFF or hosting:
		if not _looking:
			looked.emit.call_deferred()
		return
	_looking = true
	_offers.clear()
	_current = {}
	_shard = 0
	_want_at = 0.0
	_look_until = now() + float(_cfg.look)
	_lobby_open()


func stop_looking() -> void:
	_looking = false
	_current = {}
	if not hosting:
		_lobby_close()


## "Yes" to the offer on the screen.
func accept() -> void:
	if _current.is_empty() or _lobby == null:
		failed.emit("taken")
		return
	_want_at = now()
	_say(_lobby, {"t": "want", "to": _current.id, "pid": me.pid})


func _next_offer() -> void:
	_current = {}
	_offers.sort_custom(func(a, b): return a.score > b.score)
	if _offers.is_empty():
		return
	_current = _offers.pop_front()
	offered.emit(_current)


func _look_on() -> void:
	if not _looking:
		return
	if _want_at > 0.0:
		if now() - _want_at > 4.0:
			_not_this_one()
		return
	if not _current.is_empty():
		return
	# somebody stands in this room: on a slow line the answer may need more than a second, and the next look is far away
	var waits := _lobby != null and not _lobby.dead and _lobby.id > 0 and not _lobby.peers.is_empty() and _offers.is_empty() and now() - _lobby.met < float(_cfg.answer)
	if waits:
		return
	var over := now() > _look_until
	if _lobby == null or _lobby.dead or (_lobby.id > 0 and now() - _lobby.met > 0.7 and _offers.is_empty()):
		var none := _lobby == null or _lobby.peers.is_empty()
		if _shard + 1 < int(_cfg.lobby_shards) and not over and not (_shard > 0 and none) and _lobby and _lobby.id > 0:
			_shard += 1                           # nobody free here: perhaps in the next room
			_lobby_open()
			return
		if over or (_lobby and _lobby.id > 0) or _lobby == null or _lobby.dead:
			stop_looking()
			looked.emit()
			return
	if not _offers.is_empty() and (over or now() - _lobby.met > 0.4 or _offers[-1].score >= 1000.0):
		_next_offer()
	elif over:
		stop_looking()
		looked.emit()


## Somebody was faster: the next one is taken without another question, else the player hears about it.
func _not_this_one() -> void:
	_want_at = 0.0
	_current = {}
	_offers.sort_custom(func(a, b): return a.score > b.score)
	if not _offers.is_empty() and _lobby:
		_current = _offers.pop_front()
		accept()
		return
	stop_looking()
	failed.emit("taken")


func join(c: String) -> void:
	stop_looking()
	guest = true
	hosting = false
	code = c
	st = JOIN
	session = ""
	private = c.length() <= 4
	_deadline = now() + 12.0
	_hello_at = 0.0
	_room = _open(_prefix + c)
	status.emit()


# ------------------------------------------------------------------ host
## A game of Selena begins (or ends).
func host(on: bool) -> void:
	hosting = on and enabled
	if on:
		_looking = false
		guest = false
	else:
		_lobby_close()
	if not on and st == WAIT:
		_room_close()


## Opens a room for a friend, returns its code.
func invite() -> String:
	if st == WAIT and private:
		return code
	if st != OFF or not enabled:
		return ""
	private = true
	_wait_in(_word(4))
	_deadline = INF
	return code


func cancel_invite() -> void:
	if st == WAIT:
		_room_close()


func _wait_in(c: String) -> void:
	code = c
	guest = false
	st = WAIT
	_greet = {}
	_room = _open(_prefix + c)
	status.emit()


func link() -> String:
	return "https://maxims.top/moonrifle/?join=" + code


## Goodbye from the pause menu. A guest whom the host has sent away is not offered this game again.
func bye(ban := false) -> void:
	if ban and partner.has("pid") and partner.pid not in me.banned:
		me.banned.append(partner.pid)
		while me.banned.size() > 200:
			me.banned.pop_front()
		_remember()
	if st == PAIR:
		send("bye", {"ban": ban})
		_drain(0.6)
	_end("")


## Lets the last words out before the socket closes.
func _drain(seconds: float) -> void:
	var r := _room
	_room = null
	if r == null:
		return
	r.ws.poll()
	get_tree().create_timer(seconds, true, false, true).timeout.connect(func(): r.close())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and st == PAIR:
		send("bye", {"ban": false})
		_room.ws.poll()
		_room.ws.close()


# ------------------------------------------------------------------ lobby
func _lobby_room() -> String:
	return "%slob%d-%d" % [_prefix, PROTOCOL, _shard]


func _lobby_open() -> void:
	_lobby_close()
	_lobby = _open(_lobby_room())


func _lobby_close() -> void:
	if _lobby:
		_lobby.close()
		_lobby.ws.poll()
		_lobby = null


## Alone and willing: be found. In a broken pair: be found by the partner only, his game may have been restarted.
func _want_lobby() -> bool:
	if not hosting or guest:
		return false
	return (st == OFF and Game.settings.helpers) or st == LOST


func _lobby_step() -> void:
	if _looking:
		pass
	elif _want_lobby():
		if _lobby == null and now() > _lobby_at:
			_lobby_open()
	elif _lobby:
		_lobby_close()
	if _lobby == null:
		return
	for m in _poll(_lobby):
		_lobby_got(m)
		if _lobby == null:
			return
	if _lobby.dead and not _looking:
		if _lobby.ws.get_close_code() == 1013:
			_shard = (_shard + 1) % int(_cfg.lobby_shards)
			_lobby_at = now() + 0.3
		else:
			_lobby_at = now() + _lobby_wait
			_lobby_wait = minf(60.0, _lobby_wait * 1.7)
		_lobby = null


func _lobby_got(m: Dictionary) -> void:
	var from := _int(m, "from")
	match m.t:
		"welcome":
			_lobby_wait = 4.0
			if _looking:
				_say(_lobby, {"t": "who", "pv": PROTOCOL, "v": version(), "pid": me.pid})
			elif _lobby.peers.size() >= int(_cfg.lobby_full) and _shard + 1 < int(_cfg.lobby_shards):
				_shard += 1                       # leave some places for those who look for a game
				_lobby_open()
		"who":
			if not _looking and m.get("v") == version() and _int(m, "pv") == PROTOCOL and _open_for(m.get("pid")):
				_say(_lobby, {"t": "open", "to": from, "pid": me.pid, "nm": Game.settings.name, "v": version()})
		"open":
			if _looking and _int(m, "to") == _lobby.id and m.get("v") == version() and _pid(m.get("pid")) and m.pid != me.pid and _offers.size() < 16:
				_offers.append({"id": from, "pid": m.pid, "name": clean_name(str(m.get("nm", ""))), "score": 1000.0 if m.pid == me.last else randf()})
		"want":
			if _looking or _int(m, "to") != _lobby.id:
				return
			if not _open_for(m.get("pid")):
				_say(_lobby, {"t": "taken", "to": from})
				return
			if st == LOST:                        # he is back with a fresh start: the same room
				_say(_lobby, {"t": "come", "to": from, "code": code})
				return
			private = false
			_wait_in(_word(8))
			_greet = {"pid": m.pid}
			_deadline = now() + 15.0
			_say(_lobby, {"t": "come", "to": from, "code": code})
			_lobby.ws.poll()
			var l := _lobby
			_lobby = null
			get_tree().create_timer(0.8, true, false, true).timeout.connect(func(): l.close())      # the function keeps the link alive so long, `l.close` would not
		"come":
			if _looking and _want_at > 0.0 and from == int(_current.get("id", 0)) and _int(m, "to") == _lobby.id:
				var c := clean_code(str(m.get("code", "")))
				if c != "":
					join(c)
		"taken":
			if _looking and _want_at > 0.0 and from == int(_current.get("id", 0)) and _int(m, "to") == _lobby.id:
				_not_this_one()
		"leave":
			var gone := _int(m, "id")
			_offers = _offers.filter(func(o): return o.id != gone)
			if _looking and int(_current.get("id", 0)) == gone:
				if _want_at > 0.0:
					return                          # he has gone to the room already, `come` may still be under way
				_current = {}
				offered.emit({})
				if _offers.is_empty():
					stop_looking()
				else:
					_next_offer()


func _open_for(pid: Variant) -> bool:
	if not _pid(pid) or pid == me.pid:
		return false
	if st == LOST:
		return pid == partner.get("pid", "")
	return st == OFF and hosting and pid not in me.banned and available.is_valid() and available.call()


static func _pid(p: Variant) -> bool:
	return p is String and p.length() == 12


# ------------------------------------------------------------------ the room of the pair
func _room_step() -> void:
	if st == OFF:
		return
	var t := now()
	if _room:
		for m in _poll(_room):
			_room_got(m)
			if _room == null or st == OFF:
				return
		if _room and _room.dead:
			_room = null
	match st:
		WAIT:
			if _greet.has("hello") and (not available.is_valid() or available.call()):
				_let_in(_greet.hello)
			elif t > _deadline:
				_room_close()
				_lobby_at = t + 1.0
			elif _room == null and t > _retry_at:
				_retry_at = t + 3.0
				_room = _open(_prefix + code)
		JOIN:
			if t > _deadline:
				_fail("none")
			elif _room == null:
				_fail("offline")
			elif _room.id > 0:
				if _room.peers.is_empty() and t - _room.born > 5.0:
					_fail("none")
				elif t > _hello_at:
					_hello()
		PAIR:
			if t - _heard > (float(_cfg.lost_loading) if loading else float(_cfg.lost_after)) or _room == null:
				_lose()
				return
			weak = t - _heard > float(_cfg.quiet) and not loading
			if t > _hb_at:
				_hb_at = t + 1.0
				_say(_room, {"t": "hb", "a": _got_q, "ms": Time.get_ticks_msec(), "e": _their_ms, "w": int((t - _their_at) * 1000.0)})
			_resend(false)
		LOST:
			if t - _lost_at > float(_cfg.grace):
				_end("timeout")
				return
			if _room == null and t > _retry_at:
				_retry_at = t + float(_cfg.retry)
				_room = _open(_prefix + code)
			elif _room and _room.id == 0 and t - _room.born > 6.0:
				_room.close()
				_room = null
			elif guest and _room and _room.id > 0 and t > _hello_at:
				_hello()


func _hello() -> void:
	_hello_at = now() + 2.0
	_say(_room, {"t": "hello", "pv": PROTOCOL, "v": version(), "name": Game.settings.name, "pid": me.pid, "hero": "leo", "key": session})


func _room_got(m: Dictionary) -> void:
	var from := _int(m, "from")
	match m.t:
		"welcome":
			if st == WAIT and private and not _room.peers.is_empty() and not _greet.has("hello"):
				_room.close()                     # somebody else's code
				_room = null
				_wait_in(_word(4))
			return
		"join":
			return
		"leave":
			if _int(m, "id") == int(partner.get("id", 0)) and st == PAIR:
				_lose()
			return
		"hello":
			if not guest:
				_hello_from(from, m)
			return
		"yes", "busy", "no":
			if guest and _int(m, "to") == _room.id:
				_answer(from, m)
			return
	if st == LOST and from == int(partner.id) and m.t in ["hb", "s", "w", "e"]:
		_found()                              # he was only silent (a sleeping phone, a dead spot): the line is whole
	if st != PAIR or from != int(partner.id):
		return
	_heard = now()
	_ack(_int(m, "a"))
	match m.t:
		"hb":
			_clock(_int(m, "ms"))
			var e := _int(m, "e")
			if e > 0:
				var r := Time.get_ticks_msec() - e - _int(m, "w")
				if r >= 0 and r < 20000:
					rtt = r if rtt == 0.0 else lerpf(rtt, r, 0.2)
		"s":
			_clock(_int(m, "ms"))
			state.emit(m)
		"w":
			_clock(_int(m, "ms"))
			rows.emit(m)
		"e":
			if _int(m, "q") != _got_q + 1 or not m.get("k") is String or not m.get("d") is Dictionary:
				return                            # seen already, or one before it is still under way
			_got_q += 1
			if m.k == "bye":
				_end("bye")
				return
			event.emit(m.k, m.d, _int(m, "ms"))


# host
func _hello_from(from: int, m: Dictionary) -> void:
	var pid: Variant = m.get("pid")
	if not _pid(pid):
		return
	if _int(m, "pv") != PROTOCOL or m.get("v") != version():
		_say(_room, {"t": "no", "to": from, "why": "version", "v": version()})
		return
	if paired_up():
		if m.get("key") == session and pid == partner.pid:
			partner.id = from
			_say(_room, {"t": "yes", "to": from, "key": session, "again": true})
			_found()
		elif pid == partner.pid and st == LOST:
			_let_in({"from": from, "pid": pid, "name": m.get("name", "")})
		else:
			_say(_room, {"t": "busy", "to": from})
		return
	if st != WAIT or pid == me.pid or (not private and pid != _greet.get("pid", "")) or (_greet.has("hello") and _greet.hello.pid != pid):
		_say(_room, {"t": "busy", "to": from})
		return
	_greet["hello"] = {"from": from, "pid": pid, "name": m.get("name", "")}


func _let_in(h: Dictionary) -> void:
	if not _room.peers.has(int(h.from)):
		_greet.erase("hello")
		return
	_fresh_session(_word(10))
	partner = {"id": int(h.from), "pid": h.pid, "name": clean_name(str(h.name))}
	me.last = h.pid
	_remember()
	var info: Dictionary = world_info.call() if world_info.is_valid() else {}
	_say(_room, {"t": "yes", "to": partner.id, "key": session, "name": Game.settings.name, "pid": me.pid, "hero": "selena", "world": info})
	st = PAIR
	_heard = now()
	_greet = {}
	paired.emit(partner)
	status.emit()


# guest
func _answer(from: int, m: Dictionary) -> void:
	if m.t == "busy":
		if st == JOIN:
			_fail("busy")
		return
	if m.t == "no":
		if st == JOIN:
			_fail("version")
		return
	if not m.get("key") is String or m.key.length() != 10:
		return
	if st == LOST and m.key == session:
		partner.id = from
		_found()
	elif st == JOIN and _pid(m.get("pid")) and m.get("world") is Dictionary:
		_fresh_session(m.key)
		partner = {"id": from, "pid": m.pid, "name": clean_name(str(m.get("name", "")))}
		me.last = m.pid
		_remember()
		st = PAIR
		_heard = now()
		welcomed.emit(m.world)
		status.emit()


func _fresh_session(key: String) -> void:
	session = key
	_out.clear()
	_sent_q = 0
	_got_q = 0
	_fresh_clock()


func _fresh_clock() -> void:
	_offset = INF
	_offsets.clear()
	_lates.clear()
	_their_ms = 0
	rtt = 0.0
	loading = false
	weak = false


func _fail(why: String) -> void:
	_room_close()
	guest = false
	failed.emit(why)


func _lose() -> void:
	st = LOST
	_lost_at = now()
	_retry_at = now() + 0.3
	_hello_at = 0.0
	_lobby_at = now() + 0.5
	lost.emit()
	status.emit()


func _found() -> void:
	var was := st
	st = PAIR
	_heard = now()
	_fresh_clock()
	_resend(true)
	if was == LOST:
		back.emit()
		status.emit()


func _room_close() -> void:
	if _room:
		_room.close()
		_room.ws.poll()
		_room = null
	st = OFF
	private = false
	code = ""
	_greet = {}
	status.emit()


func _end(why: String) -> void:
	_drain(0.3)
	_room_close()
	partner = {}
	session = ""
	guest = false
	_out.clear()
	_lobby_at = now() + float(_cfg.again_after)      # the game is offered again a minute later
	ended.emit(why)


# ------------------------------------------------------------------ messages
func _say(l: Link, m: Dictionary) -> void:
	if l and l.ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_put(l, JSON.stringify(m))


func _put(l: Link, text: String) -> void:
	bytes_out += text.to_utf8_buffer().size()
	msgs_out += 1
	l.ws.send_text(text)


## A reliable event. It is kept until the partner has confirmed it, also over a broken line.
func send(k: String, d := {}) -> void:
	if not paired_up() or _out.size() >= MAX_OUT:
		return
	_sent_q += 1
	var o := [_sent_q, k, d, Time.get_ticks_msec(), now()]
	_out.append(o)
	if st == PAIR:
		_say_event(o)


func _say_event(o: Array) -> void:
	o[4] = now()
	_say(_room, {"t": "e", "q": o[0], "a": _got_q, "ms": o[3], "k": o[1], "d": o[2]})


func _resend(all: bool) -> void:
	var wait := 0.6 + rtt * 0.0025
	if _out.is_empty() or (not all and now() - float(_out[0][4]) < wait):
		return
	for i in mini(_out.size(), 60):
		_say_event(_out[i])


func _ack(a: int) -> void:
	while not _out.is_empty() and int(_out[0][0]) <= a:
		_out.pop_front()


func send_state(d: Dictionary) -> void:
	if st == PAIR:
		d.merge({"t": "s", "a": _got_q, "ms": Time.get_ticks_msec()})
		_say(_room, d)
		_hb_at = maxf(_hb_at, now() + 0.4)


func send_rows(d: Dictionary) -> void:
	if st == PAIR:
		d.merge({"t": "w", "a": _got_q, "ms": Time.get_ticks_msec()})
		_say(_room, d)


func _poll(l: Link) -> Array:
	var list := []
	l.ws.poll()
	while l.ws.get_available_packet_count() > 0:
		var p := l.ws.get_packet()
		bytes_in += p.size()
		if p.size() > 40000:
			continue
		var m: Variant = JSON.parse_string(p.get_string_from_utf8())
		if not m is Dictionary or not m.get("t") is String:
			continue
		match m.t:
			"welcome":
				l.id = _int(m, "id")
				l.met = now()
				if m.get("peers") is Array:
					for x in m.peers:
						if x is float:
							l.peers[int(x)] = true
			"join":
				l.peers[_int(m, "id")] = true
			"leave":
				l.peers.erase(_int(m, "id"))
		list.append(m)
	if l.ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		l.dead = true
	return list


## A whole number out of a message, whatever stands there.
static func _int(m: Dictionary, k: String) -> int:
	var v: Variant = m.get(k)
	return int(clampf(v, -4.0e15, 4.0e15)) if (v is float or v is int) and is_finite(v) else 0


static func num(m: Dictionary, k: String, lo: float, hi: float, other := 0.0) -> float:
	var v: Variant = m.get(k)
	return clampf(v, lo, hi) if (v is float or v is int) and is_finite(v) else other


## Three whole centimetres -> metres, or null.
static func vec(v: Variant) -> Variant:
	if not v is Array or v.size() != 3:
		return null
	for x in v:
		if not (x is float or x is int) or absf(x) > 100000.0:
			return null
	return Vector3(v[0], v[1], v[2]) * 0.01


static func cm(v: Vector3) -> Array:
	return [roundi(v.x * 100.0), roundi(v.y * 100.0), roundi(v.z * 100.0)]


# ------------------------------------------------------------------ the clock of the partner
## Their time stamps on our clock: the fastest message shows the offset, the slow ones how long the picture has to wait.
func _clock(ms: int) -> void:
	if ms <= 0:
		return
	var t := float(Time.get_ticks_msec())
	if ms > _their_ms:
		_their_ms = ms
		_their_at = now()
	var o := t - ms
	_offsets.append(o)
	if _offsets.size() > 300:
		_offsets.pop_front()
	_offset = _offsets.min() if _offsets.size() % 20 == 0 or _offset == INF else minf(_offset, o)
	_lates.append(o - _offset)
	if _lates.size() > 60:
		_lates.pop_front()


## What of the partner is shown now, in his milliseconds.
func play_ms() -> float:
	return _play


func _clock_step(dt: float) -> void:
	if _offset == INF:
		_play = 0.0
		return
	var l := _lates.duplicate()
	l.sort()
	var want := clampf(float(l[int((l.size() - 1) * 0.94)]) + 85.0, float(_cfg.delay[0]) * 1000.0, float(_cfg.delay[1]) * 1000.0)
	_delay = move_toward(_delay, want, dt * (160.0 if want > _delay else 25.0))
	var goal := Time.get_ticks_msec() - _offset - _delay
	_play = goal if absf(goal - _play) > 400.0 else maxf(_play, lerpf(_play + dt * 1000.0, goal, 0.1))


func delay_ms() -> float:
	return _delay


func _process(dt: float) -> void:
	if not enabled:
		return
	_lobby_step()
	_look_on()
	_room_step()
	_clock_step(dt / maxf(Engine.time_scale, 0.01))
