class_name Menus
extends CanvasLayer
## Title, pause, settings and the panels of the stations. Screens are a stack; keyboard, gamepad and touch all work on it.

var world: Node3D
var root: Control
var stack: Array[Control] = []
var first_look := false                    ## through the telescope
var _crafted := {}
var _potions := false                      ## the page of the cauldron
var _note := ""                            ## one line on the title: why joining came to nothing
var _note_t := 0.0
var _asked := {}                           ## the game that is offered now


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.theme = UiKit.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)


func is_open() -> bool:
	return not stack.is_empty()


## Panels of the stations keep the world running, so that the animation and the effect are seen.
func pauses() -> bool:
	for s in stack:
		if s.get_meta("pauses", true):
			return true
	return false


func _open(c: Control, pauses_game := true) -> void:
	for s in stack:
		_show(s, false)
	c.set_meta("pauses", pauses_game)
	root.add_child(c)
	stack.append(c)
	world.refresh_mode()
	_focus(c)


## The picture of the title stays behind the panels that open over it.
func _show(c: Control, on: bool) -> void:
	if c.get_meta("title", false):
		c.get_child(2).visible = on
		c.get_child(3).visible = on
	else:
		c.visible = on


func _focus(c: Control) -> void:
	await get_tree().process_frame
	if not is_instance_valid(c) or Game.last_device == "touch":
		return
	var f := c.find_children("*", "Control", true, false).filter(func(n): return n.focus_mode == Control.FOCUS_ALL and n.is_visible_in_tree() and not (n is BaseButton and n.disabled))
	var again: String = c.get_meta("refocus", "")
	c.remove_meta("refocus")
	if again != "":                              # the same button of the new panel, or the other one of its row
		for key in [again, again.trim_suffix(" all")]:
			for n in f:
				if n.get_meta("key", "") == key:
					n.grab_focus()
					return
		if Game.last_device == "mouse":          # nothing is left to make there: the list must not jump to its first button
			return
		var gone := c.find_children("*", "Button", true, false).filter(func(n): return n.get_meta("key", "") == again.trim_suffix(" all"))
		if not gone.is_empty() and not f.is_empty():      # with a gamepad: the nearest one that still can be pressed
			var y: float = gone[0].global_position.y
			f.sort_custom(func(a, b): return absf(a.global_position.y - y) < absf(b.global_position.y - y))
			f[0].grab_focus()
			return
	if c.has_meta("first_focus"):
		c.get_meta("first_focus").grab_focus()
	elif f.size() > 0:
		f[0].grab_focus()


func back() -> void:
	if stack.is_empty():
		return
	if stack.back().get_meta("title", false) or stack.back().get_meta("stay", false):
		return
	Sfx.play("back", -8.0)
	var c: Control = stack.pop_back()
	root.remove_child(c)
	c.queue_free()
	if not stack.is_empty():
		_show(stack.back(), true)
		_focus(stack.back())
	world.refresh_mode()


func close_all() -> void:
	for c in stack:
		root.remove_child(c)
		c.queue_free()
	stack.clear()
	world.refresh_mode()


func _input(e: InputEvent) -> void:
	if not is_open():
		return
	if e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel"):
		if stack.back().has_meta("wait"):          # it ends by itself in some seconds
			pass
		elif stack.back().has_meta("ask"):         # Escape is no answer: not now, but the own menu stays
			world.coop.own_game()
			back()
		else:
			back()
		get_viewport().set_input_as_handled()


func _dim() -> Control:
	var c := ColorRect.new()
	c.color = Color(0.01, 0.01, 0.03, 0.62)
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	return c


func _center(c: Control, frame: Control) -> void:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(cc)
	cc.add_child(frame)


func _column(frame: Control, gap := 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	frame.add_child(v)
	return v


func _title(v: VBoxContainer, text: String, size := 36) -> void:
	var l := UiKit.label(text, size, UiKit.GOLD, "title")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)


# ------------------------------------------------------------------ title
func title() -> void:
	close_all()
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.set_meta("title", true)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/ui/title.jpg")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	c.add_child(bg)
	var g := TextureRect.new()
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(0.01, 0.01, 0.04, 0.88), Color(0.01, 0.01, 0.04, 0.0)])
	gt.gradient = gr
	gt.fill_to = Vector2(0.62, 0)
	g.texture = gt
	g.set_anchors_preset(Control.PRESET_FULL_RECT)
	g.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	g.stretch_mode = TextureRect.STRETCH_SCALE
	c.add_child(g)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.offset_left = 84
	v.add_theme_constant_override("separation", 12)
	c.add_child(v)
	v.add_child(UiKit.shadowed(UiKit.label(Tx.t("title_play" if Game.google_play else "title"), 78, UiKit.GOLD, "title")))
	v.add_child(UiKit.shadowed(UiKit.label(Tx.t("subtitle"), 22, UiKit.TEXT)))
	var gap := Control.new()
	gap.custom_minimum_size.y = 26
	v.add_child(gap)
	var w := 330
	var list := []
	if Game.has_save():
		list.append(UiKit.button(Tx.t("continue"), func(): world.continue_game(), 25))
		list.append(UiKit.button(Tx.t("new_game"), func(): _sure(Tx.t("new_sure"), difficulty.bind(func(): world.new_game())), 25))
	else:
		list.append(UiKit.button(Tx.t("new_game"), difficulty.bind(func(): world.new_game()), 25))
	if Game.settings.finished or FileAccess.file_exists(Game.SAVE_LEO):      # after the last scene the game can be walked through as Leo
		if FileAccess.file_exists(Game.SAVE_LEO):
			list.append(UiKit.button(Tx.t("continue_leo"), func(): world.play_leo(false), 25))
		else:
			list.append(UiKit.button(Tx.t("new_leo"), difficulty.bind(func(): world.play_leo(true)), 25))
	if Net.enabled:
		list.append(UiKit.button(Tx.t("together"), together, 25))
	list.append(UiKit.button(Tx.t("settings"), settings, 25))
	list.append(UiKit.button("English" if Game.lang() == "ru" else "Русский", func():
		Game.settings.lang = "en" if Game.lang() == "ru" else "ru"
		Game.save_settings()
		title(), 25))
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		list.append(UiKit.button(Tx.t("quit"), func(): get_tree().quit(), 25))
	for b: Button in list:
		b.custom_minimum_size = Vector2(w, 52)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(b)
	if not Game.google_play:
		var cr := UiKit.shadowed(UiKit.label("%s   v%s" % [Tx.t("credits"), ProjectSettings.get_setting("application/config/version")], 16, UiKit.TEXT))
		cr.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		cr.grow_vertical = Control.GROW_DIRECTION_BEGIN
		cr.offset_left = 84
		cr.offset_bottom = -14
		c.add_child(cr)
	var note := UiKit.shadowed(UiKit.label("", 21, UiKit.MOON, "bold"))
	note.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	note.offset_top = -58
	note.name = "Note"
	c.add_child(note)
	_open(c, false)
	if Net.invited() != "" and not _link_used:
		_link_used = true
		_join_by_link.call_deferred(Net.invited())


# ------------------------------------------------------------------ playing together
var _link_used := false


func at_title() -> bool:
	return not stack.is_empty() and stack[0].get_meta("title", false)


func _process(dt: float) -> void:
	if not at_title():
		return
	_note_t -= dt
	var l := stack[0].get_node_or_null("Note") as Label
	if l:
		l.text = _note if _note_t > 0.0 else ""


func note(text: String) -> void:
	_note = text
	_note_t = 7.0


## A question or the waiting for a partner is on the screen.
func asking() -> bool:
	return not stack.is_empty() and stack.back().has_meta("ask")


func close_question() -> void:
	if asking():
		_asked = {}
		back()


## Somebody plays as Selena right now. {} = the game has gone meanwhile.
func offer(o: Dictionary) -> void:
	if o.is_empty():
		if asking() and not _asked.is_empty():
			close_question()
			note(Tx.t("offer_gone"))
		return
	if not at_title() or stack.size() > 1:        # he is in the settings: later
		Net.stop_looking()
		return
	_asked = o
	_question(Tx.t("offer_named", [o.name]) if o.name != "" else Tx.t("offer"), Tx.t("offer_more"), func():
		_waiting()
		Net.accept(), func():
		world.coop.own_game()
		back()
		if Game.has_save():
			world.continue_game()
		else:
			world.new_game())
	Sfx.play("pair", -8.0)


func _join_by_link(code: String) -> void:
	world.coop.own_game()
	_question(Tx.t("link_ask", [code]), Tx.t("offer_more"), func():
		_waiting()
		Net.join(code), func():
		back()
		world.coop.look_now())


func _faces(h: HBoxContainer) -> void:
	for k in ["selena", "leo"]:
		var t := TextureRect.new()
		t.texture = load("res://assets/ui/portrait_%s.png" % k)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.custom_minimum_size = Vector2(118, 118)
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UiKit.box(UiKit.NIGHT, UiKit.BRASS, 2, 4))
		p.add_child(t)
		h.add_child(p)


func _question(text: String, more: String, yes: Callable, no: Callable) -> void:
	var c := _dim()
	c.set_meta("ask", true)
	var fr := UiKit.Frame.new(34)
	_center(c, fr)
	var v := _column(fr, 16)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	_faces(h)
	for q in [[text, 26, UiKit.GOLD], [more, 18, UiKit.TEXT]]:
		var l := UiKit.label(q[0], q[1], q[2], "bold" if q[1] > 20 else "text")
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 620
		v.add_child(l)
	var b := HBoxContainer.new()
	b.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_theme_constant_override("separation", 18)
	v.add_child(b)
	for x: Button in [UiKit.button(Tx.t("offer_yes"), yes, 24), UiKit.button(Tx.t("offer_no"), no, 24)]:
		x.custom_minimum_size = Vector2(290, 54)
		b.add_child(x)
	c.set_meta("no", no)
	_open(c)


func _waiting() -> void:
	if asking():
		var c: Control = stack.pop_back()
		root.remove_child(c)
		c.queue_free()
	var d := _dim()
	d.set_meta("ask", true)
	d.set_meta("wait", true)
	var fr := UiKit.Frame.new(40)
	_center(d, fr)
	_title(_column(fr, 12), Tx.t("joining"), 32)
	_open(d)


## The screen "Together": look for a game, enter a code, the name, and the adventures one can go on with alone.
func together() -> void:
	var c := _dim()
	var fr := UiKit.Frame.new(32)
	_center(c, fr)
	var v := _column(fr, 12)
	_title(v, Tx.t("together"))
	var t := UiKit.label(Tx.t("together_text"), 18, UiKit.TEXT)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = 640
	v.add_child(t)
	var find := UiKit.button(Tx.t("find_game"), func():
		note(Tx.t("searching"))
		world.coop.look_now()
		back(), 22)
	v.add_child(find)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	h.add_child(UiKit.label(Tx.t("code"), 20))
	var e := _line("", "ABCD", 4, 150)
	h.add_child(e)
	var go := func(_x = ""):
		var code := Net.clean_code(e.text)
		if code.length() != 4:
			Sfx.play("error", -6.0)
			return
		world.coop.own_game()
		_waiting()
		Net.join(code)
	e.text_submitted.connect(go)
	h.add_child(UiKit.button(Tx.t("join_code"), go, 20))
	var n := HBoxContainer.new()
	n.add_theme_constant_override("separation", 12)
	v.add_child(n)
	n.add_child(UiKit.label(Tx.t("your_name"), 20))
	var w := _line(Game.settings.name, Tx.t("no_name"), 16, 260)
	w.text_changed.connect(func(x: String):
		Game.settings.name = Net.clean_name(x)
		Game.save_settings())
	n.add_child(w)
	var list := CoopFiles.adventures()
	if not list.is_empty():
		v.add_child(UiKit.label(Tx.t("adventures"), 20, UiKit.GOLD, "bold"))
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		var sc := UiKit.Scroll.new(box)
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for a in list.slice(0, 30):
			var d := Time.get_datetime_dict_from_unix_time(a.at + Time.get_time_zone_from_system().bias * 60)
			var who: String = a.name if a.name != "" else Tx.t("selena")
			var b := UiKit.button("%s   ·   %02d.%02d   ·   %s" % [Tx.t("adventure_alone" if a.solo else "adventure_with", [who]), d.day, d.month, Tx.t("beasts_n", [a.kills])],
				func(): world.play_adventure(a.path), 18)
			b.tooltip_text = Tx.t("adventure_tip")
			box.add_child(b)
		v.add_child(sc)
		sc.custom_minimum_size.y = minf(52.0 * mini(list.size(), 3), root.size.y - 470)
	v.add_child(UiKit.button(Tx.t("back"), back))
	_open(c)


func _line(text: String, hint: String, most: int, w: float) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = hint
	e.max_length = most
	e.custom_minimum_size = Vector2(w, 44)
	e.add_theme_font_size_override("font_size", 22)
	e.add_theme_stylebox_override("normal", UiKit.box(Color(0.03, 0.03, 0.07, 0.9), UiKit.BRASS, 1, 12))
	e.add_theme_stylebox_override("focus", UiKit.box(Color(0, 0, 0, 0), UiKit.GOLD, 2, 12))
	return e


## From the pause menu of Selena: a room for one friend, by code or by link.
func invite() -> void:
	var code := Net.invite()
	if code == "":
		Sfx.play("error", -6.0)
		return
	var c := _dim()
	var fr := UiKit.Frame.new(34)
	_center(c, fr)
	var v := _column(fr, 14)
	_title(v, Tx.t("invite"))
	var k := UiKit.label("  ".join(code.split("")), 64, UiKit.MOON, "bold")
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(k)
	var t := UiKit.label(Tx.t("invite_text"), 18)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.custom_minimum_size.x = 580
	v.add_child(t)
	var l := UiKit.label(Net.link(), 18, UiKit.DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	v.add_child(UiKit.button(Tx.t("copy_link"), func():
		DisplayServer.clipboard_set(Net.link())
		world.ui.toast(Tx.t("copied"), UiKit.GOLD)))
	v.add_child(UiKit.button(Tx.t("invite_play"), func(): close_all()))
	v.add_child(UiKit.button(Tx.t("invite_stop"), func():
		Net.cancel_invite()
		back()
		back()))
	_open(c)


## Selena has gone, this side was her guest.
func left_alone(who: String, why: String) -> void:
	close_all()
	var c := _dim()
	c.set_meta("stay", true)
	var fr := UiKit.Frame.new(34)
	_center(c, fr)
	var v := _column(fr, 16)
	_title(v, Tx.t("mate_left" if why == "bye" else "mate_gone", [who]), 32)
	var t := UiKit.label(Tx.t("alone_text"), 19)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.custom_minimum_size.x = 560
	v.add_child(t)
	v.add_child(UiKit.button(Tx.t("alone_on"), func(): world.go_on_alone(), 23))
	v.add_child(UiKit.button(Tx.t("alone_own") if FileAccess.file_exists(Game.SAVE) else Tx.t("to_menu"), func():
		if FileAccess.file_exists(Game.SAVE):
			world.own_game_again()
		else:
			world.to_menu(), 23))
	_open(c)


## A thing has been bought on the other side: the open bench shows it.
func refresh_station() -> void:
	if not stack.is_empty() and stack.back().has_meta("again"):
		var a: Array = stack.back().get_meta("again")
		_fill(stack.back(), a[0], a[1])
		_focus(stack.back())


func _sure(text: String, f: Callable) -> void:
	var c := _dim()
	var fr := UiKit.Frame.new(30)
	_center(c, fr)
	var v := _column(fr, 18)
	v.add_child(UiKit.label(text, 23))
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	for b: Button in [UiKit.button(Tx.t("no"), back), UiKit.button(Tx.t("yes"), f)]:
		b.custom_minimum_size.x = 140
		h.add_child(b)
	_open(c)


## Before a new game: how fierce the beasts are.
func difficulty(f: Callable) -> void:
	var c := _dim()
	var fr := UiKit.Frame.new(34)
	_center(c, fr)
	var v := _column(fr, 12)
	_title(v, Tx.t("difficulty"))
	var now: Button
	for i in 3:
		var b := UiKit.button(Tx.t("d%d" % i), func():
			Game.settings.difficulty = i
			Game.save_settings()
			f.call(), 25)
		b.custom_minimum_size = Vector2(560, 50)
		v.add_child(b)
		var l := UiKit.label(Tx.t("d%d_long" % i), 18, UiKit.DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size.x = 560
		v.add_child(l)
		if i == Game.level():
			now = b
	v.add_child(HSeparator.new())
	for k in ["d_later", "d_pair"]:
		var l := UiKit.label(Tx.t(k), 17, UiKit.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size.x = 560
		v.add_child(l)
	v.add_child(UiKit.button(Tx.t("back"), back))
	_open(c)
	now.grab_focus.call_deferred()              # the present level, not the first button


# ------------------------------------------------------------------ pause and settings
func pause() -> void:
	var c := _dim()
	var fr := UiKit.Frame.new(34)
	_center(c, fr)
	var v := _column(fr, 12)
	_title(v, Tx.t("pause"), 42)
	var list := [UiKit.button(Tx.t("resume"), back, 24), UiKit.button(Tx.t("quests"), journal, 24)]
	if Game.paired:
		var who: String = world.coop.mate_name()
		list.append(UiKit.button(Tx.t("say_bye", [who]), func(): _sure(Tx.t("bye_guest" if Net.guest else "bye_host", [who]), func():
			if Net.guest:
				world.to_menu()
			else:
				close_all()
				Net.bye(true)
				world.ui.banner(Tx.t("mate_left", [who]), 3.0)), 24))
	elif Net.enabled and Game.hero_id == "selena":
		list.append(UiKit.button(Tx.t("invite"), invite, 24))
	list += [UiKit.button(Tx.t("settings"), settings, 24), UiKit.button(Tx.t("to_menu"), func(): world.to_menu(), 24)]
	for b: Button in list:
		b.custom_minimum_size = Vector2(330, 48)
		v.add_child(b)
	if root.size.y < 660.0:                      # large letters on a phone: the buttons are enough
		_open(c)
		return
	var k := UiKit.label(Tx.t("controls_" + {"touch": "touch", "pad": "pad"}.get("touch" if Game.touch else Game.last_device, "mouse")), 17, UiKit.DIM)
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(k)
	_open(c)


## Every task: done, the one of the moment with its explanation, and how many are ahead.
func journal() -> void:
	var c := _dim()
	var fr := UiKit.Frame.new(34)
	_center(c, fr)
	var v := _column(fr, 12)
	_title(v, Tx.t("quests"))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 5)
	var ahead := 0
	var now := Quests.step()
	for id in Quests.ORDER:
		if Quests.finished(id):
			list.add_child(_task(Tx.t("q_" + id), UiKit.DIM, true))
		elif id != Quests.current():
			ahead += 1
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiKit.box(Color(0.12, 0.10, 0.17, 0.9), UiKit.GOLD, 1, 16))
	var b := VBoxContainer.new()
	box.add_child(b)
	b.add_child(_task(now.title + ("   %d/%d" % [now.n, now.of] if now.of > 0 else ""), UiKit.GOLD, false, 23))
	var how := UiKit.label(now.how, 19)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size.x = 560
	b.add_child(how)
	list.add_child(box)
	if ahead > 0:
		list.add_child(UiKit.label(Tx.t("quests_ahead", [ahead]), 17, UiKit.DIM))
	var sc := UiKit.Scroll.new(list)
	v.add_child(sc)
	v.add_child(UiKit.button(Tx.t("back"), back))
	_open(c)
	sc.custom_minimum_size = Vector2(610 + UiKit.Scroll.side(), minf(list.get_combined_minimum_size().y + 4, root.size.y - 210))
	await get_tree().process_frame               # wrapped lines know their height only now
	if is_instance_valid(sc):
		sc.custom_minimum_size.y = minf(list.get_combined_minimum_size().y + 4, root.size.y - 210)
		await get_tree().process_frame
		if is_instance_valid(sc):
			sc.scroll_vertical = 9999            # the task of the moment is at the end


func _task(text: String, color: Color, done: bool, size := 19) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var d := Control.new()
	d.custom_minimum_size = Vector2(18, 18)
	d.draw.connect(func():
		var o := Vector2(9, d.size.y * 0.5)
		var p := PackedVector2Array([o + Vector2(0, -8), o + Vector2(7, 0), o + Vector2(0, 8), o + Vector2(-7, 0), o + Vector2(0, -8)])
		if done:
			d.draw_colored_polygon(p.slice(0, 4), Color(UiKit.BRASS, 0.9))
		else:
			d.draw_polyline(p, UiKit.GOLD, 2.0, true))
	h.add_child(d)
	h.add_child(UiKit.label(text, size, color, "text" if done else "bold"))
	return h


func settings() -> void:
	var c := _dim()
	var fr := UiKit.Frame.new(30)
	_center(c, fr)
	var v := _column(fr, 10)
	_title(v, Tx.t("settings"))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 34)
	g.add_theme_constant_override("v_separation", 6)
	var sc := UiKit.Scroll.new(g)
	v.add_child(sc)
	_choice(g, "language", ["Русский", "English"], 0 if Game.lang() == "ru" else 1, func(i: int):
		Game.settings.lang = ["ru", "en"][i]
		Game.save_settings()
		Game.changed.emit()
		back()
		settings.call_deferred())
	_choice(g, "quality", [Tx.t("q0"), Tx.t("q1"), Tx.t("q2")], Game.quality(), func(i: int):
		Game.settings.quality = i
		_apply())
	_choice(g, "difficulty", [Tx.t("d0"), Tx.t("d1"), Tx.t("d2")], Game.level(), func(i: int):
		Game.settings.difficulty = i
		Game.save_settings()
		if Game.paired and not world.busy:          # the partner's side must know whose level is the easier one
			world.coop.announce())
	_slider(g, "bright", 0.8, 1.6)
	_slider(g, "sens", 0.3, 2.5)
	_switch(g, "invert_y")
	_switch(g, "assist")
	_switch(g, "shake")
	_switch(g, "guide")
	if Net.enabled:
		_switch(g, "helpers")
	if Game.touch:
		_switch(g, "gyro")
		_slider(g, "gyro_sens", 0.3, 2.5)
	_switch(g, "big_ui")
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		_switch(g, "fullscreen")
	for k in ["master", "music", "sfx", "voice"]:
		_slider(g, k, 0.0, 1.0)
	v.add_child(UiKit.button(Tx.t("back"), back))
	_open(c)
	sc.custom_minimum_size = Vector2(690 + UiKit.Scroll.side(), minf(g.get_combined_minimum_size().y + 8, root.size.y - 176))      # only now with the fonts of the theme


func _apply() -> void:
	Game.apply_settings()
	Game.save_settings()


func _name(g: GridContainer, k: String) -> void:
	var l := UiKit.label(Tx.t(k), 20)
	l.custom_minimum_size.x = 370
	g.add_child(l)


func _slider(g: GridContainer, k: String, a: float, b: float) -> void:
	_name(g, k)
	var s := HSlider.new()
	s.min_value = a
	s.max_value = b
	s.step = 0.05
	s.value = Game.settings[k]
	s.custom_minimum_size = Vector2(270, 34)
	s.value_changed.connect(func(x: float):
		Game.settings[k] = x
		_apply())
	g.add_child(s)


func _switch(g: GridContainer, k: String) -> void:
	_name(g, k)
	var s := CheckButton.new()
	s.button_pressed = Game.settings[k]
	s.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	s.toggled.connect(func(x: bool):
		Game.settings[k] = x
		Sfx.play("toggle", -8.0)
		_apply())
	g.add_child(s)


func _choice(g: GridContainer, k: String, names: Array, now: int, f: Callable) -> void:
	_name(g, k)
	var h := HBoxContainer.new()
	for i in names.size():
		var b := UiKit.button(names[i], func():
			for j in h.get_child_count():
				(h.get_child(j) as Button).set_pressed_no_signal(j == i)
			f.call(i), 17)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 36)
		b.set_pressed_no_signal(i == now)
		h.add_child(b)
	g.add_child(h)


# ------------------------------------------------------------------ stations
## The moon stone: home, or to any other place where it is light.
func circle(ways: Array) -> void:
	var c := _dim()
	var fr := UiKit.Frame.new(40)
	_center(c, fr)
	var v := _column(fr, 14)
	_title(v, Tx.t("circle"), 32)
	v.add_child(UiKit.label(Tx.t("circle_long"), 20, UiKit.DIM))
	for id: String in ways:
		v.add_child(UiKit.button(Tx.t("go_castle") if id == "hall" else Tx.t(id), world.circle_to.bind(id)))
	v.add_child(UiKit.button(Tx.t("back"), back))
	_open(c)


## At the castle gate, when the beacons of a dark ring burn.
func beacon_way(id: String, d: Dictionary) -> void:
	var c := _dim()
	var fr := UiKit.Frame.new(40)
	_center(c, fr)
	var v := _column(fr, 14)
	_title(v, Tx.t("beacon_way"), 32)
	v.add_child(UiKit.label(Tx.t("beacon_way_long"), 20, UiKit.DIM))
	v.add_child(UiKit.button(Tx.t(id), world.leave_castle.bind(d, true)))
	v.add_child(UiKit.button(Tx.t("on_foot"), world.leave_castle.bind(d, false)))
	v.add_child(UiKit.button(Tx.t("back"), back))
	_open(c)


func station(k: String, d: Dictionary) -> void:
	if k == "lectern":
		var i := 0                              # the first page she has not read
		while i < pages_open() - 1 and Game.s.pages.has(str(i)):
			i += 1
		_lore(0 if Game.s.pages.has(str(i)) else i)
		return
	if k == "telescope":
		_open(Telescope.new(world, d, first_look), false)
		first_look = false
		return
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	var fr := UiKit.Frame.new(24)
	fr.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	fr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	fr.grow_vertical = Control.GROW_DIRECTION_BOTH
	fr.offset_right = -30
	c.add_child(fr)
	c.set_meta("frame", fr)
	c.set_meta("again", [k, d])
	_fill(c, k, d)
	_open(c, false)


func _fill(c: Control, k: String, d: Dictionary) -> void:
	var fr: Control = c.get_meta("frame")
	var part := "potions" if k == "cauldron" and _potions else k
	var at: Dictionary = c.get_meta("at", {})      # part of the bench -> how far its list was pulled
	var tall := 0.0
	if c.has_meta("list"):                       # made anew after a brew: the list stays where it was, and so does the focus
		var old: UiKit.Scroll = c.get_meta("list")
		at[c.get_meta("part")] = maxi(old.keep, old.scroll_vertical)
		c.set_meta("at", at)
		tall = old.custom_minimum_size.y
		var f := get_viewport().gui_get_focus_owner()
		if f and fr.is_ancestor_of(f):
			c.set_meta("refocus", f.get_meta("key", ""))
	for x in fr.get_children():
		fr.remove_child(x)
		x.queue_free()
	var v := _column(fr, 8)
	_title(v, Tx.t(k + "_title"), 28)
	v.add_child(_stock(k))
	if k == "cauldron":
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 8)
		for t in 2:
			var b := UiKit.button(Tx.t(["tab_essences", "tab_potions"][t]), func():
				_potions = t == 1
				_fill(c, k, d)
				_focus(c), 19)
			b.toggle_mode = true
			b.set_pressed_no_signal(_potions == (t == 1))
			b.set_meta("key", "tab%d" % t)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tabs.add_child(b)
		v.add_child(tabs)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	for u in Game.loot.upgrades:
		if u.station == k:
			list.add_child(_upgrade_row(c, k, d, u))
	for r in Game.loot.recipes:
		var flask: bool = r.make.keys()[0] in Game.POTIONS
		if r.station == k and (k != "cauldron" or flask == _potions) or k == "potiontable" and flask:
			list.add_child(_recipe_row(c, k, d, r))
	var sc := UiKit.Scroll.new(list)
	sc.keep = at.get(part, 0)
	c.set_meta("list", sc)
	c.set_meta("part", part)
	v.add_child(sc)
	sc.custom_minimum_size = Vector2(610 + UiKit.Scroll.side(), tall if tall > 0.0 else minf(list.get_combined_minimum_size().y + 4, root.size.y - 308))
	v.add_child(UiKit.button(Tx.t("back"), back, 20))
	fr.reset_size()
	_fit(sc, list, fr)


## Wrapped lines know their height only a frame later. The list takes all the height that the rest of the panel leaves.
func _fit(sc: UiKit.Scroll, list: Control, fr: Control) -> void:
	for i in 3:
		await get_tree().process_frame
		if not is_instance_valid(sc) or not is_instance_valid(list) or not is_instance_valid(fr):
			return
		var rest := fr.get_combined_minimum_size().y - sc.custom_minimum_size.y
		sc.custom_minimum_size.y = minf(list.get_combined_minimum_size().y + 4, maxf(root.size.y - 40.0 - rest, 150.0))
		fr.reset_size()
	await get_tree().process_frame
	if is_instance_valid(sc):
		sc.keep = -1


## What she has, above the recipes.
func _stock(k: String) -> Control:
	var h := HFlowContainer.new()
	h.custom_minimum_size.x = 610
	h.add_theme_constant_override("h_separation", 14)
	var items: Array = {"cauldron": Game.TROPHIES + Game.PLANTS + Game.ESSENCES + Game.POTIONS, "anvil": Game.ESSENCES + Game.AMMO, "runebench": Game.ESSENCES + ["claw", "crystal"], "telescope": ["essence_pierce", "ammo_pierce"],
		"potiontable": Game.TROPHIES + Game.PLANTS + Game.ESSENCES + Game.POTIONS}.get(k, ["essence_moon"] + Game.TROPHIES)
	for i in items:
		var n := Game.count(i)
		if n == 0 and i not in ["essence_moon", "ammo_moon"]:
			continue
		var b := HBoxContainer.new()
		b.add_theme_constant_override("separation", 4)
		b.add_child(UiKit.icon(i, 30))
		b.add_child(UiKit.label(str(n), 20, UiKit.TEXT, "bold"))
		if i in Game.AMMO or i in Game.ESSENCES:
			b.add_child(UiKit.label(Game.item_name(i), 14, Game.item_color(i).lerp(Color.WHITE, 0.45)))
		b.tooltip_text = Game.item_name(i)
		h.add_child(b)
	return h


func _row(b: Array) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(Color(0.08, 0.08, 0.15, 0.8), Color(UiKit.BRASS, 0.5), 1, 12))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	for x in b:
		h.add_child(x)
	return p


func _recipe_row(c: Control, k: String, d: Dictionary, r: Dictionary) -> Control:
	var makes: String = r.make.keys()[0]
	var n: int = r.make[makes]
	var open := Game.recipe_open(r)
	var arrow := UiKit.label("→", 26, UiKit.GOLD)
	var made := HBoxContainer.new()
	made.add_theme_constant_override("separation", 9)
	made.add_child(UiKit.icon(makes, 42))
	made.add_child(UiKit.label("×%d" % n, 22, UiKit.TEXT, "bold"))
	var most_of := Game.potion_max(makes) if makes in Game.POTIONS else (Game.ammo_max(makes) if makes in Game.AMMO else 0)
	var w := VBoxContainer.new()                 # its name and what it does
	w.add_theme_constant_override("separation", 0)
	w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var title := Game.item_name(makes) + ("  %d/%d" % [Game.count(makes), most_of] if most_of > 0 else "")
	w.add_child(UiKit.label(title, 17, Game.item_color(makes).lerp(Color.WHITE, 0.4), "bold"))
	var what := UiKit.label(Tx.t("desc_" + makes), 14, UiKit.DIM)
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	what.custom_minimum_size.x = 215
	w.add_child(what)
	made.add_child(w)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var parts := [UiKit.cost_row(r.use), arrow, made, gap]
	if not open:
		parts.append(UiKit.label(Tx.t("needs_telescope" if r.needs == "INT_station_telescope" else "needs_plant"), 16, UiKit.DIM))
	else:
		var most := 0
		while most < 99 and Game.can_pay(r.use, most + 1):
			most += 1
		if makes in Game.AMMO:
			most = mini(most, ceili(float(Game.ammo_max(makes) - Game.count(makes)) / n))
			if Game.count(makes) >= Game.ammo_max(makes):
				parts.append(UiKit.label(Tx.t("full"), 15, UiKit.DIM))
		elif makes in Game.POTIONS:
			most = mini(most, floori(float(Game.potion_max(makes) - Game.count(makes)) / n + 0.5))      # the last brew may spill one
			if Game.count(makes) >= Game.potion_max(makes):
				parts.append(UiKit.label(Tx.t("full"), 15, UiKit.DIM))
		var one := UiKit.button(Tx.t("make"), func(): _craft(c, k, d, r, 1), 18)
		one.disabled = most < 1
		one.set_meta("key", r.id)
		parts.append(one)
		if most > 1:
			var all := UiKit.button(Tx.t("make_all", [most]), func(): _craft(c, k, d, r, most), 18)
			all.set_meta("key", r.id + " all")
			parts.append(all)
	var p := _row(parts)
	p.tooltip_text = Game.item_name(makes)
	p.modulate.a = 1.0 if open else 0.6
	return p


func _craft(c: Control, k: String, d: Dictionary, r: Dictionary, times: int) -> void:
	if not Game.craft(r, times):
		Sfx.play("error", -6.0)
		return
	var made: String = r.make.keys()[0]
	world.ui.item_toast(made, int(r.make[made]) * times)
	world.crafted(k, d, r, not _crafted.has(r.id))
	_crafted[r.id] = true
	_fill(c, k, d)
	_focus(c)


func _upgrade_row(c: Control, k: String, d: Dictionary, u: Dictionary) -> Control:
	var lv := int(Game.s.upgrades.get(u.id, 0))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UiKit.label("%s · %s" % [u.name[Game.lang()], Tx.t("level", [lv, u.levels.size()])], 21, UiKit.GOLD, "bold"))
	var t := UiKit.label(Tx.t("desc_" + u.id), 16, UiKit.DIM)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = 290
	v.add_child(t)
	var parts := [v]
	if lv >= u.levels.size():
		parts.append(UiKit.label(Tx.t("bought"), 18, UiKit.MOON))
	else:
		parts.append(UiKit.cost_row(u.levels[lv].cost))
		var b := UiKit.button(Tx.t("buy" if k == "runebench" else "improve"), func():
			if world.spend_upgrade(u):
				world.crafted(k, d, {}, true)
				_fill(c, k, d)
				_focus(c), 18)
		b.disabled = not Game.can_pay(u.levels[lv].cost)
		b.set_meta("key", u.id)
		parts.append(b)
	return _row(parts)


## One page at the start, one more per lit lamp, the last when the first ring is free.
static func pages_open() -> int:
	return mini(Quests.PAGES, 1 + Game.lit_count("library")) + (1 if Game.s.ring1 else 0)


func _lore(i: int) -> void:
	var pages: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/lore.json")).pages
	var n := pages_open()
	if not Game.s.pages.has(str(i)):
		Game.s.pages.append(str(i))
	var c := _dim()
	var fr := UiKit.Frame.new(40)
	_center(c, fr)
	var v := _column(fr, 18)
	_title(v, Tx.t("lore_title", [i + 1, Quests.PAGES]) if i < Quests.PAGES else Tx.t("lore_extra"), 26)
	var t := UiKit.label(pages[i if i < Quests.PAGES or Game.s.ring1 else 0][Game.lang()], 25)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(700, 210)
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.add_child(t)
	if Quests.finished("candles") and not Quests.finished("book"):
		v.add_child(UiKit.label(Tx.t("pages_read", [Quests.pages_read(), Quests.PAGES]), 16, UiKit.MOON))
	if Game.lit_count("library") < 4:
		v.add_child(UiKit.label(Tx.t("lore_locked"), 16, UiKit.DIM))
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 14)
	v.add_child(h)
	var turn := func(step: int):
		Sfx.play("page", -4.0)
		back()
		_lore(posmod(i + step, n))
	if n > 1:
		h.add_child(UiKit.button("←", turn.bind(-1)))
	h.add_child(UiKit.button(Tx.t("back"), back))
	if n > 1:
		h.add_child(UiKit.button("→", turn.bind(1)))
	_open(c)


## A page that lay in the forest: a letter of Leo, or an older story. Texts: lore.json, "letters".
func letter(id: String) -> void:
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/lore.json")).letters
	var l: Dictionary = all.get(id + "_leo", all.get(id, {})) if Game.hero_id == "leo" and not Game.paired else all.get(id, {})      # when he goes alone, she has written them
	if l.is_empty():
		return
	var c := _dim()
	var fr := UiKit.Frame.new(40)
	_center(c, fr)
	var v := _column(fr, 18)
	_title(v, l["title_" + Game.lang()], 26)
	var t := UiKit.label(l[Game.lang()], 24)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(680, 170)
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.add_child(t)
	v.add_child(UiKit.button(Tx.t("back"), back))
	_open(c)
