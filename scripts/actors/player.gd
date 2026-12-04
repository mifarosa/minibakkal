extends CharacterBody3D
## The shop owner: walks with the joystick (or WASD) and carries a wobbling stack of goods.

const Person := preload("res://scripts/actors/person.gd")
const ItemStack := preload("res://scripts/core/item_stack.gd")
const UI := preload("res://scripts/ui/ui_kit.gd")

var main: Node
var person: Person
var stack: ItemStack
var active := true  # false during the title screen and while panels are open
var moving := false
var _vel := Vector3.ZERO
var _lean := 0.0
var _lean_v := 0.0
var _step_t := 0.0
var _max_label: Label3D
var _max_shown := false
var _full_flash := 0.0
var _moved_time := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.6
	cs.shape = cap
	cs.position.y = 0.8
	add_child(cs)
	person = Person.new()
	add_child(person)
	person.build(Color("ff7043"), Color("2f6fd6"), "cap", Color("ffd7b5"), "apron", Color("37506e"))
	stack = ItemStack.new()
	stack.layout = ItemStack.Layout.COLUMN
	stack.position = Vector3(0, 0.98, 0.5)
	stack.fly_time = 0.28
	person.body.add_child(stack)
	stack.capacity = Game.carry_capacity()
	stack.changed.connect(_on_stack_changed)
	Game.upgrades_changed.connect(func(): stack.capacity = Game.carry_capacity())
	_max_label = Label3D.new()
	_max_label.text = "MAX"
	_max_label.font = UI.font_3d(800)
	_max_label.font_size = 72
	_max_label.outline_size = 20
	_max_label.modulate = Color("ff5d5d")
	_max_label.outline_modulate = UI.INK
	_max_label.pixel_size = 0.0058
	_max_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_max_label.no_depth_test = true
	_max_label.render_priority = 12
	_max_label.outline_render_priority = 11
	_max_label.visible = false
	add_child(_max_label)


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if active:
		input = Game.move_vec
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			input.x -= 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			input.x += 1.0
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			input.y -= 1.0
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			input.y += 1.0
	input = input.limit_length(1.0)
	# Screen up is world (-1, 0, -1): rotate the input by the camera yaw.
	var dir := Vector3(input.x, 0, input.y).rotated(Vector3.UP, PI / 4.0)
	var max_speed := Game.player_speed()
	var target := dir * max_speed
	var accel := 70.0 if target.length() > _vel.length() else 45.0
	_vel = _vel.move_toward(target, accel * delta)
	velocity = _vel
	move_and_slide()
	var actual := Vector3(velocity.x, 0, velocity.z)
	_vel = actual if actual.length() < _vel.length() else _vel
	position.y = 0.0
	var speed01 := actual.length() / max_speed
	moving = speed01 > 0.1
	if dir.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-delta * 16.0))
		_moved_time += delta
	person.animate(delta, speed01, stack.count() > 0)
	# Springy lean of the carried stack.
	var lean_target := -clampf(speed01, 0.0, 1.0) * 0.14
	_lean_v += ((lean_target - _lean) * 160.0 - _lean_v * 13.0) * delta
	_lean += _lean_v * delta
	stack.rotation.x = _lean
	# Footstep dust.
	if moving:
		_step_t -= delta
		if _step_t <= 0.0:
			_step_t = 0.26
			if main:
				main.fx.puff(global_position + Vector3(0, 0.08, 0) - actual.normalized() * 0.3, Color(1, 0.98, 0.92, 1), 2, 0.22, 0.9)
	_update_max_label(delta)


func moved_time() -> float:
	return _moved_time


func _on_stack_changed() -> void:
	var full := stack.is_full()
	if full and not _max_shown:
		_max_label.scale = Vector3.ONE * 0.2
		var tw := _max_label.create_tween()
		tw.tween_property(_max_label, "scale", Vector3.ONE * 1.15, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_max_label, "scale", Vector3.ONE, 0.1)
	_max_shown = full
	_max_label.visible = full


## Flashes the MAX label when the player tries to pick up more than they can carry.
func show_full() -> void:
	if _full_flash <= 0.0:
		_full_flash = 0.6
		_max_label.visible = true
		var tw := _max_label.create_tween()
		tw.tween_property(_max_label, "scale", Vector3.ONE * 1.35, 0.08)
		tw.tween_property(_max_label, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _update_max_label(delta: float) -> void:
	_full_flash = maxf(0.0, _full_flash - delta)
	if _max_label.visible:
		var top := stack.top_global()
		_max_label.global_position = Vector3(global_position.x, maxf(top.y + 0.45, 2.35), global_position.z)
