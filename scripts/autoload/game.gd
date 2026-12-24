extends Node
## Global game state: economy, progression (XP, unlocks, upgrades, quests), settings and persistence.

const Content := preload("res://scripts/data/content.gd")
const Business := preload("res://scripts/core/business.gd")

signal money_changed(value: int, delta: int)
signal xp_changed(xp: int, need: int, level: int)
signal leveled_up(level: int, reward: int)
signal upgrades_changed
signal unlocked_changed(id: String)
signal quest_changed
signal quest_completed(reward: int)
signal settings_changed
signal toast(text: String, icon: String)
signal boost_changed
signal streak_changed(value: int, broke: bool)
signal order_changed  # a courier order started, progressed or ended

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 2
const BOOST_DURATION := 60.0
const BOOST_COOLDOWN := 300.0
const OFFLINE_CAP_SECONDS := 2.0 * 3600.0

var biz: Business  # calendar, books, team, branches and rivals

# ---------------------------------------------------------------- persisted state
var money := 0
var xp := 0
var level := 1
var unlocked := {}  # chain step id -> true
var upgrades := {}  # upgrade id -> level
var pad_paid := {}  # chain step id -> amount already paid into its pad
var stocks := {}  # station id -> stored item count
var pending_cash := 0  # money lying on the register pile
var quest := {}  # active quest: type, goal, progress, reward, text, product
var quest_index := 0  # position in the tutorial; past the end means generated quests
var quests_done := 0
var stats := {"served": 0, "sold": 0, "earned": 0, "vip": 0, "unlocks": 0, "best_streak": 0, "orders": 0, "boosts": 0}
# hand: "right" or "left", the hand that holds the phone; hand_chosen: asked once on the title screen.
var settings := {"sound": true, "music": true, "vibration": true, "locale": "", "hand": "right", "hand_chosen": false}
var branch := 0  # branches opened after the first shop
var boost_until := 0.0
var boost_ready_at := 0.0
var last_time := 0.0
var daily_day := 0  # local day number of the last claimed daily gift
var daily_streak := 0  # calendar slot (1..7) of the last claim

# ---------------------------------------------------------------- runtime state
var move_vec := Vector2.ZERO  # set by the virtual joystick
var speed_boost_until := 0.0
var streak := 0  # happy customers in a row (resets when someone leaves unhappy)
var offline_earned := 0  # earned while away and not collected yet (saved until it is claimed)
var order := {}  # active courier order: items [{product, need, done}], reward, time_left, duration
var skip_title_once := false  # opening a branch reloads the scene straight into play
var sim_time := -1.0  # simulated clock for headless tools; negative means real time
var _last_quest_type := ""
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	biz = Business.new(self)
	_setup_audio_buses()
	load_game()
	apply_settings()


## Seconds since the epoch. Tools that fast-forward the game drive the clock through `sim_time`.
func now() -> float:
	return sim_time if sim_time >= 0.0 else Time.get_unix_time_from_system()


# ---------------------------------------------------------------- economy

## Income. `line` is where it goes in the monthly books. Part of it pays back debt, if there is any.
func add_money(amount: int, line := "other") -> void:
	if amount == 0:
		return
	var kept := amount
	if amount > 0:
		biz.book(line, amount)
		kept -= biz.debt_part(amount)
		stats["earned"] = int(stats["earned"]) + amount
		quest_event("earn", "", amount)
	money += kept
	money_changed.emit(money, kept)


## Pays for something the player chose to buy. `line` is its place in the monthly books.
func spend(amount: int, line := "invest") -> bool:
	if amount > money:
		return false
	money -= amount
	biz.book(line, amount)
	money_changed.emit(money, -amount)
	return true


## Takes a bill that has to be paid, as far as the money goes. Returns what is still owed.
func charge(amount: int) -> int:
	var paid := mini(amount, money)
	if paid > 0:
		money -= paid
		money_changed.emit(money, -paid)
	return amount - paid


func price_of(product: String) -> int:
	return roundi(float(Content.PRODUCTS[product]["price"]) * branch_income_mult())


## Price of a chain step in the current branch.
func step_cost(step: Dictionary) -> int:
	return nice_cost(float(step["cost"]) * branch_cost_mult())


## Rounds a scaled price so tags stay easy to read (1.234 -> 1.230).
func nice_cost(v: float) -> int:
	if branch == 0 or v < 100.0:
		return roundi(v)
	return roundi(v / 10.0) * 10


## How far along the shop is. Drives basket sizes, crowd and quest sizes, so that a new branch
## starts small again although the player keeps their level.
func stage() -> int:
	if all_unlocked():
		return level
	return mini(level, 1 + int(built_count() / 2.2))


## Money a customer pays for a basket.
func sale_value(items: Array, vip: bool) -> int:
	var total := 0.0
	for p in items:
		total += price_of(p)
	total *= income_mult() * biz.price_mult()
	if vip:
		total *= 2.0
	if boost_active():
		total *= 2.0
	return maxi(1, roundi(total))


## Records a completed sale for stats, XP and quests (the cash itself goes to the register pile).
func register_sale(items: Array, vip: bool) -> void:
	stats["served"] = int(stats["served"]) + 1
	stats["sold"] = int(stats["sold"]) + items.size()
	var gained := 0
	for p in items:
		gained += int(Content.PRODUCTS[p]["xp"])
		quest_event("sell", p, 1)
	if vip:
		stats["vip"] = int(stats["vip"]) + 1
		quest_event("vip", "", 1)
		gained += 3
	quest_event("serve", "", 1)
	add_xp(gained)


# ---------------------------------------------------------------- happy customer streak

## Extra share of a sale paid as a tip while the streak runs: +5% per customer, up to +50%.
func streak_bonus() -> float:
	return clampf(0.05 * float(streak - 1), 0.0, 0.5)


func add_streak() -> void:
	streak += 1
	if streak > int(stats.get("best_streak", 0)):
		stats["best_streak"] = streak
	biz.on_service(true)
	streak_changed.emit(streak, false)


func break_streak() -> void:
	biz.on_service(false)
	stats["lost"] = int(stats.get("lost", 0)) + 1
	var had := streak
	streak = 0
	if had > 0:
		streak_changed.emit(0, had >= 2)


# ---------------------------------------------------------------- XP and levels

func xp_needed() -> int:
	return Content.xp_for_level(level)


func add_xp(amount: int) -> void:
	xp += amount
	while xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		var reward := roundi((40 + 25 * level) * branch_income_mult())
		add_money(reward)
		leveled_up.emit(level, reward)
	xp_changed.emit(xp, xp_needed(), level)


# ---------------------------------------------------------------- upgrades

func upgrade_level(id: String) -> int:
	return int(upgrades.get(id, 0))


func upgrade_cost(id: String) -> int:
	var u: Dictionary = Content.UPGRADES[id]
	return nice_cost(float(u["base"]) * pow(float(u["growth"]), upgrade_level(id)) * branch_cost_mult())


func upgrade_maxed(id: String) -> bool:
	return upgrade_level(id) >= int(Content.UPGRADES[id]["max"])


func can_buy_upgrade(id: String) -> bool:
	return not upgrade_maxed(id) and money >= upgrade_cost(id)


func any_upgrade_affordable() -> bool:
	for id in Content.UPGRADES:
		if can_buy_upgrade(id):
			return true
	return false


func buy_upgrade(id: String) -> bool:
	if upgrade_maxed(id) or not spend(upgrade_cost(id)):
		return false
	upgrades[id] = upgrade_level(id) + 1
	quest_event("upgrade", "", 1)
	upgrades_changed.emit()
	save_game()
	return true


func player_speed() -> float:
	var s := 5.4 * (1.0 + 0.09 * upgrade_level("speed")) * (1.0 + Content.BRANCH_SPEED * mini(branch, Content.BRANCH_PERK_MAX))
	if now() < speed_boost_until:
		s *= 1.45
	return s


func carry_capacity() -> int:
	return 6 + 2 * upgrade_level("capacity") + mini(branch, Content.BRANCH_PERK_MAX)


## Multiplier applied to production times (lower is faster).
func farm_time_mult() -> float:
	return 1.0 / (1.0 + 0.2 * upgrade_level("farm"))


func income_mult() -> float:
	return 1.0 + 0.2 * upgrade_level("income")


func staff_speed() -> float:
	return 4.2 * staff_skill_mult()


## Effect of the staff upgrade on everything employees do.
func staff_skill_mult() -> float:
	return 1.0 + 0.14 * upgrade_level("staff")


func staff_capacity() -> int:
	return 5 + upgrade_level("staff")


## Multiplier applied to the customer spawn interval (lower means more customers).
func spawn_interval_mult() -> float:
	return 1.0 / ((1.0 + 0.16 * upgrade_level("marketing")) * biz.customer_flow())


## What an upgrade gives at a level, as shown on its card ("6", "+20%").
func upgrade_effect_text(id: String, lvl: int) -> String:
	match id:
		"capacity":
			return str(6 + 2 * lvl + mini(branch, Content.BRANCH_PERK_MAX))
		"speed":
			return tr("PERCENT") % (9 * lvl)
		"marketing":
			return tr("PERCENT") % (16 * lvl)
		"staff":
			return tr("PERCENT") % (14 * lvl)
	return tr("PERCENT") % (20 * lvl)  # farm, income


# ---------------------------------------------------------------- boost (free 2x income, ad placeholder)

func boost_active() -> bool:
	return now() < boost_until


func boost_ready() -> bool:
	return now() >= boost_ready_at


func activate_boost() -> bool:
	if not boost_ready():
		return false
	boost_until = now() + BOOST_DURATION
	boost_ready_at = now() + BOOST_COOLDOWN
	stats["boosts"] = int(stats.get("boosts", 0)) + 1
	boost_changed.emit()
	save_game()
	return true


## Pushes running boosts back by the time the game stood still behind an open panel.
func extend_timers(seconds: float) -> void:
	var paused_at := now() - seconds
	if boost_until > paused_at:
		boost_until += seconds
	if speed_boost_until > paused_at:
		speed_boost_until += seconds


# ---------------------------------------------------------------- unlock chain

func is_unlocked(id: String) -> bool:
	if id == "tut_done":
		return quest_index >= Content.TUTORIAL.size() - 1
	return unlocked.has(id)


func requirements_met(step: Dictionary) -> bool:
	for r in step["requires"]:
		if not is_unlocked(r):
			return false
	return true


func unlock(id: String) -> void:
	unlocked[id] = true
	pad_paid.erase(id)
	stats["unlocks"] = int(stats["unlocks"]) + 1
	var step := Content.chain_step(id)
	if step.has("role"):
		biz.person(id)
	if not step.is_empty() and int(step["cost"]) > 0:
		add_xp(3 + int(step["cost"]) / 60)
		quest_event("unlock", "", 1)
	unlocked_changed.emit(id)
	save_game()


## Chain steps built by the player in this branch, not counting what every shop starts with.
func built_count() -> int:
	var n := 0
	for s in Content.CHAIN:
		if int(s["cost"]) > 0 and unlocked.has(s["id"]):
			n += 1
	return n


func buildable_count() -> int:
	var n := 0
	for s in Content.CHAIN:
		if int(s["cost"]) > 0:
			n += 1
	return n


func all_unlocked() -> bool:
	return built_count() >= buildable_count()


# ---------------------------------------------------------------- branches

func branch_income_mult() -> float:
	return pow(Content.BRANCH_INCOME, branch)


func branch_cost_mult() -> float:
	return pow(Content.BRANCH_COST_GROWTH, branch)


func branch_bill_mult() -> float:
	return pow(Content.BRANCH_BILL_GROWTH, branch)


func branch_cost() -> int:
	return nice_cost(Content.BRANCH_COST * branch_cost_mult())


func can_open_branch() -> bool:
	return all_unlocked() and money >= branch_cost()


## Starts the next branch: the shop, its upgrades and money start over; level, stats and the daily
## calendar stay. The old shop goes on under a manager. The caller reloads the scene.
func open_branch() -> bool:
	if not can_open_branch():
		return false
	biz.leave_branch()
	branch += 1
	money = 0
	unlocked = {}
	upgrades = {}
	pad_paid = {}
	stocks = {}
	pending_cash = 0
	offline_earned = 0
	streak = 0
	order = {}
	speed_boost_until = 0.0
	_ensure_starting_content()
	quest_index = Content.TUTORIAL.size()
	money = nice_cost(30.0 * branch_cost_mult())  # enough for the first pad right away
	_set_next_quest()
	save_game()
	return true


# ---------------------------------------------------------------- courier orders

func orders_available() -> bool:
	return quest_index >= Content.TUTORIAL.size() and sellable_products().size() >= Content.ORDER_MIN_PRODUCTS


## Rolls an order that fits in the player's basket, so it never takes more than one trip.
func make_order() -> Dictionary:
	var pool := sellable_products()
	var types := clampi(1 + _rng.randi() % 2 + (1 if stage() >= 5 else 0), 1, mini(3, pool.size()))
	var room := carry_capacity()
	var items := []
	var value := 0
	var total := 0
	for i in types:
		if pool.is_empty() or room <= 0:
			break
		var p: String = pool.pop_at(_rng.randi() % pool.size())
		# Machine goods are slower to make, so couriers ask for fewer of them.
		var most := 2 if Content.RECIPES.has(p) else 3 + mini(stage() / 4, 2)
		var n := mini(_rng.randi_range(1 if types > 1 else 2, most), room)
		room -= n
		total += n
		value += n * price_of(p)
		items.append({"product": p, "need": n, "done": 0})
	var duration := 50.0 + 6.0 * total
	return {
		"items": items, "duration": duration, "time_left": duration,
		"reward": maxi(1, roundi(value * income_mult() * Content.ORDER_PAY)),
	}


func start_order(o: Dictionary) -> void:
	order = o
	order_changed.emit()


func order_active() -> bool:
	return not order.is_empty()


## Units of `product` the courier still waits for.
func order_remaining(product: String) -> int:
	if order.is_empty():
		return 0
	for it in order["items"]:
		if it["product"] == product:
			return int(it["need"]) - int(it["done"])
	return 0


func order_done() -> bool:
	if order.is_empty():
		return false
	for it in order["items"]:
		if int(it["done"]) < int(it["need"]):
			return false
	return true


## Hands one unit to the courier. Returns false when it is not needed.
func order_deliver(product: String) -> bool:
	if order_remaining(product) <= 0:
		return false
	for it in order["items"]:
		if it["product"] == product:
			it["done"] = int(it["done"]) + 1
	order_changed.emit()
	return true


func order_is_fast() -> bool:
	return not order.is_empty() and float(order["time_left"]) >= float(order["duration"]) * 0.5


## Pays the finished order and clears it. Returns the money earned.
func finish_order() -> int:
	if not order_done():
		return 0
	var pay := float(order["reward"])
	if order_is_fast():
		pay *= 1.0 + Content.ORDER_FAST_BONUS
	if boost_active():
		pay *= 2.0
	var count := 0
	for it in order["items"]:
		count += int(it["need"])
	order = {}
	stats["orders"] = int(stats.get("orders", 0)) + 1
	add_money(roundi(pay), "orders")
	add_xp(2 + count)
	quest_event("order", "", 1)
	order_changed.emit()
	return roundi(pay)


func cancel_order() -> void:
	if not order.is_empty():
		order = {}
		order_changed.emit()


## Products that customers can buy (an unlocked shelf exists for them).
func sellable_products() -> Array:
	var out := []
	for s in Content.CHAIN:
		if s["kind"] == "shelf" and unlocked.has(s["id"]):
			out.append(s["product"])
	return out


func staff_count(role: String) -> int:
	var n := 0
	for s in Content.CHAIN:
		if s["kind"] == "staff" and s["role"] == role and unlocked.has(s["id"]):
			n += 1
	return n


# ---------------------------------------------------------------- quests

func start_first_quest() -> void:
	if quest.is_empty():
		_set_next_quest()


func quest_complete() -> bool:
	return not quest.is_empty() and int(quest["progress"]) >= int(quest["goal"])


func quest_event(type: String, product: String, amount: int) -> void:
	if quest.is_empty() or quest_complete():
		return
	if quest["type"] != type:
		return
	if quest.has("product") and quest["product"] != "" and quest["product"] != product:
		return
	quest["progress"] = mini(int(quest["progress"]) + amount, int(quest["goal"]))
	quest_changed.emit()
	if quest_complete():
		quest_completed.emit(int(quest["reward"]))


## Pays out the finished quest and moves to the next one.
func claim_quest() -> int:
	if not quest_complete():
		return 0
	var reward := int(quest["reward"])
	quests_done += 1
	if quest_index < Content.TUTORIAL.size():
		quest_index += 1
	if reward > 0:
		add_money(reward)
	add_xp(2)
	_set_next_quest()
	save_game()
	return reward


func _set_next_quest() -> void:
	if quest_index < Content.TUTORIAL.size():
		quest = Content.TUTORIAL[quest_index].duplicate()
		quest["progress"] = 0
		if not quest.has("product"):
			quest["product"] = ""
		# Skip tutorial steps that are already satisfied (e.g. after a reset of quest data).
		if quest["type"] == "unlock" and unlocked.has("bed_tomato_b"):
			quest["progress"] = quest["goal"]
	else:
		quest = _generate_quest()
	_last_quest_type = quest["type"]
	quest_changed.emit()


func _generate_quest() -> Dictionary:
	var products := sellable_products()
	var options := ["sell", "serve", "earn", "harvest"]
	if level >= 3:
		options.append("vip")
	if orders_available():
		options.append("order")
	if unlocked.has("van"):
		options.append("delivery")
	for id in Content.UPGRADES:
		if not upgrade_maxed(id):
			options.append("upgrade")
			break
	options.erase(_last_quest_type)
	var type: String = options[_rng.randi() % options.size()]
	var q := {"type": type, "progress": 0, "product": "", "reward": 0, "goal": 1, "text": ""}
	var size := stage()
	var scale := (1.0 + 0.35 * (size - 1)) * branch_income_mult()
	match type:
		"sell":
			var p: String = products[_rng.randi() % products.size()]
			q["product"] = p
			q["goal"] = roundi((6 + 2 * size) * clampf(10.0 / float(Content.PRODUCTS[p]["price"]), 0.5, 1.5))
			q["text"] = "Q_SELL"
			q["reward"] = roundi(q["goal"] * price_of(p) * 0.9)
		"harvest":
			var raws := []
			for s in Content.CHAIN:
				if s["kind"] == "producer" and unlocked.has(s["id"]):
					var prod: String = Content.PRODUCERS[s["type"]]["product"]
					if not raws.has(prod):
						raws.append(prod)
			var p2: String = raws[_rng.randi() % raws.size()]
			q["product"] = p2
			q["goal"] = 8 + 2 * size
			q["text"] = "Q_HARVEST"
			q["reward"] = roundi(q["goal"] * price_of(p2) * 0.7)
		"serve":
			q["goal"] = 4 + size
			q["text"] = "Q_SERVE"
			q["reward"] = roundi(q["goal"] * 9 * scale)
		"earn":
			q["goal"] = roundi(80 * scale * (1.0 + 0.35 * (size - 1)) / 10.0) * 10
			q["text"] = "Q_EARN"
			q["reward"] = roundi(q["goal"] * 0.35)
		"vip":
			q["goal"] = 1
			q["text"] = "Q_VIP"
			q["reward"] = roundi(60 * scale)
		"upgrade":
			q["goal"] = 1
			q["text"] = "Q_UPGRADE"
			q["reward"] = roundi(40 * scale)
		"order":
			q["goal"] = 1 if size < 4 else 2
			q["text"] = "Q_ORDER"
			q["reward"] = roundi(35 * scale * q["goal"])
		"delivery":
			q["goal"] = 1 if size < 6 else 2
			q["text"] = "Q_DELIVERY"
			q["reward"] = roundi(45 * scale * q["goal"])
	return q


# ---------------------------------------------------------------- daily gift

## Local calendar day number (changes at local midnight).
func today() -> int:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	return int(floor((now() + bias * 60.0) / 86400.0))


func daily_available() -> bool:
	return quest_index >= Content.TUTORIAL.size() and today() > daily_day


## Calendar slot (0..6) a claim made now would take: consecutive days advance, a missed day restarts.
func daily_slot() -> int:
	if daily_day > 0 and today() == daily_day + 1:
		return daily_streak % Content.DAILY.size()
	return 0


func daily_reward(slot: int) -> int:
	return roundi(float(Content.DAILY[slot]) * (1.0 + 0.3 * (level - 1)) * branch_income_mult())


func claim_daily() -> int:
	if not daily_available():
		return 0
	var slot := daily_slot()
	var amount := daily_reward(slot)
	daily_streak = slot + 1
	daily_day = today()
	add_money(amount)
	save_game()
	return amount


# ---------------------------------------------------------------- offline earnings

func idle_rate_per_second() -> float:
	if not unlocked.has("cashier"):
		return 0.0
	var value := 0.0
	for p in sellable_products():
		value += price_of(p)
	var stockers := staff_count("stocker")
	return value * 0.035 * (1.0 + 0.6 * stockers) * income_mult()


## Adds what the staff earned since `last_time` to the uncollected amount.
func _compute_offline() -> void:
	if last_time <= 0.0:
		return
	var away := clampf(now() - last_time, 0.0, OFFLINE_CAP_SECONDS)
	last_time = now()  # the same absence never counts twice
	if away < 90.0:
		return
	var earned := roundi(away * idle_rate_per_second())
	if earned >= 10:
		offline_earned += earned


func claim_offline(mult: int = 1) -> void:
	if offline_earned > 0:
		add_money(offline_earned * mult)
		offline_earned = 0
		save_game()


# ---------------------------------------------------------------- settings, audio and haptics

func _setup_audio_buses() -> void:
	for bus in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, "Master")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), -11.0)


func set_setting(key: String, value) -> void:
	settings[key] = value
	apply_settings()
	settings_changed.emit()
	save_game()


func apply_settings() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("SFX"), not settings["sound"])
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), not settings["music"])
	var loc: String = settings["locale"]
	if loc == "":
		loc = "tr" if OS.get_locale_language() == "tr" else "en"
	TranslationServer.set_locale(loc)


func left_handed() -> bool:
	return settings["hand"] == "left"


func current_locale() -> String:
	return TranslationServer.get_locale().substr(0, 2)


func vibrate(ms: int = 18) -> void:
	if settings["vibration"] and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


# ---------------------------------------------------------------- persistence

func save_game() -> void:
	last_time = now()
	var data := {
		"v": SAVE_VERSION, "money": money, "xp": xp, "level": level, "unlocked": unlocked,
		"upgrades": upgrades, "pad_paid": pad_paid, "stocks": stocks, "pending_cash": pending_cash,
		"quest": quest, "quest_index": quest_index, "quests_done": quests_done, "stats": stats,
		"settings": settings, "boost_until": boost_until, "boost_ready_at": boost_ready_at,
		"time": last_time, "daily_day": daily_day, "daily_streak": daily_streak,
		"branch": branch, "offline": offline_earned, "business": biz.to_dict(),
	}
	# Write next to the save and swap it in, so a crash mid-write cannot destroy the progress.
	var tmp := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(tmp, SAVE_PATH)


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		_new_game()
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not data is Dictionary:
		_new_game()
		return
	if int(data.get("v", 1)) < SAVE_VERSION:
		# Version 1 saves only had money/unlocks for an older map: keep the money, restart the rest.
		_new_game()
		money = int(data.get("money", 0))
		return
	money = int(data.get("money", 0))
	xp = int(data.get("xp", 0))
	level = maxi(1, int(data.get("level", 1)))
	unlocked = data.get("unlocked", {})
	upgrades = data.get("upgrades", {})
	pad_paid = data.get("pad_paid", {})
	stocks = data.get("stocks", {})
	pending_cash = int(data.get("pending_cash", 0))
	quest = data.get("quest", {})
	quest_index = int(data.get("quest_index", 0))
	quests_done = int(data.get("quests_done", 0))
	stats.merge(data.get("stats", {}), true)
	settings.merge(data.get("settings", {}), true)
	boost_until = float(data.get("boost_until", 0.0))
	boost_ready_at = float(data.get("boost_ready_at", 0.0))
	last_time = float(data.get("time", 0.0))
	daily_day = int(data.get("daily_day", 0))
	daily_streak = int(data.get("daily_streak", 0))
	branch = maxi(0, int(data.get("branch", 0)))
	offline_earned = maxi(0, int(data.get("offline", 0)))
	biz = Business.new(self)
	biz.from_dict(data.get("business", {}))
	_ensure_starting_content()
	_compute_offline()


func _new_game() -> void:
	biz = Business.new(self)
	money = 0
	xp = 0
	level = 1
	unlocked = {}
	upgrades = {}
	pad_paid = {}
	stocks = {}
	pending_cash = 0
	quest = {}
	quest_index = 0
	quests_done = 0
	stats = {"served": 0, "sold": 0, "earned": 0, "vip": 0, "unlocks": 0, "best_streak": 0, "orders": 0, "boosts": 0}
	streak = 0
	branch = 0
	order = {}
	speed_boost_until = 0.0
	boost_until = 0.0
	boost_ready_at = 0.0
	last_time = 0.0
	offline_earned = 0
	daily_day = 0
	daily_streak = 0
	_ensure_starting_content()


func _ensure_starting_content() -> void:
	for s in Content.CHAIN:
		if int(s["cost"]) == 0:
			unlocked[s["id"]] = true


func reset_progress() -> void:
	var keep: Dictionary = settings.duplicate()
	_new_game()
	settings = keep
	save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()
