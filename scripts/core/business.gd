extends RefCounted
## The business side of the game: the calendar and the books, the ups and downs of the economy,
## the team, the branches run by managers and the rivals of Rosacity.
## Only state and rules, no nodes; Game owns the single instance as `Game.biz`.

const City := preload("res://scripts/data/city.gd")
const Content := preload("res://scripts/data/content.gd")

signal month_closed(report: Dictionary)
signal bills_near(amount: int)
signal news(key: String, icon: String, good: bool)  # announced on the screen
signal person_changed(id: String)  # somebody was hired, trained or got another duty
signal goal_reached(district: int, goal: int, reward: int)
signal city_won(reward)  # number one in all of Rosacity

var game: Node

# ---------------------------------------------------------------- persisted state
var month := 1
var clock := 0.0  # seconds into the month
var books := {}  # this month: line -> amount
var last_report := {}
var debt := 0
var climate := "normal"
var forecast := "normal"  # the climate of next month, already in the papers
var climate_left := 0
var fuel_price := 1.0
var policy := "fair"
var campaign_left := 0.0  # seconds
var campaign_month := 0  # month of the last campaign: one per month
var rival_campaign := false
var team := {}  # chain step id -> person
var branches: Array = []  # branches run by a manager
var districts := {}  # district index -> {share, goals}
var van_load := 0  # money the delivery truck is on its way back with
var unread := false  # a month was closed and nobody opened the books yet

var _warned := false
var _rng := RandomNumberGenerator.new()


func _init(g: Node) -> void:
	game = g
	_rng.randomize()


func seed_rng(value: int) -> void:
	_rng.seed = value


# ---------------------------------------------------------------- calendar

func started() -> bool:
	return game.quest_index >= Content.TUTORIAL.size()


## Day of the month, 1..30.
func day() -> int:
	return clampi(1 + int(clock / City.MONTH_SECONDS * 30.0), 1, 30)


func tick(delta: float) -> void:
	if not started():
		return
	campaign_left = maxf(0.0, campaign_left - delta)
	clock += delta
	if not _warned and day() >= City.WARN_DAY:
		_warned = true
		if bills_total() > 0:
			bills_near.emit(bills_total())
	if clock >= City.MONTH_SECONDS:
		close_month()


# ---------------------------------------------------------------- books

func book(line: String, amount: int) -> void:
	books[line] = int(books.get(line, 0)) + amount


func line(id: String) -> int:
	return int(books.get(id, 0))


func income_of(b: Dictionary) -> int:
	var n := 0
	for l in City.INCOME_LINES:
		n += int(b.get(l, 0))
	return n


func expenses_of(b: Dictionary) -> int:
	var n := 0
	for l in City.EXPENSE_LINES:
		n += int(b.get(l, 0))
	return n


## How much of the shop is built, 0..1.
func size() -> float:
	return float(game.built_count()) / game.buildable_count()


## What the shop owes at the end of this month, line by line. The first month is on the house.
func bills() -> Dictionary:
	if month <= 1:
		return {}
	var k: float = game.branch_bill_mult()
	var power := 0.0
	var water := 0.0
	for s in Content.CHAIN:
		if not game.unlocked.has(s["id"]):
			continue
		match s["kind"]:
			"shelf":
				power += City.POWER["fridge" if s["product"] in ["milk", "cheese"] else "shelf"]
			"machine", "register":
				power += City.POWER[s["kind"]]
			"producer":
				water += City.WATER[s["type"]]
	var wages := 0
	for id in team:
		wages += wage(team[id])
	var rent: float = City.RENT_FULL * (City.RENT_MIN + (1.0 - City.RENT_MIN) * pow(size(), City.RENT_CURVE))
	return {"rent": roundi(rent * k), "power": roundi(power * k), "water": roundi(water * k), "wages": wages}


func bills_total() -> int:
	var n := 0
	var due := bills()
	for l in due:
		n += int(due[l])
	return n


## Takes what the shop has; the rest becomes debt, up to a limit nobody can drown in.
func pay(amount: int) -> void:
	debt += game.charge(amount)
	debt = mini(debt, maxi(roundi(bills_total() * City.DEBT_CAP), 0))


## Part of an income that goes straight to the debt.
func debt_part(amount: int) -> int:
	var part := mini(debt, ceili(amount * City.DEBT_SHARE))
	debt -= part
	return part


func close_month() -> void:
	var from_branches := 0
	for b in branches:
		from_branches += _close_branch(b)
	if from_branches > 0:
		game.add_money(from_branches, "branches")
	elif from_branches < 0:
		book("branches", from_branches)
		pay(-from_branches)
	var due := bills()
	var total := bills_total()
	for l in due:
		book(l, int(due[l]))
	pay(total)
	last_report = books.duplicate()
	last_report["month"] = month
	last_report["climate"] = climate
	books = {}
	clock = 0.0
	month += 1
	unread = true
	_warned = false
	_tire_people()
	_move_economy()
	_move_rivals()
	month_closed.emit(last_report)
	game.save_game()


# ---------------------------------------------------------------- the economy

func _move_economy() -> void:
	fuel_price = clampf(fuel_price + _rng.randf_range(-0.22, 0.25), City.FUEL_RANGE.x, City.FUEL_RANGE.y)
	if forecast != "normal":
		climate = forecast
		forecast = "normal"
		climate_left = 1
		news.emit("NEWS_" + climate.to_upper(), City.CLIMATES[climate]["icon"], climate == "boom")
		return
	climate_left -= 1
	if climate != "normal" and climate_left <= 0:
		climate = "normal"
		news.emit("NEWS_NORMAL", "happy", true)
		return
	if month >= City.CLIMATE_FROM_MONTH and game.stage() >= 4 and _rng.randf() < City.CLIMATE_CHANCE:
		forecast = "slump" if _rng.randf() < City.SLUMP_SHARE else "boom"
		news.emit("NEWS_SOON_" + forecast.to_upper(), "news", forecast == "boom")


## How many people come: the economy, the prices, the share of the neighbourhood and campaigns.
func customer_flow() -> float:
	var f: float = City.CLIMATES[climate]["flow"] * (City.SHARE_FLOW.x + City.SHARE_FLOW.y * share())
	f *= City.POLICIES[policy]["slump" if climate == "slump" else "flow"]
	if campaign_left > 0.0:
		f *= City.CAMPAIGN_FLOW
	if rival_campaign:
		f *= City.RIVAL_CAMPAIGN_FLOW
	return f


func basket_mult() -> float:
	return City.CLIMATES[climate]["basket"]


## Share of people who come in, look around and leave because money is short.
func broke_chance() -> float:
	return City.CLIMATES[climate]["broke"]


func price_mult() -> float:
	return City.POLICIES[policy]["price"] * (1.0 + (City.LEADER_BONUS if is_leader(district()) else 0.0))


# ---------------------------------------------------------------- campaigns

func campaign_cost() -> int:
	return game.nice_cost(City.CAMPAIGN_COST * (0.5 + 0.4 * game.stage()) * game.branch_income_mult())


func can_campaign() -> bool:
	return started() and campaign_month != month and game.money >= campaign_cost()


func start_campaign() -> bool:
	if not can_campaign() or not game.spend(campaign_cost(), "ads"):
		return false
	campaign_month = month
	campaign_left = City.CAMPAIGN_SECONDS
	_add_share(district(), City.CAMPAIGN_SHARE)
	game.save_game()
	return true


# ---------------------------------------------------------------- own deliveries

## Fuel for one trip.
func fuel_cost() -> int:
	return maxi(1, roundi(City.VAN_FUEL * (0.8 + 0.22 * game.stage()) * fuel_price * game.branch_income_mult()))


func van_capacity() -> int:
	return City.VAN_CAPACITY + 2 * (int(person("van")["s2"]) - 3 if team.has("van") else 0)


func van_trip_time() -> float:
	return City.VAN_TRIP * (1.0 + slack_chance("van")) / work_speed("van")


func van_value(products: Array) -> int:
	return roundi(game.sale_value(products, false) * City.VAN_PAY / price_mult())


# ---------------------------------------------------------------- people

## Somebody new. `points` is what the two skills and the effort add up to; `taken` are names that
## are in use besides those of the team and the managers.
func make_person(role: String, points: int, taken: Array = []) -> Dictionary:
	var v := [1, 1, 1]
	var left := clampi(points, 3, 15) - 3
	while left > 0:
		var i := _rng.randi() % 3
		if v[i] < City.SKILL_MAX:
			v[i] += 1
			left -= 1
	var used := taken.duplicate()
	for id in team:
		used.append(team[id]["name"])
	for b in branches:
		used.append(b["manager"]["name"])
	var names: Array = City.NAMES.filter(func(n): return not used.has(n))
	if names.is_empty():
		names = City.NAMES
	return {"name": names[_rng.randi() % names.size()], "look": _rng.randi() % 1000, "role": role,
		"s1": v[0], "s2": v[1], "effort": v[2], "duty": "auto"}


## The employee of a chain step. Shops from before there were names get their people here.
func person(id: String) -> Dictionary:
	if not team.has(id):
		var step := Content.chain_step(id)
		team[id] = make_person(str(step.get("role", "stocker")), 9)
	return team[id]


func points_of(p: Dictionary) -> int:
	return int(p["s1"]) + int(p["s2"]) + int(p["effort"])


## Monthly wage: better people and bigger shops cost more.
func wage(p: Dictionary) -> int:
	var skill := 0.4 + 0.2 * points_of(p) / 3.0
	var grown := City.WAGE_GROWTH.x + City.WAGE_GROWTH.y * pow(size(), City.WAGE_CURVE) if p["role"] != "manager" else 1.0
	return maxi(1, roundi(float(City.WAGES[p["role"]]) * skill * grown * game.branch_bill_mult()))


## Walking, scanning or driving speed of an employee (1 = average).
func work_speed(id: String) -> float:
	return (0.7 + 0.1 * int(person(id)["s1"])) * (City.DEBT_WORK if debt > 0 else 1.0)


func carry_bonus(id: String) -> int:
	return int(person(id)["s2"]) - 3


## Extra tip share a friendly cashier earns.
func smile_bonus() -> float:
	return 0.04 * (int(person("cashier")["s2"]) - 1) if team.has("cashier") else 0.0


func slack_chance(id: String) -> float:
	return City.SLACK_CHANCE[clampi(int(person(id)["effort"]), 0, City.SKILL_MAX)]


func hire(id: String, p: Dictionary) -> void:
	team[id] = p
	person_changed.emit(id)


## Three applicants: a cheap one, an average one and a good one.
func candidates(role: String) -> Array:
	var out := []
	for points in [_rng.randi_range(6, 7), _rng.randi_range(8, 10), _rng.randi_range(11, 12)]:
		var p := make_person(role, points, out.map(func(o): return o["name"]))
		if not out.is_empty():
			p["look"] = int(out.back()["look"]) + 1  # the next look differs in hair, cap and skin
		out.append(p)
	return out


func severance(p: Dictionary) -> int:
	return roundi(wage(p) * City.SEVERANCE_WAGES)


## Lets the employee of a step (or the manager of a branch) go and puts somebody else in.
func replace(id: String, p: Dictionary) -> void:
	var old := staff_member(id)
	var cost := severance(old)
	book("wages", cost)
	pay(cost)
	p["duty"] = old["duty"]
	if id.begins_with("branch:"):
		branches[int(id.get_slice(":", 1))]["manager"] = p
	else:
		team[id] = p
	person_changed.emit(id)
	game.save_game()


## Team member or manager: "stocker_1", "branch:0".
func staff_member(id: String) -> Dictionary:
	if id.begins_with("branch:"):
		return branches[int(id.get_slice(":", 1))]["manager"]
	return person(id)


## The skill a training would raise, or "" when there is nothing left to learn.
func trainable(p: Dictionary) -> String:
	var low := "s1" if int(p["s1"]) <= int(p["s2"]) else "s2"
	return low if int(p[low]) < City.SKILL_MAX else ""


func train_cost(p: Dictionary) -> int:
	return game.nice_cost(City.TRAIN_COST * pow(City.TRAIN_GROWTH, int(p["s1"]) + int(p["s2"])) * game.branch_cost_mult())


func train(id: String) -> bool:
	var p := staff_member(id)
	var skill := trainable(p)
	if skill == "" or not game.spend(train_cost(p), "invest"):
		return false
	p[skill] = int(p[skill]) + 1
	person_changed.emit(id)
	game.save_game()
	return true


func bonus_cost(p: Dictionary) -> int:
	return maxi(1, roundi(wage(p) * City.BONUS_WAGES))


## A bonus: the employee tries harder.
func give_bonus(id: String) -> bool:
	var p := staff_member(id)
	if int(p["effort"]) >= City.SKILL_MAX or not game.spend(bonus_cost(p), "wages"):
		return false
	p["effort"] = int(p["effort"]) + 1
	person_changed.emit(id)
	game.save_game()
	return true


func next_duty(id: String) -> void:
	var p := person(id)
	var i := City.DUTIES.find(p["duty"])
	for k in City.DUTIES.size():
		i = (i + 1) % City.DUTIES.size()
		var d: String = City.DUTIES[i]
		if (d == "machines" and _count("machine") == 0) or (d == "delivery" and not game.unlocked.has("van")):
			continue
		p["duty"] = d
		break
	person_changed.emit(id)
	game.save_game()


## How much an employee likes a kind of job: "shelves", "machines" or "delivery".
func duty_factor(id: String, kind: String) -> float:
	return City.DUTY_FOCUS if person(id)["duty"] == kind else 1.0


## Whether somebody has stopped trying and needs a word, a bonus or a replacement.
func has_slacker() -> bool:
	for id in team:
		if int(team[id]["effort"]) <= 1:
			return true
	for b in branches:
		if int(b["manager"]["effort"]) <= 1:
			return true
	return false


func _count(kind: String) -> int:
	var n := 0
	for s in Content.CHAIN:
		if s["kind"] == kind and game.unlocked.has(s["id"]):
			n += 1
	return n


## Some people lose interest over time, more of them when the wages are late.
func _tire_people() -> void:
	var all := team.keys()
	for i in branches.size():
		all.append("branch:%d" % i)
	for id in all:
		var p := staff_member(id)
		if int(p["effort"]) > 1 and _rng.randf() < (City.TIRED_IN_DEBT if debt > 0 else City.TIRED_CHANCE):
			p["effort"] = int(p["effort"]) - 1
			person_changed.emit(id)


# ---------------------------------------------------------------- old branches

## Called before a new branch opens: the best employee stays behind as the manager of this one.
func leave_branch() -> void:
	var boss := {}
	for id in team:
		if boss.is_empty() or points_of(team[id]) > points_of(boss):
			boss = team[id]
	if boss.is_empty():
		boss = make_person("manager", 9)
	boss["role"] = "manager"
	boss["duty"] = "auto"
	branches.append({"index": game.branch, "level": 0, "manager": boss, "income": 0, "expense": 0})
	team = {}
	books = {}
	last_report = {}
	clock = 0.0
	debt = 0
	campaign_left = 0.0
	van_load = 0
	rival_campaign = false
	_warned = false


## Monthly turnover and costs of a branch as things stand now.
func branch_forecast(b: Dictionary) -> Dictionary:
	var m: Dictionary = b["manager"]
	var d := int(b["index"]) % Content.BRANCHES.size()
	var base := City.BRANCH_GROSS * (1.0 + City.BRANCH_LEVEL * int(b["level"])) * pow(Content.BRANCH_INCOME, int(b["index"]))
	var gross: float = base * City.CLIMATES[climate]["flow"] * (0.6 + 0.8 * share(d))
	gross *= 0.55 + 0.08 * int(m["s1"]) + 0.07 * int(m["effort"])
	if is_leader(d):
		gross *= 1.0 + City.LEADER_BONUS
	var costs := base * City.BRANCH_BILLS * (1.15 - 0.05 * int(m["s2"]))
	costs += wage(m) * pow(Content.BRANCH_BILL_GROWTH, int(b["index"]) - game.branch)
	return {"income": roundi(gross), "expense": roundi(costs)}


func _close_branch(b: Dictionary) -> int:
	var r := branch_forecast(b)
	b["income"] = r["income"]
	b["expense"] = r["expense"]
	return r["income"] - r["expense"]


func invest_cost(b: Dictionary) -> int:
	return game.nice_cost(City.BRANCH_INVEST * pow(City.BRANCH_INVEST_GROWTH, int(b["level"])) * pow(Content.BRANCH_INCOME, int(b["index"])))


func invest(i: int) -> bool:
	var b: Dictionary = branches[i]
	if int(b["level"]) >= City.BRANCH_LEVEL_MAX or not game.spend(invest_cost(b), "invest"):
		return false
	b["level"] = int(b["level"]) + 1
	game.save_game()
	return true


# ---------------------------------------------------------------- Rosacity

func district() -> int:
	return game.branch % Content.BRANCHES.size()


func _district(d: int) -> Dictionary:
	if not districts.has(d):
		districts[d] = {"share": City.SHARE_START, "goals": 0}
	return districts[d]


## Part of a neighbourhood that shops with the player, 0..1 (this one by default).
func share(d := -1) -> float:
	d = district() if d < 0 else d
	return float(_district(d)["share"]) if districts.has(d) or d == district() else 0.0


## Part of the whole city.
func city_share() -> float:
	var n := 0.0
	for d in Content.BRANCHES.size():
		n += share(d)
	return n / Content.BRANCHES.size()


func is_leader(d: int) -> bool:
	return districts.has(d) and int(districts[d]["goals"]) >= City.GOALS.size()


## Number one in every neighbourhood: the big goal of the game.
func leads_city() -> bool:
	return range(Content.BRANCHES.size()).all(func(d): return is_leader(d))


## The next share to reach in a neighbourhood (the last goal once all are done).
func next_goal(d: int) -> float:
	return City.GOALS[mini(int(_district(d)["goals"]), City.GOALS.size() - 1)]


## Every customer spreads the word, good or bad.
func on_service(happy: bool) -> void:
	if not started():
		return
	if happy:
		_add_share(district(), City.SHARE_HAPPY * (1.0 - share()) * float(City.POLICIES[policy]["share"]))
	else:
		_add_share(district(), -City.SHARE_UNHAPPY)


func _add_share(d: int, amount: float) -> void:
	var it := _district(d)
	var low := City.LEADER_FLOOR if is_leader(d) else City.SHARE_RANGE.x
	it["share"] = clampf(float(it["share"]) + amount, low, City.SHARE_RANGE.y)
	while int(it["goals"]) < City.GOALS.size() and float(it["share"]) >= City.GOALS[int(it["goals"])]:
		var g := int(it["goals"])
		it["goals"] = g + 1
		var reward: int = game.nice_cost(City.GOAL_REWARDS[g] * game.branch_income_mult())
		game.add_money(reward, "other")
		goal_reached.emit(d, g, reward)
		if is_leader(d) and leads_city():
			var prize: int = game.nice_cost(City.CITY_REWARD * game.branch_income_mult())
			game.add_money(prize, "other")
			city_won.emit(prize)


## Once a month the rivals win some people back, now and then with a campaign of their own.
func _move_rivals() -> void:
	for d in districts:
		var lost: float = City.SHARE_PRESSURE.x + City.SHARE_PRESSURE.y * share(d)
		if d != district():
			# Managers hold the place: good ones win people over, lazy ones lose them.
			lost = 0.0
			for b in branches:
				if int(b["index"]) % Content.BRANCHES.size() == d:
					lost -= 0.006 * (int(b["manager"]["s1"]) + int(b["manager"]["effort"]) - 6)
		_add_share(d, -lost)
	rival_campaign = started() and month >= City.CLIMATE_FROM_MONTH and _rng.randf() < City.RIVAL_CAMPAIGN_CHANCE
	if rival_campaign:
		_add_share(district(), -City.RIVAL_CAMPAIGN_SHARE)
		news.emit("NEWS_RIVAL", "megaphone", false)


# ---------------------------------------------------------------- persistence

const SAVED := ["month", "clock", "books", "last_report", "debt", "climate", "forecast", "climate_left", "fuel_price",
	"policy", "campaign_left", "campaign_month", "rival_campaign", "team", "branches", "van_load", "unread"]


func to_dict() -> Dictionary:
	var d := {}
	for k in SAVED:
		d[k] = get(k)
	d["districts"] = districts
	return d


## JSON only knows floats and text keys; the setters of typed variables turn numbers back.
func from_dict(d: Dictionary) -> void:
	for k in SAVED:
		if d.has(k) and (typeof(d[k]) == typeof(get(k)) or (d[k] is float and get(k) is int)):
			set(k, d[k])
	districts = {}
	for k in d.get("districts", {}):
		var it: Dictionary = d["districts"][k]
		districts[int(k)] = {"share": float(it.get("share", City.SHARE_START)), "goals": int(it.get("goals", 0))}
	if not City.CLIMATES.has(climate):
		climate = "normal"
	if not City.CLIMATES.has(forecast):
		forecast = "normal"
	if not City.POLICIES.has(policy):
		policy = "fair"
	_warned = day() >= City.WARN_DAY
