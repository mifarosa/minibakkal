extends "res://scripts/stations/station.gd"
## Farm producers. Beds grow one fruit per plant; coops and barns fill a crate in front of them.

const PLANT_SPOTS := [Vector3(-0.65, 0.28, -0.45), Vector3(0.65, 0.28, -0.45), Vector3(-0.65, 0.28, 0.45), Vector3(0.65, 0.28, 0.45)]

var type := ""
var product := ""
var capacity := 4
var grow_time := 6.0

var plants: Array[Node3D] = []
var growth: Array[float] = []
var fruits: Array = []  # fruit node per plant (null while growing)

var crate: ItemStack
var animals: Array[Node3D] = []
var _animal_targets: Array[Vector3] = []
var _lay_t := 0.0
var _tick := 0.0
var _anim_t := 0.0


func setup(m: Node, s: Dictionary) -> void:
	super(m, s)
	type = s["type"]
	var d: Dictionary = Content.PRODUCERS[type]
	product = d["product"]
	capacity = d["capacity"]
	grow_time = d["time"]


func is_bed() -> bool:
	return type.begins_with("bed")


func footprint() -> Rect2:
	match type:
		"coop":
			return Rect2(-1.6, -1.55, 3.2, 2.65)
		"barn":
			return Rect2(-1.35, -1.6, 2.7, 2.0)
	return Rect2(-1.45, -1.05, 2.9, 2.1)


func _ready() -> void:
	if is_bed():
		_build_bed()
	elif type == "coop":
		_build_coop()
	else:
		_build_barn()
	var f := footprint()
	add_collider(f, 0.8)


func _build_bed() -> void:
	add_child(Models.make("bed"))
	var plant_key := "plant_tomato" if product == "tomato" else "plant_corn"
	for i in capacity:
		var holder := Node3D.new()
		holder.position = PLANT_SPOTS[i % PLANT_SPOTS.size()]
		holder.rotation.y = randf_range(-0.7, 0.7)  # the fruit keeps facing the camera
		add_child(holder)
		holder.add_child(Models.make(plant_key))
		plants.append(holder)
		growth.append(1.0)
		fruits.append(null)
		_attach_fruit(i, false)
	add_zone("harvest", Rect2(-2.05, -1.65, 4.1, 3.3))


func _build_coop() -> void:
	add_child(Models.make("coop"))
	var crate_model := Models.make("crate")
	crate_model.position = Vector3(0, 0, 1.65)
	add_child(crate_model)
	crate = ItemStack.new()
	crate.layout = ItemStack.Layout.GRID
	crate.cols = 3
	crate.rows = 2
	crate.cell = Vector2(0.36, 0.32)
	crate.capacity = capacity
	crate.position = Vector3(0, 0.2, 1.65)
	add_child(crate)
	for i in 3:
		var c := Models.make("chicken")
		c.position = Vector3(randf_range(-1.0, 1.0), 0, randf_range(0.3, 0.9))
		c.rotation.y = randf() * TAU
		add_child(c)
		animals.append(c)
		_animal_targets.append(c.position)
	add_zone("collect", Rect2(-1.35, 1.05, 2.7, 1.45))


func _build_barn() -> void:
	add_child(Models.make("barn"))
	var cow := Models.make("cow")
	cow.position = Vector3(-0.85, 0, 1.15)
	cow.rotation.y = deg_to_rad(75)
	add_child(cow)
	animals.append(cow)
	var crate_model := Models.make("crate")
	crate_model.position = Vector3(0.95, 0, 1.3)
	crate_model.rotation.y = PI / 2
	add_child(crate_model)
	crate = ItemStack.new()
	crate.layout = ItemStack.Layout.GRID
	crate.cols = 2
	crate.rows = 3
	crate.cell = Vector2(0.3, 0.3)
	crate.capacity = capacity
	crate.position = Vector3(0.95, 0.2, 1.3)
	add_child(crate)
	add_zone("collect", Rect2(0.05, 0.5, 1.9, 1.75))


# ---------------------------------------------------------------- production

func _attach_fruit(i: int, animate: bool) -> void:
	var f := Models.item(product)
	f.set_meta("p", product)
	if product == "tomato":
		f.position = Vector3(0.2, 0.26, 0.17)
		f.scale = Vector3.ONE * 0.95
	else:
		f.position = Vector3(0.1, 0.62, 0.05)
		f.rotation = Vector3(0, 0, deg_to_rad(75))
	plants[i].add_child(f)
	fruits[i] = f
	if animate:
		var target := f.scale
		f.scale = Vector3.ONE * 0.05
		var tw := f.create_tween()
		tw.tween_property(f, "scale", target * 1.25, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(f, "scale", target, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func available() -> int:
	if is_bed():
		var n := 0
		for f in fruits:
			if f != null:
				n += 1
		return n
	return crate.count()


func _process(delta: float) -> void:
	_anim_t += delta
	var speed := 1.0 / (grow_time * Game.farm_time_mult())
	if is_bed():
		for i in plants.size():
			if fruits[i] == null:
				growth[i] = minf(1.0, growth[i] + delta * speed)
				var g := growth[i]
				var s := lerpf(0.4, 1.0, g * g * (3.0 - 2.0 * g))
				plants[i].scale = Vector3(s, s, s)
				if g >= 1.0:
					_attach_fruit(i, true)
					if near_player(9.0):
						Sfx.play_varied("plop", 1.3, 0.1, -12.0)
			else:
				var sway := sin(_anim_t * 2.0 + i) * 0.04
				plants[i].rotation.z = sway
	else:
		if crate.count() < capacity:
			_lay_t += delta * speed
			if _lay_t >= 1.0:
				_lay_t = 0.0
				_produce_animal_item()
		_animate_animals(delta)
	_handle_player(delta)


func _produce_animal_item() -> void:
	var a: Node3D = animals[randi() % animals.size()]
	var from := a.global_position + Vector3(0, 0.45, 0)
	crate.spawn(product, from)
	bump(a, 0.18)
	if near_player(9.0):
		Sfx.play_varied("plop", 1.0, 0.1, -9.0)


func _animate_animals(delta: float) -> void:
	if type == "coop":
		for i in animals.size():
			var c := animals[i]
			var target := _animal_targets[i]
			var d := target - c.position
			d.y = 0.0
			if d.length() < 0.08:
				if randf() < delta * 0.7:
					_animal_targets[i] = Vector3(randf_range(-1.05, 1.05), 0, randf_range(0.3, 0.9))
				# Pecking.
				c.rotation.x = maxf(0.0, sin(_anim_t * 9.0 + i * 2.0)) * 0.35
			else:
				c.rotation.x = 0.0
				var step_v := d.normalized() * minf(d.length(), delta * 0.9)
				c.position += step_v
				c.rotation.y = lerp_angle(c.rotation.y, atan2(d.x, d.z), delta * 8.0)
				c.position.y = absf(sin(_anim_t * 16.0 + i)) * 0.05
	else:
		var cow := animals[0]
		cow.rotation.x = sin(_anim_t * 1.3) * 0.025
		cow.position.y = sin(_anim_t * 2.6) * 0.01


# ---------------------------------------------------------------- harvesting

func _handle_player(delta: float) -> void:
	var zname := "harvest" if is_bed() else "collect"
	var inside := player_in(zname)
	glow_zone(zname, inside and available() > 0, delta)
	if not inside:
		_tick = 0.0
		return
	_tick -= delta
	if _tick > 0.0:
		return
	var p = main.player
	if p.stack.is_full():
		if available() > 0:
			p.show_full()
		return
	if take_one(p.stack, p.global_position):
		_tick = 0.085
		Sfx.play("pop", 0.85 + 0.035 * p.stack.count(), -2.0)
		Game.vibrate(8)


## Hands one ready item to a carrier's stack. Returns false when nothing is ready.
func take_one(to_stack: Node3D, near := Vector3.INF) -> bool:
	if to_stack.is_full():
		return false
	if is_bed():
		var best := -1
		var best_d := INF
		for i in fruits.size():
			if fruits[i] != null:
				var d := 0.0 if near == Vector3.INF else plants[i].global_position.distance_to(near)
				if d < best_d:
					best_d = d
					best = i
		if best < 0:
			return false
		var f: Node3D = fruits[best]
		fruits[best] = null
		growth[best] = 0.0
		var holder := plants[best]
		f.reparent(to_stack)
		to_stack._receive(f, product)
		holder.scale = Vector3(1.2, 0.6, 1.2)
		var tw := holder.create_tween()
		tw.tween_property(holder, "scale", Vector3.ONE * 0.4, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		main.fx.burst(holder.global_position + Vector3(0, 0.5, 0), Models.LEAF, 5, 0.12, 3.0)
	else:
		if crate.give_to(to_stack) == "":
			return false
	Game.quest_event("harvest", product, 1)
	return true


func access_point() -> Vector3:
	var zname := "harvest" if is_bed() else "collect"
	var c := zone_center(zname)
	if is_bed():
		return to_global(Vector3(0, 0, 1.38))
	return c


func save_stock() -> int:
	return available()


func load_stock(n: int) -> void:
	if is_bed():
		for i in plants.size():
			if i >= n and fruits[i] != null:
				fruits[i].queue_free()
				fruits[i] = null
				growth[i] = 0.5
				plants[i].scale = Vector3.ONE * 0.7
	else:
		for i in mini(n, capacity):
			crate.spawn_silent(product)
