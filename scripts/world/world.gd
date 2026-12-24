extends Node3D
## Static scenery: ground layers, the shop building, the farm fence, the street and decorations.
## Everything that never moves is baked into a few meshes to keep draw calls low.

const Models := preload("res://scripts/core/models.gd")
const Content := preload("res://scripts/data/content.gd")
const UI := preload("res://scripts/ui/ui_kit.gd")
const GROUND := preload("res://shaders/ground.gdshader")

const WALL := Color("fff3dc")
const ROAD_Z := 8.2  # north edge of the road
const ROAD_W := 4.4
const CHUNK := 14.0  # size of one baked piece of scenery
const SHORE_Z := 19.0  # where the sea starts in the beach branch

var _parts := []  # static parts with outlines
var _rng := RandomNumberGenerator.new()
var _look: Dictionary = Content.branch_theme(Game.branch)  # colors of the current branch


func _ready() -> void:
	_rng.seed = 7
	_ground()
	_store()
	_farm_fence()
	_street()
	_decor()
	_flush()


# ---------------------------------------------------------------- ground

func _plane(rect: Rect2, y: float, pattern: int, a: Color, b: Color, line := Color.BLACK, scale := 1.0) -> void:
	var m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = rect.size
	m.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = GROUND
	mat.set_shader_parameter("pattern", pattern)
	mat.set_shader_parameter("color_a", a)
	mat.set_shader_parameter("color_b", b)
	mat.set_shader_parameter("color_line", line)
	mat.set_shader_parameter("scale", scale)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = Vector3(rect.get_center().x, y, rect.get_center().y)
	add_child(m)


func _ground() -> void:
	_plane(Rect2(-70, -70, 150, 150), 0.0, 0, (_look["grass"] as Color).lightened(0.05), (_look["grass"] as Color).darkened(0.04), Color.BLACK, 1.7)
	var farm := Content.FARM_RECT
	_plane(farm, 0.004, 0, (_look["farm"] as Color).lightened(0.05), (_look["farm"] as Color).darkened(0.04), Color.BLACK, 1.3)
	_plane(Content.STORE_RECT, 0.008, 1, Color("efe2cb"), Color("e3d3b8"), Color("cdb995"), 1.0)
	_plane(Rect2(-70, ROAD_Z, 150, ROAD_W), 0.004, 2, Color("5f6673"), Color("5f6673"), Color.BLACK, 1.0)
	var paver_a := Color("ddd0ba")
	var paver_b := Color("cfbfa5")
	var joint := Color("bba98f")
	_plane(Rect2(-70, 6.0, 150, 2.2), 0.01, 3, paver_a, paver_b, joint, 0.75)
	_plane(Rect2(-70, ROAD_Z + ROAD_W, 150, 2.0), 0.01, 3, paver_a, paver_b, joint, 0.75)
	_plane(Rect2(11.0, 0.0, 3.0, 6.0), 0.012, 3, paver_a, paver_b, joint, 0.75)
	if _look["scenery"] == "beach":
		# Beyond the road the sand runs into the sea; the line color's alpha carries the shore line (z / 20).
		var foam := Color("ffffff")
		foam.a = SHORE_Z / 20.0
		_plane(Rect2(-70, SHORE_Z, 150, 80.0 - SHORE_Z), 0.006, 5, Color("3fb4dc"), Color("5cc8e8"), foam, 1.6)
	# Entrance mat.
	_parts.append(Models.box(Vector3(2.6, 0.03, 1.2), _look["awning"], Vector3(12.5, 0.02, -0.7), Vector3.ZERO, 0.0))
	_parts.append(Models.box(Vector3(2.2, 0.035, 0.8), (_look["awning"] as Color).lightened(0.25), Vector3(12.5, 0.025, -0.7), Vector3.ZERO, 0.0))


# ---------------------------------------------------------------- shop building

func _wall(from: Vector3, to: Vector3, height: float, thick: float, col := WALL, band := true) -> void:
	var mid := (from + to) * 0.5
	var len := from.distance_to(to)
	var along_x := absf(to.x - from.x) > absf(to.z - from.z)
	var size := Vector3(len, height, thick) if along_x else Vector3(thick, height, len)
	_parts.append(Models.box(size, col, mid + Vector3(0, height * 0.5, 0), Vector3.ZERO, 0.06))
	if band:
		var bh := minf(0.9, height * 0.45)
		var bsize := Vector3(len, bh, thick + 0.04) if along_x else Vector3(thick + 0.04, bh, len)
		_parts.append(Models.box(bsize, _look["band"], mid + Vector3(0, bh * 0.5, 0), Vector3.ZERO, 0.0))
	var tsize := Vector3(len + 0.2, 0.22, thick + 0.22) if along_x else Vector3(thick + 0.22, 0.22, len + 0.2)
	_parts.append(Models.box(tsize, _look["trim"], mid + Vector3(0, height, 0), Vector3.ZERO, 0.05))


func _low_wall(from: Vector3, to: Vector3) -> void:
	var mid := (from + to) * 0.5
	var len := from.distance_to(to)
	var along_x := absf(to.x - from.x) > absf(to.z - from.z)
	var body := Vector3(len, 0.55, 0.42) if along_x else Vector3(0.42, 0.55, len)
	var cap := Vector3(len + 0.1, 0.12, 0.56) if along_x else Vector3(0.56, 0.12, len + 0.1)
	_parts.append(Models.box(body, _look["band"], mid + Vector3(0, 0.275, 0), Vector3.ZERO, 0.05))
	_parts.append(Models.box(cap, WALL, mid + Vector3(0, 0.6, 0), Vector3.ZERO, 0.04))


func _store() -> void:
	var r := Content.STORE_RECT
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	# Back wall and the left wall that separates shop and farm (with an opening near the front).
	_wall(Vector3(x0 - 0.25, 0, z0 - 0.25), Vector3(x1 + 0.25, 0, z0 - 0.25), 3.0, 0.5)
	_wall(Vector3(x0 - 0.25, 0, z0 - 0.25), Vector3(x0 - 0.25, 0, -7.75), 3.0, 0.5)
	_parts.append(Models.box(Vector3(0.75, 3.4, 0.75), _look["trim"], Vector3(x0 - 0.25, 1.7, -7.75), Vector3.ZERO, 0.06))
	# Low planter walls on the camera side so the inside stays visible.
	_low_wall(Vector3(x1 + 0.2, 0, z0 - 0.25), Vector3(x1 + 0.2, 0, 0.2))
	_low_wall(Vector3(x0 - 0.25, 0, 0.2), Vector3(11.0, 0, 0.2))
	_low_wall(Vector3(14.0, 0, 0.2), Vector3(x1 + 0.2, 0, 0.2))
	for p in [Vector3(11.0, 0, 0.2), Vector3(14.0, 0, 0.2), Vector3(x1 + 0.2, 0, 0.2), Vector3(x0 - 0.25, 0, 0.2)]:
		_parts.append(Models.box(Vector3(0.62, 1.25, 0.62), WALL, p + Vector3(0, 0.62, 0), Vector3.ZERO, 0.05))
		_parts.append(Models.box(Vector3(0.74, 0.16, 0.74), _look["trim"], p + Vector3(0, 1.3, 0), Vector3.ZERO, 0.04))
		_parts.append(Models.sphere(0.2, Color("ffd23f"), p + Vector3(0, 1.5, 0), Vector3.ONE, 0.035))
	# Bushes on the low front wall.
	for x in [2.0, 4.5, 7.0, 9.4, 16.0, 18.5]:
		_parts.append_array(Models.at(Models.parts_for("bush"), Vector3(x, 0.62, 0.2), _rng.randf_range(0, 360), 0.55))
	# Striped awning along the back wall.
	for i in 21:
		var c: Color = _look["awning"] if i % 2 == 0 else Color("fff8ec")
		_parts.append(Models.box(Vector3(1.0, 0.1, 1.4), c, Vector3(x0 + 0.5 + i * 0.95, 3.2, z0 + 0.45), Vector3(22, 0, 0), 0.0))
		_parts.append(Models.prism(Vector3(0.95, 0.3, 0.06), c, Vector3(x0 + 0.5 + i * 0.95, 2.78, z0 + 1.1), Vector3(0, 0, 180), 0.02))
	_parts.append(Models.box(Vector3(20.2, 0.12, 0.12), (_look["awning"] as Color).darkened(0.22), Vector3(10, 3.48, z0 - 0.05), Vector3.ZERO, 0.03))
	# Awning on the left wall too.
	for i in 7:
		var c2: Color = _look["awning"] if i % 2 == 0 else Color("fff8ec")
		_parts.append(Models.box(Vector3(1.4, 0.1, 0.95), c2, Vector3(x0 + 0.45, 3.2, z0 + 0.4 + i * 0.95), Vector3(0, 0, -22), 0.0))
		_parts.append(Models.prism(Vector3(0.95, 0.3, 0.06), c2, Vector3(x0 + 1.1, 2.78, z0 + 0.4 + i * 0.95), Vector3(180, 90, 0), 0.02))
	# Sign board on top of the back wall.
	var sign_pos := Vector3(10, 4.3, z0 - 0.2)
	_parts.append(Models.box(Vector3(9.6, 1.7, 0.36), _look["sign"], sign_pos, Vector3.ZERO, 0.07))
	_parts.append(Models.box(Vector3(9.2, 1.35, 0.4), _look["sign_face"], sign_pos, Vector3.ZERO, 0.0))
	for sx in [-4.0, 4.0]:
		_parts.append(Models.box(Vector3(0.2, 1.2, 0.2), Color("3d4651"), Vector3(10 + sx, 3.3, z0 - 0.3), Vector3.ZERO, 0.03))
	_parts.append_array(Models.at(Models.parts_for("tomato"), sign_pos + Vector3(-4.1, 0.55, 0.3), 0, 1.6))
	_parts.append_array(Models.at(Models.parts_for("corn"), sign_pos + Vector3(4.1, 0.55, 0.3), -30, 1.4))
	_sign_text(sign_pos + Vector3(0, -0.02, 0.21))
	# Inside details: plants in corners, a clock and posters on the back wall.
	for p in [Vector3(0.7, 0, -13.3), Vector3(19.3, 0, -13.3), Vector3(19.3, 0, -0.8)]:
		_parts.append(Models.cyl(0.32, 0.25, 0.5, Color("d9774a"), p + Vector3(0, 0.25, 0), Vector3.ZERO, 0.04))
		_parts.append(Models.blob(0.46, Color("4fb83a"), p + Vector3(0, 0.82, 0), Vector3(1, 1.15, 1), int(p.x), 0.15, 0.04))
		for k in 5:
			_parts.append(Models.blade(0.6, 0.2, Models.LEAF_LIGHT, p + Vector3(0, 0.85, 0), Vector3(0, k * 72.0 + p.x, 0), 0.4, 0.25))
	_parts.append(Models.cyl(0.42, 0.42, 0.1, Color.WHITE, Vector3(17.5, 2.3, z0 + 0.05), Vector3(90, 0, 0), 0.04, 18))
	_parts.append(Models.box(Vector3(0.06, 0.28, 0.04), Models.DARK, Vector3(17.5, 2.38, z0 + 0.12), Vector3.ZERO, 0.0))
	_parts.append(Models.box(Vector3(0.22, 0.06, 0.04), Models.DARK, Vector3(17.58, 2.3, z0 + 0.12), Vector3.ZERO, 0.0))


func _sign_text(pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = "MİNİ BAKKAL"
	l.font = UI.font_3d(800)
	l.font_size = 150
	l.outline_size = 26
	l.modulate = Color("fff8ec")
	l.outline_modulate = (_look["sign"] as Color).darkened(0.35)
	l.pixel_size = 0.0072
	l.double_sided = false
	l.shaded = false
	l.position = pos + Vector3(0, 0, 0.05)
	add_child(l)


# ---------------------------------------------------------------- farm

func _fence_line(from: Vector3, to: Vector3) -> void:
	var len := from.distance_to(to)
	var n := maxi(1, roundi(len / 1.1))
	var dir := (to - from).normalized()
	var yaw := rad_to_deg(atan2(dir.x, dir.z))
	for i in n + 1:
		var p := from.lerp(to, float(i) / n)
		_parts.append(Models.box(Vector3(0.16, 0.85, 0.16), Models.WOOD_LIGHT, p + Vector3(0, 0.42, 0), Vector3(0, yaw, 0), 0.035))
		_parts.append(Models.prism(Vector3(0.16, 0.12, 0.16), Models.WOOD_LIGHT, p + Vector3(0, 0.9, 0), Vector3(0, yaw, 0), 0.03))
	var mid := (from + to) * 0.5
	for h in [0.32, 0.62]:
		_parts.append(Models.box(Vector3(0.08, 0.1, len), Models.WOOD, mid + Vector3(0, h, 0), Vector3(0, yaw, 0), 0.03))


func _farm_fence() -> void:
	var f := Content.FARM_RECT
	var x0 := f.position.x
	var z0 := f.position.y
	var z1 := f.end.y
	_fence_line(Vector3(x0, 0, z1), Vector3(-0.25, 0, z1))
	_fence_line(Vector3(x0, 0, z0), Vector3(x0, 0, z1))
	_fence_line(Vector3(x0, 0, z0), Vector3(-0.25, 0, z0))
	_fence_line(Vector3(-0.25, 0, 0.2), Vector3(-0.25, 0, z1))
	# Behind the shop the farm reaches further back than the building.
	_fence_line(Vector3(-0.25, 0, z0), Vector3(-0.25, 0, Content.STORE_RECT.position.y - 0.5))
	# Farm props: hay bales, a scarecrow and a water trough.
	for p in [Vector3(-14.4, 0, 2.4), Vector3(-13.3, 0, 2.6), Vector3(-14.0, 0.62, 2.5)]:
		_parts.append(Models.cyl(0.42, 0.42, 0.9, Color("f2c94c"), p + Vector3(0, 0.42, 0), Vector3(0, 0, 90), 0.04, 12))
		_parts.append(Models.cyl(0.43, 0.43, 0.12, Color("d9a92e"), p + Vector3(0, 0.42, 0), Vector3(0, 0, 90), 0.0, 12))
	var sc := Vector3(-2.0, 0, 2.3)
	_parts.append(Models.box(Vector3(0.12, 1.9, 0.12), Models.WOOD_DARK, sc + Vector3(0, 0.95, 0), Vector3.ZERO, 0.03))
	_parts.append(Models.box(Vector3(1.3, 0.12, 0.12), Models.WOOD_DARK, sc + Vector3(0, 1.45, 0), Vector3.ZERO, 0.03))
	_parts.append(Models.box(Vector3(0.6, 0.7, 0.35), Color("4aa3f0"), sc + Vector3(0, 1.3, 0), Vector3.ZERO, 0.04))
	_parts.append(Models.box(Vector3(0.62, 0.08, 0.37), Models.RED, sc + Vector3(0, 1.12, 0), Vector3.ZERO, 0.0))
	for sx in [-1.0, 1.0]:
		_parts.append(Models.taper(Vector3(0.3, 0.42, 0.26), Vector2(0.7, 0.8), Color("4aa3f0"), sc + Vector3(0.42 * sx, 1.45, 0), Vector3(0, 0, -90.0 * sx), 0.03))
		for k in 3:
			_parts.append(Models.box(Vector3(0.2, 0.03, 0.03), Color("f2c94c"), sc + Vector3(0.7 * sx, 1.42 + k * 0.035, -0.04 + k * 0.04), Vector3(0, 20.0 * (k - 1), 0), 0.0))
		_parts.append(Models.box(Vector3(0.05, 0.08, 0.04), Models.DARK, sc + Vector3(0.09 * sx, 1.98, 0.25), Vector3.ZERO, 0.0))
	_parts.append(Models.sphere(0.27, Color("f2d28c"), sc + Vector3(0, 1.93, 0), Vector3.ONE, 0.035))
	_parts.append(Models.cyl(0.42, 0.46, 0.05, Color("e8b54a"), sc + Vector3(0, 2.13, 0), Vector3(-8, 0, 0), 0.03, 9))
	_parts.append(Models.cyl(0.1, 0.26, 0.3, Color("e8b54a"), sc + Vector3(0, 2.29, -0.02), Vector3(-8, 0, 0), 0.03, 8))
	_parts.append(Models.box(Vector3(1.6, 0.45, 0.6), Models.WOOD, Vector3(-4.6, 0.22, -15.2), Vector3.ZERO, 0.04))
	_parts.append(Models.box(Vector3(1.4, 0.05, 0.42), Color("6ec6f0"), Vector3(-4.6, 0.43, -15.2), Vector3.ZERO, 0.0))


# ---------------------------------------------------------------- street

func _street() -> void:
	var cz := ROAD_Z + ROAD_W * 0.5
	for x in range(-60, 80, 4):
		_parts.append(Models.box(Vector3(2.0, 0.02, 0.18), Color("f6f1e4"), Vector3(x, 0.012, cz), Vector3.ZERO, 0.0))
	for i in 7:
		_parts.append(Models.box(Vector3(0.42, 0.02, ROAD_W - 0.5), Color("f6f1e4"), Vector3(11.0 + i * 0.58, 0.014, cz), Vector3.ZERO, 0.0))
	for z in [ROAD_Z, ROAD_Z + ROAD_W]:
		_parts.append(Models.box(Vector3(150, 0.14, 0.22), Color("c9c2b6"), Vector3(5, 0.07, z), Vector3.ZERO, 0.0))
	# Street lamps and benches on the near sidewalk.
	for x in [-14.0, -2.0, 6.0, 19.0, 27.0]:
		_parts.append_array(Models.at(Models.parts_for("lamp"), Vector3(x, 0, 7.75), 180))
	_parts.append_array(Models.at(Models.parts_for("bench"), Vector3(8.5, 0, 6.6), 180))
	_parts.append_array(Models.at(Models.parts_for("bench"), Vector3(-8.0, 0, 6.6), 180))
	_across_the_street()


## The far side of the road gives every branch its own place in town.
func _across_the_street() -> void:
	match _look["scenery"]:
		"beach":
			for i in 9:
				var x := -24.0 + i * 7.5
				_place("parasol:%d" % i, Vector3(x, 0, 16.4), 20.0 + i * 30.0)
				if i % 2 == 0:
					_place("sunbed:%d" % i, Vector3(x + 2.6, 0, 16.9), 160.0)
				else:
					_place("palm", Vector3(x + 3.6, 0, 15.6), i * 70.0, 1.1)
			for q in [Vector3(-4, 0, 17.6), Vector3(9.5, 0, 17.8), Vector3(23, 0, 17.4)]:
				_place("beach_ball", q)
			for i in 6:
				_place("boat:%d" % i, Vector3(-22.0 + i * 11.0, 0, 23.5 + (i % 3) * 3.0), 60.0 + i * 35.0, 1.2)
		"highland":
			_houses("cabin", Vector2(12.0, 14.5))
			for i in 6:
				_place("sheep", Vector3(-19.0 + i * 9.5, 0, 15.9 + (i % 2) * 0.9), i * 65.0)
				_place("pine", Vector3(-16.0 + i * 11.5, 0, 17.6), i * 50.0)
		"bazaar":
			_houses("stone", Vector2(7.6, 9.0), 21.5)
			for i in 9:
				_place("stall:%d" % i, Vector3(-22.0 + i * 6.4, 0, 16.4), 0.0)
				_place("jars", Vector3(-19.4 + i * 6.4, 0, 16.2), i * 80.0)
		_:
			_houses("town", Vector2(8.0, 10.0))


func _houses(style: String, gap: Vector2, z := 18.5) -> void:
	var x := -26.0
	var i := 0
	while x < 40.0:
		_place("house:%d:%s" % [i, style], Vector3(x, 0, z))
		x += _rng.randf_range(gap.x, gap.y)
		i += 1


func _place(key: String, pos: Vector3, yaw := 0.0, scl := 1.0) -> void:
	_parts.append_array(Models.at(Models.parts_for(key), pos, yaw, scl))


# ---------------------------------------------------------------- decorations

func _scatter(key: String, area: Rect2, count: int, avoid: Array, scale_range := Vector2(0.85, 1.2)) -> void:
	var tries := 0
	var placed := 0
	while placed < count and tries < count * 20:
		tries += 1
		var p := Vector3(_rng.randf_range(area.position.x, area.end.x), 0, _rng.randf_range(area.position.y, area.end.y))
		var ok := true
		for r in avoid:
			if (r as Rect2).has_point(Vector2(p.x, p.z)):
				ok = false
				break
		if not ok:
			continue
		_parts.append_array(Models.at(Models.parts_for(key), p, _rng.randf_range(0, 360), _rng.randf_range(scale_range.x, scale_range.y)))
		placed += 1


func _decor() -> void:
	var play := Rect2(-16.5, -17.0, 38.0, 23.5)
	var road := Rect2(-80, 5.6, 160, 9.6)
	var houses := Rect2(-40, 15.6, 90, 6.0)
	var avoid := [play, road, houses]
	# Three kinds of trees per place: the first two fill the back, the third stands alone in the yard.
	var trees: Array = {
		"beach": ["palm", "palm", "palm"],
		"highland": ["pine", "pine", "tree:2"],
		"bazaar": ["cypress", "tree:1", "cypress"],
	}.get(_look["scenery"], ["tree:0", "pine", "tree:1"])
	_scatter(trees[0], Rect2(-30, -30, 62, 13), 18, avoid)
	_scatter(trees[1], Rect2(-30, -30, 62, 12), 10, avoid)
	_scatter(trees[2], Rect2(-30, -16, 12, 22), 8, avoid)
	_scatter(trees[1], Rect2(22, -16, 10, 22), 6, avoid)
	_scatter(trees[0], Rect2(22, -16, 10, 22), 5, avoid)
	_scatter("bush", Rect2(-26, -20, 56, 26), 12, avoid, Vector2(0.7, 1.1))
	_scatter("rock:0", Rect2(-26, -20, 56, 26), 5, avoid, Vector2(0.6, 1.0))
	_scatter("rock:3", Rect2(-26, -20, 56, 26), 5, avoid, Vector2(0.7, 1.3))
	if _look["scenery"] != "beach":
		_scatter(trees[0], Rect2(-40, 23, 90, 9), 14, [])
	if _look["scenery"] == "highland":
		_scatter("stump", Rect2(-24, -18, 52, 24), 6, avoid)
		_scatter("sheep", Rect2(21.5, -14, 8, 18), 4, avoid)
	# Tufts of grass break up the open lawns.
	for i in 2:
		_scatter("grass:%d" % i, Rect2(-0.0, 1.0, 20.0, 4.4), 14, [Rect2(8.2, 0.0, 12.0, 7.0)], Vector2(0.8, 1.3))
		_scatter("grass:%d" % i, Rect2(-15.5, -15.5, 14.0, 17.0), 12, [Rect2(-13.5, -14.0, 12.5, 14.5)], Vector2(0.8, 1.3))
		_scatter("grass:%d" % i, Rect2(-26, -22, 56, 28), 20, avoid, Vector2(0.9, 1.5))
	# Front yard: flower beds either side of the entrance path, bushes along the sidewalk.
	for x in [2.0, 5.0, 8.0]:
		_place("flowers:%d" % (int(x) % 4), Vector3(x, 0, 2.2), x * 40.0, 1.25)
		_place("flowers:%d" % (int(x + 1.0) % 4), Vector3(x + 0.55, 0, 2.55), x * 70.0, 0.95)
	for x in [1.0, 3.5, 6.5]:
		_place("bush", Vector3(x, 0, 4.6), x * 25.0, 0.7)
	_place(trees[2], Vector3(22.5, 0, 3.0), 30)
	_place(trees[2], Vector3(-17.5, 0, 4.5), 60)


## Bakes the scenery in square chunks: few draw calls, and what is off screen is culled.
func _flush() -> void:
	var chunks := {}
	for p in _parts:
		var o: Vector3 = (p["xf"] as Transform3D).origin
		var key := Vector2i(floori(o.x / CHUNK), floori(o.z / CHUNK))
		if not chunks.has(key):
			chunks[key] = []
		chunks[key].append(p)
	for key in chunks:
		var mi := Models.instance_mesh(Models.bake(chunks[key]), true)
		mi.name = "Static_%d_%d" % [key.x, key.y]
		add_child(mi)
	_parts.clear()


# ---------------------------------------------------------------- collision and navigation

## Invisible walls that keep the player inside the playable area.
func build_colliders() -> void:
	var body := StaticBody3D.new()
	body.name = "Walls"
	add_child(body)
	var r := Content.STORE_RECT
	var f := Content.FARM_RECT
	var boxes := [
		Rect2(r.position.x - 0.5, r.position.y - 0.5, r.size.x + 1.0, 0.5),  # back wall
		Rect2(-0.5, r.position.y - 0.5, 0.5, r.position.y * -1.0 - 7.25),  # left wall (store/farm)
		Rect2(r.end.x, r.position.y - 0.5, 0.45, 14.9),  # right low wall
		Rect2(-0.5, 0.0, 11.5, 0.42),  # front wall left part
		Rect2(14.0, 0.0, 6.45, 0.42),  # front wall right part
		Rect2(f.position.x - 0.3, f.end.y - 0.15, f.size.x + 0.3, 0.3),  # farm front fence
		Rect2(f.position.x - 0.3, f.position.y - 0.3, 0.3, f.size.y + 0.3),  # farm left fence
		Rect2(f.position.x - 0.3, f.position.y - 0.3, f.size.x + 0.3, 0.3),  # farm back fence
		Rect2(-0.4, 0.2, 0.3, f.end.y - 0.2),  # fence between farm and front yard
		Rect2(-0.4, f.position.y, 0.3, r.position.y - f.position.y),  # farm fence behind the shop
		Rect2(-0.5, 5.9, 21.5, 0.4),  # sidewalk edge (player stays in the front yard)
		Rect2(20.45, 0.0, 0.4, 6.3),  # front yard right edge
	]
	for b in boxes:
		var rect: Rect2 = b
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(rect.size.x, 3.0, rect.size.y)
		cs.shape = shape
		cs.position = Vector3(rect.get_center().x, 1.5, rect.get_center().y)
		body.add_child(cs)


## Carves walkable areas for customers and staff.
func setup_nav(nav) -> void:
	var r := Content.STORE_RECT
	var f := Content.FARM_RECT
	nav.set_rect(Rect2(r.position.x + 0.3, r.position.y + 0.3, r.size.x - 0.6, r.size.y - 0.6), false)
	# The farm stops short of the fence/wall line at x = -0.5..0 so that paths between the farm and
	# the shop can only use the opening below (0.5 m cells would otherwise join across the wall).
	nav.set_rect(Rect2(f.position.x + 0.4, f.position.y + 0.4, f.size.x - 0.9, f.size.y - 0.8), false)
	nav.set_rect(Rect2(-0.9, -7.5, 1.6, 7.2), false)  # opening between farm and shop
	nav.set_rect(Rect2(11.3, -0.6, 2.4, 7.0), false)  # entrance path
	nav.set_rect(Rect2(13.2, 2.4, 6.6, 2.5), false)  # yard where the delivery truck parks
	nav.set_rect(Rect2(-40, 6.2, 90, 1.8), false)  # sidewalk
