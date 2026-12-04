extends SceneTree
## Pacing simulator. Plays a fresh game headless with a greedy, human-like brain and prints when
## every unlock, level-up and upgrade happens, plus how much time was spent waiting around.
## Usage: godot --headless --fixed-fps 60 --script res://tools/pace.gd -- [minutes] [upgrades on|off] [boost on|off]

const Content := preload("res://scripts/data/content.gd")
const Bot := preload("res://tools/bot.gd")
const GIFT_SCRIPT := "res://scripts/stations/gift.gd"  # not preloaded: it needs the autoloads

var main: Node
var game: Node
var bot: Bot
var limit_s := 40.0 * 60.0
var buy_upgrades := true
var use_boost := false
var t := 0.0
var task := {}
var events := []
var idle_s := 0.0
var wait_s := 0.0
var _panel_t := 0.0
var _task_t := 0.0
var _hold_t := 0.0
var _done := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		limit_s = float(args[0]) * 60.0
	if args.size() > 1:
		buy_upgrades = args[1] != "off"
	if args.size() > 2:
		use_boost = args[2] == "on"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	game = root.get_node("Game")
	game.sim_time = Time.get_unix_time_from_system()
	game._new_game()
	game.daily_day = game.today()
	main = load("res://scenes/main.tscn").instantiate()
	main.skip_title = true
	root.add_child(main)
	current_scene = main
	game.unlocked_changed.connect(func(id: String): _log("UNLOCK", id))
	game.leveled_up.connect(func(l: int, r: int): _log("level", "%d (+%d)" % [l, r]))
	game.quest_completed.connect(func(r: int): _log("quest", "%s +%d" % [str(game.quest.get("text", "")), r]))
	print("pace: limit %d min, upgrades %s, boost %s" % [int(limit_s / 60.0), buy_upgrades, use_boost])


func _process(delta: float) -> bool:
	game.sim_time += delta
	if _done or main.player == null or not main.playing:
		return false
	if bot == null:
		bot = Bot.new(main, game)
	t += delta
	if t >= limit_s or _all_unlocked():
		_report()
		_done = true
		quit(0)
		return false
	_think(delta)
	return false


# ---------------------------------------------------------------- brain

func _think(delta: float) -> void:
	# A player needs about a second to read and dismiss a panel.
	if main.hud.panel_open():
		bot.stop()
		_panel_t += delta
		if _panel_t > 1.0:
			_panel_t = 0.0
			for c in main.hud.modal_layer.get_children():
				if c.has_method("close"):
					c.close()
		return
	if game.quest_complete():
		main.claim_quest()
	if use_boost and game.quest_index >= Content.TUTORIAL.size() and game.boost_ready():
		game.activate_boost()
		_log("boost", "")
	if buy_upgrades:
		_maybe_upgrade()
	_task_t += delta
	if task.is_empty() or _task_finished(delta):
		task = _choose_task()
		_task_t = 0.0
		_hold_t = 0.0
	if task.is_empty():
		bot.stop()
		idle_s += delta
		return
	var at: bool = bot.steer(_task_target(), 0.25)
	if at and task["kind"] in ["load", "unload"]:
		wait_s += delta


func _choose_task() -> Dictionary:
	var gift = _gift()
	if gift != null:
		return {"kind": "gift", "node": gift}
	var pad = _affordable_pad()
	if pad != null:
		return {"kind": "pad", "node": pad}
	var reg = main.register
	if reg.cashier == null and _queue_ready(reg):
		return {"kind": "serve"}
	var carried := _carried_product()
	if carried != "":
		var tgt = _target_for(carried)
		if tgt != null:
			return {"kind": "unload", "node": tgt, "product": carried}
	if game.pending_cash > 0 and (game.pending_cash >= 40 or _next_pad_gap() <= game.pending_cash):
		return {"kind": "cash"}
	var job := _best_job()
	if not job.is_empty():
		return job
	if game.pending_cash > 0:
		return {"kind": "cash"}
	if reg.cashier == null and not reg.queue.is_empty():
		return {"kind": "serve"}
	return {}


func _task_finished(delta: float) -> bool:
	var kind: String = task["kind"]
	if task.has("node") and not is_instance_valid(task["node"]):
		return true
	var node = task.get("node")
	match kind:
		"gift":
			return node._opened or _task_t > 10.0
		"pad":
			if _task_t > 20.0 and not game.is_unlocked(node.step["id"]):
				_log("STUCK", "pad %s at %s, player %s, paid %d" % [node.step["id"], node.global_position, main.player.global_position, node.paid])
				return true
			return game.is_unlocked(node.step["id"]) or game.money <= 0
		"serve":
			if main.register.cashier != null or _task_t > 40.0:
				return true
			# Stay a moment after the queue empties: the next customer is often close behind.
			if main.register.queue.is_empty():
				_hold_t += delta
				return _hold_t > 1.5
			_hold_t = 0.0
			return false
		"cash":
			return game.pending_cash <= 0 or _task_t > 20.0
		"load":
			var p: String = task["product"]
			var have: int = main.player.stack.count(p)
			if have >= int(task["amount"]) or main.player.stack.is_full():
				return true
			if _near(_task_target()) and node.available() <= 0:
				_hold_t += delta
				return _hold_t > (1.2 if have > 0 else 6.0)
			_hold_t = 0.0
			return _task_t > 30.0
		"unload":
			var p2: String = task["product"]
			if main.player.stack.count(p2) <= 0:
				return true
			var full: bool = node.input_space() <= 0 if node.has_method("input_space") else node.space() <= 0
			if _near(_task_target()) and full:
				_hold_t += delta
				return _hold_t > 1.0
			return _task_t > 30.0
	return true


func _task_target() -> Vector3:
	var node = task.get("node")
	match task["kind"]:
		"gift", "pad":
			return node.global_position
		"serve":
			return main.register.serve_point()
		"cash":
			return main.register.cash_point()
		"load":
			return node.access_point()
		"unload":
			return node.input_point() if node.has_method("input_point") else node.access_point()
	return main.player.global_position


func _near(p: Vector3) -> bool:
	var q: Vector3 = main.player.global_position
	return Vector2(p.x - q.x, p.z - q.z).length() < 0.6


# ---------------------------------------------------------------- decisions

func _gift():
	for c in main.get_children():
		if c.get_script() != null and c.get_script().resource_path == GIFT_SCRIPT and c._landed and not c._opened:
			return c
	return null


func _affordable_pad():
	var best = null
	for id in main.pads:
		var pad = main.pads[id]
		if is_instance_valid(pad) and game.money >= pad.cost - pad.paid:
			if best == null or pad.cost < best.cost:
				best = pad
	return best


## Money still missing for the cheapest visible pad (INF when there is none).
func _next_pad_gap() -> float:
	var gap := INF
	for id in main.pads:
		var pad = main.pads[id]
		if is_instance_valid(pad):
			gap = minf(gap, float(pad.cost - pad.paid - game.money))
	return gap


func _queue_ready(reg) -> bool:
	for c in reg.queue:
		if is_instance_valid(c) and c.global_position.distance_to(reg.queue_spot(0)) < 1.5:
			return true
	return false


func _carried_product() -> String:
	var s = main.player.stack
	return s.top_product() if s.count() > 0 else ""


func _target_for(product: String):
	var best = null
	var best_need := 0
	for shelf in main.shelves():
		if shelf.product == product:
			var need: int = shelf.space() - main.incoming(shelf)
			if need > best_need:
				best_need = need
				best = shelf
	for m in main.machines():
		if m.input_product == product:
			var need2: int = m.input_space() - main.incoming(m)
			if need2 > best_need:
				best_need = need2
				best = m
	return best


## Same scoring the stockers use, with the player's capacity.
func _best_job() -> Dictionary:
	var cap: int = game.carry_capacity()
	var pos: Vector3 = main.player.global_position
	var best := {}
	var best_score := 0.0
	for shelf in main.shelves():
		var need: int = shelf.space() - main.incoming(shelf)
		if need <= 0:
			continue
		var fill: float = 1.0 - float(shelf.stack.count()) / shelf.CAPACITY
		for src in main.sources_for(shelf.product):
			var avail: int = src.available() - main.reserved_out(src)
			if avail <= 0:
				continue
			var amount: int = mini(mini(need, avail), cap)
			var dist: float = pos.distance_to(src.access_point()) + src.access_point().distance_to(shelf.access_point())
			var score: float = amount * (1.0 + 2.5 * fill) / (1.0 + dist * 0.04)
			if score > best_score:
				best_score = score
				best = {"kind": "load", "node": src, "product": shelf.product, "amount": amount}
	for m in main.machines():
		var need2: int = m.input_space() - main.incoming(m)
		if need2 <= 1:
			continue
		for src in main.sources_for(m.input_product):
			if src.has_method("input_space"):
				continue
			var avail2: int = src.available() - main.reserved_out(src)
			if avail2 <= 0:
				continue
			var amount2: int = mini(mini(need2, avail2), cap)
			var dist2: float = pos.distance_to(src.access_point()) + src.access_point().distance_to(m.input_point())
			var score2: float = amount2 * 1.2 / (1.0 + dist2 * 0.04)
			if score2 > best_score:
				best_score = score2
				best = {"kind": "load", "node": src, "product": m.input_product, "amount": amount2}
	return best


## Buys an upgrade when it is cheap compared to what the next expansion still needs.
func _maybe_upgrade() -> void:
	if game.quest_index < Content.TUTORIAL.size():
		return
	var cheapest := ""
	var cost := 0
	for id in Content.UPGRADES:
		if game.upgrade_maxed(id):
			continue
		var c: int = game.upgrade_cost(id)
		if cheapest == "" or c < cost:
			cheapest = id
			cost = c
	if cheapest == "" or game.money < cost:
		return
	var gap := _next_pad_gap()
	# Spend on upgrades only when the next pad is far away (or there is none).
	if gap == INF or float(game.money - cost) > 0.0 and gap > float(cost) * 1.5:
		if game.buy_upgrade(cheapest):
			_log("upgrade", "%s -> %d (%d)" % [cheapest, game.upgrade_level(cheapest), cost])


func _all_unlocked() -> bool:
	for s in Content.CHAIN:
		if not game.is_unlocked(s["id"]):
			return false
	return true


# ---------------------------------------------------------------- output

func _log(kind: String, what: String) -> void:
	events.append({"t": t, "kind": kind, "what": what, "money": game.money, "level": game.level, "earned": int(game.stats["earned"])})
	print("%s  %-8s %-34s money=%d lvl=%d" % [_clock(t), kind, what, game.money, game.level])


func _clock(s: float) -> String:
	return "%02d:%02d" % [int(s) / 60, int(s) % 60]


func _report() -> void:
	print("\n==== pacing report (%s) ====" % _clock(t))
	var prev := 0.0
	var prev_earned := 0
	var gaps := []
	for e in events:
		if e["kind"] == "UNLOCK":
			var gap: float = e["t"] - prev
			gaps.append(gap)
			# Income per minute over the gap shows how fast money flows at this stage.
			var rate := float(int(e["earned"]) - prev_earned) / maxf(gap, 1.0) * 60.0
			print("%s  +%5.0fs  %-18s cost %5d  income %5.0f/min" % [_clock(e["t"]), gap, e["what"], int(Content.chain_step(e["what"]).get("cost", 0)), rate])
			prev = e["t"]
			prev_earned = int(e["earned"])
	gaps.sort()
	if not gaps.is_empty():
		print("unlocks: %d / %d, median gap %.0fs, longest gap %.0fs" % [gaps.size(), Content.CHAIN.size() - 3, gaps[gaps.size() / 2], gaps[-1]])
	print("idle %.0fs (%.0f%%), waiting at stations %.0fs (%.0f%%)" % [idle_s, 100.0 * idle_s / maxf(t, 1.0), wait_s, 100.0 * wait_s / maxf(t, 1.0)])
	print("level %d, money %d, served %d, upgrades %s" % [game.level, game.money, int(game.stats["served"]), str(game.upgrades)])
	for id in main.pads:
		var pad = main.pads[id]
		if is_instance_valid(pad):
			var pp: Vector3 = pad.global_position
			var path: PackedVector3Array = main.nav.find_path(main.player.global_position, pp)
			print("open pad %s cost %d paid %d at %s walkable %s path %d -> %s" % [id, pad.cost, pad.paid, pp, main.nav.is_walkable(pp), path.size(), path[-1] if path.size() > 0 else Vector3.INF])
	print("player at %s, task %s" % [main.player.global_position, task.get("kind", "-")])
