extends SceneTree
## Screenshot and smoke-test harness. Drives the player with a tiny script of goals.
## Usage: godot --fixed-fps 60 --rendering-method mobile --script res://tools/shot.gd -- <out_dir> <scenario> [locale] [hand]
## Scenarios: title, title_again, tutorial, overview, late, map, street, machines, ui, order, branch,
## place0 .. place3 (the look of each branch), business (the sheet), months (truck, slump, slackers),
## rich (the sheet and the upgrades with the big numbers of a late branch)

var main: Node
var game: Node
var out_dir := "user://shots"
var scenario := "tutorial"
var frame := 0
var steps: Array = []  # each: {"goto": Vector3 or Callable, "until": Callable, "shot": String, "max": int, "draw": frames drawn before the shot}
var _step_i := 0
var _step_frames := 0
var _bot: RefCounted


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		scenario = args[1]
	if args.size() > 2:
		# Optional locale, e.g. "tr", to check that translated text fits.
		root.get_node("Game").settings["locale"] = args[2]
		root.get_node("Game").apply_settings()
	if args.size() > 3:
		root.get_node("Game").settings["hand"] = args[3]
	root.get_node("Game").settings["hand_chosen"] = scenario != "title"
	DirAccess.make_dir_recursive_absolute(out_dir)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	game = root.get_node("Game")
	game._new_game()
	if scenario in ["late", "map", "street", "machines", "order", "branch", "business", "months", "rich"] or scenario.begins_with("place"):
		_prepare_late_game()
	if scenario.begins_with("place"):
		game.branch = int(scenario.trim_prefix("place"))
		game.save_game()
	if scenario in ["business", "months", "rich"]:
		_prepare_business()
	if scenario == "branch":
		game.money = 9000
		game.save_game()
	main = load("res://scenes/main.tscn").instantiate()
	main.skip_title = not scenario.begins_with("title")
	root.add_child(main)
	current_scene = main


## Second branch, fifth month, with books, a managed branch and a slump in the papers.
func _prepare_business() -> void:
	var biz: RefCounted = game.biz
	biz.seed_rng(7)
	for s in load("res://scripts/data/content.gd").CHAIN:
		if s.has("role"):
			biz.person(s["id"])
	biz.leave_branch()
	game.branch = 1
	for s in load("res://scripts/data/content.gd").CHAIN:
		if s.has("role"):
			biz.person(s["id"])
	biz.person("stocker_1")["effort"] = 1
	biz.month = 5
	biz.clock = 200.0
	biz.last_report = {"month": 4, "sales": 6200, "orders": 740, "delivery": 1320, "branches": 610, "other": 480,
		"rent": 1430, "power": 520, "water": 330, "wages": 980, "fuel": 160, "ads": 220, "invest": 3900}
	biz.books = {"sales": 4100, "orders": 520, "delivery": 980, "other": 260, "fuel": 120, "invest": 1450}
	biz.forecast = "slump"
	biz.districts[0] = {"share": 0.68, "goals": 3}
	biz.districts[1] = {"share": 0.31, "goals": 0}
	game.money = 3400
	if scenario == "rich":
		game.branch = 21
		biz.branches[0]["index"] = 20
		biz.districts = {0: {"share": 0.68, "goals": 3}, 1: {"share": 0.31, "goals": 0}}
		for b in [biz.last_report, biz.books]:
			for l in b:
				if l != "month":
					b[l] = int(b[l] * game.branch_income_mult())
		game.money = 1_987_654_321
	game.save_game()


func _prepare_late_game() -> void:
	game._new_game()
	game.quest_index = 5
	game.quest = {}
	game.level = 6
	game.money = 5000
	game.daily_day = game.today()
	for s in load("res://scripts/data/content.gd").CHAIN:
		game.unlocked[s["id"]] = true
	game.stocks = {}
	game.save_game()


func _setup_steps() -> void:
	match scenario:
		"title", "title_again":
			steps = [{"wait": 70, "shot": scenario}]
		"order":
			steps = [
				{"wait": 20},
				{"do": func():
					main.player.global_position = Vector3(11.8, 0, -2.0)
					main.courier.arrive()
					for i in 4:
						main.player.stack.spawn_silent("tomato")},
				{"wait": 70, "shot": "order_arriving"},
				{"wait": 130, "shot": "order_waiting"},
				{"do": func():
					for it in game.order["items"]:
						for i in int(it["need"]):
							main.player.stack.spawn_silent(it["product"])},
				{"goto": func(): return main.courier.access_point(), "until": func(): return not game.order_active(), "max": 400},
				{"wait": 25, "shot": "order_done"},
			]
		"branch":
			steps = [
				{"wait": 30},
				{"do": func(): main.hud.open_upgrades()},
				{"wait": 40, "shot": "branch_sheet"},
				{"do": func(): main.ask_new_branch()},
				{"wait": 50, "shot": "branch_ask"},
				{"do": func(): main._open_branch()},
				{"wait": 45, "shot": "branch_new"},
			]
		"place0", "place1", "place2", "place3":
			steps = [
				{"wait": 10},
				{"do": func(): main.player.global_position = Vector3(12.0, 0, 5.0)},
				{"wait": 60, "shot": scenario + "_street"},
				{"do": func(): main.player.global_position = Vector3(2.5, 0, -7.0); main.camera.size = 30.0},
				{"wait": 30, "shot": scenario + "_map"},
			]
		"business":
			steps = [
				{"wait": 20},
				{"do": func(): main.hud.open_business("books")},
				{"wait": 45, "shot": "biz_books"},
				{"do": func(): main.hud.modal_layer.get_child(0)._show_tab("team")},
				{"wait": 30, "shot": "biz_team"},
				{"do": func():
					var p = main.hud.modal_layer.get_child(0)
					p._firing = "stocker_1"
					p._applicants = game.biz.candidates("stocker")
					p._refresh(true)},
				{"wait": 30, "shot": "biz_hire"},
				{"do": func(): main.hud.modal_layer.get_child(0)._show_tab("city")},
				{"wait": 40, "draw": 30, "shot": "biz_city"},
				{"do": func():
					var p = main.hud.modal_layer.get_child(0)
					p._map.selected = 0
					p._map._place()
					p._map.picked.emit(0)},
				{"wait": 30, "shot": "biz_branch"},
			]
		"rich":
			steps = [
				{"wait": 60, "shot": "rich_shop"},
				{"do": func(): main.hud.open_upgrades()},
				{"wait": 45, "shot": "rich_upgrades"},
				{"do": func(): main.hud.close_top_panel()},
				{"wait": 45},
				{"do": func(): main.hud.open_business("books")},
				{"wait": 45, "shot": "rich_books"},
				{"do": func(): main.hud.modal_layer.get_child(0)._show_tab("team")},
				{"wait": 30, "shot": "rich_team"},
				{"do": func(): main.hud.modal_layer.get_child(0)._show_tab("city")},
				{"wait": 40, "draw": 30, "shot": "rich_city"},
			]
		"months":
			steps = [
				{"wait": 10},
				{"do": func():
					main.player.global_position = Vector3(14.6, 0, 3.4)
					for i in 6:
						main.player.stack.spawn_silent(["tomato", "milk", "corn"][i % 3])},
				{"wait": 50, "shot": "truck_loading"},
				{"do": func():
					for i in 12:
						main.truck.stack.spawn_silent(["cheese", "egg"][i % 2])
					main.player.global_position = Vector3(12.4, 0, 3.0)},
				{"wait": 100, "shot": "truck_leaving"},
				{"do": func():
					game.biz.clock = 239.0
					main.player.global_position = Vector3(6.0, 0, -5.0)
					for s in main.staff:
						if s.id == "stocker_1":
							s.state = s.S.SLACKING
							s._slack_t = 30.0
							s._path_i = 9999
							s.global_position = Vector3(9.0, 0, -5.0)
							s._bubble.show_want("zzz", 1, false)},
				{"wait": 120, "shot": "month_end"},
				{"wait": 420, "shot": "slump"},
			]
		"overview":
			steps = [{"wait": 40, "shot": "overview"}]
		"map":
			# Zoomed-out view of the whole late-game map.
			steps = [
				{"wait": 10},
				{"do": func(): main.player.global_position = Vector3(1.5, 0, -6.0); main.camera.size = 34.0},
				{"wait": 60, "shot": "map"},
			]
		"machines":
			steps = [
				{"wait": 10},
				{"do": func(): main.player.global_position = Vector3(15.5, 0, -6.5)},
				{"wait": 120, "shot": "machines"},
			]
		"street":
			steps = [
				{"wait": 10},
				{"do": func(): main.player.global_position = Vector3(6.0, 0, 5.0)},
				{"wait": 150, "shot": "street_a"},
				{"wait": 90, "shot": "street_b"},
			]
		"ui":
			game.add_money(900)
			steps = [
				{"wait": 30},
				{"do": func(): main.hud.open_upgrades()},
				{"wait": 40, "shot": "ui_upgrades"},
				{"do": func(): _close_panels()},
				{"wait": 25},
				{"do": func(): main.hud.open_settings()},
				{"wait": 40, "shot": "ui_settings"},
				{"do": func(): _close_panels()},
				{"wait": 25},
				{"do": func(): main._on_level_up(3, 60)},
				{"wait": 40, "shot": "ui_levelup"},
				{"wait": 130},
				{"do": func():
					game.offline_earned = 340
					main._show_welcome_back()},
				{"wait": 50, "shot": "ui_welcome"},
				{"do": func(): _close_panels()},
				{"wait": 25},
				{"do": func(): main.hud.banner("RUSH_HOUR", "orange", "RUSH_HOUR_SUB")},
				{"wait": 30, "shot": "ui_banner"},
				{"wait": 120},
				{"do": func():
					game.quest_index = 5
					game.daily_day = game.today() - 1
					game.daily_streak = 2
					main._check_daily()},
				{"wait": 50, "shot": "ui_daily"},
			]
		"late":
			steps = [
				{"wait": 60, "shot": "late_start"},
				{"goto": func(): return Vector3(-6, 0, -5), "max": 200},
				{"wait": 30, "shot": "late_farm"},
				{"goto": func(): return Vector3(12, 0, -10), "max": 300},
				{"wait": 600, "shot": "late_store"},
				{"goto": func(): return main.register.cash_point(), "max": 300},
				{"do": func():
					for i in 6:
						game.add_streak()},
				{"wait": 30, "shot": "late_register"},
			]
		_:
			steps = [
				{"wait": 20, "shot": "t0_start"},
				{"goto": func(): return main.stations["bed_tomato_a"].access_point(), "until": func(): return game.quest_complete(), "max": 600},
				{"wait": 10, "shot": "t1_harvested"},
				{"do": func(): main.claim_quest()},
				{"goto": func(): return main.shelf_for("tomato").access_point(), "until": func(): return game.quest_complete(), "max": 600},
				{"wait": 10, "shot": "t2_stocked"},
				{"do": func(): main.claim_quest()},
				{"goto": func(): return main.register.serve_point(), "until": func(): return game.quest_complete(), "max": 2400, "shot_at": 500, "shot_name": "t3_waiting"},
				{"wait": 10, "shot": "t3_served"},
				{"do": func(): main.claim_quest()},
				{"goto": func(): return main.register.cash_point(), "until": func(): return game.quest_complete(), "max": 600},
				{"wait": 30, "shot": "t4_collected"},
				{"do": func(): main.claim_quest()},
				{"wait": 60, "shot": "t5_pad"},
				{"goto": func(): return main.pads["bed_tomato_b"].global_position if main.pads.has("bed_tomato_b") else main.player.global_position, "until": func(): return game.is_unlocked("bed_tomato_b"), "max": 900},
				{"wait": 40, "shot": "t6_unlocked"},
			]


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 5:
		_bot = load("res://tools/bot.gd").new(main, game)
		_setup_steps()
	if not is_instance_valid(main):
		# Opening a branch reloads the scene.
		RenderingServer.render_loop_enabled = true
		main = current_scene
		return false
	if steps.is_empty() or main.player == null:
		return false
	if _step_i >= steps.size():
		print("DONE frame=%d money=%d level=%d quest_index=%d served=%d" % [frame, game.money, game.level, game.quest_index, game.stats["served"]])
		return true
	var st: Dictionary = steps[_step_i]
	_step_frames += 1
	# Drawing is slow without a GPU: only render the few frames around a screenshot.
	var shot_frame := int(st.get("shot_at", st.get("wait", 0) if st.has("shot") else 0))
	RenderingServer.render_loop_enabled = shot_frame > 0 and absi(shot_frame - _step_frames) <= int(st.get("draw", 3))
	var done := false
	if st.has("do"):
		(st["do"] as Callable).call()
		done = true
	elif st.has("goto"):
		var target: Vector3 = (st["goto"] as Callable).call()
		var reached: bool = _bot.steer(target)
		if st.has("shot_at") and _step_frames == int(st["shot_at"]):
			_shot(st["shot_name"])
		var until = st.get("until")
		done = (until as Callable).call() if until != null else reached
		if _step_frames >= int(st.get("max", 600)):
			print("step %d timed out at %s (target %s) quest=%s" % [_step_i, main.player.global_position, target, game.quest])
			done = true
		if done:
			_bot.stop()
	elif st.has("wait"):
		done = _step_frames >= int(st["wait"])
	if done:
		if st.has("shot"):
			_shot(st["shot"])
		_step_i += 1
		_step_frames = 0
	return false


func _close_panels() -> void:
	for c in main.hud.modal_layer.get_children():
		if c.has_method("close"):
			c.close()


func _shot(name: String) -> void:
	var img := root.get_texture().get_image()
	if img:
		img.save_png(out_dir + "/" + name + ".png")
		print("saved %s (frame %d)" % [name, frame])
