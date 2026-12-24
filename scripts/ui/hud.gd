class_name Hud
extends CanvasLayer
## Everything over the picture during play: health, charges, crosshair, prompt, messages, Felix, fades.

var world: Node3D
var root: Control
var _bar: Bar
var _ammo: HBoxContainer
var _flask: HBoxContainer                  ## the potion in the hand
var pair: PairHud                          ## the other player
var _cross: Crosshair
var _prompt: PanelContainer
var _prompt_text: Label
var _prompt_key: Label
var _prompt_cost: HBoxContainer
var _toasts: VBoxContainer
var _quest: PanelContainer                 ## the task, top left
var _quest_title: Label
var _quest_how: Label
var _quest_t := 0.0                        ## how long the explanation stays in the forest
var _step := {}
var marker: QuestMarker
var _ring: Label
var _speech: UiKit.Frame
var _speech_text: Label
var _speech_t := 0.0
var _banner: Label
var _big: VBoxContainer
var _vignette: ColorRect
var _fade: ColorRect
var _boss: Boss                           ## whose bar stands at the top
var _boss_box: VBoxContainer
var _boss_name: Label
var _boss_bar: BossBar
var _flash: ColorRect
var _load: Control
var _load_bar: ProgressBar
var _load_text: Label
var _hurt := 0.0
var _use_id := ""
var _death := 0.0
var _cinema := false
var _hidden: Array[Control] = []


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.theme = UiKit.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_vignette = _rect(Color.WHITE)
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = "shader_type canvas_item; uniform vec4 tint : source_color = vec4(0.5,0.02,0.05,1.0); uniform float power = 0.0; void fragment(){ float d = length((UV - 0.5) * vec2(1.25, 1.15)); COLOR = vec4(tint.rgb, smoothstep(0.32, 0.78, d) * power); }"
	_vignette.material = m
	marker = QuestMarker.new()
	marker.world = world
	marker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(marker)
	pair = PairHud.new()
	pair.world = world
	root.add_child(pair)
	_cross = Crosshair.new()
	_cross.set_anchors_preset(Control.PRESET_CENTER)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_cross)
	_corner()
	_middle()
	_fade = _rect(Color(0.01, 0.01, 0.025, 0.0))
	_flash = _rect(Color(1, 0.9, 0.7, 0.0))
	_big = VBoxContainer.new()
	_big.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_big.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_big.offset_top = 150
	_big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big.modulate.a = 0.0
	root.add_child(_big)
	_boss_corner()
	_loading_screen()
	Game.changed.connect(_refresh)
	Game.toast.connect(toast)
	_refresh()


func _rect(c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(r)
	return r


func _corner() -> void:
	var left := VBoxContainer.new()
	left.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	left.grow_vertical = Control.GROW_DIRECTION_BEGIN
	left.offset_left = 28
	left.offset_bottom = -24
	left.offset_top = -24
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_theme_constant_override("separation", 10)
	left.name = "Corner"
	root.add_child(left)
	_ammo = HBoxContainer.new()
	_ammo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo.add_theme_constant_override("separation", 16)
	_flask = HBoxContainer.new()
	_flask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flask.add_theme_constant_override("separation", 6)
	left.add_child(_flask)
	left.add_child(_ammo)
	_bar = Bar.new()
	_bar.custom_minimum_size = Vector2(270, 18)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_bar)
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top.offset_left = 28
	top.offset_top = 22
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	_ring = UiKit.shadowed(UiKit.label("", 19, UiKit.GOLD, "bold"))
	_quest = PanelContainer.new()
	_quest.add_theme_stylebox_override("panel", UiKit.box(Color(0.04, 0.04, 0.09, 0.66), Color(UiKit.BRASS, 0.6), 1, 14))
	_quest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_quest.visible = false
	var q := VBoxContainer.new()
	q.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q.add_theme_constant_override("separation", 3)
	_quest.add_child(q)
	_quest_title = UiKit.label("", 21, UiKit.GOLD, "bold")
	_quest_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_how = UiKit.label("", 17, UiKit.TEXT)
	_quest_how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for l: Label in [_quest_title, _quest_how]:
		l.custom_minimum_size.x = 330
		q.add_child(l)
	top.add_child(_quest)
	top.add_child(_ring)


func _middle() -> void:
	_banner = UiKit.shadowed(UiKit.label("", 34, UiKit.GOLD, "title"))
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.offset_top = 74
	_banner.modulate.a = 0.0
	root.add_child(_banner)
	_toasts = VBoxContainer.new()
	_toasts.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toasts.grow_vertical = Control.GROW_DIRECTION_BOTH
	_toasts.offset_right = -28
	_toasts.offset_top = -100
	_toasts.offset_bottom = -100
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(_toasts)
	var low := VBoxContainer.new()
	low.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	low.grow_horizontal = Control.GROW_DIRECTION_BOTH
	low.grow_vertical = Control.GROW_DIRECTION_BEGIN
	low.offset_bottom = -34
	low.offset_top = -34
	low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	low.add_theme_constant_override("separation", 14)
	root.add_child(low)
	_prompt = PanelContainer.new()
	_prompt.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_prompt.add_theme_stylebox_override("panel", UiKit.box(Color(0.04, 0.04, 0.09, 0.82), Color(UiKit.BRASS, 0.8), 1, 14))
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.add_child(h)
	_prompt_key = UiKit.label("E", 19, UiKit.NIGHT, "bold")
	_prompt_key.add_theme_stylebox_override("normal", UiKit.box(UiKit.GOLD, UiKit.GOLD, 0, 9, 4))
	h.add_child(_prompt_key)
	_prompt_text = UiKit.label("", 21)
	h.add_child(_prompt_text)
	_prompt_cost = HBoxContainer.new()
	_prompt_cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_prompt_cost)
	_prompt.anchor_left = 0.59                   # beside her, not over her
	_prompt.anchor_right = 0.59
	_prompt.anchor_top = 0.6
	_prompt.anchor_bottom = 0.6
	root.add_child(_prompt)
	_speech = UiKit.Frame.new(18)
	_speech.alpha = 0.86
	_speech.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speech.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speech.add_child(v)
	v.add_child(UiKit.label(Tx.t("felix"), 17, UiKit.GOLD, "title"))
	_speech_text = UiKit.label("", 22)
	_speech_text.custom_minimum_size = Vector2(470 if Game.touch else 560, 0)
	_speech_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_speech_text)
	low.add_child(_speech)
	_speech.visible = false


func _boss_corner() -> void:
	_boss_box = VBoxContainer.new()
	_boss_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_boss_box.offset_top = 14
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.add_theme_constant_override("separation", 2)
	_boss_name = UiKit.shadowed(UiKit.label("", 25, UiKit.GOLD, "title"))
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(_boss_name)
	_boss_bar = BossBar.new()
	_boss_bar.custom_minimum_size = Vector2(300 if Game.touch else 460, 16)
	_boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.add_child(_boss_bar)
	_boss_box.visible = false
	root.add_child(_boss_box)


func boss(b: Boss) -> void:
	_boss = b
	_boss_name.text = b.info["name_" + Game.lang()]
	_boss_bar.shown = 1.0


func _boss_step(dt: float) -> void:
	var on: bool = _boss != null and is_instance_valid(_boss) and _boss.is_inside_tree() and _boss.fighting() and not world.menus.is_open()
	_boss_box.visible = on
	if not on:
		return
	_boss_bar.parts = _boss.info.phases.size()
	_boss_bar.now = _boss.left() if not _boss.remote else clampf(_boss.hp / _boss.hp_max, 0.0, 1.0)
	_boss_bar.crust = not _boss.plates.is_empty()
	_boss_bar.shown = move_toward(_boss_bar.shown, _boss_bar.now, dt * (0.35 if _boss_bar.shown > _boss_bar.now else 2.0))
	_boss_bar.queue_redraw()


func _loading_screen() -> void:
	_load = ColorRect.new()
	_load.color = UiKit.NIGHT
	_load.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_load)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.add_theme_constant_override("separation", 18)
	_load.add_child(v)
	_load_text = UiKit.label("", 30, UiKit.GOLD, "title")
	_load_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_load_text)
	_load_bar = ProgressBar.new()
	_load_bar.custom_minimum_size = Vector2(420, 10)
	_load_bar.max_value = 1.0
	_load_bar.show_percentage = false
	_load_bar.add_theme_stylebox_override("background", UiKit.box(Color(0.1, 0.1, 0.18), UiKit.BRASS, 1, 0))
	_load_bar.add_theme_stylebox_override("fill", UiKit.box(UiKit.MOON, UiKit.MOON, 0, 0))
	v.add_child(_load_bar)
	if OS.has_feature("web"):      # the browser builds its shaders at the first picture: the page stands still meanwhile
		var slow := UiKit.label(Tx.t("loading_web"), 20, UiKit.DIM)
		slow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(slow)
	_load.visible = false


# ------------------------------------------------------------------ state
func _refresh() -> void:
	if not is_inside_tree():
		return
	for c in _ammo.get_children():
		_ammo.remove_child(c)
		c.queue_free()
	for a in Game.AMMO:
		if not Game.ammo_known(a):
			continue
		var on: bool = a == Game.s.ammo
		var h := HBoxContainer.new()
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_theme_constant_override("separation", 6)
		h.add_child(UiKit.icon(a, 50 if on else 32))
		var n := Game.count(a)
		h.add_child(UiKit.shadowed(UiKit.label(str(n), 32 if on else 19, (UiKit.TEXT if n > 0 else UiKit.BAD) if on else UiKit.DIM, "bold")))
		if on:
			var what := UiKit.shadowed(UiKit.label(Game.item_name(a), 17, Game.item_color(a).lerp(Color.WHITE, 0.45), "bold"))
			what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(what)
		h.modulate.a = 1.0 if on else 0.75
		_ammo.add_child(h)
	_flasks()
	_use_id = ""
	if world:
		if not _step.is_empty():
			quest(Quests.step(), false)       # another language or another device
		var ring: bool = world.wild() and world.pop != null and world.pop.data.has("ring") and not Game.cleared(world.level_id) and _step.get("id", "") not in ["ring", "bear"]
		_ring.visible = ring
		if ring:
			var need: int = Game.ring_need(world.level_id)
			var must: Array = world.pop.data.ring.clear.must.filter(func(z): return not Game.s.zones_killed.has(z))
			_ring.text = "%s: %d/%d%s" % [Tx.t("ring_n", [Game.ring_of(world.level_id)]), mini(Game.kills_in(world.level_id), need), need, "" if must.is_empty() else " " + Tx.t("ring_" + must[0].split("_")[-2])]


## The chosen potion with its keys; the others small beside it.
func _flasks() -> void:
	for c in _flask.get_children():
		_flask.remove_child(c)
		c.queue_free()
	var now := Game.potion()
	_flask.visible = now != "" and not Game.touch      # there it is a button
	if not _flask.visible:
		return
	_flask.add_child(UiKit.icon(now, 46))
	_flask.add_child(UiKit.shadowed(UiKit.label(str(Game.count(now)), 27, UiKit.TEXT, "bold")))
	_flask.add_child(UiKit.shadowed(UiKit.label(Game.item_name(now), 16, Game.item_color(now).lerp(Color.WHITE, 0.45), "bold")))
	for a in ["drink", "throw"]:
		var k := UiKit.label(Game.key_label(a), 15, UiKit.NIGHT, "bold")
		k.add_theme_stylebox_override("normal", UiKit.box(UiKit.GOLD, UiKit.GOLD, 0, 7, 4))
		k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_flask.add_child(k)
		_flask.add_child(UiKit.shadowed(UiKit.label(Tx.t("do_" + a), 16, UiKit.TEXT)))
	for k in Game.POTIONS:
		if k != now and Game.count(k) > 0:
			var i := UiKit.icon(k, 26)
			i.modulate.a = 0.75
			i.size_flags_vertical = Control.SIZE_SHRINK_END
			_flask.add_child(i)


## A scene plays: only the fades and flashes stay.
func cinema(on: bool) -> void:
	_cinema = on
	if on:
		_hidden.clear()
		for c: Control in root.get_children():
			if c.visible and c not in [_fade, _flash, _load]:
				_hidden.append(c)
				c.visible = false
		_speech_t = 0.0
	else:
		for c in _hidden:
			c.visible = true
		_hidden.clear()
	world.touch.visible = not on
	_refresh()


func _process(dt: float) -> void:
	var h: Hero = world.hero
	if not h or not is_instance_valid(h) or not visible or _cinema:
		return
	var rdt := dt / maxf(Engine.time_scale, 0.01)
	_bar.value = move_toward(_bar.value, h.health / h.max_health, rdt * 1.2)
	_bar.energy = h.energy()
	_bar.wide = h is HeroLeo
	_boss_step(rdt)
	_bar.visible = world.armed_in(world.level_id) or h.health < h.max_health
	_ammo.visible = h is HeroSelena and (world.armed_in(world.level_id) or world.level_id == "forge")
	_bar.queue_redraw()
	_cross.hero = h as HeroSelena
	_cross.visible = h is HeroSelena and h.aim_blend > 0.3 and h.alive and not world.menus.is_open()
	_cross.step(rdt)
	_hurt = move_toward(_hurt, 0.0, rdt * 1.2)
	var low := clampf(1.0 - h.health / 45.0, 0.0, 1.0) * (0.55 + 0.2 * sin(Time.get_ticks_msec() * 0.006))
	(_vignette.material as ShaderMaterial).set_shader_parameter("power", maxf(maxf(_hurt, low), _death))
	_speech_t -= rdt
	_speech.visible = _speech_t > 0.0 and not world.menus.is_open()
	_use(world.use)
	_quest_t -= rdt
	var full: bool = _quest_t > 0.0 or not world.wild()
	if _quest_how.visible != full:
		_quest_how.visible = full
		_quest.reset_size()
	_quest.visible = not _step.is_empty() and not world.menus.is_open()
	_quest.modulate.a = 1.0 - 0.7 * h.aim_blend


func _use(u: Dictionary) -> void:
	_prompt.visible = not u.is_empty() and not world.menus.is_open()
	if u.is_empty():
		return
	var id := "%s|%s|%s|%s" % [u.kind, u.data.name, u.text, Game.last_device]
	if id == _use_id:
		return
	_use_id = id
	_prompt_text.text = u.text
	_prompt_text.add_theme_color_override("font_color", UiKit.TEXT if u.ok else UiKit.DIM)
	_prompt_key.visible = not Game.touch
	_prompt_key.text = Game.key_label("interact")
	for c in _prompt_cost.get_children():
		c.queue_free()
	if u.has("cost"):
		_prompt_cost.add_child(UiKit.cost_row(u.cost))
	_prompt.reset_size()


## The task of the moment. In the castle the explanation always stands under it, in the forest for a while after a change.
func quest(s: Dictionary, fresh := true) -> void:
	var other: bool = s.id != _step.get("id", "") or s.how != _step.get("how", "")
	_step = s
	_quest_title.text = s.title + ("   %d/%d" % [s.n, s.of] if s.of > 0 else "")
	_quest_how.text = s.how
	_quest.reset_size()
	if fresh and other:
		_quest_t = 16.0
		var tw := _quest.create_tween()
		tw.tween_property(_quest, "self_modulate", Color(3.0, 2.4, 1.6), 0.2)
		tw.tween_property(_quest, "self_modulate", Color.WHITE, 1.2)


func quest_done(title: String) -> void:
	toast(Tx.t("quest_done", [title]), UiKit.GOLD)


## Where a tap opens the list of tasks.
func quest_rect() -> Rect2:
	return _quest.get_global_rect() if _quest.visible else Rect2()


# ------------------------------------------------------------------ messages
func toast(text: String, color := UiKit.TEXT) -> void:
	_push(UiKit.shadowed(UiKit.label(text, 21, color, "bold")))


func item_toast(item: String, n: int) -> void:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.size_flags_horizontal = Control.SIZE_SHRINK_END
	h.add_child(UiKit.icon(item, 40))
	h.add_child(UiKit.shadowed(UiKit.label("%s  +%d" % [Game.item_name(item), n], 21, Game.item_color(item).lerp(Color.WHITE, 0.45), "bold")))
	_push(h)


func _push(c: Control) -> void:
	c.size_flags_horizontal = Control.SIZE_SHRINK_END
	_toasts.add_child(c)
	while _toasts.get_child_count() > 6:
		var o := _toasts.get_child(0)
		_toasts.remove_child(o)
		o.queue_free()
	c.modulate.a = 0.0
	var tw := c.create_tween().set_ignore_time_scale(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.15)
	tw.tween_interval(2.6)
	tw.tween_property(c, "modulate:a", 0.0, 0.6)
	tw.tween_callback(c.queue_free)


func felix_says(text: String, seconds: float) -> void:
	_speech_text.text = "«%s»" % text if Game.lang() == "ru" else "“%s”" % text
	_speech_t = seconds
	_speech.reset_size()


func banner(text: String, seconds: float) -> void:
	_banner.text = text
	_banner.reset_size()
	var tw := create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.5)
	tw.tween_interval(seconds)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.8)


func big_title(title: String, text: String) -> void:
	for c in _big.get_children():
		_big.remove_child(c)
		c.queue_free()
	var a := UiKit.shadowed(UiKit.label(title, 62, UiKit.GOLD, "title"))
	var b := UiKit.shadowed(UiKit.label(text, 23, UiKit.TEXT))
	for l: Label in [a, b]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_big.add_child(l)
	_big.reset_size()
	var tw := create_tween()
	tw.tween_property(_big, "modulate:a", 1.0, 0.7)
	tw.tween_interval(4.5)
	tw.tween_property(_big, "modulate:a", 0.0, 1.2)


func hurt(amount: float) -> void:
	_hurt = clampf(0.45 + amount * 0.012, 0.0, 0.95)


func hit_marker(weak: bool) -> void:
	_cross.hit = 1.0
	_cross.hit_weak = weak


var _death_tw: Tween
func death() -> void:
	_death_tw = create_tween()
	_death_tw.tween_property(self, "_death", 1.0, 1.5)


func death_over() -> void:
	if _death_tw:
		_death_tw.kill()
	_death = 0.0
	_hurt = 0.0


func fade(to: float, seconds: float) -> void:
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_fade, "color:a", to, seconds)
	await tw.finished


func flash_to(c: Color, seconds: float) -> void:
	_flash.color = Color(c, 0.0)
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 1.0, seconds)
	await tw.finished


func flash_from(seconds: float) -> void:
	create_tween().tween_property(_flash, "color:a", 0.0, seconds)


func loading(on: bool, part := 0.0, text := "") -> void:
	_load.visible = on
	_load_bar.value = part
	if text != "":
		_load_text.text = text


# ------------------------------------------------------------------ drawn parts
class Bar extends Control:
	var value := 1.0
	var energy := 1.0                          ## how far the shove is loaded, or the stamina
	var wide := false
	func _draw() -> void:
		var r := Rect2(0, 0, size.x, 14)
		draw_rect(r.grow(2), Color(0.02, 0.02, 0.05, 0.8))
		var c := Color(0.78, 0.16, 0.2).lerp(Color(0.86, 0.3, 0.28), value)
		draw_rect(Rect2(r.position, Vector2(r.size.x * value, r.size.y)), c)
		draw_rect(Rect2(r.position, Vector2(r.size.x * value, 5)), Color(1, 1, 1, 0.16))
		draw_rect(r.grow(2), UiKit.BRASS, false, 1.5)
		if wide:
			var e := Rect2(0, 19, size.x, 7)
			draw_rect(e.grow(1.5), Color(0.02, 0.02, 0.05, 0.8))
			draw_rect(Rect2(e.position, Vector2(e.size.x * clampf(energy, 0, 1), e.size.y)), Color(UiKit.MOON, 0.95) if energy > 0.22 else Color(0.95, 0.62, 0.3))
			return
		draw_rect(Rect2(0, 19, size.x * clampf(energy, 0, 1), 3), Color(UiKit.MOON, 0.9 if energy >= 1.0 else 0.5))


class Crosshair extends Control:
	var hero: HeroSelena
	var hit := 0.0
	var hit_weak := false
	var _on := 0.0
	func step(dt: float) -> void:
		hit = move_toward(hit, 0.0, dt * 2.2)
		_on = move_toward(_on, 1.0 if hero and hero.target else 0.0, dt * 9.0)
		queue_redraw()
	func _draw() -> void:
		if not hero:
			return
		var a := clampf((hero.aim_blend - 0.3) / 0.5, 0.0, 1.0)
		var c := Color(0.88, 0.93, 1.0, a).lerp(Color(1.0, 0.25, 0.2, a), _on)
		var r := lerpf(17.0, 12.0, _on) + (1.0 - a) * 24.0 + hero.shot_t * 14.0
		draw_arc(Vector2.ZERO, r, 0, TAU, 40, Color(0, 0, 0, 0.45 * a), 3.5, true)
		draw_arc(Vector2.ZERO, r, 0, TAU, 40, c, 1.6, true)
		draw_circle(Vector2.ZERO, 3.0, Color(0, 0, 0, 0.45 * a))
		draw_circle(Vector2.ZERO, 1.9, c)
		for k in 4:
			var d := Vector2.RIGHT.rotated(k * PI / 2.0)
			draw_line(d * (r + 3), d * (r + 9), c, 1.6, true)
		if hero.shot_t > 0.0:
			draw_arc(Vector2.ZERO, r + 13, -PI / 2, -PI / 2 + TAU * (1.0 - hero.shot_t / HeroSelena.SHOT_COOLDOWN), 32, Color(c, 0.5 * a), 2.0, true)
		if hit > 0.0:
			var h := Color(1.0, 0.8, 0.4, hit) if hit_weak else Color(1, 1, 1, hit * 0.8)
			var o := 10.0 + (1.0 - hit) * (26.0 if hit_weak else 8.0)
			for k in 4:
				var d := Vector2.RIGHT.rotated(PI / 4 + k * PI / 2.0)
				draw_line(d * o, d * (o + (14.0 if hit_weak else 8.0)), h, 3.0, true)


## The life of a boss: one part for each phase, stone grey while its crust holds.
class BossBar:
	extends Control
	var parts := 3
	var now := 1.0
	var shown := 1.0
	var crust := false

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r.grow(2.0), Color(UiKit.BRASS, 0.9))
		draw_rect(r, Color(0.03, 0.02, 0.05, 0.92))
		draw_rect(Rect2(0, 0, size.x * shown, size.y), Color(1.0, 0.85, 0.6, 0.85))
		draw_rect(Rect2(0, 0, size.x * now, size.y), Color(0.45, 0.44, 0.5) if crust else Color(0.78, 0.09, 0.12))
		draw_rect(Rect2(0, 0, size.x * now, size.y * 0.35), Color(1, 1, 1, 0.16))
		for i in range(1, parts):
			var x := size.x * i / parts
			draw_line(Vector2(x, -2), Vector2(x, size.y + 2), UiKit.BRASS, 3.0)
