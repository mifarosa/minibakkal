extends Control
## The courier's order as a paper slip under the top bar: what is missing, the time left and the pay.

const UI := preload("res://scripts/ui/ui_kit.gd")
const Icons := preload("res://scripts/ui/icons.gd")

const WIDTH := 248.0
const PAD := 24.0
const ROW := 60.0
const TOOTH := 12.4  # half width of a torn-edge tooth
const BAR_Y := 70.0
const BAR_H := 24.0

var _title: Label
var _bar: UI.Bar
var _rows: VBoxContainer
var _pay: Label
var _counts := {}  # product -> [Label, TextureRect]
var _line_y := 0.0  # dashed line between the goods and the pay
var _shown: Dictionary = {}  # the order the rows were built for


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_title = UI.text("ORDER", 34, UI.TEXT, 800)
	_title.position = Vector2(PAD, 18)
	_title.size = Vector2(WIDTH - PAD * 2, 44)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_title)
	_bar = UI.Bar.new()
	_bar.position = Vector2(PAD, BAR_Y)
	_bar.size = Vector2(WIDTH - PAD * 2, BAR_H)
	_bar.back_color = Color("eadfcb")
	add_child(_bar)
	_rows = VBoxContainer.new()
	_rows.position = Vector2(PAD, BAR_Y + BAR_H + UI.GAP_S)
	_rows.size = Vector2(WIDTH - PAD * 2, 0)
	_rows.add_theme_constant_override("separation", UI.LINE)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rows)
	var pay_row := HBoxContainer.new()
	pay_row.name = "Pay"
	pay_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pay_row.size = Vector2(WIDTH - PAD * 2, 54)
	pay_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pay_row.add_child(UI.icon("coin", 46, 80))
	_pay = UI.label("", 38, UI.GOLD, 11, 800)
	pay_row.add_child(_pay)
	add_child(pay_row)
	visible = false
	Game.order_changed.connect(refresh)
	refresh()


func refresh() -> void:
	if not Game.order_active():
		if visible and not _shown.is_empty():
			_shown = {}
			var out := create_tween()
			out.tween_property(self, "modulate:a", 0.0, 0.25)
			out.tween_callback(hide)
		return
	if not is_same(_shown, Game.order):
		_build_rows()
	for it in Game.order["items"]:
		var parts: Array = _counts[it["product"]]
		var full := int(it["done"]) >= int(it["need"])
		var text := "%d/%d" % [it["done"], it["need"]]
		var l: Label = parts[0]
		if l.text != text:
			if l.text != "" and int(it["done"]) > 0:
				UI.pop(l, 1.3, 0.25)
			l.text = text
		l.visible = not full
		(parts[1] as TextureRect).visible = full


func _build_rows() -> void:
	_shown = Game.order
	_counts.clear()
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for it in Game.order["items"]:
		var h := HBoxContainer.new()
		h.custom_minimum_size = Vector2(0, ROW)
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", UI.GAP_S)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pic := UI.icon("coin", 60, 96)
		pic.texture = Icons.item_tex(it["product"])
		h.add_child(pic)
		var l := UI.text("", 42, UI.TEXT, 800)
		l.custom_minimum_size = Vector2(84, 0)
		h.add_child(l)
		var tick := UI.icon("check_green", 52, 96)
		tick.custom_minimum_size = Vector2(84, 52)
		tick.visible = false
		h.add_child(tick)
		_rows.add_child(h)
		_counts[it["product"]] = [l, tick]
	_pay.text = "+" + UI.short_number(int(Game.order["reward"]))
	var rows_h := _rows.get_combined_minimum_size().y
	_line_y = _rows.position.y + rows_h + UI.GAP_S
	get_node("Pay").position = Vector2(PAD, _line_y + UI.GAP_S)
	custom_minimum_size = Vector2(WIDTH, _line_y + UI.GAP_S + 54 + UI.GAP_S + 12)
	size = custom_minimum_size
	pivot_offset = Vector2(WIDTH * 0.5, 0)
	queue_redraw()
	visible = true
	modulate.a = 1.0
	# The slip drops out of the awning.
	scale = Vector2(1.0, 0.1)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(_delta: float) -> void:
	if not visible or not Game.order_active():
		return
	var left := clampf(float(Game.order["time_left"]) / float(Game.order["duration"]), 0.0, 1.0)
	if absf(left - _bar.ratio) > 0.004:
		_bar.ratio = left
		# Green while the fast bonus is still on, then amber, then red.
		_bar.fill_color = Color("5fd453") if left >= 0.5 else (Color("ffb938") if left > 0.22 else Color("ff6363"))


func _draw() -> void:
	draw_colored_polygon(_paper(Vector2(0, 8)), Color(0, 0, 0, 0.18))
	draw_colored_polygon(_paper(Vector2.ZERO), UI.PAPER)
	var y := _line_y
	var x := PAD
	while x < WIDTH - PAD:
		draw_line(Vector2(x, y), Vector2(minf(x + 10.0, WIDTH - PAD), y), Color("d8c39a"), 4.0)
		x += 18.0


## Paper outline with a torn (zigzag) bottom edge.
func _paper(offset: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array([offset, offset + Vector2(WIDTH, 0)])
	var n := roundi(WIDTH / TOOTH)
	for i in n + 1:
		var px := WIDTH - WIDTH * float(i) / n
		pts.append(offset + Vector2(px, size.y - (12.0 if i % 2 == 0 else 0.0)))
	return pts
