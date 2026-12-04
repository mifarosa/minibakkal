extends RefCounted
## Drives the player the way a joystick would, following nav paths (used by tests and tools).

var main: Node
var game: Node
var _path := PackedVector3Array()
var _repath := 0
var _goal := Vector3.INF


func _init(m: Node, g: Node) -> void:
	main = m
	game = g


## Steers toward `target` for this frame. Returns true once the player stands on it.
func steer(target: Vector3, tolerance: float = 0.12) -> bool:
	var p: Vector3 = main.player.global_position
	var d := Vector3(target.x - p.x, 0, target.z - p.z)
	if d.length() <= tolerance:
		stop()
		return true
	_repath -= 1
	if _repath <= 0 or _path.is_empty() or _goal.distance_to(target) > 0.5:
		_repath = 12
		_goal = target
		_path = main.nav.find_path(p, target)
	while _path.size() > 1 and Vector2(_path[0].x - p.x, _path[0].z - p.z).length() < 0.4:
		_path.remove_at(0)
	# The last waypoint may be snapped to a free nav cell; finish the approach directly.
	var wp: Vector3 = _path[0] if _path.size() > 1 else target
	var dw := Vector3(wp.x - p.x, 0, wp.z - p.z)
	if dw.length() < 0.05:
		dw = d
	# World direction -> joystick (the player rotates input by the camera yaw).
	var v := dw.normalized().rotated(Vector3.UP, -PI / 4.0)
	game.move_vec = Vector2(v.x, v.z)
	return false


func stop() -> void:
	game.move_vec = Vector2.ZERO
	_path = PackedVector3Array()
	_repath = 0
