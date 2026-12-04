extends RefCounted
## Grid path finding for customers and staff: A* over 0.5 m cells plus line-of-sight smoothing.
## Everything starts blocked; the world carves walkable areas and stations block their footprints.

const CELL := 0.5

var astar := AStarGrid2D.new()
var bounds := Rect2()
var _size := Vector2i.ZERO


func setup(region: Rect2) -> void:
	bounds = region
	_size = Vector2i(ceili(region.size.x / CELL), ceili(region.size.y / CELL))
	astar.region = Rect2i(Vector2i.ZERO, _size)
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	astar.fill_solid_region(astar.region, true)


func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - bounds.position.x) / CELL), floori((p.z - bounds.position.y) / CELL))


func world_of(c: Vector2i) -> Vector3:
	return Vector3(bounds.position.x + (c.x + 0.5) * CELL, 0.0, bounds.position.y + (c.y + 0.5) * CELL)


func _rect_cells(r: Rect2) -> Rect2i:
	var a := cell_of(Vector3(r.position.x, 0, r.position.y))
	var b := cell_of(Vector3(r.end.x - 0.001, 0, r.end.y - 0.001))
	var out := Rect2i(a, b - a + Vector2i.ONE)
	return out.intersection(astar.region)


## Marks a world-space XZ rectangle as walkable (solid = false) or blocked.
func set_rect(r: Rect2, solid: bool) -> void:
	var cells := _rect_cells(r)
	if cells.size.x <= 0 or cells.size.y <= 0:
		return
	astar.fill_solid_region(cells, solid)


## Blocks a footprint given in a node's local XZ space (handles rotation by using the bounding box).
func block_local(xf: Transform3D, local_rect: Rect2, margin: float = 0.3) -> void:
	var pts := [
		Vector3(local_rect.position.x, 0, local_rect.position.y),
		Vector3(local_rect.end.x, 0, local_rect.position.y),
		Vector3(local_rect.position.x, 0, local_rect.end.y),
		Vector3(local_rect.end.x, 0, local_rect.end.y),
	]
	var r := Rect2()
	for i in pts.size():
		var w: Vector3 = xf * pts[i]
		if i == 0:
			r = Rect2(w.x, w.z, 0, 0)
		else:
			r = r.expand(Vector2(w.x, w.z))
	set_rect(r.grow(margin), true)


func is_walkable(p: Vector3) -> bool:
	var c := cell_of(p)
	return astar.is_in_boundsv(c) and not astar.is_point_solid(c)


func _nearest_free(c: Vector2i) -> Vector2i:
	if astar.is_in_boundsv(c) and not astar.is_point_solid(c):
		return c
	for r in range(1, 10):
		for dx in range(-r, r + 1):
			for dy in [-r, r]:
				var n := c + Vector2i(dx, dy)
				if astar.is_in_boundsv(n) and not astar.is_point_solid(n):
					return n
		for dy in range(-r + 1, r):
			for dx in [-r, r]:
				var n := c + Vector2i(dx, dy)
				if astar.is_in_boundsv(n) and not astar.is_point_solid(n):
					return n
	return c


func _clear_line(a: Vector3, b: Vector3) -> bool:
	var d := a.distance_to(b)
	var steps := maxi(1, ceili(d / (CELL * 0.4)))
	for i in range(1, steps):
		var p := a.lerp(b, float(i) / steps)
		var c := cell_of(p)
		if not astar.is_in_boundsv(c) or astar.is_point_solid(c):
			return false
	return true


## World-space waypoints from `from` to `to` (the last point is `to` itself when walkable).
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := _nearest_free(cell_of(from))
	var b := _nearest_free(cell_of(to))
	var ids := astar.get_id_path(a, b, true)
	var raw := PackedVector3Array()
	for id in ids:
		raw.append(world_of(id))
	var goal := to if is_walkable(to) else world_of(b)
	if raw.is_empty():
		return PackedVector3Array([goal])
	raw[raw.size() - 1] = goal
	# Greedy line-of-sight smoothing.
	var out := PackedVector3Array()
	var cur := Vector3(from.x, 0, from.z)
	var i := 0
	while i < raw.size():
		var j := raw.size() - 1
		while j > i and not _clear_line(cur, raw[j]):
			j -= 1
		out.append(raw[j])
		cur = raw[j]
		i = j + 1
	# Spots right next to a station (a cashier's post, a crate) sit inside the blocked margin;
	# finish the walk there when the last free cell is close.
	if not is_walkable(to) and goal.distance_to(to) < 1.1:
		out.append(Vector3(to.x, 0.0, to.z))
	return out
