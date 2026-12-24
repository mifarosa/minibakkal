extends Node3D
## Hired help. Stockers carry goods from the farm and machines to shelves and machine inputs;
## cashiers stand behind the register and serve the queue. Who somebody is (skills, effort, duty) lives
## in Game.biz.team under the id of the chain step that created the job. People with little effort slack
## off now and then until the player walks up to them.

const Person := preload("res://scripts/actors/person.gd")
const ItemStack := preload("res://scripts/core/item_stack.gd")
const Bubble := preload("res://scripts/core/bubble.gd")
const Look := preload("res://scripts/actors/look.gd")
const City := preload("res://scripts/data/city.gd")
const Content := preload("res://scripts/data/content.gd")

enum S { IDLE, TO_SOURCE, LOADING, TO_TARGET, UNLOADING, TO_POST, AT_POST, SLACKING }

const NUDGE_DIST := 1.9
const NUDGE_LESSONS := 2  # until the owner has woken this many, slackers are announced
const NEXT_SOURCE_DIST := 9.0  # how far a detour to a second bed may be
const CASHIER_SLACK_EVERY := 14.0  # seconds between two chances of a cashier dozing off

var main: Node
var id := ""
var role := "stocker"
var info := {}  # the person in Game.biz.team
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
var _bubble: Bubble
var _slack_t := 0.0
var _post_t := CASHIER_SLACK_EVERY
var _awake_until := 0.0  # works harder until then after being caught


func setup(m: Node, step: Dictionary, pos: Vector3) -> void:
	main = m
	id = step["id"]
	role = step["role"]
	home = pos
	position = pos


func _ready() -> void:
	stack = ItemStack.new()
	stack.layout = ItemStack.Layout.COLUMN
	stack.position = Vector3(0, 0.98, 0.5)
	_bubble = Bubble.new()
	add_child(_bubble)
	_refresh()
	Game.upgrades_changed.connect(_refresh)
	Game.biz.person_changed.connect(func(who: String): if who == id: _refresh())
	if role == "cashier":
		state = S.TO_POST
		_walk_to(main.register.cashier_spot())


## Takes over skills and looks from the books; a new employee also gets a new body.
func _refresh() -> void:
	var now: Dictionary = Game.biz.person(id)
	if person == null or now["name"] != info.get("name"):
		var newcomer := person != null
		if newcomer:
			person.body.remove_child(stack)
			person.queue_free()
		person = Person.new()
		add_child(person)
		Look.dress(person, role, int(now["look"]))
		person.body.add_child(stack)
		if newcomer:
			wake(false)
			main.fx.puff(global_position + Vector3(0, 0.8, 0), Color.WHITE, 12, 0.45, 2.6)
			person.hop()
	info = now
	stack.capacity = maxi(stack.count(), capacity())


func capacity() -> int:
	return maxi(2, Game.staff_capacity() + Game.biz.carry_bonus(id)) if role == "stocker" else 1


## How fast this person works compared to the average.
func pace() -> float:
	return Game.biz.work_speed(id) * (City.NUDGE_SPEED if Game.now() < _awake_until else 1.0)


func speed() -> float:
	return Game.staff_speed() * pace()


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
	if state == S.SLACKING:
		_slack(delta)
	elif role == "cashier":
		_cashier(delta)
	else:
		_stocker(delta)


# ---------------------------------------------------------------- slacking

func _maybe_slack() -> void:
	if Game.now() < _awake_until or randf() >= Game.biz.slack_chance(id):
		return
	state = S.SLACKING
	_slack_t = randf_range(City.SLACK_TIME.x, City.SLACK_TIME.y)
	at_post = false
	job = {}
	_bubble.show_want("zzz", 1, false)
	if int(Game.stats.get("nudges", 0)) < NUDGE_LESSONS:
		Game.toast.emit(tr("SLACK_HINT") % Game.biz.person(id)["name"], "zzz")


func _slack(delta: float) -> void:
	_bubble.global_position = global_position + Vector3(0, 2.55, 0)
	person.body.rotation.x = 0.16 + sin(Time.get_ticks_msec() / 420.0) * 0.05
	_slack_t -= delta
	if _slack_t <= 0.0:
		wake(false)
	elif main.player != null and main.player.global_position.distance_to(global_position) < NUDGE_DIST:
		wake(true)


## Back to work; somebody caught by the boss works harder for a while.
func wake(caught: bool) -> void:
	_bubble.hide_want()
	if state == S.SLACKING:
		state = S.TO_POST if role == "cashier" else S.IDLE
	if caught:
		Game.stats["nudges"] = int(Game.stats.get("nudges", 0)) + 1
		_awake_until = Game.now() + City.NUDGE_SECONDS
		person.hop()
		main.fx.float_text(global_position + Vector3(0, 2.7, 0), tr("BACK_TO_WORK"), Color("ffd23f"), 62)
		Sfx.play("pop", 1.5, -3.0)
		Game.vibrate(12)


func _cashier(delta: float) -> void:
	if state == S.AT_POST:
		_post_t -= delta
		if _post_t <= 0.0:
			_post_t = CASHIER_SLACK_EVERY
			_maybe_slack()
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
			var amount: int = mini(mini(need, avail), stack.capacity)
			var dist: float = global_position.distance_to(src.access_point()) + src.access_point().distance_to(shelf.access_point())
			var score: float = amount * (1.0 + 2.5 * fill) / (1.0 + dist * 0.04) * _worth(shelf.product) * Game.biz.duty_factor(id, "shelves")
			if score > best_score:
				best_score = score
				best = {"source": src, "target": shelf, "product": shelf.product, "amount": amount}
	for m in main.machines():
		var need2: int = m.input_space() - main.incoming(m, self)
		if need2 <= 1:
			continue
		# A machine is worth feeding when its shelf runs dry and nothing finished lies in it.
		var out_shelf = main.shelf_for(m.product)
		var dry := 1.0
		if out_shelf != null:
			dry = clampf(1.0 - float(out_shelf.stack.count() + m.available()) / out_shelf.CAPACITY, 0.0, 1.0)
		for src in main.sources_for(m.input_product):
			if src.has_method("input_space"):
				continue
			var avail2: int = src.available() - main.reserved_out(src, self)
			if avail2 <= 0:
				continue
			var amount2: int = mini(mini(need2, avail2), stack.capacity)
			var dist2: float = global_position.distance_to(src.access_point()) + src.access_point().distance_to(m.input_point())
			var score2: float = amount2 * (0.7 + 2.3 * dry) / (1.0 + dist2 * 0.04) * _worth(m.product) * Game.biz.duty_factor(id, "machines")
			if score2 > best_score:
				best_score = score2
				best = {"source": src, "target": m, "product": m.input_product, "amount": amount2}
	var truck = main.truck
	if truck != null and truck.space() - main.incoming(truck, self) > 0:
		_consider_truck(truck, best_score, best)
	if best.is_empty():
		if global_position.distance_to(home) > 0.5 and _arrived:
			_walk_to(home)
		return
	job = best
	state = S.TO_SOURCE
	_walk_to(job["source"].access_point())


## Dear goods are carried a little sooner than cheap ones.
static func _worth(product: String) -> float:
	return 0.8 + 0.025 * float(Content.PRODUCTS[product]["price"])


## Goods the shelves can spare may go on the delivery truck: mostly done by people with that duty.
func _consider_truck(truck, best_score: float, best: Dictionary) -> void:
	var factor: float = Game.biz.duty_factor(id, "delivery") * 0.6
	var room: int = truck.space() - main.incoming(truck, self)
	for shelf in main.shelves():
		if shelf.stack.count() + main.incoming(shelf, self) < shelf.CAPACITY * (0.4 if factor > 1.0 else 0.8):
			continue
		for src in main.sources_for(shelf.product):
			var amount: int = mini(mini(room, src.available() - main.reserved_out(src, self)), stack.capacity)
			if amount <= 0:
				continue
			var dist: float = global_position.distance_to(src.access_point()) + src.access_point().distance_to(truck.access_point())
			var score: float = amount * factor / (1.0 + dist * 0.04) * _worth(shelf.product)
			if score > best_score:
				best_score = score
				best.clear()
				best.merge({"source": src, "target": truck, "product": shelf.product, "amount": amount})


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
	if best == null and main.truck != null and main.truck.space() > 0:
		return main.truck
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
	_tick = 0.2 / (Game.staff_skill_mult() * pace())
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
	if _visit_next_source(t):
		return
	job["amount"] = stack.count(job["product"])
	state = S.TO_TARGET
	_walk_to(_target_point(t))


## With room left in the basket the next bed on the way is emptied too, so carrying more pays off.
func _visit_next_source(target) -> bool:
	var have := stack.count(job["product"])
	if int(job.get("stops", 0)) >= 2 or stack.space() <= 0:
		return false
	var room: int = target.input_space() if target.has_method("put_input") else target.space()
	var want := mini(room - main.incoming(target, self) - have, stack.space())
	if want <= 0:
		return false
	var best = null
	var best_d := NEXT_SOURCE_DIST
	for src in main.sources_for(job["product"]):
		var d: float = src.access_point().distance_to(global_position)
		if src != job["source"] and d < best_d and src.available() - main.reserved_out(src, self) >= 2:
			best_d = d
			best = src
	if best == null:
		return false
	job["source"] = best
	job["amount"] = have + mini(want, best.available() - main.reserved_out(best, self))
	job["stops"] = int(job.get("stops", 0)) + 1
	state = S.TO_SOURCE
	_walk_to(best.access_point())
	return true


func _unload(delta: float) -> void:
	var t = job["target"]
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.16 / (Game.staff_skill_mult() * pace())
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
		_maybe_slack()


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
