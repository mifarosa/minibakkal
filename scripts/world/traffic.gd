extends Node3D
## Ambient street traffic: cars drive along the road in both lanes (right-hand traffic),
## keep their distance to the car ahead and leave the map at the far end.

const Models := preload("res://scripts/core/models.gd")

# Lane z positions and driving direction along X. Cars keep to the right.
const LANES := [
	{"z": 11.45, "dir": 1.0},
	{"z": 9.35, "dir": -1.0},
]
const X_MIN := -48.0
const X_MAX := 58.0
const MAX_CARS := 6
const MIN_GAP := 3.6
const COLORS := ["ea4a3f", "4aa3f0", "ffd23f", "39c6ad", "fbf7ef", "ff9a2e", "a77bf0", "ff7eb6"]


class Car extends Node3D:
	var lane := 0
	var dir := 1.0
	var cruise := 5.0
	var speed := 5.0
	var body: MeshInstance3D
	var _t := 0.0

	func drive(delta: float, ahead: Car) -> void:
		var target := cruise
		if ahead != null:
			var gap := absf(ahead.position.x - position.x)
			if gap < MIN_GAP * 2.0:
				# Ease off behind a slower car; never close the gap below MIN_GAP.
				target = minf(cruise, ahead.speed * clampf((gap - MIN_GAP) / MIN_GAP, 0.0, 1.0))
		speed = move_toward(speed, target, delta * 6.0)
		position.x += dir * speed * delta
		_t += delta * (0.6 + speed * 0.5)
		body.position.y = absf(sin(_t * 3.1)) * 0.025 * clampf(speed / 4.0, 0.0, 1.0)
		body.rotation.x = -0.012 * (target - speed)


var _cars: Array[Car] = []
var _timer := 0.0
var _rng := RandomNumberGenerator.new()
var _meshes := {}


func _ready() -> void:
	_rng.randomize()
	# A couple of cars are already on the road when the game starts.
	_spawn(0, _rng.randf_range(-10.0, 5.0))
	_spawn(1, _rng.randf_range(15.0, 30.0))
	_timer = _rng.randf_range(1.0, 3.0)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = _rng.randf_range(2.2, 5.5)
		if _cars.size() < MAX_CARS:
			var lane := _rng.randi() % LANES.size()
			var start: float = X_MIN if LANES[lane]["dir"] > 0.0 else X_MAX
			if _lane_clear(lane, start):
				_spawn(lane, start)
	for car in _cars:
		car.drive(delta, _ahead_of(car))
	for i in range(_cars.size() - 1, -1, -1):
		var c := _cars[i]
		if c.position.x > X_MAX + 2.0 or c.position.x < X_MIN - 2.0:
			_cars.remove_at(i)
			c.queue_free()


func _spawn(lane: int, x: float) -> void:
	var car := Car.new()
	car.lane = lane
	car.dir = LANES[lane]["dir"]
	car.cruise = _rng.randf_range(4.2, 6.4)
	car.speed = car.cruise
	var key := "car:%s:%d" % [COLORS[_rng.randi() % COLORS.size()], _pick_variant()]
	if not _meshes.has(key):
		_meshes[key] = Models.bake(Models.parts_for(key))
	car.body = Models.instance_mesh(_meshes[key], true)
	car.add_child(car.body)
	car.position = Vector3(x, 0.0, LANES[lane]["z"])
	car.rotation.y = PI / 2.0 if car.dir > 0.0 else -PI / 2.0
	add_child(car)
	_cars.append(car)


func _pick_variant() -> int:
	var r := _rng.randf()
	if r < 0.6:
		return 0
	return 1 if r < 0.82 else 2


func _ahead_of(car: Car) -> Car:
	var best: Car = null
	var best_d := INF
	for other in _cars:
		if other == car or other.lane != car.lane:
			continue
		var d := (other.position.x - car.position.x) * car.dir
		if d > 0.0 and d < best_d:
			best_d = d
			best = other
	return best


func _lane_clear(lane: int, x: float) -> bool:
	for c in _cars:
		if c.lane == lane and absf(c.position.x - x) < MIN_GAP * 2.5:
			return false
	return true
