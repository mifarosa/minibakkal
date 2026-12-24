extends "res://scripts/stations/station.gd"
## The delivery courier: rides in from the street, waits by the entrance with an order and leaves
## when it is filled or the time runs out. The order itself lives in Game.

const Person := preload("res://scripts/actors/person.gd")
const Bubble := preload("res://scripts/core/bubble.gd")

enum S { AWAY, ARRIVING, WAITING, LEAVING }

const ROAD_Z := 9.35  # the lane nearest to the shop, cars drive toward -X there
# Way in and out in world space. The last point of ROUTE_IN is the parking spot.
const ROUTE_IN := [Vector3(27, 0, ROAD_Z), Vector3(13.6, 0, ROAD_Z), Vector3(12.0, 0, 7.4), Vector3(11.6, 0, 4.6)]
const ROUTE_OUT := [Vector3(11.4, 0, 2.7), Vector3(12.2, 0, 4.8), Vector3(10.8, 0, 8.3), Vector3(6.0, 0, ROAD_Z), Vector3(-30, 0, ROAD_Z)]
const SPEED := 9.0

var state := S.AWAY
var next_in := 20.0  # seconds until the next courier comes
var scooter: Node3D
var _rider: Person
var _bubble: Bubble
var _box_top := Vector3(0, 1.25, -0.62)
var _tick := 0.0
var _t := 0.0
var _zone_nodes: Array[Node3D] = []


func footprint() -> Rect2:
	return Rect2(-0.75, -1.1, 1.5, 2.2)


func _ready() -> void:
	scooter = Node3D.new()
	add_child(scooter)
	scooter.add_child(Models.make("scooter"))
	_rider = Person.new()
	_rider.position = Vector3(0, 0.34, 0.02)
	scooter.add_child(_rider)
	_rider.build(Color("ff9a2e"), Color("e8604c"), "helmet", Color("e0ac69"), "", Color("3b4a6b"))
	_sit()
	_bubble = Bubble.new()
	add_child(_bubble)
	var before := get_child_count()
	add_zone("deliver", Rect2(0.95, -1.15, 1.9, 2.3), Color("ffb347"), Icons.tex("cart", 128))
	for i in range(before, get_child_count()):
		_zone_nodes.append(get_child(i))
	_show_zone(false)
	scooter.visible = false


## Riding pose: legs forward, hands on the handlebar.
func _sit() -> void:
	for leg in [_rider.leg_l, _rider.leg_r]:
		leg.rotation.x = -1.25
	for arm in [_rider.arm_l, _rider.arm_r]:
		arm.rotation.x = -1.15


func _show_zone(on: bool) -> void:
	for n in _zone_nodes:
		n.visible = on


func is_waiting() -> bool:
	return state == S.WAITING


func _process(delta: float) -> void:
	_t += delta
	match state:
		S.AWAY:
			if Game.orders_available():
				next_in -= delta
				if next_in <= 0.0:
					arrive()
		S.WAITING:
			_wait(delta)
	if state != S.AWAY:
		# The engine purrs; the whole scooter bounces a little.
		var rough := 0.012 if state == S.WAITING else 0.03
		scooter.get_child(0).position.y = absf(sin(_t * 17.0)) * rough


func arrive() -> void:
	if state != S.AWAY:
		return
	state = S.ARRIVING
	Game.start_order(Game.make_order())
	scooter.visible = true
	var pts: Array = ROUTE_IN.duplicate()
	pts.append(global_position)
	Sfx.play("whoosh", 0.7, -8.0)
	_ride(pts, func():
		state = S.WAITING
		_show_zone(true)
		if int(Game.stats.get("orders", 0)) == 0:
			main.hud.banner("ORDER_NEW", "orange", "FEATURE_ORDERS", "bolt")
		else:
			Game.toast.emit(tr("ORDER_NEW"), "bolt")
		Sfx.play("ding", 1.5, -2.0)
		Sfx.play("ding", 1.9, -4.0)
		main.fx.puff(global_position + Vector3(0, 0.2, 0), Color(0.95, 0.95, 0.95), 6, 0.3)
	)


func _leave(happy: bool) -> void:
	state = S.LEAVING
	_bubble.hide_want()
	_show_zone(false)
	next_in = randf_range(Content.ORDER_GAP.x, Content.ORDER_GAP.y)
	main.fx.emoji(global_position + Vector3(0, 2.9, 0), "love" if happy else "wait", 0.9)
	var pts: Array = [global_position]
	pts.append_array(ROUTE_OUT)
	_ride(pts, func():
		state = S.AWAY
		scooter.visible = false
	)


## Drives the scooter through the points on a smooth curve, facing where it goes.
func _ride(points: Array, on_done: Callable) -> void:
	var curve := Curve3D.new()
	for i in points.size():
		var tangent := Vector3.ZERO
		if i > 0 and i < points.size() - 1:
			tangent = (points[i + 1] - points[i - 1]).limit_length(3.0) * 0.4
		curve.add_point(points[i], -tangent, tangent)
	var length := curve.get_baked_length()
	var place := func(d: float):
		var p := curve.sample_baked(d)
		var ahead := curve.sample_baked(minf(d + 0.3, length))
		scooter.global_position = p
		if ahead.distance_to(p) > 0.05:
			var dir := ahead - p
			scooter.rotation.y = lerp_angle(scooter.rotation.y, atan2(dir.x, dir.z), 0.25)
	var start: Vector3 = points[1] - points[0]
	if scooter.global_position.distance_to(points[0]) > 1.0:
		scooter.rotation.y = atan2(start.x, start.z)
	var tw := scooter.create_tween()
	tw.tween_method(place, 0.0, length, length / SPEED).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if state == S.ARRIVING else Tween.EASE_IN)
	tw.tween_callback(on_done)


func _wait(delta: float) -> void:
	Game.order["time_left"] = maxf(0.0, float(Game.order["time_left"]) - delta)
	var left := float(Game.order["time_left"])
	_bubble.global_position = global_position + Vector3(0, 2.75, 0)
	for it in Game.order["items"]:
		var need := int(it["need"]) - int(it["done"])
		if need > 0:
			_bubble.show_want(it["product"], need)
			break
	_bubble.set_urgency(1.0 - left / 15.0 if left < 15.0 else 0.0)
	if left <= 0.0:
		Game.cancel_order()
		Game.toast.emit(tr("ORDER_LATE"), "clock")
		_leave(false)
		return
	var p = main.player
	var product := _deliverable(p.stack)
	var can := player_in("deliver") and product != ""
	glow_zone("deliver", can, delta)
	_tick -= delta
	if not can or _tick > 0.0:
		return
	_tick = 0.11
	if p.stack.consume(product, scooter.to_global(_box_top), 0.28):
		Game.order_deliver(product)
		Sfx.play("pop", 1.1 + randf() * 0.15, -2.0)
		Game.vibrate(10)
		bump(scooter, 0.06)
		if Game.order_done():
			_complete()


## First product in the basket that the order still needs, or "".
func _deliverable(stack) -> String:
	for it in Game.order["items"]:
		if int(it["done"]) < int(it["need"]) and stack.count(it["product"]) > 0:
			return it["product"]
	return ""


func _complete() -> void:
	var fast := Game.order_is_fast()
	var pay := Game.finish_order()
	var top := global_position + Vector3(0, 2.6, 0)
	main.fx.confetti(top, 36, 5.5)
	main.fx.float_text(top + Vector3(0, 0.6, 0), "+%s" % UI.short_number(pay), Color("8af07a"), 100, 1.5, 0.9)
	main.coin_burst(top, clampi(pay / 12, 6, 14))
	Sfx.play("cash", 1.05, 0.0)
	Sfx.play("happy", 1.1, -4.0)
	Game.vibrate(35)
	Game.toast.emit(tr("ORDER_FAST" if fast else "ORDER_DONE"), "bolt" if fast else "check")
	_leave(true)


func access_point() -> Vector3:
	return zone_center("deliver")
