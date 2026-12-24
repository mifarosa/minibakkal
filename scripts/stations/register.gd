extends "res://scripts/stations/station.gd"
## Checkout counter. Customers queue in front; the player or a cashier serves them from behind.
## Payments pile up as cash bricks next to the counter until someone collects them.

const BRICK := 5  # money per cash brick on the pile
const PILE_MAX := 60
const QUEUE_LEN := 9

var queue: Array = []
var cashier = null  # cashier staff node while it stands at its post
var serving = null
var pile: ItemStack
var _serve_t := 0.0
var _scanned := 0
var _bag: Node3D
var _counter: MeshInstance3D
var _collect_t := 0.0
var _collected := 0
var _collect_count := 0
var _cash_glow := 0.0
var _streak_badge: Node3D
var _streak_label: Label3D


func footprint() -> Rect2:
	return Rect2(-1.6, -0.62, 3.2, 1.24)


func _ready() -> void:
	_counter = Models.make("counter")
	add_child(_counter)
	var pallet := MeshInstance3D.new()
	pallet.mesh = Models.bake([
		Models.box(Vector3(1.05, 0.1, 0.95), Models.WOOD, Vector3(0, 0.05, 0), Vector3.ZERO, 0.035),
		Models.box(Vector3(1.1, 0.04, 0.14), Models.WOOD_DARK, Vector3(0, 0.1, -0.3), Vector3.ZERO, 0.0),
		Models.box(Vector3(1.1, 0.04, 0.14), Models.WOOD_DARK, Vector3(0, 0.1, 0.3), Vector3.ZERO, 0.0),
	])
	pallet.material_override = Models.material()
	pallet.position = Vector3(2.4, 0, -0.55)
	add_child(pallet)
	pile = ItemStack.new()
	pile.layout = ItemStack.Layout.GRID
	pile.cols = 2
	pile.rows = 3
	pile.cell = Vector2(0.4, 0.24)
	pile.layer_height = 0.095
	pile.capacity = PILE_MAX
	pile.arc_height = 1.8
	pile.fly_time = 0.4
	pile.position = Vector3(2.4, 0.12, -0.55)
	add_child(pile)
	add_zone("serve", Rect2(-1.3, -2.2, 2.75, 1.5))
	add_zone("cash", Rect2(1.55, -1.8, 1.75, 2.25), Color("9ff28f"))
	add_collider(footprint(), 1.1)
	add_collider(Rect2(1.95, -1.0, 0.9, 0.9), 0.4)
	_sync_pile(true)
	_build_streak_badge()


func queue_spot(i: int) -> Vector3:
	return to_global(Vector3(-0.55 + 1.15 * i, 0, 1.45))


func join_queue(c) -> int:
	if not queue.has(c):
		queue.append(c)
	return queue.find(c)


func leave_queue(c) -> void:
	var i := queue.find(c)
	if i >= 0:
		queue.remove_at(i)
		if serving == c:
			serving = null
		_notify_queue()


func queue_full() -> bool:
	return queue.size() >= QUEUE_LEN


func _notify_queue() -> void:
	for c in queue:
		if is_instance_valid(c):
			c.queue_moved()


func cashier_spot() -> Vector3:
	return to_global(Vector3(-0.55, 0, -1.25))


func server_present() -> bool:
	return player_in("serve") or (cashier != null and is_instance_valid(cashier) and cashier.at_post)


func _process(delta: float) -> void:
	var player_serving := player_in("serve")
	glow_zone("serve", player_serving and not queue.is_empty(), delta)
	if serving != null and not is_instance_valid(serving):
		serving = null
	if serving == null:
		if not queue.is_empty() and is_instance_valid(queue[0]) and queue[0].ready_for_checkout() and server_present():
			_begin(queue[0])
	elif server_present():
		_serve_t -= delta
		if _serve_t <= 0.0:
			if serving.stack.count() > 0:
				var bag_pos := _bag.global_position + Vector3(0, 0.25, 0) if _bag else to_global(Vector3(0.5, 1.2, 0.1))
				serving.stack.consume("", bag_pos, 0.2)
				Sfx.play("ding", 0.95 + 0.07 * _scanned, -7.0)
				_scanned += 1
				if _bag:
					bump(_bag, 0.15)
				_serve_t = _interval(player_serving)
			else:
				_finish()
	_handle_cash(delta)


func _interval(player_serving: bool) -> float:
	if player_serving:
		return 0.13
	return 0.3 / (Game.staff_skill_mult() * (cashier.pace() if cashier != null else 1.0))


func _begin(c) -> void:
	serving = c
	_scanned = 0
	_serve_t = 0.2
	c.begin_checkout()
	_bag = Models.make("bag")
	_bag.position = Vector3(0.45, 1.05, 0.05)
	_bag.scale = Vector3.ONE * 0.05
	add_child(_bag)
	var tw := _bag.create_tween()
	tw.tween_property(_bag, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _finish() -> void:
	var c = serving
	serving = null
	var items: Array = c.bought.duplicate()
	var value := Game.sale_value(items, c.vip)
	var happy: bool = c.mood > 0.5
	if happy:
		Game.add_streak()
	else:
		Game.break_streak()
	var tip := roundi(value * Game.streak_bonus()) if happy else 0
	if c.mood > 0.6 and randf() < 0.3:
		tip += maxi(1, roundi(value * 0.25))
	if cashier != null and not player_in("serve"):
		tip += roundi(value * Game.biz.smile_bonus())
	Game.register_sale(items, c.vip)
	if _bag:
		c.take_bag(_bag)
		_bag = null
	add_cash(value + tip, c.global_position + Vector3(0, 1.3, 0))
	main.fx.float_text(c.global_position + Vector3(0, 2.4, 0), "+%d" % (value + tip), Color("8af07a"), 80)
	if tip > 0:
		main.fx.emoji(c.global_position + Vector3(0, 2.9, 0), "love", 0.8)
	c.on_paid(value, tip)
	queue.erase(c)
	_notify_queue()


# ---------------------------------------------------------------- happy streak badge

func _build_streak_badge() -> void:
	_streak_badge = Node3D.new()
	_streak_badge.position = Vector3(0, 2.75, 0)
	_streak_badge.visible = false
	add_child(_streak_badge)
	var heart := Sprite3D.new()
	heart.texture = Icons.tex("heart", 128)
	heart.pixel_size = 0.78 / 128.0
	heart.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	heart.no_depth_test = true
	heart.shaded = false
	heart.render_priority = 6
	heart.position = screen_right() * -0.42
	_streak_badge.add_child(heart)
	_streak_label = Label3D.new()
	_streak_label.font = UI.font_3d(800)
	_streak_label.font_size = 100
	_streak_label.outline_size = 24
	_streak_label.outline_modulate = UI.INK
	_streak_label.modulate = Color("ffd23f")
	_streak_label.pixel_size = 0.0068
	_streak_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_streak_label.no_depth_test = true
	_streak_label.render_priority = 7
	_streak_label.outline_render_priority = 6
	_streak_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_streak_label.position = screen_right() * -0.08
	_streak_badge.add_child(_streak_label)
	Game.streak_changed.connect(_on_streak)


func _on_streak(v: int, broke: bool) -> void:
	if broke:
		_streak_label.modulate = Color("ff6b5e")
		var tw := _streak_badge.create_tween()
		for k in 3:
			tw.tween_property(_streak_badge, "position:x", 0.12, 0.04)
			tw.tween_property(_streak_badge, "position:x", -0.12, 0.04)
		tw.tween_property(_streak_badge, "scale", Vector3.ONE * 0.01, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_callback(func():
			_streak_badge.visible = false
			_streak_badge.position.x = 0.0
			_streak_badge.scale = Vector3.ONE
		)
		if near_player(14.0):
			Sfx.play("error", 0.8, -10.0)
		return
	if v < 2:
		_streak_badge.visible = false
		return
	_streak_badge.visible = true
	_streak_label.modulate = Color("ffd23f") if v < 10 else Color("ff9de2")
	_streak_label.text = "x%d" % v
	_streak_badge.scale = Vector3.ONE * 1.45
	var tw2 := _streak_badge.create_tween()
	tw2.tween_property(_streak_badge, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if near_player(14.0):
		Sfx.play("ding", 1.0 + 0.04 * mini(v, 20), -5.0)
	if v % 5 == 0:
		var top := global_position + Vector3(0, 3.2, 0)
		main.fx.confetti(top, 24, 4.0)
		main.fx.float_text(top + Vector3(0, 0.5, 0), tr("STREAK_GREAT"), Color("ff9de2"), 84, 1.4, 0.9)
		if near_player(14.0):
			Sfx.play("sparkle", 1.1, -4.0)


## Adds money to the pile with bricks flying in from `from`.
func add_cash(amount: int, from: Vector3) -> void:
	Game.pending_cash += amount
	var target := mini(ceili(float(Game.pending_cash) / BRICK), PILE_MAX)
	var add := clampi(target - pile.count(), 0, 12)
	for i in add:
		pile.spawn("cash", from + Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2)), i * 0.035)
	Sfx.play("cash", randf_range(0.95, 1.05), -2.0)


func _sync_pile(silent: bool) -> void:
	var target := mini(ceili(float(Game.pending_cash) / BRICK), PILE_MAX)
	while pile.count() < target:
		if silent:
			pile.spawn_silent("cash")
		else:
			pile.spawn("cash")


func _handle_cash(delta: float) -> void:
	var inside := player_in("cash")
	glow_zone("cash", inside and Game.pending_cash > 0, delta)
	if not inside or Game.pending_cash <= 0:
		_end_collect()
		return
	_collect_t -= delta
	if _collect_t > 0.0:
		return
	_collect_t = 0.028
	var p = main.player
	var bricks := pile.count()
	var share := Game.pending_cash if bricks <= 1 else ceili(float(Game.pending_cash) / bricks)
	share = mini(share, Game.pending_cash)
	if bricks > 0:
		pile.consume("cash", p.global_position + Vector3(0, 1.3, 0), 0.24)
	Game.pending_cash -= share
	Game.add_money(share, "sales")
	_collected += share
	_collect_count += 1
	Sfx.play("coin", 1.0 + 0.025 * mini(_collect_count, 32), -5.0)
	if _collect_count % 3 == 1:
		main.coin_burst(p.global_position + Vector3(0, 1.5, 0), 1)
	Game.vibrate(5)


func _end_collect() -> void:
	if _collected > 0:
		var p = main.player
		main.fx.float_text(p.global_position + Vector3(0, 3.0, 0), "+%s" % UI.short_number(_collected), Color("ffd23f"), 88)
		Game.quest_event("collect", "", 1)
		_collected = 0
		_collect_count = 0
		Game.save_game()


## The money side when tapped there, or when a cashier already does the serving.
func tap_point(world_pos: Vector3) -> Vector3:
	var on_money := (zones["cash"]["rect"] as Rect2).grow(0.2).has_point(Vector2(to_local(world_pos).x, to_local(world_pos).z))
	if on_money or (cashier != null and Game.pending_cash > 0):
		return cash_point()
	return serve_point()


func access_point() -> Vector3:
	return cashier_spot()


## A spot inside the cash zone next to the pile (the pile itself is solid).
func cash_point() -> Vector3:
	return to_global(Vector3(2.42, 0, -1.42))


func serve_point() -> Vector3:
	return zone_center("serve")
