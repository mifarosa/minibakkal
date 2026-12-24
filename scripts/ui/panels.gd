extends RefCounted
## The popup panels: upgrades, settings and a generic reward/info card.

const Modal := preload("res://scripts/ui/modal.gd")
const UI := preload("res://scripts/ui/ui_kit.gd")
const Icons := preload("res://scripts/ui/icons.gd")
const Content := preload("res://scripts/data/content.gd")


# ---------------------------------------------------------------- upgrades

class UpgradesPanel extends Modal:
	var _rows := {}
	var _branch_card: PanelContainer
	var _branch_btn: Button

	func _build() -> void:
		header("UPGRADES")
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.scroll_deadzone = 24
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 16)
		scroll.add_child(list)
		body.add_child(scroll)
		for id in Content.UPGRADES:
			list.add_child(_row(id))
		_branch_card = _branch_row()
		list.add_child(_branch_card)
		if Game.all_unlocked():
			list.move_child(_branch_card, 0)
		footer_close()
		# As tall as its rows, but never higher than the thumb can work with.
		var most := get_viewport_rect().size.y * 0.62
		scroll.custom_minimum_size = Vector2(0, minf(list.get_combined_minimum_size().y, most))
		Game.money_changed.connect(_on_money)
		Game.upgrades_changed.connect(_refresh_all)
		_refresh_all()

	## The long-term goal: progress of this shop, then the button that opens the next one.
	func _branch_row() -> PanelContainer:
		var ready := Game.all_unlocked()
		var panel := PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_PASS
		var st := UI.box(Color("fff0c2"), 36, Color("f0cf7a"), 9)
		st.set_content_margin_all(20)
		st.content_margin_bottom = 26
		panel.add_theme_stylebox_override("panel", st)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 22)
		panel.add_child(h)
		var ic := UI.icon("store", 120, 180)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 4)
		v.add_child(UI.text("BRANCH_TITLE", 42, UI.TEXT, 800))
		var desc := UI.text("BRANCH_READY" if ready else "BRANCH_PROGRESS", 30, UI.TEXT_SOFT, 600)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(desc)
		h.add_child(v)
		if ready:
			_branch_btn = UI.button("", "gold", 42, Vector2(240, 112), "coin")
			_branch_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_branch_btn.pressed.connect(_ask_branch)
			h.add_child(_branch_btn)
			thumb_side(h, _branch_btn)
		else:
			var bar := UI.Bar.new()
			bar.custom_minimum_size = Vector2(0, 40)
			bar.back_color = Color("eadfcb")
			bar.fill_color = Color("ffb938")
			bar.ratio = float(Game.built_count()) / Game.buildable_count()
			var n := UI.label("%d/%d" % [Game.built_count(), Game.buildable_count()], 28, Color.WHITE, 9, 800)
			n.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			bar.add_child(n)
			v.add_child(bar)
		return panel

	func _ask_branch() -> void:
		if not Game.can_open_branch():
			Sfx.play("error", 1.0, -4.0)
			return
		get_tree().call_group("branch_host", "ask_new_branch")

	func _row(id: String) -> Control:
		var u: Dictionary = Content.UPGRADES[id]
		var col: Color = u["color"]
		var panel := PanelContainer.new()
		var st := UI.box(Color.WHITE, 36, UI.PAPER_DARK, 9)
		st.content_margin_left = 22
		st.content_margin_right = 22
		st.content_margin_top = 14
		st.content_margin_bottom = 20
		panel.mouse_filter = Control.MOUSE_FILTER_PASS
		panel.add_theme_stylebox_override("panel", st)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 22)
		panel.add_child(h)
		var ic := PanelContainer.new()
		ic.add_theme_stylebox_override("panel", UI.box(col, 64, col.darkened(0.3), 9))
		ic.custom_minimum_size = Vector2(120, 120)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var icon := UI.icon(u["icon"], 92, 144)
		ic.add_child(icon)
		h.add_child(ic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", -4)
		var name_l := UI.text(u["name"], 40, UI.TEXT, 800)
		v.add_child(name_l)
		var desc := UI.text(u["desc"], 30, UI.TEXT_SOFT, 600)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(desc)
		var level_row := HBoxContainer.new()
		level_row.add_theme_constant_override("separation", 18)
		var pips := HBoxContainer.new()
		pips.add_theme_constant_override("separation", 6)
		for i in int(u["max"]):
			var pip := Panel.new()
			pip.custom_minimum_size = Vector2(30, 18)
			pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pips.add_child(pip)
		level_row.add_child(pips)
		var effect := UI.text("", 32, col.darkened(0.35), 800)
		level_row.add_child(effect)
		v.add_child(level_row)
		h.add_child(v)
		var btn := UI.button("", "green", 44, Vector2(240, 116), "coin")
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.pressed.connect(_buy.bind(id, panel))
		h.add_child(btn)
		thumb_side(h, btn)
		_rows[id] = {"btn": btn, "pips": pips, "color": col, "panel": panel, "effect": effect}
		return panel

	func _refresh_all() -> void:
		if _branch_btn:
			_branch_btn.text = UI.short_number(Game.branch_cost())
			UI.style_button(_branch_btn, "gold" if Game.can_open_branch() else "grey")
		for id in _rows:
			_refresh(id)

	func _refresh(id: String) -> void:
		var r: Dictionary = _rows[id]
		var lvl := Game.upgrade_level(id)
		var pips: HBoxContainer = r["pips"]
		for i in pips.get_child_count():
			var pip: Panel = pips.get_child(i)
			var filled := i < lvl
			pip.add_theme_stylebox_override("panel", UI.box(r["color"] if filled else Color("eadfcb"), 9))
		var now_text := Game.upgrade_effect_text(id, lvl)
		(r["effect"] as Label).text = now_text if Game.upgrade_maxed(id) else "%s  ›  %s" % [now_text, Game.upgrade_effect_text(id, lvl + 1)]
		var btn: Button = r["btn"]
		if Game.upgrade_maxed(id):
			btn.text = tr("MAX")
			btn.icon = null
			btn.disabled = true
			UI.style_button(btn, "gold")
		else:
			btn.text = UI.short_number(Game.upgrade_cost(id))
			btn.icon = Icons.tex("coin", 72)
			var can := Game.can_buy_upgrade(id)
			btn.disabled = false
			UI.style_button(btn, "green" if can else "grey")

	func _on_money(_v: int, _d: int) -> void:
		_refresh_all()

	func _buy(id: String, panel: Control) -> void:
		if Game.buy_upgrade(id):
			Sfx.play("sparkle", 1.0, -2.0)
			Game.vibrate(25)
			panel.pivot_offset = panel.size * 0.5
			UI.pop(panel, 1.05, 0.3)
			var flash := ColorRect.new()
			flash.color = Color(1, 1, 0.8, 0.7)
			flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			panel.add_child(flash)
			var tw := flash.create_tween()
			tw.tween_property(flash, "color:a", 0.0, 0.35)
			tw.tween_callback(flash.queue_free)
		else:
			Sfx.play("error", 1.0, -4.0)
			var btn: Button = _rows[id]["btn"]
			var x := btn.position.x
			var tw2 := btn.create_tween()
			for k in 3:
				tw2.tween_property(btn, "position:x", x + 10.0, 0.04)
				tw2.tween_property(btn, "position:x", x - 10.0, 0.04)
			tw2.tween_property(btn, "position:x", x, 0.04)


# ---------------------------------------------------------------- settings

class SettingsPanel extends Modal:
	var _reset_btn: Button
	var _reset_armed := false
	var _lang_btn: Button

	func _build() -> void:
		header("SETTINGS")
		_toggle_row("sound", "SOUND", "sound")
		_toggle_row("music", "MUSIC", "music")
		_toggle_row("vibration", "VIBRATION", "vibration")
		_hand_row()
		var row := _row_base("globe", "LANGUAGE")
		_lang_btn = UI.button("LANG_NAME", "blue", 38, Vector2(250, 96))
		_lang_btn.pressed.connect(_toggle_lang)
		row.add_child(_lang_btn)
		body.add_child(_separator())
		var stats_title := UI.text("STATS", 40, UI.TEXT, 800)
		body.add_child(stats_title)
		for k in [["STAT_SERVED", "served"], ["STAT_SOLD", "sold"], ["STAT_EARNED", "earned"], ["STAT_ORDERS", "orders"], ["STAT_STREAK", "best_streak"]]:
			var h := HBoxContainer.new()
			var l := UI.text(k[0], 32, UI.TEXT_SOFT, 600)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			h.add_child(UI.text(UI.short_number(int(Game.stats[k[1]])), 34, UI.TEXT, 800))
			body.add_child(h)
		body.add_child(_separator())
		_reset_btn = UI.button("RESET", "white", 30, Vector2(420, 84), "refresh")
		_reset_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_reset_btn.pressed.connect(_on_reset)
		body.add_child(_reset_btn)
		var credits := UI.text("CREDITS", 24, UI.TEXT_SOFT, 500)
		credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(credits)
		footer_close()

	## Two buttons side by side; the chosen hand is colored.
	func _hand_row() -> void:
		var row := _row_base("hand", "HAND")
		var btns := {}
		for hand in ["left", "right"]:
			var b := UI.button("HAND_" + hand.to_upper(), "white", 36, Vector2(170, 96))
			b.pressed.connect(func():
				Game.set_setting("hand", hand)
				for k in btns:
					UI.style_button(btns[k], "green" if k == hand else "grey")
			)
			UI.style_button(b, "green" if Game.settings["hand"] == hand else "grey")
			btns[hand] = b
			row.add_child(b)

	func _separator() -> Control:
		var s := Panel.new()
		s.custom_minimum_size = Vector2(0, 6)
		s.add_theme_stylebox_override("panel", UI.box(Color("eadfcb"), 3))
		return s

	func _row_base(icon_name: String, key: String) -> HBoxContainer:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 20)
		var ic := PanelContainer.new()
		ic.add_theme_stylebox_override("panel", UI.box(Color("4cb0f7"), 44, Color("2a7cc6"), 7))
		ic.custom_minimum_size = Vector2(88, 88)
		ic.add_child(UI.icon(icon_name, 60, 96))
		h.add_child(ic)
		var l := UI.text(key, 40, UI.TEXT, 700)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(l)
		body.add_child(h)
		return h

	func _toggle_row(key: String, label_key: String, icon_name: String) -> void:
		var h := _row_base(icon_name, label_key)
		var sw := UI.Switch.new()
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sw.set_on(bool(Game.settings[key]), false)
		sw.toggled.connect(func(on: bool):
			Game.set_setting(key, on)
			Sfx.play("click", 1.1, -2.0)
			if key == "vibration" and on:
				Game.vibrate(40)
		)
		h.add_child(sw)

	func _toggle_lang() -> void:
		var next := "en" if Game.current_locale() == "tr" else "tr"
		Game.set_setting("locale", next)

	func _on_reset() -> void:
		if not _reset_armed:
			_reset_armed = true
			_reset_btn.text = "RESET_CONFIRM"
			UI.style_button(_reset_btn, "red")
			get_tree().create_timer(3.0).timeout.connect(func():
				if is_instance_valid(_reset_btn):
					_reset_armed = false
					_reset_btn.text = "RESET"
					UI.style_button(_reset_btn, "white")
			)
			return
		Game.reset_progress()
		get_tree().reload_current_scene()


# ---------------------------------------------------------------- generic reward / info card

class InfoPanel extends Modal:
	var title_key := ""
	var title_color := Color("ffc22e")
	var hero_icon := ""  # big icon on top
	var hero_text := ""  # text drawn over the hero icon (e.g. the new level)
	var lines: Array = []  # body texts
	var reward := 0  # shows a coin row when > 0
	var buttons: Array = []  # [text, color, icon, callable]
	var confetti := false

	func _init() -> void:
		closable = false

	func _build() -> void:
		body.alignment = BoxContainer.ALIGNMENT_CENTER
		body.add_theme_constant_override("separation", 18)
		if hero_icon != "":
			var hero := Control.new()
			hero.custom_minimum_size = Vector2(0, 250)
			var ic := UI.icon(hero_icon, 250, 320)
			ic.set_anchors_preset(Control.PRESET_CENTER)
			ic.position = Vector2(-125, 0)
			ic.pivot_offset = Vector2(125, 125)
			hero.add_child(ic)
			hero.resized.connect(func(): ic.position = Vector2(hero.size.x * 0.5 - 125, 0))
			if hero_text != "":
				var num := UI.label(hero_text, 96, Color.WHITE, 22, 800)
				num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				num.size = Vector2(250, 250)
				ic.add_child(num)
				num.position = Vector2(0, 14)
			body.add_child(hero)
			var tw := ic.create_tween().set_loops()
			tw.tween_property(ic, "rotation", 0.06, 0.9).set_trans(Tween.TRANS_SINE)
			tw.tween_property(ic, "rotation", -0.06, 0.9).set_trans(Tween.TRANS_SINE)
		var t := UI.label(title_key, 76, title_color, 22, 800)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(t)
		for line in lines:
			var l := UI.text(str(line), 38, UI.TEXT, 700)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_child(l)
		if reward > 0:
			var chip := PanelContainer.new()
			var st := UI.box(Color("fff0c2"), 40, Color("f0cf7a"), 8)
			st.content_margin_left = 30
			st.content_margin_right = 36
			st.content_margin_top = 8
			st.content_margin_bottom = 12
			chip.add_theme_stylebox_override("panel", st)
			chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 12)
			h.add_child(UI.icon("coin", 84, 128))
			var amt := UI.label("+" + UI.short_number(reward), 72, Color("ffc22e"), 20, 800)
			h.add_child(amt)
			chip.add_child(h)
			body.add_child(chip)
		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(0, 8)
		body.add_child(spacer)
		for b in buttons:
			var btn := UI.button(b[0], b[1], 50, Vector2(0, 124), b[2])
			var cb: Callable = b[3]
			btn.pressed.connect(func():
				cb.call(btn)
				close()
			)
			body.add_child(btn)

	func _open_anim() -> void:
		super()
		if confetti:
			var p := CPUParticles2D.new()
			p.amount = 90
			p.lifetime = 2.4
			p.one_shot = true
			p.explosiveness = 0.9
			p.position = Vector2(size.x * 0.5, size.y * 0.45)
			p.direction = Vector2(0, -1)
			p.spread = 70.0
			p.initial_velocity_min = 700.0
			p.initial_velocity_max = 1300.0
			p.gravity = Vector2(0, 1500)
			p.angular_velocity_min = -400.0
			p.angular_velocity_max = 400.0
			p.scale_amount_min = 10.0
			p.scale_amount_max = 18.0
			var g := Gradient.new()
			g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
			g.colors = PackedColorArray([Color("ff5d73"), Color("ffd23f"), Color("5fd453"), Color("4cb0f7"), Color("a978ff"), Color("ff9a2e")])
			p.color_initial_ramp = g
			add_child(p)
			p.emitting = true


# ---------------------------------------------------------------- daily gift

class DailyPanel extends Modal:
	var on_claim: Callable  # called with (collect button, amount) after claiming

	func _init() -> void:
		closable = false

	func _build() -> void:
		body.alignment = BoxContainer.ALIGNMENT_CENTER
		body.add_theme_constant_override("separation", 18)
		var hero := Control.new()
		hero.custom_minimum_size = Vector2(0, 190)
		var ic := UI.icon("gift", 190, 256)
		ic.pivot_offset = Vector2(95, 120)
		hero.add_child(ic)
		hero.resized.connect(func(): ic.position = Vector2(hero.size.x * 0.5 - 95, 0))
		body.add_child(hero)
		var wob := ic.create_tween().set_loops()
		wob.tween_property(ic, "rotation", 0.08, 0.5).set_trans(Tween.TRANS_SINE)
		wob.tween_property(ic, "rotation", -0.08, 0.5).set_trans(Tween.TRANS_SINE)
		var t := UI.label("DAILY_GIFT", 74, UI.GOLD, 22, 800)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(t)
		var sub := UI.text("DAILY_TEXT", 36, UI.TEXT, 700)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(sub)
		var today := Game.daily_slot()
		var rows := [HBoxContainer.new(), HBoxContainer.new()]
		for r in rows:
			(r as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
			(r as HBoxContainer).add_theme_constant_override("separation", 16)
			body.add_child(r)
		for i in Content.DAILY.size():
			rows[0 if i < 4 else 1].add_child(_day_card(i, today))
		var btn := UI.button("COLLECT", "green", 50, Vector2(0, 124), "coin")
		btn.pressed.connect(func():
			var amount := Game.claim_daily()
			if on_claim.is_valid():
				on_claim.call(btn, amount)
			close()
		)
		body.add_child(btn)

	func _day_card(i: int, today: int) -> Control:
		var claimed := i < today
		var is_today := i == today
		var big := i == Content.DAILY.size() - 1
		var face := Color("e6f7df") if claimed else (Color("fff0c2") if is_today else Color.WHITE)
		var edge := Color("8fd47f") if claimed else (Color("ffb020") if is_today else UI.PAPER_DARK)
		var p := PanelContainer.new()
		var st := UI.box(face, 30, edge, 8 if is_today else 6)
		st.content_margin_left = 8
		st.content_margin_right = 8
		st.content_margin_top = 8
		st.content_margin_bottom = 14
		p.add_theme_stylebox_override("panel", st)
		p.custom_minimum_size = Vector2(300 if big else 196, 232)
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 0)
		p.add_child(v)
		var day := UI.text(tr("DAY_N") % (i + 1), 30, UI.TEXT_SOFT, 800)
		day.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(day)
		var icon_name := "check" if claimed else ("gift" if big else "coin")
		var ic := UI.icon(icon_name, 100 if big else 88, 128)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(ic)
		var amt := UI.label(UI.short_number(Game.daily_reward(i)), 42, UI.GOLD if is_today else Color.WHITE, 12, 800)
		if not is_today:
			amt.add_theme_color_override("font_outline_color", UI.TEXT_SOFT if not claimed else Color("6dbb5c"))
		amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(amt)
		if is_today:
			p.resized.connect(func(): p.pivot_offset = p.size * 0.5)
			var tw := p.create_tween().set_loops()
			tw.tween_property(p, "scale", Vector2(1.07, 1.07), 0.45).set_trans(Tween.TRANS_SINE)
			tw.tween_property(p, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_SINE)
		return p
