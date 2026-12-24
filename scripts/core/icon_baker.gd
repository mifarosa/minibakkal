extends Node
## Renders 3D models into small textures once at startup. They are used for thought bubbles,
## pads, shelf badges and the HUD so 2D pictures always match the 3D world.

const Models := preload("res://scripts/core/models.gd")
const Icons := preload("res://scripts/ui/icons.gd")
const Look := preload("res://scripts/actors/look.gd")
const TOON := preload("res://shaders/toon.gdshader")
const OUTLINE := preload("res://shaders/outline.gdshader")

signal finished


static func _parts(key: String) -> Array:
	if key.begins_with("staff_"):
		return Models.person_parts(Look.keys(key.trim_prefix("staff_"), 0))
	if key.begins_with("face:"):
		var args := key.split(":")
		return Look.face(args[1], int(args[2]))
	return Models.parts_for(key)


## Renders every key that has no texture yet. Await `finished` (emitted even when nothing to do).
func bake(keys: Array, size: int = 192) -> void:
	var jobs := []
	for key in keys:
		if Icons.rendered.has(key):
			continue
		jobs.append([key, _make_viewport(key, size)])
	# Headless runs (tests, CI) never draw, so there is nothing to capture: keep the fallbacks.
	if jobs.is_empty() or DisplayServer.get_name() == "headless":
		for j in jobs:
			j[1].queue_free()
		finished.emit.call_deferred()
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for j in jobs:
		var vp: SubViewport = j[1]
		var img := vp.get_texture().get_image()
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			Icons.rendered[j[0]] = ImageTexture.create_from_image(img)
		vp.queue_free()
	finished.emit()


func _make_viewport(key: String, size: int) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(size, size)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var mesh := Models.bake(_parts(key))
	var portrait := key.begins_with("face:")
	var aabb := Look.FACE_BOX if portrait else mesh.get_aabb()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = TOON
	var ol := ShaderMaterial.new()
	ol.shader = OUTLINE
	ol.set_shader_parameter("width_scale", clampf(aabb.size.length() / 1.1, 0.6, 1.7))
	mat.next_pass = ol
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(mi)
	# Frame the model: look from the front-right like the game camera, fit the projected box.
	var center := aabb.get_center()
	var dir := (Vector3(0.42, 0.2, 1.0) if portrait else Vector3(0.55, 0.72, 1.0)).normalized()
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.05
	cam.far = 100.0
	var xf := Transform3D(Basis.IDENTITY, center + dir * 20.0).looking_at(center, Vector3.UP)
	var inv := xf.affine_inverse()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in 8:
		var c := inv * aabb.get_endpoint(i)
		lo = Vector2(minf(lo.x, c.x), minf(lo.y, c.y))
		hi = Vector2(maxf(hi.x, c.x), maxf(hi.y, c.y))
	var mid := (lo + hi) * 0.5
	xf.origin += xf.basis.x * mid.x + xf.basis.y * mid.y
	cam.transform = xf
	cam.size = maxf(hi.x - lo.x, hi.y - lo.y) * 1.12
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	cam.environment = env
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.62
	sun.transform = Transform3D.IDENTITY.looking_at(Vector3(-0.35, -0.5, -1.0) if portrait else Vector3(-0.35, -0.9, -0.55), Vector3.UP)
	vp.add_child(sun)
	return vp
