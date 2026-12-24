extends RefCounted
## Vector icons (SVG built in code) rasterized on demand and cached as textures.
## All icons share one style: chunky fills, a dark outline and a soft highlight.

const INK := "#2b1d16"

static var _cache := {}
## Textures rendered from the 3D models at startup (see icon_baker.gd), keyed by model key.
static var rendered := {}


## Picture of a product or station; falls back to a vector icon until the renders exist.
static func item_tex(key: String) -> Texture2D:
	if rendered.has(key):
		return rendered[key]
	return tex("coin", 128)


## Returns the icon texture at the given pixel size.
static func tex(name: String, size: int = 96) -> Texture2D:
	var key := "%s@%d" % [name, size]
	if _cache.has(key):
		return _cache[key]
	var svg := _svg(name)
	var img := Image.new()
	var err := img.load_svg_from_string(svg, float(size) / 64.0)
	var t: Texture2D
	if err == OK and not img.is_empty():
		img.generate_mipmaps()
		t = ImageTexture.create_from_image(img)
	else:
		t = PlaceholderTexture2D.new()
		(t as PlaceholderTexture2D).size = Vector2(size, size)
	_cache[key] = t
	return t


static func _wrap(body: String) -> String:
	return '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">' + body + "</svg>"


## Path of a star polygon (used by several icons).
static func star_path(cx: float, cy: float, r_out: float, r_in: float, points: int = 5, rot_deg: float = -90.0) -> String:
	var s := ""
	for i in points * 2:
		var r := r_out if i % 2 == 0 else r_in
		var a := deg_to_rad(rot_deg + 180.0 * i / points)
		s += ("M" if i == 0 else "L") + "%.2f %.2f " % [cx + cos(a) * r, cy + sin(a) * r]
	return s + "Z"


## Gear outline: alternating tooth and gap radii.
static func _gear_path(cx: float, cy: float, r_out: float, r_in: float, teeth: int) -> String:
	var s := ""
	var steps := teeth * 4
	for i in steps:
		var a := TAU * (float(i) + 0.5) / steps
		var r := r_out if (i % 4 == 1 or i % 4 == 2) else r_in
		s += ("M" if i == 0 else "L") + "%.2f %.2f " % [cx + cos(a) * r, cy + sin(a) * r]
	return s + "Z"


static func _svg(name: String) -> String:
	var k := INK
	match name:
		"coin":
			return _wrap(
				'<circle cx="32" cy="35" r="25" fill="#c97a06" stroke="%s" stroke-width="4"/>' % k
				+ '<circle cx="32" cy="30" r="25" fill="#ffc22e" stroke="%s" stroke-width="4"/>' % k
				+ '<circle cx="32" cy="30" r="17" fill="#ffd95c" stroke="#e39a12" stroke-width="3"/>'
				+ '<path d="%s" fill="#f0a419"/>' % star_path(32, 30.5, 10, 4.3)
				+ '<path d="M16 21 A18 18 0 0 1 27 12.5" stroke="#fff4c2" stroke-width="4" stroke-linecap="round" fill="none"/>')
		"cash":
			return _wrap(
				'<g transform="rotate(-12 32 32)">'
				+ '<rect x="6" y="18" width="52" height="30" rx="6" fill="#3f9a3a" stroke="%s" stroke-width="4"/>' % k
				+ '<rect x="6" y="14" width="52" height="30" rx="6" fill="#6fd35b" stroke="%s" stroke-width="4"/>' % k
				+ '<circle cx="32" cy="29" r="8" fill="#c7f5b5" stroke="#3f9a3a" stroke-width="3"/>'
				+ '<circle cx="15" cy="29" r="3" fill="#3f9a3a"/><circle cx="49" cy="29" r="3" fill="#3f9a3a"/>'
				+ "</g>")
		"star":
			return _wrap(
				'<path d="%s" fill="#e39a12" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % [star_path(32, 35, 28, 13), k]
				+ '<path d="%s" fill="#ffd23f" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % [star_path(32, 32, 28, 13), k]
				+ '<path d="M24 24 L29 19" stroke="#fff6c8" stroke-width="4" stroke-linecap="round"/>')
		"gear":
			return _wrap(
				'<path d="%s" fill="#8a9aa8" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % [_gear_path(32, 34, 27, 20, 8), k]
				+ '<path d="%s" fill="#c9d4dc" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % [_gear_path(32, 31, 27, 20, 8), k]
				+ '<circle cx="32" cy="31" r="8" fill="#5d6b77" stroke="%s" stroke-width="4"/>' % k)
		"arrow_up":
			return _wrap(
				'<path d="M32 9 L55 33 H42 V56 H22 V33 H9 Z" fill="#2f9a2a" stroke="%s" stroke-width="4" stroke-linejoin="round" transform="translate(0 3)"/>' % k
				+ '<path d="M32 7 L55 31 H42 V54 H22 V31 H9 Z" fill="#7be05f" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M31 15 L19 27" stroke="#d6ffc4" stroke-width="4" stroke-linecap="round"/>')
		"bolt":
			return _wrap(
				'<path d="M37 4 L12 36 H29 L24 60 L52 25 H35 Z" fill="#ffd23f" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M33 12 L20 30" stroke="#fff6c8" stroke-width="4" stroke-linecap="round"/>')
		"boot":
			return _wrap(
				'<path d="M14 8 H34 V32 L52 38 Q58 41 57 49 V54 H8 V44 Z" fill="#4aa3f0" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M8 46 H57" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M8 47 H57 V54 H8 Z" fill="#ffffff" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M34 30 L40 26 M37 33 L43 29" stroke="#ffffff" stroke-width="3" stroke-linecap="round"/>'
				+ '<path d="M14 14 H30" stroke="#a8d6ff" stroke-width="4" stroke-linecap="round"/>')
		"boxes":
			return _wrap(
				'<rect x="8" y="32" width="24" height="22" rx="3" fill="#e9a35a" stroke="%s" stroke-width="4"/>' % k
				+ '<rect x="32" y="32" width="24" height="22" rx="3" fill="#d98c3f" stroke="%s" stroke-width="4"/>' % k
				+ '<rect x="20" y="10" width="24" height="22" rx="3" fill="#f4b870" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M16 32 V40 M44 32 V40 M28 10 V18" stroke="%s" stroke-width="3"/>' % k)
		"sprout":
			return _wrap(
				'<path d="M10 52 Q32 42 54 52 L52 58 H12 Z" fill="#8f5a2e" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M32 48 V28" stroke="%s" stroke-width="5" stroke-linecap="round"/>' % k
				+ '<path d="M32 30 Q14 32 10 14 Q28 12 32 30 Z" fill="#7be05f" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M32 26 Q46 28 54 10 Q36 6 32 26 Z" fill="#4fc23a" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k)
		"coins":
			var s := ""
			for i in 3:
				var y := 46 - i * 11
				s += '<ellipse cx="26" cy="%d" rx="18" ry="8" fill="#c97a06" stroke="%s" stroke-width="4"/>' % [y + 4, k]
				s += '<ellipse cx="26" cy="%d" rx="18" ry="8" fill="#ffc22e" stroke="%s" stroke-width="4"/>' % [y, k]
			s += '<circle cx="45" cy="40" r="14" fill="#ffc22e" stroke="%s" stroke-width="4"/>' % k
			s += '<path d="%s" fill="#e39a12"/>' % star_path(45, 40.5, 7.5, 3.2)
			return _wrap(s)
		"person":
			return _wrap(
				'<path d="M10 58 Q10 36 32 36 Q54 36 54 58 Z" fill="#b38cff" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<circle cx="32" cy="22" r="13" fill="#ffd7b5" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M19 21 Q20 8 32 8 Q45 8 45 21 Q38 14 26 16 Z" fill="#6b4226" stroke="%s" stroke-width="3" stroke-linejoin="round"/>' % k)
		"megaphone":
			return _wrap(
				'<path d="M8 26 H20 L46 12 V52 L20 38 H8 Z" fill="#ff6b6b" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M14 38 L18 52 H26 L24 38" fill="#ffd7b5" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M52 24 Q57 32 52 40" stroke="%s" stroke-width="4" fill="none" stroke-linecap="round"/>' % k
				+ '<path d="M12 30 H18" stroke="#ffd0d0" stroke-width="4" stroke-linecap="round"/>')
		"sound":
			return _wrap(
				'<path d="M8 24 H18 L32 12 V52 L18 40 H8 Z" fill="#ffffff" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M40 24 Q45 32 40 40 M47 17 Q56 32 47 47" stroke="%s" stroke-width="4" fill="none" stroke-linecap="round"/>' % k)
		"music":
			return _wrap(
				'<path d="M24 46 V14 L52 8 V40" stroke="%s" stroke-width="5" fill="none" stroke-linejoin="round"/>' % k
				+ '<ellipse cx="18" cy="47" rx="9" ry="7" fill="#ffffff" stroke="%s" stroke-width="4"/>' % k
				+ '<ellipse cx="46" cy="41" rx="9" ry="7" fill="#ffffff" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M24 20 L52 14" stroke="%s" stroke-width="5"/>' % k)
		"vibration":
			return _wrap(
				'<rect x="20" y="8" width="24" height="48" rx="5" fill="#ffffff" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M27 48 H37" stroke="%s" stroke-width="4" stroke-linecap="round"/>' % k
				+ '<path d="M12 22 L8 27 L12 32 L8 37 L12 42 M52 22 L56 27 L52 32 L56 37 L52 42" stroke="%s" stroke-width="4" fill="none" stroke-linecap="round" stroke-linejoin="round"/>' % k)
		"globe":
			return _wrap(
				'<circle cx="32" cy="32" r="24" fill="#4aa3f0" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M18 20 Q26 24 24 32 Q20 38 26 46 L22 52 Q12 44 10 32 Q12 24 18 20 Z M36 12 Q42 20 50 18 Q56 26 54 34 Q46 30 42 38 Q36 34 38 26 Q32 20 36 12 Z" fill="#7be05f" stroke="%s" stroke-width="3" stroke-linejoin="round"/>' % k)
		"close":
			return _wrap(
				'<path d="M16 16 L48 48 M48 16 L16 48" stroke="%s" stroke-width="14" stroke-linecap="round"/>' % k
				+ '<path d="M16 16 L48 48 M48 16 L16 48" stroke="#ffffff" stroke-width="7" stroke-linecap="round"/>')
		"check":
			return _wrap(
				'<path d="M12 33 L26 47 L53 17" stroke="%s" stroke-width="15" fill="none" stroke-linecap="round" stroke-linejoin="round"/>' % k
				+ '<path d="M12 33 L26 47 L53 17" stroke="#ffffff" stroke-width="7" fill="none" stroke-linecap="round" stroke-linejoin="round"/>')
		"check_green":
			return _wrap(
				'<path d="M12 33 L26 47 L53 17" stroke="%s" stroke-width="15" fill="none" stroke-linecap="round" stroke-linejoin="round"/>' % k
				+ '<path d="M12 33 L26 47 L53 17" stroke="#5fd453" stroke-width="7" fill="none" stroke-linecap="round" stroke-linejoin="round"/>')
		"store":
			return _wrap(
				'<rect x="10" y="26" width="44" height="30" rx="3" fill="#fff3dc" stroke="%s" stroke-width="4"/>' % k
				+ '<rect x="16" y="36" width="12" height="20" fill="#8f5a2e" stroke="%s" stroke-width="3"/>' % k
				+ '<rect x="34" y="36" width="14" height="11" rx="2" fill="#bfe9ff" stroke="%s" stroke-width="3"/>' % k
				+ '<path d="M9 10 H55 L59 25 A6.5 6.5 0 0 1 46 25 A6.5 6.5 0 0 1 32.5 25 A6.5 6.5 0 0 1 19 25 A6.5 6.5 0 0 1 5 25 Z" fill="#e8604c" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M22 12 L20 25 M32 12 V25 M42 12 L44 25" stroke="#fff8ec" stroke-width="4"/>')
		"lock":
			return _wrap(
				'<path d="M20 28 V20 Q20 8 32 8 Q44 8 44 20 V28" stroke="%s" stroke-width="12" fill="none"/>' % k
				+ '<path d="M20 28 V20 Q20 8 32 8 Q44 8 44 20 V28" stroke="#c9d4dc" stroke-width="5" fill="none"/>'
				+ '<rect x="12" y="26" width="40" height="30" rx="6" fill="#ffc22e" stroke="%s" stroke-width="4"/>' % k
				+ '<circle cx="32" cy="38" r="4" fill="%s"/><path d="M32 40 V47" stroke="%s" stroke-width="4" stroke-linecap="round"/>' % [k, k])
		"clock":
			return _wrap(
				'<circle cx="32" cy="32" r="24" fill="#ffffff" stroke="%s" stroke-width="5"/>' % k
				+ '<path d="M32 18 V32 L42 38" stroke="%s" stroke-width="5" fill="none" stroke-linecap="round" stroke-linejoin="round"/>' % k)
		"gift":
			return _wrap(
				'<rect x="10" y="28" width="44" height="28" rx="3" fill="#ff5d73" stroke="%s" stroke-width="4"/>' % k
				+ '<rect x="7" y="20" width="50" height="12" rx="3" fill="#ff8fa0" stroke="%s" stroke-width="4"/>' % k
				+ '<rect x="27" y="20" width="10" height="36" fill="#ffd23f" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M32 20 Q20 4 14 12 Q12 20 32 20 Q44 20 50 12 Q44 4 32 20 Z" fill="#ffd23f" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k)
		"crown":
			return _wrap(
				'<path d="M8 22 L20 34 L32 14 L44 34 L56 22 L52 50 H12 Z" fill="#ffd23f" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M12 44 H52" stroke="#e39a12" stroke-width="4"/>'
				+ '<circle cx="32" cy="38" r="4" fill="#ff5d73" stroke="%s" stroke-width="2"/>' % k)
		"hand":
			return _wrap(
				'<path d="M24 34 V12 Q24 6 29 6 Q34 6 34 12 V28 L46 30 Q54 32 53 40 L50 54 Q49 58 44 58 H30 Q26 58 24 54 L14 40 Q12 34 18 33 Z" fill="#ffffff" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k)
		"cart":
			return _wrap(
				'<path d="M4 10 H14 L20 40 H50 L56 18 H17" fill="none" stroke="%s" stroke-width="5" stroke-linejoin="round" stroke-linecap="round"/>' % k
				+ '<path d="M18 18 H55 L50 38 H22 Z" fill="#4aa3f0"/>'
				+ '<circle cx="24" cy="50" r="5" fill="%s"/><circle cx="46" cy="50" r="5" fill="%s"/>' % [k, k])
		"play":
			return _wrap('<path d="M20 10 L54 32 L20 54 Z" fill="#ffffff" stroke="%s" stroke-width="5" stroke-linejoin="round"/>' % k)
		"arrow_down":
			return _wrap(
				'<path d="M32 60 L6 30 H20 V6 H44 V30 H58 Z" fill="#ffd23f" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k)
		"pointer":
			# Off-screen indicator: a chunky arrow pointing right.
			return _wrap(
				'<path d="M58 32 L22 6 V20 H6 V44 H22 V58 Z" fill="#ffd23f" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M24 14 L46 30" stroke="#fff6c8" stroke-width="4" stroke-linecap="round"/>')
		"chart":
			return _wrap(
				'<rect x="8" y="34" width="12" height="22" rx="2" fill="#4aa3f0" stroke="%s" stroke-width="4"/>' % k
				+ '<rect x="26" y="22" width="12" height="34" rx="2" fill="#7be05f" stroke="%s" stroke-width="4"/>' % k
				+ '<rect x="44" y="10" width="12" height="46" rx="2" fill="#ffd23f" stroke="%s" stroke-width="4"/>' % k)
		"van":
			return _wrap(
				'<path d="M5 18 H38 V46 H5 Z" fill="#fff3dc" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M38 26 H50 L59 36 V46 H38 Z" fill="#39c6ad" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M43 31 H49 L53 36 H43 Z" fill="#bfe9ff"/>'
				+ '<path d="M12 27 H30 M12 34 H24" stroke="#e8604c" stroke-width="4" stroke-linecap="round"/>'
				+ '<circle cx="17" cy="48" r="7" fill="#ffffff" stroke="%s" stroke-width="5"/><circle cx="48" cy="48" r="7" fill="#ffffff" stroke="%s" stroke-width="5"/>' % [k, k])
		"key":
			return _wrap(
				'<path d="M30 30 L52 52 M44 44 L51 37 M50 50 L56 44" stroke="%s" stroke-width="13" stroke-linecap="round" stroke-linejoin="round" fill="none"/>' % k
				+ '<path d="M30 30 L52 52 M44 44 L51 37 M50 50 L56 44" stroke="#ffc22e" stroke-width="6" stroke-linecap="round" stroke-linejoin="round" fill="none"/>'
				+ '<circle cx="22" cy="22" r="14" fill="#ffc22e" stroke="%s" stroke-width="4"/><circle cx="19" cy="19" r="5" fill="#fff8ec" stroke="%s" stroke-width="3"/>' % [k, k])
		"plug":
			return _wrap(
				'<circle cx="32" cy="27" r="19" fill="#ffe27a" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M26 28 L32 34 L38 28 M32 34 V44" stroke="#e39a12" stroke-width="4" fill="none" stroke-linecap="round" stroke-linejoin="round"/>'
				+ '<path d="M23 44 H41 V52 Q41 58 32 58 Q23 58 23 52 Z" fill="#c9d4dc" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M24 51 H40" stroke="%s" stroke-width="3"/>' % k)
		"drop":
			return _wrap(
				'<path d="M32 6 Q52 30 52 40 A20 19 0 0 1 12 40 Q12 30 32 6 Z" fill="#4cb0f7" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M21 40 Q22 49 30 51" stroke="#d5efff" stroke-width="5" fill="none" stroke-linecap="round"/>')
		"fuel":
			return _wrap(
				'<path d="M42 26 H50 V44 Q50 49 54 49 Q58 49 58 44 V24 L50 16" stroke="%s" stroke-width="5" fill="none" stroke-linecap="round" stroke-linejoin="round"/>' % k
				+ '<rect x="10" y="8" width="32" height="50" rx="4" fill="#ff6b6b" stroke="%s" stroke-width="4"/>' % k
				+ '<rect x="17" y="15" width="18" height="14" rx="2" fill="#fff8ec" stroke="%s" stroke-width="3"/>' % k
				+ '<path d="M7 58 H45" stroke="%s" stroke-width="6" stroke-linecap="round"/>' % k)
		"calendar":
			return _wrap(
				'<rect x="8" y="12" width="48" height="46" rx="6" fill="#fff8ec" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M10 14 H54 V26 H10 Z" fill="#e8604c"/><path d="M8 27 H56" stroke="%s" stroke-width="4"/>' % k
				+ '<rect x="8" y="12" width="48" height="46" rx="6" fill="none" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M20 6 V17 M44 6 V17" stroke="%s" stroke-width="6" stroke-linecap="round"/>' % k
				+ '<path d="M18 36 H22 M30 36 H34 M42 36 H46 M18 47 H22 M30 47 H34" stroke="#9a7a62" stroke-width="6" stroke-linecap="round"/>')
		"news":
			return _wrap(
				'<path d="M48 20 H58 V50 Q58 56 52 56 H46 Z" fill="#e7dcc6" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M6 8 H48 V50 Q48 56 53 56 H12 Q6 56 6 50 Z" fill="#fff8ec" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M13 17 H41" stroke="%s" stroke-width="6"/><rect x="13" y="26" width="13" height="12" fill="#4cb0f7"/>' % k
				+ '<path d="M31 28 H41 M31 36 H41 M13 45 H41" stroke="#9a7a62" stroke-width="4"/>')
		"city":
			return _wrap(
				'<rect x="6" y="26" width="20" height="32" fill="#4cb0f7" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<rect x="38" y="20" width="20" height="38" fill="#ffb347" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M20 22 L32 8 L44 22 V58 H20 Z" fill="#ff7d95" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M29 28 H35 M29 38 H35 M12 36 H15 M12 46 H15 M49 32 H52 M49 42 H52" stroke="#fff8ec" stroke-width="5" stroke-linecap="round"/>'
				+ '<path d="M28 58 V48 H36 V58" fill="#8f5a2e" stroke="%s" stroke-width="3"/>' % k)
		"wallet":
			return _wrap(
				'<path d="M8 20 L44 9 V22" fill="#c68642" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<rect x="6" y="19" width="50" height="38" rx="6" fill="#a8652f" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M56 31 H42 Q36 31 36 38 Q36 45 42 45 H56 Z" fill="#c68642" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<circle cx="45" cy="38" r="3.5" fill="#ffe27a"/>')
		"zzz":
			return _wrap(
				'<path d="M8 34 H28 L8 56 H28 M32 18 H48 L32 36 H48 M48 6 H58 L48 17 H58" stroke="%s" stroke-width="11" fill="none" stroke-linecap="round" stroke-linejoin="round"/>' % k
				+ '<path d="M8 34 H28 L8 56 H28 M32 18 H48 L32 36 H48 M48 6 H58 L48 17 H58" stroke="#8fd0ff" stroke-width="5" fill="none" stroke-linecap="round" stroke-linejoin="round"/>')
		"trend_down", "trend_up":
			var line := "M8 16 L24 32 L34 24 L54 46 M54 30 V47 H37" if name == "trend_down" else "M8 48 L24 32 L34 40 L54 18 M54 34 V17 H37"
			return _wrap(
				'<path d="%s" stroke="%s" stroke-width="14" fill="none" stroke-linecap="round" stroke-linejoin="round"/>' % [line, k]
				+ '<path d="%s" stroke="%s" stroke-width="7" fill="none" stroke-linecap="round" stroke-linejoin="round"/>' % [line, "#ff8a80" if name == "trend_down" else "#8af07a"])
		"book":
			return _wrap(
				'<path d="M12 6 H50 Q54 6 54 10 V54 Q54 58 50 58 H12 Z" fill="#3aa58f" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M12 6 H20 V58 H12 Q8 58 8 54 V10 Q8 6 12 6 Z" fill="#23786a" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<rect x="27" y="16" width="20" height="24" rx="2" fill="#fff8ec" stroke="%s" stroke-width="3"/>' % k
				+ '<path d="M31 23 H43 M31 29 H43 M31 35 H38" stroke="#9a7a62" stroke-width="3"/>')
		"refresh":
			return _wrap(
				'<path d="M50 30 A18 18 0 1 1 42 16" stroke="%s" stroke-width="12" fill="none" stroke-linecap="round"/>' % k
				+ '<path d="M50 30 A18 18 0 1 1 42 16" stroke="#ff6b6b" stroke-width="5" fill="none" stroke-linecap="round"/>'
				+ '<path d="M36 6 L52 12 L44 26 Z" fill="#ff6b6b" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k)
		# Emoji faces for customer reactions.
		"happy":
			return _wrap(
				'<circle cx="32" cy="32" r="27" fill="#ffd23f" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M20 26 Q24 20 28 26 M36 26 Q40 20 44 26" stroke="%s" stroke-width="4" fill="none" stroke-linecap="round"/>' % k
				+ '<path d="M18 36 Q32 54 46 36 Z" fill="#b9332c" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<circle cx="15" cy="36" r="4" fill="#ff9a8a"/><circle cx="49" cy="36" r="4" fill="#ff9a8a"/>')
		"love":
			var heart := "M0 -3 C-3 -9 -12 -7 -12 0 C-12 6 -4 10 0 14 C4 10 12 6 12 0 C12 -7 3 -9 0 -3 Z"
			return _wrap(
				'<circle cx="32" cy="32" r="27" fill="#ffd23f" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="%s" transform="translate(22 25) scale(0.7)" fill="#ff4d6d"/>' % heart
				+ '<path d="%s" transform="translate(42 25) scale(0.7)" fill="#ff4d6d"/>' % heart
				+ '<path d="M20 38 Q32 52 44 38" stroke="%s" stroke-width="4" fill="none" stroke-linecap="round"/>' % k)
		"angry":
			return _wrap(
				'<circle cx="32" cy="32" r="27" fill="#ff7a59" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M18 22 L28 27 M46 22 L36 27" stroke="%s" stroke-width="4" stroke-linecap="round"/>' % k
				+ '<circle cx="24" cy="31" r="3.5" fill="%s"/><circle cx="40" cy="31" r="3.5" fill="%s"/>' % [k, k]
				+ '<path d="M21 47 Q32 37 43 47" stroke="%s" stroke-width="4" fill="none" stroke-linecap="round"/>' % k)
		"wait":
			return _wrap(
				'<circle cx="32" cy="32" r="27" fill="#ffd23f" stroke="%s" stroke-width="4"/>' % k
				+ '<path d="M20 28 H28 M36 28 H44" stroke="%s" stroke-width="4" stroke-linecap="round"/>' % k
				+ '<path d="M23 44 H41" stroke="%s" stroke-width="4" stroke-linecap="round"/>' % k)
		"bubble":
			return _wrap(
				'<path d="M10 6 H54 Q60 6 60 12 V40 Q60 46 54 46 H38 L32 56 L26 46 H10 Q4 46 4 40 V12 Q4 6 10 6 Z" fill="#ffffff" stroke="%s" stroke-width="3.5" stroke-linejoin="round"/>' % k)
		"heart":
			return _wrap(
				'<path d="M32 20 C26 8 6 10 8 26 C10 40 26 48 32 56 C38 48 54 40 56 26 C58 10 38 8 32 20 Z" fill="#ff4d6d" stroke="%s" stroke-width="4" stroke-linejoin="round"/>' % k
				+ '<path d="M16 22 Q18 16 24 16" stroke="#ffc2cd" stroke-width="4" fill="none" stroke-linecap="round"/>')
	push_warning("Unknown icon: " + name)
	return _wrap('<circle cx="32" cy="32" r="26" fill="#ff00ff"/>')
