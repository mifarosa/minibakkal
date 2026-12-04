extends Control
## Title screen: logo over the live shop, "tap to start".

const UI := preload("res://scripts/ui/ui_kit.gd")
const Icons := preload("res://scripts/ui/icons.gd")

signal started

var _logo: Control
var _tap: Label
var _done := false
var _t := 0.0


func _ready() -> void:
	theme = UI.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var vs := get_viewport_rect().size
	# Soft vignette so the logo and text read well over the world.
	var shade := TextureRect.new()
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 0.65, 1.0])
	g.colors = PackedColorArray([Color(0.1, 0.05, 0.02, 0.55), Color(0.1, 0.05, 0.02, 0.0), Color(0.1, 0.05, 0.02, 0.0), Color(0.1, 0.05, 0.02, 0.6)])
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 256
	shade.texture = gt
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_logo = Control.new()
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.position = Vector2(vs.x * 0.5, vs.y * 0.2)
	add_child(_logo)
	var cart := UI.icon("cart", 150, 220)
	cart.position = Vector2(-75, -230)
	cart.rotation = -0.12
	_logo.add_child(cart)
	var mini := _logo_word("MİNİ", 150, Color.WHITE, Vector2(0, -60), -0.06)
	var bakkal := _logo_word("BAKKAL", 196, Color("ffc22e"), Vector2(0, 110), -0.04)
	_logo.add_child(mini)
	_logo.add_child(bakkal)
	_tap = UI.label("TAP_TO_START", 56, Color.WHITE, 16, 800)
	_tap.size = Vector2(vs.x, 90)
	_tap.position = Vector2(0, vs.y * 0.8)
	_tap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tap.pivot_offset = Vector2(vs.x * 0.5, 45)
	add_child(_tap)
	_logo.scale = Vector2(0.2, 0.2)
	var tw := create_tween()
	tw.tween_property(_logo, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _logo_word(text: String, size: int, color: Color, pos: Vector2, rot: float) -> Label:
	var l := UI.label(text, size, color, 40, 800)
	l.add_theme_color_override("font_shadow_color", Color(0.17, 0.11, 0.09, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 16)
	l.add_theme_constant_override("shadow_outline_size", 40)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(1000, size * 1.3)
	l.position = pos - Vector2(500, size * 0.65)
	l.pivot_offset = Vector2(500, size * 0.65)
	l.rotation = rot
	return l


func _process(delta: float) -> void:
	_t += delta
	if not _done:
		var s := 1.0 + sin(_t * 4.0) * 0.06
		_tap.scale = Vector2(s, s)
		_logo.rotation = sin(_t * 1.3) * 0.015


func _gui_input(e: InputEvent) -> void:
	if _done:
		return
	if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
		start()


func _unhandled_input(e: InputEvent) -> void:
	if not _done and e is InputEventKey and e.pressed:
		start()


func start() -> void:
	if _done:
		return
	_done = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Sfx.play("whoosh", 1.0, -4.0)
	var tw := create_tween()
	tw.tween_property(_logo, "position:y", -400.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_tap, "modulate:a", 0.0, 0.2)
	tw.parallel().tween_property(self, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func():
		started.emit()
		queue_free()
	)
