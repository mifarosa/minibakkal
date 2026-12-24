extends RefCounted
## Procedural low-poly models.
##
## A model is a list of primitive parts (box, ball, capsule, cylinder, dome, prism, blade). LowPoly
## bakes them into a single flat-shaded ArrayMesh with vertex colors, so each model costs one draw
## call plus its outline pass no matter how many parts it has.
## Models face +Z and stand on y = 0.

const Content := preload("res://scripts/data/content.gd")
const LowPoly := preload("res://scripts/core/low_poly.gd")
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
const GLASS := Color("bfe9ff")
const IRON := Color("3d4651")
const TIRE := Color("2a2a30")
const CHEESE := Color("ffcc3d")
const COPPER := Color("e08a4e")
const GLOW := Color("fff3b0")
const HAIR_CONTRAST := 0.3  # hair closer to the skin than this looks like no hair at all
const SKIN_TONES := [Color("ffd7b5"), Color("f1c27d"), Color("e0ac69"), Color("c68642"), Color("8d5524")]

# Heights used to stack items on top of each other.
const ITEM_HEIGHT := {
	"tomato": 0.3, "egg": 0.34, "corn": 0.24, "milk": 0.44, "popcorn": 0.36, "ketchup": 0.4,
	"cheese": 0.24, "cash": 0.1,
}

const LEAFY := 0.05  # tone difference between the facets of foliage and rocks

static var _cache := {}
static var _material: ShaderMaterial
static var _outline_material: ShaderMaterial


# ---------------------------------------------------------------- part constructors

static func _xf(pos: Vector3, rot_deg: Vector3, scl: Vector3) -> Transform3D:
	var b := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	return Transform3D(b * Basis.from_scale(scl) if scl != Vector3.ONE else b, pos)


static func box(size: Vector3, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, outline := 0.05) -> Dictionary:
	return taper(size, Vector2.ONE, color, pos, rot, outline)


## Box whose top face is scaled by `top` (x, z) and moved by `shift` (x, z).
static func taper(size: Vector3, top: Vector2, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, outline := 0.05, shift := Vector2.ZERO) -> Dictionary:
	return {"t": "box", "size": size, "taper": top, "shift": shift, "color": color, "xf": _xf(pos, rot, Vector3.ONE), "o": outline}


static func sphere(radius: float, color: Color, pos := Vector3.ZERO, scl := Vector3.ONE, outline := 0.045, rot := Vector3.ZERO) -> Dictionary:
	return {"t": "ball", "r": radius, "detail": 0 if radius < 0.05 else 1, "rough": 0.0, "seed": 0, "color": color, "xf": _xf(pos, rot, scl), "o": outline}


## Irregular ball for foliage, rocks and hay.
static func blob(radius: float, color: Color, pos := Vector3.ZERO, scl := Vector3.ONE, seed := 0, rough := 0.1, outline := 0.045) -> Dictionary:
	return {"t": "ball", "r": radius, "detail": 0 if radius < 0.1 else 1, "rough": rough, "seed": seed, "color": color, "xf": _xf(pos, Vector3(0, seed * 47.0, 0), scl), "o": outline, "facets": LEAFY}


static func capsule(radius: float, height: float, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, outline := 0.05, segments := 8) -> Dictionary:
	return {"t": "capsule", "r": radius, "h": height, "seg": segments, "color": color, "xf": _xf(pos, rot, Vector3.ONE), "o": outline}


static func cyl(top: float, bottom: float, height: float, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, outline := 0.045, segments := 9) -> Dictionary:
	return {"t": "cyl", "top": top, "bottom": bottom, "h": height, "color": color, "xf": _xf(pos, rot, Vector3.ONE), "o": outline, "seg": segments}


## Cylinder or cone whose sides alternate between two colors (popcorn buckets, parasols).
static func striped(top: float, bottom: float, height: float, a: Color, b: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, outline := 0.045, segments := 10) -> Dictionary:
	var p := cyl(top, bottom, height, a, pos, rot, outline, segments)
	p["alt"] = b
	return p


## Top part of a ball. cut: 0 is half a ball, below 0 more of it, above 0 less.
static func dome(radius: float, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, cut := 0.0, outline := 0.045, scl := Vector3.ONE, segments := 10) -> Dictionary:
	return {"t": "dome", "r": radius, "cut": cut, "seg": segments, "color": color, "xf": _xf(pos, rot, scl), "o": outline}


static func prism(size: Vector3, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, outline := 0.05, peak := 0.5) -> Dictionary:
	return {"t": "prism", "size": size, "color": color, "xf": _xf(pos, rot, Vector3.ONE), "o": outline, "peak": peak}


## Folded leaf growing along +X from `pos`.
static func blade(length: float, width: float, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, rise := 0.1, drop := 0.2, outline := 0.025) -> Dictionary:
	return {"t": "blade", "l": length, "w": width, "rise": rise, "drop": drop, "color": color, "xf": _xf(pos, rot, Vector3.ONE), "o": outline}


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


# ---------------------------------------------------------------- meshes

static func bake(parts: Array) -> ArrayMesh:
	return LowPoly.bake(parts)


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
	var n := int(args[1]) if args.size() > 1 else 0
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
		"tree": return _tree(n)
		"pine": return _pine()
		"cypress": return _cypress()
		"palm": return _palm()
		"bush": return _bush()
		"flowers": return _flowers(n)
		"grass": return _grass(n)
		"rock": return _rock(n)
		"stump": return _stump()
		"lamp": return _lamp()
		"bench": return _bench()
		"parasol": return _parasol(n)
		"sunbed": return _sunbed(n)
		"beach_ball": return _beach_ball()
		"boat": return _boat(n)
		"sheep": return _sheep()
		"stall": return _stall(n)
		"jars": return _jars()
		"house": return _house(n, args[2] if args.size() > 2 else "town")
		"car": return _car(Color(args[1]) if args.size() > 1 else RED, int(args[2]) if args.size() > 2 else 0)
		"scooter": return _scooter()
		"truck": return _truck()
		"map": return _map_tile(n)
		"truck_loaded": return _truck_loaded()
		"arrow": return _arrow()
		"gift": return _gift()
		"torso": return _torso(args)
		"arm": return _arm(Color(args[1]), Color(args[2]))
		"leg": return _leg(Color(args[1]))
		"icon_bed_tomato": return _bed() + at(_plant_tomato(), Vector3(-0.65, 0.28, 0), 0, 1.2) + at(_plant_tomato(), Vector3(0.65, 0.28, 0), 0, 1.2) + at(_tomato(), Vector3(-0.4, 0.6, 0.35), 0, 1.5) + at(_tomato(), Vector3(0.9, 0.55, 0.35), 0, 1.5)
		"icon_bed_corn": return _bed() + at(_plant_corn(), Vector3(-0.65, 0.28, 0), 0, 1.0) + at(_plant_corn(), Vector3(0.65, 0.28, 0), 40, 1.0)
		"icon_coop": return _coop() + at(_chicken(), Vector3(0.4, 0, 0.6), 30, 1.3)
		"icon_barn": return _barn() + at(_cow(), Vector3(0.0, 0, 1.3), 60, 0.9)
		"pad_corner": return [box(Vector3(0.7, 0.04, 0.14), WHITE, Vector3(0.28, 0, 0), Vector3.ZERO, 0.0), box(Vector3(0.14, 0.04, 0.7), WHITE, Vector3(0, 0, 0.28), Vector3.ZERO, 0.0)]
	push_error("Unknown model: " + key)
	return [box(Vector3.ONE * 0.4, Color.MAGENTA)]


# ---- products (about 0.3 - 0.45 units tall, base at y = 0)

static func _tomato() -> Array:
	var parts := [
		sphere(0.18, RED, Vector3(0, 0.145, 0), Vector3(1.0, 0.8, 1.0), 0.035),
		cyl(0.018, 0.026, 0.08, LEAF_DARK, Vector3(0, 0.31, 0), Vector3(0, 0, 12), 0.0, 5),
	]
	for i in 5:
		parts.append(blade(0.15, 0.08, LEAF_DARK, Vector3(0, 0.272, 0), Vector3(0, i * 72.0, 0), 0.025, 0.06, 0.0))
	return parts


static func _egg() -> Array:
	var egg := sphere(0.14, Color("fff3dd"), Vector3(0, 0.17, 0), Vector3(1.0, 1.25, 1.0), 0.032)
	egg["point"] = 0.2
	return [egg]


static func _corn() -> Array:
	var parts := [
		capsule(0.1, 0.42, YELLOW, Vector3(0.04, 0.11, 0), Vector3(0, 0, 90), 0.032),
		cyl(0.115, 0.05, 0.2, LEAF, Vector3(-0.13, 0.11, 0), Vector3(0, 0, -90), 0.03, 7),
		cyl(0.03, 0.035, 0.09, LEAF_DARK, Vector3(-0.26, 0.11, 0), Vector3(0, 0, 90), 0.02, 5),
	]
	for r in [35.0, 155.0, 270.0]:
		var a := deg_to_rad(r)
		parts.append(blade(0.26, 0.12, LEAF_LIGHT, Vector3(-0.1, 0.11 + sin(a) * 0.1, cos(a) * 0.1), Vector3(r - 90.0, 0, 0), 0.05, 0.02, 0.02))
	return parts


static func _milk() -> Array:
	return [
		box(Vector3(0.24, 0.27, 0.24), WHITE, Vector3(0, 0.135, 0), Vector3.ZERO, 0.032),
		box(Vector3(0.246, 0.1, 0.246), BLUE, Vector3(0, 0.12, 0), Vector3.ZERO, 0.0),
		taper(Vector3(0.235, 0.11, 0.235), Vector2(1.0, 0.16), WHITE, Vector3(0, 0.32, 0), Vector3.ZERO, 0.028),
		box(Vector3(0.235, 0.06, 0.035), BLUE, Vector3(0, 0.395, 0), Vector3.ZERO, 0.022),
		box(Vector3(0.09, 0.02, 0.09), RED, Vector3(0, 0.335, 0.085), Vector3(45, 0, 0), 0.0),
	]


static func _popcorn() -> Array:
	var parts := [striped(0.165, 0.115, 0.25, RED, WHITE, Vector3(0, 0.125, 0), Vector3.ZERO, 0.032, 10)]
	for i in 6:
		var a := TAU * i / 6.0
		parts.append(blob(0.07, CREAM, Vector3(cos(a) * 0.095, 0.265 + 0.02 * (i % 2), sin(a) * 0.095), Vector3.ONE, i, 0.2, 0.02))
	parts.append(blob(0.085, Color("ffe9a8"), Vector3(0, 0.315, 0), Vector3.ONE, 9, 0.2, 0.02))
	return parts


static func _ketchup() -> Array:
	return [
		cyl(0.1, 0.105, 0.24, RED, Vector3(0, 0.12, 0), Vector3.ZERO, 0.032, 8),
		cyl(0.107, 0.11, 0.1, WHITE, Vector3(0, 0.12, 0), Vector3.ZERO, 0.0, 8),
		cyl(0.05, 0.1, 0.06, RED, Vector3(0, 0.27, 0), Vector3.ZERO, 0.025, 8),
		cyl(0.012, 0.05, 0.1, WHITE, Vector3(0, 0.345, 0), Vector3.ZERO, 0.025, 8),
	]


## A slice of a cheese wheel lying flat.
static func _cheese() -> Array:
	var hole := Color("e6a323")
	return [
		prism(Vector3(0.36, 0.42, 0.2), CHEESE, Vector3(0, 0.11, 0.02), Vector3(90, 0, 0), 0.032),
		box(Vector3(0.36, 0.206, 0.05), ORANGE, Vector3(0, 0.11, -0.17), Vector3.ZERO, 0.0),
		sphere(0.045, hole, Vector3(0.1, 0.12, -0.02), Vector3(0.5, 1, 1), 0.0),
		sphere(0.03, hole, Vector3(0.05, 0.07, 0.1), Vector3(0.6, 1, 1), 0.0),
		sphere(0.045, hole, Vector3(-0.07, 0.12, 0.06), Vector3(0.5, 1, 1), 0.0),
		sphere(0.045, hole, Vector3(0.0, 0.21, -0.06), Vector3(1, 0.25, 1), 0.0),
		sphere(0.03, hole, Vector3(-0.08, 0.21, -0.1), Vector3(1, 0.25, 1), 0.0),
	]


static func _cash() -> Array:
	return [
		box(Vector3(0.36, 0.09, 0.2), Color("5bbf4b"), Vector3(0, 0.045, 0), Vector3.ZERO, 0.022),
		box(Vector3(0.09, 0.098, 0.208), Color("d9f5c8"), Vector3(0, 0.045, 0), Vector3.ZERO, 0.0),
	]


## Open shopping basket.
static func _basket() -> Array:
	var parts := [taper(Vector3(0.34, 0.05, 0.24), Vector2.ONE, RED_DARK, Vector3(0, 0.03, 0), Vector3.ZERO, 0.02)]
	for s in [-1.0, 1.0]:
		parts.append(box(Vector3(0.44, 0.2, 0.035), RED, Vector3(0, 0.12, 0.14 * s), Vector3(12.0 * s, 0, 0), 0.025))
		parts.append(box(Vector3(0.035, 0.2, 0.3), RED, Vector3(0.2 * s, 0.12, 0), Vector3(0, 0, -12.0 * s), 0.025))
		parts.append(box(Vector3(0.035, 0.2, 0.035), IRON, Vector3(0.17 * s, 0.3, 0), Vector3(0, 0, 28.0 * s), 0.015))
	parts.append(box(Vector3(0.26, 0.04, 0.04), IRON, Vector3(0, 0.385, 0), Vector3.ZERO, 0.015))
	return parts


## Paper bag with a baguette and greens sticking out.
static func _bag() -> Array:
	var paper := Color("dba56a")
	return [
		taper(Vector3(0.32, 0.38, 0.22), Vector2(1.12, 1.12), paper, Vector3(0, 0.19, 0), Vector3.ZERO, 0.03),
		box(Vector3(0.31, 0.02, 0.2), Color("9a6a3c"), Vector3(0, 0.378, 0), Vector3.ZERO, 0.0),
		capsule(0.055, 0.42, Color("e8b05c"), Vector3(0.08, 0.42, 0), Vector3(0, 0, -14), 0.022, 6),
		blob(0.1, LEAF, Vector3(-0.07, 0.42, 0.02), Vector3.ONE, 2, 0.18, 0.022),
		blob(0.075, RED, Vector3(0.0, 0.4, 0.06), Vector3.ONE, 3, 0.05, 0.02),
	]


# ---- store furniture

static func _shelf(product: String) -> Array:
	match product:
		"milk", "cheese": return _shelf_fridge(BLUE if product == "milk" else ORANGE)
		"popcorn", "ketchup": return _shelf_gondola(Color("ff6b6b") if product == "popcorn" else RED_DARK)
	return _shelf_stand({"tomato": RED, "egg": Color("f2b13e"), "corn": Color("7bbf3a")}.get(product, TEAL))


## Wooden greengrocer stand with a striped skirt.
static func _shelf_stand(accent: Color) -> Array:
	var parts := [
		box(Vector3(2.5, 0.5, 0.8), WOOD_DARK, Vector3(0, 0.3, -0.03), Vector3.ZERO, 0.03),
		box(Vector3(2.75, 0.12, 1.05), WOOD_LIGHT, Vector3(0, 0.76, 0), Vector3.ZERO, 0.045),
		box(Vector3(2.75, 0.2, 0.1), WOOD, Vector3(0, 0.86, 0.48), Vector3.ZERO, 0.035),
		box(Vector3(2.75, 0.62, 0.12), WOOD, Vector3(0, 1.08, -0.5), Vector3.ZERO, 0.045),
		box(Vector3(2.75, 0.14, 0.16), accent, Vector3(0, 1.44, -0.5), Vector3.ZERO, 0.035),
	]
	for x in [-1.33, 1.33]:
		parts.append(box(Vector3(0.12, 0.84, 0.12), WOOD_DARK, Vector3(x, 0.42, 0.44), Vector3.ZERO, 0.035))
		parts.append(taper(Vector3(0.1, 0.3, 1.0), Vector2(1, 0.55), WOOD, Vector3(x, 0.95, -0.02), Vector3.ZERO, 0.035, Vector2(0, -0.2)))
	# Cloth skirt with a pointed hem.
	for i in 8:
		var c := accent if i % 2 == 0 else CREAM
		var x := -1.12 + i * 0.32
		parts.append(box(Vector3(0.32, 0.2, 0.05), c, Vector3(x, 0.6, 0.47), Vector3.ZERO, 0.0))
		parts.append(prism(Vector3(0.32, 0.12, 0.05), c, Vector3(x, 0.44, 0.47), Vector3(0, 0, 180), 0.0))
	return parts


## Open cooler for dairy.
static func _shelf_fridge(accent: Color) -> Array:
	var body := Color("eef3f5")
	var parts := [
		box(Vector3(2.7, 0.66, 1.0), body, Vector3(0, 0.38, 0), Vector3.ZERO, 0.05),
		box(Vector3(2.72, 0.16, 1.02), accent, Vector3(0, 0.36, 0), Vector3.ZERO, 0.0),
		box(Vector3(2.5, 0.12, 0.86), IRON, Vector3(0, 0.06, 0), Vector3.ZERO, 0.0),
		box(Vector3(2.52, 0.06, 0.84), Color("a9dcf5"), Vector3(0, 0.79, 0), Vector3.ZERO, 0.0),
		box(Vector3(2.75, 0.14, 0.1), WHITE, Vector3(0, 0.84, 0.48), Vector3.ZERO, 0.035),
		box(Vector3(2.75, 0.7, 0.14), body, Vector3(0, 1.1, -0.48), Vector3.ZERO, 0.045),
		box(Vector3(2.5, 0.34, 0.04), Color("cfeefb"), Vector3(0, 1.06, -0.4), Vector3.ZERO, 0.0),
		box(Vector3(2.76, 0.16, 0.24), accent, Vector3(0, 1.45, -0.44), Vector3.ZERO, 0.035),
		box(Vector3(2.3, 0.03, 0.08), GLOW, Vector3(0, 1.36, -0.36), Vector3.ZERO, 0.0),
	]
	for x in [-1.33, 1.33]:
		parts.append(taper(Vector3(0.09, 0.42, 1.0), Vector2(1, 0.45), GLASS, Vector3(x, 0.99, -0.02), Vector3.ZERO, 0.03, Vector2(0, -0.26)))
	for i in 4:
		parts.append(box(Vector3(0.3, 0.03, 0.02), METAL_DARK, Vector3(0.95, 0.12 + i * 0.05, 0.505), Vector3.ZERO, 0.0))
	return parts


## Metal supermarket rack for packaged goods.
static func _shelf_gondola(accent: Color) -> Array:
	var parts := [
		box(Vector3(2.7, 0.2, 1.0), IRON, Vector3(0, 0.12, 0), Vector3.ZERO, 0.035),
		box(Vector3(2.6, 0.52, 0.86), accent, Vector3(0, 0.46, -0.02), Vector3.ZERO, 0.035),
		box(Vector3(2.75, 0.1, 1.05), WHITE, Vector3(0, 0.77, 0), Vector3.ZERO, 0.045),
		box(Vector3(2.75, 0.1, 0.06), YELLOW, Vector3(0, 0.78, 0.53), Vector3.ZERO, 0.0),
		box(Vector3(2.7, 0.66, 0.1), METAL, Vector3(0, 1.1, -0.48), Vector3.ZERO, 0.04),
		box(Vector3(2.75, 0.18, 0.18), accent, Vector3(0, 1.45, -0.46), Vector3.ZERO, 0.035),
	]
	for x in [-1.34, 1.34]:
		parts.append(box(Vector3(0.09, 1.34, 0.1), IRON, Vector3(x, 0.72, -0.48), Vector3.ZERO, 0.03))
		parts.append(box(Vector3(0.07, 0.16, 0.95), METAL, Vector3(x, 0.88, 0), Vector3.ZERO, 0.03))
	for x in [-0.85, 0.0, 0.85]:
		parts.append(box(Vector3(0.24, 0.1, 0.02), WHITE, Vector3(x, 0.78, 0.565), Vector3.ZERO, 0.0))
		parts.append(box(Vector3(0.6, 0.3, 0.03), accent.lightened(0.15), Vector3(x, 0.46, 0.42), Vector3.ZERO, 0.0))
	return parts


static func _counter() -> Array:
	var parts := [
		box(Vector3(3.0, 0.95, 1.05), TEAL, Vector3(0, 0.475, 0), Vector3.ZERO, 0.05),
		box(Vector3(3.02, 0.14, 1.07), Color("2f9e8a"), Vector3(0, 0.12, 0), Vector3.ZERO, 0.0),
		box(Vector3(3.15, 0.12, 1.2), WHITE, Vector3(0, 1.0, 0), Vector3.ZERO, 0.045),
		# Conveyor belt.
		box(Vector3(1.5, 0.05, 0.78), IRON, Vector3(0.65, 1.075, 0), Vector3.ZERO, 0.0),
		# Till: drawer, keypad and screen.
		box(Vector3(0.72, 0.2, 0.62), Color("4a5560"), Vector3(-0.85, 1.16, -0.06), Vector3.ZERO, 0.035),
		taper(Vector3(0.6, 0.18, 0.5), Vector2(1, 0.4), Color("5d6a76"), Vector3(-0.85, 1.34, -0.08), Vector3.ZERO, 0.03, Vector2(0, -0.12)),
		box(Vector3(0.5, 0.34, 0.07), Color("4a5560"), Vector3(-0.85, 1.6, -0.24), Vector3(-15, 0, 0), 0.03),
		box(Vector3(0.42, 0.26, 0.02), Color("8ff0ff"), Vector3(-0.85, 1.61, -0.195), Vector3(-15, 0, 0), 0.0),
		# Jar of sweets next to the till.
		cyl(0.12, 0.12, 0.22, GLASS, Vector3(-1.38, 1.17, 0.36), Vector3.ZERO, 0.022, 8),
		cyl(0.09, 0.13, 0.05, RED, Vector3(-1.38, 1.3, 0.36), Vector3.ZERO, 0.02, 8),
	]
	for i in 5:
		parts.append(box(Vector3(0.04, 0.055, 0.78), Color("59636e"), Vector3(0.05 + i * 0.3, 1.076, 0), Vector3.ZERO, 0.0))
	for i in 3:
		parts.append(box(Vector3(0.8, 0.42, 0.03), Color("4fd3bb"), Vector3(-0.95 + i * 0.95, 0.55, 0.53), Vector3.ZERO, 0.0))
		parts.append(box(Vector3(0.1, 0.03, 0.03), YELLOW, Vector3(-0.38 + i * 0.12, 1.29, 0.12), Vector3.ZERO, 0.0) if i > 0 else box(Vector3(0.3, 0.02, 0.12), WHITE, Vector3(-0.85, 1.3, 0.16), Vector3.ZERO, 0.0))
	return parts


static func _tray() -> Array:
	var parts := [
		box(Vector3(1.25, 0.1, 1.05), METAL, Vector3(0, 0.14, 0), Vector3.ZERO, 0.035),
		box(Vector3(1.1, 0.02, 0.9), Color("a3b0ba"), Vector3(0, 0.196, 0), Vector3.ZERO, 0.0),
	]
	for x in [-0.5, 0.5]:
		for z in [-0.4, 0.4]:
			parts.append(box(Vector3(0.12, 0.12, 0.12), IRON, Vector3(x, 0.05, z), Vector3.ZERO, 0.02))
	return parts


static func _trash() -> Array:
	var parts := [
		cyl(0.37, 0.29, 0.76, RED, Vector3(0, 0.4, 0), Vector3.ZERO, 0.04, 8),
		cyl(0.4, 0.4, 0.08, RED_DARK, Vector3(0, 0.8, 0), Vector3.ZERO, 0.035, 8),
		dome(0.38, RED, Vector3(0, 0.72, 0), Vector3.ZERO, 0.3, 0.035, Vector3.ONE, 8),
		box(Vector3(0.22, 0.05, 0.06), WHITE, Vector3(0, 1.12, 0), Vector3.ZERO, 0.02),
		cyl(0.31, 0.29, 0.1, RED_DARK, Vector3(0, 0.06, 0), Vector3.ZERO, 0.0, 8),
	]
	return parts


# ---- farm

static func _bed() -> Array:
	var parts := [box(Vector3(2.6, 0.2, 1.9), SOIL_DARK, Vector3(0, 0.1, 0), Vector3.ZERO, 0.0)]
	for z in [-0.45, 0.45]:
		parts.append(taper(Vector3(2.5, 0.12, 0.72), Vector2(0.96, 0.5), SOIL, Vector3(0, 0.25, z), Vector3.ZERO, 0.0))
	for i in 7:
		parts.append(blob(0.07, SOIL if i % 2 else SOIL_DARK, Vector3(-1.05 + i * 0.35, 0.21, sin(i * 2.1) * 0.12), Vector3(1.2, 0.7, 1), i, 0.2, 0.0))
	for z in [-1.0, 1.0]:
		parts.append(box(Vector3(2.75, 0.3, 0.14), WOOD, Vector3(0, 0.15, z), Vector3.ZERO, 0.035))
	for x in [-1.37, 1.37]:
		parts.append(box(Vector3(0.14, 0.3, 1.9), WOOD, Vector3(x, 0.15, 0), Vector3.ZERO, 0.035))
		for z in [-1.0, 1.0]:
			parts.append(box(Vector3(0.2, 0.4, 0.2), WOOD_LIGHT, Vector3(x, 0.2, z), Vector3.ZERO, 0.035))
	return parts


static func _plant_tomato() -> Array:
	var parts := [
		box(Vector3(0.05, 0.86, 0.05), WOOD_LIGHT, Vector3(-0.05, 0.42, -0.05), Vector3(0, 20, 0), 0.02),
		blob(0.25, LEAF, Vector3(0, 0.2, 0), Vector3(1.05, 0.75, 1.05), 1, 0.16, 0.03),
		blob(0.2, LEAF_LIGHT, Vector3(-0.04, 0.42, -0.03), Vector3(1, 0.8, 1), 2, 0.16, 0.03),
		blob(0.13, LEAF, Vector3(-0.05, 0.61, -0.05), Vector3.ONE, 3, 0.16, 0.025),
	]
	for i in 4:
		parts.append(blade(0.34, 0.16, LEAF_DARK if i % 2 else LEAF_LIGHT, Vector3(0, 0.3, 0), Vector3(0, i * 90.0 + 15.0, 0), 0.1, 0.18, 0.02))
	return parts


static func _plant_corn() -> Array:
	var parts := [
		cyl(0.035, 0.06, 1.15, LEAF_DARK, Vector3(0, 0.57, 0), Vector3.ZERO, 0.022, 6),
		cyl(0.0, 0.035, 0.2, Color("e8c46a"), Vector3(0, 1.24, 0), Vector3.ZERO, 0.018, 5),
	]
	for i in 3:
		parts.append(blade(0.17, 0.05, Color("e8c46a"), Vector3(0, 1.14, 0), Vector3(0, i * 120.0, 0), 0.13, 0.05, 0.012))
	for i in 6:
		parts.append(blade(0.6 - i * 0.045, 0.16, LEAF if i % 2 else LEAF_LIGHT, Vector3(0, 0.16 + i * 0.15, 0), Vector3(0, i * 137.0, 0), 0.24, 0.3, 0.022))
	return parts


static func _coop() -> Array:
	var wall := Color("f6e2ba")
	var parts := [
		box(Vector3(1.5, 0.9, 1.15), wall, Vector3(0, 0.72, -0.55), Vector3.ZERO, 0.045),
		prism(Vector3(1.9, 0.62, 1.5), RED, Vector3(0, 1.47, -0.55), Vector3.ZERO, 0.045),
		box(Vector3(0.14, 0.1, 1.54), RED_DARK, Vector3(0, 1.78, -0.55), Vector3.ZERO, 0.03),
		box(Vector3(0.46, 0.5, 0.05), DARK, Vector3(0, 0.6, 0.04), Vector3.ZERO, 0.0),
		box(Vector3(0.62, 0.08, 0.08), WOOD, Vector3(0, 0.9, 0.06), Vector3.ZERO, 0.025),
		box(Vector3(0.08, 0.56, 0.08), WOOD, Vector3(-0.28, 0.6, 0.06), Vector3.ZERO, 0.025),
		box(Vector3(0.08, 0.56, 0.08), WOOD, Vector3(0.28, 0.6, 0.06), Vector3.ZERO, 0.025),
		box(Vector3(0.42, 0.05, 0.62), WOOD_LIGHT, Vector3(0, 0.18, 0.32), Vector3(29, 0, 0), 0.025),
		# Straw showing in the round window.
		cyl(0.15, 0.15, 0.05, Color("f2c94c"), Vector3(0, 1.36, 0.2), Vector3(90, 0, 0), 0.025, 8),
	]
	for i in 3:
		parts.append(box(Vector3(0.42, 0.03, 0.05), WOOD_DARK, Vector3(0, 0.3 - i * 0.1, 0.17 + i * 0.17), Vector3(29, 0, 0), 0.0))
	for x in [-0.62, 0.62]:
		for z in [-0.95, -0.12]:
			parts.append(box(Vector3(0.14, 0.32, 0.14), WOOD_DARK, Vector3(x, 0.14, z), Vector3.ZERO, 0.025))
	# Low pen fence around the yard (open at the front for the crate).
	for i in 7:
		parts.append(_picket(Vector3(-1.5 + i * 0.5, 0, -1.45)))
	for i in range(1, 6):
		for x in [-1.5, 1.5]:
			parts.append(_picket(Vector3(x, 0, -1.45 + i * 0.5)))
	parts.append(box(Vector3(3.0, 0.08, 0.05), WOOD, Vector3(0, 0.32, -1.45), Vector3.ZERO, 0.02))
	for x in [-1.5, 1.5]:
		parts.append(box(Vector3(0.05, 0.08, 2.5), WOOD, Vector3(x, 0.32, -0.2), Vector3.ZERO, 0.02))
	return parts


static func _picket(pos: Vector3) -> Dictionary:
	return taper(Vector3(0.13, 0.52, 0.1), Vector2(0.55, 1.0), CREAM, pos + Vector3(0, 0.26, 0), Vector3.ZERO, 0.025)


static func _barn() -> Array:
	var red := Color("d6453b")
	var roof := Color("6d4a4f")
	var parts := [
		box(Vector3(2.3, 1.3, 1.8), red, Vector3(0, 0.65, -0.6), Vector3.ZERO, 0.05),
		# Gambrel roof: a steep lower part and a flat gable on top.
		taper(Vector3(2.3, 0.62, 1.8), Vector2(0.64, 1.0), red, Vector3(0, 1.58, -0.6), Vector3.ZERO, 0.0),
		prism(Vector3(1.48, 0.42, 1.8), red, Vector3(0, 2.08, -0.6), Vector3.ZERO, 0.0),
	]
	for s in [-1.0, 1.0]:
		parts.append(box(Vector3(0.12, 0.84, 2.1), roof, Vector3(1.0 * s, 1.58, -0.6), Vector3(0, 0, 33.7 * s), 0.045))
		parts.append(box(Vector3(0.96, 0.12, 2.1), roof, Vector3(0.38 * s, 2.13, -0.6), Vector3(0, 0, -29.6 * s), 0.045))
		parts.append(box(Vector3(0.1, 1.0, 0.05), WHITE, Vector3(0.46 * s, 0.5, 0.33), Vector3.ZERO, 0.0))
		parts.append(box(Vector3(0.09, 1.2, 0.04), WHITE, Vector3(0, 0.5, 0.345), Vector3(0, 0, 42.0 * s), 0.0))
		parts.append(box(Vector3(0.12, 1.3, 0.12), WHITE, Vector3(1.12 * s, 0.65, 0.28), Vector3.ZERO, 0.025))
	parts.append_array([
		box(Vector3(1.0, 1.0, 0.05), RED_DARK, Vector3(0, 0.5, 0.31), Vector3.ZERO, 0.025),
		box(Vector3(1.02, 0.1, 0.05), WHITE, Vector3(0, 1.0, 0.33), Vector3.ZERO, 0.0),
		box(Vector3(0.58, 0.5, 0.05), WHITE, Vector3(0, 1.62, 0.31), Vector3.ZERO, 0.025),
		box(Vector3(0.44, 0.36, 0.06), DARK, Vector3(0, 1.62, 0.315), Vector3.ZERO, 0.0),
		blob(0.19, Color("f2c94c"), Vector3(0, 1.48, 0.35), Vector3(1.5, 0.6, 0.6), 3, 0.15, 0.02),
	])
	return parts


static func _chicken() -> Array:
	var parts := [
		blob(0.23, WHITE, Vector3(0, 0.3, 0), Vector3(0.95, 0.88, 1.15), 0, 0.0, 0.03),
		taper(Vector3(0.18, 0.24, 0.18), Vector2(0.75, 0.75), WHITE, Vector3(0, 0.5, 0.15), Vector3(8, 0, 0), 0.03),
		taper(Vector3(0.2, 0.22, 0.1), Vector2(0.5, 0.7), WHITE, Vector3(0, 0.46, -0.25), Vector3(-28, 0, 0), 0.028),
		cyl(0.0, 0.05, 0.11, ORANGE, Vector3(0, 0.52, 0.29), Vector3(90, 0, 0), 0.014, 4),
		box(Vector3(0.04, 0.09, 0.06), RED, Vector3(0, 0.65, 0.2), Vector3.ZERO, 0.014),
		box(Vector3(0.04, 0.11, 0.06), RED, Vector3(0, 0.65, 0.13), Vector3.ZERO, 0.014),
		box(Vector3(0.04, 0.07, 0.04), RED, Vector3(0, 0.45, 0.27), Vector3.ZERO, 0.012),
	]
	for s in [-1.0, 1.0]:
		parts.append(taper(Vector3(0.06, 0.18, 0.26), Vector2(1, 0.8), Color("ece6da"), Vector3(0.2 * s, 0.32, -0.02), Vector3(14, 0, 0), 0.02))
		parts.append(box(Vector3(0.02, 0.045, 0.04), DARK, Vector3(0.085 * s, 0.555, 0.19), Vector3.ZERO, 0.0))
		parts.append(box(Vector3(0.03, 0.14, 0.03), ORANGE, Vector3(0.07 * s, 0.08, 0), Vector3.ZERO, 0.0))
		parts.append(box(Vector3(0.07, 0.025, 0.1), ORANGE, Vector3(0.07 * s, 0.015, 0.03), Vector3.ZERO, 0.0))
	return parts


static func _cow() -> Array:
	var pink := Color("ffb3b3")
	var patch := Color("4a3a36")
	var parts := [
		taper(Vector3(0.72, 0.62, 1.3), Vector2(0.82, 0.94), WHITE, Vector3(0, 0.82, 0), Vector3.ZERO, 0.045),
		taper(Vector3(0.4, 0.42, 0.42), Vector2(0.92, 0.92), WHITE, Vector3(0, 1.12, 0.8), Vector3(-8, 0, 0), 0.04),
		box(Vector3(0.44, 0.22, 0.2), pink, Vector3(0, 0.98, 1.04), Vector3.ZERO, 0.03),
		# Patches wrap over the edges of the body.
		box(Vector3(0.2, 0.36, 0.44), patch, Vector3(0.27, 1.0, 0.18), Vector3(0, 0, 9), 0.0),
		box(Vector3(0.2, 0.3, 0.36), patch, Vector3(-0.28, 0.92, -0.32), Vector3(0, 0, -9), 0.0),
		box(Vector3(0.3, 0.06, 0.3), patch, Vector3(-0.02, 1.12, -0.38), Vector3(0, 25, 0), 0.0),
		box(Vector3(0.2, 0.2, 0.22), patch, Vector3(0.12, 1.25, 0.79), Vector3(-8, 0, 0), 0.0),
		taper(Vector3(0.24, 0.14, 0.3), Vector2(1.4, 1.3), pink, Vector3(0, 0.46, -0.28), Vector3.ZERO, 0.02),
		box(Vector3(0.05, 0.5, 0.05), WHITE, Vector3(0, 0.8, -0.7), Vector3(10, 0, 0), 0.02),
		box(Vector3(0.09, 0.14, 0.09), patch, Vector3(0, 0.52, -0.75), Vector3(10, 0, 0), 0.015),
		box(Vector3(0.12, 0.14, 0.08), YELLOW, Vector3(0, 0.76, 0.76), Vector3.ZERO, 0.02),
	]
	for s in [-1.0, 1.0]:
		parts.append(cyl(0.0, 0.05, 0.18, CREAM, Vector3(0.13 * s, 1.4, 0.72), Vector3(0, 0, -22.0 * s), 0.018, 5))
		parts.append(taper(Vector3(0.22, 0.07, 0.14), Vector2(0.9, 0.7), patch, Vector3(0.28 * s, 1.2, 0.68), Vector3(0, 0, -18.0 * s), 0.02))
		parts.append(box(Vector3(0.05, 0.08, 0.03), DARK, Vector3(0.12 * s, 1.16, 1.015), Vector3.ZERO, 0.0))
		parts.append(box(Vector3(0.05, 0.05, 0.02), Color("c97878"), Vector3(0.1 * s, 1.0, 1.145), Vector3.ZERO, 0.0))
		for z in [-0.48, 0.46]:
			parts.append(taper(Vector3(0.17, 0.52, 0.17), Vector2(1.2, 1.2), WHITE, Vector3(0.23 * s, 0.29, z), Vector3.ZERO, 0.028))
			parts.append(box(Vector3(0.18, 0.1, 0.18), patch, Vector3(0.23 * s, 0.05, z), Vector3.ZERO, 0.0))
	return parts


static func _crate() -> Array:
	var parts := [box(Vector3(1.26, 0.06, 0.86), WOOD_DARK, Vector3(0, 0.14, 0), Vector3.ZERO, 0.0)]
	for z in [-0.42, 0.42]:
		parts.append(box(Vector3(1.32, 0.1, 0.07), WOOD_LIGHT, Vector3(0, 0.22, z), Vector3.ZERO, 0.028))
		parts.append(box(Vector3(1.32, 0.1, 0.07), WOOD, Vector3(0, 0.08, z), Vector3.ZERO, 0.028))
	for x in [-0.64, 0.64]:
		parts.append(box(Vector3(0.07, 0.1, 0.84), WOOD_LIGHT, Vector3(x, 0.22, 0), Vector3.ZERO, 0.028))
		parts.append(box(Vector3(0.07, 0.1, 0.84), WOOD, Vector3(x, 0.08, 0), Vector3.ZERO, 0.028))
	return parts


# ---- machines

## Fairground popcorn cart: open cabinet with a heap of popcorn, striped canopy and spoked wheels.
static func _machine_popcorn() -> Array:
	var parts := [
		box(Vector3(1.4, 0.6, 1.1), RED, Vector3(0, 0.55, 0), Vector3.ZERO, 0.045),
		box(Vector3(1.42, 0.1, 1.12), YELLOW, Vector3(0, 0.72, 0), Vector3.ZERO, 0.0),
		box(Vector3(1.46, 0.08, 1.16), CREAM, Vector3(0, 0.88, 0), Vector3.ZERO, 0.03),
		box(Vector3(1.2, 0.62, 0.06), GLASS, Vector3(0, 1.2, -0.46), Vector3.ZERO, 0.0),
		blob(0.46, CREAM, Vector3(-0.02, 0.94, 0.08), Vector3(1.2, 0.62, 0.9), 4, 0.14, 0.022),
		# Kettle hanging from the roof.
		cyl(0.2, 0.15, 0.2, METAL, Vector3(0.22, 1.46, -0.16), Vector3(0, 0, 14), 0.025, 8),
		box(Vector3(0.05, 0.22, 0.05), METAL_DARK, Vector3(0.22, 1.62, -0.16), Vector3.ZERO, 0.0),
		sphere(0.09, YELLOW, Vector3(0, 2.28, 0), Vector3.ONE, 0.025),
	]
	for i in 8:
		var a := TAU * i / 8.0
		parts.append(blob(0.09, CREAM if i % 2 else Color("ffe9a8"), Vector3(-0.02 + cos(a) * 0.4, 1.04 + 0.06 * (i % 3), 0.08 + sin(a) * 0.3), Vector3.ONE, i, 0.2, 0.015))
	for x in [-0.62, 0.62]:
		for z in [-0.47, 0.47]:
			parts.append(box(Vector3(0.07, 0.84, 0.07), YELLOW, Vector3(x, 1.3, z), Vector3.ZERO, 0.02))
	for i in 5:
		var c := RED if i % 2 == 0 else CREAM
		var x := -0.6 + i * 0.3
		parts.append(taper(Vector3(0.3, 0.42, 1.24), Vector2(1, 0.25), c, Vector3(x, 1.96, 0), Vector3.ZERO, 0.0 if i % 4 else 0.03))
		for z in [-0.62, 0.62]:
			parts.append(prism(Vector3(0.3, 0.12, 0.04), c, Vector3(x, 1.7, z), Vector3(0, 0, 180), 0.0))
	for x in [-0.74, 0.74]:
		parts.append_array(_spoked_wheel(0.36, YELLOW, Vector3(x, 0.36, 0.1)))
	return parts


static func _spoked_wheel(r: float, color: Color, pos: Vector3) -> Array:
	var parts := [
		cyl(r, r, 0.07, color, pos, Vector3(0, 0, 90), 0.028, 12),
		cyl(r * 0.8, r * 0.8, 0.075, RED_DARK, pos, Vector3(0, 0, 90), 0.0, 12),
		cyl(r * 0.24, r * 0.24, 0.11, color, pos, Vector3(0, 0, 90), 0.0, 8),
	]
	for i in 3:
		parts.append(box(Vector3(0.09, r * 1.75, 0.05), color, pos, Vector3(i * 60.0, 0, 0), 0.0))
	return parts


## Tomato press: tomatoes in a steel funnel, a tank below and a tap at the front.
static func _machine_ketchup() -> Array:
	var parts := [
		box(Vector3(1.5, 0.22, 1.3), IRON, Vector3(0, 0.12, 0), Vector3.ZERO, 0.04),
		cyl(0.52, 0.52, 0.8, RED, Vector3(0, 0.66, 0), Vector3.ZERO, 0.045, 10),
		cyl(0.535, 0.535, 0.24, WHITE, Vector3(0, 0.62, 0), Vector3.ZERO, 0.0, 10),
		cyl(0.56, 0.56, 0.08, METAL, Vector3(0, 0.3, 0), Vector3.ZERO, 0.0, 10),
		cyl(0.56, 0.56, 0.08, METAL, Vector3(0, 1.06, 0), Vector3.ZERO, 0.03, 10),
		cyl(0.7, 0.3, 0.42, METAL, Vector3(0, 1.32, 0), Vector3.ZERO, 0.04, 10),
		cyl(0.62, 0.62, 0.03, METAL_DARK, Vector3(0, 1.53, 0), Vector3.ZERO, 0.0, 10),
		# Tap and gauge.
		box(Vector3(0.12, 0.12, 0.3), METAL_DARK, Vector3(0.0, 0.42, 0.6), Vector3.ZERO, 0.022),
		box(Vector3(0.1, 0.14, 0.1), METAL_DARK, Vector3(0.0, 0.34, 0.72), Vector3.ZERO, 0.022),
		box(Vector3(0.24, 0.05, 0.06), YELLOW, Vector3(0.0, 0.51, 0.66), Vector3.ZERO, 0.018),
		cyl(0.13, 0.13, 0.06, WHITE, Vector3(0.0, 0.8, 0.53), Vector3(90, 0, 0), 0.022, 10),
		box(Vector3(0.025, 0.1, 0.02), RED, Vector3(0.02, 0.83, 0.565), Vector3(0, 0, -30), 0.0),
		# Side pipe back into the tank.
		cyl(0.06, 0.06, 0.62, METAL_DARK, Vector3(0.66, 0.74, 0), Vector3.ZERO, 0.022, 7),
		cyl(0.06, 0.06, 0.2, METAL_DARK, Vector3(0.58, 1.02, 0), Vector3(0, 0, 90), 0.022, 7),
		cyl(0.06, 0.06, 0.2, METAL_DARK, Vector3(0.58, 0.45, 0), Vector3(0, 0, 90), 0.022, 7),
	]
	for q in [Vector3(-0.22, 1.46, 0.14), Vector3(0.2, 1.44, 0.2), Vector3(0.04, 1.5, -0.18)]:
		parts.append_array(at(_tomato(), q, q.x * 300.0, 1.45))
	return parts


## Cheese dairy: a copper kettle of curd with a paddle, and finished wheels on the board beside it.
static func _machine_cheese() -> Array:
	var parts := [
		box(Vector3(1.6, 0.36, 1.35), Color("d8cdbb"), Vector3(0, 0.18, 0), Vector3.ZERO, 0.045),
		box(Vector3(1.66, 0.08, 1.4), WOOD_LIGHT, Vector3(0, 0.4, 0), Vector3.ZERO, 0.03),
		cyl(0.56, 0.4, 0.62, COPPER, Vector3(-0.2, 0.74, -0.06), Vector3.ZERO, 0.045, 10),
		cyl(0.62, 0.62, 0.08, COPPER.lightened(0.15), Vector3(-0.2, 1.08, -0.06), Vector3.ZERO, 0.03, 10),
		cyl(0.52, 0.52, 0.03, Color("fff0b8"), Vector3(-0.2, 1.12, -0.06), Vector3.ZERO, 0.0, 10),
		# Paddle on a frame over the kettle.
		box(Vector3(0.08, 1.5, 0.08), WOOD_DARK, Vector3(-0.2, 1.1, -0.66), Vector3.ZERO, 0.025),
		box(Vector3(0.08, 0.08, 0.72), WOOD_DARK, Vector3(-0.2, 1.82, -0.36), Vector3.ZERO, 0.025),
		box(Vector3(0.06, 0.72, 0.06), WOOD, Vector3(-0.2, 1.48, -0.06), Vector3.ZERO, 0.02),
		box(Vector3(0.4, 0.14, 0.05), WOOD_LIGHT, Vector3(-0.2, 1.18, -0.06), Vector3(0, 35, 0), 0.02),
		blob(0.1, CREAM, Vector3(-0.42, 1.13, 0.14), Vector3(1, 0.5, 1), 2, 0.15, 0.0),
		blob(0.08, CREAM, Vector3(0.02, 1.13, 0.1), Vector3(1, 0.5, 1), 5, 0.15, 0.0),
	]
	for i in 3:
		parts.append(cyl(0.24, 0.24, 0.17, CHEESE if i % 2 == 0 else ORANGE, Vector3(0.56, 0.53 + i * 0.18, 0.28 - i * 0.02), Vector3.ZERO, 0.028, 10))
	return parts


# ---- scenery

static func _tree(variant: int) -> Array:
	var greens := [Color("55b83c"), Color("74c447"), Color("3f9f3f")]
	var g: Color = greens[variant % greens.size()]
	var parts := [
		cyl(0.12, 0.24, 1.2, Color("9a6a43"), Vector3(0, 0.6, 0), Vector3.ZERO, 0.035, 6),
		blob(0.98, g, Vector3(0, 1.75, 0), Vector3(1, 0.85, 1), variant + 1, 0.12, 0.05),
		blob(0.7, g.lightened(0.12), Vector3(0.3, 2.4, 0.12), Vector3(1, 0.9, 1), variant + 4, 0.13, 0.045),
		blob(0.52, g.darkened(0.08), Vector3(-0.55, 2.15, -0.1), Vector3.ONE, variant + 7, 0.13, 0.04),
	]
	if variant % 3 == 1:
		for q in [Vector3(0.75, 1.8, 0.45), Vector3(0.2, 1.7, 0.92), Vector3(0.72, 2.45, 0.5), Vector3(-0.5, 1.9, 0.7), Vector3(0.95, 1.6, -0.1)]:
			parts.append(sphere(0.1, RED, q, Vector3.ONE, 0.02))
	return parts


static func _pine() -> Array:
	var g := Color("2f9a52")
	var parts := [cyl(0.12, 0.18, 0.7, Color("8a5a36"), Vector3(0, 0.35, 0), Vector3.ZERO, 0.035, 6)]
	for i in 4:
		var p := cyl(0.12 if i < 3 else 0.0, 1.0 - i * 0.2, 0.82 - i * 0.06, g.lightened(0.06 * i), Vector3(0, 0.95 + i * 0.52, 0), Vector3(0, i * 23.0, 0), 0.04, 7)
		p["facets"] = LEAFY
		parts.append(p)
	return parts


static func _cypress() -> Array:
	var g := Color("3a8a4a")
	return [
		cyl(0.1, 0.13, 0.5, Color("8a5a36"), Vector3(0, 0.25, 0), Vector3.ZERO, 0.03, 6),
		blob(0.5, g, Vector3(0, 1.35, 0), Vector3(1, 2.1, 1), 3, 0.07, 0.04),
		blob(0.34, g.lightened(0.1), Vector3(0, 2.3, 0), Vector3(1, 1.9, 1), 5, 0.07, 0.035),
	]


static func _palm() -> Array:
	var bark := Color("b98a58")
	var parts := []
	# The trunk leans a little and is built from stacked rings.
	for i in 6:
		var k := i / 5.0
		parts.append(cyl(0.17 - k * 0.04, 0.13 - k * 0.03, 0.46, bark if i % 2 == 0 else bark.darkened(0.12), Vector3(0.5 * k * k, 0.23 + i * 0.42, 0), Vector3(0, 0, -14.0 * k), 0.03, 7))
	var crown := Vector3(0.56, 2.62, 0)
	for i in 8:
		var long := i % 2 == 0
		parts.append(blade(1.5 if long else 1.15, 0.46, LEAF if long else LEAF_LIGHT, crown, Vector3(0, i * 45.0 + 10.0, 0), 0.32 if long else 0.5, 0.85 if long else 0.6, 0.03))
	for a in [20.0, 140.0, 260.0]:
		parts.append(sphere(0.13, Color("8a5a34"), crown + Vector3(cos(deg_to_rad(a)) * 0.17, -0.12, sin(deg_to_rad(a)) * 0.17), Vector3.ONE, 0.025))
	return parts


static func _bush() -> Array:
	return [
		blob(0.55, Color("4cb63c"), Vector3(0, 0.36, 0), Vector3(1, 0.85, 1), 1, 0.13, 0.04),
		blob(0.42, Color("66c84c"), Vector3(0.46, 0.27, 0.12), Vector3(1, 0.9, 1), 2, 0.13, 0.035),
		blob(0.38, Color("43a636"), Vector3(-0.42, 0.25, -0.05), Vector3.ONE, 3, 0.13, 0.035),
	]


static func _flowers(variant: int) -> Array:
	var cols := [Color("ff6b8a"), Color("ffd23f"), Color("b38cff"), Color("ffffff")]
	var parts := []
	for i in 5:
		parts.append(blade(0.34, 0.14, LEAF_DARK if i % 2 else LEAF, Vector3.ZERO, Vector3(0, i * 72.0 + variant * 20.0, 0), 0.12, 0.1, 0.015))
	for i in 5:
		var a := TAU * i / 5.0 + variant
		var c: Color = cols[(i + variant) % cols.size()]
		var h := 0.26 + 0.09 * (i % 3)
		var q := Vector3(cos(a) * 0.2, 0, sin(a) * 0.2)
		parts.append(box(Vector3(0.03, h, 0.03), LEAF_DARK, q + Vector3(0, h * 0.5, 0), Vector3.ZERO, 0.0))
		parts.append(cyl(0.1, 0.04, 0.07, c, q + Vector3(0, h + 0.02, 0), Vector3(12, i * 50.0, 0), 0.018, 6))
		parts.append(cyl(0.035, 0.045, 0.04, YELLOW if c != YELLOW else ORANGE, q + Vector3(0, h + 0.065, 0), Vector3(12, 0, 0), 0.0, 5))
	return parts


## Small tuft that breaks up large lawns.
static func _grass(variant: int) -> Array:
	var parts := []
	for i in 4:
		parts.append(blade(0.2 + 0.05 * (i % 2), 0.09, LEAF if (i + variant) % 2 else LEAF_LIGHT, Vector3.ZERO, Vector3(0, i * 90.0 + variant * 31.0, 0), 0.24 + 0.05 * (i % 3), 0.03, 0.0))
	return parts


static func _rock(variant: int) -> Array:
	var c := Color("a9b0b5")
	return [
		blob(0.42, c, Vector3(0, 0.16, 0), Vector3(1.2, 0.72, 1), 11 + variant, 0.2, 0.035),
		blob(0.24, c.lightened(0.15), Vector3(0.36, 0.1, 0.22), Vector3(1, 0.8, 1), 14 + variant, 0.2, 0.03),
	]


static func _stump() -> Array:
	return [
		cyl(0.3, 0.38, 0.42, Color("8a5a36"), Vector3(0, 0.21, 0), Vector3.ZERO, 0.035, 8),
		cyl(0.26, 0.26, 0.02, WOOD_LIGHT, Vector3(0, 0.425, 0), Vector3.ZERO, 0.0, 8),
		cyl(0.13, 0.13, 0.02, WOOD, Vector3(0, 0.432, 0), Vector3.ZERO, 0.0, 8),
		box(Vector3(0.06, 0.62, 0.06), WOOD_LIGHT, Vector3(0.12, 0.66, 0), Vector3(0, 0, -28), 0.02),
		taper(Vector3(0.3, 0.16, 0.06), Vector2(0.7, 1), METAL, Vector3(0.02, 0.5, 0), Vector3(0, 0, -28), 0.02),
	]


static func _lamp() -> Array:
	return [
		cyl(0.12, 0.2, 0.26, IRON, Vector3(0, 0.13, 0), Vector3.ZERO, 0.028, 6),
		cyl(0.05, 0.07, 2.5, IRON, Vector3(0, 1.45, 0), Vector3.ZERO, 0.025, 6),
		cyl(0.16, 0.1, 0.08, IRON, Vector3(0, 2.7, 0), Vector3.ZERO, 0.022, 6),
		cyl(0.2, 0.14, 0.36, GLOW, Vector3(0, 2.92, 0), Vector3.ZERO, 0.022, 6),
		cyl(0.03, 0.27, 0.2, IRON, Vector3(0, 3.2, 0), Vector3.ZERO, 0.025, 6),
		sphere(0.05, YELLOW, Vector3(0, 3.33, 0), Vector3.ONE, 0.015),
	]


static func _bench() -> Array:
	var parts := []
	for i in 3:
		parts.append(box(Vector3(1.6, 0.07, 0.15), WOOD, Vector3(0, 0.45, -0.17 + i * 0.18), Vector3.ZERO, 0.022))
	for i in 2:
		parts.append(box(Vector3(1.6, 0.15, 0.06), WOOD_LIGHT, Vector3(0, 0.64 + i * 0.19, -0.27 - i * 0.035), Vector3(-10, 0, 0), 0.022))
	for x in [-0.62, 0.62]:
		parts.append(box(Vector3(0.08, 0.42, 0.46), IRON, Vector3(x, 0.21, 0), Vector3.ZERO, 0.02))
		parts.append(box(Vector3(0.08, 0.5, 0.05), IRON, Vector3(x, 0.68, -0.33), Vector3(-10, 0, 0), 0.02))
	return parts


## Beach umbrella with a towel in its shade.
static func _parasol(variant: int) -> Array:
	var cols := [RED, BLUE, ORANGE, Color("ff7eb6")]
	var c: Color = cols[variant % cols.size()]
	return [
		cyl(0.035, 0.035, 2.1, WHITE, Vector3(0, 1.05, 0), Vector3(0, 0, 7), 0.02, 6),
		striped(0.0, 1.1, 0.5, c, WHITE, Vector3(-0.12, 2.02, 0), Vector3(0, 0, 7), 0.035, 10),
		sphere(0.07, YELLOW, Vector3(-0.15, 2.3, 0), Vector3.ONE, 0.018),
		box(Vector3(0.75, 0.03, 1.4), c.lightened(0.25), Vector3(0.75, 0.02, 0.1), Vector3(0, 12, 0), 0.0),
		box(Vector3(0.76, 0.032, 0.2), WHITE, Vector3(0.86, 0.021, 0.6), Vector3(0, 12, 0), 0.0),
	]


static func _sunbed(variant: int) -> Array:
	var c: Color = [Color("ffd23f"), Color("7fd0ff"), Color("ff9db0")][variant % 3]
	var parts := [
		box(Vector3(0.66, 0.08, 1.2), c, Vector3(0, 0.3, 0.2), Vector3.ZERO, 0.028),
		box(Vector3(0.66, 0.08, 0.66), c, Vector3(0, 0.47, -0.64), Vector3(33, 0, 0), 0.028),
	]
	for x in [-0.28, 0.28]:
		for z in [-0.35, 0.7]:
			parts.append(box(Vector3(0.07, 0.28, 0.07), WHITE, Vector3(x, 0.13, z), Vector3.ZERO, 0.018))
	return parts


static func _beach_ball() -> Array:
	return [
		{"t": "capsule", "r": 0.26, "h": 0.52, "seg": 9, "color": WHITE, "xf": _xf(Vector3(0, 0.26, 0), Vector3(20, 0, 25), Vector3.ONE), "o": 0.028},
		{"t": "cyl", "top": 0.17, "bottom": 0.262, "h": 0.12, "seg": 9, "color": RED, "xf": _xf(Vector3(-0.05, 0.4, 0.03), Vector3(20, 0, 25), Vector3.ONE), "o": 0.0},
		{"t": "cyl", "top": 0.262, "bottom": 0.17, "h": 0.12, "seg": 9, "color": BLUE, "xf": _xf(Vector3(0.05, 0.12, -0.03), Vector3(20, 0, 25), Vector3.ONE), "o": 0.0},
	]


## Little sailing boat; it floats with its water line at y = 0.
static func _boat(variant: int) -> Array:
	var c: Color = [RED, BLUE, Color("39c6ad")][variant % 3]
	return [
		taper(Vector3(0.7, 0.5, 2.0), Vector2(1.5, 1.25), c, Vector3(0, 0.15, 0), Vector3.ZERO, 0.045),
		box(Vector3(1.06, 0.08, 2.5), WHITE, Vector3(0, 0.42, 0), Vector3.ZERO, 0.03),
		box(Vector3(0.72, 0.05, 1.9), WOOD, Vector3(0, 0.46, 0), Vector3.ZERO, 0.0),
		cyl(0.04, 0.05, 2.6, WOOD_DARK, Vector3(0, 1.75, 0.25), Vector3.ZERO, 0.022, 6),
		prism(Vector3(1.2, 1.9, 0.05), CREAM, Vector3(0, 1.65, -0.42), Vector3(0, 90, 0), 0.03, 0.0),
		prism(Vector3(0.6, 1.4, 0.05), c.lightened(0.3), Vector3(0, 1.4, 0.65), Vector3(0, 90, 0), 0.03, 1.0),
		prism(Vector3(0.3, 0.2, 0.04), RED, Vector3(0, 3.05, 0.1), Vector3(0, 90, 0), 0.015, 1.0),
	]


static func _sheep() -> Array:
	var wool := Color("fffaf0")
	var face := Color("5a4a48")
	var parts := [
		blob(0.44, wool, Vector3(0, 0.62, 0), Vector3(0.88, 0.82, 1.2), 2, 0.1, 0.035),
		blob(0.2, wool, Vector3(0, 0.92, 0.42), Vector3(1.1, 0.7, 0.9), 4, 0.12, 0.028),
		taper(Vector3(0.22, 0.26, 0.24), Vector2(0.9, 0.9), face, Vector3(0, 0.78, 0.58), Vector3(-12, 0, 0), 0.028),
	]
	for s in [-1.0, 1.0]:
		parts.append(box(Vector3(0.16, 0.05, 0.08), face, Vector3(0.18 * s, 0.86, 0.5), Vector3(0, 0, -20.0 * s), 0.018))
		parts.append(box(Vector3(0.045, 0.05, 0.02), WHITE, Vector3(0.065 * s, 0.83, 0.71), Vector3.ZERO, 0.0))
		for z in [-0.26, 0.28]:
			parts.append(box(Vector3(0.1, 0.34, 0.1), face, Vector3(0.2 * s, 0.17, z), Vector3.ZERO, 0.02))
	return parts


## Bazaar stall with a striped roof.
static func _stall(variant: int) -> Array:
	var cols := [Color("d9484a"), Color("2f8fb8"), Color("5aa845"), Color("8a5bd0")]
	var c: Color = cols[variant % cols.size()]
	var parts := [
		box(Vector3(2.2, 0.7, 0.9), WOOD, Vector3(0, 0.35, 0.1), Vector3.ZERO, 0.04),
		box(Vector3(2.3, 0.08, 1.0), WOOD_LIGHT, Vector3(0, 0.74, 0.1), Vector3.ZERO, 0.03),
	]
	for x in [-1.05, 1.05]:
		for z in [-0.6, 0.5]:
			parts.append(box(Vector3(0.09, 2.0 if z < 0.0 else 1.75, 0.09), WOOD_DARK, Vector3(x, 1.0 if z < 0.0 else 0.87, z), Vector3.ZERO, 0.025))
	for i in 6:
		var k := c if i % 2 == 0 else CREAM
		var x := -1.0 + i * 0.4
		parts.append(box(Vector3(0.4, 0.08, 1.6), k, Vector3(x, 1.95, 0.05), Vector3(13, 0, 0), 0.0 if i > 0 and i < 5 else 0.03))
		parts.append(prism(Vector3(0.4, 0.16, 0.04), k, Vector3(x, 1.68, 0.84), Vector3(0, 0, 180), 0.0))
	var goods := [RED, ORANGE, YELLOW, LEAF]
	for i in 4:
		var x := -0.8 + i * 0.53
		parts.append(taper(Vector3(0.44, 0.14, 0.6), Vector2(1.08, 1.08), WOOD_DARK, Vector3(x, 0.84, 0.12), Vector3.ZERO, 0.022))
		parts.append(blob(0.25, goods[(i + variant) % 4], Vector3(x, 0.88, 0.12), Vector3(0.8, 0.5, 1.1), i, 0.18, 0.018))
	return parts


static func _jars() -> Array:
	var clay := Color("d9774a")
	return [
		cyl(0.3, 0.2, 0.42, clay, Vector3(0, 0.21, 0), Vector3.ZERO, 0.035, 8),
		cyl(0.14, 0.3, 0.24, clay, Vector3(0, 0.54, 0), Vector3.ZERO, 0.035, 8),
		cyl(0.18, 0.14, 0.1, clay.lightened(0.15), Vector3(0, 0.7, 0), Vector3.ZERO, 0.028, 8),
		cyl(0.302, 0.302, 0.06, CREAM, Vector3(0, 0.4, 0), Vector3.ZERO, 0.0, 8),
		cyl(0.2, 0.14, 0.3, Color("3f8fae"), Vector3(0.5, 0.15, 0.15), Vector3.ZERO, 0.03, 8),
		cyl(0.1, 0.2, 0.16, Color("3f8fae"), Vector3(0.5, 0.38, 0.15), Vector3.ZERO, 0.03, 8),
	]


## House across the street. The camera only ever sees its +Z and +X sides, so those get the details.
static func _house(variant: int, style: String) -> Array:
	var walls: Array = {
		"town": [Color("ffb3a7"), Color("a8d8ff"), Color("ffe08a"), Color("c5e8b0"), Color("e0c3ff")],
		"cabin": [Color("b57c48"), Color("c48b58"), Color("a26c3f")],
		"stone": [Color("f3dfba"), Color("eccda4"), Color("f7e8cd")],
	}[style]
	var roofs: Array = {
		"town": [Color("c4574a"), Color("5b7fa8"), Color("a8703f")],
		"cabin": [Color("4c7a62"), Color("5f6c84")],
		"stone": [Color("c96a43"), Color("b85a3c")],
	}[style]
	var col: Color = walls[variant % walls.size()]
	var roof: Color = roofs[variant % roofs.size()]
	var w := 5.0 + float(variant % 2)
	var trim := WHITE if style != "cabin" else WOOD_LIGHT
	var bloom: Color = [RED, YELLOW, Color("ff7eb6")][variant % 3]
	var parts := [
		box(Vector3(w, 3.0, 4.0), col, Vector3(0, 1.5, 0), Vector3.ZERO, 0.06),
		box(Vector3(w + 0.1, 0.4, 4.1), col.darkened(0.25), Vector3(0, 0.2, 0), Vector3.ZERO, 0.0),
		prism(Vector3(4.0, 1.5, w), col, Vector3(0, 3.7, 0), Vector3(0, 90, 0), 0.0),
		box(Vector3(w + 0.8, 0.2, 0.3), roof.darkened(0.15), Vector3(0, 4.55, 0), Vector3.ZERO, 0.035),
		box(Vector3(0.6, 1.5, 0.6), Color("b0624b"), Vector3(-w * 0.25, 4.5, 0.8), Vector3.ZERO, 0.04),
		box(Vector3(0.74, 0.16, 0.74), Color("8f4a38"), Vector3(-w * 0.25, 5.28, 0.8), Vector3.ZERO, 0.03),
		# Garden door with a step.
		box(Vector3(1.16, 1.9, 0.1), trim, Vector3(w * 0.26, 0.98, 2.02), Vector3.ZERO, 0.028),
		box(Vector3(0.96, 1.74, 0.14), roof.lightened(0.1), Vector3(w * 0.26, 0.92, 2.03), Vector3.ZERO, 0.0),
		box(Vector3(0.1, 0.1, 0.08), YELLOW, Vector3(w * 0.26 + 0.34, 0.95, 2.12), Vector3.ZERO, 0.0),
		box(Vector3(1.5, 0.2, 0.7), Color("cfc6b8"), Vector3(w * 0.26, 0.1, 2.35), Vector3.ZERO, 0.03),
	]
	# Roof slabs with rows of tiles.
	for s in [-1.0, 1.0]:
		var tilt := Vector3(36.9 * s, 0, 0)
		parts.append(box(Vector3(w + 0.7, 0.2, 2.95), roof, Vector3(0, 3.72, 1.12 * s), tilt, 0.05))
		for i in 4:
			var d := -1.1 + i * 0.68
			var off := Basis(Vector3.RIGHT, deg_to_rad(tilt.x)) * Vector3(0, 0.12, d * s)
			parts.append(box(Vector3(w + 0.66, 0.06, 0.12), roof.darkened(0.12), Vector3(0, 3.72, 1.12 * s) + off, tilt, 0.0))
	# Windows with flower boxes.
	var spots := [[Vector3(-w * 0.2, 1.75, 2.02), 0.0], [Vector3(w * 0.5 + 0.02, 1.75, 0.95), 90.0], [Vector3(w * 0.5 + 0.02, 1.75, -0.95), 90.0]]
	for q in spots:
		var win := [
			box(Vector3(1.0, 1.06, 0.1), trim, Vector3.ZERO, Vector3.ZERO, 0.028),
			box(Vector3(0.78, 0.84, 0.13), GLASS, Vector3.ZERO, Vector3.ZERO, 0.0),
			box(Vector3(0.07, 0.84, 0.15), trim, Vector3.ZERO, Vector3.ZERO, 0.0),
			box(Vector3(0.78, 0.07, 0.15), trim, Vector3.ZERO, Vector3.ZERO, 0.0),
			box(Vector3(1.05, 0.2, 0.28), WOOD, Vector3(0, -0.62, 0.14), Vector3.ZERO, 0.025),
		]
		for i in 4:
			win.append(blob(0.14, bloom if i % 2 == 0 else LEAF, Vector3(-0.36 + i * 0.24, -0.46, 0.16), Vector3.ONE, i, 0.15, 0.0))
		parts.append_array(at(win, q[0], q[1]))
	if style == "cabin":
		for i in 5:
			parts.append(box(Vector3(w + 0.06, 0.07, 4.06), col.darkened(0.18), Vector3(0, 0.75 + i * 0.5, 0), Vector3.ZERO, 0.0))
	return parts


## Street car facing +Z. Variant 0 is a hatchback, 1 a van, 2 a pickup with crates of produce.
static func _car(body: Color, variant := 0) -> Array:
	var trim := IRON
	var parts := []
	var half := 1.12
	match variant:
		1:
			parts.append_array([
				box(Vector3(1.16, 0.5, 2.3), body, Vector3(0, 0.52, 0), Vector3.ZERO, 0.045),
				taper(Vector3(1.12, 0.72, 2.1), Vector2(0.88, 0.86), body.lightened(0.08), Vector3(0, 1.1, -0.06), Vector3.ZERO, 0.045, Vector2(0, -0.08)),
				taper(Vector3(1.13, 0.42, 0.52), Vector2(0.94, 0.7), GLASS, Vector3(0, 1.06, 0.62), Vector3.ZERO, 0.0, Vector2(0, -0.06)),
				taper(Vector3(0.88, 0.42, 0.1), Vector2(0.92, 1), GLASS, Vector3(0, 1.06, 0.93), Vector3(-15, 0, 0), 0.0),
				box(Vector3(1.18, 0.12, 2.32), WHITE, Vector3(0, 0.68, 0), Vector3.ZERO, 0.0),
			])
		2:
			parts.append_array([
				box(Vector3(1.14, 0.42, 2.3), body, Vector3(0, 0.48, 0), Vector3.ZERO, 0.045),
				taper(Vector3(1.04, 0.56, 0.95), Vector2(0.84, 0.66), body.lightened(0.1), Vector3(0, 0.95, 0.42), Vector3.ZERO, 0.04, Vector2(0, -0.06)),
				taper(Vector3(1.05, 0.34, 0.6), Vector2(0.9, 0.78), GLASS, Vector3(0, 0.94, 0.4), Vector3.ZERO, 0.0, Vector2(0, -0.03)),
				taper(Vector3(0.82, 0.36, 0.1), Vector2(0.9, 1), GLASS, Vector3(0, 0.94, 0.8), Vector3(-26, 0, 0), 0.0),
				box(Vector3(1.0, 0.08, 1.15), trim, Vector3(0, 0.7, -0.55), Vector3.ZERO, 0.0),
			])
			parts.append_array(at(_crate(), Vector3(0, 0.7, -0.55), 90, 0.75))
			for i in 4:
				parts.append_array(at(_tomato(), Vector3(-0.17 + (i % 2) * 0.34, 0.86, -0.32 - float(i >> 1) * 0.32), i * 50.0, 0.95))
			for x in [-0.15, 0.15]:
				parts.append_array(at(_milk(), Vector3(x, 0.86, -0.95), 0, 0.85))
		_:
			half = 1.02
			parts.append_array([
				box(Vector3(1.1, 0.44, 2.05), body, Vector3(0, 0.48, 0), Vector3.ZERO, 0.045),
				taper(Vector3(1.0, 0.5, 1.3), Vector2(0.82, 0.62), body.lightened(0.1), Vector3(0, 0.94, -0.14), Vector3.ZERO, 0.04, Vector2(0, -0.06)),
				taper(Vector3(1.01, 0.32, 0.92), Vector2(0.88, 0.74), GLASS, Vector3(0, 0.92, -0.16), Vector3.ZERO, 0.0, Vector2(0, -0.03)),
				taper(Vector3(0.78, 0.34, 0.1), Vector2(0.88, 1), GLASS, Vector3(0, 0.92, 0.38), Vector3(-30, 0, 0), 0.0),
				taper(Vector3(0.78, 0.3, 0.1), Vector2(0.88, 1), GLASS, Vector3(0, 0.92, -0.72), Vector3(18, 0, 0), 0.0),
			])
	for x in [-0.34, 0.34]:
		parts.append(box(Vector3(0.24, 0.14, 0.05), GLOW, Vector3(x, 0.55, half), Vector3.ZERO, 0.0))
		parts.append(box(Vector3(0.24, 0.12, 0.05), RED_DARK, Vector3(x, 0.55, -half - 0.02), Vector3.ZERO, 0.0))
	for z in [half - 0.02, -half + 0.02]:
		parts.append(box(Vector3(1.16, 0.14, 0.14), trim, Vector3(0, 0.32, z), Vector3.ZERO, 0.02))
	parts.append(box(Vector3(0.34, 0.12, 0.04), WHITE, Vector3(0, 0.36, half + 0.05), Vector3.ZERO, 0.0))
	var wheel_z := 0.74 if variant != 0 else 0.64
	for x in [-0.53, 0.53]:
		for z in [-wheel_z, wheel_z]:
			parts.append(cyl(0.25, 0.25, 0.18, TIRE, Vector3(x, 0.25, z), Vector3(0, 0, 90), 0.025, 10))
			parts.append(cyl(0.12, 0.12, 0.2, METAL, Vector3(x, 0.25, z), Vector3(0, 0, 90), 0.0, 6))
	return parts


## Delivery scooter facing +Z with an insulated box on the back.
## One neighbourhood of Rosacity as a tile for the city map: ground, houses, trees and a shop.
static func _map_tile(n: int) -> Array:
	var look: Dictionary = Content.BRANCHES[n]
	var grass: Color = look["grass"]
	var parts := [
		box(Vector3(9.6, 0.5, 9.6), grass, Vector3(0, -0.25, 0), Vector3.ZERO, 0.06),
		box(Vector3(9.7, 0.5, 9.7), Color("c49a6c"), Vector3(0, -0.72, 0), Vector3.ZERO, 0.06),
		box(Vector3(9.6, 0.04, 1.5), Color("9aa0ab"), Vector3(0, 0.01, 2.1), Vector3.ZERO, 0.0),
	]
	for i in 5:
		parts.append(box(Vector3(0.8, 0.02, 0.12), WHITE, Vector3(-4.0 + i * 2.0, 0.04, 2.1), Vector3.ZERO, 0.0))
	# The shop: walls, a striped awning in the colours of the branch and a big sign.
	var awning: Color = look["awning"]
	parts.append(box(Vector3(3.0, 1.7, 2.2), Color("fff3dc"), Vector3(1.0, 0.85, -0.6), Vector3.ZERO, 0.05))
	parts.append(box(Vector3(3.2, 0.24, 2.4), look["band"], Vector3(1.0, 1.8, -0.6), Vector3.ZERO, 0.05))
	parts.append(box(Vector3(0.8, 1.1, 0.06), WOOD_DARK, Vector3(1.9, 0.55, 0.52), Vector3.ZERO, 0.0))
	parts.append(box(Vector3(1.4, 0.8, 0.06), GLASS, Vector3(0.6, 0.75, 0.52), Vector3.ZERO, 0.0))
	for i in 6:
		parts.append(box(Vector3(0.52, 0.1, 0.95), awning if i % 2 == 0 else CREAM, Vector3(-0.3 + i * 0.52, 1.42, 0.85), Vector3(22, 0, 0), 0.03))
	parts.append(box(Vector3(1.7, 0.7, 0.16), look["sign"], Vector3(1.0, 2.25, 0.4), Vector3.ZERO, 0.04))
	parts.append(box(Vector3(1.5, 0.5, 0.05), look["sign_face"], Vector3(1.0, 2.25, 0.5), Vector3.ZERO, 0.0))
	match str(look["scenery"]):
		"beach":
			parts.append(box(Vector3(9.6, 0.06, 1.7), Color("4fb9e6"), Vector3(0, 0.01, 3.95), Vector3.ZERO, 0.0))
			parts.append(box(Vector3(9.6, 0.05, 0.16), WHITE, Vector3(0, 0.03, 3.1), Vector3.ZERO, 0.0))
			for p in [Vector3(-3.4, 0, -2.6), Vector3(-1.6, 0, 0.4), Vector3(3.8, 0, -2.9), Vector3(-3.9, 0, 0.6)]:
				parts.append_array(at(_palm(), p, p.x * 50.0, 0.8))
			parts.append_array(at(_parasol(0), Vector3(-2.9, 0, -0.8), 0, 0.9))
			parts.append_array(at(_house(1, "stone"), Vector3(-1.3, 0, -3.3), 0, 0.42))
			parts.append_array(at(_boat(0), Vector3(2.6, 0.05, 3.9), 70, 0.7))
		"highland":
			parts.append(taper(Vector3(4.4, 2.8, 3.2), Vector2(0.2, 0.2), Color("7fa58f"), Vector3(-2.3, 1.4, -3.0), Vector3(0, 12, 0), 0.05))
			parts.append(taper(Vector3(1.5, 0.8, 1.2), Vector2(0.2, 0.2), WHITE, Vector3(-2.3, 2.55, -3.0), Vector3(0, 12, 0), 0.0))
			for p in [Vector3(-3.9, 0, -0.6), Vector3(3.7, 0, -3.3), Vector3(3.9, 0, -1.2), Vector3(-1.4, 0, 0.7), Vector3(3.4, 0, 3.9), Vector3(-0.6, 0, -3.8)]:
				parts.append_array(at(_pine(), p, p.x * 50.0, 0.62))
			parts.append_array(at(_house(0, "cabin"), Vector3(-2.9, 0, 0.1), 0, 0.36))
			parts.append_array(at(_sheep(), Vector3(-2.6, 0, 3.9), 40, 1.1))
			parts.append_array(at(_sheep(), Vector3(-0.9, 0, 4.0), 110, 1.0))
		"bazaar":
			parts.append_array(at(_house(0, "stone"), Vector3(-2.6, 0, -2.9), 0, 0.46))
			parts.append_array(at(_house(2, "stone"), Vector3(3.2, 0, -3.4), 0, 0.4))
			for i in 3:
				parts.append_array(at(_stall(i), Vector3(-3.4 + i * 2.7, 0, 3.8), 0, 0.72))
			parts.append_array(at(_stall(3), Vector3(-2.6, 0, 0.3), 0, 0.72))
			parts.append_array(at(_cypress(), Vector3(-4.2, 0, -0.4), 0, 0.7))
			parts.append_array(at(_cypress(), Vector3(4.2, 0, 0.2), 0, 0.7))
		_:
			parts.append_array(at(_house(0, "town"), Vector3(-2.9, 0, -2.9), 0, 0.42))
			parts.append_array(at(_house(1, "town"), Vector3(0.2, 0, -3.6), 0, 0.42))
			parts.append_array(at(_house(3, "town"), Vector3(3.3, 0, -3.3), 0, 0.42))
			for p in [Vector3(-3.9, 0, 0.2), Vector3(-1.5, 0, 0.5), Vector3(4.0, 0, 0.1), Vector3(-3.5, 0, 3.9), Vector3(0.5, 0, 4.0), Vector3(3.6, 0, 3.8)]:
				parts.append_array(at(_tree(int(absf(p.x))), p, p.x * 50.0, 0.55))
	return parts


## The shop's own delivery truck, front toward +Z, with an open wooden bed for the goods.
static func _truck() -> Array:
	var body := TEAL
	var parts := [
		box(Vector3(1.2, 0.14, 3.1), IRON, Vector3(0, 0.42, 0), Vector3.ZERO, 0.035),  # chassis
		box(Vector3(1.3, 0.5, 1.15), body, Vector3(0, 0.74, 0.98), Vector3.ZERO, 0.045),  # cab, lower half
		taper(Vector3(1.24, 0.62, 0.98), Vector2(0.86, 0.72), body.lightened(0.1), Vector3(0, 1.28, 0.9), Vector3.ZERO, 0.045, Vector2(0, -0.1)),
		taper(Vector3(1.25, 0.38, 0.62), Vector2(0.92, 0.78), GLASS, Vector3(0, 1.26, 0.88), Vector3.ZERO, 0.0, Vector2(0, -0.05)),
		taper(Vector3(0.96, 0.4, 0.08), Vector2(0.9, 1), GLASS, Vector3(0, 1.26, 1.32), Vector3(-19, 0, 0), 0.0),
		box(Vector3(1.32, 0.12, 1.17), CREAM, Vector3(0, 0.9, 0.98), Vector3.ZERO, 0.0),
		box(Vector3(1.34, 0.12, 1.86), WOOD, Vector3(0, 0.55, -0.6), Vector3.ZERO, 0.04),  # bed
		box(Vector3(1.3, 0.62, 0.08), WOOD_DARK, Vector3(0, 0.9, 0.34), Vector3.ZERO, 0.03),
		box(Vector3(1.34, 0.12, 0.08), WOOD_DARK, Vector3(0, 0.67, -1.51), Vector3.ZERO, 0.025),
		box(Vector3(0.5, 0.2, 0.05), IRON, Vector3(0, 0.66, 1.57), Vector3.ZERO, 0.0),  # grille
		box(Vector3(1.32, 0.15, 0.14), IRON, Vector3(0, 0.44, 1.56), Vector3.ZERO, 0.025),
		box(Vector3(0.36, 0.13, 0.04), WHITE, Vector3(0, 0.45, 1.65), Vector3.ZERO, 0.0),
	]
	for s in [-1.0, 1.0]:
		parts.append(box(Vector3(0.24, 0.16, 0.05), GLOW, Vector3(0.44 * s, 0.7, 1.57), Vector3.ZERO, 0.015))
		parts.append(box(Vector3(0.18, 0.1, 0.05), RED_DARK, Vector3(0.52 * s, 0.5, -1.56), Vector3.ZERO, 0.0))
		parts.append(box(Vector3(0.08, 0.16, 0.12), IRON, Vector3(0.7 * s, 1.12, 1.3), Vector3.ZERO, 0.02))  # mirrors
		for y in [0.74, 0.96]:
			parts.append(box(Vector3(0.07, 0.15, 1.86), WOOD if y < 0.9 else WOOD.lightened(0.12), Vector3(0.64 * s, y, -0.6), Vector3.ZERO, 0.025))
		for z in [-1.45, 0.2]:
			parts.append(box(Vector3(0.1, 0.5, 0.1), WOOD_DARK, Vector3(0.64 * s, 0.84, z), Vector3.ZERO, 0.0))
		for z in [-0.98, 0.98]:
			parts.append(cyl(0.31, 0.31, 0.22, TIRE, Vector3(0.58 * s, 0.31, z), Vector3(0, 0, 90), 0.028, 10))
			parts.append(cyl(0.15, 0.15, 0.24, METAL, Vector3(0.58 * s, 0.31, z), Vector3(0, 0, 90), 0.0, 6))
	return parts


static func _truck_loaded() -> Array:
	var parts := _truck()
	for i in 6:
		var pos := Vector3(-0.36 + (i % 3) * 0.36, 0.62, -0.98 + (i / 3) * 0.5)
		parts.append_array(at([_tomato(), _milk(), _corn()][i % 3], pos, i * 40.0, 1.2))
	return parts


static func _scooter() -> Array:
	var body := Color("e8604c")
	var parts := [
		box(Vector3(0.36, 0.1, 0.75), body, Vector3(0, 0.3, 0.1), Vector3.ZERO, 0.03),  # foot board
		taper(Vector3(0.42, 0.4, 0.8), Vector2(0.82, 0.86), body, Vector3(0, 0.46, -0.42), Vector3.ZERO, 0.04),  # rear body
		taper(Vector3(0.34, 0.12, 0.62), Vector2(0.9, 0.9), DARK, Vector3(0, 0.71, -0.24), Vector3.ZERO, 0.025),  # seat
		taper(Vector3(0.44, 0.66, 0.12), Vector2(0.72, 1), body, Vector3(0, 0.62, 0.5), Vector3(-14, 0, 0), 0.04),  # front shield
		cyl(0.035, 0.035, 0.4, METAL_DARK, Vector3(0, 1.0, 0.42), Vector3(-14, 0, 0), 0.018, 6),  # steering column
		cyl(0.035, 0.035, 0.6, METAL_DARK, Vector3(0, 1.16, 0.38), Vector3(0, 0, 90), 0.02, 6),  # handlebar
		cyl(0.1, 0.1, 0.08, GLOW, Vector3(0, 0.96, 0.54), Vector3(80, 0, 0), 0.025, 8),  # headlight
		taper(Vector3(0.22, 0.14, 0.44), Vector2(0.8, 0.6), body, Vector3(0, 0.5, 0.72), Vector3.ZERO, 0.03),  # front fender
		box(Vector3(0.64, 0.5, 0.54), TEAL, Vector3(0, 1.0, -0.7), Vector3.ZERO, 0.045),  # cargo box
		box(Vector3(0.68, 0.1, 0.58), CREAM, Vector3(0, 1.27, -0.7), Vector3.ZERO, 0.035),
		box(Vector3(0.5, 0.26, 0.02), CREAM, Vector3(0, 1.0, -0.98), Vector3.ZERO, 0.0),
		sphere(0.09, RED, Vector3(0, 1.0, -0.985), Vector3(1, 1, 0.3), 0.0),
	]
	for s in [-1.0, 1.0]:
		parts.append(cyl(0.045, 0.045, 0.16, DARK, Vector3(0.32 * s, 1.16, 0.38), Vector3(0, 0, 90), 0.018, 6))
		parts.append(box(Vector3(0.14, 0.1, 0.03), METAL, Vector3(0.3 * s, 1.3, 0.42), Vector3.ZERO, 0.018))
		parts.append(sphere(0.09, RED, Vector3(0.322 * s, 1.0, -0.7), Vector3(0.3, 1, 1), 0.0))
	for z in [0.74, -0.56]:
		parts.append(cyl(0.24, 0.24, 0.16, TIRE, Vector3(0, 0.24, z), Vector3(0, 0, 90), 0.028, 10))
		parts.append(cyl(0.11, 0.11, 0.18, METAL, Vector3(0, 0.24, z), Vector3(0, 0, 90), 0.0, 6))
	return parts


static func _arrow() -> Array:
	return [
		prism(Vector3(1.05, 0.62, 0.34), YELLOW, Vector3(0, 0.31, 0), Vector3(180, 45, 0), 0.06),
		box(Vector3(0.42, 0.55, 0.34), YELLOW, Vector3(0, 0.88, 0), Vector3(0, 45, 0), 0.06),
	]


static func _gift() -> Array:
	var pink := Color("ff5d73")
	var parts := [
		box(Vector3(0.8, 0.62, 0.8), pink, Vector3(0, 0.31, 0), Vector3.ZERO, 0.045),
		box(Vector3(0.9, 0.18, 0.9), Color("ff8496"), Vector3(0, 0.68, 0), Vector3.ZERO, 0.04),
		box(Vector3(0.18, 0.64, 0.82), YELLOW, Vector3(0, 0.31, 0), Vector3.ZERO, 0.0),
		box(Vector3(0.82, 0.64, 0.18), YELLOW, Vector3(0, 0.31, 0), Vector3.ZERO, 0.0),
		box(Vector3(0.18, 0.19, 0.92), YELLOW, Vector3(0, 0.68, 0), Vector3.ZERO, 0.0),
		box(Vector3(0.92, 0.19, 0.18), YELLOW, Vector3(0, 0.68, 0), Vector3.ZERO, 0.0),
		box(Vector3(0.14, 0.14, 0.14), ORANGE, Vector3(0, 0.88, 0), Vector3(0, 45, 0), 0.025),
	]
	for s in [-1.0, 1.0]:
		# Bow loops widen away from the knot, turned toward the camera.
		parts.append(taper(Vector3(0.1, 0.3, 0.1), Vector2(2.6, 1.6), YELLOW, Vector3(0.14 * s, 0.94, -0.14 * s), Vector3(0, 45, -68.0 * s), 0.028))
	return parts


# ---- people (torso + separate arms/legs so they can swing)
# key: "torso:<shirt>:<hair color>:<hair style>:<skin>:<accessory>"

static func person_keys(shirt: Color, hair: Color, style: String, skin: Color, accessory := "", pants := Color("3b4a6b")) -> Dictionary:
	if style not in ["cap", "helmet"]:
		hair = _readable_hair(hair, skin)
	return {
		"torso": "torso:%s:%s:%s:%s:%s" % [shirt.to_html(false), hair.to_html(false), style, skin.to_html(false), accessory],
		"arm": "arm:%s:%s" % [shirt.to_html(false), skin.to_html(false)],
		"leg": "leg:%s" % pants.to_html(false),
	}


## Hair in the color of the skin would leave a face without a frame.
static func _readable_hair(hair: Color, skin: Color) -> Color:
	for c in [hair, Color("6b4226"), Color("2b1d16")]:
		if color_gap(c, skin) >= HAIR_CONTRAST:
			return c
	return hair


static func color_gap(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


## All body parts of a person assembled in their rest pose (used for icons).
static func person_parts(keys: Dictionary) -> Array:
	var parts := parts_for(keys["torso"])
	for sx in [-1.0, 1.0]:
		parts.append_array(transformed(parts_for(keys["arm"]), Transform3D(Basis(Vector3.FORWARD, -0.12 * sx), Vector3(0.35 * sx, 1.08, 0))))
		parts.append_array(transformed(parts_for(keys["leg"]), Transform3D(Basis.IDENTITY, Vector3(0.15 * sx, 0.36, 0))))
	return parts


static func _torso(args: PackedStringArray) -> Array:
	var shirt := Color(args[1])
	var hair := Color(args[2])
	var style := args[3]
	var skin := Color(args[4])
	var accessory := args[5] if args.size() > 5 else ""
	var parts := [
		taper(Vector3(0.62, 0.8, 0.46), Vector2(0.8, 0.8), shirt, Vector3(0, 0.74, 0), Vector3.ZERO, 0.042),
		box(Vector3(0.24, 0.1, 0.22), skin, Vector3(0, 1.16, 0), Vector3.ZERO, 0.0),
		{"t": "ball", "r": 0.3, "detail": 1, "rough": 0.0, "seed": 0, "color": skin, "xf": _xf(Vector3(0, 1.44, 0), Vector3(0, 90, 0), Vector3(1, 0.98, 1)), "o": 0.042},
		sphere(0.055, skin.darkened(0.08), Vector3(0, 1.4, 0.3), Vector3(0.9, 0.8, 0.8), 0.0),
	]
	for s in [-1.0, 1.0]:
		parts.append(box(Vector3(0.065, 0.1, 0.05), DARK, Vector3(0.115 * s, 1.45, 0.268), Vector3(0, 18.0 * s, 0), 0.0))
		parts.append(box(Vector3(0.09, 0.045, 0.04), Color("ff9086"), Vector3(0.18 * s, 1.36, 0.222), Vector3(0, 36.0 * s, 0), 0.0))
	match style:
		"cap":
			parts.append(dome(0.35, hair, Vector3(0, 1.45, -0.03), Vector3(-22, 0, 0), 0.08, 0.038))
			parts.append(taper(Vector3(0.42, 0.05, 0.2), Vector2(0.84, 0.9), hair.darkened(0.14), Vector3(0, 1.66, 0.34), Vector3(-16, 0, 0), 0.028))
			parts.append(sphere(0.045, hair.lightened(0.2), Vector3(0, 1.78, -0.16), Vector3.ONE, 0.0))
		"bun":
			parts.append(dome(0.355, hair, Vector3(0, 1.45, -0.045), Vector3(-36, 0, 0), -0.04, 0.038))
			parts.append(sphere(0.15, hair, Vector3(0, 1.84, -0.12), Vector3.ONE, 0.03))
			parts.append(cyl(0.09, 0.1, 0.05, RED, Vector3(0, 1.75, -0.1), Vector3(-20, 0, 0), 0.0, 7))
		"short":
			parts.append(dome(0.355, hair, Vector3(0, 1.45, -0.045), Vector3(-36, 0, 0), 0.0, 0.038))
			parts.append(taper(Vector3(0.3, 0.12, 0.22), Vector2(0.7, 0.7), hair, Vector3(0.05, 1.76, 0.12), Vector3(20, 0, 8), 0.0))
		"long":
			parts.append(dome(0.36, hair, Vector3(0, 1.45, -0.045), Vector3(-34, 0, 0), -0.04, 0.038))
			parts.append(taper(Vector3(0.44, 0.52, 0.2), Vector2(1.3, 1.1), hair, Vector3(0, 1.2, -0.23), Vector3(6, 0, 0), 0.036))
		"helmet":
			parts.append(dome(0.38, hair, Vector3(0, 1.45, -0.03), Vector3(-26, 0, 0), -0.1, 0.04))
			parts.append(taper(Vector3(0.5, 0.17, 0.05), Vector2(0.86, 1), Color("8fd6f5"), Vector3(0, 1.74, 0.27), Vector3(-52, 0, 0), 0.025))
			parts.append(box(Vector3(0.12, 0.04, 0.36), CREAM, Vector3(0, 1.78, -0.2), Vector3(-26, 0, 0), 0.0))
		"chef":
			parts.append(cyl(0.29, 0.28, 0.26, WHITE, Vector3(0, 1.76, -0.02), Vector3.ZERO, 0.035, 9))
			parts.append(blob(0.36, WHITE, Vector3(0, 1.95, -0.02), Vector3(1, 0.55, 1), 1, 0.06, 0.035))
	match accessory:
		"apron":
			parts.append(taper(Vector3(0.46, 0.5, 0.05), Vector2(0.86, 1), Color("fff8ea"), Vector3(0, 0.63, 0.225), Vector3(-6, 0, 0), 0.022))
			parts.append(box(Vector3(0.22, 0.13, 0.02), Color("e9dcc0"), Vector3(0, 0.6, 0.262), Vector3(-6, 0, 0), 0.0))
			parts.append(box(Vector3(0.6, 0.05, 0.47), Color("fff8ea"), Vector3(0, 0.82, 0), Vector3.ZERO, 0.0))
		"crown":
			parts.append(cyl(0.3, 0.26, 0.13, YELLOW, Vector3(0, 1.8, -0.03), Vector3(-6, 0, 0), 0.03, 10))
			parts.append(cyl(0.24, 0.24, 0.02, ORANGE, Vector3(0, 1.865, -0.035), Vector3(-6, 0, 0), 0.0, 10))
			for i in 5:
				var a := TAU * (i + 0.25) / 5.0
				parts.append(taper(Vector3(0.17, 0.17, 0.05), Vector2(0.1, 0.6), YELLOW, Vector3(cos(a) * 0.26, 1.93, sin(a) * 0.26 - 0.035), Vector3(0, 90.0 - rad_to_deg(a), 0), 0.02))
			parts.append(box(Vector3(0.08, 0.08, 0.03), RED, Vector3(0, 1.83, 0.255), Vector3(-6, 0, 45), 0.0))
		"bowtie":
			for s in [-1.0, 1.0]:
				parts.append(taper(Vector3(0.05, 0.12, 0.05), Vector2(2.4, 1), RED, Vector3(0.07 * s, 1.08, 0.2), Vector3(0, 0, -90.0 * s), 0.018))
			parts.append(box(Vector3(0.05, 0.05, 0.06), RED_DARK, Vector3(0, 1.08, 0.21), Vector3.ZERO, 0.0))
	return parts


static func _arm(shirt: Color, skin: Color) -> Array:
	# Pivot at the shoulder: the arm hangs down along -Y.
	return [
		taper(Vector3(0.15, 0.36, 0.16), Vector2(1.15, 1.15), shirt, Vector3(0, -0.14, 0), Vector3.ZERO, 0.03),
		box(Vector3(0.13, 0.14, 0.14), skin, Vector3(0, -0.38, 0), Vector3.ZERO, 0.028),
	]


static func _leg(pants: Color) -> Array:
	return [
		taper(Vector3(0.17, 0.32, 0.19), Vector2(1.15, 1.15), pants, Vector3(0, -0.12, 0), Vector3.ZERO, 0.03),
		taper(Vector3(0.19, 0.11, 0.3), Vector2(0.9, 0.8), DARK, Vector3(0, -0.3, 0.045), Vector3.ZERO, 0.022, Vector2(0, -0.02)),
	]
