extends Node3D
## One-shot visual effects: particle bursts, confetti, sparkles, floating text and emoji pops.
## Lives at the world origin, so local and global positions are the same.

const UI := preload("res://scripts/ui/ui_kit.gd")
const Icons := preload("res://scripts/ui/icons.gd")

static var _meshes := {}
static var _curve: Curve


func _shrink_curve() -> Curve:
	if _curve == null:
		_curve = Curve.new()
		_curve.add_point(Vector2(0.0, 1.0))
		_curve.add_point(Vector2(0.6, 0.85))
		_curve.add_point(Vector2(1.0, 0.0))
	return _curve


func _sphere(size: float) -> Mesh:
	var key := "s%.2f" % size
	if not _meshes.has(key):
		var m := SphereMesh.new()
		m.radius = size * 0.5
		m.height = size
		m.radial_segments = 8
		m.rings = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		m.material = mat
		_meshes[key] = m
	return _meshes[key]


func _quad(size: Vector2, texture: Texture2D = null) -> Mesh:
	var key := "q%s%s" % [size, texture.get_instance_id() if texture else 0]
	if not _meshes.has(key):
		var m := QuadMesh.new()
		m.size = size
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if texture:
			mat.albedo_texture = texture
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.material = mat
		_meshes[key] = m
	return _meshes[key]


func _emit(p: CPUParticles3D, pos: Vector3) -> void:
	p.one_shot = true
	p.local_coords = false
	add_child(p)
	p.position = pos
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.5).timeout.connect(p.queue_free)


## Soft round puff (dust, steam, smoke).
func puff(pos: Vector3, color := Color(1, 0.97, 0.9), amount: int = 10, size: float = 0.32, speed: float = 2.4) -> void:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.55
	p.explosiveness = 0.92
	p.mesh = _sphere(size)
	p.direction = Vector3.UP
	p.spread = 85.0
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 3.0
	p.damping_max = 5.0
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.0
	p.scale_amount_curve = _shrink_curve()
	p.color = color
	_emit(p, pos)


## Small bright pieces that pop out and fall (picked fruit, coins, sparks).
func burst(pos: Vector3, color: Color, amount: int = 10, size: float = 0.16, speed: float = 4.0) -> void:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.6
	p.explosiveness = 0.95
	p.mesh = _sphere(size)
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_curve = _shrink_curve()
	p.color = color
	_emit(p, pos)


func confetti(pos: Vector3, amount: int = 48, spread_speed: float = 7.0) -> void:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.6
	p.explosiveness = 0.96
	p.mesh = _quad(Vector2(0.2, 0.12))
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = spread_speed * 0.6
	p.initial_velocity_max = spread_speed
	p.gravity = Vector3(0, -7, 0)
	p.damping_min = 1.0
	p.damping_max = 2.5
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
	g.colors = PackedColorArray([Color("ff5d73"), Color("ffd23f"), Color("5fd453"), Color("4cb0f7"), Color("a978ff"), Color("ff9a2e")])
	p.color_initial_ramp = g
	_emit(p, pos)


## Rising star sparkles (unlocks, upgrades, level ups).
func sparkle(pos: Vector3, amount: int = 14, radius: float = 1.0) -> void:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.9
	p.explosiveness = 0.7
	p.mesh = _quad(Vector2(0.42, 0.42), Icons.tex("star", 64))
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0, -1.0, 0)
	p.angle_min = -30.0
	p.angle_max = 30.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	p.scale_amount_curve = _shrink_curve()
	_emit(p, pos)


## Text that pops up and floats away ("+12", "MAX", ...).
func float_text(pos: Vector3, text: String, color := Color.WHITE, size: int = 76, rise: float = 1.3, hold: float = 0.55) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = UI.font_3d(800)
	l.font_size = size
	l.outline_size = 20
	l.modulate = color
	l.outline_modulate = UI.INK
	l.pixel_size = 0.0058
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 20
	l.outline_render_priority = 19
	add_child(l)
	l.position = pos
	l.scale = Vector3.ONE * 0.2
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "position:y", pos.y + rise, hold + 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.22)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.22)
	tw.tween_callback(l.queue_free)
	return l


## Emoji reaction that pops above someone's head.
func emoji(pos: Vector3, icon_name: String, size: float = 0.85, hold: float = 0.8) -> void:
	var s := Sprite3D.new()
	s.texture = Icons.tex(icon_name, 128)
	s.pixel_size = size / 128.0
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.no_depth_test = true
	s.render_priority = 18
	add_child(s)
	s.position = pos
	s.scale = Vector3.ONE * 0.1
	var tw := s.create_tween()
	tw.tween_property(s, "scale", Vector3.ONE * 1.15, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "scale", Vector3.ONE, 0.14)
	tw.parallel().tween_property(s, "position:y", pos.y + 0.5, hold + 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 0.0, 0.25)
	tw.tween_callback(s.queue_free)


## Expanding ring on the ground (landing, unlock).
func ring(pos: Vector3, color := Color(1, 1, 1, 0.9), radius: float = 2.2, time: float = 0.45) -> void:
	var m := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.82
	t.outer_radius = 1.0
	t.rings = 24
	t.ring_segments = 4
	m.mesh = t
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	m.position = pos + Vector3(0, 0.06, 0)
	m.scale = Vector3(0.2, 0.05, 0.2)
	var tw := m.create_tween()
	tw.tween_property(m, "scale", Vector3(radius, 0.05, radius), time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, time)
	tw.tween_callback(m.queue_free)
