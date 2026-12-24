extends RefCounted
## Shared UI look: fonts, colors, candy-style buttons and panels, and a few custom widgets.

const Icons := preload("res://scripts/ui/icons.gd")

const INK := Color("2b1d16")
const PAPER := Color("fff8ec")
const PAPER_DARK := Color("f1e3c8")
const TEXT := Color("5a3d2b")
const TEXT_SOFT := Color("9a7a62")
const GOLD := Color("ffc22e")

# Button colors: name -> [face, edge]
const COLORS := {
	"green": [Color("5fd453"), Color("37a02f")],
	"orange": [Color("ffa834"), Color("d4760c")],
	"blue": [Color("4cb0f7"), Color("2a7cc6")],
	"purple": [Color("a978ff"), Color("7343cc")],
	"red": [Color("ff6363"), Color("c63b3b")],
	"gold": [Color("ffcf3d"), Color("d89a0b")],
	"grey": [Color("c4ccd4"), Color("8d98a4")],
	"white": [Color("fffdf8"), Color("d8c8ab")],
}

const GLYPHS_3D := "0123456789+-/.,%!?:×ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyzçğıöşüÇĞİÖŞÜ"

static var _fonts := {}
static var _theme: Theme


static func font(weight: int = 700) -> Font:
	var key := "ui%d" % weight
	if not _fonts.has(key):
		var fv := FontVariation.new()
		fv.base_font = load("res://assets/fonts/Baloo2.ttf")
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[key] = fv
	return _fonts[key]


## MSDF font for Label3D: stays sharp at any zoom and supports thick outlines.
static func font_3d(weight: int = 800) -> Font:
	var key := "3d%d" % weight
	if not _fonts.has(key):
		var src: FontFile = load("res://assets/fonts/Baloo2.ttf")
		var f := FontFile.new()
		f.data = src.data
		f.multichannel_signed_distance_field = true
		f.msdf_pixel_range = 18
		f.msdf_size = 48
		var fv := FontVariation.new()
		fv.base_font = f
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_draw_glyphs(fv, f.msdf_size)
		_fonts[key] = fv
	return _fonts[key]


## Draws all letters and digits into the font's texture right away. Glyphs added later change that texture
## under labels that are already on screen, which then show white boxes.
static func _draw_glyphs(f: Font, size: int) -> void:
	var ts := TextServerManager.get_primary_interface()
	var rid: RID = f.get_rids()[0]
	for c in GLYPHS_3D:
		ts.font_render_range(rid, Vector2i(size, 0), c.unicode_at(0), c.unicode_at(0))


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font(700)
	t.default_font_size = 40
	t.set_color("font_color", "Label", Color.WHITE)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 12)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0))
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		t.set_stylebox(state, "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color.WHITE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.85))
	t.set_color("font_outline_color", "Button", INK)
	t.set_constant("outline_size", "Button", 12)
	t.set_constant("h_separation", "Button", 12)
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_stylebox("panel", "Panel", panel_box())
	_theme = t
	return t


# ---------------------------------------------------------------- style boxes

static func box(bg: Color, radius: int = 28, edge := Color.TRANSPARENT, edge_bottom: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.corner_detail = 10
	s.anti_aliasing = true
	if edge_bottom > 0:
		s.border_color = edge
		s.border_width_bottom = edge_bottom
	return s


static func panel_box(bg := PAPER, radius: int = 46) -> StyleBoxFlat:
	var s := box(bg, radius, PAPER_DARK, 12)
	s.shadow_color = Color(0, 0, 0, 0.28)
	s.shadow_size = 22
	s.shadow_offset = Vector2(0, 10)
	s.set_content_margin_all(36)
	return s


static func outline_box(bg: Color, radius: int, ink_width: int = 6, edge_bottom: int = 0, edge := INK) -> StyleBoxFlat:
	var s := box(bg, radius)
	s.border_color = INK
	s.set_border_width_all(ink_width)
	if edge_bottom > 0:
		s.border_width_bottom = edge_bottom
		s.border_color = edge
	return s


static func button_box(color_name: String, pressed: bool, radius: int = 34) -> StyleBoxFlat:
	var c: Array = COLORS.get(color_name, COLORS["green"])
	var face: Color = c[0]
	var edge: Color = c[1]
	var s := StyleBoxFlat.new()
	s.bg_color = face
	s.border_color = edge
	s.border_width_bottom = 5 if pressed else 13
	s.set_corner_radius_all(radius)
	s.corner_detail = 10
	s.content_margin_left = 30
	s.content_margin_right = 30
	s.content_margin_top = 18 if pressed else 10
	s.content_margin_bottom = 10
	s.expand_margin_top = -8 if pressed else 0
	s.shadow_color = Color(0, 0, 0, 0.22)
	s.shadow_size = 6 if pressed else 10
	s.shadow_offset = Vector2(0, 4 if pressed else 8)
	return s


static func style_button(b: Button, color_name: String, radius: int = 34) -> void:
	var normal := button_box(color_name, false, radius)
	var pressed := button_box(color_name, true, radius)
	var dis := button_box("grey", false, radius)
	for st in [normal, pressed, dis]:
		st.content_margin_left += float(b.get_meta("icon_room", 0.0))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", dis)
	# White text does not read on a white button.
	var dark := color_name == "white"
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, TEXT if dark else Color.WHITE)
	b.add_theme_constant_override("outline_size", 0 if dark else 12)


# ---------------------------------------------------------------- widgets

const BUTTON_ICON_GAP := 12.0

static func label(text: String, size: int = 40, color := Color.WHITE, outline: int = 12, weight: int = 700) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", outline)
	if weight != 700:
		l.add_theme_font_override("font", font(weight))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Dark-on-paper text (no outline) for panel bodies.
static func text(t: String, size: int = 34, color := TEXT, weight: int = 600) -> Label:
	var l := label(t, size, color, 0, weight)
	return l


static func icon(name: String, size: int = 64, px: int = 0) -> TextureRect:
	var r := TextureRect.new()
	r.texture = Icons.tex(name, px if px > 0 else int(size * 1.5))
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func button(t: String, color_name := "green", font_size: int = 46, min_size := Vector2(0, 112), icon_name := "") -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_font_override("font", font(800))
	set_button_icon(b, icon_name, int(font_size * 1.2))
	style_button(b, color_name)
	if icon_name != "":
		b.draw.connect(_draw_button_icon.bind(b))
	add_press_feedback(b)
	return b


## The icon of a button with text. Button would put it at the far edge of a wide button; this one
## stands right before the text. Takes effect with the next style_button().
static func set_button_icon(b: Button, icon_name: String, width: int) -> void:
	b.set_meta("icon_name", icon_name)
	b.set_meta("icon_width", width)
	b.set_meta("icon_room", width + BUTTON_ICON_GAP if icon_name != "" else 0.0)


static func _draw_button_icon(b: Button) -> void:
	var icon_name: String = b.get_meta("icon_name", "")
	if icon_name == "":
		return
	var w: float = b.get_meta("icon_width")
	var st := b.get_theme_stylebox("pressed" if b.get_draw_mode() == BaseButton.DRAW_PRESSED else "normal")
	var text_w := b.get_theme_font("font").get_string_size(b.atr(b.text), HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
	var from := Vector2(st.content_margin_left, st.content_margin_top)
	var room := b.size - from - Vector2(st.content_margin_right, st.content_margin_bottom)
	var x := from.x + maxf(0.0, (room.x - text_w) * 0.5) - BUTTON_ICON_GAP - w
	b.draw_texture_rect(Icons.tex(icon_name, 72), Rect2(x, from.y + (room.y - w) * 0.5, w, w), false)


## Text over a thin bar; the line is higher than the bar, so it has to grow both ways to be centered.
static func bar_label(text: String, size: int = 28) -> Label:
	var l := label(text, size, Color.WHITE, 9, 800)
	l.grow_vertical = Control.GROW_DIRECTION_BOTH
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## Round icon-only button (HUD side buttons).
static func round_button(icon_name: String, color_name := "orange", diameter: int = 128) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(diameter, diameter)
	style_button(b, color_name, diameter / 2)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = b.get_theme_stylebox(st)
		sb.set_content_margin_all(0)
	b.icon = Icons.tex(icon_name, 112)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", int(diameter * 0.62))
	add_press_feedback(b)
	return b


static func add_press_feedback(b: Control) -> void:
	b.resized.connect(func(): b.pivot_offset = b.size * 0.5)
	if b is BaseButton:
		var bb := b as BaseButton
		bb.button_down.connect(func():
			var tw := b.create_tween()
			tw.tween_property(b, "scale", Vector2(0.93, 0.93), 0.06)
		)
		bb.button_up.connect(func():
			var tw := b.create_tween()
			tw.tween_property(b, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		)
		bb.pressed.connect(func():
			var sfx := b.get_node_or_null("/root/Sfx")
			if sfx:
				sfx.play("click", 1.0, -3.0)
			var game := b.get_node_or_null("/root/Game")
			if game:
				game.vibrate(10)
		)


## Scale "pop" used for counters and badges.
static func pop(c: Control, amount: float = 1.18, time: float = 0.28) -> void:
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE * amount, time * 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2.ONE, time * 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Whether numbers are written the English way, 1,250.5, instead of 1.250,5.
static func _english_numbers() -> bool:
	return TranslationServer.get_locale().begins_with("en")


## The full number with separators between the thousands.
static func grouped(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = ("," if _english_numbers() else ".") + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out


static func short_number(v: int) -> String:
	var a := absi(v)
	if a < 10_000:
		return grouped(v)
	var english := _english_numbers()
	var units := ["K", "M", "B" if english else "Mr", "T"]
	var n := a / 1000.0
	var u := 0
	while n >= 999.95 and u < units.size() - 1:
		n /= 1000.0
		u += 1
	# Three or four digits are enough to compare prices.
	var s := ("%.2f" % n).trim_suffix("0").trim_suffix(".0") if u > 0 and n < 99.995 else ("%.1f" % n).trim_suffix(".0")
	return ("-" if v < 0 else "") + (s if english else s.replace(".", ",")) + units[u]


static func time_text(seconds: float) -> String:
	var s := maxi(0, ceili(seconds))
	return "%d:%02d" % [s / 60, s % 60]


static func chip_box(face: Color, edge: Color) -> StyleBoxFlat:
	var st := box(face, 32, edge, 7)
	st.content_margin_left = 14
	st.content_margin_right = 22
	st.content_margin_top = 2
	st.content_margin_bottom = 7
	return st


## Small rounded chip with an icon and a value ("x7", "0:42").
static func chip(icon_name: String, face: Color, edge: Color, font_size: int = 36) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", chip_box(face, edge))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(icon(icon_name, 48, 80))
	var l := label("", font_size, Color.WHITE, 10, 800)
	h.add_child(l)
	p.add_child(h)
	return [p, l]


## Side margins of the screen that phones cover with a notch or a home bar: (top, bottom) in UI units.
static func safe_insets(view: Vector2) -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	var screen := Vector2(DisplayServer.screen_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if screen.y <= 0.0 or safe.size.y <= 0.0:
		return Vector2.ZERO
	var k := view.y / screen.y
	return Vector2(maxf(0.0, safe.position.y) * k, maxf(0.0, screen.y - safe.end.y) * k)


# ---------------------------------------------------------------- custom controls

## Striped shop awning with a scalloped edge: the signature of every panel and of the screen top.
class Awning extends Control:
	const CREAM := Color("fff8ec")
	static var main_color := Color("e8604c")  # follows the branch (set by the HUD)
	var stripe := 72.0  # wished stripe width; adjusted so that whole stripes fit
	var bar := 0.0  # height of the solid rail on top

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		var n := maxi(3, roundi(size.x / stripe))
		if n % 2 == 0:
			n += 1  # the same color at both ends
		var w := size.x / n
		var r := w * 0.5
		var straight := maxf(0.0, size.y - r)
		for i in n:
			draw_circle(Vector2(w * (i + 0.5), straight + 7.0), r, Color(0.17, 0.11, 0.09, 0.2), true, -1.0, true)
		for i in n:
			var c := main_color if i % 2 == 0 else CREAM
			draw_circle(Vector2(w * (i + 0.5), straight), r - 0.5, c.darkened(0.12), true, -1.0, true)
			draw_circle(Vector2(w * (i + 0.5), straight - 6.0), r - 0.5, c, true, -1.0, true)
			draw_rect(Rect2(w * i, 0, w + 0.5, straight), c)
		if bar > 0.0:
			draw_rect(Rect2(0, 0, size.x, bar), main_color.darkened(0.28))
			draw_rect(Rect2(0, bar, size.x, 5.0), Color(0, 0, 0, 0.12))


## Rounded progress bar with an ink outline and a glossy fill.
class Bar extends Control:
	var ratio := 0.0:
		set(v):
			ratio = clampf(v, 0.0, 1.0)
			queue_redraw()
	var fill_color := Color("7be05f")
	var back_color := Color(0, 0, 0, 0.35)
	var ink := true

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var rad := int(size.y * 0.5)
		var back := StyleBoxFlat.new()
		back.bg_color = back_color
		back.set_corner_radius_all(rad)
		back.corner_detail = 8
		if ink:
			back.border_color = Color("2b1d16")
			back.set_border_width_all(5)
		draw_style_box(back, r)
		if ratio <= 0.0:
			return
		var inset := 5.0 if ink else 0.0
		var inner := r.grow(-inset)
		var w := maxf(inner.size.y, inner.size.x * ratio)
		var fr := Rect2(inner.position, Vector2(w, inner.size.y))
		var fill := StyleBoxFlat.new()
		fill.bg_color = fill_color
		fill.set_corner_radius_all(int(inner.size.y * 0.5))
		fill.corner_detail = 8
		draw_style_box(fill, fr)
		var gloss := StyleBoxFlat.new()
		gloss.bg_color = Color(1, 1, 1, 0.35)
		gloss.set_corner_radius_all(int(inner.size.y * 0.25))
		var gr := Rect2(fr.position + Vector2(inner.size.y * 0.3, inner.size.y * 0.14), Vector2(maxf(0.0, fr.size.x - inner.size.y * 0.6), inner.size.y * 0.24))
		if gr.size.x > 2.0:
			draw_style_box(gloss, gr)


## Animated on/off switch.
class Switch extends Control:
	signal toggled(on: bool)
	var on := true
	var knob := 1.0:
		set(v):
			knob = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(150, 78)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func set_on(v: bool, animate := true) -> void:
		on = v
		if animate:
			var tw := create_tween()
			tw.tween_property(self, "knob", 1.0 if on else 0.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			knob = 1.0 if on else 0.0

	func _gui_input(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
				or (e is InputEventScreenTouch and e.pressed):
			set_on(not on)
			toggled.emit(on)
			accept_event()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var track := StyleBoxFlat.new()
		track.bg_color = Color("5fd453").lerp(Color("c4ccd4"), clampf(1.0 - knob, 0.0, 1.0))
		track.set_corner_radius_all(int(size.y * 0.5))
		track.border_color = Color("2b1d16")
		track.set_border_width_all(5)
		track.corner_detail = 10
		draw_style_box(track, r)
		var kr := size.y * 0.5 - 10.0
		var x := lerpf(size.y * 0.5, size.x - size.y * 0.5, knob)
		draw_circle(Vector2(x, size.y * 0.5 + 3), kr, Color(0, 0, 0, 0.2))
		draw_circle(Vector2(x, size.y * 0.5), kr, Color.WHITE)
		draw_arc(Vector2(x, size.y * 0.5), kr, 0, TAU, 32, Color("2b1d16"), 4.0, true)
