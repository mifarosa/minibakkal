extends Node3D
## A shopper: walks in, fills a basket from the shelves (shown in a thought bubble),
## queues at the register, pays and walks home.

const Person := preload("res://scripts/actors/person.gd")
const ItemStack := preload("res://scripts/core/item_stack.gd")
const Models := preload("res://scripts/core/models.gd")
const Bubble := preload("res://scripts/core/bubble.gd")
const Content := preload("res://scripts/data/content.gd")

enum S { ENTER, LOOKING, TO_SHELF, AT_SHELF, TO_QUEUE, WAIT_QUEUE, QUEUED, CHECKOUT, LEAVE, GONE }

const SHIRTS := ["4aa3f0", "ff6b6b", "7be05f", "b38cff", "ffb347", "4dd0c4", "f78fb3", "9aa5b1", "ffd23f"]
const HAIRS := ["2b1d16", "6b4226", "c68642", "f2d28c", "d9534f", "8a8f99"]
const STYLES := ["short", "bun", "long", "cap", "short", "bun"]
const PANTS := ["3b4a6b", "5a6270", "2f3e5c", "6b4f3a", "4a6b8a"]
const SHELF_PATIENCE := 22.0
const QUEUE_PATIENCE := 55.0

static var _looks: Array = []

var main: Node
var person: Person
var stack: ItemStack
var basket: Node3D
var wants: Array = []  # [{"product": String, "count": int}]
var bought: Array = []
var vip := false
var broke := false  # only looks around: no money this month
var mood := 1.0
var state := S.ENTER
var speed := 2.5
var wait_time := 0.0
var _want_i := 0
var _path := PackedVector3Array()
var _path_i := 0
var _arrived := false
var _shelf = null
var _spot := -1
var _take_t := 0.0
var _patience := 0.0
var _queue_patience := 0.0
var _exit_far := Vector3.ZERO
var _queue_i := -1
var _bubble: Bubble
var _face_dir := Vector3.ZERO
var _t := 0.0
var _retry_t := 0.0


static func _make_looks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in 22:
		var hair := Color(HAIRS[rng.randi() % HAIRS.size()])
		var shirt := Color(SHIRTS[rng.randi() % SHIRTS.size()])
		while Models.color_gap(hair, shirt) < Models.HAIR_CONTRAST:
			shirt = Color(SHIRTS[rng.randi() % SHIRTS.size()])
		_looks.append({
			"shirt": shirt,
			"hair": hair,
			"style": STYLES[rng.randi() % STYLES.size()],
			"skin": Models.SKIN_TONES[rng.randi() % Models.SKIN_TONES.size()],
			"pants": Color(PANTS[rng.randi() % PANTS.size()]),
		})


## `near` starts the walk just outside the view instead of at the far end of the street.
func setup(m: Node, list: Array, is_vip: bool, from_left: bool, near := false) -> void:
	main = m
	wants = list
	vip = is_vip
	var start := Content.SPAWN_LEFT if from_left else Content.SPAWN_RIGHT
	_exit_far = Content.SPAWN_RIGHT if from_left else Content.SPAWN_LEFT
	if near:
		start.x = Content.ENTRANCE.x + (-8.5 if from_left else 8.5)
	position = start + Vector3(0, 0, randf_range(-0.5, 0.5))
	speed = randf_range(2.3, 2.8) * (1.1 if vip else 1.0)


func _ready() -> void:
	if _looks.is_empty():
		_make_looks()
	person = Person.new()
	add_child(person)
	if vip:
		person.build(Color("ffcf3d"), Color("2b1d16"), "short", Models.SKIN_TONES[randi() % 3], "crown", Color("2b2f45"))
	else:
		var look: Dictionary = _looks[randi() % _looks.size()]
		person.build(look["shirt"], look["hair"], look["style"], look["skin"], "", look["pants"])
	basket = Models.make("basket", false)
	basket.scale = Vector3.ONE * 0.85
	person.hand_anchor.add_child(basket)
	stack = ItemStack.new()
	stack.layout = ItemStack.Layout.GRID
	stack.cols = 2
	stack.rows = 2
	stack.cell = Vector2(0.18, 0.13)
	stack.layer_height = 0.13
	stack.capacity = 16
	stack.fly_time = 0.32
	stack.scale = Vector3.ONE * 0.55
	stack.position = Vector3(0, 0.12, 0)
	basket.add_child(stack)
	_bubble = Bubble.new()
	add_child(_bubble)
	_walk_to(Content.ENTRANCE + Vector3(randf_range(-0.6, 0.6), 0, -2.2))


# ---------------------------------------------------------------- movement

func _walk_to(target: Vector3) -> void:
	_path = main.nav.find_path(global_position, target)
	_path_i = 0
	_arrived = _path.is_empty()


func _move(delta: float) -> float:
	if _arrived or _path_i >= _path.size():
		_arrived = true
		return 0.0
	var target := _path[_path_i]
	var d := target - global_position
	d.y = 0.0
	var dist := d.length()
	var step := speed * delta
	if dist <= step:
		global_position = Vector3(target.x, 0, target.z)
		_path_i += 1
		if _path_i >= _path.size():
			_arrived = true
			_on_arrive()
		return 1.0
	var dir := d / dist
	global_position += dir * step
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-delta * 12.0))
	return 1.0


func _process(delta: float) -> void:
	_t += delta
	var moving := _move(delta)
	if moving == 0.0 and _face_dir != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(_face_dir.x, _face_dir.z), 1.0 - exp(-delta * 10.0))
	person.animate(delta, moving * speed / 3.0, true)
	_bubble.global_position = global_position + Vector3(0, 2.55, 0)
	match state:
		S.AT_SHELF:
			_shop(delta)
		S.LOOKING:
			_just_look(delta)
		S.WAIT_QUEUE:
			_retry_t -= delta
			if _retry_t <= 0.0:
				_go_queue()
		S.QUEUED:
			wait_time += delta
			_update_queue_bubble()
			if Game.quest_index >= Content.TUTORIAL.size():
				_queue_patience -= delta
				if _queue_patience <= 0.0:
					_give_up_queue()


func _on_arrive() -> void:
	match state:
		S.ENTER:
			_next_want()
		S.TO_SHELF:
			state = S.AT_SHELF
			_patience = SHELF_PATIENCE * (1.4 if vip else 1.0)
			_take_t = 0.3
			if _shelf:
				_face_dir = (_shelf.global_position - global_position).normalized()
		S.TO_QUEUE:
			state = S.QUEUED
			_face_dir = Vector3(0, 0, -1)
		S.QUEUED:
			_face_dir = Vector3(0, 0, -1)
		S.LEAVE:
			if global_position.distance_to(_exit_far) < 1.0:
				state = S.GONE
				var tw := create_tween()
				tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.25)
				tw.tween_callback(queue_free)
			else:
				_walk_to(_exit_far)


# ---------------------------------------------------------------- shopping

## Nobody has money to spare in a slump: some people only come to look.
func _just_look(delta: float) -> void:
	_retry_t -= delta
	if _retry_t <= 0.0:
		_leave(true)


func _next_want() -> void:
	if broke and _arrived:
		state = S.LOOKING
		_retry_t = randf_range(1.6, 2.6)
		_bubble.show_want("wallet", 1, false)
		return
	while _want_i < wants.size():
		var p: String = wants[_want_i]["product"]
		var shelf = main.shelf_for(p)
		if shelf == null:
			_want_i += 1
			continue
		_shelf = shelf
		_spot = shelf.reserve_spot(self)
		state = S.TO_SHELF
		_walk_to(shelf.spot_position(_spot))
		_bubble.show_want(p, int(wants[_want_i]["count"]))
		return
	_shelf = null
	if bought.is_empty():
		_leave(false)
	else:
		_go_queue()


func _shop(delta: float) -> void:
	var want: Dictionary = wants[_want_i]
	var p: String = want["product"]
	_take_t -= delta
	if _shelf.has_stock():
		if _take_t <= 0.0:
			_take_t = 0.42
			if _shelf.take_into(stack):
				bought.append(p)
				want["count"] = int(want["count"]) - 1
				_patience = minf(_patience + 4.0, SHELF_PATIENCE)
				if _shelf.near_player(9.0):
					Sfx.play_varied("pop", 1.25, 0.05, -12.0)
				if int(want["count"]) <= 0:
					_done_with_shelf()
					return
				_bubble.show_want(p, int(want["count"]))
	else:
		if Game.quest_index >= Content.TUTORIAL.size():
			_patience -= delta
		var urgency := 1.0 - _patience / SHELF_PATIENCE
		_bubble.set_urgency(urgency)
		_bubble.position.x += sin(_t * 30.0) * 0.004 * urgency
		if _patience <= 0.0:
			mood -= 0.5
			main.fx.emoji(global_position + Vector3(0, 2.9, 0), "angry", 0.8)
			Sfx.play_varied("angry", 1.0, 0.08, -8.0)
			_done_with_shelf()


func _done_with_shelf() -> void:
	_bubble.set_urgency(0.0)
	if _shelf:
		_shelf.release_spot(self)
	_want_i += 1
	_face_dir = Vector3.ZERO
	_next_want()


# ---------------------------------------------------------------- checkout

func _go_queue() -> void:
	var reg = main.register
	if reg == null:
		_leave(false)
		return
	if reg.queue_full():
		state = S.WAIT_QUEUE
		_retry_t = 1.5
		_bubble.show_want("clock", 1, false)
		return
	_queue_i = reg.join_queue(self)
	_queue_patience = QUEUE_PATIENCE * (1.3 if vip else 1.0)
	state = S.TO_QUEUE
	_bubble.hide_want()
	_walk_to(reg.queue_spot(_queue_i))


func queue_moved() -> void:
	var reg = main.register
	if reg == null or state == S.CHECKOUT or state == S.LEAVE:
		return
	var i: int = reg.queue.find(self)
	if i < 0 or i == _queue_i:
		return
	_queue_i = i
	if state == S.QUEUED or state == S.TO_QUEUE:
		state = S.TO_QUEUE
		_walk_to(reg.queue_spot(i))


func ready_for_checkout() -> bool:
	return state == S.QUEUED and _arrived and _queue_i == 0


func _update_queue_bubble() -> void:
	if _queue_i == 0 and _arrived and not main.register.server_present():
		_bubble.show_want("cart", 1, false)
	else:
		_bubble.hide_want()


func begin_checkout() -> void:
	state = S.CHECKOUT
	_bubble.hide_want()


## The bag with the purchase flies from the counter into the customer's hands.
func take_bag(bag: Node3D) -> void:
	var start := bag.global_position
	bag.reparent(person.hand_anchor)
	var tw := bag.create_tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(bag):
			var end := person.hand_anchor.global_position + Vector3(0, 0.05, 0)
			var p := start.lerp(end, t)
			p.y += sin(t * PI) * 0.8
			bag.global_position = p
	, 0.0, 1.0, 0.25)
	basket.visible = false


func on_paid(_value: int, tip: int) -> void:
	person.hop()
	if tip == 0:
		main.fx.emoji(global_position + Vector3(0, 2.9, 0), "happy" if mood > 0.4 else "wait", 0.8)
	Sfx.play_varied("happy", 1.0, 0.08, -9.0)
	_leave(true)


func _give_up_queue() -> void:
	main.register.leave_queue(self)
	Game.break_streak()
	mood = 0.0
	main.fx.emoji(global_position + Vector3(0, 2.9, 0), "angry", 0.9)
	Sfx.play_varied("angry", 0.95, 0.05, -6.0)
	stack.clear_all()
	_leave(false)


func _leave(happy: bool) -> void:
	state = S.LEAVE
	_face_dir = Vector3.ZERO
	_bubble.hide_want()
	if not happy and bought.is_empty():
		Game.break_streak()
		if mood >= 0.5:
			mood = 0.3
			main.fx.emoji(global_position + Vector3(0, 2.9, 0), "angry", 0.8)
	_walk_to(Content.ENTRANCE + Vector3(randf_range(-0.5, 0.5), 0, 4.0))


func is_shopping() -> bool:
	return state != S.LEAVE and state != S.GONE
