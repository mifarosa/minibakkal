extends "res://scripts/stations/station.gd"
## Trash bin: stand still next to it for a moment to throw away everything you carry.

const DWELL := 0.55

var _model: MeshInstance3D
var _dwell := 0.0
var _tick := 0.0


func footprint() -> Rect2:
	return Rect2(-0.45, -0.45, 0.9, 0.9)


func _ready() -> void:
	_model = Models.make("trash")
	add_child(_model)
	add_zone("trash", Rect2(-0.95, -0.95, 1.9, 1.9), Color("ff8a80"))
	add_collider(footprint(), 1.0)


func access_point() -> Vector3:
	return to_global(Vector3(0.0, 0, -0.85))


func _process(delta: float) -> void:
	var p = main.player
	# It sits on the way from the farm to the shop: walking past must never cost anything.
	var inside: bool = player_in("trash") and not p.moving and p.stack.count() > 0
	glow_zone("trash", inside, delta)
	var mat: ShaderMaterial = zones["trash"]["mat"]
	if not inside:
		_dwell = 0.0
		mat.set_shader_parameter("progress", 0.0)
		return
	if _dwell < DWELL:
		_dwell += delta
		mat.set_shader_parameter("progress", clampf(_dwell / DWELL, 0.0, 1.0))
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.06
	var product: String = p.stack.top_product()
	if p.stack.consume(product, global_position + Vector3(0, 1.0, 0), 0.25):
		Sfx.play("trash", randf_range(0.9, 1.1), -6.0)
		bump(_model, 0.12)
		if p.stack.count() == 0:
			_dwell = 0.0
			main.fx.puff(global_position + Vector3(0, 1.0, 0), Color(0.9, 0.9, 0.9), 6, 0.3)
