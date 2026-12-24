extends SceneTree
## Robustness test: plays with random fingers. Drags, taps, presses any visible button, saves and
## loads, opens branches, and checks after every step that nothing impossible has happened.
## Usage: godot --headless --fixed-fps 60 --script res://tools/soak.gd -- [minutes] [seed] [new|full]

const Content := preload("res://scripts/data/content.gd")
const City := preload("res://scripts/data/city.gd")
const Bot := preload("res://tools/bot.gd")

var game: Node
var main: Node
var bot: Bot
var limit := 600.0
var full := false
var t := 0.0
var problems := {}
var presses := {}
var _next := 0.5
var _title_t := 0.0
var _target := Vector3.ZERO
var _steer_until := 0.0
var _nodes_at := {}
var _ready_done := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	limit = float(args[0]) * 60.0 if args.size() > 0 else limit
	seed(int(args[1]) if args.size() > 1 else 1)
	full = args.size() > 2 and args[2] == "full"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))


func _begin() -> void:
	game = root.get_node("Game")
	game.sim_time = Time.get_unix_time_from_system()
	game._new_game()
	if full:
		game.quest_index = Content.TUTORIAL.size()
		game.level = 9
		game.money = 9000
		for s in Content.CHAIN:
			game.unlocked[s["id"]] = true
	game.skip_title_once = true
	change_scene_to_file("res://scenes/main.tscn")


func _process(delta: float) -> bool:
	if not _ready_done:
		_ready_done = true
		_begin()
		return false
	game.sim_time += delta
	var now = current_scene
	if now == null or now.get("player") == null or not now.playing:
		bot = null
		_title_t += delta
		if _title_t > 1.5 and now != null and now.get("hud") != null:
			_title_t = 0.0
			for c in now.hud.root.get_children():
				if c.has_signal("started"):
					if randf() < 0.5:
						_press_button(c)  # the choice of the hand on the first start
					else:
						c.start()
		return false
	if now != main or bot == null:
		main = now
		bot = Bot.new(main, game)
	t += delta
	_check()
	if t < _steer_until and not main.hud.panel_open():
		bot.steer(_target)
	elif t >= _next:
		_next = t + randf_range(0.15, 1.2)
		bot.stop()
		_act()
	if t >= limit:
		_report()
		quit(1 if not problems.is_empty() else 0)
	return false


# ---------------------------------------------------------------- random fingers

func _act() -> void:
	var r := randf()
	if main.hud.panel_open():
		if r < 0.7:
			_press_button(main.hud.modal_layer)
		elif r < 0.8:
			main.hud.close_top_panel()
		return
	if r < 0.55:
		_walk()
	elif r < 0.73:
		_press_button(main.hud.root)
	elif r < 0.75:
		main.hud._on_quest_tapped()
	elif r < 0.85:
		main.hud.joystick.tapped.emit(Vector2(randf_range(0, 1080), randf_range(200, 1700)))
	elif r < 0.9:
		var j = main.hud.joystick
		j._begin(Vector2(500, 1400))
		j._drag(Vector2(500, 1400) + Vector2.from_angle(randf() * TAU) * randf_range(0, 400))
		if randf() < 0.7:
			j._end(Vector2(500, 1400))
	elif r < 0.93:
		game.set_setting("locale", "en" if randf() < 0.5 else "tr")
	elif r < 0.95:
		game.set_setting("hand", "left" if randf() < 0.5 else "right")
	elif r < 0.97:
		_save_and_compare()
	elif r < 0.98:
		main._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		game.sim_time += randf_range(1.0, 30000.0)
		main._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	elif r < 0.99:
		main._last_back = -100000  # a second press in a row would quit
		main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	elif game.quest_index >= Content.TUTORIAL.size():
		game.add_money(roundi(500 * game.branch_cost_mult()))  # so that a clumsy player gets everywhere


## Mostly to something useful, so that the shop gets going.
func _walk() -> void:
	var spots := []
	for s in main.stations.values():
		if s.has_method("access_point"):
			spots.append(s.access_point())
	for p in main.pads.values():
		if is_instance_valid(p) and game.money > 0:
			spots.append(p.global_position)
			spots.append(p.global_position)
	spots.append(main.register.cash_point())
	spots.append(main.register.serve_point())
	if game.pending_cash > 0:
		spots.append(main.register.cash_point())
	_target = spots[randi() % spots.size()]
	_steer_until = t + randf_range(1.0, 6.0)


func _press_button(from: Node) -> void:
	var found := []
	_collect(from, found)
	if found.is_empty():
		return
	var b: BaseButton = found[randi() % found.size()]
	var label := str(b.get("text")) if str(b.get("text")) != "" else str(b.name).get_slice("@", 1)
	presses[label.rstrip("0123456789.,KM ")] = int(presses.get(label.rstrip("0123456789.,KM "), 0)) + 1
	b.pressed.emit()


func _collect(n: Node, into: Array) -> void:
	if n is BaseButton and n.is_visible_in_tree() and not n.disabled:
		# Starting over is tried too, but rarely: it ends every run.
		if not str(n.get("text")).begins_with("RESET") or randf() < 0.05:
			into.append(n)
	for c in n.get_children():
		if not c.is_queued_for_deletion():
			_collect(c, into)


# ---------------------------------------------------------------- rules that always hold

func _problem(text: String) -> void:
	if not problems.has(text):
		problems[text] = 0
		print("%5.0fs  PROBLEM  %s" % [t, text])
	problems[text] += 1


func _check() -> void:
	var biz = game.biz
	if game.money < 0:
		_problem("money below zero")
	if biz.debt < 0 or biz.debt > maxf(1.0, biz.bills_total() * City.DEBT_CAP * 1.8):
		_problem("debt out of range")
	for d in biz.districts:
		var s: float = biz.share(d)
		if is_nan(s) or s < City.SHARE_RANGE.x - 0.001 or s > City.SHARE_RANGE.y + 0.001:
			_problem("share out of range")
	for id in biz.team:
		var p: Dictionary = biz.team[id]
		for k in ["s1", "s2", "effort"]:
			if int(p[k]) < 1 or int(p[k]) > City.SKILL_MAX:
				_problem("skill %s out of range" % k)
	if main.staff.any(func(s): return not is_instance_valid(s)):
		_problem("a freed employee is still on the list")
	if main.customers.any(func(c): return not is_instance_valid(c)):
		_problem("a freed customer is still on the list")
	for who in [main.player] + main.staff + main.customers:
		if not is_instance_valid(who):
			continue
		var pos: Vector3 = who.global_position
		if not pos.is_finite() or not Rect2(-40, -40, 90, 80).has_point(Vector2(pos.x, pos.z)):
			_problem("%s left the world" % who.get_script().resource_path.get_file())
	var stack = main.player.stack
	if stack.count() > stack.capacity:
		_problem("basket over its limit")
	for s in main.shelves():
		if s.stack.count() > s.CAPACITY:
			_problem("shelf over its limit")
	if main.hud.panel_open() and main.hud.modal_layer.get_child_count() == 0:
		_problem("the game waits for a panel that is not there")
	if int(t) % 60 == 30 and not _nodes_at.has(int(t) / 60):
		print("minute %d" % int(t / 60.0))
	if int(t) % 60 == 30 and not _nodes_at.has(int(t) / 60):
		_nodes_at[int(t) / 60] = [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), OS.get_static_memory_usage() / 1048576]


## A save must bring back exactly what was there.
func _save_and_compare() -> void:
	main._save_all()
	var before := _state()
	game.load_game()
	var after := _state()
	for k in before:
		if str(before[k]) != str(after[k]):
			_problem("saving changes %s" % k)
			print("        before ", str(before[k]).left(160))
			print("        after  ", str(after[k]).left(160))


func _state() -> Dictionary:
	var biz = game.biz
	return {"money": game.money, "level": game.level, "xp": game.xp, "branch": game.branch, "unlocked": _sorted(game.unlocked.keys()),
		"upgrades": _sorted(game.upgrades.keys().map(func(u): return "%s %d" % [u, int(game.upgrades[u])])), "pending": game.pending_cash, "month": biz.month, "clock": snappedf(biz.clock, 0.01), "debt": biz.debt,
		"team": _sorted(biz.team.values().map(func(p): return "%s %d %d %d %s" % [p["name"], int(p["s1"]), int(p["s2"]), int(p["effort"]), p["duty"]])),
		"branches": biz.branches.map(func(b): return [int(b["index"]), int(b["level"]), b["manager"]["name"]]),
		"shares": range(4).map(func(d): return snappedf(biz.share(d), 0.0001)), "books": biz.income_of(biz.books) - biz.expenses_of(biz.books),
		"climate": [biz.climate, biz.forecast, biz.policy], "quest": [game.quest_index, game.quest.get("type", ""), int(game.quest.get("progress", 0))]}


## The order of dictionaries is not kept in a save and does not matter.
static func _sorted(a: Array) -> Array:
	a.sort()
	return a


func _report() -> void:
	print("soak: %d min, branch %d, level %d, month %d, served %d, money %d" % [int(t / 60.0), game.branch, game.level, game.biz.month, int(game.stats["served"]), game.money])
	print("shopping now: %d, alive %d, paused %s, panel %s, shelves %s" % [main.customers.filter(func(c): return c.is_shopping()).size(), main.customers.size(), paused, main.hud.panel_open(), main.shelves().map(func(s): return s.stack.count())])
	print("pressed: ", presses)
	print("nodes, orphans, MB by minute: ", _nodes_at)
	print("%d kinds of problems" % problems.size())
	for p in problems:
		print("  - %s (%d times)" % [p, problems[p]])
