extends "res://tests/scene_case.gd"
## Every screen keeps the same spacing: nothing comes closer to the edge of the screen than UI.EDGE,
## buttons and cards never touch, and texts fit into what holds them. In both languages, for both
## hands and with the big numbers of a late branch.

const UI := preload("res://scripts/ui/ui_kit.gd")
const Panels := preload("res://scripts/ui/panels.gd")

# A phone, a taller phone and a tablet.
const SCREENS := [Vector2i(1080, 1920), Vector2i(1080, 2340), Vector2i(1536, 2048)]
const SHEET_FRAMES := 40  # until a sheet has slid in and wrapped its texts

var _where := ""


func test_sheets_keep_their_margins() -> void:
	var before := tree.root.size
	check(await _start(_late_shop), "the game starts")
	for v in [["tr", "right", 0], ["tr", "left", 1], ["en", "left", 0], ["en", "right", 2]]:
		await _resize(SCREENS[v[2]])
		Game.set_setting("locale", v[0])
		Game.set_setting("hand", v[1])
		await _check_sheets("%s/%s/%s" % [v[0], v[1], SCREENS[v[2]]])
	Game.set_setting("hand", "right")
	Game.settings["locale"] = ""
	Game.apply_settings()
	await _resize(before)
	await _finish()


func test_hud_keeps_its_margins() -> void:
	var before := tree.root.size
	check(await _start(_late_shop), "the game starts")
	main.courier.arrive()
	check(await wait_until(func(): return main.hud._ticket.visible, 600), "the courier's order is shown")
	for v in [["right", 0], ["left", 0], ["right", 1], ["left", 2]]:
		await _resize(SCREENS[v[1]])
		Game.set_setting("hand", v[0])
		await frames(30)
		_where = "hud/%s/%s" % [v[0], SCREENS[v[1]]]
		var hud: Node = main.hud
		var parts: Array = [hud._money_pill, hud._quest_card, hud._ticket, hud._calendar]
		for box in hud._dock:
			parts.append(box)
		for c in parts:
			if c.visible:
				_inside(c)
		_apart(hud._quest_card, hud._dock[0], UI.GAP)
		for i in hud._dock.size() - 1:
			_apart(hud._dock[i], hud._dock[i + 1], UI.GAP_S)
		var bar: Control = hud._xp_bar
		check(bar.get_global_rect().end.x <= hud._calendar.position.x, "level bar runs into the calendar")
		var plate: Control = hud._calendar.get_child(0)
		check(plate.get_global_rect().end.x + UI.GAP_S <= hud._money_icon.get_global_rect().position.x, "calendar runs into the money")
	# A chip that shows up stands in its place from the first frame on.
	Game.biz.debt = 0
	Game.biz.climate = "normal"
	await wait_until(func(): return not hud_chip().visible, 60)
	Game.biz.debt = 1234
	check(await wait_until(func(): return hud_chip().visible, 60), "the debt is shown")
	_where = "chips"
	_inside(hud_chip())
	Game.set_setting("hand", "right")
	await _resize(before)
	await _finish()


func hud_chip() -> Control:
	return main.hud._climate_chip


func _resize(to: Vector2i) -> void:
	tree.root.size = to
	await frames(3)
	var view: Vector2 = main.hud.root.get_viewport_rect().size
	check(is_equal_approx(view.x / view.y, float(to.x) / to.y), "the screen is %s, not %s" % [view, to])


## A late branch, so that prices are long and every card is there.
func _late_shop() -> void:
	Game.quest_index = 5
	Game.quest = {}
	Game.level = 30
	Game.daily_day = Game.today()
	for s in Content.CHAIN:
		Game.unlocked[s["id"]] = true
	for branch in [0, 1, 2, 3, 4, 5, 6, 7]:
		Game.branch = branch
		for s in Content.CHAIN:
			if s.has("role"):
				Game.biz.person(s["id"])
		if branch < 7:
			Game.biz.leave_branch()
	Game.biz.person("stocker_1")["effort"] = 1  # the widest row of buttons and a warning
	Game.biz.month = 90
	Game.biz.clock = 200.0
	Game.money = 987_600_000


func _check_sheets(variant: String) -> void:
	var hud: Node = main.hud
	hud.open_upgrades()
	await _check_open(variant + "/upgrades")
	hud.open_settings()
	await _check_open(variant + "/settings")
	hud.open_business("books")
	await _check_open(variant + "/books")
	hud.open_business("team")
	var sheet := await _check_open(variant + "/team")
	for duty in 4:
		Game.biz.next_duty("stocker_1")
		sheet._refresh()
		await frames(3)
		_check_controls(sheet, variant + "/team duty")
	sheet._firing = "stocker_1"
	sheet._applicants = Game.biz.candidates("stocker")
	sheet._refresh(true)
	await frames(3)
	_check_controls(sheet, variant + "/hire")
	hud.open_business("city")
	sheet = await _check_open(variant + "/city")
	for d in Content.BRANCHES.size():
		sheet._map.picked.emit(d)
		await frames(3)
		_check_controls(sheet, variant + "/city %d" % d)
		for sign_: Control in sheet._map._tags:
			var low: float = sheet._map.size.y - sign_.position.y - sign_.size.y
			check(low >= UI.GAP_S, "%s: a sign on the map is %d from its lower edge" % [_where, low])
	hud.open_panel(Panels.DailyPanel.new())
	await _check_open(variant + "/daily")
	Game.offline_earned = 987_600_000
	main._show_welcome_back()
	await _check_open(variant + "/welcome")
	for p in hud.modal_layer.get_children():
		p.close()
	await frames(30)


func _check_open(where: String) -> Control:
	await frames(SHEET_FRAMES)
	var layer: Control = main.hud.modal_layer
	var sheet: Control = layer.get_child(layer.get_child_count() - 1)
	_check_controls(sheet, where)
	return sheet


func _check_controls(sheet: Control, where: String) -> void:
	_where = where
	var buttons: Array[Control] = []
	for c: Control in sheet.card.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or c.scale != Vector2.ONE:
			continue
		if c is Button:
			buttons.append(c)
			_text_fits(c)
			_inside(c)
		elif c is PanelContainer or c is Label:
			_inside(c)
		if c is Label and c.autowrap_mode == TextServer.AUTOWRAP_OFF:
			check(c.size.x >= c.get_minimum_size().x - 0.5, "%s: '%s' is wider than its place" % [_where, c.text])
	check(buttons.size() > 0, _where + ": no buttons found")
	for i in buttons.size():
		for k in range(i + 1, buttons.size()):
			# What scrolls passes under what stands still.
			if _list_of(buttons[i]) == _list_of(buttons[k]):
				_apart(buttons[i], buttons[k], UI.GAP_S)
	var bottom: float = main.hud.root.get_viewport_rect().size.y
	for b in buttons:
		if _list_of(b) == null:
			check(b.get_global_rect().end.y <= bottom - UI.EDGE + 0.5, "%s: '%s' is too close to the bottom" % [_where, b.text])


func _list_of(c: Node) -> Node:
	while c != null and not c is UI.SheetList:
		c = c.get_parent()
	return c


## Not closer to the left and right edge of the screen than everything else.
func _inside(c: Control) -> void:
	var r := c.get_global_rect()
	var w: float = main.hud.root.get_viewport_rect().size.x
	var name := "%s '%s'" % [c.get_class(), c.text if "text" in c else ""]
	check(r.position.x >= UI.EDGE - 0.5, "%s: %s is %d from the left edge" % [_where, name, r.position.x])
	check(r.end.x <= w - UI.EDGE + 0.5, "%s: %s is %d from the right edge" % [_where, name, w - r.end.x])


func _apart(a: Control, b: Control, gap: float) -> void:
	var ra := a.get_global_rect()
	var rb := b.get_global_rect()
	var dx := maxf(ra.position.x - rb.end.x, rb.position.x - ra.end.x)
	var dy := maxf(ra.position.y - rb.end.y, rb.position.y - ra.end.y)
	check(maxf(dx, dy) >= gap - 0.5, "%s: only %d between %s and %s" % [_where, maxf(dx, dy), _name(a), _name(b)])


func _name(c: Control) -> String:
	return "'%s'" % c.text if "text" in c and c.text != "" else str(c.name)


func _text_fits(b: Button) -> void:
	if b.text == "":
		return
	var st := b.get_theme_stylebox("normal")
	var room := b.size.x - st.content_margin_left - st.content_margin_right
	var w := b.get_theme_font("font").get_string_size(b.atr(b.text), HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
	check(w <= room + 0.5, "%s: button '%s' needs %d, has %d" % [_where, b.atr(b.text), w, room])
