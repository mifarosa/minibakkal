extends SceneTree
## Renders a contact sheet of models with the game's own light and camera angle, to judge shapes and colors.
## Usage: godot --rendering-method mobile --script res://tools/gallery.gd -- <out.png> <columns> <cell size> <model key>...
## "person:<shirt>:<hair>:<style>:<skin>:<accessory>" shows a whole character.

const Models := preload("res://scripts/core/models.gd")

var _frame := 0
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	var cols := int(args[1])
	var cell := float(args[2])
	var keys := args.slice(3)
	var world := Node3D.new()
	root.add_child(world)
	var we := WorldEnvironment.new()
	we.environment = load("res://scripts/main.gd").make_environment(Color("86c95a"))
	world.add_child(we)
	world.add_child(load("res://scripts/main.gd").make_sun())
	var right := Vector3(0.70710678, 0, -0.70710678)
	var down := Vector3(0.70710678, 0, 0.70710678) * 1.41421356  # one screen unit down along the ground
	var rows := ceili(float(keys.size()) / cols)
	for i in keys.size():
		var parts: Array
		if keys[i].begins_with("person:"):
			var a := keys[i].split(":")
			parts = Models.person_parts(Models.person_keys(Color(a[1]), Color(a[2]), a[3], Color(a[4]), a[5] if a.size() > 5 else ""))
		else:
			parts = Models.parts_for(keys[i])
		var m := Models.instance_mesh(Models.bake(parts))
		m.position = right * (i % cols - (cols - 1) * 0.5) * cell + down * (float(i / cols) - (rows - 1) * 0.5 + 0.25) * cell
		world.add_child(m)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.size = cols * cell
	cam.far = 100.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0.5, 0.7071, 0.5).normalized() * 40.0, Vector3.ZERO)
	cam.current = true


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 4:
		return false
	root.get_texture().get_image().save_png(_out)
	return true
