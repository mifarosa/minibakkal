extends Node3D
## Base for everything the unlock chain builds: floor zones, colliders, nav blocking, pop-in.

const Models := preload("res://scripts/core/models.gd")
const ItemStack := preload("res://scripts/core/item_stack.gd")
const Content := preload("res://scripts/data/content.gd")
const Icons := preload("res://scripts/ui/icons.gd")
const UI := preload("res://scripts/ui/ui_kit.gd")
const ZONE := preload("res://shaders/zone.gdshader")

const ZONE_WHITE := Color(1, 1, 1, 0.95)
const ZONE_SLACK := 0.22  # zones react a little outside their drawn edge: a thumb is not precise
const CAM_RIGHT := Vector3(0.70710678, 0, -0.70710678)

var main: Node
var step: Dictionary = {}
var id := ""
var zones := {}  # name -> {"rect": Rect2, "mat": ShaderMaterial, "glow": float}


func setup(m: Node, s: Dictionary) -> void:
	main = m
	step = s
	id = s.get("id", "")
	name = id


## Local XZ rectangle that blocks walking (navigation and the player's collider).
func footprint() -> Rect2:
	return Rect2(-1, -1, 2, 2)


func block_nav() -> void:
	if main and main.nav:
		main.nav.block_local(global_transform, footprint(), 0.3)


func add_collider(rect: Rect2, height: float = 1.2) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(rect.size.x, height, rect.size.y)
	cs.shape = shape
	cs.position = Vector3(rect.get_center().x, height * 0.5, rect.get_center().y)
	body.add_child(cs)
	add_child(body)


func add_zone(zname: String, rect: Rect2, color := ZONE_WHITE, icon_tex: Texture2D = null) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = rect.size
	mi.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = ZONE
	mat.set_shader_parameter("size", rect.size)
	mat.set_shader_parameter("line_color", color)
	mat.set_shader_parameter("fill_color", Color(color.r, color.g, color.b, 0.13))
	mat.set_shader_parameter("radius", minf(0.4, minf(rect.size.x, rect.size.y) * 0.3))
	mat.set_shader_parameter("thickness", 0.09)
	mat.render_priority = -2
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(rect.get_center().x, 0.025, rect.get_center().y)
	add_child(mi)
	if icon_tex:
		var s := Sprite3D.new()
		s.texture = icon_tex
		s.pixel_size = minf(rect.size.x, rect.size.y) * 0.6 / maxf(1.0, icon_tex.get_width())
		s.modulate = Color(1, 1, 1, 0.92)
		s.shaded = false
		s.render_priority = -1
		add_child(s)
		# Lie flat and keep the icon upright on screen whatever the station's rotation.
		s.global_transform = Transform3D(Basis.from_euler(Vector3(-PI / 2, PI / 4, 0)), to_global(mi.position + Vector3(0, 0.01, 0)))
	zones[zname] = {"rect": rect, "mat": mat, "glow": 0.0}


func in_zone(zname: String, world_pos: Vector3) -> bool:
	var z = zones.get(zname)
	if z == null:
		return false
	var l := to_local(world_pos)
	return (z["rect"] as Rect2).grow(ZONE_SLACK).has_point(Vector2(l.x, l.z))


func player_in(zname: String) -> bool:
	return main != null and main.player != null and main.player.active and in_zone(zname, main.player.global_position)


## Smoothly highlights a zone while it is being used.
func glow_zone(zname: String, on: bool, delta: float) -> void:
	var z = zones.get(zname)
	if z == null:
		return
	var g: float = move_toward(z["glow"], 1.0 if on else 0.0, delta * 5.0)
	if g != z["glow"]:
		z["glow"] = g
		(z["mat"] as ShaderMaterial).set_shader_parameter("glow", g)


func zone_center(zname: String) -> Vector3:
	var z = zones.get(zname)
	if z == null:
		return global_position
	var r: Rect2 = z["rect"]
	return to_global(Vector3(r.get_center().x, 0, r.get_center().y))


## Pop-in animation for freshly built stations.
func appear() -> void:
	scale = Vector3(0.3, 0.05, 0.3)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(1.12, 1.25, 1.12), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Small squash used when something lands on or leaves a station.
func bump(node: Node3D, amount: float = 0.08) -> void:
	var tw := node.create_tween()
	tw.tween_property(node, "scale", Vector3(1.0 + amount, 1.0 - amount, 1.0 + amount), 0.06)
	tw.tween_property(node, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The camera's right direction in this node's local space (for laying out billboard rows).
func screen_right() -> Vector3:
	return (global_transform.basis.orthonormalized().inverse() * CAM_RIGHT).normalized()


func near_player(dist: float = 12.0) -> bool:
	return main != null and main.player != null and main.player.global_position.distance_to(global_position) < dist


## Number of items stored (saved between sessions).
func save_stock() -> int:
	return 0


func load_stock(_n: int) -> void:
	pass


func access_point() -> Vector3:
	return global_position


## Where the player should walk when this station is tapped at `_world_pos`.
func tap_point(_world_pos: Vector3) -> Vector3:
	return access_point()


## Whether a tap on the floor at `world_pos` means this station.
func is_tapped(world_pos: Vector3) -> bool:
	var l := to_local(world_pos)
	var p := Vector2(l.x, l.z)
	if footprint().grow(0.3).has_point(p):
		return true
	for zname in zones:
		if (zones[zname]["rect"] as Rect2).has_point(p):
			return true
	return false
