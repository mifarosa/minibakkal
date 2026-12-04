extends Node3D
## A gift crate that drops from the sky. Walk into it for a surprise.

const Models := preload("res://scripts/core/models.gd")

var main: Node
var kind := "cash"
var amount := 0
var _model: MeshInstance3D
var _life := 32.0
var _landed := false
var _opened := false
var _t := 0.0
var _shadow: MeshInstance3D


func _ready() -> void:
	_model = Models.make("gift")
	add_child(_model)
	_model.position.y = 16.0
	_shadow = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.6
	cm.bottom_radius = 0.6
	cm.height = 0.01
	_shadow.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0, 0, 0, 0.25)
	_shadow.material_override = mat
	_shadow.position.y = 0.03
	_shadow.scale = Vector3(0.2, 1, 0.2)
	add_child(_shadow)
	var tw := create_tween()
	tw.tween_property(_model, "position:y", 0.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_shadow, "scale", Vector3.ONE, 0.9)
	tw.tween_callback(_land)
	tw.tween_property(_model, "scale", Vector3(1.3, 0.6, 1.3), 0.06)
	tw.tween_property(_model, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _land() -> void:
	_landed = true
	main.fx.ring(global_position, Color(1, 1, 1, 0.9), 2.4)
	main.fx.puff(global_position + Vector3(0, 0.2, 0), Color(1, 0.97, 0.9), 12, 0.4, 3.0)
	Sfx.play("plop", 0.6, 0.0)
	main.shake(0.12)


func _process(delta: float) -> void:
	_t += delta
	if not _landed or _opened:
		return
	_model.rotation.y = sin(_t * 1.5) * 0.25
	_model.position.y = absf(sin(_t * 3.0)) * 0.12
	_life -= delta
	if _life <= 0.0:
		_opened = true
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_callback(queue_free)
		return
	if main.player.global_position.distance_to(global_position) < 1.3:
		_open()


func _open() -> void:
	_opened = true
	var pos := global_position + Vector3(0, 0.8, 0)
	main.fx.confetti(pos, 40, 6.0)
	main.fx.sparkle(pos, 12, 0.6)
	Sfx.play("sparkle", 1.0, -2.0)
	Game.vibrate(30)
	if kind == "speed":
		Game.speed_boost_until = Game.now() + 30.0
		Game.toast.emit(tr("GIFT_SPEED"), "boot")
		main.fx.float_text(pos + Vector3(0, 1.0, 0), "x1.5", Color("8fd3ff"), 90)
	else:
		Game.add_money(amount)
		main.coin_burst(pos, 8)
		Game.toast.emit(tr("GIFT_CASH") % amount, "gift")
		main.fx.float_text(pos + Vector3(0, 1.0, 0), "+%d" % amount, Color("ffd23f"), 96)
	var tw := create_tween()
	tw.tween_property(_model, "scale", Vector3(1.4, 0.4, 1.4), 0.08)
	tw.tween_property(_model, "scale", Vector3.ONE * 0.01, 0.18)
	tw.parallel().tween_property(_shadow, "scale", Vector3.ONE * 0.01, 0.18)
	tw.tween_callback(queue_free)
