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


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	dim = ColorRect.new()
	dim.color = Color(0.08, 0.05, 0.04, 0.0)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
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
	card.resized.connect(_place)
	resized.connect(_place)
	_place()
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


func _place() -> void:
	var w := minf(card_width, size.x - 40.0)
	card.size = Vector2(w, 0)
	card.reset_size()
	card.size.x = w
	if sheet:
		card.position = Vector2((size.x - w) * 0.5, size.y - card.size.y + 10.0)
	else:
		card.position = (size - card.size) * 0.5 + Vector2(0, -40)
	card.pivot_offset = card.size * 0.5


func _open_anim() -> void:
	var tw := create_tween()
	tw.tween_property(dim, "color:a", 0.55, 0.2)
	if sheet:
		card.position.y = size.y
		tw.parallel().tween_property(card, "position:y", size.y - card.size.y + 10.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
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
		tw.parallel().tween_property(card, "position:y", size.y + 40.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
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
