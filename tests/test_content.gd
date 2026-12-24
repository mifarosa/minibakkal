extends "res://tests/test_case.gd"
## Static checks on the game data: the unlock chain, recipes, translations and quests.

const Content := preload("res://scripts/data/content.gd")
const I18nScript := preload("res://scripts/autoload/i18n.gd")
const Producer := preload("res://scripts/stations/producer.gd")
const Shelf := preload("res://scripts/stations/shelf.gd")
const Machine := preload("res://scripts/stations/machine.gd")
const Register := preload("res://scripts/stations/register.gd")
const UI := preload("res://scripts/ui/ui_kit.gd")


func test_chain_ids_and_requirements() -> void:
	var seen := {}
	for s in Content.CHAIN:
		var id: String = s["id"]
		check(not seen.has(id), "duplicate chain id " + id)
		for r in s["requires"]:
			check(r == "tut_done" or seen.has(r), "%s requires %s which is not earlier in the chain" % [id, r])
		seen[id] = true
		check(int(s["cost"]) >= 0, id + " has a negative cost")


func test_every_product_has_an_earlier_source() -> void:
	var made := {}
	for s in Content.CHAIN:
		match s["kind"]:
			"producer":
				made[Content.PRODUCERS[s["type"]]["product"]] = true
			"machine":
				var input: String = Content.RECIPES[s["product"]]["input"]
				check(made.has(input), "%s needs %s before it in the chain" % [s["id"], input])
				made[s["product"]] = true
			"shelf":
				check(made.has(s["product"]), "%s sells %s before anything makes it" % [s["id"], s["product"]])


func test_stations_fit_their_area_and_do_not_overlap() -> void:
	var rects := []
	for s in Content.CHAIN:
		var node: Node3D = null
		match s["kind"]:
			"producer":
				node = Producer.new()
			"shelf":
				node = Shelf.new()
			"machine":
				node = Machine.new()
			"register":
				node = Register.new()
		if node == null:
			continue
		node.setup(null, s)
		node.position = s["pos"]
		if s["kind"] == "machine":
			node.rotation.y = -PI / 2
		var r := _world_rect(node.transform, node.footprint())
		node.free()
		var area: Rect2 = Content.FARM_RECT if s["kind"] == "producer" else Content.STORE_RECT
		check(area.grow(0.05).encloses(r), "%s footprint %s is outside its area" % [s["id"], r])
		for other in rects:
			var inter: Rect2 = (other[1] as Rect2).intersection(r)
			check(inter.get_area() < 0.01, "%s overlaps %s" % [s["id"], other[0]])
		rects.append([s["id"], r])


func _world_rect(xf: Transform3D, local: Rect2) -> Rect2:
	var r := Rect2()
	var pts := [Vector3(local.position.x, 0, local.position.y), Vector3(local.end.x, 0, local.end.y),
		Vector3(local.position.x, 0, local.end.y), Vector3(local.end.x, 0, local.position.y)]
	for i in pts.size():
		var w: Vector3 = xf * pts[i]
		r = Rect2(w.x, w.z, 0, 0) if i == 0 else r.expand(Vector2(w.x, w.z))
	return r


func test_translations_complete() -> void:
	var strings: Dictionary = I18nScript.STRINGS
	for key in strings:
		var pair: Array = strings[key]
		check(pair.size() == 2 and str(pair[0]) != "" and str(pair[1]) != "", "string %s is missing a language" % key)
		check(str(pair[0]).count("%") == str(pair[1]).count("%"), "string %s has mismatched placeholders" % key)
	var needed := ["Q_SELL", "Q_HARVEST", "Q_SERVE", "Q_EARN", "Q_UPGRADE", "Q_VIP", "N_SHELF"]
	for p in Content.PRODUCTS:
		needed.append(Content.PRODUCTS[p]["name"])
		needed.append("PL_" + str(p).to_upper())
	for u in Content.UPGRADES:
		needed.append(Content.UPGRADES[u]["name"])
		needed.append(Content.UPGRADES[u]["desc"])
	for q in Content.TUTORIAL:
		needed.append(q["text"])
	for s in Content.CHAIN:
		match s["kind"]:
			"producer":
				needed.append("N_" + str(s["type"]).to_upper())
			"machine":
				needed.append("N_MACHINE_" + str(s["product"]).to_upper())
			"staff":
				needed.append("N_" + str(s["role"]).to_upper())
	for key in needed:
		check(strings.has(key), "missing translation key " + key)
	# Keys written in the UI code as tr("KEY") or label("KEY", ...) must exist too.
	var re := RegEx.create_from_string("(?:tr|label|text|button)\\(\"([A-Z][A-Z0-9_]{2,})\"\\s*[,)]")
	for path in _scripts("res://scripts"):
		if path.ends_with("i18n.gd"):
			continue
		var src := FileAccess.get_file_as_string(path)
		for m in re.search_all(src):
			check(strings.has(m.get_string(1)), "%s uses unknown key %s" % [path.get_file(), m.get_string(1)])


func _scripts(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir + "/" + d))
	return out


func test_tutorial_targets_exist() -> void:
	for q in Content.TUTORIAL:
		var t: String = q["target"]
		check(t in ["cash", "pad"] or not Content.chain_step(t).is_empty(), "tutorial target %s does not exist" % t)


func test_upgrades_are_well_formed() -> void:
	for id in Content.UPGRADES:
		var u: Dictionary = Content.UPGRADES[id]
		for k in ["name", "desc", "icon", "base", "growth", "max", "color"]:
			check(u.has(k), "upgrade %s lacks %s" % [id, k])
		check(float(u["growth"]) > 1.0, "upgrade %s must get pricier" % id)


## A distance field whose outline crosses itself shows up as a white box in the shop.
func test_every_3d_character_is_readable() -> void:
	var f := UI.font_3d()
	var ts := TextServerManager.get_primary_interface()
	var rid: RID = f.get_rids()[0]
	var size := Vector2i(UI.MSDF_SIZE, 0)
	for c in UI.GLYPHS_3D:
		var g := ts.font_get_glyph_index(rid, UI.MSDF_SIZE, c.unicode_at(0), 0)
		check(g > 0, "the font has " + c)
		var img := ts.font_get_texture_image(rid, size, ts.font_get_glyph_texture_idx(rid, size, g))
		var r := Rect2i(ts.font_get_glyph_uv_rect(rid, size, g)).grow(-1)
		var solid := 0
		var rim := 0
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				if _solid(img.get_pixel(x, y)):
					solid += 1
					rim += int(x == r.position.x or y == r.position.y or x == r.end.x - 1 or y == r.end.y - 1)
		check(solid > 20 and solid < r.get_area() * 0.6, "%s has a shape (%d of %d)" % [c, solid, r.get_area()])
		check_eq(rim, 0, "%s is empty around the edge" % c)


## Whether a texel lies inside the letter, decided the way the shader does it.
func _solid(v: Color) -> bool:
	return minf(maxf(minf(v.r, v.g), minf(maxf(v.r, v.g), v.b)), v.a) > 0.5


func test_big_numbers_stay_short() -> void:
	var old := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	for c in [[950, "950"], [9999, "9,999"], [12340, "12.3K"], [120000, "120K"], [999960, "1M"], [1500000, "1.5M"], [11580000, "11.58M"],
			[134500000, "134.5M"], [1987654321, "1.99B"], [-2500000000, "-2.5B"], [7300000000000, "7.3T"]]:
		check_eq(UI.short_number(c[0]), c[1], "%d in English" % c[0])
	TranslationServer.set_locale("tr")
	check_eq(UI.short_number(1987654321), "1,99Mr", "a billion in Turkish")
	check_eq(UI.short_number(12340), "12,3K", "thousands in Turkish")
	TranslationServer.set_locale(old)
