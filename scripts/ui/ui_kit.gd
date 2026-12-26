class_name UiKit
extends RefCounted
## One look for every screen: dark panels with thin brass lines, Forum for titles, Philosopher for text.

const GOLD := Color(0.93, 0.76, 0.45)
const BRASS := Color(0.62, 0.47, 0.27)
const TEXT := Color(0.90, 0.88, 0.84)
const DIM := Color(0.62, 0.63, 0.72)
const BAD := Color(1.0, 0.42, 0.38)
const NIGHT := Color(0.035, 0.04, 0.085)
const MOON := Color(0.60, 0.79, 1.0)

static var _theme: Theme
static var _fonts := {}


static func font(n: String) -> Font:
	if not _fonts.has(n):
		_fonts[n] = load("res://assets/fonts/%s.ttf" % {"title": "Forum-Regular", "text": "Philosopher-Regular", "bold": "Philosopher-Bold"}[n])
	return _fonts[n]


static func box(bg: Color, line: Color, w := 1, pad := 12, r := 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = line
	s.set_border_width_all(w)
	s.set_corner_radius_all(r)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.55
	s.content_margin_bottom = pad * 0.55
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font("text")
	t.default_font_size = 20
	t.set_color("font_color", "Label", TEXT)
	var n := box(Color(0.09, 0.09, 0.17, 0.92), BRASS, 1, 16)
	var h := box(Color(0.17, 0.14, 0.20, 0.96), GOLD, 1, 16)
	var p := box(Color(0.24, 0.18, 0.18, 1.0), GOLD, 2, 16)
	var d := box(Color(0.06, 0.06, 0.10, 0.75), Color(0.3, 0.28, 0.28), 1, 16)
	var f := box(Color(0, 0, 0, 0), GOLD, 2, 16)
	for k in [["normal", n], ["hover", h], ["pressed", p], ["disabled", d], ["focus", f], ["hover_pressed", p]]:
		t.set_stylebox(k[0], "Button", k[1])
		t.set_stylebox(k[0], "OptionButton", k[1])
	for k in ["Button", "OptionButton", "CheckButton"]:
		t.set_color("font_color", k, TEXT)
		t.set_color("font_hover_color", k, GOLD)
		t.set_color("font_pressed_color", k, GOLD)
		t.set_color("font_focus_color", k, GOLD)
		t.set_color("font_disabled_color", k, Color(0.5, 0.5, 0.55))
	var e := StyleBoxEmpty.new()
	e.content_margin_left = 4
	for k in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(k, "CheckButton", e)
	t.set_stylebox("focus", "CheckButton", f)
	var line := box(Color(0.16, 0.15, 0.24), BRASS, 1, 0, 4)
	line.content_margin_top = 4
	line.content_margin_bottom = 4
	var fill := box(GOLD.darkened(0.15), GOLD, 0, 0, 4)
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", line)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_stylebox("focus", "HSlider", f)
	t.set_stylebox("scroll", "VScrollBar", box(Color(0, 0, 0, 0.35), Color(BRASS, 0.5), 1, 4, 6))
	t.set_stylebox("scroll_focus", "VScrollBar", box(Color(0, 0, 0, 0.35), GOLD, 1, 4, 6))
	t.set_stylebox("grabber", "VScrollBar", box(BRASS, GOLD.darkened(0.2), 1, 4, 6))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(BRASS.lightened(0.15), GOLD, 1, 4, 6))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(GOLD, GOLD, 1, 4, 6))
	_theme = t
	return t


static func label(text: String, size := 20, color := TEXT, f := "text") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(f))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## White text over the picture of the game.
static func shadowed(l: Label) -> Label:
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.05, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	return l


static func button(text: String, f: Callable, size := 22) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(0, 46)
	b.pressed.connect(func():
		Sfx.play("click", -8.0)
		f.call())
	b.mouse_entered.connect(func(): Sfx.play("hover", -18.0))
	return b


static func icon(item: String, size := 34) -> TextureRect:
	var t := TextureRect.new()
	t.texture = icon_texture(item)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2.ONE * size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static var _icons := {}                    # kept: a texture that is only drawn (draw_texture_rect) is held by nobody and turns white

static func icon_texture(item: String) -> Texture2D:
	if not _icons.has(item):
		var p := "res://assets/ui/icons/%s.png" % item
		_icons[item] = load(p) if ResourceLoader.exists(p) else null
	return _icons[item]


## A row "icon x2  icon x1"; what is missing is red.
static func cost_row(cost: Dictionary, check := true, size := 30) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_constant_override("separation", 4)
	for k in cost:
		r.add_child(icon(k, size))
		var have: int = Game.trophies() if k == "trophy_any" else Game.count(k)
		var ok := not check or have >= int(cost[k])
		r.add_child(shadowed(label("%d" % int(cost[k]), int(size * 0.68), TEXT if ok else BAD, "bold")))
	return r


## A list that goes up and down: a finger may drag it anywhere, also on its rows and buttons, and the bar is wide enough for a thumb.
class Scroll extends ScrollContainer:
	const GAP := 8
	var keep := -1                             ## where the list must stand while its rows find their height
	func _init(list: Control) -> void:
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		follow_focus = true
		scroll_deadzone = 14                   # less is a tap on a button
		var bar := get_v_scroll_bar()
		for k in ["scroll", "scroll_focus"]:      # the room that the list leaves to the bar comes from the style, not from custom_minimum_size
			var b := UiKit.theme().get_stylebox(k, "VScrollBar").duplicate() as StyleBoxFlat
			b.content_margin_left = bar_width() / 2.0
			b.content_margin_right = bar_width() / 2.0
			bar.add_theme_stylebox_override(k, b)
		bar.changed.connect(func():
			if keep >= 0:
				scroll_vertical = keep)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var room := MarginContainer.new()      # between the rows and the bar
		room.add_theme_constant_override("margin_right", GAP)
		room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		room.add_child(list)
		add_child(room)
	func _ready() -> void:
		for n in get_child(0).find_children("*", "Control", true, false) + [get_child(0)]:
			if n.mouse_filter == Control.MOUSE_FILTER_STOP and not n is Slider and not n is LineEdit:
				n.mouse_filter = Control.MOUSE_FILTER_PASS      # it still works itself, and the list hears the finger too
	static func bar_width() -> float:
		return 36.0 if Game.touch else 16.0
	## The width that the rows lose to the bar.
	static func side() -> float:
		return bar_width() + GAP


## A dark panel with a double brass line and diamonds in the corners.
class Frame extends PanelContainer:
	var alpha := 0.93
	func _init(pad := 22) -> void:
		var e := StyleBoxEmpty.new()
		e.set_content_margin_all(pad)
		add_theme_stylebox_override("panel", e)
		resized.connect(queue_redraw)
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.045, 0.045, 0.095, alpha))
		var g := PackedColorArray([Color(0.16, 0.12, 0.22, 0.55 * alpha), Color(0.16, 0.12, 0.22, 0.55 * alpha), Color(0, 0, 0, 0), Color(0, 0, 0, 0)])
		draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, 0), Vector2(r.end.x, r.end.y * 0.6), Vector2(0, r.end.y * 0.6)]), g)
		draw_rect(r.grow(-1), UiKit.BRASS, false, 2.0)
		draw_rect(r.grow(-7), Color(UiKit.BRASS, 0.45), false, 1.0)
		for c in [Vector2(4, 4), Vector2(size.x - 4, 4), Vector2(4, size.y - 4), size - Vector2(4, 4)]:
			var k := 8.0
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -k), c + Vector2(k, 0), c + Vector2(0, k), c + Vector2(-k, 0)]), UiKit.NIGHT)
			draw_polyline(PackedVector2Array([c + Vector2(0, -k), c + Vector2(k, 0), c + Vector2(0, k), c + Vector2(-k, 0), c + Vector2(0, -k)]), UiKit.GOLD, 1.5, true)
