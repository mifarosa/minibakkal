extends Node
## Global game state: economy, progression (XP, unlocks, upgrades, quests), settings and persistence.

const Content := preload("res://scripts/data/content.gd")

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

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 2
const BOOST_DURATION := 60.0
const BOOST_COOLDOWN := 300.0
const OFFLINE_CAP_SECONDS := 2.0 * 3600.0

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
var stats := {"served": 0, "sold": 0, "earned": 0, "vip": 0, "unlocks": 0, "best_streak": 0}
var settings := {"sound": true, "music": true, "vibration": true, "locale": ""}
var boost_until := 0.0
var boost_ready_at := 0.0
var last_time := 0.0
var daily_day := 0  # local day number of the last claimed daily gift
var daily_streak := 0  # calendar slot (1..7) of the last claim

# ---------------------------------------------------------------- runtime state
var move_vec := Vector2.ZERO  # set by the virtual joystick
var speed_boost_until := 0.0
var streak := 0  # happy customers in a row (resets when someone leaves unhappy)
var offline_earned := 0  # set on load, consumed by the welcome panel
var sim_time := -1.0  # simulated clock for headless tools; negative means real time
var _last_quest_type := ""
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_setup_audio_buses()
	load_game()
	apply_settings()


## Seconds since the epoch. Tools that fast-forward the game drive the clock through `sim_time`.
func now() -> float:
	return sim_time if sim_time >= 0.0 else Time.get_unix_time_from_system()


# ---------------------------------------------------------------- economy

func add_money(amount: int) -> void:
	if amount == 0:
		return
	money += amount
	if amount > 0:
		stats["earned"] = int(stats["earned"]) + amount
		quest_event("earn", "", amount)
	money_changed.emit(money, amount)


func spend(amount: int) -> bool:
	if amount > money:
		return false
	money -= amount
	money_changed.emit(money, -amount)
	return true


func price_of(product: String) -> int:
	return int(Content.PRODUCTS[product]["price"])


## Money a customer pays for a basket.
func sale_value(items: Array, vip: bool) -> int:
	var total := 0.0
	for p in items:
		total += price_of(p)
	total *= income_mult()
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
	streak_changed.emit(streak, false)


func break_streak() -> void:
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
		var reward := 40 + 25 * level
		add_money(reward)
		leveled_up.emit(level, reward)
	xp_changed.emit(xp, xp_needed(), level)


# ---------------------------------------------------------------- upgrades

func upgrade_level(id: String) -> int:
	return int(upgrades.get(id, 0))


func upgrade_cost(id: String) -> int:
	var u: Dictionary = Content.UPGRADES[id]
	return roundi(float(u["base"]) * pow(float(u["growth"]), upgrade_level(id)))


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
	var s := 5.4 * (1.0 + 0.09 * upgrade_level("speed"))
	if now() < speed_boost_until:
		s *= 1.45
	return s


func carry_capacity() -> int:
	return 6 + 2 * upgrade_level("capacity")


## Multiplier applied to production times (lower is faster).
func farm_time_mult() -> float:
	return 1.0 / (1.0 + 0.2 * upgrade_level("farm"))


func income_mult() -> float:
	return 1.0 + 0.2 * upgrade_level("income")


func staff_speed() -> float:
	return 3.4 * (1.0 + 0.14 * upgrade_level("staff"))


func staff_capacity() -> int:
	return 3 + upgrade_level("staff")


## Multiplier applied to the customer spawn interval (lower means more customers).
func spawn_interval_mult() -> float:
	return 1.0 / (1.0 + 0.16 * upgrade_level("marketing"))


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
	boost_changed.emit()
	save_game()
	return true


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
	if not step.is_empty() and int(step["cost"]) > 0:
		add_xp(3 + int(step["cost"]) / 60)
		quest_event("unlock", "", 1)
	unlocked_changed.emit(id)
	save_game()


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
	for id in Content.UPGRADES:
		if not upgrade_maxed(id):
			options.append("upgrade")
			break
	options.erase(_last_quest_type)
	var type: String = options[_rng.randi() % options.size()]
	var q := {"type": type, "progress": 0, "product": "", "reward": 0, "goal": 1, "text": ""}
	var scale := 1.0 + 0.35 * (level - 1)
	match type:
		"sell":
			var p: String = products[_rng.randi() % products.size()]
			q["product"] = p
			q["goal"] = roundi((6 + 2 * level) * clampf(10.0 / price_of(p), 0.5, 1.5))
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
			q["goal"] = 8 + 2 * level
			q["text"] = "Q_HARVEST"
			q["reward"] = roundi(q["goal"] * price_of(p2) * 0.7)
		"serve":
			q["goal"] = 4 + level
			q["text"] = "Q_SERVE"
			q["reward"] = roundi(q["goal"] * 9 * scale)
		"earn":
			q["goal"] = roundi(80 * scale * scale / 10.0) * 10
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
	return roundi(float(Content.DAILY[slot]) * (1.0 + 0.3 * (level - 1)))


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


func _compute_offline() -> void:
	offline_earned = 0
	if last_time <= 0.0:
		return
	var away := clampf(now() - last_time, 0.0, OFFLINE_CAP_SECONDS)
	if away < 90.0:
		return
	offline_earned = roundi(away * idle_rate_per_second())
	if offline_earned < 10:
		offline_earned = 0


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
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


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
	_ensure_starting_content()
	_compute_offline()


func _new_game() -> void:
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
	stats = {"served": 0, "sold": 0, "earned": 0, "vip": 0, "unlocks": 0, "best_streak": 0}
	streak = 0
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
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		save_game()
