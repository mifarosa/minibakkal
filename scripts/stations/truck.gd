extends "res://scripts/stations/station.gd"
## The shop's own delivery truck. Goods of any kind go on its bed; full, or left alone for a while,
## it drives across the city and comes back with the money, minus the fuel.

const Bubble := preload("res://scripts/core/bubble.gd")

enum S { PARKED, LEAVING, AWAY, RETURNING }

const LEAVE_AFTER := 9.0  # seconds without new goods until a partly loaded truck leaves
const LEAVE_MIN := 4  # goods worth a trip
const SPEED := 9.0
# World points; the truck stands with its bed toward the entrance and drives off to the right.
const ROUTE_OUT := [Vector3(19.4, 0, 4.3), Vector3(21.2, 0, 8.2), Vector3(25.0, 0, 11.45), Vector3(50, 0, 11.45)]
const ROUTE_IN := [Vector3(-26, 0, 11.45), Vector3(9.6, 0, 11.45), Vector3(13.4, 0, 8.4), Vector3(14.9, 0, 5.0)]

var state := S.PARKED
var stack: ItemStack
var body: Node3D
var _model: MeshInstance3D
var _badge: Node3D
var _label: Label3D
var _icon: Sprite3D
var _bubble: Bubble
var _zone_nodes: Array[Node3D] = []
var _tick := 0.0
var _still := 0.0  # since the last goods were loaded
var _away := 0.0
var _t := 0.0


func footprint() -> Rect2:
	return Rect2(-0.8, -1.65, 1.6, 3.3)


func _ready() -> void:
	rotation.y = PI / 2  # front toward +X
	Game.biz.person(id)
	body = Node3D.new()
	add_child(body)
	_model = Models.make("truck")
	body.add_child(_model)
	stack = ItemStack.new()
	stack.layout = ItemStack.Layout.GRID
	stack.cols = 3
	stack.rows = 4
	stack.cell = Vector2(0.38, 0.42)
	stack.capacity = Game.biz.van_capacity()
	stack.position = Vector3(0, 0.62, -0.62)
	stack.changed.connect(_refresh_label)
	stack.landed.connect(func(_p): bump(_model, 0.03))
	body.add_child(stack)
	var before := get_child_count()
	add_zone("load", Rect2(-1.05, -3.5, 2.1, 1.75), Color("ffb347"), Icons.tex("van", 128))
	for i in range(before, get_child_count()):
		_zone_nodes.append(get_child(i))
	add_collider(footprint(), 1.4)
	_build_badge()
	_bubble = Bubble.new()
	add_child(_bubble)
	_refresh_label()
	Game.biz.person_changed.connect(_on_person_changed)
	if Game.biz.van_load > 0:  # the game was closed during a trip
		_set_away(4.0)


func _on_person_changed(who: String) -> void:
	if who == id:
		stack.capacity = maxi(stack.count(), Game.biz.van_capacity())
		_refresh_label()


func _build_badge() -> void:
	_badge = Node3D.new()
	_badge.position = Vector3(0, 2.3, -0.3)
	add_child(_badge)
	_icon = Sprite3D.new()
	_icon.texture = Icons.tex("van", 128)
	_icon.pixel_size = 0.75 / 128.0
	_icon.position = screen_right() * -0.5
	_icon.render_priority = 5
	_label = Label3D.new()
	_label.font = UI.font_3d(800)
	_label.font_size = 80
	_label.outline_size = 22
	_label.outline_modulate = UI.INK
	_label.pixel_size = 0.0068
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.position = screen_right() * 0.0
	_label.render_priority = 6
	_label.outline_render_priority = 5
	for n in [_icon, _label]:
		n.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		n.no_depth_test = true
		_badge.add_child(n)


func _refresh_label() -> void:
	if _label == null:
		return
	_label.text = "%d/%d" % [stack.count(), stack.capacity]
	_label.modulate = Color("ffd23f") if stack.is_full() else Color.WHITE


func is_waiting() -> bool:
	return state == S.PARKED


func space() -> int:
	return stack.space() if state == S.PARKED else 0


## Employees and the player load whatever they carry.
func put_from(from_stack) -> bool:
	if space() <= 0 or from_stack.is_empty():
		return false
	_still = 0.0
	return from_stack.give_to(stack, from_stack.top_product()) != ""


func _process(delta: float) -> void:
	_t += delta
	match state:
		S.PARKED:
			_load(delta)
		S.AWAY:
			_away -= delta
			if _away <= 0.0:
				_come_back()
		_:
			_model.position.y = absf(sin(_t * 13.0)) * 0.03


func _load(delta: float) -> void:
	var p = main.player
	var inside := player_in("load")
	var can: bool = inside and not p.stack.is_empty() and not stack.is_full()
	glow_zone("load", can, delta)
	_tick -= delta
	if can and _tick <= 0.0:
		_tick = 0.1
		if put_from(p.stack):
			Sfx.play("pop", 1.0 + 0.03 * stack.count(), -3.0)
			Game.vibrate(8)
	_still += delta
	var full := stack.is_full()
	if stack.count() >= LEAVE_MIN and not full and not inside and _still > LEAVE_AFTER - 4.0:
		_bubble.global_position = global_position + Vector3(0, 3.0, 0)
		_bubble.show_want("clock", 1, false)
	else:
		_bubble.hide_want()
	if (full and _still > 0.7) or (stack.count() >= LEAVE_MIN and not inside and _still > LEAVE_AFTER):
		_leave()


func _leave() -> void:
	state = S.LEAVING
	_bubble.hide_want()
	_show_place(false)
	var goods := []
	for e in stack.entries:
		goods.append(String(e.get_meta("p")))
	Game.biz.van_load = Game.biz.van_value(goods)
	Sfx.play("whoosh", 0.6, -6.0)
	main.fx.puff(to_global(Vector3(0, 0.3, -1.6)), Color(0.9, 0.9, 0.9), 8, 0.35)
	var pts: Array = [global_position]
	pts.append_array(ROUTE_OUT)
	_drive(pts, func():
		stack.clear_all()
		_set_away(Game.biz.van_trip_time())
		Game.save_game()
	)


func _set_away(seconds: float) -> void:
	state = S.AWAY
	_show_place(false)
	_away = seconds
	body.visible = false


func _come_back() -> void:
	state = S.RETURNING
	body.visible = true
	var pts: Array = ROUTE_IN.duplicate()
	pts.append(global_position)
	_drive(pts, _arrived)


func _arrived() -> void:
	state = S.PARKED
	_still = 0.0
	body.position = Vector3.ZERO
	body.rotation = Vector3.ZERO
	_model.position.y = 0.0
	_show_place(true)
	var pay: int = Game.biz.van_load
	Game.biz.van_load = 0
	if pay <= 0:
		return
	var fuel: int = Game.biz.fuel_cost()
	Game.stats["deliveries"] = int(Game.stats.get("deliveries", 0)) + 1
	Game.add_money(pay, "delivery")
	Game.spend(mini(fuel, Game.money), "fuel")
	Game.add_xp(4)
	Game.quest_event("delivery", "", 1)
	var top := global_position + Vector3(0, 2.6, 0)
	main.fx.float_text(top + Vector3(0, 0.6, 0), "+%s" % UI.short_number(pay), Color("8af07a"), 96, 1.5, 1.0)
	main.fx.float_text(top + Vector3(0, -0.3, 0), "-%s %s" % [UI.short_number(fuel), tr("L_FUEL")], Color("ffb3a7"), 60, 1.3, 1.2)
	main.coin_burst(top, clampi(pay / 25, 5, 14))
	Sfx.play("cash", 1.0, -1.0)
	Game.save_game()


func _show_place(on: bool) -> void:
	_badge.visible = on
	for n in _zone_nodes:
		n.visible = on


## Drives the body through world points on a smooth curve; the station itself stays where it is.
func _drive(points: Array, on_done: Callable) -> void:
	var curve := Curve3D.new()
	for i in points.size():
		var tangent := Vector3.ZERO
		if i > 0 and i < points.size() - 1:
			tangent = (points[i + 1] - points[i - 1]).limit_length(4.0) * 0.35
		curve.add_point(points[i], -tangent, tangent)
	if state == S.RETURNING:
		# Swing into the parking spot from behind instead of sliding sideways.
		curve.set_point_in(points.size() - 1, Vector3(-2.0, 0, 0.3))
	var length := curve.get_baked_length()
	var place := func(d: float):
		var p := curve.sample_baked(d)
		var ahead := curve.sample_baked(minf(d + 0.4, length))
		body.global_position = p
		var dir := ahead - p
		if dir.length() > 0.05:
			body.global_rotation.y = lerp_angle(body.global_rotation.y, atan2(dir.x, dir.z), 0.25)
	if state == S.RETURNING:
		body.global_rotation.y = PI / 2
	var tw := body.create_tween()
	tw.tween_method(place, 0.0, length, length / SPEED).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN if state == S.LEAVING else Tween.EASE_OUT)
	tw.tween_callback(on_done)


func access_point() -> Vector3:
	return zone_center("load")


## Goods on the bed as text, for the save.
func save_items() -> String:
	var items := []
	if state == S.PARKED:
		for e in stack.entries:
			items.append(String(e.get_meta("p")))
	return ",".join(items)


func load_items(text: String) -> void:
	for p in text.split(",", false):
		if Content.PRODUCTS.has(p) and not stack.is_full():
			stack.spawn_silent(p)
