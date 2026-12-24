extends "res://scripts/stations/station.gd"
## Turns raw items into processed goods: raw goes on the left tray, products come out on the right.

const TRAY_CAP := 8
const TRAYS := Rect2(-1.5, 0.7, 3.0, 1.1)  # solid tray table in front of the machine
const FRONT_Z := 2.3  # where people stand to use a tray, just clear of the table

var product := ""
var input_product := ""
var recipe_time := 2.5
var input: ItemStack
var output: ItemStack
var busy := false
var _t := 0.0
var _puff_t := 0.0
var _tick_in := 0.0
var _tick_out := 0.0
var _model: MeshInstance3D
var _anim := 0.0


func setup(m: Node, s: Dictionary) -> void:
	super(m, s)
	product = s["product"]
	input_product = Content.RECIPES[product]["input"]
	recipe_time = Content.RECIPES[product]["time"]


func footprint() -> Rect2:
	return Rect2(-0.8, -0.7, 1.6, 1.4)


func _ready() -> void:
	_model = Models.make("machine_" + product)
	add_child(_model)
	input = _make_tray(Vector3(-0.85, 0, 1.25))
	output = _make_tray(Vector3(0.85, 0, 1.25))
	# The zones reach well past the trays so the player only has to walk up to them.
	add_zone("in", Rect2(-1.55, 0.6, 1.4, 2.1), Color(1, 1, 1, 0.95), Icons.item_tex(input_product))
	add_zone("out", Rect2(0.15, 0.6, 1.4, 2.1), Color("ffe36b"), Icons.item_tex(product))
	add_collider(footprint(), 1.6)
	add_collider(TRAYS, 0.5)


func _make_tray(pos: Vector3) -> ItemStack:
	var tray := Models.make("tray")
	tray.position = pos
	add_child(tray)
	var st := ItemStack.new()
	st.layout = ItemStack.Layout.GRID
	st.cols = 3
	st.rows = 2
	st.cell = Vector2(0.36, 0.4)
	st.capacity = TRAY_CAP
	st.position = pos + Vector3(0, 0.21, 0)
	add_child(st)
	return st


func _process(delta: float) -> void:
	_anim += delta
	if not busy and input.count() > 0 and not output.is_full():
		busy = true
		_t = recipe_time
		input.consume(input_product, to_global(Vector3(0, 1.6, 0)), 0.3)
	if busy:
		_t -= delta
		_model.scale = Vector3(1.0 + sin(_anim * 22.0) * 0.025, 1.0 + sin(_anim * 22.0 + 1.5) * 0.035, 1.0)
		_puff_t -= delta
		if _puff_t <= 0.0:
			_puff_t = 0.45
			main.fx.puff(to_global(Vector3(randf_range(-0.3, 0.3), 2.0, 0)), Color(1, 1, 1, 0.9), 3, 0.26, 1.2)
		if _t <= 0.0:
			busy = false
			_model.scale = Vector3.ONE
			output.spawn(product, to_global(Vector3(0, 1.4, 0.4)))
			bump(_model, 0.1)
			if near_player(10.0):
				Sfx.play_varied("pop", 0.8, 0.05, -6.0)
	_handle_player(delta)


func _handle_player(delta: float) -> void:
	var p = main.player
	var in_in := player_in("in")
	# What a waiting courier still needs stays in the basket.
	var spare: int = p.stack.count(input_product) - Game.order_remaining(input_product)
	var can_in: bool = in_in and spare > 0 and not input.is_full()
	glow_zone("in", can_in, delta)
	if can_in:
		_tick_in -= delta
		if _tick_in <= 0.0 and p.stack.give_to(input, input_product) != "":
			_tick_in = 0.08
			Sfx.play("pop", 0.9 + 0.04 * input.count(), -4.0)
	else:
		_tick_in = 0.0
	var in_out := player_in("out")
	var can_out: bool = in_out and output.count() > 0
	glow_zone("out", can_out and not p.stack.is_full(), delta)
	if can_out:
		_tick_out -= delta
		if _tick_out <= 0.0:
			if p.stack.is_full():
				p.show_full()
			elif output.give_to(p.stack) != "":
				_tick_out = 0.085
				Sfx.play("pop", 0.85 + 0.035 * p.stack.count(), -2.0)
				Game.vibrate(8)
	else:
		_tick_out = 0.0


func available() -> int:
	return output.count()


func take_one(to_stack, _near := Vector3.INF) -> bool:
	return output.give_to(to_stack) != ""


func input_space() -> int:
	return input.space()


func put_input(from_stack) -> bool:
	if input.is_full():
		return false
	return from_stack.give_to(input, input_product) != ""


func block_nav() -> void:
	super()
	if main and main.nav:
		main.nav.block_local(global_transform, TRAYS, 0.3)


func access_point() -> Vector3:
	return to_global(Vector3(0.85, 0, FRONT_Z))


## Tapping the machine means its input when the player carries something for it.
func tap_point(world_pos: Vector3) -> Vector3:
	var l := to_local(world_pos)
	if l.z > TRAYS.position.y and absf(l.x) > 0.15:
		return input_point() if l.x < 0.0 else access_point()
	return input_point() if main.player.stack.count(input_product) > 0 and output.count() == 0 else access_point()


func input_point() -> Vector3:
	return to_global(Vector3(-0.85, 0, FRONT_Z))


func save_stock() -> int:
	return output.count() * 100 + input.count()


func load_stock(n: int) -> void:
	for i in mini(n / 100, TRAY_CAP):
		output.spawn_silent(product)
	for i in mini(n % 100, TRAY_CAP):
		input.spawn_silent(input_product)
