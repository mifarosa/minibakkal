extends Node3D
## A pile of item meshes: a column (carried stacks) or a grid with layers (shelves, crates, cash).
## Items are real nodes that move between stacks with an arc, so every transfer looks physical.

const Models := preload("res://scripts/core/models.gd")

signal changed
signal landed(product: String)

enum Layout { COLUMN, GRID }

var layout := Layout.COLUMN
var cols := 3
var rows := 2
var cell := Vector2(0.42, 0.42)
var layer_height := 0.0  # 0 = height of the item type
var capacity := 999
var fly_time := 0.34
var arc_height := 1.3
var spin := true  # items tumble a little while flying

var entries: Array[Node3D] = []


func count(product: String = "") -> int:
	if product == "":
		return entries.size()
	var n := 0
	for e in entries:
		if e.get_meta("p") == product:
			n += 1
	return n


func is_full() -> bool:
	return entries.size() >= capacity


func space() -> int:
	return maxi(0, capacity - entries.size())


func is_empty() -> bool:
	return entries.is_empty()


func products() -> Array:
	var out := []
	for e in entries:
		var p: String = e.get_meta("p")
		if not out.has(p):
			out.append(p)
	return out


func top_product() -> String:
	return "" if entries.is_empty() else String(entries[-1].get_meta("p"))


func slot_position(i: int) -> Vector3:
	if layout == Layout.COLUMN:
		var y := 0.0
		for j in mini(i, entries.size()):
			y += Models.item_height(entries[j].get_meta("p")) * 0.96
		return Vector3(0, y, 0)
	var per := cols * rows
	var layer := i / per
	var k := i % per
	var c := k % cols
	var r := k / cols
	var lh := layer_height
	if lh <= 0.0:
		lh = Models.item_height(entries[0].get_meta("p") if not entries.is_empty() else "tomato")
	var stagger := 0.0 if layer % 2 == 0 else cell.x * 0.12
	return Vector3((c - (cols - 1) * 0.5) * cell.x + stagger, layer * lh, (r - (rows - 1) * 0.5) * cell.y)


## Top of the stack in global space (where the next item would land).
func top_global() -> Vector3:
	return to_global(slot_position(entries.size()))


## Creates a new item in the stack. With `from` it flies in from that global position.
func spawn(product: String, from = null, delay: float = 0.0) -> Node3D:
	var n := Models.item(product)
	n.set_meta("p", product)
	add_child(n)
	if from is Vector3:
		n.global_position = from
		_receive(n, product, delay)
	else:
		entries.append(n)
		n.position = slot_position(entries.size() - 1)
		n.set_meta("landed", true)
		changed.emit()
	return n


## Adds an item instantly without animation (loading a save).
func spawn_silent(product: String) -> void:
	var n := Models.item(product)
	n.set_meta("p", product)
	n.set_meta("landed", true)
	add_child(n)
	entries.append(n)
	n.position = slot_position(entries.size() - 1)


## Removes the top-most item of `product` (any product when empty) and returns it, still parented
## here so the caller can hand it to another stack. Returns null when there is none.
func take(product: String = "") -> Node3D:
	for i in range(entries.size() - 1, -1, -1):
		var e := entries[i]
		if product == "" or e.get_meta("p") == product:
			entries.remove_at(i)
			_kill_tween(e)
			if i < entries.size():
				_restack()
			changed.emit()
			return e
	return null


## Moves one item to another stack with a flying animation. Returns the product moved or "".
func give_to(other, product: String = "", delay: float = 0.0) -> String:
	if other.is_full():
		return ""
	var n := take(product)
	if n == null:
		return ""
	var p: String = n.get_meta("p")
	other._receive(n, p, delay)
	return p


## Removes one item and makes it fly to a world position, shrinking away (consumed).
func consume(product: String, to: Vector3, time: float = 0.3) -> bool:
	var n := take(product)
	if n == null:
		return false
	var start := n.global_position
	var host: Node = get_tree().current_scene
	n.reparent(host if host else get_tree().root)
	var tw := n.create_tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(n):
			var p := start.lerp(to, t)
			p.y += sin(t * PI) * arc_height * 0.8
			n.global_position = p
			n.scale = Vector3.ONE * lerpf(1.0, 0.35, t)
	, 0.0, 1.0, time)
	tw.tween_callback(n.queue_free)
	return true


func clear_all() -> void:
	for e in entries:
		e.queue_free()
	entries.clear()
	changed.emit()


func _receive(n: Node3D, product: String, delay: float = 0.0) -> void:
	var start := n.global_position
	if n.get_parent() != self:
		if n.get_parent():
			n.reparent(self)
		else:
			add_child(n)
			n.global_position = start
	n.set_meta("p", product)
	n.set_meta("landed", false)
	entries.append(n)
	changed.emit()
	_kill_tween(n)
	var tw := n.create_tween()
	n.set_meta("tw", tw)
	if delay > 0.0:
		tw.tween_interval(delay)
	var spin_axis := Vector3(randf_range(-1, 1), 0.3, randf_range(-1, 1)).normalized()
	tw.tween_method(_fly_step.bind(n, start, spin_axis), 0.0, 1.0, fly_time)
	tw.tween_callback(_land.bind(n))


func _fly_step(t: float, n: Node3D, start: Vector3, spin_axis: Vector3) -> void:
	if not is_instance_valid(n):
		return
	var idx := entries.find(n)
	if idx < 0:
		return
	var end := to_global(slot_position(idx))
	var e := t * t * (3.0 - 2.0 * t)
	var p := start.lerp(end, e)
	var h := arc_height * clampf(start.distance_to(end) / 3.0, 0.4, 1.0)
	p.y += sin(t * PI) * h
	n.global_position = p
	if spin:
		n.basis = global_transform.basis.orthonormalized().inverse() * Basis(spin_axis, (1.0 - t) * 4.0)
	n.scale = Vector3.ONE * lerpf(0.85, 1.0, t)


func _land(n: Node3D) -> void:
	if not is_instance_valid(n):
		return
	var idx := entries.find(n)
	if idx < 0:
		return
	n.set_meta("landed", true)
	n.position = slot_position(idx)
	n.rotation = Vector3.ZERO
	n.scale = Vector3(1.25, 0.75, 1.25)
	var tw := n.create_tween()
	n.set_meta("tw", tw)
	tw.tween_property(n, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	landed.emit(String(n.get_meta("p")))


func _restack() -> void:
	for i in entries.size():
		var e := entries[i]
		if e.get_meta("landed", false):
			_kill_tween(e)
			var tw := e.create_tween()
			e.set_meta("tw", tw)
			tw.tween_property(e, "position", slot_position(i), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _kill_tween(n: Node3D) -> void:
	var tw = n.get_meta("tw") if n.has_meta("tw") else null
	if tw is Tween and (tw as Tween).is_valid():
		(tw as Tween).kill()
	n.scale = Vector3.ONE
