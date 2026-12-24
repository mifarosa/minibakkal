extends Node3D
## Thought bubble above someone's head: a picture and an optional "x3" count.

const Icons := preload("res://scripts/ui/icons.gd")
const UI := preload("res://scripts/ui/ui_kit.gd")

const RIGHT := Vector3(0.70710678, 0, -0.70710678)  # the camera's right direction

var _bg: Sprite3D
var _icon: Sprite3D
var _count: Label3D
var _key := ""


func _init() -> void:
	top_level = true
	visible = false


func _ready() -> void:
	_bg = _sprite(7)
	_bg.texture = Icons.tex("bubble", 128)
	_bg.pixel_size = 1.05 / 128.0
	_icon = _sprite(8)
	_count = Label3D.new()
	_count.font = UI.font_3d(800)
	_count.font_size = 50
	_count.outline_size = 14
	_count.outline_modulate = UI.INK
	_count.pixel_size = 0.0052
	_count.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_count.render_priority = 10
	_count.outline_render_priority = 9
	_count.no_depth_test = true
	_count.position = Vector3(0, 0.02, 0) + RIGHT * 0.26
	add_child(_count)


func _sprite(priority: int) -> Sprite3D:
	var s := Sprite3D.new()
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.render_priority = priority
	s.no_depth_test = true
	add_child(s)
	return s


## Shows a product picture, or a UI icon when `is_item` is false.
func show_want(icon_key: String, count: int = 1, is_item := true) -> void:
	var key := "%s:%d" % [icon_key, count]
	if key == _key and visible:
		return
	_key = key
	var tex := Icons.item_tex(icon_key) if is_item else Icons.tex(icon_key, 96)
	_icon.texture = tex
	_icon.pixel_size = 0.5 / maxf(1.0, tex.get_width())
	_icon.position = Vector3(0, 0.08, 0) - (RIGHT * 0.1 if count > 1 else Vector3.ZERO)
	_count.text = "x%d" % count if count > 1 else ""
	if not visible:
		visible = true
		scale = Vector3.ONE * 0.2
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func hide_want() -> void:
	visible = false


## Reddens the bubble as patience runs out: 0 = calm, 1 = about to leave.
func set_urgency(u: float) -> void:
	_bg.modulate = Color.WHITE.lerp(Color(1, 0.6, 0.5), clampf(u, 0.0, 1.0))
