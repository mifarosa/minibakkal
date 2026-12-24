extends RefCounted
## Low-poly geometry: turns a list of primitive parts into one flat-shaded mesh.
##
## Every triangle gets its own normal, so shapes read as cut facets instead of smooth surfaces.
## Boxes have chamfered edges, foliage and rocks are irregular blobs. The bake also adds a soft
## darkening toward the ground and a per-vertex outline offset (CUSTOM0), so a finished model is one
## draw call plus its outline pass no matter how many parts it has.

const CHAMFER := 0.17  # share of the thinnest side that is cut off a box edge
const CHAMFER_MAX := 0.07
const CHAMFER_MIN := 0.012  # smaller edges stay sharp: nobody would see the cut
const GROUND_SHADE := 0.13  # darkening at the foot of a model
const SKY_SHADE := 0.05  # faces that look up are lighter, faces that look down darker

static var _shapes := {}  # part shape -> {"v": corner per triangle vertex, "o": outline direction}


# ---------------------------------------------------------------- baking

static func bake(parts: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var custom := PackedFloat32Array()
	var top := 0.01
	for p in parts:
		var shape := _shape(p)
		var sv: PackedVector3Array = shape["v"]
		var so: PackedVector3Array = shape["o"]
		var xf: Transform3D = p["xf"]
		var ob := xf.basis.orthonormalized()
		var width: float = p["o"]
		var col := (p["color"] as Color).srgb_to_linear()
		var alt: Color = (p["alt"] as Color).srgb_to_linear() if p.has("alt") else col
		var shade: float = p.get("facets", 0.0)
		var stripes: PackedByteArray = shape.get("s", PackedByteArray())
		var pv := xf * sv
		for i in range(0, pv.size(), 3):
			var a := pv[i]
			var b := pv[i + 1]
			var c := pv[i + 2]
			var n := (c - a).cross(b - a).normalized()
			var tone := 1.0 + SKY_SHADE * n.y
			if shade > 0.0:
				tone += shade * (fposmod(sin(a.x * 12.9 + b.y * 78.2 + c.z * 37.7) * 43758.5, 2.0) - 1.0)
			var fc := alt if not stripes.is_empty() and stripes[i / 3] == 1 else col
			fc = Color(fc.r * tone, fc.g * tone, fc.b * tone)
			for k in 3:
				verts.append(pv[i + k])
				normals.append(n)
				colors.append(fc)
				var off := ob * so[i + k] * width
				custom.append(off.x)
				custom.append(off.y)
				custom.append(off.z)
				custom.append(0.0)
			top = maxf(top, maxf(a.y, maxf(b.y, c.y)))
	# Soft contact shading: the lowest part of a model is a little darker.
	var reach := clampf(top * 0.6, 0.12, 0.9)
	for i in verts.size():
		var k := clampf(verts[i].y / reach, 0.0, 1.0)
		if k < 1.0:
			var f := 1.0 - GROUND_SHADE * (1.0 - k) * (1.0 - k)
			var c := colors[i]
			colors[i] = Color(c.r * f, c.g * f, c.b * f)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_CUSTOM0] = custom
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh


# ---------------------------------------------------------------- shapes

## Triangle corners of a part in its own space, cached because models reuse the same few shapes.
static func _shape(p: Dictionary) -> Dictionary:
	var key := ""
	match p["t"]:
		"box": key = "b%s%s%s%.3f" % [p["size"], p["taper"], p["shift"], p["o"]]
		"ball": key = "s%.3f:%d:%.2f:%d:%.2f" % [p["r"], p["detail"], p["rough"], p["seed"], p.get("point", 0.0)]
		"capsule": key = "c%.3f:%.3f:%d" % [p["r"], p["h"], p["seg"]]
		"cyl": key = "y%.3f:%.3f:%.3f:%d" % [p["top"], p["bottom"], p["h"], p["seg"]]
		"dome": key = "d%.3f:%.2f:%d" % [p["r"], p["cut"], p["seg"]]
		"prism": key = "p%s%.2f" % [p["size"], p["peak"]]
		"blade": key = "l%.3f:%.3f:%.3f:%.3f" % [p["l"], p["w"], p["rise"], p["drop"]]
	if _shapes.has(key):
		return _shapes[key]
	var out: Dictionary
	match p["t"]:
		"box": out = _box(p)
		"ball": out = _ball(p)
		"capsule": out = _capsule(p)
		"cyl": out = _cyl(p)
		"dome": out = _dome(p)
		"prism": out = _prism(p)
		"blade": out = _blade(p)
	_shapes[key] = out
	return out


## Adds a triangle whose front looks away from `inside`.
static func _tri(v: PackedVector3Array, o: PackedVector3Array, inside: Vector3, a: Array, b: Array, c: Array) -> void:
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	var pc: Vector3 = c[0]
	var n := (pc - pa).cross(pb - pa)
	if n.length_squared() < 1e-14:
		return
	var flip := n.dot((pa + pb + pc) / 3.0 - inside) < 0.0
	for e in ([a, c, b] if flip else [a, b, c]):
		v.append(e[0])
		o.append(e[1])


static func _quad(v: PackedVector3Array, o: PackedVector3Array, inside: Vector3, a: Array, b: Array, c: Array, d: Array) -> void:
	_tri(v, o, inside, a, b, c)
	_tri(v, o, inside, a, c, d)


## Box with cut edges. `taper` scales the top face, `shift` moves it, which gives cabins, buckets,
## muzzles and roofs from the same shape.
static func _box(p: Dictionary) -> Dictionary:
	var v := PackedVector3Array()
	var o := PackedVector3Array()
	var h: Vector3 = p["size"] * 0.5
	var taper: Vector2 = p["taper"]
	var shift: Vector2 = p["shift"]
	var cut := minf(minf(h.x, minf(h.y, h.z)) * 2.0 * CHAMFER, CHAMFER_MAX)
	if cut < CHAMFER_MIN or float(p["o"]) <= 0.0:
		cut = 0.0
	# Each corner has three points, one on every face that meets there.
	var pt := func(sx: float, sy: float, sz: float, axis: int) -> Array:
		var q := Vector3(h.x - (0.0 if axis == 0 else cut), h.y - (0.0 if axis == 1 else cut), h.z - (0.0 if axis == 2 else cut))
		q *= Vector3(sx, sy, sz)
		var k := (q.y / h.y + 1.0) * 0.5
		q.x = q.x * lerpf(1.0, taper.x, k) + shift.x * k
		q.z = q.z * lerpf(1.0, taper.y, k) + shift.y * k
		return [q, Vector3(sx, sy, sz)]
	var mid := Vector3(shift.x * 0.5, 0, shift.y * 0.5)
	for s in [-1.0, 1.0]:
		_quad(v, o, mid, pt.call(s, -1.0, -1.0, 0), pt.call(s, 1.0, -1.0, 0), pt.call(s, 1.0, 1.0, 0), pt.call(s, -1.0, 1.0, 0))
		_quad(v, o, mid, pt.call(-1.0, s, -1.0, 1), pt.call(1.0, s, -1.0, 1), pt.call(1.0, s, 1.0, 1), pt.call(-1.0, s, 1.0, 1))
		_quad(v, o, mid, pt.call(-1.0, -1.0, s, 2), pt.call(1.0, -1.0, s, 2), pt.call(1.0, 1.0, s, 2), pt.call(-1.0, 1.0, s, 2))
	if cut > 0.0:
		for s in [-1.0, 1.0]:
			for t in [-1.0, 1.0]:
				_quad(v, o, mid, pt.call(s, t, -1.0, 0), pt.call(s, t, 1.0, 0), pt.call(s, t, 1.0, 1), pt.call(s, t, -1.0, 1))
				_quad(v, o, mid, pt.call(s, -1.0, t, 0), pt.call(s, 1.0, t, 0), pt.call(s, 1.0, t, 2), pt.call(s, -1.0, t, 2))
				_quad(v, o, mid, pt.call(-1.0, s, t, 1), pt.call(1.0, s, t, 1), pt.call(1.0, s, t, 2), pt.call(-1.0, s, t, 2))
				for u in [-1.0, 1.0]:
					_tri(v, o, mid, pt.call(s, t, u, 0), pt.call(s, t, u, 1), pt.call(s, t, u, 2))
	return {"v": v, "o": o}


## Faceted ball (subdivided icosahedron). `rough` pushes the corners in and out for organic shapes.
static func _ball(p: Dictionary) -> Dictionary:
	var g := (1.0 + sqrt(5.0)) / 2.0
	var c := [
		Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0),
		Vector3(0, -1, g), Vector3(0, 1, g), Vector3(0, -1, -g), Vector3(0, 1, -g),
		Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]
	var faces := []
	for f in [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
			[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]:
		faces.append([(c[f[0]] as Vector3).normalized(), (c[f[1]] as Vector3).normalized(), (c[f[2]] as Vector3).normalized()])
	for i in int(p["detail"]):
		var next := []
		for f in faces:
			var ab: Vector3 = ((f[0] + f[1]) as Vector3).normalized()
			var bc: Vector3 = ((f[1] + f[2]) as Vector3).normalized()
			var ca: Vector3 = ((f[2] + f[0]) as Vector3).normalized()
			next.append_array([[f[0], ab, ca], [f[1], bc, ab], [f[2], ca, bc], [ab, bc, ca]])
		faces = next
	var v := PackedVector3Array()
	var o := PackedVector3Array()
	var r: float = p["r"]
	var rough: float = p["rough"]
	var sd := float(p["seed"])
	var point: float = p.get("point", 0.0)  # narrows the top and widens the bottom (eggs)
	var pt := func(d: Vector3) -> Array:
		var k := 1.0
		if rough > 0.0:
			# Rounded first so that corners shared by several faces always move together.
			var q := (d * 100.0).round()
			k += rough * (fposmod(sin(q.x * 0.129 + q.y * 0.782 + q.z * 0.377 + sd * 1.7) * 437.5, 2.0) - 1.0)
		var side := 1.0 - point * d.y
		return [d * Vector3(side, 1, side) * r * k, d]
	for f in faces:
		_tri(v, o, Vector3.ZERO, pt.call(f[0]), pt.call(f[1]), pt.call(f[2]))
	return {"v": v, "o": o}


## Shape turned around the Y axis. rings: [radius, height, outline direction as (sideways, up)].
## `alternate` marks every second segment for the part's second color.
static func _lathe(rings: Array, seg: int, inside := Vector3.ZERO, alternate := false) -> Dictionary:
	var v := PackedVector3Array()
	var o := PackedVector3Array()
	var s := PackedByteArray()
	var pt := func(i: int, k: int) -> Array:
		var a := TAU * (k + 0.5) / seg
		var ring: Array = rings[i]
		var out: Vector2 = ring[2]
		return [Vector3(cos(a) * ring[0], ring[1], sin(a) * ring[0]), Vector3(cos(a) * out.x, out.y, sin(a) * out.x)]
	for k in seg:
		var before := v.size()
		for i in rings.size() - 1:
			_quad(v, o, inside, pt.call(i, k), pt.call(i + 1, k), pt.call(i + 1, k + 1), pt.call(i, k + 1))
		if alternate:
			for j in (v.size() - before) / 3:
				s.append(k % 2)
	return {"v": v, "o": o, "s": s}


static func _cyl(p: Dictionary) -> Dictionary:
	var h: float = p["h"] * 0.5
	var up := Vector2(1, 1)
	var down := Vector2(1, -1)
	return _lathe([[0.0, -h, Vector2(0, -1)], [p["bottom"], -h, down], [p["top"], h, up], [0.0, h, Vector2(0, 1)]], p["seg"], Vector3.ZERO, true)


static func _capsule(p: Dictionary) -> Dictionary:
	var r: float = p["r"]
	var half := maxf(float(p["h"]) * 0.5 - r, 0.0)
	var rings := []
	for a in [-90.0, -45.0, 0.0]:
		var d := Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a)))
		rings.append([r * d.x, -half + r * d.y, d])
	for a in [0.0, 45.0, 90.0]:
		var d := Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a)))
		rings.append([r * d.x, half + r * d.y, d])
	return _lathe(rings, p["seg"])


## Upper part of a ball with a closed bottom, for hair, caps and lids. cut: -1 whole ball .. 1 nothing.
static func _dome(p: Dictionary) -> Dictionary:
	var r: float = p["r"]
	var low := asin(clampf(p["cut"], -0.95, 0.95))
	var rings := [[0.0, r * sin(low), Vector2(0, -1)]]
	for i in 4:
		var a := lerpf(low, PI / 2.0, i / 3.0)
		rings.append([r * cos(a), r * sin(a), Vector2(cos(a), sin(a))])
	return _lathe(rings, p["seg"], Vector3(0, r * lerpf(sin(low), 1.0, 0.4), 0))


## Roof shape: a triangle in XY pulled along Z. peak: 0 left .. 1 right.
static func _prism(p: Dictionary) -> Dictionary:
	var v := PackedVector3Array()
	var o := PackedVector3Array()
	var h: Vector3 = p["size"] * 0.5
	var px: float = (float(p["peak"]) - 0.5) * 2.0 * h.x
	var pt := func(i: int, z: float) -> Array:
		match i:
			0: return [Vector3(-h.x, -h.y, z * h.z), Vector3(-1, -1, z)]
			1: return [Vector3(h.x, -h.y, z * h.z), Vector3(1, -1, z)]
		return [Vector3(px, h.y, z * h.z), Vector3(0, 1.3, z)]
	var inside := Vector3(px / 3.0, -h.y / 3.0, 0)
	for z in [-1.0, 1.0]:
		_tri(v, o, inside, pt.call(0, z), pt.call(1, z), pt.call(2, z))
	for i in 3:
		var j := (i + 1) % 3
		_quad(v, o, inside, pt.call(i, -1.0), pt.call(j, -1.0), pt.call(j, 1.0), pt.call(i, 1.0))
	return {"v": v, "o": o}


## Folded leaf that starts at the origin and grows along +X: it climbs by `rise`, then hangs by `drop`.
static func _blade(p: Dictionary) -> Dictionary:
	var v := PackedVector3Array()
	var o := PackedVector3Array()
	var l: float = p["l"]
	var w: float = p["w"] * 0.5
	var rise: float = p["rise"]
	var fold := w * 0.45
	var spine := [Vector3.ZERO, Vector3(l * 0.5, rise, 0), Vector3(l, rise - float(p["drop"]), 0)]
	var wide := [w * 0.35, w, 0.0]
	for side in [1.0, -1.0]:
		var pt := func(i: int, z: float) -> Array:
			var q: Vector3 = spine[i] + Vector3(0, -fold * absf(z) * float(wide[i]) / w, z * float(wide[i]))
			return [q, Vector3(0.6 if i == 2 else 0.0, side * 0.6, z)]
		for z in [-1.0, 1.0]:
			for i in 2:
				var inside: Vector3 = ((spine[i] + spine[i + 1]) as Vector3) * 0.5 - Vector3(0, side * 10.0, 0)
				_quad(v, o, inside, pt.call(i, 0.0), pt.call(i + 1, 0.0), pt.call(i + 1, z), pt.call(i, z))
	return {"v": v, "o": o}
