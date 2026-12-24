extends Control
## The map of Rosacity: one small 3D diorama per neighbourhood, with the player's share on it.
## Tapping a neighbourhood selects it.

const UI := preload("res://scripts/ui/ui_kit.gd")
const Icons := preload("res://scripts/ui/icons.gd")
const Content := preload("res://scripts/data/content.gd")
const IconBaker := preload("res://scripts/core/icon_baker.gd")

const HEIGHT := 540.0
const TILE := 370.0
# Middle of each tile, as a part of the free space around it.
const SPOTS := [Vector2(0.24, 0.27), Vector2(0.74, 0.24), Vector2(0.27, 0.75), Vector2(0.77, 0.73)]

signal picked(district: int)

var selected := 0
var _tiles: Array[TextureRect] = []
var _tags: Array[Control] = []


func _ready() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	var keys := []
	for d in Content.BRANCHES.size():
		var key := "map:%d" % d
		keys.append(key)
		var t := TextureRect.new()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.size = Vector2(TILE, TILE)
		t.pivot_offset = t.size * 0.5
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t)
		_tiles.append(t)
	for d in Content.BRANCHES.size():
		_tags.append(_tag(d))
	resized.connect(_place)
	_place()
	var baker := IconBaker.new()
	add_child(baker)
	baker.bake(keys, 420)
	await baker.finished
	baker.queue_free()
	for d in _tiles.size():
		_tiles[d].texture = Icons.rendered.get("map:%d" % d)
		_tiles[d].modulate.a = 0.0
		_tiles[d].create_tween().tween_property(_tiles[d], "modulate:a", 1.0, 0.2)


## Name and share of a neighbourhood on a small sign.
func _tag(d: int) -> Control:
	var here: bool = d == Game.biz.district()
	var open: bool = here or Game.biz.districts.has(d)
	var p := PanelContainer.new()
	var c: Color = Content.BRANCHES[d]["awning"] if open else Color("9aa5b1")
	var st := UI.box(c, 26, c.darkened(0.28), 7)
	st.content_margin_left = UI.GAP_S
	st.content_margin_right = UI.GAP_S + 4
	st.content_margin_top = 6
	st.content_margin_bottom = 6 + 7
	p.add_theme_stylebox_override("panel", st)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", UI.LINE)
	p.add_child(h)
	if Game.biz.is_leader(d):
		h.add_child(UI.icon("crown", 44, 80))
	elif here:
		h.add_child(UI.icon("store", 44, 80))
	elif not open:
		h.add_child(UI.icon("lock", 38, 80))
	var text := tr(Content.BRANCHES[d]["name"])
	if open:
		text += "  " + tr("SHARE_N") % roundi(Game.biz.share(d) * 100.0)
	h.add_child(UI.label(text, 34, Color.WHITE, 10, 800))
	add_child(p)
	return p


func _place() -> void:
	for d in _tiles.size():
		var mid: Vector2 = SPOTS[d] * size
		_tiles[d].position = mid - _tiles[d].size * 0.5
		_tiles[d].scale = Vector2.ONE * (1.1 if d == selected else 0.94)
		var tag := _tags[d]
		tag.reset_size()
		tag.position = Vector2(clampf(mid.x - tag.size.x * 0.5, UI.GAP_S, size.x - tag.size.x - UI.GAP_S), minf(mid.y + 70.0, size.y - UI.CARD_EDGE - UI.GAP_S - tag.size.y))
	queue_redraw()


func refresh() -> void:
	for t in _tags:
		t.queue_free()
	_tags.clear()
	for d in Content.BRANCHES.size():
		_tags.append(_tag(d))
	_place()


func _draw() -> void:
	var bg := UI.box(Color("bfe6a8"), UI.CARD_RADIUS, Color("9ccf82"), UI.CARD_EDGE)
	draw_style_box(bg, Rect2(Vector2.ZERO, size))
	# A river splits the city, two roads tie the neighbourhoods together.
	var river := PackedVector2Array([Vector2(0.5, 0.0), Vector2(0.56, 0.0), Vector2(0.52, 0.42), Vector2(0.58, 0.7), Vector2(0.55, 0.985),
		Vector2(0.46, 0.985), Vector2(0.49, 0.72), Vector2(0.43, 0.42)])
	for i in river.size():
		river[i] *= size
	draw_colored_polygon(river, Color("7cc9f2"))
	var order := [0, 1, 3, 2, 0]
	for i in 4:
		var a: Vector2 = SPOTS[order[i]] * size
		var b: Vector2 = SPOTS[order[i + 1]] * size
		draw_line(a, b, Color("d9c8a8"), 40.0)
		draw_line(a, b, Color("f3e8d0"), 28.0)
		draw_dashed_line(a, b, Color("d9c8a8"), 4.0, 22.0)
	draw_circle(SPOTS[selected] * size + Vector2(0, 14), TILE * 0.42, Color(1, 1, 1, 0.5))


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		var best := 0
		for d in SPOTS.size():
			if (SPOTS[d] * size).distance_to(e.position) < (SPOTS[best] * size).distance_to(e.position):
				best = d
		if best != selected:
			selected = best
			Sfx.play("click", 1.2, -4.0)
			_place()
			picked.emit(best)
