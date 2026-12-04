extends Control
## Base for popup panels: dims the game, pops a paper card in and out.

const UI := preload("res://scripts/ui/ui_kit.gd")
const Icons := preload("res://scripts/ui/icons.gd")

signal closed

var card: PanelContainer
var body: VBoxContainer
var dim: ColorRect
var sheet := false  # bottom sheet instead of a centered card
var card_width := 900.0
var closable := true
var _closing := false
var _placing := false
var _place_queued := false
var _slide := 0.0  # bottom sheet slide-in offset: 1 = hidden below the screen, 0 = shown


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	dim = ColorRect.new()
	dim.color = Color(0.08, 0.05, 0.04, 0.0)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_dim_input)
	add_child(dim)
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_style())
	add_child(card)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	card.add_child(body)
	_build()
	# Wrapped labels only know their height after a layout pass, so re-fit whenever it changes.
	card.minimum_size_changed.connect(_queue_place)
	resized.connect(_queue_place)
	_place()
	_queue_place()
	_open_anim()


func _card_style() -> StyleBoxFlat:
	var s := UI.panel_box()
	if sheet:
		s.corner_radius_bottom_left = 0
		s.corner_radius_bottom_right = 0
		s.border_width_bottom = 0
		s.content_margin_bottom = 60
	return s


## Override to fill `body`.
func _build() -> void:
	pass


func _queue_place() -> void:
	if not _place_queued:
		_place_queued = true
		_place.call_deferred()


func _place() -> void:
	_place_queued = false
	# Resizing the card emits signals that lead back here; guard against re-entering.
	if _placing:
		return
	_placing = true
	var w := minf(card_width, size.x - (0.0 if sheet else 40.0))
	card.custom_minimum_size.x = w
	card.reset_size()
	card.pivot_offset = card.size * 0.5
	_apply_position()
	_placing = false


func _apply_position() -> void:
	if sheet:
		var y := size.y - card.size.y + 10.0 + _slide * (card.size.y + 40.0)
		card.position = Vector2((size.x - card.size.x) * 0.5, y)
	else:
		card.position = (size - card.size) * 0.5 + Vector2(0, -40)


func _set_slide(v: float) -> void:
	_slide = v
	_apply_position()


func _open_anim() -> void:
	var tw := create_tween()
	tw.tween_property(dim, "color:a", 0.55, 0.2)
	if sheet:
		_set_slide(1.0)
		tw.parallel().tween_method(_set_slide, 1.0, 0.0, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		card.scale = Vector2(0.6, 0.6)
		card.modulate.a = 0.0
		tw.parallel().tween_property(card, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(card, "modulate:a", 1.0, 0.15)
	Sfx.play("whoosh", 1.1, -8.0)


func close() -> void:
	if _closing:
		return
	_closing = true
	var tw := create_tween()
	tw.tween_property(dim, "color:a", 0.0, 0.18)
	if sheet:
		tw.parallel().tween_method(_set_slide, _slide, 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		tw.parallel().tween_property(card, "scale", Vector2(0.7, 0.7), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(card, "modulate:a", 0.0, 0.18)
	tw.tween_callback(func():
		closed.emit()
		queue_free()
	)


func _on_dim_input(e: InputEvent) -> void:
	if closable and e is InputEventMouseButton and e.pressed:
		close()


## Title row with an optional close button.
func header(title_key: String, with_close: bool = true) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var t := UI.label(title_key, 64, UI.TEXT, 0, 800)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t)
	if with_close:
		var x := UI.round_button("close", "red", 96)
		x.pressed.connect(close)
		row.add_child(x)
	body.add_child(row)
	return row
