extends "res://scripts/stations/station.gd"
## Store shelf: the player (or a stocker) fills it, customers take from it.

const CAPACITY := 10
const SPOTS := [Vector3(-0.85, 0, 1.2), Vector3(0.0, 0, 1.3), Vector3(0.85, 0, 1.2)]

var product := ""
var stack: ItemStack
var spot_owner: Array = [null, null, null]
var _label: Label3D
var _icon: Sprite3D
var _badge: Node3D
var _tick := 0.0
var _model: MeshInstance3D


func setup(m: Node, s: Dictionary) -> void:
	super(m, s)
	product = s["product"]


func footprint() -> Rect2:
	return Rect2(-1.4, -0.55, 2.8, 1.1)


func _ready() -> void:
	_model = Models.make("shelf:" + product)
	add_child(_model)
	stack = ItemStack.new()
	stack.layout = ItemStack.Layout.GRID
	stack.cols = 5
	stack.rows = 2
	stack.cell = Vector2(0.5, 0.42)
	stack.capacity = CAPACITY
	stack.position = Vector3(0, 0.82, 0.02)
	stack.fly_time = 0.3
	add_child(stack)
	stack.changed.connect(_refresh_label)
	stack.landed.connect(func(_p): bump(_model, 0.03))
	add_zone("stock", Rect2(-1.6, 0.52, 3.2, 1.45), ZONE_WHITE, Icons.item_tex(product))
	add_collider(footprint(), 1.3)
	_build_badge()
	_refresh_label()


func _build_badge() -> void:
	_badge = Node3D.new()
	_badge.position = Vector3(0, 2.05, 0)
	add_child(_badge)
	_icon = Sprite3D.new()
	_icon.texture = Icons.item_tex(product)
	_icon.pixel_size = 0.8 / maxf(1.0, _icon.texture.get_width())
	_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_icon.position = screen_right() * -0.45
	_icon.render_priority = 5
	_icon.no_depth_test = true
	_badge.add_child(_icon)
	_label = Label3D.new()
	_label.font = UI.font_3d(800)
	_label.font_size = 80
	_label.outline_size = 22
	_label.outline_modulate = UI.INK
	_label.pixel_size = 0.0068
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.position = screen_right() * 0.05
	_label.no_depth_test = true
	_label.render_priority = 6
	_label.outline_render_priority = 5
	_badge.add_child(_label)


func _refresh_label() -> void:
	if _label == null:
		return
	var n := stack.count()
	_label.text = "%d/%d" % [n, CAPACITY]
	_label.modulate = Color("ff6b6b") if n == 0 else (Color("ffd23f") if n >= CAPACITY else Color.WHITE)


func _process(delta: float) -> void:
	var p = main.player
	var inside := player_in("stock")
	# Goods a waiting courier still needs stay in the basket; what is missing comes off the shelf.
	var spare: int = p.stack.count(product) - Game.order_remaining(product)
	var can: bool = inside and spare > 0 and not stack.is_full()
	var can_take: bool = inside and spare < 0 and has_stock() and not p.stack.is_full()
	glow_zone("stock", can or can_take, delta)
	if not can and not can_take:
		_tick = 0.0
		return
	_tick -= delta
	if _tick > 0.0:
		return
	if can_take:
		if stack.give_to(p.stack, product) != "":
			_tick = 0.09
			Sfx.play("pop", 0.85 + 0.035 * p.stack.count(), -2.0)
			Game.vibrate(8)
	elif p.stack.give_to(stack, product) != "":
		_tick = 0.075
		Sfx.play("pop", 1.0 + 0.04 * stack.count(), -3.0)
		Game.quest_event("stock", product, 1)
		Game.vibrate(6)


func has_stock() -> bool:
	return stack.count() > 0


func space() -> int:
	return stack.space()


## Stockers drop items here.
func put_from(from_stack) -> bool:
	if stack.is_full():
		return false
	return from_stack.give_to(stack, product) != ""


## Customers take one item into their basket.
func take_into(to_stack) -> bool:
	return stack.give_to(to_stack, product) != ""


func reserve_spot(customer) -> int:
	for i in spot_owner.size():
		if spot_owner[i] == null or not is_instance_valid(spot_owner[i]):
			spot_owner[i] = customer
			return i
	return -1


func release_spot(customer) -> void:
	for i in spot_owner.size():
		if spot_owner[i] == customer:
			spot_owner[i] = null


func spot_position(i: int) -> Vector3:
	if i < 0:
		return to_global(Vector3(randf_range(-1.0, 1.0), 0, 2.4))
	return to_global(SPOTS[i])


func access_point() -> Vector3:
	return to_global(Vector3(0, 0, 1.15))


func save_stock() -> int:
	return stack.count()


func load_stock(n: int) -> void:
	for i in mini(n, CAPACITY):
		stack.spawn_silent(product)
	_refresh_label()
