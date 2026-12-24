extends "res://scripts/stations/station.gd"
## A pay-in pad for the next thing to build. Stand on it and money flows in until it is paid.

const SIZE := 2.4
const DWELL_STILL := 0.12  # standing on the pad starts paying almost at once ...
const DWELL_MOVING := 0.9  # ... walking across it does not

var cost := 0
var paid := 0
var icon_key := ""
var _mat: ShaderMaterial
var _price: Label3D
var _coin: Sprite3D
var _icon: Sprite3D
var _name: Label3D
var _tick := 0.0
var _dwell := 0.0
var _anim := 0.0
var _warned := false
var _brick_toggle := false
var _glow := 0.0


func setup(m: Node, s: Dictionary) -> void:
	super(m, s)
	name = "pad_" + id
	cost = Game.step_cost(s)
	paid = int(Game.pad_paid.get(id, 0))
	icon_key = _icon_key_for(s)


static func _icon_key_for(s: Dictionary) -> String:
	match s["kind"]:
		"shelf":
			return "shelf:" + str(s["product"])
		"producer":
			return "icon_" + str(s["type"])
		"machine":
			return "machine_" + str(s["product"])
		"staff":
			return "staff_" + str(s["role"])
		"van":
			return "truck_loaded"
	return "coin"


func _ready() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(SIZE, SIZE)
	mi.mesh = pm
	_mat = ShaderMaterial.new()
	_mat.shader = ZONE
	_mat.set_shader_parameter("size", Vector2(SIZE, SIZE))
	_mat.set_shader_parameter("line_color", Color(1, 1, 1, 1))
	_mat.set_shader_parameter("fill_color", Color(0.17, 0.11, 0.09, 0.35))
	_mat.set_shader_parameter("progress_color", Color(0.37, 0.83, 0.33, 0.85))
	_mat.set_shader_parameter("radius", 0.45)
	_mat.set_shader_parameter("thickness", 0.12)
	_mat.set_shader_parameter("dashes", 9.0)
	_mat.render_priority = -2
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.03
	add_child(mi)
	var flat := Basis.from_euler(Vector3(-PI / 2, PI / 4, 0))
	var up_on_screen := Vector3(-0.70710678, 0, -0.70710678)
	_icon = Sprite3D.new()
	_icon.texture = Icons.item_tex(icon_key)
	_icon.pixel_size = 1.25 / maxf(1.0, _icon.texture.get_width())
	_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_icon.position = Vector3(0, 1.0, 0)
	_icon.render_priority = 4
	add_child(_icon)
	_coin = Sprite3D.new()
	_coin.texture = Icons.tex("coin", 96)
	_coin.pixel_size = 0.5 / 96.0
	_coin.shaded = false
	_coin.render_priority = 3
	add_child(_coin)
	_coin.transform = Transform3D(flat, up_on_screen * -0.05 + CAM_RIGHT * -0.62 + Vector3(0, 0.05, 0))
	_price = Label3D.new()
	_price.font = UI.font_3d(800)
	_price.font_size = 92
	_price.outline_size = 22
	_price.outline_modulate = UI.INK
	_price.pixel_size = 0.0058
	_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_price.render_priority = 3
	_price.outline_render_priority = 2
	add_child(_price)
	_price.transform = Transform3D(flat, up_on_screen * -0.05 + CAM_RIGHT * -0.32 + Vector3(0, 0.05, 0))
	_name = Label3D.new()
	_name.font = UI.font_3d(800)
	_name.font_size = 56
	_name.outline_size = 16
	_name.outline_modulate = UI.INK
	_name.pixel_size = 0.0055
	_name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name.position = Vector3(0, 1.85, 0)
	_name.no_depth_test = true
	_name.render_priority = 6
	_name.outline_render_priority = 5
	_name.text = I18n.step_name(step)
	add_child(_name)
	_refresh()


func _refresh() -> void:
	_price.text = UI.short_number(cost - paid)
	_mat.set_shader_parameter("progress", float(paid) / maxf(1.0, cost))
	var affordable := Game.money >= cost - paid
	_price.modulate = Color.WHITE if affordable else Color("ffb3a7")


func _process(delta: float) -> void:
	_anim += delta
	_icon.position.y = 1.0 + sin(_anim * 2.4) * 0.08
	var inside := player_in_pad()
	var g := move_toward(_glow, 1.0 if inside else 0.0, delta * 5.0)
	if g != _glow:
		_glow = g
		_mat.set_shader_parameter("glow", g)
	if not inside:
		_tick = 0.0
		_dwell = 0.0
		_warned = false
		if Engine.get_process_frames() % 20 == 0:
			_refresh()
		return
	if paid >= cost:
		return
	_dwell += delta
	if _dwell < (DWELL_MOVING if main.player.moving else DWELL_STILL):
		return
	if Game.money <= 0:
		if not _warned:
			_warned = true
			Sfx.play("error", 1.0, -4.0)
			Game.toast.emit(tr("NO_MONEY"), "coin")
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.03
	var remaining := cost - paid
	var chunk := mini(mini(maxi(1, ceili(cost / 45.0)), remaining), Game.money)
	if not Game.spend(chunk):
		return
	paid += chunk
	Game.pad_paid[id] = paid
	_brick_toggle = not _brick_toggle
	if _brick_toggle:
		_fly_brick()
	Sfx.play("coin", 0.9 + 0.6 * float(paid) / cost, -6.0)
	_refresh()
	if paid >= cost:
		main.complete_pad(self)


func player_in_pad() -> bool:
	if main == null or main.player == null or not main.player.active:
		return false
	var l := to_local(main.player.global_position)
	return absf(l.x) < SIZE * 0.5 and absf(l.z) < SIZE * 0.5


func footprint() -> Rect2:
	return Rect2(-SIZE * 0.5, -SIZE * 0.5, SIZE, SIZE)


func _fly_brick() -> void:
	var b := Models.item("cash")
	main.add_child(b)
	var start: Vector3 = main.player.global_position + Vector3(0, 1.3, 0)
	var end := global_position + Vector3(0, 0.1, 0)
	b.global_position = start
	var tw := b.create_tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(b):
			var p := start.lerp(end, t)
			p.y += sin(t * PI) * 1.0
			b.global_position = p
			b.scale = Vector3.ONE * lerpf(1.0, 0.4, t)
	, 0.0, 1.0, 0.25)
	tw.tween_callback(b.queue_free)


## Shrinks away once the purchase is complete.
func vanish() -> void:
	set_process(false)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(1.2, 1.0, 1.2), 0.08)
	tw.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
