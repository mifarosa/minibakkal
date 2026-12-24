extends CanvasLayer
## In-game HUD, laid out for one hand: the top of the screen only shows things (level, money, the
## courier's order), everything that is tapped sits at the bottom under the thumb. The button column
## follows the playing hand, and a drag that starts on a button still steers.

const UI := preload("res://scripts/ui/ui_kit.gd")
const Icons := preload("res://scripts/ui/icons.gd")
const Content := preload("res://scripts/data/content.gd")
const Joystick := preload("res://scripts/ui/joystick.gd")
const Panels := preload("res://scripts/ui/panels.gd")
const BusinessPanel := preload("res://scripts/ui/business_panel.gd")
const City := preload("res://scripts/data/city.gd")
const OrderTicket := preload("res://scripts/ui/order_ticket.gd")

const MARGIN := 26.0
const DOCK_W := 152.0  # width of the button column
const DOCK_LABEL_W := 176.0  # widest button caption that stays on screen
const QUEST_H := 138.0
const QUEST_MAX_W := 820.0
const QUEST_FIXED_W := 192.0  # icon, gaps and margins of the quest card, without text and reward

signal quest_claim_requested
signal quest_go_requested  # the unfinished quest was tapped: walk to where it can be done
signal order_go_requested

var main: Node
var root: Control
var joystick: Joystick
var fx_layer: Control
var modal_layer: Control
var top_layer: Control  # above panels: coin flights

var _insets := Vector2.ZERO  # unsafe height at the top and bottom of the screen
var _top := 0.0
var _awning: UI.Awning
var _level_box: Control
var _money_pill: PanelContainer
var _money_label: Label
var _money_icon: TextureRect
var _shown_money := 0.0
var _money_pop_t := 0.0
var _level_star: TextureRect
var _level_label: Label
var _xp_bar: UI.Bar
var _xp_label: Label
var _quest_card: PanelContainer
var _quest_icon: TextureRect
var _quest_text: Label
var _quest_sub: Label
var _quest_bar_row: Control
var _quest_bar: UI.Bar
var _quest_count: Label
var _quest_reward: PanelContainer
var _quest_reward_label: Label
var _quest_done := false
var _playing := false
var _business_box: Control
var _quest_pulse := 0.0
var _dock: Array[Control] = []  # button column, bottom to top
var _upgrades_btn: Button
var _upgrades_dot: PanelContainer
var _boost_btn: Button
var _boost_label: Label
var _dock_labels: Array[Label] = []
var _boost_cd: Control
var _chips: HBoxContainer
var _boost_chip: PanelContainer
var _boost_chip_label: Label
var _streak_chip: PanelContainer
var _streak_chip_label: Label
var _settings_btn: Button
var _business_btn: Button
var _business_dot: PanelContainer
var _calendar: Control
var _month_label: Label
var _day_bar: UI.Bar
var _climate_chip: PanelContainer
var _climate_label: Label
var _climate_icon: TextureRect
var _ticket: OrderTicket
var _toasts: VBoxContainer
var _pointer: TextureRect
var _hint: Control
var _wiggle_t := 0.0
var _panel_open := false
var _banners: Array = []  # waiting announcements
var _banner_busy := false


func _ready() -> void:
	layer = 10
	# Panels pause the shop; the HUD keeps running.
	process_mode = Node.PROCESS_MODE_ALWAYS
	UI.Awning.main_color = Content.branch_theme(Game.branch)["awning"]
	root = Control.new()
	root.theme = UI.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	joystick = Joystick.new()
	root.add_child(joystick)
	_awning = UI.Awning.new()
	root.add_child(_awning)
	_build_level()
	_build_money()
	_build_calendar()
	_build_chips()
	_ticket = OrderTicket.new()
	root.add_child(_ticket)
	joystick.relay(_ticket, func(): order_go_requested.emit())
	_build_dock()
	_build_quest()
	_build_toasts()
	_build_pointer()
	fx_layer = _full_layer()
	modal_layer = _full_layer()
	top_layer = _full_layer()
	_shown_money = Game.money
	Game.money_changed.connect(_on_money_changed)
	Game.xp_changed.connect(func(_x, _n, _l): _refresh_level(true))
	Game.quest_changed.connect(_refresh_quest)
	Game.quest_completed.connect(func(_r): _refresh_quest())
	Game.toast.connect(show_toast)
	Game.settings_changed.connect(_on_settings_changed)
	Game.upgrades_changed.connect(_refresh_buttons)
	Game.streak_changed.connect(_on_streak)
	_refresh_level(false)
	_refresh_money_text()
	_refresh_quest()
	_refresh_buttons()
	root.resized.connect(layout)
	layout()


func _full_layer() -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(c)
	return c


## Places everything for the current screen size, safe area and playing hand.
func layout() -> void:
	var vs := root.get_viewport_rect().size
	_insets = UI.safe_insets(vs)
	_awning.position = Vector2.ZERO
	_awning.size = Vector2(vs.x, _insets.x + 78.0)
	_awning.queue_redraw()
	_top = _insets.x + 40.0
	_level_box.position = Vector2(20, _top)
	_money_pill.position = Vector2(vs.x - MARGIN - _money_pill.size.x, _top + 26)
	_calendar.position = Vector2(398, _top + 26)
	_ticket.position = Vector2(MARGIN, _top + 178)
	var left := Game.left_handed()
	var bottom := vs.y - _insets.y - 34.0
	var dock_x := MARGIN if left else vs.x - MARGIN - DOCK_W
	var y := bottom
	for c in _dock:
		if not c.visible:
			continue
		c.size = Vector2(DOCK_W, c.custom_minimum_size.y)
		y -= c.size.y
		c.position = Vector2(dock_x, y)
		y -= 14.0
	var room := vs.x - MARGIN * 2.0 - DOCK_W - 20.0
	_quest_card.custom_minimum_size = Vector2(minf(room, QUEST_MAX_W), QUEST_H)
	_quest_card.reset_size()
	_refresh_quest()
	_place_quest()
	_place_toasts()


## Lowest y the thumb area starts at (used by tests and by things that must stay clear of it).
func dock_top() -> float:
	return _dock[-1].position.y


func _bottom_edge() -> float:
	return root.get_viewport_rect().size.y - _insets.y - 34.0


## Hides or shows the whole HUD (title screen).
func set_visible_animated(on: bool) -> void:
	var tw: Tween = create_tween() if on else null
	var parts: Array = [_awning, _level_box, _money_pill, _quest_card, _chips]
	parts.append_array(_dock)
	_playing = on
	if on:
		_refresh_business()
	else:
		_calendar.visible = false
	for c in parts:
		var ctrl: Control = c
		ctrl.visible = on and (ctrl != _business_box or Game.biz.started())
		if on:
			ctrl.modulate.a = 0.0
			tw.parallel().tween_property(ctrl, "modulate:a", 1.0, 0.35)
	joystick.set_enabled(on)


# ---------------------------------------------------------------- level and XP

func _build_level() -> void:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	_level_box = box
	_xp_bar = UI.Bar.new()
	_xp_bar.position = Vector2(112, 52)
	_xp_bar.size = Vector2(270, 54)
	_xp_bar.fill_color = Color("7be05f")
	_xp_bar.back_color = Color(0.17, 0.11, 0.09, 0.62)
	box.add_child(_xp_bar)
	_xp_label = UI.label("", 32, Color.WHITE, 10, 800)
	_xp_label.position = Vector2(142, 52)
	_xp_label.size = Vector2(240, 54)
	_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(_xp_label)
	_level_star = UI.icon("star", 156, 220)
	_level_star.size = Vector2(156, 156)
	_level_star.pivot_offset = Vector2(78, 78)
	box.add_child(_level_star)
	_level_label = UI.label("1", 60, Color.WHITE, 16, 800)
	_level_label.size = Vector2(156, 156)
	_level_label.position = Vector2(0, 8)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(_level_label)


func _refresh_level(animate: bool) -> void:
	var need := Game.xp_needed()
	var ratio := float(Game.xp) / maxf(1.0, need)
	_level_label.text = str(Game.level)
	_xp_label.text = "%d/%d" % [Game.xp, need]
	if animate:
		var tw := _xp_bar.create_tween()
		tw.tween_property(_xp_bar, "ratio", ratio, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		UI.pop(_xp_label, 1.12, 0.25)
	else:
		_xp_bar.ratio = ratio


func pop_level() -> void:
	_level_star.pivot_offset = _level_star.size * 0.5
	var tw := _level_star.create_tween()
	tw.tween_property(_level_star, "scale", Vector2(1.4, 1.4), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_level_star, "rotation", TAU, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_level_star, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): _level_star.rotation = 0.0)


# ---------------------------------------------------------------- money

func _build_money() -> void:
	_money_pill = PanelContainer.new()
	var st := UI.box(Color(0.17, 0.11, 0.09, 0.62), 46)
	st.content_margin_left = 96
	st.content_margin_right = 34
	st.content_margin_top = 2
	st.content_margin_bottom = 2
	st.border_color = Color(1, 1, 1, 0.18)
	st.set_border_width_all(4)
	_money_pill.add_theme_stylebox_override("panel", st)
	_money_pill.custom_minimum_size = Vector2(330, 96)
	_money_pill.size = Vector2(360, 96)
	_money_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_money_pill)
	_money_label = UI.label("0", 62, Color.WHITE, 14, 800)
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_money_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_money_pill.add_child(_money_label)
	# The icon must not be laid out by the container, so it hangs on a plain holder.
	_money_icon = UI.icon("coin", 124, 192)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_money_pill.add_child(holder)
	_money_pill.move_child(holder, 0)
	holder.add_child(_money_icon)
	_money_icon.position = Vector2(-128, -14)


## Month and day between the level and the money. The bar turns red when bills are due.
func _build_calendar() -> void:
	_calendar = Control.new()
	_calendar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_calendar.visible = false
	root.add_child(_calendar)
	var plate := Panel.new()
	plate.add_theme_stylebox_override("panel", UI.box(Color(0.17, 0.11, 0.09, 0.62), 40, Color(1, 1, 1, 0.18), 0))
	plate.position = Vector2(30, 0)
	plate.size = Vector2(204, 96)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_calendar.add_child(plate)
	_day_bar = UI.Bar.new()
	_day_bar.position = Vector2(88, 58)
	_day_bar.size = Vector2(130, 22)
	_day_bar.back_color = Color(0, 0, 0, 0.35)
	_calendar.add_child(_day_bar)
	var ic := UI.icon("calendar", 92, 160)
	ic.size = Vector2(92, 92)
	_calendar.add_child(ic)
	_month_label = UI.label("", 36, Color.WHITE, 11, 800)
	_month_label.position = Vector2(90, 5)
	_calendar.add_child(_month_label)


## Calendar, slump/boom chip and the business button, all from the state of the business.
func _refresh_business() -> void:
	var biz: RefCounted = Game.biz
	var on: bool = _playing and biz.started()
	if _business_box.visible != on:
		_business_box.visible = on
		layout()
		if on:
			UI.pop(_business_btn, 1.3, 0.5)
	_calendar.visible = on
	if not on:
		return
	var near: bool = biz.day() >= City.WARN_DAY and biz.month > 1
	_day_bar.ratio = biz.clock / City.MONTH_SECONDS
	_day_bar.fill_color = Color("ff6b5e") if near else Color("ffb938")
	_month_label.text = "-" + UI.short_number(biz.bills_total()) if near else tr("MONTH_N") % biz.month
	_month_label.add_theme_color_override("font_color", Color("ff8f80") if near else Color.WHITE)
	_climate_chip.visible = biz.climate != "normal" or biz.debt > 0
	if _climate_chip.visible:
		var kind := "debt" if biz.debt > 0 else str(biz.climate)
		if _climate_chip.get_meta("kind", "") != kind:
			_climate_chip.set_meta("kind", kind)
			var color := Color("e8554a") if kind != "boom" else Color("3fae49")
			_climate_chip.add_theme_stylebox_override("panel", UI.chip_box(color, color.darkened(0.3)))
			_climate_icon.texture = Icons.tex("wallet" if kind == "debt" else City.CLIMATES[kind]["icon"], 80)
		_climate_label.text = "-" + UI.short_number(biz.debt) if kind == "debt" else tr("CLIMATE_" + kind.to_upper())
	var alert: bool = biz.unread or biz.debt > 0 or biz.has_slacker()
	if alert and not _business_dot.visible:
		_business_dot.pivot_offset = _business_dot.size * 0.5
		UI.pop(_business_dot, 1.5, 0.4)
	_business_dot.visible = alert


## Running bonuses under the money: the happy streak's tip and the income boost.
func _build_chips() -> void:
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", 12)
	_chips.alignment = BoxContainer.ALIGNMENT_END
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_chips)
	var st := UI.chip("heart", Color("ff7d95"), Color("d14763"))
	_streak_chip = st[0]
	_streak_chip_label = st[1]
	_chips.add_child(_streak_chip)
	var bo := UI.chip("bolt", Color("a978ff"), Color("7343cc"))
	_boost_chip = bo[0]
	_boost_chip_label = bo[1]
	_chips.add_child(_boost_chip)
	var cl := UI.chip("trend_down", Color("e8554a"), Color("a83228"))
	_climate_chip = cl[0]
	_climate_label = cl[1]
	_climate_icon = _climate_label.get_parent().get_child(0)
	_chips.add_child(_climate_chip)
	_streak_chip.visible = false
	_boost_chip.visible = false
	_climate_chip.visible = false


func _on_streak(value: int, _broke: bool) -> void:
	_streak_chip.visible = value >= 2
	if value >= 2:
		_streak_chip_label.text = tr("PERCENT") % roundi(Game.streak_bonus() * 100.0)
		UI.pop(_streak_chip, 1.2, 0.3)


func _on_money_changed(_value: int, delta: int) -> void:
	if delta < 0:
		_money_label.add_theme_color_override("font_color", Color("ff8a80"))
		get_tree().create_timer(0.25).timeout.connect(func(): _money_label.add_theme_color_override("font_color", Color.WHITE))


func _refresh_money_text() -> void:
	var v := roundi(_shown_money)
	_money_label.text = UI.short_number(v) if v >= 100000 else UI.grouped(v)


func money_icon_center() -> Vector2:
	return _money_icon.get_global_rect().get_center()


func bump_money() -> void:
	if _money_pop_t > 0.0:
		return
	_money_pop_t = 0.09
	UI.pop(_money_icon, 1.25, 0.25)


# ---------------------------------------------------------------- quest card

func _build_quest() -> void:
	_quest_card = PanelContainer.new()
	_quest_card.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_quest_card)
	joystick.relay(_quest_card, _on_quest_tapped)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_card.add_child(h)
	var ic_bg := PanelContainer.new()
	ic_bg.add_theme_stylebox_override("panel", UI.box(Color("fff0c2"), 50, Color("f0cf7a"), 6))
	ic_bg.custom_minimum_size = Vector2(100, 100)
	ic_bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_icon = UI.icon("star", 76, 128)
	ic_bg.add_child(_quest_icon)
	h.add_child(ic_bg)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_text = UI.text("", 36, UI.TEXT, 800)
	_quest_text.clip_text = true  # sized to fit in _refresh_quest
	v.add_child(_quest_text)
	_quest_sub = UI.text("QUEST_CLAIM", 32, Color.WHITE, 700)
	v.add_child(_quest_sub)
	_quest_bar_row = Control.new()
	_quest_bar_row.custom_minimum_size = Vector2(0, 36)
	_quest_bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_bar = UI.Bar.new()
	_quest_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quest_bar.fill_color = Color("ffb938")
	_quest_bar.back_color = Color("eadfcb")
	_quest_bar_row.add_child(_quest_bar)
	_quest_count = UI.label("", 28, Color.WHITE, 9, 800)
	_quest_count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quest_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quest_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_quest_bar_row.add_child(_quest_count)
	v.add_child(_quest_bar_row)
	h.add_child(v)
	_quest_reward = PanelContainer.new()
	_quest_reward.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_quest_reward.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_reward.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 2)
	rh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rh.add_child(UI.icon("coin", 54, 96))
	_quest_reward_label = UI.label("", 40, UI.GOLD, 12, 800)
	rh.add_child(_quest_reward_label)
	_quest_reward.add_child(rh)
	h.add_child(_quest_reward)
	_quest_card.resized.connect(_place_quest)


## Bottom of the screen, next to the button column.
func _place_quest() -> void:
	var w := root.get_viewport_rect().size.x
	var x := MARGIN + DOCK_W + 20.0 if Game.left_handed() else w - MARGIN - DOCK_W - 20.0 - _quest_card.size.x
	_quest_card.position = Vector2(x, _bottom_edge() - _quest_card.size.y)
	_quest_card.pivot_offset = _quest_card.size * 0.5


func _quest_style(done: bool) -> StyleBoxFlat:
	var st := UI.box(Color("5fd453"), 40, Color("37a02f"), 11) if done else UI.box(UI.PAPER, 40, Color("e2cfa8"), 11)
	st.content_margin_left = 18
	st.content_margin_right = 24
	st.content_margin_top = 10
	st.content_margin_bottom = 18
	st.shadow_color = Color(0, 0, 0, 0.22)
	st.shadow_size = 12
	st.shadow_offset = Vector2(0, 6)
	return st


func quest_text_for(q: Dictionary) -> String:
	if q.is_empty():
		return ""
	var key: String = q["text"]
	var p: String = q.get("product", "")
	var goal := int(q["goal"])
	match key:
		"Q_SELL", "Q_HARVEST":
			return tr(key) % [goal, tr("PL_" + p.to_upper())]
		"Q_SERVE", "Q_EARN", "Q_ORDER", "Q_DELIVERY":
			return tr(key) % goal
	return tr(key)


func quest_icon_for(q: Dictionary) -> Texture2D:
	var p: String = q.get("product", "")
	if p != "":
		return Icons.item_tex(p)
	match q.get("type", ""):
		"serve":
			return Icons.tex("cart", 128)
		"earn":
			return Icons.tex("coins", 128)
		"collect":
			return Icons.tex("cash", 128)
		"upgrade":
			return Icons.tex("arrow_up", 128)
		"vip":
			return Icons.tex("crown", 128)
		"order":
			return Icons.item_tex("scooter")
		"delivery":
			return Icons.item_tex("truck_loaded")
		"unlock":
			return Icons.tex("lock", 128)
	return Icons.tex("star", 128)


func _refresh_quest() -> void:
	var q: Dictionary = Game.quest
	if q.is_empty():
		_quest_card.visible = false
		return
	var done := Game.quest_complete()
	var was_done := _quest_done
	_quest_done = done
	_quest_card.add_theme_stylebox_override("panel", _quest_style(done))
	_quest_icon.texture = Icons.tex("check", 128) if done else quest_icon_for(q)
	if done:
		_quest_text.text = tr("QUEST_DONE")
		_quest_text.add_theme_color_override("font_color", Color.WHITE)
		_quest_text.add_theme_constant_override("outline_size", 10)
		_quest_text.add_theme_color_override("font_outline_color", UI.INK)
	else:
		_quest_text.text = quest_text_for(q)
		_quest_text.add_theme_color_override("font_color", UI.TEXT)
		_quest_text.add_theme_constant_override("outline_size", 0)
	_quest_sub.visible = done
	_quest_bar_row.visible = not done
	var goal := maxi(1, int(q["goal"]))
	var prog := int(q["progress"])
	_quest_count.text = "%s/%s" % [UI.short_number(prog), UI.short_number(goal)]
	var tw := _quest_bar.create_tween()
	tw.tween_property(_quest_bar, "ratio", float(prog) / goal, 0.25)
	var reward := int(q.get("reward", 0))
	_quest_reward.visible = reward > 0
	_quest_reward_label.text = "+" + UI.short_number(reward)
	# Long (mostly Turkish) texts shrink to stay on one line.
	var room := _quest_card.custom_minimum_size.x - QUEST_FIXED_W
	if reward > 0:
		room -= _quest_reward.get_combined_minimum_size().x
	_quest_text.add_theme_font_size_override("font_size", _fit_font_size(_quest_text.text, 40, room, 800))
	_quest_card.visible = main == null or main.playing
	if done and not was_done:
		UI.pop(_quest_card, 1.1, 0.35)
		Sfx.play("sparkle", 1.2, -4.0)
	elif prog > 0 and not done:
		UI.pop(_quest_count, 1.25, 0.2)


## Slides the new card in from below, where the thumb just tapped the old one.
func quest_swap_anim() -> void:
	var y := _bottom_edge() - _quest_card.size.y
	_quest_card.position.y = root.get_viewport_rect().size.y + 20.0
	var tw := _quest_card.create_tween()
	tw.tween_property(_quest_card, "position:y", y, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_place_quest)


func quest_card_center() -> Vector2:
	return _quest_card.get_global_rect().get_center()


func _on_quest_tapped() -> void:
	if Game.quest_complete():
		quest_claim_requested.emit()
	else:
		UI.pop(_quest_card, 1.04, 0.2)
		quest_go_requested.emit()


# ---------------------------------------------------------------- button column

func _dock_button(icon_name: String, color_name: String, diameter: int, label_key: String) -> Button:
	var box := Control.new()
	box.custom_minimum_size = Vector2(DOCK_W, diameter + (30 if label_key != "" else 0))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	var b := UI.round_button(icon_name, color_name, diameter)
	b.position = Vector2((DOCK_W - diameter) * 0.5, 0)
	b.size = Vector2(diameter, diameter)
	box.add_child(b)
	joystick.relay(b)
	if label_key != "":
		var l := UI.label(label_key, 30, Color.WHITE, 11, 800)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.size = Vector2(DOCK_LABEL_W, 40)
		l.position = Vector2((DOCK_W - DOCK_LABEL_W) * 0.5, diameter - 12)
		box.add_child(l)
		_dock_labels.append(l)
		_fit_dock_label(l)
	_dock.append(box)
	return b


## Shrinks a button caption so it never runs off the edge of the screen.
func _fit_dock_label(l: Label) -> void:
	l.add_theme_font_size_override("font_size", _fit_font_size(tr(l.text), 30, DOCK_LABEL_W, 800))


func _build_dock() -> void:
	_upgrades_btn = _dock_button("arrow_up", "orange", 152, "UPGRADES_BTN")
	_upgrades_btn.pressed.connect(open_upgrades)
	_upgrades_dot = _alert_dot(_upgrades_btn, Vector2(106, -4))
	_business_btn = _dock_button("store", "blue", 132, "BUSINESS_BTN")
	_business_btn.pressed.connect(open_business)
	_business_dot = _alert_dot(_business_btn, Vector2(90, -4))
	_business_dot.visible = false
	_business_box = _dock[-1]
	_business_box.visible = false
	_boost_btn = _dock_button("bolt", "purple", 132, "BOOST")
	_boost_label = _dock_labels[-1]
	_boost_btn.pressed.connect(_on_boost_pressed)
	_boost_cd = CooldownPie.new()
	_boost_cd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boost_btn.add_child(_boost_cd)
	_settings_btn = _dock_button("gear", "white", 104, "")
	_settings_btn.pressed.connect(open_settings)


## Red "!" on the corner of a button that has something new.
func _alert_dot(b: Button, pos: Vector2) -> PanelContainer:
	var dot := PanelContainer.new()
	var st := UI.box(Color("ff4d4d"), 24)
	st.border_color = Color.WHITE
	st.set_border_width_all(5)
	dot.add_theme_stylebox_override("panel", st)
	dot.custom_minimum_size = Vector2(48, 48)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ex := UI.label("!", 34, Color.WHITE, 8, 800)
	ex.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ex.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dot.add_child(ex)
	b.add_child(dot)
	dot.position = pos
	return dot


func _refresh_buttons() -> void:
	var show := Game.any_upgrade_affordable() or Game.can_open_branch()
	if show and not _upgrades_dot.visible:
		_upgrades_dot.visible = true
		_upgrades_dot.pivot_offset = _upgrades_dot.size * 0.5
		UI.pop(_upgrades_dot, 1.5, 0.4)
	_upgrades_dot.visible = show


func _on_boost_pressed() -> void:
	if Game.boost_active():
		show_toast(tr("BOOST_ACTIVE"), "bolt")
		return
	if not Game.boost_ready():
		show_toast(tr("READY_IN") % UI.time_text(Game.boost_ready_at - Game.now()), "clock")
		return
	# The first time a card explains the boost; after that one tap is enough.
	if int(Game.stats.get("boosts", 0)) > 0:
		_start_boost()
		return
	var p := Panels.InfoPanel.new()
	p.title_key = "BOOST_TITLE"
	p.title_color = Color("c9a6ff")
	p.hero_icon = "bolt"
	p.lines = [tr("BOOST_DESC")]
	p.closable = true
	p.buttons = [["ACTIVATE", "purple", "play", func(_b): _start_boost()]]
	open_panel(p)


func _start_boost() -> void:
	if Game.activate_boost():
		Sfx.play("levelup", 1.3, -3.0)
		if main:
			main.on_boost_started()


# ---------------------------------------------------------------- toasts, hints and pointer

func _build_toasts() -> void:
	_toasts = VBoxContainer.new()
	_toasts.add_theme_constant_override("separation", 12)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.alignment = BoxContainer.ALIGNMENT_BEGIN
	root.add_child(_toasts)


## Below the top bar; next to the order slip while there is one.
func _place_toasts() -> void:
	var w := root.get_viewport_rect().size.x
	var x := MARGIN + OrderTicket.WIDTH + 14.0 if _ticket.visible else MARGIN
	_toasts.position = Vector2(x, _top + 212)
	_toasts.size = Vector2(w - x - MARGIN, 400)


func show_toast(text: String, icon_name: String = "") -> void:
	for t in _toasts.get_children():
		if t.get_meta("text") == text and not t.is_queued_for_deletion():
			return  # it is already being said
	_place_toasts()
	var pill := PanelContainer.new()
	pill.set_meta("text", text)
	var st := UI.box(Color(0.17, 0.11, 0.09, 0.78), 40)
	st.content_margin_left = 24
	st.content_margin_right = 30
	st.content_margin_top = 8
	st.content_margin_bottom = 12
	pill.add_theme_stylebox_override("panel", st)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	if icon_name != "":
		h.add_child(UI.icon(icon_name, 56, 96))
	var l := UI.label(text, _fit_font_size(text, 36, _toasts.size.x - 150.0, 700), Color.WHITE, 10, 700)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(l)
	pill.add_child(h)
	_toasts.add_child(pill)
	while _toasts.get_child_count() > 3:
		# Taken out at once: queue_free alone keeps the child count, and the loop, going.
		var oldest := _toasts.get_child(0)
		_toasts.remove_child(oldest)
		oldest.queue_free()
	pill.modulate.a = 0.0
	pill.scale = Vector2(0.7, 0.7)
	pill.resized.connect(func(): pill.pivot_offset = pill.size * 0.5)
	var tw := pill.create_tween()
	tw.tween_property(pill, "modulate:a", 1.0, 0.15)
	tw.parallel().tween_property(pill, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.4)
	tw.tween_property(pill, "modulate:a", 0.0, 0.3)
	tw.tween_callback(pill.queue_free)


## Big centered announcement (level up, rush hour, boosts) with an optional subtitle and icon.
## `badge` is drawn on the icon, e.g. the new level on a star. Announcements wait for each other.
func banner(text: String, color_name: String = "orange", subtitle: String = "", icon_name: String = "", badge: String = "") -> void:
	_banners.append([text, color_name, subtitle, icon_name, badge])
	if not _banner_busy:
		_next_banner()


func _next_banner() -> void:
	_banner_busy = not _banners.is_empty()
	if not _banner_busy:
		return
	var b: Array = _banners.pop_front()
	var c: Array = UI.COLORS[b[1]]
	var vs := root.get_viewport_rect().size
	var inner := vs.x - 140.0 - 112.0 - (160.0 if b[3] != "" else 0.0)
	var p := PanelContainer.new()
	var st := UI.box(c[0], 34, c[1], 12)
	st.content_margin_left = 56 if b[3] == "" else 24
	st.content_margin_right = 56
	st.content_margin_top = 10
	st.content_margin_bottom = 24
	st.shadow_color = Color(0, 0, 0, 0.3)
	st.shadow_size = 18
	p.add_theme_stylebox_override("panel", st)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(row)
	if b[3] != "":
		var ic := UI.icon(b[3], 144, 220)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
		if b[4] != "":
			var num := UI.label(b[4], 58, Color.WHITE, 16, 800)
			num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			num.size = Vector2(144, 144)
			num.position = Vector2(0, 8)
			ic.add_child(num)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -8)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var l := UI.label(b[0], _fit_font_size(tr(b[0]), 86, inner, 800), Color.WHITE, 20, 800)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	if b[2] != "":
		var sub := UI.label(b[2], _fit_font_size(tr(b[2]), 44, inner, 700), Color.WHITE, 14, 700)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(sub)
	fx_layer.add_child(p)
	p.reset_size()
	p.position = Vector2((vs.x - p.size.x) * 0.5, vs.y * 0.27)
	p.pivot_offset = p.size * 0.5
	p.rotation = -0.04
	p.scale = Vector2(0.2, 0.2)
	var tw := p.create_tween()
	tw.tween_property(p, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.8)
	tw.tween_property(p, "scale", Vector2(1.1, 0.0), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		p.queue_free()
		_next_banner()
	)


## Celebrates a level without stopping the game: nobody has to let go of the joystick.
func show_level_up(level: int, reward: int, news: String) -> void:
	var sub := news if news != "" else tr("LEVEL_N") % level
	banner("LEVEL_UP", "blue", sub, "star", str(level))
	pop_level()
	var vs := root.get_viewport_rect().size
	fly_coins(Vector2(vs.x * 0.5, vs.y * 0.32), clampi(reward / 12, 6, 12))


## Largest font size (stepping down from `size`) at which `text` fits in `max_w` pixels.
func _fit_font_size(text: String, size: int, max_w: float, weight: int) -> int:
	var f: Font = UI.font(weight)
	var s := size
	while s > 26 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > max_w:
		s -= 2
	return s


func show_move_hint() -> void:
	if _hint:
		return
	_hint = Control.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vs := root.get_viewport_rect().size
	_hint.position = Vector2(vs.x * 0.5, vs.y * 0.66)
	root.add_child(_hint)
	root.move_child(_hint, fx_layer.get_index())
	var hand := UI.icon("hand", 150, 192)
	hand.position = Vector2(-75, -40)
	_hint.add_child(hand)
	var l := UI.label("HINT_MOVE", 44, Color.WHITE, 14, 800)
	l.size = Vector2(900, 70)
	l.position = Vector2(-450, 124)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_child(l)
	var l2 := UI.label("HINT_TAP", 36, Color.WHITE, 12, 700)
	l2.size = Vector2(900, 60)
	l2.position = Vector2(-450, 182)
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_child(l2)
	var tw := hand.create_tween().set_loops()
	tw.tween_property(hand, "position", Vector2(-75 + 110, -40), 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(hand, "position", Vector2(-75 - 110, -40), 1.2).set_trans(Tween.TRANS_SINE)
	tw.tween_property(hand, "position", Vector2(-75, -40), 0.6).set_trans(Tween.TRANS_SINE)


func hide_move_hint() -> void:
	if _hint:
		var h := _hint
		_hint = null
		var tw := h.create_tween()
		tw.tween_property(h, "modulate:a", 0.0, 0.3)
		tw.tween_callback(h.queue_free)


func _build_pointer() -> void:
	_pointer = UI.icon("pointer", 110, 160)
	_pointer.pivot_offset = Vector2(55, 55)
	_pointer.visible = false
	root.add_child(_pointer)


## Shows an arrow at the edge of the free screen area when the guide target is outside of it.
func update_pointer(cam: Camera3D, target) -> void:
	if target == null or cam == null or _panel_open:
		_pointer.visible = false
		return
	var vs := root.get_viewport_rect().size
	var sp := cam.unproject_position(target)
	var margin := 90.0
	var r := Rect2(margin, _top + 200, vs.x - margin * 2, _bottom_edge() - QUEST_H - 80.0 - (_top + 200))
	if r.has_point(sp):
		_pointer.visible = false
		return
	# Keep clear of the button column as well.
	r.size.x -= DOCK_W
	if Game.left_handed():
		r.position.x += DOCK_W
	var c := r.get_center()
	var d := sp - c
	var t := 1.0
	if absf(d.x) > 0.001:
		t = minf(t, (r.size.x * 0.5) / absf(d.x))
	if absf(d.y) > 0.001:
		t = minf(t, (r.size.y * 0.5) / absf(d.y))
	var edge := c + d * t
	var bounce := sin(Time.get_ticks_msec() / 130.0) * 10.0
	var dir := d.normalized()
	_pointer.visible = true
	_pointer.position = edge - Vector2(55, 55) + dir * bounce
	_pointer.rotation = d.angle()


# ---------------------------------------------------------------- coin flights

## Coins fly from a screen position into the money counter.
func fly_coins(from: Vector2, count: int) -> void:
	var to := money_icon_center()
	for i in count:
		var c := TextureRect.new()
		c.texture = Icons.tex("coin", 96)
		c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c.size = Vector2(64, 64)
		c.pivot_offset = Vector2(32, 32)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_layer.add_child(c)
		var start := from + Vector2(randf_range(-40, 40), randf_range(-40, 40))
		var ctrl := start.lerp(to, 0.35) + Vector2(randf_range(-260, 160), randf_range(-160, 120))
		c.position = start - c.size * 0.5
		c.scale = Vector2(0.3, 0.3)
		var tw := c.create_tween()
		tw.tween_interval(i * 0.05)
		tw.tween_property(c, "scale", Vector2(1.15, 1.15), 0.12)
		tw.tween_method(func(t: float):
			var a := start.lerp(ctrl, t)
			var b := ctrl.lerp(to, t)
			c.position = a.lerp(b, t) - c.size * 0.5
			c.scale = Vector2.ONE * lerpf(1.15, 0.75, t)
		, 0.0, 1.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func():
			c.queue_free()
			bump_money()
			Sfx.play("coin", randf_range(1.2, 1.4), -10.0)
		)


# ---------------------------------------------------------------- panels

func open_panel(p: Control) -> void:
	for c in modal_layer.get_children():
		c.queue_free()
	modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(p)
	_panel_open = true
	joystick.set_enabled(false)
	if main:
		main.set_input_blocked(true)
	p.closed.connect(func():
		_panel_open = modal_layer.get_child_count() > 1
		if not _panel_open:
			modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			joystick.set_enabled(true)
			if main:
				main.set_input_blocked(false)
	)


func panel_open() -> bool:
	return _panel_open


func open_upgrades() -> void:
	open_panel(Panels.UpgradesPanel.new())


func open_business(tab := "") -> void:
	var p := BusinessPanel.new()
	var biz: RefCounted = Game.biz
	p.tab = tab if tab != "" else ("team" if biz.has_slacker() and not biz.unread else "books")
	open_panel(p)


func open_settings() -> void:
	open_panel(Panels.SettingsPanel.new())


func _on_settings_changed() -> void:
	_refresh_quest()
	for l in _dock_labels:
		_fit_dock_label(l)
	layout()


## Closes the open panel, if it may be closed. Returns whether a panel was open.
func close_top_panel() -> bool:
	for c in modal_layer.get_children():
		if c.has_method("close") and not c.is_queued_for_deletion():
			if c.closable:
				c.close()
			return true
	return false


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	_money_pop_t = maxf(0.0, _money_pop_t - delta)
	var target := float(Game.money)
	if absf(target - _shown_money) > 0.5:
		var step := maxf(absf(target - _shown_money) * minf(1.0, delta * 9.0), 1.0)
		_shown_money = move_toward(_shown_money, target, step)
		_refresh_money_text()
	elif _shown_money != target:
		_shown_money = target
		_refresh_money_text()
	var vs := root.get_viewport_rect().size
	_money_pill.position.x = vs.x - MARGIN - _money_pill.size.x
	_boost_chip.visible = Game.boost_active()
	if _boost_chip.visible:
		_boost_chip_label.text = "2x  " + UI.time_text(Game.boost_until - Game.now())
	_chips.reset_size()
	_chips.position = Vector2(vs.x - MARGIN - _chips.size.x, _money_pill.position.y + _money_pill.size.y + 12)
	# Boost button state.
	var ready := Game.boost_ready()
	var cd: CooldownPie = _boost_cd
	if Game.boost_active():
		cd.ratio = 0.0
		_boost_label.text = UI.time_text(Game.boost_until - Game.now())
	elif not ready:
		cd.ratio = clampf((Game.boost_ready_at - Game.now()) / (Game.BOOST_COOLDOWN - Game.BOOST_DURATION), 0.0, 1.0)
		_boost_label.text = UI.time_text(Game.boost_ready_at - Game.now())
	else:
		cd.ratio = 0.0
		_boost_label.text = tr("BOOST")
	# Attention wiggles.
	_wiggle_t += delta
	if _wiggle_t > 3.5:
		_wiggle_t = 0.0
		if ready and not Game.boost_active():
			_wiggle(_boost_btn)
		if _upgrades_dot.visible:
			_wiggle(_upgrades_btn)
	if _quest_done:
		_quest_pulse += delta
		var s := 1.0 + sin(_quest_pulse * 6.0) * 0.025
		_quest_card.scale = Vector2(s, s)
	elif _quest_card.scale != Vector2.ONE and _quest_pulse > 0.0:
		_quest_pulse = 0.0
		_quest_card.scale = Vector2.ONE
	if Engine.get_process_frames() % 15 == 0 and not _panel_open:
		_refresh_buttons()
		_refresh_business()


func _wiggle(c: Control) -> void:
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.tween_property(c, "rotation", 0.18, 0.07)
	tw.tween_property(c, "rotation", -0.18, 0.1)
	tw.tween_property(c, "rotation", 0.1, 0.08)
	tw.tween_property(c, "rotation", 0.0, 0.08)


## Dark pie drawn over the boost button while it recharges.
class CooldownPie extends Control:
	var ratio := 0.0:
		set(v):
			if absf(v - ratio) > 0.002 or (v == 0.0) != (ratio == 0.0):
				ratio = v
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if ratio <= 0.0:
			return
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		var pts := PackedVector2Array([c])
		var steps := 40
		for i in steps + 1:
			var a := -PI / 2 + TAU * ratio * float(i) / steps
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, Color(0.1, 0.05, 0.15, 0.55))
