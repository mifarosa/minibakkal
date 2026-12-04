extends CanvasLayer
## In-game HUD: level and XP, money, the quest card, side buttons, toasts, the guide pointer,
## coin flights and popup panels.

const UI := preload("res://scripts/ui/ui_kit.gd")
const Icons := preload("res://scripts/ui/icons.gd")
const Content := preload("res://scripts/data/content.gd")
const Joystick := preload("res://scripts/ui/joystick.gd")
const Panels := preload("res://scripts/ui/panels.gd")
const SIDE_LABEL_W := 176.0  # widest side button caption that stays on screen
const QUEST_TEXT_W := 420.0  # room for the quest text next to the icon and reward

signal quest_claim_requested

var main: Node
var root: Control
var joystick: Joystick
var fx_layer: Control
var modal_layer: Control
var top_layer: Control  # above panels: coin flights

var _top := 0.0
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
var _quest_bar: UI.Bar
var _quest_count: Label
var _quest_reward: HBoxContainer
var _quest_reward_label: Label
var _quest_done := false
var _quest_pulse := 0.0
var _upgrades_btn: Button
var _upgrades_dot: PanelContainer
var _boost_btn: Button
var _boost_label: Label
var _side_labels: Array[Label] = []
var _boost_cd: Control
var _boost_chip: PanelContainer
var _boost_chip_label: Label
var _settings_btn: Button
var _toasts: VBoxContainer
var _pointer: TextureRect
var _pointer_icon: TextureRect
var _hint: Control
var _wiggle_t := 0.0
var _panel_open := false


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.theme = UI.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_top = _safe_top() + 26.0
	joystick = Joystick.new()
	root.add_child(joystick)
	_build_level()
	_build_money()
	_build_quest()
	_build_side_buttons()
	_build_toasts()
	_build_pointer()
	fx_layer = Control.new()
	fx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fx_layer)
	modal_layer = Control.new()
	modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(modal_layer)
	top_layer = Control.new()
	top_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_layer)
	_shown_money = Game.money
	Game.money_changed.connect(_on_money_changed)
	Game.xp_changed.connect(func(_x, _n, _l): _refresh_level(true))
	Game.quest_changed.connect(_refresh_quest)
	Game.quest_completed.connect(func(_r): _refresh_quest())
	Game.toast.connect(show_toast)
	Game.settings_changed.connect(_on_settings_changed)
	Game.upgrades_changed.connect(_refresh_buttons)
	_refresh_level(false)
	_refresh_money_text()
	_refresh_quest()
	_refresh_buttons()


func _safe_top() -> float:
	var safe := DisplayServer.get_display_safe_area()
	var screen := DisplayServer.screen_get_size()
	if screen.y <= 0 or safe.size.y <= 0:
		return 0.0
	var vp := root.get_viewport_rect().size
	return maxf(0.0, float(safe.position.y) * vp.y / float(screen.y))


## Hides or shows the whole HUD (title screen).
func set_visible_animated(on: bool) -> void:
	var tw: Tween = create_tween() if on else null
	for c in [_money_pill, _quest_card, _level_star.get_parent(), _upgrades_btn.get_parent(), _boost_btn.get_parent(), _settings_btn]:
		var ctrl: Control = c
		if on:
			ctrl.visible = true
			ctrl.modulate.a = 0.0
			tw.parallel().tween_property(ctrl, "modulate:a", 1.0, 0.35)
		else:
			ctrl.visible = false
	joystick.set_enabled(on)


# ---------------------------------------------------------------- level and XP

func _build_level() -> void:
	var box := Control.new()
	box.position = Vector2(22, _top - 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	var bar_bg := PanelContainer.new()
	box.add_child(bar_bg)
	_xp_bar = UI.Bar.new()
	_xp_bar.position = Vector2(118, 50)
	_xp_bar.size = Vector2(290, 54)
	_xp_bar.fill_color = Color("7be05f")
	box.add_child(_xp_bar)
	bar_bg.queue_free()
	_xp_label = UI.label("", 32, Color.WHITE, 10, 800)
	_xp_label.position = Vector2(150, 50)
	_xp_label.size = Vector2(258, 54)
	_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(_xp_label)
	_level_star = UI.icon("star", 156, 220)
	_level_star.position = Vector2(0, 0)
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
	_money_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_money_pill.position = Vector2(root.get_viewport_rect().size.x - 26 - 360, _top + 22)
	_money_pill.size = Vector2(360, 96)
	_money_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_money_pill)
	_money_label = UI.label("0", 62, Color.WHITE, 14, 800)
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_money_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_money_pill.add_child(_money_label)
	_money_icon = UI.icon("coin", 124, 192)
	_money_icon.position = Vector2(-36, -14)
	_money_pill.add_child(_money_icon)
	_money_icon.top_level = false
	# The icon must not be laid out by the container: keep it as a free child.
	_money_pill.remove_child(_money_icon)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_money_pill.add_child(holder)
	_money_pill.move_child(holder, 0)
	holder.add_child(_money_icon)
	_money_icon.position = Vector2(-128, -14)
	_boost_chip = PanelContainer.new()
	var bst := UI.box(Color("a978ff"), 34, Color("7343cc"), 7)
	bst.content_margin_left = 18
	bst.content_margin_right = 24
	bst.content_margin_top = 2
	bst.content_margin_bottom = 6
	_boost_chip.add_theme_stylebox_override("panel", bst)
	_boost_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.add_child(UI.icon("bolt", 52, 80))
	_boost_chip_label = UI.label("", 38, Color.WHITE, 10, 800)
	h.add_child(_boost_chip_label)
	_boost_chip.add_child(h)
	_boost_chip.visible = false
	root.add_child(_boost_chip)


func _on_money_changed(_value: int, delta: int) -> void:
	if delta < 0:
		_money_label.add_theme_color_override("font_color", Color("ff8a80"))
		get_tree().create_timer(0.25).timeout.connect(func(): _money_label.add_theme_color_override("font_color", Color.WHITE))


func _refresh_money_text() -> void:
	var v := roundi(_shown_money)
	_money_label.text = UI.short_number(v) if v >= 100000 else _group(v)


static func _group(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out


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
	_quest_card.custom_minimum_size = Vector2(700, 0)
	_quest_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_quest_card.gui_input.connect(_on_quest_input)
	root.add_child(_quest_card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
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
	v.add_theme_constant_override("separation", 6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_text = UI.text("", 36, UI.TEXT, 800)
	_quest_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_text.custom_minimum_size = Vector2(380, 0)
	v.add_child(_quest_text)
	var bar_row := Control.new()
	bar_row.custom_minimum_size = Vector2(0, 38)
	bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_bar = UI.Bar.new()
	_quest_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quest_bar.fill_color = Color("ffb938")
	_quest_bar.back_color = Color("eadfcb")
	bar_row.add_child(_quest_bar)
	_quest_count = UI.label("", 28, Color.WHITE, 9, 800)
	_quest_count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quest_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quest_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar_row.add_child(_quest_count)
	v.add_child(bar_row)
	h.add_child(v)
	_quest_reward = HBoxContainer.new()
	_quest_reward.add_theme_constant_override("separation", 2)
	_quest_reward.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_reward.add_child(UI.icon("coin", 58, 96))
	_quest_reward_label = UI.label("", 40, Color("ffc22e"), 12, 800)
	_quest_reward.add_child(_quest_reward_label)
	h.add_child(_quest_reward)
	_quest_card.resized.connect(_place_quest)
	_place_quest()


func _place_quest() -> void:
	var w := root.get_viewport_rect().size.x
	_quest_card.position = Vector2((w - _quest_card.size.x) * 0.5, _top + 196)
	_quest_card.pivot_offset = _quest_card.size * 0.5


func _quest_style(done: bool) -> StyleBoxFlat:
	var st: StyleBoxFlat
	if done:
		st = UI.box(Color("5fd453"), 40, Color("37a02f"), 11)
	else:
		st = UI.box(UI.PAPER, 40, Color("e2cfa8"), 11)
	st.content_margin_left = 18
	st.content_margin_right = 26
	st.content_margin_top = 14
	st.content_margin_bottom = 16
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
		"Q_SERVE", "Q_EARN":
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
	# Long (mostly Turkish) texts shrink a little to stay on one line before they wrap.
	_quest_text.add_theme_font_size_override("font_size", _fit_font_size(_quest_text.text, 36, QUEST_TEXT_W, 800))
	var goal := maxi(1, int(q["goal"]))
	var prog := int(q["progress"])
	_quest_count.text = "%s/%s" % [UI.short_number(prog), UI.short_number(goal)]
	var tw := _quest_bar.create_tween()
	tw.tween_property(_quest_bar, "ratio", float(prog) / goal, 0.25)
	_quest_bar.fill_color = Color("ffffff") if done else Color("ffb938")
	_quest_bar.back_color = Color(0, 0, 0, 0.2) if done else Color("eadfcb")
	var reward := int(q.get("reward", 0))
	_quest_reward.visible = reward > 0
	_quest_reward_label.text = "+" + UI.short_number(reward)
	_quest_card.visible = true
	if done and not was_done:
		UI.pop(_quest_card, 1.1, 0.35)
		Sfx.play("sparkle", 1.2, -4.0)
	elif prog > 0 and not done:
		UI.pop(_quest_count, 1.25, 0.2)


## Slides the old card out and the new one in.
func quest_swap_anim() -> void:
	var w := root.get_viewport_rect().size.x
	var y := _quest_card.position.y
	_quest_card.position.x = w + 20.0
	var tw := _quest_card.create_tween()
	tw.tween_property(_quest_card, "position:x", (w - _quest_card.size.x) * 0.5, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_quest_card.position.y = y


func quest_card_center() -> Vector2:
	return _quest_card.get_global_rect().get_center()


func _on_quest_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if Game.quest_complete():
			quest_claim_requested.emit()
		else:
			UI.pop(_quest_card, 1.04, 0.2)


# ---------------------------------------------------------------- side buttons

func _side_button(icon_name: String, color_name: String, label_key: String, y: float) -> Array:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -6)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b := UI.round_button(icon_name, color_name, 136)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(b)
	var l := UI.label(label_key, 30, Color.WHITE, 10, 800)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	_side_labels.append(l)
	_fit_side_label(l)
	box.position = Vector2(root.get_viewport_rect().size.x - 22 - 156, y)
	box.size = Vector2(156, 190)
	root.add_child(box)
	return [b, l]


## Shrinks a side button caption so it never runs off the right edge of the screen.
func _fit_side_label(l: Label) -> void:
	l.add_theme_font_size_override("font_size", _fit_font_size(tr(l.text), 30, SIDE_LABEL_W, 800))


func _build_side_buttons() -> void:
	var up := _side_button("arrow_up", "orange", "UPGRADES_BTN", _top + 420)
	_upgrades_btn = up[0]
	_upgrades_btn.pressed.connect(open_upgrades)
	_upgrades_dot = PanelContainer.new()
	var dst := UI.box(Color("ff4d4d"), 24)
	dst.border_color = Color.WHITE
	dst.set_border_width_all(5)
	_upgrades_dot.add_theme_stylebox_override("panel", dst)
	_upgrades_dot.custom_minimum_size = Vector2(48, 48)
	_upgrades_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ex := UI.label("!", 34, Color.WHITE, 8, 800)
	ex.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ex.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_upgrades_dot.add_child(ex)
	_upgrades_btn.add_child(_upgrades_dot)
	_upgrades_dot.position = Vector2(92, -6)
	var bo := _side_button("bolt", "purple", "BOOST", _top + 640)
	_boost_btn = bo[0]
	_boost_label = bo[1]
	_boost_btn.pressed.connect(_on_boost_pressed)
	_boost_cd = CooldownPie.new()
	_boost_cd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boost_btn.add_child(_boost_cd)
	_settings_btn = UI.round_button("gear", "white", 96)
	_settings_btn.position = Vector2(46, _top + 168)
	_settings_btn.size = Vector2(96, 96)
	_settings_btn.pressed.connect(open_settings)
	root.add_child(_settings_btn)


func _refresh_buttons() -> void:
	var show := Game.any_upgrade_affordable()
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
	var p := Panels.InfoPanel.new()
	p.title_key = "BOOST_TITLE"
	p.title_color = Color("c9a6ff")
	p.hero_icon = "bolt"
	p.lines = [tr("BOOST_DESC")]
	p.closable = true
	p.buttons = [["ACTIVATE", "purple", "play", func(_b):
		if Game.activate_boost():
			Sfx.play("levelup", 1.3, -3.0)
			if main:
				main.on_boost_started()
	]]
	open_panel(p)


# ---------------------------------------------------------------- toasts, hints and pointer

func _build_toasts() -> void:
	_toasts = VBoxContainer.new()
	_toasts.add_theme_constant_override("separation", 12)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.alignment = BoxContainer.ALIGNMENT_BEGIN
	_toasts.position = Vector2(170, _top + 360)
	_toasts.size = Vector2(root.get_viewport_rect().size.x - 340, 400)
	root.add_child(_toasts)


func show_toast(text: String, icon_name: String = "") -> void:
	var pill := PanelContainer.new()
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
	var l := UI.label(text, 36, Color.WHITE, 10, 700)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(l)
	pill.add_child(h)
	_toasts.add_child(pill)
	while _toasts.get_child_count() > 3:
		_toasts.get_child(0).queue_free()
	pill.modulate.a = 0.0
	pill.scale = Vector2(0.7, 0.7)
	pill.resized.connect(func(): pill.pivot_offset = pill.size * 0.5)
	var tw := pill.create_tween()
	tw.tween_property(pill, "modulate:a", 1.0, 0.15)
	tw.parallel().tween_property(pill, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.4)
	tw.tween_property(pill, "modulate:a", 0.0, 0.3)
	tw.tween_callback(pill.queue_free)


## Big centered announcement (rush hour, boosts, new features) with an optional smaller subtitle.
func banner(text: String, color_name: String = "orange", subtitle: String = "") -> void:
	var c: Array = UI.COLORS[color_name]
	var vs := root.get_viewport_rect().size
	var inner := vs.x - 140.0 - 112.0
	var p := PanelContainer.new()
	var st := UI.box(c[0], 34, c[1], 12)
	st.content_margin_left = 56
	st.content_margin_right = 56
	st.content_margin_top = 10
	st.content_margin_bottom = 24
	st.shadow_color = Color(0, 0, 0, 0.3)
	st.shadow_size = 18
	p.add_theme_stylebox_override("panel", st)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(col)
	var l := UI.label(text, _fit_font_size(tr(text), 86, inner, 800), Color.WHITE, 20, 800)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	if subtitle != "":
		var sub := UI.label(subtitle, _fit_font_size(tr(subtitle), 44, inner, 700), Color.WHITE, 14, 700)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(sub)
	fx_layer.add_child(p)
	await get_tree().process_frame
	p.position = Vector2((vs.x - p.size.x) * 0.5, vs.y * 0.34)
	p.pivot_offset = p.size * 0.5
	p.rotation = -0.04
	p.scale = Vector2(0.2, 0.2)
	var tw := p.create_tween()
	tw.tween_property(p, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.8)
	tw.tween_property(p, "scale", Vector2(1.1, 0.0), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(p.queue_free)


## Largest font size (stepping down from `size`) at which `text` fits in `max_w` pixels.
func _fit_font_size(text: String, size: int, max_w: float, weight: int) -> int:
	var f: Font = UI.font(weight)
	var s := size
	while s > 28 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > max_w:
		s -= 4
	return s


func show_move_hint() -> void:
	if _hint:
		return
	_hint = Control.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vs := root.get_viewport_rect().size
	_hint.position = Vector2(vs.x * 0.5, vs.y * 0.74)
	root.add_child(_hint)
	root.move_child(_hint, fx_layer.get_index())
	var hand := UI.icon("hand", 150, 192)
	hand.position = Vector2(-75, -40)
	_hint.add_child(hand)
	var l := UI.label("HINT_MOVE", 44, Color.WHITE, 14, 800)
	l.size = Vector2(900, 70)
	l.position = Vector2(-450, 130)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_child(l)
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
	_pointer_icon = TextureRect.new()
	_pointer_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pointer_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pointer_icon.size = Vector2(84, 84)
	_pointer_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pointer_icon.visible = false
	root.add_child(_pointer_icon)


## Shows an arrow at the screen edge when the guide target is off-screen.
func update_pointer(cam: Camera3D, target, icon: Texture2D) -> void:
	if target == null or cam == null or _panel_open:
		_pointer.visible = false
		_pointer_icon.visible = false
		return
	var vs := root.get_viewport_rect().size
	var sp := cam.unproject_position(target)
	var margin := 90.0
	var r := Rect2(Vector2(margin, _top + 360), vs - Vector2(margin * 2, _top + 360 + 260))
	if r.has_point(sp):
		_pointer.visible = false
		_pointer_icon.visible = false
		return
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
	_pointer_icon.visible = icon != null
	_pointer_icon.texture = icon
	_pointer_icon.position = edge - dir * 100.0 - Vector2(42, 42)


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


func open_settings() -> void:
	open_panel(Panels.SettingsPanel.new())


func _on_settings_changed() -> void:
	_refresh_quest()
	for l in _side_labels:
		_fit_side_label(l)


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
	_money_pill.position.x = vs.x - 26.0 - _money_pill.size.x
	_boost_chip.visible = Game.boost_active() and _money_pill.visible
	if _boost_chip.visible:
		_boost_chip_label.text = "2x  " + UI.time_text(Game.boost_until - Game.now())
		_boost_chip.position = Vector2(vs.x - 26.0 - _boost_chip.size.x, _money_pill.position.y + _money_pill.size.y + 14)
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
	if Engine.get_process_frames() % 15 == 0:
		_refresh_buttons()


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
