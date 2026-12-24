extends Control
## Base for popup panels: a paper sheet under a striped awning that slides up from the bottom, so
## every button is within reach of the thumb. Tap outside, swipe down or press the close button.

const UI := preload("res://scripts/ui/ui_kit.gd")
const Icons := preload("res://scripts/ui/icons.gd")

const AWNING_H := 92.0
const SWIPE_CLOSE := 170.0  # drag distance that closes the sheet

signal closed

var card: PanelContainer
var body: VBoxContainer
var dim: ColorRect
var awning: UI.Awning
var card_width := 1080.0
var closable := true
var _closing := false
var _placing := false
var _place_queued := false
var _slide := 0.0  # 1 = hidden below the screen, 0 = shown
var _drag_from := -1.0  # finger y where a swipe on the sheet began, or -1
var _drag := 0.0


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
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(_on_card_input)
	add_child(card)
	awning = UI.Awning.new()
	awning.bar = 16.0
	awning.stripe = 78.0
	awning.size.y = AWNING_H
	add_child(awning)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", UI.SECTION)
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(body)
	_build()
	# Wrapped labels only know their height after a layout pass, so re-fit whenever it changes.
	card.minimum_size_changed.connect(_queue_place)
	resized.connect(_queue_place)
	_place()
	_queue_place()
	_open_anim()


func _card_style() -> StyleBoxFlat:
	var s := UI.box(UI.PAPER, 0)
	s.shadow_color = Color(0, 0, 0, 0.28)
	s.shadow_size = 22
	s.content_margin_left = UI.EDGE
	s.content_margin_right = UI.EDGE
	s.content_margin_top = AWNING_H + UI.GAP
	s.content_margin_bottom = UI.bottom_margin(get_viewport_rect().size)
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
	card.custom_minimum_size.x = minf(card_width, size.x)
	card.reset_size()
	awning.size = Vector2(card.size.x + 24.0, AWNING_H)
	_apply_position()
	_placing = false


func _apply_position() -> void:
	var y := size.y - card.size.y + _slide * (card.size.y + 60.0) + _drag
	card.position = Vector2((size.x - card.size.x) * 0.5, y)
	awning.position = Vector2(card.position.x - 12.0, y - 8.0)


func _set_slide(v: float) -> void:
	_slide = maxf(v, 0.0)
	_apply_position()


func _set_drag(v: float) -> void:
	_drag = v
	_apply_position()


func _open_anim() -> void:
	_set_slide(1.0)
	var tw := create_tween()
	tw.tween_property(dim, "color:a", 0.5, 0.2)
	tw.parallel().tween_method(_set_slide, 1.0, 0.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	Sfx.play("whoosh", 1.1, -8.0)


func close() -> void:
	if _closing:
		return
	_closing = true
	var tw := create_tween()
	tw.tween_property(dim, "color:a", 0.0, 0.18)
	tw.parallel().tween_method(_set_slide, _slide, 1.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		closed.emit()
		queue_free()
	)


## Pulling the sheet down follows the finger; far enough closes it.
func _on_card_input(e: InputEvent) -> void:
	if not closable or _closing:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_drag_from = e.global_position.y
		elif _drag_from >= 0.0:
			_drag_from = -1.0
			if _drag > SWIPE_CLOSE:
				close()
			else:
				create_tween().tween_method(_set_drag, _drag, 0.0, 0.15)
	elif e is InputEventMouseMotion and _drag_from >= 0.0:
		_set_drag(maxf(0.0, e.global_position.y - _drag_from))


func _on_dim_input(e: InputEvent) -> void:
	if closable and e is InputEventMouseButton and e.pressed:
		close()


## Centered title of the sheet.
func header(title_key: String) -> void:
	var t := UI.label(title_key, 64, UI.TEXT, 0, 800)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(t)


## Wide close button at the very bottom, right under the thumb.
func footer_close(text_key := "CLOSE") -> Button:
	var b := UI.button(text_key, "orange", 46, Vector2(0, 112))
	b.pressed.connect(close)
	body.add_child(b)
	return b


## Puts the control that is tapped on the side of the playing hand.
func thumb_side(row: HBoxContainer, control: Control) -> void:
	if Game.left_handed():
		row.move_child(control, 0)
