extends SceneTree
## Screenshot and smoke-test harness. Drives the player with a tiny script of goals.
## Usage: godot --rendering-method gl_compatibility --script res://tools/shot.gd -- <out_dir> <scenario> [locale]
## Scenarios: title, tutorial, overview, late

var main: Node
var game: Node
var out_dir := "user://shots"
var scenario := "tutorial"
var frame := 0
var steps: Array = []  # each: {"goto": Vector3 or Callable, "until": Callable, "shot": String, "max": int}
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
	DirAccess.make_dir_recursive_absolute(out_dir)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	game = root.get_node("Game")
	game._new_game()
	if scenario in ["late", "map", "street", "machines"]:
		_prepare_late_game()
	main = load("res://scenes/main.tscn").instantiate()
	main.skip_title = scenario != "title"
	root.add_child(main)
	current_scene = main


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
		"title":
			steps = [{"wait": 40, "shot": "title"}]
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
				{"wait": 50, "shot": "ui_levelup"},
				{"do": func(): _close_panels()},
				{"wait": 25},
				{"do": func():
					game.offline_earned = 340
					main._show_welcome_back()},
				{"wait": 50, "shot": "ui_welcome"},
				{"do": func(): _close_panels()},
				{"wait": 25},
				{"do": func(): main.hud.banner("RUSH_HOUR", "orange", "RUSH_HOUR_SUB")},
				{"wait": 22, "shot": "ui_banner"},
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
	if steps.is_empty() or main.player == null:
		return false
	if _step_i >= steps.size():
		print("DONE frame=%d money=%d level=%d quest_index=%d served=%d" % [frame, game.money, game.level, game.quest_index, game.stats["served"]])
		return true
	var st: Dictionary = steps[_step_i]
	_step_frames += 1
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
