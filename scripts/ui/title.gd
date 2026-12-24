extends Control
## Title screen: animated logo with sun rays over the live shop. The first start asks which hand
## holds the phone (that tap also starts the game); later it is just "tap to start".

const UI := preload("res://scripts/ui/ui_kit.gd")
const Icons := preload("res://scripts/ui/icons.gd")

signal started

var _logo: Control
var _rays: Control
var _cart: Control
var _tap_row: CenterContainer
var _tap: PanelContainer
var _hand: TextureRect
var _picker: Control  # first start only
var _done := false
var _t := 0.0


## Slowly turning sunburst drawn behind the logo.
class Rays extends Control:
	const COUNT := 16
	var spin := 0.0
	var color := Color(1.0, 0.94, 0.62, 0.26)

	func _process(delta: float) -> void:
		spin += delta * 0.12
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := size.x * 0.5
		var clear := Color(color.r, color.g, color.b, 0.0)
		for i in COUNT:
			var a0 := spin + TAU * i / COUNT
			var a1 := a0 + TAU / COUNT * 0.5
			var pts := PackedVector2Array([c, c + Vector2.from_angle(a0) * r, c + Vector2.from_angle(a1) * r])
			draw_polygon(pts, PackedColorArray([color, clear, clear]))


func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var vs := get_viewport_rect().size
	# Soft vignette so the logo and text read well over the world.
	var shade := TextureRect.new()
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.42, 0.68, 1.0])
	g.colors = PackedColorArray([Color(0.1, 0.05, 0.02, 0.5), Color(0.1, 0.05, 0.02, 0.0), Color(0.1, 0.05, 0.02, 0.0), Color(0.1, 0.05, 0.02, 0.55)])
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 256
	shade.texture = gt
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var logo_center := Vector2(vs.x * 0.5, vs.y * 0.23)
	_rays = Rays.new()
	_rays.size = Vector2(1600, 1600)
	_rays.position = logo_center - _rays.size * 0.5
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rays.modulate.a = 0.0
	add_child(_rays)
	_logo = Control.new()
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.position = logo_center
	add_child(_logo)
	_cart = UI.icon("cart", 170, 240)
	_cart.position = Vector2(-330, -290)
	_cart.pivot_offset = Vector2(85, 150)
	_cart.rotation = -0.14
	_logo.add_child(_cart)
	_logo.add_child(_logo_word("MİNİ", 150, Color.WHITE, Vector2(10, -95), -0.05))
	_logo.add_child(_logo_word("BAKKAL", 210, Color("ffc22e"), Vector2(0, 85), -0.035))
	_logo.add_child(_tagline(Vector2(0, 275)))
	# "Tap to start" pill with a tapping hand.
	_tap_row = CenterContainer.new()
	_tap_row.size = Vector2(vs.x, 200)
	_tap_row.position = Vector2(0, vs.y * 0.79)
	_tap_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tap_row)
	_tap = PanelContainer.new()
	var st := UI.box(UI.PAPER, 60, UI.INK, 8)
	st.content_margin_left = UI.EDGE
	st.content_margin_right = UI.EDGE + 12
	st.content_margin_top = UI.GAP
	st.content_margin_bottom = UI.GAP + 8
	st.shadow_color = Color(0, 0, 0, 0.3)
	st.shadow_size = 16
	st.shadow_offset = Vector2(0, 8)
	_tap.add_theme_stylebox_override("panel", st)
	_tap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UI.GAP)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tap.add_child(row)
	_hand = UI.icon("hand", 84, 128)
	_hand.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_hand)
	var l := UI.label("TAP_TO_START", 60, UI.TEXT, 0, 800)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	_tap_row.add_child(_tap)
	if not Game.settings["hand_chosen"]:
		_tap_row.visible = false
		_build_picker(vs)
	var ver := UI.label("v" + str(ProjectSettings.get_setting("application/config/version", "1.0")), 30, Color(1, 1, 1, 0.75), 8, 700)
	ver.size = Vector2(140, 40)
	ver.position = Vector2(vs.x - UI.EDGE, vs.y - UI.bottom_margin(vs)) - ver.size
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(ver)
	# Entrance.
	_logo.scale = Vector2(0.2, 0.2)
	_tap.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_logo, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_rays, "modulate:a", 1.0, 0.8)
	tw.tween_property(_tap, "modulate:a", 1.0, 0.3)
	if _picker:
		_picker.modulate.a = 0.0
		tw.parallel().tween_property(_picker, "modulate:a", 1.0, 0.3)


## Two big buttons, each on the side of its hand.
func _build_picker(vs: Vector2) -> void:
	_picker = Control.new()
	_picker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picker.position = Vector2(0, vs.y - UI.safe_insets(vs).y - 560.0)
	_picker.size = Vector2(vs.x, 520)
	add_child(_picker)
	var q := UI.label("PICK_HAND", 54, Color.WHITE, 18, 800)
	q.size = Vector2(vs.x, 80)
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_picker.add_child(q)
	var sub := UI.label("PICK_HAND_SUB", 36, Color.WHITE, 14, 700)
	sub.size = Vector2(vs.x, 60)
	sub.position.y = 80
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_picker.add_child(sub)
	var w := minf((vs.x - UI.EDGE * 2.0 - UI.GAP) * 0.5, 480.0)
	for hand in ["left", "right"]:
		var b := UI.button("", "orange" if hand == "left" else "green", 46, Vector2(w, 300))
		b.size = Vector2(w, 300)
		b.position = Vector2(vs.x * 0.5 - w - UI.GAP * 0.5 if hand == "left" else vs.x * 0.5 + UI.GAP * 0.5, 160)
		_picker.add_child(b)
		var ic := UI.icon("hand", 150, 220)
		ic.size = Vector2(150, 150)
		ic.position = Vector2((w - 150.0) * 0.5, 28)
		# The drawn hand is a right hand seen from the back: mirror it for the left.
		ic.flip_h = hand == "left"
		b.add_child(ic)
		var l := UI.label("HAND_%s_BIG" % hand.to_upper(), 50, Color.WHITE, 16, 800)
		l.size = Vector2(w, 80)
		l.position = Vector2(0, 194)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(l)
		b.pressed.connect(func():
			Game.settings["hand_chosen"] = true
			Game.set_setting("hand", hand)
			start()
		)


func _logo_word(text: String, size: int, color: Color, pos: Vector2, rot: float) -> Label:
	var l := UI.label(text, size, color, 44, 800)
	l.add_theme_font_override("font", UI.font(800))
	l.add_theme_color_override("font_shadow_color", Color(0.17, 0.11, 0.09, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 18)
	l.add_theme_constant_override("shadow_outline_size", 44)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(1000, size * 1.3)
	l.position = pos - Vector2(500, size * 0.65)
	l.pivot_offset = Vector2(500, size * 0.65)
	l.rotation = rot
	return l


func _tagline(pos: Vector2) -> Control:
	var holder := CenterContainer.new()
	holder.size = Vector2(1000, 110)
	holder.position = pos - Vector2(500, 55)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.pivot_offset = Vector2(500, 55)
	holder.rotation = -0.03
	var p := PanelContainer.new()
	var st := UI.box(Color("2fb59a"), 40, Color("1f6f60"), 8)
	st.content_margin_left = UI.EDGE
	st.content_margin_right = UI.EDGE
	st.content_margin_top = 12
	st.content_margin_bottom = 12 + 8
	p.add_theme_stylebox_override("panel", st)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(UI.label("TAGLINE", 44, Color.WHITE, 12, 800))
	holder.add_child(p)
	return holder


func _process(delta: float) -> void:
	_t += delta
	if _done:
		return
	var s := 1.0 + sin(_t * 4.0) * 0.045
	_tap.pivot_offset = _tap.size * 0.5
	_tap.scale = Vector2(s, s)
	_hand.position.y = absf(sin(_t * 4.0)) * -10.0 + 22.0
	_logo.rotation = sin(_t * 1.3) * 0.015
	_cart.rotation = -0.14 + sin(_t * 3.0) * 0.06
	_cart.position.y = -290.0 + absf(sin(_t * 3.0)) * -14.0


func _gui_input(e: InputEvent) -> void:
	if _done or _picker:
		return
	if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
		start()


func _unhandled_input(e: InputEvent) -> void:
	if not _done and not _picker and e is InputEventKey and e.pressed:
		start()


func start() -> void:
	if _done:
		return
	_done = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Sfx.play("whoosh", 1.0, -4.0)
	Sfx.play("click", 1.0, -6.0)
	var tw := create_tween()
	tw.tween_property(_tap, "scale", Vector2(1.15, 1.15), 0.08)
	tw.tween_property(_logo, "position:y", -500.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_tap, "modulate:a", 0.0, 0.2)
	if _picker:
		tw.parallel().tween_property(_picker, "modulate:a", 0.0, 0.2)
	tw.parallel().tween_property(_rays, "modulate:a", 0.0, 0.3)
	tw.parallel().tween_property(self, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func():
		started.emit()
		queue_free()
	)
