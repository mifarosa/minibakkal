extends Control
## One-thumb control for the whole screen: drag anywhere to walk with a floating joystick,
## tap somewhere to be walked there. HUD buttons relay drags, so a thumb resting on a button
## can still steer.

signal moved_first
signal tapped(pos: Vector2)  # a short press without dragging

const RADIUS := 112.0
const KNOB := 54.0
const DEAD_ZONE := 0.12  # of the radius
const FULL_AT := 0.62  # part of the radius that already gives full speed
const TAP_SLOP := 30.0  # a press that moves less than this is a tap
const TAP_TIME := 350  # msec

var enabled := true
var _active := false
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO
var _press_pos := Vector2.ZERO
var _press_msec := 0
var _dragged := false
var _alpha := 0.0
var _announced := false
var _relay_from: Control = null  # control whose press may still turn into a drag


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_begin(e.position)
		else:
			_end(e.position)
	elif e is InputEventMouseMotion and _active:
		_drag(e.position)


## Joystick deflection (0..1 of the radius) to walking speed (0..1). Full speed comes early so the
## thumb never has to stretch.
static func response(deflection: float) -> float:
	return clampf((deflection - DEAD_ZONE) / (FULL_AT - DEAD_ZONE), 0.0, 1.0)


func _begin(pos: Vector2) -> void:
	if not enabled:
		return
	_active = true
	_dragged = false
	_origin = pos
	_knob = pos
	_press_pos = pos
	_press_msec = Time.get_ticks_msec()
	queue_redraw()


func _drag(pos: Vector2) -> void:
	_knob = pos
	if not _dragged and pos.distance_to(_press_pos) > TAP_SLOP:
		_dragged = true
	var d := _knob - _origin
	if d.length() > RADIUS:
		_origin = _knob - d.normalized() * RADIUS
	d = (_knob - _origin) / RADIUS
	Game.move_vec = d.normalized() * response(d.length()) if _dragged else Vector2.ZERO
	if not _announced and _dragged:
		_announced = true
		moved_first.emit()
	queue_redraw()


func _end(pos: Vector2) -> void:
	var tap := _active and not _dragged and Time.get_ticks_msec() - _press_msec <= TAP_TIME
	_release()
	if tap:
		tapped.emit(pos)


func _release() -> void:
	_active = false
	Game.move_vec = Vector2.ZERO
	queue_redraw()


func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		_relay_from = null
		_release()


## Lets a press on `c` become a joystick drag. `on_tap` runs for a press that stays put; leave it
## empty for buttons, which report their own presses.
func relay(c: Control, on_tap := Callable()) -> void:
	c.gui_input.connect(_on_relayed.bind(c, on_tap))


func _on_relayed(e: InputEvent, c: Control, on_tap: Callable) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_relay_from = c
			_press_pos = c.get_global_transform() * e.position
		else:
			var was_drag := _active
			var was_press := _relay_from == c
			_relay_from = null
			if was_drag:
				_release()
			elif was_press and on_tap.is_valid():
				on_tap.call()
	elif e is InputEventMouseMotion:
		var pos: Vector2 = c.get_global_transform() * e.position
		if _active:
			_drag(pos)
		elif _relay_from == c and enabled and pos.distance_to(_press_pos) > TAP_SLOP:
			_begin(_press_pos)
			_drag(pos)
			if c is BaseButton:
				# Toggling `disabled` is how a button forgets the press it is holding.
				c.disabled = true
				c.disabled = false
				c.button_up.emit()


func _process(delta: float) -> void:
	var target := 1.0 if _active and _dragged else 0.0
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
	draw_circle(knob + Vector2(-15, -17), KNOB * 0.28, Color(1, 1, 1, 0.9 * a))
