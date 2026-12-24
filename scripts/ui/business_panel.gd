extends "res://scripts/ui/modal.gd"
## The business sheet: the books of the month, the team and the city map, on three tabs that sit
## at the bottom where the thumb is.

const Content := preload("res://scripts/data/content.gd")
const City := preload("res://scripts/data/city.gd")
const CityMap := preload("res://scripts/ui/city_map.gd")
const IconBaker := preload("res://scripts/core/icon_baker.gd")
const Look := preload("res://scripts/actors/look.gd")

const TABS := [["books", "TAB_BOOKS", "book"], ["team", "TAB_TEAM", "person"], ["city", "TAB_CITY", "city"]]
const RED := Color("d14a3f")
const GREEN := Color("37922f")

var tab := "books"  # shown first
var _tab_btns := {}
var _scroll: ScrollContainer
var _list: VBoxContainer
var _map: CityMap
var _district := -1
var _firing := ""  # person id whose replacement is being chosen
var _applicants: Array = []
var _faces := {}  # face key -> pictures waiting for it
var _baking := false


func _build() -> void:
	body.add_theme_constant_override("separation", 16)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = 24
	_scroll.custom_minimum_size = Vector2(0, minf(get_viewport_rect().size.y * 0.58, 1180.0))
	body.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 16)
	_scroll.add_child(_list)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 14)
	body.add_child(tabs)
	for t in TABS:
		var b := UI.button(t[1], "white", 36, Vector2(0, 108), t[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.pressed.connect(_show_tab.bind(t[0]))
		tabs.add_child(b)
		_tab_btns[t[0]] = b
	footer_close()
	_district = Game.biz.district()
	_show_tab(tab)


func _show_tab(id: String) -> void:
	tab = id
	_firing = ""
	for k in _tab_btns:
		UI.style_button(_tab_btns[k], "orange" if k == id else "white")
	_refresh(true)


## Rebuilds the open tab. Keeps the scroll position unless another page is shown.
func _refresh(from_top := false) -> void:
	var at := 0 if from_top else _scroll.scroll_vertical
	for c in _list.get_children():
		_list.remove_child(c)
		if c != _map:  # its pictures are kept for the next visit
			c.queue_free()
	match tab:
		"books":
			_books()
		"team":
			_team()
		"city":
			_city()
	_bake_faces()
	_scroll.set_deferred("scroll_vertical", at)


func _exit_tree() -> void:
	if _map != null and not _map.is_inside_tree():
		_map.queue_free()


# ---------------------------------------------------------------- building blocks

func _card(bg := Color.WHITE, edge := UI.PAPER_DARK) -> VBoxContainer:
	var p := PanelContainer.new()
	var st := UI.box(bg, 34, edge, 9)
	st.content_margin_left = 24
	st.content_margin_right = 24
	st.content_margin_top = 16
	st.content_margin_bottom = 22
	p.add_theme_stylebox_override("panel", st)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	p.add_child(v)
	_list.add_child(p)
	return v


func _row(parent: Control, gap := 14) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(h)
	return h


func _wrapped(text: String, font_size := 32, color := UI.TEXT, weight := 600) -> Label:
	var l := UI.text(text, font_size, color, weight)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _filler(parent: Control) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


func _number(v: int) -> String:
	return ("-" if v < 0 else "") + UI.short_number(absi(v))


## A button with a price; grey when the money is short.
func _buy_button(key: String, cost: int, color: String, width: float, on_press: Callable) -> Button:
	var b := UI.button("", color if Game.money >= cost else "grey", 32, Vector2(width, 92), "coin")
	b.add_theme_constant_override("icon_max_width", 40)
	b.text = "%s %s" % [tr(key), UI.short_number(cost)]
	b.pressed.connect(func():
		if on_press.call():
			Sfx.play("sparkle", 1.0, -2.0)
			Game.vibrate(20)
			_refresh()
		else:
			Sfx.play("error", 1.0, -4.0)
	)
	return b


# ---------------------------------------------------------------- books

func _books() -> void:
	var biz: RefCounted = Game.biz
	biz.unread = false
	var top := _card(Color("fff0c2"), Color("f0cf7a"))
	var h := _row(top)
	h.add_child(UI.icon("calendar", 84, 140))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	h.add_child(v)
	v.add_child(UI.text("%s, %s" % [tr("MONTH_N") % biz.month, tr("DAY_OF_MONTH") % biz.day()], 42, UI.TEXT, 800))
	var bar := UI.Bar.new()
	bar.custom_minimum_size = Vector2(0, 32)
	bar.back_color = Color("eadfcb")
	bar.fill_color = Color("ffb938")
	bar.ratio = biz.clock / City.MONTH_SECONDS
	v.add_child(bar)
	var due: Dictionary = biz.bills()
	var total: int = biz.bills_total()
	var due_row := _row(top)
	due_row.add_child(_wrapped("BILLS_DUE" if biz.month > 1 else "BILLS_FREE", 34, UI.TEXT, 700))
	if biz.month > 1:
		due_row.add_child(UI.text(_number(total), 42, RED if total > Game.money else UI.TEXT, 800))
	if biz.debt > 0:
		var d := _card(Color("ffe3dd"), Color("eeb1a5"))
		var dh := _row(d)
		dh.add_child(UI.icon("wallet", 72, 120))
		dh.add_child(_wrapped("%s: %s" % [tr("DEBT"), _number(biz.debt)], 42, RED, 800))
		d.add_child(_wrapped("DEBT_HINT", 30, UI.TEXT_SOFT))
	_newspaper()
	_ledger(due)


func _newspaper() -> void:
	var biz: RefCounted = Game.biz
	var c := _card()
	var h := _row(c)
	var ic := UI.icon("news", 80, 128)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	h.add_child(v)
	var colors := {"slump": RED, "boom": GREEN, "normal": UI.TEXT}
	v.add_child(_wrapped("ECO_" + biz.climate.to_upper(), 34, colors[biz.climate], 700))
	if biz.forecast != "normal":
		v.add_child(_wrapped("ECO_SOON_" + biz.forecast.to_upper(), 32, colors[biz.forecast], 700))
	if Game.unlocked.has("van"):
		v.add_child(_wrapped(tr("ECO_FUEL") % UI.short_number(biz.fuel_cost()), 30, UI.TEXT_SOFT))


## Income and costs line by line, this month next to the last one.
func _ledger(due: Dictionary) -> void:
	var biz: RefCounted = Game.biz
	var c := _card()
	var now: Dictionary = biz.books.duplicate()
	for l in due:
		now[l] = int(now.get(l, 0)) + int(due[l])
	var last: Dictionary = biz.last_report
	var head := _row(c)
	_filler(head)
	for key in ["COL_THIS", "COL_LAST"]:
		var t := UI.text(key, 30, UI.TEXT_SOFT, 700)
		t.custom_minimum_size.x = 210
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		head.add_child(t)
	_total_line(c, "L_INCOME", biz.income_of(now), biz.income_of(last), GREEN)
	for l in City.INCOME_LINES:
		_book_line(c, l, now, last)
	c.add_child(_rule())
	_total_line(c, "L_EXPENSE", biz.expenses_of(now), biz.expenses_of(last), RED)
	for l in City.EXPENSE_LINES:
		_book_line(c, l, now, last)
	c.add_child(_rule())
	var net: int = biz.income_of(now) - biz.expenses_of(now)
	_total_line(c, "L_NET", net, biz.income_of(last) - biz.expenses_of(last), GREEN if net >= 0 else RED, 44)
	_book_line(c, "invest", now, last)


func _rule() -> Control:
	var s := Panel.new()
	s.custom_minimum_size = Vector2(0, 5)
	s.add_theme_stylebox_override("panel", UI.box(Color("eadfcb"), 3))
	return s


func _total_line(parent: Control, key: String, now: int, last: int, color: Color, font_size := 38) -> void:
	var h := _row(parent)
	var t := UI.text(key, font_size, color, 800)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	_amounts(h, now, last, font_size, color)


func _book_line(parent: Control, id: String, now: Dictionary, last: Dictionary) -> void:
	var a := int(now.get(id, 0))
	var b := int(last.get(id, 0))
	if a == 0 and b == 0:
		return
	var h := _row(parent)
	h.add_child(UI.icon(City.LINE_ICONS[id], 44, 72))
	var t := UI.text("L_" + id.to_upper(), 32, UI.TEXT, 600)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	_amounts(h, a, b, 34, UI.TEXT)


func _amounts(h: HBoxContainer, now: int, last: int, font_size: int, color: Color) -> void:
	for i in 2:
		var v := now if i == 0 else last
		var l := UI.text(_number(v) if i == 0 or not Game.biz.last_report.is_empty() else "", font_size, color if i == 0 else UI.TEXT_SOFT, 800 if i == 0 else 600)
		l.custom_minimum_size.x = 210
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(l)


# ---------------------------------------------------------------- team

func _team() -> void:
	if _firing != "":
		_choose_new()
		return
	var any := false
	for s in Content.CHAIN:
		if Game.biz.team.has(s["id"]):
			_person_card(s["id"])
			any = true
	if not any:
		var c := _card()
		c.add_child(_wrapped("TEAM_EMPTY", 36, UI.TEXT_SOFT))


## Everything about one employee or manager, with the buttons to change it.
func _person_card(id: String) -> void:
	var p: Dictionary = Game.biz.staff_member(id)
	var lazy := int(p["effort"]) <= 2
	var c := _card(Color("fff1ea") if lazy else Color.WHITE, Color("f0c3b2") if lazy else UI.PAPER_DARK)
	_person_head(c, p)
	if lazy:
		c.add_child(_wrapped(tr("LAZY_HINT") % p["name"], 30, RED, 700))
	var btns := _row(c, 12)
	if p["role"] == "stocker":
		var duty := UI.button("DUTY_" + str(p["duty"]).to_upper(), "blue", 30, Vector2(0, 92))
		duty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		duty.pressed.connect(func():
			Game.biz.next_duty(id)
			Sfx.play("click", 1.1, -2.0)
			_refresh()
		)
		btns.add_child(duty)
	else:
		_filler(btns)
	if Game.biz.trainable(p) != "":
		btns.add_child(_buy_button("TRAIN", Game.biz.train_cost(p), "green", 0.0, func(): return Game.biz.train(id)))
	if int(p["effort"]) < City.SKILL_MAX:
		btns.add_child(_buy_button("BONUS", Game.biz.bonus_cost(p), "purple", 0.0, func(): return Game.biz.give_bonus(id)))
	var fire := UI.button("REPLACE", "red" if lazy else "white", 30, Vector2(130, 92))
	fire.pressed.connect(func():
		_firing = id
		_applicants = Game.biz.candidates(p["role"])
		_refresh(true)
	)
	btns.add_child(fire)


## Portrait, name, job, wage and the three skills.
func _person_head(parent: Control, p: Dictionary) -> void:
	var h := _row(parent, 20)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UI.box(Color("dff1ff"), 36, Color("b6d9f2"), 7))
	frame.custom_minimum_size = Vector2(150, 150)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(140, 140)
	frame.add_child(pic)
	h.add_child(frame)
	var key := Look.face_key(p)
	if Icons.rendered.has(key):
		pic.texture = Icons.rendered[key]
	else:
		if not _faces.has(key):
			_faces[key] = []
		_faces[key].append(pic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var title := _row(v)
	title.add_child(UI.text(p["name"], 42, UI.TEXT, 800))
	var job := UI.text("N_" + str(p["role"]).to_upper(), 30, UI.TEXT_SOFT, 700)
	job.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_child(job)
	_filler(title)
	var wage := UI.text(tr("WAGE_N") % UI.short_number(Game.biz.wage(p)), 30, UI.TEXT, 700)
	wage.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_child(wage)
	var names: Array = City.SKILLS[p["role"]]
	_skill(v, names[0], int(p["s1"]), Color("4cb0f7"))
	_skill(v, names[1], int(p["s2"]), Color("ffa834"))
	_skill(v, "SK_EFFORT", int(p["effort"]), Color("5fd453") if int(p["effort"]) > 2 else Color("ff6363"))


func _skill(parent: Control, key: String, value: int, color: Color) -> void:
	var h := _row(parent, 10)
	var l := UI.text(key, 30, UI.TEXT_SOFT, 700)
	l.custom_minimum_size.x = 180
	h.add_child(l)
	for i in City.SKILL_MAX:
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(54, 20)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.add_theme_stylebox_override("panel", UI.box(color if i < value else Color("eadfcb"), 10))
		h.add_child(pip)


## Three applicants for the job of somebody who has to go.
func _choose_new() -> void:
	var id := _firing
	var old: Dictionary = Game.biz.staff_member(id)
	var top := _card(Color("fff0c2"), Color("f0cf7a"))
	top.add_child(_wrapped(tr("REPLACE_TITLE") % old["name"], 42, UI.TEXT, 800))
	top.add_child(_wrapped(tr("REPLACE_COST") % UI.short_number(Game.biz.severance(old)), 32, UI.TEXT_SOFT, 700))
	for a in _applicants:
		var c := _card()
		_person_head(c, a)
		var row := _row(c)
		_filler(row)
		var hire := UI.button("HIRE", "green", 38, Vector2(320, 96), "check")
		hire.pressed.connect(func():
			Game.biz.replace(id, a)
			Sfx.play("unlock", 1.2, -4.0)
			Game.vibrate(30)
			_firing = ""
			_refresh(true)
		)
		row.add_child(hire)
		thumb_side(row, hire)
	var keep := UI.button(tr("KEEP") % old["name"], "white", 36, Vector2(0, 100))
	keep.pressed.connect(func():
		_firing = ""
		_refresh(true)
	)
	_list.add_child(keep)


## Portraits are rendered when somebody is seen for the first time.
func _bake_faces() -> void:
	if _faces.is_empty() or _baking:
		return
	_baking = true
	var waiting := _faces
	_faces = {}
	var baker := IconBaker.new()
	add_child(baker)
	baker.bake(waiting.keys(), 160)
	await baker.finished
	baker.queue_free()
	_baking = false
	for key in waiting:
		for pic in waiting[key]:
			if is_instance_valid(pic):
				pic.texture = Icons.rendered.get(key)
	_bake_faces()


# ---------------------------------------------------------------- city

func _city() -> void:
	var biz: RefCounted = Game.biz
	if _firing != "":
		_choose_new()
		return
	if _map != null:
		_map.refresh()
	else:
		_map = CityMap.new()
		_map.selected = _district
		_map.picked.connect(func(d: int):
			_district = d
			_refresh()
		)
	_list.add_child(_map)
	var d := _district
	var here: bool = d == biz.district()
	var c := _card()
	var head := _row(c)
	head.add_child(UI.text(Content.BRANCHES[d]["name"], 44, UI.TEXT, 800))
	_filler(head)
	var city := UI.text(tr("CITY_ALL") if biz.leads_city() else tr("CITY_SHARE") % roundi(biz.city_share() * 100.0), 30, UI.TEXT_SOFT, 700)
	city.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(city)
	if not here and not biz.districts.has(d):
		c.add_child(_wrapped(tr("CITY_EMPTY") % tr(City.RIVALS[d]), 34, UI.TEXT_SOFT))
		return
	_share_bar(c, d)
	if here:
		_policy_card()
		_campaign_card()
	for i in biz.branches.size():
		if int(biz.branches[i]["index"]) % Content.BRANCHES.size() == d:
			_branch_card(i)


## The player against the rival market, with the next goal marked on the bar.
func _share_bar(parent: Control, d: int) -> void:
	var biz: RefCounted = Game.biz
	var share: float = biz.share(d)
	var names := _row(parent)
	names.add_child(UI.text("%s %s" % [tr("YOU"), tr("SHARE_N") % roundi(share * 100.0)], 36, GREEN, 800))
	_filler(names)
	names.add_child(UI.text("%s %s" % [tr(City.RIVALS[d]), tr("SHARE_N") % (100 - roundi(share * 100.0))], 36, RED, 800))
	var bar := UI.Bar.new()
	bar.custom_minimum_size = Vector2(0, 52)
	bar.back_color = Color("ee8579")
	bar.fill_color = Color("6fd45f")
	bar.ratio = share
	parent.add_child(bar)
	if biz.is_leader(d):
		var h := _row(parent)
		h.add_child(UI.icon("crown", 56, 96))
		h.add_child(_wrapped("CITY_LEADER", 32, UI.TEXT, 700))
		return
	var goal: float = biz.next_goal(d)
	var mark := ColorRect.new()
	mark.color = UI.INK
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(mark)
	bar.resized.connect(func():
		mark.size = Vector2(6, bar.size.y)
		mark.position = Vector2(bar.size.x * goal - 3.0, 0)
	)
	parent.add_child(_wrapped(tr("CITY_GOAL") % roundi(goal * 100.0), 30, UI.TEXT_SOFT, 700))


func _policy_card() -> void:
	var c := _card()
	c.add_child(UI.text("POLICY", 38, UI.TEXT, 800))
	var h := _row(c, 12)
	for id in City.POLICY_ORDER:
		var on: bool = Game.biz.policy == id
		var b := UI.button("POLICY_" + id.to_upper(), "green" if on else "white", 36, Vector2(0, 96))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			Game.biz.policy = id
			Sfx.play("click", 1.1, -2.0)
			_refresh()
		)
		h.add_child(b)
	c.add_child(_wrapped("POLICY_%s_D" % Game.biz.policy.to_upper(), 30, UI.TEXT_SOFT))


func _campaign_card() -> void:
	var c := _card()
	var h := _row(c, 18)
	var ic := UI.icon("megaphone", 84, 128)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UI.text("CAMPAIGN", 38, UI.TEXT, 800))
	v.add_child(_wrapped("CAMPAIGN_D", 30, UI.TEXT_SOFT))
	var b: Button
	if Game.biz.campaign_month == Game.biz.month:
		b = UI.button("CAMPAIGN_USED", "grey", 32, Vector2(230, 104))
		b.disabled = true
	else:
		b = UI.button(UI.short_number(Game.biz.campaign_cost()), "orange" if Game.biz.can_campaign() else "grey", 42, Vector2(230, 104), "coin")
		b.pressed.connect(func():
			if Game.biz.start_campaign():
				Sfx.play("levelup", 1.2, -3.0)
				Game.toast.emit(tr("CAMPAIGN_ON"), "megaphone")
				_map.refresh()
				_refresh()
			else:
				Sfx.play("error", 1.0, -4.0)
		)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(b)
	thumb_side(h, b)


## A branch run by a manager: what it brings in, who runs it and how it can grow.
func _branch_card(i: int) -> void:
	var biz: RefCounted = Game.biz
	var b: Dictionary = biz.branches[i]
	var r: Dictionary = biz.branch_forecast(b)
	var net: int = r["income"] - r["expense"]
	var c := _card(Color("fff0c2"), Color("f0cf7a"))
	var h := _row(c, 18)
	var ic := UI.icon("store", 84, 128)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	v.add_child(UI.text(tr("BRANCH_NET") % (("+" if net >= 0 else "") + _number(net)), 42, GREEN if net >= 0 else RED, 800))
	v.add_child(UI.text(tr("MONTH_NET") % [_number(r["income"]), _number(r["expense"])], 30, UI.TEXT_SOFT, 700))
	v.add_child(_wrapped("%s: %s" % [tr("LEVEL_SHORT") % [int(b["level"]), City.BRANCH_LEVEL_MAX], tr("INVEST_D")], 30, UI.TEXT_SOFT))
	if int(b["level"]) < City.BRANCH_LEVEL_MAX:
		var inv := _buy_button("INVEST", biz.invest_cost(b), "gold", 270.0, func(): return biz.invest(i))
		inv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(inv)
		thumb_side(h, inv)
	_person_card("branch:%d" % i)
