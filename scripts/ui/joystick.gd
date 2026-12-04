extends Control
## Floating joystick: appears under the finger and follows it when dragged past the rim.

signal moved_first

const RADIUS := 125.0
const KNOB := 58.0

var enabled := true
var _active := false
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO
var _alpha := 0.0
var _announced := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(e: InputEvent) -> void:
	if not enabled:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_active = true
			_origin = e.position
			_knob = e.position
		else:
			_release()
		queue_redraw()
	elif e is InputEventMouseMotion and _active:
		_knob = e.position
		var d := _knob - _origin
		if d.length() > RADIUS:
			_origin = _knob - d.normalized() * RADIUS
		var v := (_knob - _origin) / RADIUS
		Game.move_vec = v if v.length() > 0.12 else Vector2.ZERO
		if not _announced and v.length() > 0.5:
			_announced = true
			moved_first.emit()
		queue_redraw()


func _release() -> void:
	_active = false
	Game.move_vec = Vector2.ZERO


func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		_release()
		queue_redraw()


func _process(delta: float) -> void:
	var target := 1.0 if _active else 0.0
	if _alpha != target:
		_alpha = move_toward(_alpha, target, delta * 8.0)
		queue_redraw()


func _draw() -> void:
	if _alpha <= 0.0:
		return
	var a := _alpha
	var knob := _origin + (_knob - _origin).limit_length(RADIUS)
	draw_circle(_origin, RADIUS + 6.0, Color(0.17, 0.11, 0.09, 0.18 * a))
	draw_circle(_origin, RADIUS, Color(1, 1, 1, 0.22 * a))
	draw_arc(_origin, RADIUS, 0.0, TAU, 64, Color(1, 1, 1, 0.75 * a), 6.0, true)
	draw_circle(knob + Vector2(0, 7), KNOB, Color(0, 0, 0, 0.22 * a))
	draw_circle(knob, KNOB, Color(1, 1, 1, 0.95 * a))
	draw_arc(knob, KNOB, 0.0, TAU, 48, Color(0.17, 0.11, 0.09, 0.85 * a), 5.0, true)
	draw_circle(knob + Vector2(-16, -18), KNOB * 0.28, Color(1, 1, 1, 0.9 * a))
