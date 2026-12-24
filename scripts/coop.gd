class_name Coop
extends Node
## Two heroes in one world: the rules on top of the wire (net.gd). A child of the world; quiet while she plays alone.
##
## Who decides what:
##  - every side moves its own hero, takes his bites and counts his bag; the other side shows him as a puppet (`mate`);
##  - the beasts of a level live on the side that was there first (`owner_here`); the other side shows them and asks for its blows;
##  - doors, lamps, plants, runes, tasks and pages are a set that only grows: both sides tell what is new, twice does no harm;
##  - what costs something is sold by Selena's side only, a kill carries the number of the life it ended, a flask has an id:
##    nothing is bought, counted or picked up twice.
## Nothing here is tied to one level: a new one works as soon as it is in Game.LEVELS and has its layout and population files.
## The files of an adventure (saves, presents) are in coop_files.gd.

const SETS := ["doors", "stations", "quests"]
const FLAG := {"ground": 1, "aim": 2, "back": 4, "sneak": 8, "armed": 16, "alive": 32, "down": 64, "menu": 128}
const BUFFS := ["potion_stone", "potion_speed", "potion_torch", "potion_moon"]
const GESTURES := ["cast", "joy", "drink", "throw", "wave", "raise", "sit_hurt"]
const MARKS := ["here", "help", "thanks", "stop"]

var world: Node3D
var flasks: Flasks
var files: CoopFiles
var mate: Hero                             ## the partner's body
var owner_here := true                     ## the beasts and Felix of this level live on this side
var their_level := ""
var they_own := false
var their_felix := ""
var down_t := 0.0                          ## seconds left for the fallen hero of this screen
var mate_down_t := 0.0
var mate_menu := false
var marks := []                            ## {kind, pos, t, mine}
var sent := {}                             ## statistics for the tests: kind of event -> count
var stats := {"bites": 0, "blows": 0, "kills": 0}

var _cfg := {}
var _later := []                           ## [ms, Callable]: shown when the picture of the partner gets there
var _seen := {}
var _watch_t := 0.0
var _state_t := 0.0
var _rows_t := 0.0
var _full_t := 0.0
var _last_state := ""
var _last_state_t := 0.0
var _last_rows := {}
var _their_focus := 0
var _orders := {}                          ## number -> {what, id, paid}: paid, not yet sold
var _order_n := 0
var _mark_t := 0.0
var _felix_track := NetTrack.new()
var _felix_said := false
var _mate_v := Vector3.ZERO
var _mate_was := Vector3.ZERO
var _giving_up := 0.0
var _look_t := 0.0
var _look_n := 0


func _init(w: Node3D) -> void:
	world = w
	name = "Coop"
	_cfg = Net.coop_data()
	flasks = Flasks.new(w, self)
	flasks.name = "Flasks"
	add_child(flasks)
	files = CoopFiles.new(w)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Net.available = _available
	Net.world_info = _world_info
	Net.paired.connect(_on_paired)
	Net.welcomed.connect(_on_welcomed)
	Net.lost.connect(_on_lost)
	Net.back.connect(_on_back)
	Net.ended.connect(_on_ended)
	Net.event.connect(_on_event)
	Net.state.connect(_on_state)
	Net.rows.connect(_on_rows)
	Net.offered.connect(func(o: Dictionary): world.menus.offer(o))
	Net.failed.connect(_on_failed)
	Net.looked.connect(func(): _look_t = float(_cfg.net.look_again))
	Game.saved.connect(files.on_saved)


## A partner is here and his line holds.
func together() -> bool:
	return Net.connected() and mate != null and is_instance_valid(mate) and not mate.away and not mate.track.empty()


func mate_name() -> String:
	var n: String = Net.partner.get("name", "")
	return n if n != "" else Tx.t("selena" if Net.guest else "leo")


func mate_speed() -> Vector3:
	return _mate_v


func say(k: String, d := {}) -> void:
	sent[k] = int(sent.get(k, 0)) + 1
	Net.send(k, d)


# ------------------------------------------------------------------ the title: is somebody alone?
func at_title() -> void:
	flasks.clear()
	_forget_mate()
	Net.host(false)
	_look_n = 0
	_look_t = 0.05


## "No": this evening he plays his own game, no more questions.
func own_game() -> void:
	_look_n = 999
	Net.stop_looking()


func look_now() -> void:
	_look_n = 0
	_look_t = 0.0


func _title_step(dt: float) -> void:
	if world.menus.stack.size() > 1 or Net.st != Net.OFF:
		return
	_look_t -= dt
	if _look_t <= 0.0 and _look_n < 16:
		_look_t = 99.0
		_look_n += 1
		Net.look()


func _on_failed(why: String) -> void:
	world.menus.close_question()
	world.menus.note(Tx.t("join_" + why))
	_look_t = float(_cfg.net.look_again)


# ------------------------------------------------------------------ begin and end
## Selena's side: may somebody come right now?
func _available() -> bool:
	return world.playing and not world.busy and world.hero != null and world.hero.alive and Game.hero_id == "selena" and bool(Game.s.intro) and mate == null \
		and (Net.private or not (world.menus.is_open() or get_tree().paused))


## The game of a hero begins on this screen.
func started() -> void:
	_forget_mate()
	flasks.clear()
	owner_here = true
	if Net.guest and Net.paired_up():
		_meet()
	else:
		Net.host(Game.hero_id == "selena")
	_remember_shared()


func _world_info() -> Dictionary:
	if Game.s.wid == "":
		Game.s.wid = "%08x%08x" % [randi(), randi()]
	var w := {}
	for k in ["doors", "stations", "quests", "upgrades", "lit", "pages", "kills", "zones_killed", "life", "dead", "ring1", "cleared", "letters", "wid", "visited", "said", "trips"]:
		w[k] = Game.s[k]
	w["time"] = roundf(float(Game.s.time) * 10.0) / 10.0
	w["cache"] = _pack_cache()
	w["l"] = Game.LEVELS.find(world.level_id)
	w["p"] = Net.cm(world.hero.global_position)
	w["fx"] = world.felix.post.name if world.felix else ""
	return w


func _on_paired(_p: Dictionary) -> void:
	if mate:                                    # he had closed the game and is back with a new one
		_forget_mate()
	_meet()
	Net.loading = true
	world.pair_begins()
	Game.save()


## This side is Leo: the world of the host replaces the own one. Nothing of the own save is touched.
func _on_welcomed(info: Dictionary) -> void:
	var s := _clean_world(info)
	files.open_adventure(s)
	var l := int(Net.num(info, "l", 0, Game.LEVELS.size() - 1))
	var p: Variant = Net.vec(info.get("p"))
	var post := str(info.get("fx", "")).left(40)
	await world.start_guest(Game.LEVELS[l], p if p != null else Vector3.ZERO, func():
		their_level = Game.LEVELS[l]
		they_own = true
		their_felix = post)


## The partner's body.
func _meet() -> void:
	Game.paired = true
	mate = Hero.make("selena" if Net.guest else "leo")
	mate.puppet = true
	mate.away = true
	mate.track = NetTrack.new()
	mate.track.turn = ["yaw", "cam", "pitch"]
	mate.name = "Mate"
	mate.visible = false
	world.add_child(mate)
	mate.collision_layer = 0
	world.listen(mate)
	mate.bitten.connect(_on_mate_bitten)
	_their_focus = 0
	_mate_v = Vector3.ZERO
	_last_state = ""
	_last_rows.clear()
	_later.clear()
	marks.clear()
	_remember_shared()


func _forget_mate() -> void:
	_flush_later()
	Game.paired = false
	Game.mate_level = -1
	if mate and is_instance_valid(mate):
		mate.remove_from_group("heroes")
		mate.queue_free()
	mate = null
	down_t = 0.0
	mate_down_t = 0.0
	mate_menu = false
	marks.clear()
	their_level = ""
	they_own = false


func _on_lost() -> void:
	if mate == null:
		return
	mate.away = true
	mate.visible = false
	mate.track.clear()
	_flush_later()
	_own_level()                                # both play on; what they do is told when the line is back
	world.ui.toast(Tx.t("line_lost", [mate_name()]), UiKit.BAD)
	Game.save()


func _on_back() -> void:
	if mate == null:
		return
	world.ui.toast(Tx.t("line_back", [mate_name()]), UiKit.GOLD)
	Sfx.play("pair", -4.0)
	_last_state = ""
	_last_rows.clear()
	mate.track.clear()
	if not world.busy:                          # in a door: the arrival tells it
		announce()


func _on_ended(why: String) -> void:
	if mate == null:
		return
	var was_guest := Game.hero_id == "leo" and Game.slot != ""
	var who := mate_name() if Net.partner.has("name") else Tx.t("selena" if was_guest else "leo")
	_refund()
	var fallen: bool = down_t > 0.0 and world.hero != null and world.hero.down
	_flush_later()
	_own_level()
	_forget_mate()
	flasks.alone()
	if not world.playing:
		return
	tougher(false)
	Game.save()
	if fallen:
		world.hero.down = false
		world.really_dead()
	if why != "":                               # else this side has said goodbye itself
		world.pair_ends(why, who, was_guest)


# ------------------------------------------------------------------ levels and who runs them
## Before a level is built: does it live on this side?
func decide(id: String) -> void:
	owner_here = not (Net.connected() and their_level == id and they_own)
	_last_rows.clear()
	_full_t = 0.0
	_felix_track.clear()


func felix_post(id: String) -> String:
	return their_felix if not owner_here and their_level == id else ""


func leaving() -> void:
	if Net.paired_up():
		say("enter", {"l": -1})
	if mate:
		_flush_later()
		mate.away = true
		mate.visible = false


func announce() -> void:
	if Net.paired_up():
		say("enter", {"l": Game.LEVELS.find(world.level_id), "own": owner_here, "fx": world.felix.post.name if world.felix else "", "df": Game.level()})
		_full_t = 0.0


func _got_enter(d: Dictionary) -> void:
	var l := int(Net.num(d, "l", -1, Game.LEVELS.size() - 1, -1))
	if d.has("df"):
		Game.mate_level = int(Net.num(d, "df", 0, 2, 1))
	their_level = Game.LEVELS[l] if l >= 0 else ""
	they_own = d.get("own") == true and l >= 0
	their_felix = str(d.get("fx", "")).left(40)
	Net.loading = l < 0                          # he is quiet while his level is built
	if world.level == null or world.busy:        # in a door: decide() and announce() come with the arrival
		return
	if their_level != world.level_id:
		if not owner_here:
			_own_level()
			announce()
	elif they_own and owner_here:
		if Net.guest:                            # both came at once: Selena's side keeps it
			_follow_level()
		else:
			they_own = false
			announce()
	elif owner_here:
		_full_t = 0.0
		_last_rows.clear()
	elif not they_own:
		_own_level()
		announce()


## After the arrival: what has changed while the level was loading.
func arrived() -> void:
	if not Game.paired:
		return
	if not owner_here and not (Net.connected() and their_level == world.level_id and they_own):
		_own_level()
		if world.pop.data.has("zones") and world.beasts.is_empty():
			world.spawn_beasts()
	announce()


## The beasts think on this side from now on, from where they stand.
func _own_level() -> void:
	if owner_here:
		return
	owner_here = true
	_last_rows.clear()
	for b: Beast in world.beasts:
		if is_instance_valid(b):
			var crust := b.armor
			b.set_remote(false)
			_harden(b, crust)


func _follow_level() -> void:
	owner_here = false
	for b: Beast in world.beasts:
		if is_instance_valid(b):
			b.set_remote(true)


# ------------------------------------------------------------------ tougher for two
func tougher(on: bool) -> void:
	Game.paired = on
	if world.pop == null or not world.pop.data.has("zones") or not owner_here:
		return
	for b: Beast in world.beasts:
		if is_instance_valid(b):
			_harden(b)
	if on and world.wild() and not Game.cleared(world.level_id):
		for e in extra(world.pop.data.zones):
			var z: Dictionary = e[0]
			var id := "%s_%d" % [z.name, e[1] + 1]
			if not Game.s.dead.has(id) and world.beasts.all(func(b): return b.id != id) and far_from_heroes(LevelBuilder.v3(z.members[e[1]].pos), float(_cfg.pair.extra_from_hero)):
				world.spawn(z, e[1])


## Health, manners and crust of one beast, as it is now: with a partner or without.
func _harden(b: Beast, crust: Variant = null) -> void:
	if b.remote or b.state == Beast.DEAD:
		return
	b.paired = Game.paired
	if b is Boss:                               # its phases take more precise hits, see Boss.need()
		return
	var most := float(_cfg.pair.health) if Game.paired and not b.peaceful() else 1.0
	if most != b.hp_max:
		b.hp = b.hp / b.hp_max * most
		b.hp_max = most
		b.armor = most > 1.0 and (crust if crust != null else armored(b))
	elif not Game.paired:
		b.armor = not b.peaceful() and (bool(crust) if crust != null else armored(b))


## The same life of the same beast always has or has no crust.
func armored(b: Beast) -> bool:
	var chance := maxf(float(b.zone.get("crust", 0.0)), float(_cfg.pair.armor.get(b.kind, 0.0)) if Game.paired else 0.0)
	return float(absi(hash("%s/%d" % [b.id, int(Game.s.life.get(b.id, 0))])) % 1000) < chance * 1000.0


## Every new beast comes through here.
func spawned(b: Beast) -> void:
	b.asked.connect(_on_asked)
	b.casted.connect(_on_casted)
	if owner_here:
		_harden(b)
	else:
		b.set_remote(true)


## The beasts that come on top for two: [zone with places for them, index]. Bosses stay alone.
func extra(zones: Array) -> Array:
	var out := []
	var sum := 0.0
	var given := 0
	for z in zones:
		if z.behaviour in ["heavy", "boss"]:
			continue
		sum += float(z.count) * (float(_cfg.pair.count) - 1.0)
		var n := roundi(sum) - given
		if n <= 0:
			continue
		given += n
		var q := with_places(z, int(z.count) + n)
		for i in n:
			out.append([q, int(z.count) + i])
	return out


static func with_places(z: Dictionary, n: int) -> Dictionary:
	var q: Dictionary = z.duplicate()
	q.members = z.members.duplicate()
	while q.members.size() < n:
		var i: int = q.members.size()
		q.members.append({"pos": z.wander[(i * 2 + 1) % z.wander.size()], "yaw": float((i * 137) % 360)})
	return q


func far_from_heroes(p: Vector3, far: float) -> bool:
	for h: Hero in get_tree().get_nodes_in_group("heroes"):
		if not h.away and h.global_position.distance_to(p) < far:
			return false
	return true


# ------------------------------------------------------------------ every frame
func _process(dt: float) -> void:
	if not world.playing:
		if Net.enabled and world.menus.at_title():
			_title_step(dt)
		return
	if not Game.paired:
		return
	_clock_later()
	_watch_t -= dt
	if _watch_t <= 0.0:
		_watch_t = 0.2
		_tell_shared()
	if world.busy or world.level == null or world.hero == null:
		return
	_mark_t = maxf(0.0, _mark_t - dt)
	for m in marks.duplicate():
		m.t -= dt
		if m.t <= 0.0:
			marks.erase(m)
	_fallen(dt)
	if not Net.connected():
		return
	_send_state(dt)
	if owner_here:
		_send_rows(dt)
		_focus()
	else:
		_follow_felix()
	if mate and not mate.away:
		var v := (mate.global_position - _mate_was) / maxf(dt, 0.001)
		_mate_was = mate.global_position
		_mate_v = _mate_v.lerp(v if v.length() < 12.0 else Vector3.ZERO, 1.0 - exp(-dt * 8.0))


func _clock_later() -> void:
	while not _later.is_empty() and (_later[0][0] <= Net.play_ms() or Net.play_ms() <= 0.0):
		var l: Array = _later.pop_front()
		(l[1] as Callable).call()


func _flush_later() -> void:
	var list := _later
	_later = []
	for l in list:
		(l[1] as Callable).call()


func _at(ms: int, f: Callable) -> void:
	if Net.play_ms() <= 0.0 or ms > Net.play_ms() + 3000.0:
		f.call()
	else:
		_later.append([ms, f])


# ------------------------------------------------------------------ the heroes
func _send_state(dt: float) -> void:
	_state_t -= dt
	_last_state_t += dt
	if _state_t > 0.0 or world._arrive != null:    # on the way in: his place beside her is not found yet
		return
	_state_t = maxf(_state_t + 1.0 / float(_cfg.net.hero_hz), -0.02)
	var h: Hero = world.hero
	var s := h.net_state()
	var f := 0
	for k in ["ground", "aim", "back", "sneak", "armed"]:
		if s[k]:
			f |= int(FLAG[k])
	if h.alive:
		f |= int(FLAG.alive)
	if h.down:
		f |= int(FLAG.down)
	if world.menus.is_open():
		f |= int(FLAG.menu)
	var b := 0
	for i in BUFFS.size():
		if h.buffed(BUFFS[i]):
			b |= 1 << i
	var look: Beast = h.focus() if h is HeroSelena else null
	var d := {"l": Game.LEVELS.find(world.level_id), "p": Net.cm(s.p), "r": [_deg(s.yaw), _deg(s.cam), _deg(s.pitch)],
		"v": roundi(s.vy * 10.0) if not s.ground else 0, "f": f, "h": ceili(h.health / h.max_health * 100.0),      # a share: jackets give more than 100
		 "g": roundi(h.energy() * 100.0), "b": b}
	if look:
		d["u"] = look.nid + 1
	if h.down:
		d["d"] = ceili(down_t)
	var text := JSON.stringify(d)
	if text == _last_state and _last_state_t < 0.5:
		return                                    # nothing has changed: twice a second is enough
	_last_state = text
	_last_state_t = 0.0
	Net.send_state(d)


static func _deg(a: float) -> int:
	return roundi(rad_to_deg(wrapf(a, -PI, PI)))


func _on_state(m: Dictionary) -> void:
	if mate == null:
		return
	var p: Variant = Net.vec(m.get("p"))
	var r: Variant = Net.vec(m.get("r"))           # three whole degrees
	if p == null or r == null:
		return
	r = r * 100.0
	var f := int(Net.num(m, "f", 0, 255))
	var b := int(Net.num(m, "b", 0, 15))
	var l := int(Net.num(m, "l", 0, Game.LEVELS.size() - 1))
	var buffs := {}
	for i in BUFFS.size():
		if b & (1 << i):
			buffs[BUFFS[i]] = 9.0
	var d := {"p": p, "yaw": deg_to_rad(r.x), "cam": deg_to_rad(r.y), "pitch": deg_to_rad(clampf(r.z, -90, 90)),
		"vy": Net.num(m, "v", -400, 400) * 0.1, "hp": Net.num(m, "h", 0, 100), "stamina": Net.num(m, "g", 0, 100), "buffs": buffs, "lv": Game.LEVELS[l]}
	for k in FLAG:
		d[k] = bool(f & int(FLAG[k]))
	mate_down_t = Net.num(m, "d", 0, 60)
	mate_menu = d.menu
	_their_focus = int(Net.num(m, "u", 0, 99999))
	var ms := Net._int(m, "ms")
	var t := mate.track
	if not t.empty() and ms - t.last_ms() > 260:
		t.add(ms - 70, t.last().duplicate())
	t.add(ms, d)
	var here: bool = d.lv == world.level_id and not world.busy and world.level != null
	if here == mate.away:
		if here:
			t.clear()
			t.add(ms, d)
			mate.global_position = p
			mate.model.rotation.y = d.yaw
			_mate_was = p
		mate.away = not here
		mate.visible = here


## What a puppet repeats. Death and life come with the state.
func acted(action: String, d: Dictionary) -> void:
	if not Net.connected():
		return
	var o := {"a": action}
	match action:
		"act":
			o["act"] = d.act
			o["y"] = _deg(atan2(d.dir.x, d.dir.z))
		"hit":
			o["s"] = roundi(d.stop * 100.0)
		"gesture":
			o["c"] = d.clip
		"enchant":
			o["o"] = d.item
		"shove":
			o["y"] = _deg(atan2(d.dir.x, d.dir.z))
		"fire":
			o["p"] = Net.cm(d.to)
			o["o"] = d.ammo
			o["w"] = int(d.weak) + 2 * int(d.world)
		"hurt":
			pass
		_:
			return
	say("do", o)


func _got_do(d: Dictionary, ms: int) -> void:
	if not d.get("a") is String:
		return
	var a: String = d.a
	var yaw := deg_to_rad(Net.num(d, "y", -360, 360))
	var dir := Vector3(sin(yaw), 0, cos(yaw))
	var x := {}
	match a:
		"act":
			var act: Variant = d.get("act")
			if not mate is HeroLeo or not act is String or (act != "" and act not in HeroLeo.ATTACKS + ["block", "block_hit", "parry", "stagger", "dodge"]):
				return
			x = {"act": act, "dir": dir}
		"hit":
			x = {"stop": Net.num(d, "s", 0, 30) * 0.01}
		"gesture":
			if d.get("c") not in GESTURES:
				return
			x = {"clip": d.c}
		"enchant":
			if d.get("o") not in Potions.IDS:
				return
			x = {"item": d.o}
		"shove":
			if not mate is HeroSelena:
				return
			x = {"dir": dir}
		"fire":
			var p: Variant = Net.vec(d.get("p"))
			if not mate is HeroSelena or p == null or d.get("o") not in Game.AMMO:
				return
			var w := int(Net.num(d, "w", 0, 3))
			x = {"to": p, "ammo": d.o, "weak": bool(w & 1), "world": bool(w & 2)}
		"hurt":
			pass
		_:
			return
	_at(ms, func():
		if mate and not mate.away and mate.alive and world.level:
			mate.perform(a, x))


## The teeth of a beast of this side met the partner: he decides what comes of it.
func _on_mate_bitten(_amount: float, _from: Vector3, by: Beast) -> void:
	if by and owner_here and Net.connected():
		say("bite", {"u": by.nid})


func _got_bite(d: Dictionary, ms: int) -> void:
	var nid := int(Net.num(d, "u", 0, 99999, -1))
	_at(ms, func():
		var b := find(nid)
		if b == null or not b.remote or world.busy or world.hero == null or not world.hero.alive:
			return
		stats.bites += 1
		var gap: float = Beast._flat(world.hero.global_position - b.global_position).length()
		if gap > 1.5 + b.reach() + float(b.info.clips.attack.get("lunge_m", 0.1)):
			return                                  # on this screen he had stepped away in time
		if not world.hero.hurt(float(b.info.damage), b.global_position, b):
			Sfx.play_at("bite", b.global_position, 0.0 if b.kind in ["wolf", "bear", "boar"] else -6.0))


# ------------------------------------------------------------------ the beasts
func find(nid: int) -> Beast:
	for b: Beast in world.beasts:
		if is_instance_valid(b) and b.nid == nid:
			return b
	return null


func _life(b: Beast) -> int:
	return int(Game.s.life.get(b.id, 0))


func _send_rows(dt: float) -> void:
	_rows_t -= dt
	_full_t -= dt
	if _rows_t > 0.0 or their_level != world.level_id:
		return
	_rows_t = maxf(_rows_t + 1.0 / float(_cfg.net.beast_hz), -0.02)
	var full := _full_t <= 0.0
	if full:
		_full_t = float(_cfg.net.full_every)
	var list := []
	for b: Beast in world.beasts:
		if not is_instance_valid(b) or b.state == Beast.DEAD:
			continue
		var r := b.row(_life(b))
		var was: Array = _last_rows.get(b.nid, [[], 0])
		if r != was[0]:
			_last_rows[b.nid] = [r, 2]
		elif int(was[1]) > 0:
			was[1] = int(was[1]) - 1             # once more, so that it also stops on the other side
		elif not full:
			continue
		list.append(r)
	var o := {"l": Game.LEVELS.find(world.level_id)}
	if full and world.pop.data.has("zones"):
		o["full"] = true
	if not list.is_empty() or o.has("full"):
		o["r"] = list
	if world.felix:
		var f: Felix = world.felix
		var x := Net.cm(f.global_position) + [_deg(f.rotation.y), f.look.player.assigned_animation]
		if full or x != _last_rows.get("felix", []):
			_last_rows["felix"] = x
			o["x"] = x
	if o.size() > 1:
		Net.send_rows(o)


func _on_rows(m: Dictionary) -> void:
	if owner_here or world.busy or world.level == null or int(Net.num(m, "l", 0, 99, -1)) != Game.LEVELS.find(world.level_id):
		return
	var ms := Net._int(m, "ms")
	var x: Variant = m.get("x")
	if x is Array and x.size() == 5 and x[4] is String and world.felix and _number(x[3]):
		var p: Variant = Net.vec(x.slice(0, 3))
		if p != null:
			_felix_track.add(ms, {"p": p, "yaw": deg_to_rad(x[3]), "clip": x[4]})
	var seen := {}
	if m.get("r") is Array:
		for r in m.r:
			if not r is Array or r.size() != 12 or not r.all(_number):
				continue
			var nid := int(r[0])
			seen[nid] = true
			var b := find(nid)
			if b == null:
				b = _make(nid, int(r[1]), Vector3(r[2], r[3], r[4]) * 0.01)
			if b and b.remote and b.state != Beast.DEAD and not b.has_meta("dying"):
				b.net_row(ms, r)
	if m.get("full") == true:
		for b: Beast in world.beasts.duplicate():
			if is_instance_valid(b) and b.remote and not seen.has(b.nid) and not b.has_meta("dying"):
				world.beasts.erase(b)
				b.queue_free()


static func _number(x: Variant) -> bool:
	return (x is float or x is int) and absf(x) < 1.0e6


## A beast this side has not seen yet.
func _make(nid: int, life: int, at := Vector3.ZERO) -> Beast:
	var zones: Array = world.pop.data.get("zones", [])
	var k := (nid - World.HELPER_NID) / 100
	if nid >= World.HELPER_NID and k < World.HELPERS.size() and nid % 100 < 10:
		var hz := World.helper_zone(k, nid % 100, at, world.level_id)
		if life < int(Game.s.life.get("%s_%d" % [hz.name, nid % 100 + 1], 0)):
			return null
		return world.spawn(hz, nid % 100)
	if nid < 0 or nid / 100 >= zones.size() or nid % 100 > 12:
		return null
	var i := nid % 100
	var z: Dictionary = with_places(zones[nid / 100], i + 1)
	var id := "%s_%d" % [z.name, i + 1]
	if life < int(Game.s.life.get(id, 0)):
		return null                                # it has fallen already
	Game.s.dead.erase(id)
	return world.spawn(z, i)


## With two players the aim of Selena slows only the beast she looks at.
func _focus() -> void:
	var mine: Beast = world.hero.focus() if world.hero is HeroSelena else null
	for b: Beast in world.beasts:
		if is_instance_valid(b):
			b.focused = b == mine or (_their_focus > 0 and b.nid == _their_focus - 1)


## A blow of the hero of this screen against a beast that lives on the other side.
func _on_asked(b: Beast, what: Dictionary) -> void:
	if not Net.connected():
		return
	what["u"] = b.nid
	what["i"] = _life(b)
	say("blow", what)


## The partner's blow. He says what he hit and with what; how much it hurts is counted here.
func _got_blow(d: Dictionary) -> void:
	var b := find(int(Net.num(d, "u", 0, 99999, -1)))
	if not owner_here or b == null or b.state == Beast.DEAD or b.peaceful() or int(Net.num(d, "i", 0, 99999)) != _life(b):
		return
	var from: Vector3 = mate.global_position if mate.track.empty() else mate.track.last().p
	var gap := b.global_position.distance_to(from)
	var yaw := deg_to_rad(Net.num(d, "yaw", -360, 360))
	var dir := Vector3(sin(yaw), 0, cos(yaw))
	var spot := int(Net.num(d, "s", 0, 3))
	stats.blows += 1
	match d.get("k"):
		"shot":
			if mate is HeroSelena and gap < HeroSelena.RANGE + 8.0 and d.get("ammo") in Game.AMMO:
				b.hit(Game.loot.ammo[d.ammo], d.get("weak") == true, from, spot)
		"blast":
			if mate is HeroSelena and gap < HeroSelena.RANGE + 8.0:
				b.damage(float(Game.loot.ammo.ammo_burst.area.damage), from)
		"shove":
			if mate is HeroSelena and gap < HeroSelena.SHOVE_RANGE + 4.0:
				b.shoved(dir)
		"parry":
			if mate is HeroLeo and gap < 6.0:
				b.parried(from)
		"cut":
			var act: Variant = d.get("act")
			if mate is HeroLeo and gap < 7.5 + b.reach() and act is String and act in HeroLeo.ATTACKS:
				b.slash({"act": act, "spot": spot, "weak": d.get("weak") == true, "at": b.global_position, "dir": dir, "stop": 0.05, "heavy": act == "heavy",
					"strong": act in ["slash_3", "lunge", "heavy"], "glow": d.get("glow") == true, "damage": HeroLeo.damage_of(act, d.get("glow") == true),
					"toss": tosses(act, b)}, from)


## A drawn attack begins on this side: the partner builds the same one.
func _on_casted(b: Beast, d: Dictionary) -> void:
	if owner_here and Net.connected() and their_level == world.level_id:
		say("cast", {"u": b.nid, "g": d.g, "a": d.a, "p": Net.cm(d.p), "y": _deg(d.y), "q": Net.cm(d.q), "s": d.s})


func _got_cast(d: Dictionary, ms: int) -> void:
	var nid := int(Net.num(d, "u", 0, 99999, -1))
	var p: Variant = Net.vec(d.get("p"))
	var q: Variant = Net.vec(d.get("q"))
	if owner_here or p == null or q == null:
		return
	_at(ms, func():
		var b := find(nid)
		if b and b.remote and b.state != Beast.DEAD and world.level and not world.busy:
			Strike.make(b, b.spec(int(Net.num(d, "g", 0, 7)), int(Net.num(d, "a", 0, 15))), p, deg_to_rad(Net.num(d, "y", -360, 360)), q, int(Net.num(d, "s", 0, 99999))))


## Roots that a strike has left are burnt on one side: they go on the other one too.
func root_gone(p: Vector3) -> void:
	if Net.connected() and their_level == world.level_id:
		say("gone", {"p": Net.cm(p)})


func _got_gone(d: Dictionary) -> void:
	var p: Variant = Net.vec(d.get("p"))
	if p != null and world.level and not world.busy:
		Strike.burn(get_tree(), p, "fire")


## The beacons: the side with the beasts runs the waves.
func beacon_ask(i: int) -> void:
	say("beacon", {"b": i, "ask": true})


func beacon_tell(i: int, w: int) -> void:
	if Net.connected() and their_level == world.level_id:
		say("beacon", {"b": i, "w": w})


## Leo's heavy blow throws a small beast into the air, for the rifle of the other one.
func tosses(act: String, b: Beast) -> bool:
	return Game.paired and act == "heavy" and b.kind in _cfg.toss.kinds


## A beast of this side has fallen, by whomever.
func killed(b: Beast, weak: bool, life: int) -> void:
	stats.kills += 1
	if Net.paired_up():
		say("kill", {"u": b.nid, "i": life, "w": weak, "l": Game.LEVELS.find(world.level_id)})


func _got_kill(d: Dictionary, ms: int) -> void:
	var nid := int(Net.num(d, "u", 0, 99999, -1))
	var life := int(Net.num(d, "i", 0, 99999))
	var lv: String = Game.LEVELS[int(Net.num(d, "l", 0, Game.LEVELS.size() - 1))]
	var z := _zone_of(nid, lv)
	if z.is_empty():
		return
	var id := "%s_%d" % [z.name, nid % 100 + 1]
	var weak: bool = d.get("w") == true
	var b := find(nid) if lv == world.level_id and world.level != null and not world.busy else null
	if b == null or b.state == Beast.DEAD:
		if Game.killed(z, id, life):
			world.check_ring()
		return
	if int(Game.s.life.get(id, 0)) > life:
		return
	b.set_meta("dying", true)
	_at(ms, func():
		if is_instance_valid(b) and b.state != Beast.DEAD and b.is_inside_tree():
			Game.s.life[id] = life
			b.set_remote(true)
			b.die(weak)                             # the world counts it and lets this hero's own share fall
		elif Game.killed(z, id, life):
			world.check_ring())


static func _zone_of(nid: int, lv: String) -> Dictionary:
	if nid >= World.HELPER_NID:
		var k := (nid - World.HELPER_NID) / 100
		return World.helper_zone(k, nid % 100, Vector3.ZERO, lv) if k < World.HELPERS.size() and nid % 100 < 10 else {}
	var zones: Array = Population.load_data(lv).get("zones", [])
	return zones[nid / 100] if nid >= 0 and nid / 100 < zones.size() and nid % 100 <= 12 else {}


## The effects of a cut on the partner's screen.
func struck(hit: Dictionary, how: String) -> void:
	if Net.connected():
		say("cut", {"p": Net.cm(hit.at), "w": hit.weak, "s": hit.strong, "h": how})


func _got_cut(d: Dictionary, ms: int) -> void:
	var p: Variant = Net.vec(d.get("p"))
	if p == null or d.get("h") not in ["weak", "shell", "body"]:
		return
	_at(ms, func():
		if world.level and mate and not mate.away:
			world.show_cut(p, Vector3.FORWARD, d.get("w") == true, d.get("s") == true, d.h))


# ------------------------------------------------------------------ Felix is one
func _follow_felix() -> void:
	var f: Felix = world.felix
	if f == null or their_level != world.level_id:
		return
	var d := _felix_track.at(Net.play_ms())
	if not d.is_empty():
		f.follow(d.p, d.yaw, d.clip)


## Does Felix walk by himself here, and begin to talk? Not on the side that only watches him.
func felix_lives() -> bool:
	return owner_here or not Net.connected() or their_level != world.level_id


func felix_said(line: String, args: Array) -> void:
	if not _felix_said and Net.connected() and their_level == world.level_id:
		say("felix", {"id": line, "x": args})


func _got_felix(d: Dictionary) -> void:
	if not world.felix or world.busy or their_level != world.level_id or not d.get("id") is String:
		return
	var args := []
	if d.get("x") is Array and d.x.size() <= 3:
		for a in d.x:
			args.append(int(a) if a is float else str(a).left(16))
	for g in Tx.felix():
		for line in Tx.felix()[g]:
			if line.id == d.id:
				if str(line.get(Game.lang(), line.en)).count("%") != args.size():
					return
				_felix_said = true
				world.felix.speak(line, args)
				_felix_said = false
				return


# ------------------------------------------------------------------ the castle: what is done is done for both
func _remember_shared() -> void:
	_seen = {}
	for k in SETS + ["upgrades"]:
		_seen[k] = Game.s[k].duplicate()
	_seen["lit"] = Game.s.lit.duplicate(true)
	_seen["pages"] = Game.s.pages.duplicate()
	_seen["ring1"] = Game.s.ring1
	_seen["cleared"] = Game.s.cleared.duplicate()
	_seen["letters"] = Game.s.letters.duplicate()


func _tell_shared() -> void:
	var d := {}
	for k in SETS:
		var fresh := []
		for x in Game.s[k]:
			if not _seen[k].has(x):
				fresh.append(x)
		if not fresh.is_empty():
			d[k] = fresh
	var up := {}
	for u in Game.s.upgrades:
		if int(Game.s.upgrades[u]) > int(_seen.upgrades.get(u, 0)):
			up[u] = Game.s.upgrades[u]
	if not up.is_empty():
		d["upgrades"] = up
	var lit := {}
	for l in Game.s.lit:
		for g in Game.s.lit[l]:
			if not _seen.lit.get(l, {}).has(g):
				lit.get_or_add(l, []).append(g)
	if not lit.is_empty():
		d["lit"] = lit
	var pages := []
	for p in Game.s.pages:
		if p not in _seen.pages:
			pages.append(p)
	if not pages.is_empty():
		d["pages"] = pages
	if Game.s.ring1 and not _seen.ring1:
		d["ring1"] = true
	for k in ["cleared", "letters"]:
		var fresh := []
		for x in Game.s[k]:
			if not _seen[k].has(x):
				fresh.append(x)
		if not fresh.is_empty():
			d[k] = fresh
	if d.is_empty():
		return
	_remember_shared()
	say("set", d)
	Game.save()


static func _names(v: Variant) -> Array:
	return v.slice(0, 200).filter(func(x): return x is String and x.length() <= 48) if v is Array else []


func _got_set(d: Dictionary) -> void:
	for x in _names(d.get("doors")):
		if (Net.guest or x.begins_with("GATE_")) and not Game.s.doors.has(x):   # doors are sold on Selena's side only; roots burn for both
			Game.s.doors[x] = true
			world.door_opened(x)
	for x in _names(d.get("stations")):
		if x.begins_with("INT_station_") and not Game.s.stations.has(x):
			Game.s.stations[x] = true
			world.station_found(x)
	for x in _names(d.get("quests")):
		if x in Quests.ORDER and not Quests.finished(x):
			Game.s.quests[x] = true
			world.quest_over(x)
	if d.get("lit") is Dictionary:
		for l in d.lit:
			if l in Game.LEVELS:
				for g in _names(d.lit[l]):
					if not Game.is_lit(l, g) and Game.lit_count(l) < 40:
						world.lamp_lit(l, g)
	for p in _names(d.get("pages")):
		if p not in Game.s.pages and p.is_valid_int() and Game.s.pages.size() < 20:
			Game.s.pages.append(p)
	if Net.guest and d.get("upgrades") is Dictionary:
		for u in Game.loot.upgrades:
			if d.upgrades.has(u.id):
				_upgraded(u, int(Net.num(d.upgrades, u.id, 0, u.levels.size())))
	if d.get("ring1") == true and not Game.s.ring1:
		world.dawn_breaks("outside")
	for x in _names(d.get("cleared")):
		if x in Game.LEVELS and not Game.cleared(x):
			world.dawn_breaks(x)
	for x in _names(d.get("letters")):
		if x.length() < 12:
			Game.s.letters[x] = true
	Game.changed.emit()
	_remember_shared()
	Game.save()


func _upgraded(u: Dictionary, level: int) -> void:
	if level > int(Game.s.upgrades.get(u.id, 0)):
		Game.s.upgrades[u.id] = level
		world._jacket()
		world.ui.toast(Tx.t("mate_rune", [u.name[Game.lang()]]), UiKit.GOLD)


# ------------------------------------------------------------------ what costs something
## Must this side ask before it opens a door or cuts a rune?
func asks() -> bool:
	return Net.guest and Net.paired_up()


## The price is put aside; Selena's side answers "sold".
func order(what: String, id: String, cost: Dictionary, level := 0) -> bool:
	for o in _orders.values():
		if o.what == what and o.id == id:
			return false                             # asked already
	var bag: Dictionary = Game.s.items.duplicate()
	var trip: Dictionary = Game.s.trip.duplicate()
	if not Game.pay(cost):
		return false
	var paid := {}
	for k in bag:
		paid[k] = int(bag[k]) - int(Game.s.items.get(k, 0))
	for k in trip:
		paid[k] = int(paid.get(k, 0)) + int(trip[k]) - int(Game.s.trip.get(k, 0))
	_order_n += 1
	_orders[_order_n] = {"what": what, "id": id, "paid": paid}
	say("buy", {"o": _order_n, "w": what, "id": id, "lv": level})
	return true


func _give_back(o: Dictionary) -> void:
	for k in o.paid:
		if int(o.paid[k]) > 0:
			Game.give(k, int(o.paid[k]))


func _refund() -> void:
	for o in _orders.values():
		_give_back(o)
	_orders.clear()


func _got_buy(d: Dictionary) -> void:
	if Net.guest:
		return
	var ok := false
	var id := str(d.get("id", "")).left(48)
	match d.get("w"):
		"door":
			ok = Game.loot.doors.has(id) and not Game.door_open(id)
			if ok:
				Game.s.doors[id] = true
				world.door_opened(id)
		"rune":
			for u in Game.loot.upgrades:
				if u.id == id:
					var lv := int(Game.s.upgrades.get(id, 0))
					ok = lv < u.levels.size() and lv == int(Net.num(d, "lv", 0, 99, -1))
					if ok:
						_upgraded(u, lv + 1)
	_tell_shared()                               # first the thing itself, then the receipt
	say("sold", {"o": int(Net.num(d, "o", 0, 1.0e6)), "ok": ok})
	Game.changed.emit()


func _got_sold(d: Dictionary) -> void:
	var n := int(Net.num(d, "o", 0, 1.0e6))
	if not Net.guest or not _orders.has(n):
		return
	var o: Dictionary = _orders[n]
	_orders.erase(n)
	if d.get("ok") != true:                      # she had just bought it herself
		_give_back(o)
		world.ui.toast(Tx.t("already_bought"), UiKit.DIM)
	world.menus.refresh_station()


# ------------------------------------------------------------------ the red beam: what was lost at death, each his own
func _pack_cache() -> Dictionary:
	var c: Dictionary = Game.s.cache
	return {} if c.is_empty() else {"p": c.pos, "me": c.get("items", {}), "i": c.get("id", 0), "l": Game.LEVELS.find(c.get("level", "outside"))}


func _counts(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k in v:
			if k in Game.TROPHIES:
				var n := int(Net.num(v, k, 0, 999))
				if n > 0:
					out[k] = n
	return out


static func _place(p: Variant) -> bool:
	return p is Array and p.size() == 3 and p.all(func(x): return (x is float or x is int) and absf(x) < 500.0)


func cache_moved() -> void:
	if Net.paired_up():
		say("cache", _pack_cache())


func _got_cache(d: Dictionary) -> void:
	if not _place(d.get("p")):
		return
	var mine: Dictionary = Game.s.cache.get("items", {})      # this hero's share is known best here
	Game.s.cache = {"pos": d.p, "items": mine, "other": _counts(d.get("me")), "id": int(Net.num(d, "i", 0, 1.0e9)), "level": _wild_level(d)}
	world.show_cache_again()


static func _wild_level(d: Dictionary) -> String:
	var l: String = Game.LEVELS[int(Net.num(d, "l", 0, Game.LEVELS.size() - 1, 5))]
	return l if Game.ring_of(l) > 0 else "outside"


func cache_taken(id: int) -> void:
	if Net.paired_up():
		say("fetched", {"i": id})


func _got_fetched(d: Dictionary) -> void:
	if Game.s.cache.is_empty():
		return
	if int(Net.num(d, "i", 0, 1.0e9)) == int(Game.s.cache.get("id", 0)):
		world.take_cache(true)
	else:                                         # it has moved since: only his part is gone
		Game.s.cache["other"] = {}


# ------------------------------------------------------------------ fallen and raised
func _mate_stands() -> bool:
	return Net.connected() and mate != null and their_level != "" and (mate.track.empty() or bool(mate.track.last().alive))


## Is there anybody who could still help?
func can_fall() -> bool:
	return _mate_stands()


func fall() -> void:
	down_t = float(_cfg.down.seconds)
	_giving_up = 0.0
	world.hero.down = true
	_last_state = ""
	Sfx.play("down", -2.0)


func _fallen(dt: float) -> void:
	var h: Hero = world.hero
	if not h.down:
		return
	down_t -= dt
	_giving_up += dt
	if _giving_up <= 1.0:
		h.input.take("interact")                    # a press that was meant for something else
	if down_t <= 0.0 or (not _mate_stands() and their_level != "") or not Net.connected() or h.input.take("interact"):
		down_t = 0.0
		h.down = false
		world.really_dead()


func raised() -> void:
	var h: Hero = world.hero
	if not h.down:
		return
	down_t = 0.0
	h.rise(float(_cfg.down.health))
	world.ui.death_over()
	world.ui.toast(Tx.t("raised", [mate_name()]), UiKit.GOLD)
	Sfx.play_at("raise", h.global_position, 0.0)
	Potions.splash(h, "potion_heal")


## What E does near the partner, for the prompt of the world.
func use_here() -> Dictionary:
	if together() and mate.down and world.hero.global_position.distance_to(mate.global_position) < float(_cfg.down.reach):
		return {"kind": "raise", "data": {"name": "mate"}, "text": Tx.t("raise", [mate_name()]), "ok": true}
	return {}


func raise() -> void:
	var h: Hero = world.hero
	var d := mate.global_position - h.global_position
	h.model.rotation.y = atan2(d.x, d.z)
	h.gesture("raise")
	Sfx.play_at("shield_up", h.global_position, -6.0, 0.7)
	await get_tree().create_timer(float(_cfg.down.raise), false).timeout
	if is_instance_valid(h) and h == world.hero and h.alive and together() and h.global_position.distance_to(mate.global_position) < float(_cfg.down.reach) + 1.0:
		say("raise")


## Selena's moon charge into the raised sword.
func charge_sword() -> void:
	if Net.connected():
		say("glow")


# ------------------------------------------------------------------ gestures and marks
func mark(kind: String) -> void:
	if _mark_t > 0.0 or not Game.paired or world.hero == null or (not world.hero.alive and kind != "help"):
		return
	_mark_t = float(_cfg.mark.pause)
	var h: Hero = world.hero
	var at := h.global_position + Vector3.UP * 2.1
	if kind == "here":
		var from := h.camera.global_position
		var r := h.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - h.camera.global_basis.z * float(_cfg.mark.reach), Hero.LAYER_WORLD, [h.get_rid()]))
		if r:
			at = r.position + Vector3.UP * 0.5
	_put_mark(kind, at, true)
	if h.alive and h._hold <= 0.0 and (not h is HeroLeo or h.act == "") and h.input.move.length() < 0.2 and not h.aiming:
		h.gesture("wave")
	say("mark", {"m": kind, "p": Net.cm(at)})


func _put_mark(kind: String, at: Vector3, mine: bool) -> void:
	marks = marks.filter(func(m): return m.mine != mine)
	marks.append({"kind": kind, "pos": at, "t": float(_cfg.mark.seconds), "mine": mine})
	Sfx.play("mark", -9.0 if mine else -3.0, {"here": 1.0, "help": 1.25, "thanks": 1.12, "stop": 0.8}[kind])
	if not mine:
		world.ui.toast("%s: %s" % [mate_name(), Tx.t("mark_" + kind)], UiKit.MOON)


# ------------------------------------------------------------------ messages
func _on_event(k: String, d: Dictionary, ms: int) -> void:
	if mate == null or not world.playing:
		return
	match k:
		"enter": _got_enter(d)
		"do": _got_do(d, ms)
		"bite": _got_bite(d, ms)
		"blow": _got_blow(d)
		"kill": _got_kill(d, ms)
		"cast": _got_cast(d, ms)
		"gone": _got_gone(d)
		"beacon":
			if world.beacons and not world.busy and their_level == world.level_id:
				var n := int(Net.num(d, "b", 0, 9, -1))
				if d.get("ask") == true and owner_here:
					world.beacons.kindle(n)
				elif d.get("ask") != true:
					world.beacons.told(n, int(Net.num(d, "w", 0, 9)))
		"cut": _got_cut(d, ms)
		"set": _got_set(d)
		"buy": _got_buy(d)
		"sold": _got_sold(d)
		"cache": _got_cache(d)
		"fetched": _got_fetched(d)
		"felix": _got_felix(d)
		"raise":
			if world.hero.down and (mate.track.empty() or world.hero.global_position.distance_to(mate.track.last().p) < float(_cfg.down.reach) + 3.0):
				raised()
		"glow":
			if world.hero is HeroLeo and world.hero.alive and world.hero.armed:
				world.hero.charge(float(_cfg.glow.shot_seconds))
				world.ui.toast(Tx.t("sword_charged"), UiKit.MOON)
		"mark":
			var p: Variant = Net.vec(d.get("p"))
			if d.get("m") not in MARKS:
				return
			if p != null and their_level == world.level_id:
				_put_mark(d.m, p, false)
			else:
				world.ui.toast("%s: %s" % [mate_name(), Tx.t("mark_" + d.m)], UiKit.MOON)
		"flask", "caught", "lies", "take", "taken":
			flasks.got(k, d)


## The world of the host, as far as it makes sense.
func _clean_world(d: Dictionary) -> Dictionary:
	var s := {"doors": {}, "stations": {}, "quests": {}, "visited": {}, "said": {}, "upgrades": {}, "lit": {}, "pages": [], "zones_killed": {}, "life": {}, "dead": {}, "cache": {}}
	for k in ["doors", "stations", "quests", "visited", "said"]:
		if d.get(k) is Dictionary:
			for x in _names(d[k].keys()):
				s[k][x] = true
	for u in Game.loot.upgrades:
		if d.get("upgrades") is Dictionary and d.upgrades.has(u.id):
			s.upgrades[u.id] = int(Net.num(d.upgrades, u.id, 0, u.levels.size()))
	if d.get("lit") is Dictionary:
		for l in d.lit:
			if l in Game.LEVELS and d.lit[l] is Dictionary:
				s.lit[l] = {}
				for g in _names(d.lit[l].keys()):
					s.lit[l][g] = true
	for p in _names(d.get("pages")):
		if p.is_valid_int() and p not in s.pages:
			s.pages.append(p)
	for k in ["zones_killed", "life", "dead"]:
		if d.get(k) is Dictionary:
			for x in _names(d[k].keys()):
				s[k][x] = Net.num(d[k], x, 0, 1.0e7) if k == "dead" else int(Net.num(d[k], x, 0, 99999))
	s["kills"] = int(Net.num(d, "kills", 0, 99999))
	s["trips"] = int(Net.num(d, "trips", 0, 99999))
	s["ring1"] = d.get("ring1") == true
	for k in ["cleared", "letters"]:
		s[k] = {}
		if d.get(k) is Dictionary:
			for x in _names(d[k].keys()):
				if x.length() < 12:
					s[k][x] = true
	s["time"] = Net.num(d, "time", 0, 1.0e7)
	s["wid"] = str(d.get("wid", "")).left(20)
	var c: Variant = d.get("cache")
	if c is Dictionary and _place(c.get("p")):
		s["cache"] = {"pos": c.p, "items": {}, "other": _counts(c.get("me")), "id": int(Net.num(c, "i", 0, 1.0e9)), "level": _wild_level(c)}
	return s


# ------------------------------------------------------------------ where the guest appears
## A free place near Selena, away from beasts; in a fight with a boss, at the way in.
func place_near(at: Vector3) -> Vector3:
	var middle := at
	if mate and not mate.track.empty() and mate.track.last().lv == world.level_id:
		middle = mate.track.last().p
	var hero_at := middle
	var sp: Dictionary = _cfg.spawn
	for b: Beast in world.beasts:
		if is_instance_valid(b) and (b.b_name == "heavy" or b is Boss) and b.fighting() and b.global_position.distance_to(hero_at) < float(sp.boss):
			var gate := (world.level.find_child("MARK_spawn", true, false) as Node3D).global_position
			middle = b.global_position + Beast._flat(gate - b.global_position).normalized() * float(sp.boss)
	var space := world.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.8
	var best := Vector3.INF
	var score := -INF
	for ring in 5:
		var r := lerpf(float(sp.near), float(sp.far), ring / 4.0) if middle == hero_at else ring * 1.2
		for i in 12:
			var p := middle + Vector3(sin(i * TAU / 12.0), 0, cos(i * TAU / 12.0)) * r
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.6, p + Vector3.DOWN * 2.2, Hero.LAYER_WORLD))
			if not down or down.normal.y < 0.75:
				continue
			p = down.position
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = cap
			q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.05)
			q.collision_mask = Hero.LAYER_WORLD
			if not space.intersect_shape(q, 1).is_empty():
				continue
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(middle + Vector3.UP * 1.2, p + Vector3.UP * 1.2, Hero.LAYER_WORLD)):
				continue                                # not behind a wall
			var near := 99.0
			for b: Beast in world.beasts:
				if is_instance_valid(b) and not b.peaceful():
					near = minf(near, b.global_position.distance_to(p))
			var s := -r - maxf(0.0, float(sp.beast) - near) * 5.0
			if s > score:
				score = s
				best = p
	return best if best != Vector3.INF else hero_at
