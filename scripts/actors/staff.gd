extends Node3D
## Hired help. Stockers carry goods from the farm and machines to shelves and machine inputs;
## cashiers stand behind the register and serve the queue.

const Person := preload("res://scripts/actors/person.gd")
const ItemStack := preload("res://scripts/core/item_stack.gd")

enum S { IDLE, TO_SOURCE, LOADING, TO_TARGET, UNLOADING, TO_POST, AT_POST }

var main: Node
var role := "stocker"
var home := Vector3.ZERO
var person: Person
var stack: ItemStack
var state := S.IDLE
var job := {}
var at_post := false
var _path := PackedVector3Array()
var _path_i := 0
var _arrived := true
var _tick := 0.0
var _idle_t := 0.0
var _wait := 0.0
var _face_dir := Vector3.ZERO


func setup(m: Node, r: String, pos: Vector3) -> void:
	main = m
	role = r
	home = pos
	position = pos


func _ready() -> void:
	person = Person.new()
	add_child(person)
	if role == "cashier":
		person.build(Color("5fd453"), Color("6b4226"), "bun", Color("f1c27d"), "bowtie", Color("2f3e5c"))
	else:
		person.build(Color("4aa3f0"), Color("ffd23f"), "cap", Color("e0ac69"), "apron", Color("3b4a6b"))
	stack = ItemStack.new()
	stack.layout = ItemStack.Layout.COLUMN
	stack.position = Vector3(0, 0.98, 0.5)
	stack.capacity = Game.staff_capacity()
	person.body.add_child(stack)
	Game.upgrades_changed.connect(func(): stack.capacity = maxi(stack.count(), Game.staff_capacity()))
	if role == "cashier":
		state = S.TO_POST
		_walk_to(main.register.cashier_spot())


func speed() -> float:
	return Game.staff_speed()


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
	var step := speed() * delta
	if dist <= step:
		global_position = Vector3(target.x, 0, target.z)
		_path_i += 1
		if _path_i >= _path.size():
			_arrived = true
		return 1.0
	var dir := d / dist
	global_position += dir * step
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-delta * 12.0))
	return 1.0


func _process(delta: float) -> void:
	var moving := _move(delta)
	if moving == 0.0 and _face_dir != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(_face_dir.x, _face_dir.z), 1.0 - exp(-delta * 8.0))
	person.animate(delta, moving * speed() / 4.0, stack.count() > 0)
	if role == "cashier":
		_cashier(delta)
	else:
		_stocker(delta)


func _cashier(_delta: float) -> void:
	if state == S.TO_POST and _arrived:
		state = S.AT_POST
		at_post = true
		main.register.cashier = self
		_face_dir = Vector3(0, 0, 1)


# ---------------------------------------------------------------- stocker AI

func _stocker(delta: float) -> void:
	match state:
		S.IDLE:
			_idle_t -= delta
			if _idle_t <= 0.0:
				_idle_t = 0.6
				_choose_job()
		S.TO_SOURCE:
			if _arrived:
				state = S.LOADING
				_tick = 0.15
				_wait = 3.0
				_face_dir = (job["source"].global_position - global_position).normalized()
		S.LOADING:
			_load(delta)
		S.TO_TARGET:
			if _arrived:
				state = S.UNLOADING
				_tick = 0.15
				_face_dir = (job["target"].global_position - global_position).normalized()
		S.UNLOADING:
			_unload(delta)


func _choose_job() -> void:
	_face_dir = Vector3.ZERO
	if stack.count() > 0:
		# Deliver what we already carry first.
		var t = _best_target(stack.top_product(), stack.count(stack.top_product()))
		if t != null:
			job = {"target": t, "product": stack.top_product(), "amount": stack.count(stack.top_product())}
			state = S.TO_TARGET
			_walk_to(_target_point(t))
			return
		state = S.IDLE
		return
	var best := {}
	var best_score := 0.0
	for shelf in main.shelves():
		var need: int = shelf.space() - main.incoming(shelf, self)
		if need <= 0:
			continue
		var fill: float = 1.0 - float(shelf.stack.count()) / shelf.CAPACITY
		for src in main.sources_for(shelf.product):
			var avail: int = src.available() - main.reserved_out(src, self)
			if avail <= 0:
				continue
			var amount: int = mini(mini(need, avail), Game.staff_capacity())
			var dist: float = global_position.distance_to(src.access_point()) + src.access_point().distance_to(shelf.access_point())
			var score: float = amount * (1.0 + 2.5 * fill) / (1.0 + dist * 0.04)
			if score > best_score:
				best_score = score
				best = {"source": src, "target": shelf, "product": shelf.product, "amount": amount}
	for m in main.machines():
		var need2: int = m.input_space() - main.incoming(m, self)
		if need2 <= 1:
			continue
		for src in main.sources_for(m.input_product):
			if src.has_method("input_space"):
				continue
			var avail2: int = src.available() - main.reserved_out(src, self)
			if avail2 <= 0:
				continue
			var amount2: int = mini(mini(need2, avail2), Game.staff_capacity())
			var dist2: float = global_position.distance_to(src.access_point()) + src.access_point().distance_to(m.input_point())
			var score2: float = amount2 * 1.2 / (1.0 + dist2 * 0.04)
			if score2 > best_score:
				best_score = score2
				best = {"source": src, "target": m, "product": m.input_product, "amount": amount2}
	if best.is_empty():
		if global_position.distance_to(home) > 0.5 and _arrived:
			_walk_to(home)
		return
	job = best
	state = S.TO_SOURCE
	_walk_to(job["source"].access_point())


func _best_target(product: String, amount: int):
	var best = null
	var best_need := 0
	for shelf in main.shelves():
		if shelf.product == product:
			var need: int = shelf.space() - main.incoming(shelf, self)
			if need > best_need:
				best_need = need
				best = shelf
	for m in main.machines():
		if m.input_product == product:
			var need2: int = m.input_space() - main.incoming(m, self)
			if need2 > best_need:
				best_need = need2
				best = m
	return best if best_need > 0 or amount <= 0 else null


func _target_point(t) -> Vector3:
	if t.has_method("input_point"):
		return t.input_point()
	return t.access_point()


func _load(delta: float) -> void:
	var src = job["source"]
	if not is_instance_valid(src):
		state = S.IDLE
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.2 / (1.0 + 0.14 * Game.upgrade_level("staff"))
	var have := stack.count(job["product"])
	if have >= int(job["amount"]) or stack.is_full():
		_go_target()
		return
	if src.take_one(stack, global_position):
		return
	_wait -= 0.2
	if _wait <= 0.0:
		if have > 0:
			_go_target()
		else:
			state = S.IDLE
			job = {}


func _go_target() -> void:
	var t = job["target"]
	if not is_instance_valid(t):
		state = S.IDLE
		return
	job["amount"] = stack.count(job["product"])
	state = S.TO_TARGET
	_walk_to(_target_point(t))


func _unload(delta: float) -> void:
	var t = job["target"]
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.16 / (1.0 + 0.14 * Game.upgrade_level("staff"))
	var ok := false
	if stack.count(job["product"]) > 0 and is_instance_valid(t):
		if t.has_method("put_input"):
			ok = t.put_input(stack)
		else:
			ok = t.put_from(stack)
	if not ok:
		state = S.IDLE
		_idle_t = 0.2
		job = {}


## Items this staff member will still take from `src` (for reservations).
func reserved_from(src) -> int:
	if job.is_empty() or job.get("source") != src:
		return 0
	if state == S.TO_SOURCE or state == S.LOADING:
		return maxi(0, int(job["amount"]) - stack.count(job["product"]))
	return 0


## Items this staff member is bringing to `target`.
func incoming_to(target) -> int:
	if job.is_empty() or job.get("target") != target:
		return 0
	if state == S.UNLOADING:
		return stack.count(job["product"])
	return int(job["amount"])
