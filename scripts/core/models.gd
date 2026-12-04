extends RefCounted
## Procedural low-poly models.
##
## A model is a list of primitive parts (box, sphere, capsule, cylinder, prism). Parts are baked
## into a single ArrayMesh with vertex colors and a per-vertex outline offset (CUSTOM0), so each
## model costs one draw call plus its outline pass no matter how many parts it has.
## Models face +Z and stand on y = 0.

const TOON := preload("res://shaders/toon.gdshader")
const OUTLINE := preload("res://shaders/outline.gdshader")

# Palette
const WOOD := Color("c98a4b")
const WOOD_DARK := Color("8f5a2e")
const WOOD_LIGHT := Color("e9b97c")
const LEAF := Color("5cbf3a")
const LEAF_DARK := Color("3f9a2c")
const LEAF_LIGHT := Color("86d64a")
const SOIL := Color("7a4b2a")
const SOIL_DARK := Color("5b371e")
const RED := Color("ea4a3f")
const RED_DARK := Color("b9332c")
const WHITE := Color("fbf7ef")
const CREAM := Color("fff1d6")
const METAL := Color("bfcad2")
const METAL_DARK := Color("6f7d88")
const TEAL := Color("39c6ad")
const YELLOW := Color("ffd23f")
const ORANGE := Color("ff9a2e")
const BLUE := Color("4aa3f0")
const DARK := Color("2b1d16")
const SKIN_TONES := [Color("ffd7b5"), Color("f1c27d"), Color("e0ac69"), Color("c68642"), Color("8d5524")]

# Heights used to stack items on top of each other.
const ITEM_HEIGHT := {
	"tomato": 0.3, "egg": 0.34, "corn": 0.24, "milk": 0.44, "popcorn": 0.36, "ketchup": 0.38,
	"cheese": 0.24, "cash": 0.1,
}

static var _cache := {}
static var _material: ShaderMaterial
static var _outline_material: ShaderMaterial


# ---------------------------------------------------------------- part constructors

static func _xf(pos: Vector3, rot_deg: Vector3, scl: Vector3) -> Transform3D:
	var b := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	return Transform3D(b * Basis.from_scale(scl) if scl != Vector3.ONE else b, pos)


static func box(size: Vector3, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, outline := 0.05) -> Dictionary:
	return {"t": "box", "size": size, "color": color, "xf": _xf(pos, rot, Vector3.ONE), "o": outline}


static func sphere(radius: float, color: Color, pos := Vector3.ZERO, scl := Vector3.ONE, outline := 0.045, rot := Vector3.ZERO) -> Dictionary:
	return {"t": "sphere", "r": radius, "color": color, "xf": _xf(pos, rot, scl), "o": outline}


static func capsule(radius: float, height: float, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, outline := 0.05) -> Dictionary:
	return {"t": "capsule", "r": radius, "h": height, "color": color, "xf": _xf(pos, rot, Vector3.ONE), "o": outline}


static func cyl(top: float, bottom: float, height: float, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, outline := 0.045, segments := 14) -> Dictionary:
	return {"t": "cyl", "top": top, "bottom": bottom, "h": height, "color": color, "xf": _xf(pos, rot, Vector3.ONE), "o": outline, "seg": segments}


static func prism(size: Vector3, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, outline := 0.05, peak := 0.5) -> Dictionary:
	return {"t": "prism", "size": size, "color": color, "xf": _xf(pos, rot, Vector3.ONE), "o": outline, "peak": peak}


## Moves a list of parts by a transform (used to place sub-models and to batch static scenery).
static func transformed(parts: Array, xf: Transform3D) -> Array:
	var out := []
	for p in parts:
		var q: Dictionary = p.duplicate()
		q["xf"] = xf * (p["xf"] as Transform3D)
		out.append(q)
	return out


static func at(parts: Array, pos: Vector3, rot_y_deg := 0.0, scl := 1.0) -> Array:
	return transformed(parts, Transform3D(Basis(Vector3.UP, deg_to_rad(rot_y_deg)).scaled(Vector3.ONE * scl), pos))


# ---------------------------------------------------------------- baking

static func _primitive_arrays(p: Dictionary) -> Array:
	var m: PrimitiveMesh
	match p["t"]:
		"box":
			var b := BoxMesh.new()
			b.size = p["size"]
			m = b
		"sphere":
			var s := SphereMesh.new()
			s.radius = p["r"]
			s.height = p["r"] * 2.0
			s.radial_segments = 14
			s.rings = 7
			m = s
		"capsule":
			var c := CapsuleMesh.new()
			c.radius = p["r"]
			c.height = maxf(p["h"], p["r"] * 2.0 + 0.001)
			c.radial_segments = 14
			c.rings = 4
			m = c
		"cyl":
			var y := CylinderMesh.new()
			y.top_radius = p["top"]
			y.bottom_radius = p["bottom"]
			y.height = p["h"]
			y.radial_segments = p["seg"]
			y.rings = 1
			m = y
		"prism":
			var r := PrismMesh.new()
			r.size = p["size"]
			r.left_to_right = p["peak"]
			m = r
	return m.get_mesh_arrays()


## Outline offset for a vertex in primitive space: gives an even line width per primitive type.
static func _outline_offset(p: Dictionary, v: Vector3, n: Vector3) -> Vector3:
	var t: float = p["o"]
	if t <= 0.0:
		return Vector3.ZERO
	match p["t"]:
		"box":
			return Vector3(signf(v.x), signf(v.y), signf(v.z)) * t
		"prism":
			var sz: Vector3 = p["size"]
			var cx: float = (float(p["peak"]) - 0.5) * sz.x
			return Vector3(signf(v.x - cx * (v.y + sz.y * 0.5) / sz.y), signf(v.y), signf(v.z)) * t
		"sphere":
			return v.normalized() * t
		"capsule":
			var half := maxf(float(p["h"]) * 0.5 - float(p["r"]), 0.0)
			var c := Vector3(0, clampf(v.y, -half, half), 0)
			var d := v - c
			return (d.normalized() if d.length() > 0.0001 else n) * t
		"cyl":
			var xz := Vector2(v.x, v.z)
			var h := xz.normalized() if xz.length() > 0.0001 else Vector2.ZERO
			return Vector3(h.x, signf(v.y), h.y) * t
	return n * t


static func bake(parts: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var custom := PackedFloat32Array()
	var indices := PackedInt32Array()
	for p in parts:
		var arrays := _primitive_arrays(p)
		var pv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var pi: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var xf: Transform3D = p["xf"]
		var nb := xf.basis.inverse().transposed()
		var ob := xf.basis.orthonormalized()
		var col: Color = (p["color"] as Color).srgb_to_linear()
		var base := verts.size()
		for i in pv.size():
			verts.append(xf * pv[i])
			normals.append((nb * pn[i]).normalized())
			colors.append(col)
			var off := ob * _outline_offset(p, pv[i], pn[i])
			custom.append(off.x)
			custom.append(off.y)
			custom.append(off.z)
			custom.append(0.0)
		for i in pi:
			indices.append(base + i)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_CUSTOM0] = custom
	arr[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh


static func material() -> ShaderMaterial:
	if _material == null:
		_outline_material = ShaderMaterial.new()
		_outline_material.shader = OUTLINE
		_material = ShaderMaterial.new()
		_material.shader = TOON
		_material.next_pass = _outline_material
	return _material


## A separate material instance, for objects that flash or get tinted.
static func unique_material() -> ShaderMaterial:
	var m: ShaderMaterial = material().duplicate()
	m.next_pass = _outline_material
	return m


static func mesh(key: String) -> ArrayMesh:
	if not _cache.has(key):
		_cache[key] = bake(parts_for(key))
	return _cache[key]


static func instance_mesh(m: Mesh, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func make(key: String, shadows := true) -> MeshInstance3D:
	return instance_mesh(mesh(key), shadows)


static func item(product: String) -> MeshInstance3D:
	return make(product, false)


static func item_height(product: String) -> float:
	return float(ITEM_HEIGHT.get(product, 0.3))


# ---------------------------------------------------------------- model library

static func parts_for(key: String) -> Array:
	var args := key.split(":")
	match args[0]:
		"tomato": return _tomato()
		"egg": return _egg()
		"corn": return _corn()
		"milk": return _milk()
		"popcorn": return _popcorn()
		"ketchup": return _ketchup()
		"cheese": return _cheese()
		"cash": return _cash()
		"basket": return _basket()
		"bag": return _bag()
		"shelf": return _shelf(args[1] if args.size() > 1 else "tomato")
		"counter": return _counter()
		"bed": return _bed()
		"plant_tomato": return _plant_tomato()
		"plant_corn": return _plant_corn()
		"coop": return _coop()
		"barn": return _barn()
		"chicken": return _chicken()
		"cow": return _cow()
		"crate": return _crate()
		"machine_popcorn": return _machine_popcorn()
		"machine_ketchup": return _machine_ketchup()
		"machine_cheese": return _machine_cheese()
		"tray": return _tray()
		"trash": return _trash()
		"tree": return _tree(int(args[1]) if args.size() > 1 else 0)
		"pine": return _pine()
		"bush": return _bush()
		"flowers": return _flowers(int(args[1]) if args.size() > 1 else 0)
		"rock": return _rock()
		"lamp": return _lamp()
		"bench": return _bench()
		"car": return _car(Color(args[1]) if args.size() > 1 else RED, int(args[2]) if args.size() > 2 else 0)
		"arrow": return _arrow()
		"gift": return _gift()
		"torso": return _torso(args)
		"arm": return _arm(Color(args[1]), Color(args[2]))
		"leg": return _leg(Color(args[1]))
		"icon_bed_tomato": return _bed() + at(_plant_tomato(), Vector3(-0.65, 0.28, 0), 0, 1.2) + at(_plant_tomato(), Vector3(0.65, 0.28, 0), 0, 1.2) + at(_tomato(), Vector3(-0.5, 0.75, 0.2), 0, 1.5) + at(_tomato(), Vector3(0.8, 0.7, 0.25), 0, 1.5)
		"icon_bed_corn": return _bed() + at(_plant_corn(), Vector3(-0.65, 0.28, 0), 0, 1.0) + at(_plant_corn(), Vector3(0.65, 0.28, 0), 40, 1.0)
		"icon_coop": return _coop() + at(_chicken(), Vector3(0.4, 0, 0.6), 30, 1.3)
		"icon_barn": return _barn() + at(_cow(), Vector3(0.0, 0, 1.3), 60, 0.9)
		"pad_corner": return [box(Vector3(0.7, 0.04, 0.14), WHITE, Vector3(0.28, 0, 0), Vector3.ZERO, 0.0), box(Vector3(0.14, 0.04, 0.7), WHITE, Vector3(0, 0, 0.28), Vector3.ZERO, 0.0)]
	push_error("Unknown model: " + key)
	return [box(Vector3.ONE * 0.4, Color.MAGENTA)]


# ---- products (about 0.3 - 0.45 units tall, base at y = 0)

static func _tomato() -> Array:
	return [
		sphere(0.17, RED, Vector3(0, 0.14, 0), Vector3(1.0, 0.82, 1.0), 0.032),
		box(Vector3(0.2, 0.03, 0.06), LEAF_DARK, Vector3(0, 0.27, 0), Vector3(0, 0, 0), 0.0),
		box(Vector3(0.06, 0.03, 0.2), LEAF_DARK, Vector3(0, 0.27, 0), Vector3(0, 0, 0), 0.0),
		cyl(0.02, 0.025, 0.07, LEAF_DARK, Vector3(0, 0.3, 0), Vector3.ZERO, 0.0, 6),
		sphere(0.045, Color("ff8a7a"), Vector3(0.06, 0.2, 0.11), Vector3.ONE, 0.0),
	]


static func _egg() -> Array:
	return [
		sphere(0.13, Color("fff6e4"), Vector3(0, 0.165, 0), Vector3(1.0, 1.27, 1.0), 0.03),
		sphere(0.035, WHITE, Vector3(0.04, 0.24, 0.09), Vector3.ONE, 0.0),
	]


static func _corn() -> Array:
	return [
		capsule(0.095, 0.44, Color("ffd23f"), Vector3(0, 0.11, 0), Vector3(0, 0, 90), 0.03),
		box(Vector3(0.3, 0.05, 0.13), LEAF, Vector3(-0.08, 0.07, 0.07), Vector3(0, -18, 8), 0.025),
		box(Vector3(0.3, 0.05, 0.13), LEAF, Vector3(-0.08, 0.07, -0.07), Vector3(0, 18, 8), 0.025),
		cyl(0.035, 0.045, 0.08, LEAF_DARK, Vector3(-0.26, 0.11, 0), Vector3(0, 0, 90), 0.02, 6),
	]


static func _milk() -> Array:
	return [
		cyl(0.11, 0.11, 0.26, WHITE, Vector3(0, 0.13, 0), Vector3.ZERO, 0.03),
		cyl(0.112, 0.112, 0.1, BLUE, Vector3(0, 0.15, 0), Vector3.ZERO, 0.0),
		cyl(0.06, 0.1, 0.08, WHITE, Vector3(0, 0.3, 0), Vector3.ZERO, 0.03),
		cyl(0.065, 0.065, 0.06, BLUE, Vector3(0, 0.37, 0), Vector3.ZERO, 0.025),
	]


static func _popcorn() -> Array:
	var parts := [
		cyl(0.15, 0.11, 0.24, RED, Vector3(0, 0.12, 0), Vector3.ZERO, 0.03, 12),
		cyl(0.152, 0.13, 0.08, WHITE, Vector3(0, 0.12, 0), Vector3.ZERO, 0.0, 12),
	]
	for i in 7:
		var a := TAU * i / 7.0
		parts.append(sphere(0.06, CREAM, Vector3(cos(a) * 0.08, 0.27 + 0.02 * (i % 2), sin(a) * 0.08), Vector3.ONE, 0.02))
	parts.append(sphere(0.065, Color("fff7cf"), Vector3(0, 0.31, 0), Vector3.ONE, 0.02))
	return parts


static func _ketchup() -> Array:
	return [
		cyl(0.1, 0.1, 0.26, RED, Vector3(0, 0.13, 0), Vector3.ZERO, 0.03),
		cyl(0.102, 0.102, 0.1, WHITE, Vector3(0, 0.13, 0), Vector3.ZERO, 0.0),
		cyl(0.05, 0.09, 0.06, RED, Vector3(0, 0.29, 0), Vector3.ZERO, 0.025),
		cyl(0.045, 0.05, 0.06, WHITE, Vector3(0, 0.34, 0), Vector3.ZERO, 0.025),
	]


static func _cheese() -> Array:
	var c := Color("ffcc3d")
	return [
		prism(Vector3(0.42, 0.22, 0.3), c, Vector3(0, 0.11, 0), Vector3(0, 0, 0), 0.03, 0.0),
		sphere(0.04, Color("e6a91f"), Vector3(-0.1, 0.08, 0.15), Vector3(1, 1, 0.3), 0.0),
		sphere(0.03, Color("e6a91f"), Vector3(0.02, 0.05, 0.15), Vector3(1, 1, 0.3), 0.0),
		sphere(0.025, Color("e6a91f"), Vector3(-0.15, 0.16, 0.15), Vector3(1, 1, 0.3), 0.0),
	]


static func _cash() -> Array:
	return [
		box(Vector3(0.36, 0.09, 0.2), Color("5bbf4b"), Vector3(0, 0.045, 0), Vector3.ZERO, 0.022),
		box(Vector3(0.09, 0.095, 0.205), Color("d9f5c8"), Vector3(0, 0.045, 0), Vector3.ZERO, 0.0),
	]


static func _basket() -> Array:
	return [
		box(Vector3(0.46, 0.2, 0.32), RED, Vector3(0, 0.1, 0), Vector3.ZERO, 0.03),
		box(Vector3(0.04, 0.22, 0.04), RED_DARK, Vector3(-0.18, 0.3, 0), Vector3(0, 0, -20), 0.02),
		box(Vector3(0.04, 0.22, 0.04), RED_DARK, Vector3(0.18, 0.3, 0), Vector3(0, 0, 20), 0.02),
		box(Vector3(0.3, 0.04, 0.04), RED_DARK, Vector3(0, 0.4, 0), Vector3.ZERO, 0.02),
	]


static func _bag() -> Array:
	return [
		box(Vector3(0.34, 0.38, 0.24), Color("d9a066"), Vector3(0, 0.19, 0), Vector3.ZERO, 0.03),
		box(Vector3(0.36, 0.06, 0.26), Color("c08a52"), Vector3(0, 0.36, 0), Vector3.ZERO, 0.0),
	]


# ---- store furniture

static func _shelf(product: String) -> Array:
	var accent: Color = {
		"tomato": RED, "egg": Color("f2c14e"), "corn": YELLOW, "milk": BLUE, "popcorn": Color("ff6b6b"),
		"ketchup": RED_DARK, "cheese": ORANGE,
	}.get(product, TEAL)
	return [
		box(Vector3(2.6, 0.72, 0.95), WOOD, Vector3(0, 0.36, 0), Vector3.ZERO, 0.05),
		box(Vector3(2.62, 0.22, 0.04), accent, Vector3(0, 0.46, 0.48), Vector3.ZERO, 0.0),
		box(Vector3(2.75, 0.1, 1.05), WOOD_LIGHT, Vector3(0, 0.77, 0), Vector3.ZERO, 0.05),
		box(Vector3(2.75, 0.55, 0.1), WOOD_DARK, Vector3(0, 1.05, -0.48), Vector3.ZERO, 0.05),
		box(Vector3(0.1, 0.3, 1.05), WOOD_DARK, Vector3(-1.33, 0.95, 0), Vector3.ZERO, 0.04),
		box(Vector3(0.1, 0.3, 1.05), WOOD_DARK, Vector3(1.33, 0.95, 0), Vector3.ZERO, 0.04),
	]


static func _counter() -> Array:
	return [
		box(Vector3(3.0, 0.95, 1.05), TEAL, Vector3(0, 0.475, 0), Vector3.ZERO, 0.055),
		box(Vector3(3.0, 0.3, 0.04), Color("2f9e8a"), Vector3(0, 0.5, 0.53), Vector3.ZERO, 0.0),
		box(Vector3(3.15, 0.1, 1.2), WHITE, Vector3(0, 1.0, 0), Vector3.ZERO, 0.05),
		box(Vector3(0.75, 0.32, 0.55), Color("4a5560"), Vector3(-0.9, 1.21, -0.15), Vector3.ZERO, 0.04),
		box(Vector3(0.62, 0.36, 0.06), Color("8ff0ff"), Vector3(-0.9, 1.55, -0.3), Vector3(-15, 0, 0), 0.03),
		box(Vector3(0.6, 0.08, 0.4), Color("2f3740"), Vector3(-0.9, 1.06, 0.12), Vector3.ZERO, 0.0),
		box(Vector3(1.3, 0.04, 0.8), Color("3c3c46"), Vector3(0.6, 1.07, 0), Vector3.ZERO, 0.0),
	]


static func _tray() -> Array:
	return [
		box(Vector3(1.25, 0.18, 1.05), METAL_DARK, Vector3(0, 0.09, 0), Vector3.ZERO, 0.04),
		box(Vector3(1.15, 0.04, 0.95), METAL, Vector3(0, 0.19, 0), Vector3.ZERO, 0.0),
	]


static func _trash() -> Array:
	return [
		cyl(0.36, 0.3, 0.8, RED, Vector3(0, 0.4, 0), Vector3.ZERO, 0.045),
		cyl(0.4, 0.4, 0.1, RED_DARK, Vector3(0, 0.84, 0), Vector3.ZERO, 0.04),
		box(Vector3(0.2, 0.06, 0.08), RED_DARK, Vector3(0, 0.92, 0), Vector3.ZERO, 0.02),
		box(Vector3(0.22, 0.3, 0.02), WHITE, Vector3(0, 0.45, 0.34), Vector3(-5, 0, 0), 0.0),
	]


# ---- farm

static func _bed() -> Array:
	var parts := [box(Vector3(2.6, 0.26, 1.9), SOIL, Vector3(0, 0.13, 0), Vector3.ZERO, 0.0)]
	for x in [-0.65, 0.65]:
		parts.append(box(Vector3(1.0, 0.06, 1.6), SOIL_DARK, Vector3(x, 0.27, 0), Vector3.ZERO, 0.0))
	for z in [-1.0, 1.0]:
		parts.append(box(Vector3(2.8, 0.3, 0.14), WOOD, Vector3(0, 0.15, z), Vector3.ZERO, 0.04))
	for x in [-1.37, 1.37]:
		parts.append(box(Vector3(0.14, 0.3, 1.9), WOOD, Vector3(x, 0.15, 0), Vector3.ZERO, 0.04))
	return parts


static func _plant_tomato() -> Array:
	return [
		cyl(0.035, 0.05, 0.55, LEAF_DARK, Vector3(0, 0.27, 0), Vector3.ZERO, 0.025, 6),
		sphere(0.2, LEAF, Vector3(0, 0.5, 0), Vector3(1, 0.75, 1), 0.035),
		sphere(0.16, LEAF_LIGHT, Vector3(0.12, 0.38, 0.06), Vector3(1, 0.7, 1), 0.03),
		sphere(0.15, LEAF, Vector3(-0.13, 0.32, -0.04), Vector3(1, 0.7, 1), 0.03),
		box(Vector3(0.04, 0.8, 0.04), WOOD_LIGHT, Vector3(-0.18, 0.4, -0.12), Vector3.ZERO, 0.02),
	]


static func _plant_corn() -> Array:
	var parts := [cyl(0.05, 0.07, 1.25, LEAF_DARK, Vector3(0, 0.62, 0), Vector3.ZERO, 0.025, 6)]
	for i in 4:
		var a := 90.0 * i + 20.0
		parts.append(box(Vector3(0.5, 0.05, 0.12), LEAF if i % 2 == 0 else LEAF_LIGHT, Vector3(cos(deg_to_rad(a)) * 0.2, 0.35 + i * 0.22, -sin(deg_to_rad(a)) * 0.2), Vector3(0, a, -25), 0.025))
	parts.append(box(Vector3(0.06, 0.18, 0.06), Color("e8c46a"), Vector3(0, 1.3, 0), Vector3.ZERO, 0.02))
	return parts


static func _coop() -> Array:
	var parts := [
		box(Vector3(1.5, 0.95, 1.2), Color("f0e0c0"), Vector3(0, 0.6, -0.5), Vector3.ZERO, 0.05),
		prism(Vector3(1.75, 0.6, 1.4), RED, Vector3(0, 1.38, -0.5), Vector3.ZERO, 0.05),
		box(Vector3(0.45, 0.55, 0.06), WOOD_DARK, Vector3(0, 0.45, 0.12), Vector3.ZERO, 0.03),
		box(Vector3(0.3, 0.06, 0.7), WOOD, Vector3(0, 0.12, 0.45), Vector3(-15, 0, 0), 0.03),
		box(Vector3(1.4, 0.12, 0.12), WOOD_DARK, Vector3(0, 0.1, -0.5), Vector3.ZERO, 0.0),
	]
	for x in [-0.6, 0.6]:
		parts.append(box(Vector3(0.12, 0.2, 0.12), WOOD_DARK, Vector3(x, 0.07, -0.05), Vector3.ZERO, 0.03))
	# Low pen fence around the yard (open at the front for the crate).
	for i in 7:
		var x := -1.5 + i * 0.5
		parts.append(box(Vector3(0.1, 0.5, 0.1), WOOD_LIGHT, Vector3(x, 0.25, -1.45), Vector3.ZERO, 0.03))
	for i in 6:
		var z := -1.45 + i * 0.5
		for x in [-1.5, 1.5]:
			parts.append(box(Vector3(0.1, 0.5, 0.1), WOOD_LIGHT, Vector3(x, 0.25, z), Vector3.ZERO, 0.03))
	parts.append(box(Vector3(3.0, 0.08, 0.06), WOOD, Vector3(0, 0.38, -1.45), Vector3.ZERO, 0.02))
	for x in [-1.5, 1.5]:
		parts.append(box(Vector3(0.06, 0.08, 2.5), WOOD, Vector3(x, 0.38, -0.2), Vector3.ZERO, 0.02))
	return parts


static func _barn() -> Array:
	var barn_red := Color("d6453b")
	var parts := [
		box(Vector3(2.4, 1.6, 1.8), barn_red, Vector3(0, 0.8, -0.6), Vector3.ZERO, 0.06),
		prism(Vector3(2.7, 0.9, 2.0), Color("8a3a33"), Vector3(0, 2.05, -0.6), Vector3.ZERO, 0.06),
		box(Vector3(0.9, 1.1, 0.06), WHITE, Vector3(0, 0.55, 0.31), Vector3.ZERO, 0.03),
		box(Vector3(0.08, 1.2, 0.08), WHITE, Vector3(0, 0.55, 0.34), Vector3(0, 0, 40), 0.0),
		box(Vector3(0.08, 1.2, 0.08), WHITE, Vector3(0, 0.55, 0.34), Vector3(0, 0, -40), 0.0),
		box(Vector3(2.45, 0.1, 0.1), WHITE, Vector3(0, 1.6, 0.31), Vector3.ZERO, 0.0),
		box(Vector3(0.5, 0.4, 0.06), Color("ffe08a"), Vector3(0, 2.0, 0.42), Vector3.ZERO, 0.03),
	]
	return parts


static func _chicken() -> Array:
	return [
		sphere(0.22, WHITE, Vector3(0, 0.3, 0), Vector3(1.0, 0.9, 1.15), 0.035),
		sphere(0.13, WHITE, Vector3(0, 0.52, 0.17), Vector3.ONE, 0.03),
		cyl(0.0, 0.05, 0.1, ORANGE, Vector3(0, 0.51, 0.32), Vector3(90, 0, 0), 0.015, 6),
		box(Vector3(0.05, 0.1, 0.12), RED, Vector3(0, 0.67, 0.17), Vector3.ZERO, 0.015),
		box(Vector3(0.12, 0.14, 0.1), Color("f2efe6"), Vector3(0, 0.4, -0.24), Vector3(30, 0, 0), 0.02),
		sphere(0.025, DARK, Vector3(0.08, 0.55, 0.27), Vector3.ONE, 0.0),
		sphere(0.025, DARK, Vector3(-0.08, 0.55, 0.27), Vector3.ONE, 0.0),
		cyl(0.02, 0.02, 0.14, ORANGE, Vector3(0.07, 0.07, 0), Vector3.ZERO, 0.0, 5),
		cyl(0.02, 0.02, 0.14, ORANGE, Vector3(-0.07, 0.07, 0), Vector3.ZERO, 0.0, 5),
	]


static func _cow() -> Array:
	var parts := [
		capsule(0.38, 1.35, WHITE, Vector3(0, 0.78, 0), Vector3(90, 0, 0), 0.05),
		box(Vector3(0.42, 0.4, 0.46), WHITE, Vector3(0, 1.0, 0.82), Vector3.ZERO, 0.045),
		box(Vector3(0.44, 0.2, 0.18), Color("ffb3b3"), Vector3(0, 0.86, 1.07), Vector3.ZERO, 0.03),
		cyl(0.03, 0.05, 0.16, CREAM, Vector3(0.16, 1.27, 0.78), Vector3(0, 0, -25), 0.02, 6),
		cyl(0.03, 0.05, 0.16, CREAM, Vector3(-0.16, 1.27, 0.78), Vector3(0, 0, 25), 0.02, 6),
		box(Vector3(0.18, 0.06, 0.1), DARK, Vector3(0.28, 1.12, 0.74), Vector3(0, 0, -20), 0.02),
		box(Vector3(0.18, 0.06, 0.1), DARK, Vector3(-0.28, 1.12, 0.74), Vector3(0, 0, 20), 0.02),
		sphere(0.03, DARK, Vector3(0.11, 1.08, 1.06), Vector3.ONE, 0.0),
		sphere(0.03, DARK, Vector3(-0.11, 1.08, 1.06), Vector3.ONE, 0.0),
		sphere(0.2, DARK, Vector3(0.28, 0.95, 0.1), Vector3(0.5, 1, 1.2), 0.0),
		sphere(0.17, DARK, Vector3(-0.3, 0.78, -0.3), Vector3(0.5, 1, 1.1), 0.0),
		sphere(0.14, DARK, Vector3(0.05, 1.14, -0.4), Vector3(1.1, 0.4, 1), 0.0),
		box(Vector3(0.05, 0.45, 0.05), WHITE, Vector3(0, 0.75, -0.75), Vector3(20, 0, 0), 0.02),
		sphere(0.14, Color("ffb3b3"), Vector3(0, 0.45, -0.05), Vector3(1, 0.6, 1), 0.02),
	]
	for x in [-0.22, 0.22]:
		for z in [-0.45, 0.45]:
			parts.append(cyl(0.08, 0.08, 0.5, WHITE, Vector3(x, 0.25, z), Vector3.ZERO, 0.03, 8))
			parts.append(cyl(0.085, 0.085, 0.1, DARK, Vector3(x, 0.05, z), Vector3.ZERO, 0.0, 8))
	return parts


static func _crate() -> Array:
	return [
		box(Vector3(1.3, 0.2, 0.9), WOOD, Vector3(0, 0.1, 0), Vector3.ZERO, 0.04),
		box(Vector3(1.35, 0.08, 0.08), WOOD_DARK, Vector3(0, 0.18, 0.44), Vector3.ZERO, 0.0),
		box(Vector3(1.35, 0.08, 0.08), WOOD_DARK, Vector3(0, 0.18, -0.44), Vector3.ZERO, 0.0),
	]


# ---- machines

static func _machine_popcorn() -> Array:
	var parts := [
		box(Vector3(1.4, 0.8, 1.2), RED, Vector3(0, 0.45, 0), Vector3.ZERO, 0.05),
		box(Vector3(1.42, 0.12, 1.22), WHITE, Vector3(0, 0.62, 0), Vector3.ZERO, 0.0),
		box(Vector3(1.2, 0.75, 1.0), Color("c9f1ff"), Vector3(0, 1.22, 0), Vector3.ZERO, 0.045),
		prism(Vector3(1.5, 0.45, 1.3), YELLOW, Vector3(0, 1.82, 0), Vector3.ZERO, 0.05),
		box(Vector3(0.35, 0.2, 0.06), RED, Vector3(0, 1.82, 0.55), Vector3.ZERO, 0.02),
	]
	for i in 9:
		parts.append(sphere(0.09, CREAM, Vector3(-0.35 + (i % 3) * 0.35, 0.95 + (i / 3) * 0.08, -0.25 + (i / 3) * 0.2), Vector3.ONE, 0.02))
	for x in [-0.55, 0.55]:
		parts.append(cyl(0.14, 0.14, 0.1, DARK, Vector3(x, 0.14, 0.6), Vector3(90, 0, 0), 0.02, 10))
	return parts


static func _machine_ketchup() -> Array:
	return [
		box(Vector3(1.5, 0.35, 1.3), METAL_DARK, Vector3(0, 0.175, 0), Vector3.ZERO, 0.05),
		cyl(0.58, 0.58, 1.25, METAL, Vector3(0, 0.95, 0), Vector3.ZERO, 0.05, 16),
		cyl(0.6, 0.6, 0.18, RED, Vector3(0, 1.0, 0), Vector3.ZERO, 0.0, 16),
		sphere(0.58, RED, Vector3(0, 1.58, 0), Vector3(1, 0.45, 1), 0.05),
		cyl(0.08, 0.08, 0.7, METAL_DARK, Vector3(0.62, 1.2, 0.0), Vector3(0, 0, 30), 0.03, 8),
		box(Vector3(0.4, 0.4, 0.06), WHITE, Vector3(0, 0.85, 0.59), Vector3.ZERO, 0.02),
		sphere(0.1, RED, Vector3(0, 0.86, 0.62), Vector3(1, 1, 0.4), 0.0),
	]


static func _machine_cheese() -> Array:
	return [
		box(Vector3(1.5, 1.2, 1.3), Color("f4f0e6"), Vector3(0, 0.6, 0), Vector3.ZERO, 0.05),
		box(Vector3(1.55, 0.2, 1.35), YELLOW, Vector3(0, 1.3, 0), Vector3.ZERO, 0.05),
		cyl(0.36, 0.36, 0.08, Color("c9f1ff"), Vector3(0, 0.7, 0.66), Vector3(90, 0, 0), 0.03, 16),
		cyl(0.2, 0.2, 0.1, Color("ffcc3d"), Vector3(0, 0.7, 0.66), Vector3(90, 0, 0), 0.0, 12),
		cyl(0.12, 0.12, 0.35, METAL_DARK, Vector3(0.45, 1.55, -0.3), Vector3.ZERO, 0.03, 8),
		box(Vector3(0.3, 0.12, 0.06), RED, Vector3(-0.45, 1.05, 0.66), Vector3.ZERO, 0.02),
	]


# ---- scenery

static func _tree(variant: int) -> Array:
	var greens := [Color("4fb83a"), Color("62c447"), Color("3fa63a")]
	var g: Color = greens[variant % greens.size()]
	return [
		cyl(0.16, 0.22, 1.3, Color("9a6a43"), Vector3(0, 0.65, 0), Vector3.ZERO, 0.04, 8),
		sphere(0.95, g, Vector3(0, 1.85, 0), Vector3(1, 0.9, 1), 0.06),
		sphere(0.7, g.lightened(0.12), Vector3(0.45, 2.35, 0.2), Vector3.ONE, 0.05),
		sphere(0.62, g.darkened(0.08), Vector3(-0.5, 2.2, -0.15), Vector3.ONE, 0.05),
	]


static func _pine() -> Array:
	var g := Color("2f9a52")
	return [
		cyl(0.14, 0.18, 0.8, Color("8a5a36"), Vector3(0, 0.4, 0), Vector3.ZERO, 0.04, 8),
		cyl(0.0, 1.0, 1.2, g, Vector3(0, 1.3, 0), Vector3.ZERO, 0.05, 10),
		cyl(0.0, 0.8, 1.0, g.lightened(0.1), Vector3(0, 1.95, 0), Vector3.ZERO, 0.05, 10),
		cyl(0.0, 0.55, 0.8, g.lightened(0.18), Vector3(0, 2.5, 0), Vector3.ZERO, 0.05, 10),
	]


static func _bush() -> Array:
	return [
		sphere(0.55, Color("4cb63c"), Vector3(0, 0.42, 0), Vector3(1, 0.85, 1), 0.045),
		sphere(0.42, Color("5fc64a"), Vector3(0.45, 0.32, 0.12), Vector3.ONE, 0.04),
		sphere(0.38, Color("43a636"), Vector3(-0.42, 0.3, -0.05), Vector3.ONE, 0.04),
	]


static func _flowers(variant: int) -> Array:
	var cols := [Color("ff6b8a"), Color("ffd23f"), Color("b38cff"), Color("ffffff")]
	var parts := [sphere(0.3, LEAF_DARK, Vector3(0, 0.12, 0), Vector3(1.3, 0.4, 1.3), 0.03)]
	for i in 5:
		var a := TAU * i / 5.0 + variant
		var c: Color = cols[(i + variant) % cols.size()]
		parts.append(sphere(0.09, c, Vector3(cos(a) * 0.22, 0.25, sin(a) * 0.22), Vector3.ONE, 0.02))
	return parts


static func _rock() -> Array:
	return [
		sphere(0.4, Color("a9b0b5"), Vector3(0, 0.15, 0), Vector3(1.2, 0.6, 1), 0.04),
		sphere(0.25, Color("c2c8cc"), Vector3(0.3, 0.12, 0.2), Vector3(1, 0.7, 1), 0.035),
	]


static func _lamp() -> Array:
	return [
		cyl(0.1, 0.14, 0.2, Color("3d4651"), Vector3(0, 0.1, 0), Vector3.ZERO, 0.03, 8),
		cyl(0.06, 0.06, 3.0, Color("3d4651"), Vector3(0, 1.6, 0), Vector3.ZERO, 0.03, 8),
		box(Vector3(0.6, 0.08, 0.08), Color("3d4651"), Vector3(0.25, 3.05, 0), Vector3.ZERO, 0.02),
		box(Vector3(0.34, 0.2, 0.26), Color("3d4651"), Vector3(0.5, 2.95, 0), Vector3.ZERO, 0.03),
		box(Vector3(0.28, 0.06, 0.2), Color("fff3b0"), Vector3(0.5, 2.83, 0), Vector3.ZERO, 0.0),
	]


static func _bench() -> Array:
	return [
		box(Vector3(1.6, 0.08, 0.5), WOOD, Vector3(0, 0.45, 0), Vector3.ZERO, 0.03),
		box(Vector3(1.6, 0.35, 0.08), WOOD, Vector3(0, 0.72, -0.22), Vector3(-10, 0, 0), 0.03),
		box(Vector3(0.08, 0.45, 0.45), Color("3d4651"), Vector3(-0.7, 0.22, 0), Vector3.ZERO, 0.02),
		box(Vector3(0.08, 0.45, 0.45), Color("3d4651"), Vector3(0.7, 0.22, 0), Vector3.ZERO, 0.02),
	]


## Street car facing +Z. Variant 0 is a hatchback, 1 a van, 2 a pickup with crates of produce.
static func _car(body: Color, variant := 0) -> Array:
	var glass := Color("bfe9ff")
	var trim := Color("3a3f4a")
	var parts := []
	match variant:
		1:
			parts.append_array([
				box(Vector3(1.15, 1.05, 2.3), body, Vector3(0, 0.82, -0.05), Vector3.ZERO, 0.05),
				box(Vector3(1.17, 0.36, 0.5), glass, Vector3(0, 1.08, 0.82), Vector3.ZERO, 0.0),
				box(Vector3(1.17, 0.3, 1.1), glass, Vector3(0, 1.1, -0.25), Vector3.ZERO, 0.0),
				box(Vector3(1.18, 0.12, 2.32), WHITE, Vector3(0, 0.62, -0.05), Vector3.ZERO, 0.0),
			])
		2:
			parts.append_array([
				box(Vector3(1.1, 0.48, 2.3), body, Vector3(0, 0.5, 0), Vector3.ZERO, 0.05),
				box(Vector3(1.0, 0.5, 0.85), body.lightened(0.1), Vector3(0, 0.98, 0.52), Vector3.ZERO, 0.05),
				box(Vector3(1.02, 0.3, 0.7), glass, Vector3(0, 1.02, 0.55), Vector3.ZERO, 0.0),
				box(Vector3(1.0, 0.08, 1.2), trim, Vector3(0, 0.75, -0.5), Vector3.ZERO, 0.0),
			])
			parts.append_array(at(_crate(), Vector3(0, 0.78, -0.5), 90, 0.75))
			for i in 4:
				parts.append_array(at(_tomato(), Vector3(-0.17 + (i % 2) * 0.34, 0.9, -0.3 - float(i >> 1) * 0.32), i * 50.0, 0.95))
			for x in [-0.15, 0.15]:
				parts.append_array(at(_milk(), Vector3(x, 0.9, -0.98), 0, 0.85))
		_:
			parts.append_array([
				box(Vector3(1.05, 0.5, 2.1), body, Vector3(0, 0.5, 0), Vector3.ZERO, 0.05),
				box(Vector3(0.95, 0.45, 1.1), body.lightened(0.1), Vector3(0, 0.95, -0.1), Vector3.ZERO, 0.05),
				box(Vector3(0.97, 0.3, 1.0), glass, Vector3(0, 0.98, -0.1), Vector3.ZERO, 0.0),
			])
	var half := 1.16 if variant == 1 else (1.16 if variant == 2 else 1.06)
	var light_y := 0.62 if variant == 1 else 0.55
	for x in [-0.32, 0.32]:
		parts.append(box(Vector3(0.22, 0.12, 0.05), Color("fff3b0"), Vector3(x, light_y, half), Vector3.ZERO, 0.0))
		parts.append(box(Vector3(0.22, 0.12, 0.05), RED, Vector3(x, light_y, -half), Vector3.ZERO, 0.0))
	parts.append(box(Vector3(1.12, 0.12, 0.12), trim, Vector3(0, 0.3, half - 0.02), Vector3.ZERO, 0.0))
	parts.append(box(Vector3(1.12, 0.12, 0.12), trim, Vector3(0, 0.3, -half + 0.02), Vector3.ZERO, 0.0))
	var wheel_z := 0.78 if variant != 0 else 0.65
	for x in [-0.52, 0.52]:
		for z in [-wheel_z, wheel_z]:
			parts.append(cyl(0.23, 0.23, 0.18, Color("2a2a30"), Vector3(x, 0.23, z), Vector3(0, 0, 90), 0.03, 12))
			parts.append(cyl(0.1, 0.1, 0.19, METAL, Vector3(x, 0.23, z), Vector3(0, 0, 90), 0.0, 8))
	return parts


static func _arrow() -> Array:
	return [
		cyl(0.42, 0.0, 0.55, YELLOW, Vector3(0, 0.28, 0), Vector3.ZERO, 0.06, 4),
		box(Vector3(0.32, 0.55, 0.32), YELLOW, Vector3(0, 0.82, 0), Vector3(0, 45, 0), 0.06),
	]


static func _gift() -> Array:
	return [
		box(Vector3(0.8, 0.7, 0.8), Color("ff5d73"), Vector3(0, 0.35, 0), Vector3.ZERO, 0.05),
		box(Vector3(0.86, 0.14, 0.86), Color("ff8fa0"), Vector3(0, 0.72, 0), Vector3.ZERO, 0.04),
		box(Vector3(0.16, 0.76, 0.82), YELLOW, Vector3(0, 0.38, 0), Vector3.ZERO, 0.0),
		box(Vector3(0.82, 0.76, 0.16), YELLOW, Vector3(0, 0.38, 0), Vector3.ZERO, 0.0),
		sphere(0.16, YELLOW, Vector3(0.12, 0.88, 0), Vector3(1, 0.7, 0.6), 0.03, Vector3(0, 0, -30)),
		sphere(0.16, YELLOW, Vector3(-0.12, 0.88, 0), Vector3(1, 0.7, 0.6), 0.03, Vector3(0, 0, 30)),
	]


# ---- people (torso + separate arms/legs so they can swing)
# key: "torso:<shirt>:<hair color>:<hair style>:<skin>:<accessory>"

static func person_keys(shirt: Color, hair: Color, style: String, skin: Color, accessory := "", pants := Color("3b4a6b")) -> Dictionary:
	return {
		"torso": "torso:%s:%s:%s:%s:%s" % [shirt.to_html(false), hair.to_html(false), style, skin.to_html(false), accessory],
		"arm": "arm:%s:%s" % [shirt.to_html(false), skin.to_html(false)],
		"leg": "leg:%s" % pants.to_html(false),
	}


## All body parts of a person assembled in their rest pose (used for icons).
static func person_parts(keys: Dictionary) -> Array:
	var parts := parts_for(keys["torso"])
	for sx in [-1.0, 1.0]:
		parts.append_array(transformed(parts_for(keys["arm"]), Transform3D(Basis(Vector3.FORWARD, 0.12 * sx), Vector3(0.37 * sx, 1.1, 0))))
		parts.append_array(transformed(parts_for(keys["leg"]), Transform3D(Basis.IDENTITY, Vector3(0.15 * sx, 0.36, 0))))
	return parts


static func _torso(args: PackedStringArray) -> Array:
	var shirt := Color(args[1])
	var hair := Color(args[2])
	var style := args[3]
	var skin := Color(args[4])
	var accessory := args[5] if args.size() > 5 else ""
	var parts := [
		capsule(0.31, 0.92, shirt, Vector3(0, 0.74, 0), Vector3.ZERO, 0.05),
		sphere(0.29, skin, Vector3(0, 1.43, 0), Vector3.ONE, 0.05),
		sphere(0.035, DARK, Vector3(0.1, 1.46, 0.26), Vector3(1, 1.3, 1), 0.0),
		sphere(0.035, DARK, Vector3(-0.1, 1.46, 0.26), Vector3(1, 1.3, 1), 0.0),
		sphere(0.05, Color(1, 0.55, 0.5, 1), Vector3(0.17, 1.37, 0.22), Vector3(1, 0.6, 0.5), 0.0),
		sphere(0.05, Color(1, 0.55, 0.5, 1), Vector3(-0.17, 1.37, 0.22), Vector3(1, 0.6, 0.5), 0.0),
	]
	match style:
		"cap":
			parts.append(sphere(0.3, hair, Vector3(0, 1.55, -0.02), Vector3(1, 0.62, 1), 0.04))
			parts.append(box(Vector3(0.34, 0.05, 0.24), hair.darkened(0.15), Vector3(0, 1.6, 0.3), Vector3(-8, 0, 0), 0.03))
		"bun":
			parts.append(sphere(0.3, hair, Vector3(0, 1.53, -0.04), Vector3(1.02, 0.7, 1.02), 0.04))
			parts.append(sphere(0.14, hair, Vector3(0, 1.78, -0.12), Vector3.ONE, 0.035))
		"short":
			parts.append(sphere(0.3, hair, Vector3(0, 1.52, -0.05), Vector3(1.03, 0.66, 1.03), 0.04))
		"long":
			parts.append(sphere(0.31, hair, Vector3(0, 1.5, -0.06), Vector3(1.04, 0.75, 1.05), 0.04))
			parts.append(box(Vector3(0.5, 0.45, 0.2), hair, Vector3(0, 1.25, -0.2), Vector3.ZERO, 0.04))
		"chef":
			parts.append(cyl(0.26, 0.26, 0.3, WHITE, Vector3(0, 1.72, 0), Vector3.ZERO, 0.04, 12))
			parts.append(sphere(0.3, WHITE, Vector3(0, 1.92, 0), Vector3(1, 0.6, 1), 0.04))
	match accessory:
		"apron":
			parts.append(box(Vector3(0.46, 0.55, 0.06), Color("fff8ea"), Vector3(0, 0.62, 0.29), Vector3.ZERO, 0.025))
			parts.append(box(Vector3(0.2, 0.12, 0.02), RED, Vector3(0, 0.7, 0.33), Vector3.ZERO, 0.0))
		"crown":
			parts.append(cyl(0.2, 0.2, 0.16, YELLOW, Vector3(0, 1.78, 0), Vector3.ZERO, 0.035, 10))
			for i in 5:
				var a := TAU * i / 5.0
				parts.append(cyl(0.0, 0.06, 0.14, YELLOW, Vector3(cos(a) * 0.17, 1.92, sin(a) * 0.17), Vector3.ZERO, 0.02, 5))
			parts.append(sphere(0.04, RED, Vector3(0, 1.78, 0.2), Vector3.ONE, 0.0))
		"bowtie":
			parts.append(box(Vector3(0.24, 0.1, 0.06), RED, Vector3(0, 1.12, 0.29), Vector3.ZERO, 0.02))
	return parts


static func _arm(shirt: Color, skin: Color) -> Array:
	# Pivot at the shoulder: the arm hangs down along -Y.
	return [
		capsule(0.09, 0.42, shirt, Vector3(0, -0.17, 0), Vector3.ZERO, 0.035),
		sphere(0.085, skin, Vector3(0, -0.4, 0), Vector3.ONE, 0.03),
	]


static func _leg(pants: Color) -> Array:
	return [
		capsule(0.1, 0.34, pants, Vector3(0, -0.13, 0), Vector3.ZERO, 0.035),
		box(Vector3(0.17, 0.08, 0.26), DARK, Vector3(0, -0.3, 0.04), Vector3.ZERO, 0.025),
	]
