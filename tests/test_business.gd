extends "res://tests/test_case.gd"
## The business side: calendar, bills, debt, slumps, staff, branches and the race for Rosacity.

const Content := preload("res://scripts/data/content.gd")
const City := preload("res://scripts/data/city.gd")


## A shop past the tutorial with everything in `ids` built (all of the chain by default).
func _shop(ids: Array = []) -> void:
	Game._new_game()
	Game.biz.seed_rng(11)
	Game.quest_index = Content.TUTORIAL.size()
	Game.quest = {}
	for s in Content.CHAIN:
		if ids.is_empty() or s["id"] in ids:
			Game.unlocked[s["id"]] = true
			if s.has("role"):
				Game.biz.person(s["id"])


func _end_month() -> void:
	var m: int = Game.biz.month
	Game.biz.tick(City.MONTH_SECONDS)
	check_eq(Game.biz.month, m + 1, "a month passes")


func test_calendar_waits_for_the_tutorial() -> void:
	Game._new_game()
	Game.biz.tick(1000.0)
	check_eq(Game.biz.month, 1, "no months during the tutorial")
	check_eq(Game.biz.day(), 1, "still the first day")
	_shop()
	Game.biz.tick(City.MONTH_SECONDS * 0.5)
	check_eq(Game.biz.day(), 16, "half a month is day 16")


func test_first_month_is_free_then_bills_come() -> void:
	_shop()
	Game.money = 100000
	check_eq(Game.biz.bills_total(), 0, "nothing to pay in the first month")
	_end_month()
	check_eq(Game.money, 100000, "the first month costs nothing")
	var due: Dictionary = Game.biz.bills()
	for l in ["rent", "power", "water", "wages"]:
		check(int(due[l]) > 0, "%s has to be paid" % l)
	var total: int = Game.biz.bills_total()
	_end_month()
	check_eq(Game.money, 100000 - total, "all bills are taken at the end of the month")
	check_eq(int(Game.biz.last_report["rent"]), int(due["rent"]), "the report shows the rent")
	check_eq(Game.biz.debt, 0, "no debt when there is enough money")


func test_bills_grow_with_the_shop() -> void:
	_shop(["cashier", "bed_tomato_b", "coop_a", "shelf_egg"])
	Game.biz.month = 2
	var small: int = Game.biz.bills_total()
	_shop()
	Game.biz.month = 2
	check(Game.biz.bills_total() > small * 6, "a full shop pays much more than a small one")
	check(small > 0 and small < 150, "a small shop pays little (%d)" % small)


func test_debt_is_limited_and_paid_back() -> void:
	_shop()
	Game.biz.month = 2
	Game.money = 10
	for i in 12:
		_end_month()
	check(Game.money >= 0, "money never goes below zero")
	check(Game.biz.debt > 0, "unpaid bills become debt")
	check(Game.biz.debt <= Game.biz.bills_total() * City.DEBT_CAP + 1, "debt has a limit")
	var debt: int = Game.biz.debt
	Game.money = 0
	Game.add_money(100)
	check_eq(Game.money, 50, "half of an income stays")
	check_eq(Game.biz.debt, debt - 50, "the other half pays the debt")
	Game.add_money(debt * 3)
	check_eq(Game.biz.debt, 0, "enough income clears the debt")


func test_books_add_up() -> void:
	_shop()
	Game.biz.month = 2
	Game.money = 50000
	Game.add_money(300, "sales")
	Game.add_money(70, "orders")
	Game.spend(500)
	check_eq(Game.biz.income_of(Game.biz.books), 370, "income lines add up")
	check_eq(Game.biz.expenses_of(Game.biz.books), 0, "building is not a running cost")
	check_eq(Game.biz.line("invest"), 500, "it is listed as an investment")
	var due: int = Game.biz.bills_total()
	_end_month()
	check_eq(Game.biz.expenses_of(Game.biz.last_report), due, "costs of the closed month")
	check(Game.biz.books.is_empty(), "a new page starts")


func test_slumps_are_announced_and_end() -> void:
	_shop()
	Game.level = 8
	Game.money = 10_000_000
	var seen := {"normal": 0, "slump": 0, "boom": 0}
	var last_forecast := "normal"
	var last := "normal"
	for i in 200:
		_end_month()
		var c: String = Game.biz.climate
		seen[c] += 1
		if c != "normal":
			check_eq(last_forecast, c, "month %d: %s was in the papers a month before" % [i, c])
			check_eq(last, "normal", "no two hard months in a row")
		last = c
		last_forecast = Game.biz.forecast
	check(seen["slump"] > 15 and seen["boom"] > 10, "both happen: %s" % seen)
	check(seen["normal"] > seen["slump"] + seen["boom"], "calm months are the rule: %s" % seen)
	Game.biz.climate = "normal"
	var calm: float = Game.biz.customer_flow()
	Game.biz.climate = "slump"
	check(Game.biz.customer_flow() < calm * 0.7, "a slump keeps customers away")
	Game.biz.policy = "cheap"
	check(Game.biz.customer_flow() > calm * 0.8, "low prices bring most of them back")


func test_staff_skills_matter() -> void:
	_shop()
	var p: Dictionary = Game.biz.person("stocker_1")
	p["s1"] = 1
	p["s2"] = 1
	p["effort"] = 1
	var slow: float = Game.biz.work_speed("stocker_1")
	var cheap: int = Game.biz.wage(p)
	check(Game.biz.has_slacker(), "no effort is reported")
	Game.money = 1_000_000
	for i in 8:
		check(Game.biz.train("stocker_1"), "training %d works" % i)
	check(not Game.biz.train("stocker_1"), "nothing left to learn")
	check(Game.biz.give_bonus("stocker_1"), "a bonus works")
	check_eq(int(p["effort"]), 2, "and raises effort")
	check(Game.biz.work_speed("stocker_1") > slow * 1.3, "trained people are faster")
	check(Game.biz.wage(p) > cheap, "and cost more")
	check(Game.biz.slack_chance("stocker_1") > 0.0, "somebody with little effort slacks off")
	p["effort"] = 5
	check_eq(Game.biz.slack_chance("stocker_1"), 0.0, "somebody with full effort never does")


func test_firing_and_hiring() -> void:
	_shop()
	Game.money = 5000
	var old: Dictionary = Game.biz.person("cashier")
	var applicants: Array = Game.biz.candidates("cashier")
	check_eq(applicants.size(), 3, "three applicants")
	var names := {}
	for a in applicants:
		names[a["name"]] = true
		for k in ["s1", "s2", "effort"]:
			check(int(a[k]) >= 1 and int(a[k]) <= City.SKILL_MAX, "%s in range" % k)
	check_eq(names.size(), 3, "three different people")
	check(Game.biz.wage(applicants[0]) < Game.biz.wage(applicants[2]), "better people ask for more")
	var cost: int = Game.biz.severance(old)
	Game.biz.replace("cashier", applicants[1])
	check_eq(Game.biz.person("cashier")["name"], applicants[1]["name"], "the new one has the job")
	check_eq(Game.money, 5000 - cost, "severance is paid")
	Game.money = 0
	Game.biz.replace("cashier", applicants[2])
	check_eq(Game.money, 0, "somebody can always be fired, even without money")


func test_duties_skip_what_is_missing() -> void:
	_shop(["cashier", "stocker_1"])
	var seen := {}
	for i in 4:
		Game.biz.next_duty("stocker_1")
		seen[Game.biz.person("stocker_1")["duty"]] = true
	check(not seen.has("delivery") and not seen.has("machines"), "no truck and no machine yet: %s" % [seen.keys()])
	_shop()
	seen = {}
	for i in 4:
		Game.biz.next_duty("stocker_1")
		seen[Game.biz.person("stocker_1")["duty"]] = true
	check_eq(seen.size(), City.DUTIES.size(), "every duty can be given in a full shop")


func test_a_branch_goes_on_under_a_manager() -> void:
	_shop()
	var best: Dictionary = Game.biz.person("stocker_2")
	best["s1"] = 5
	best["s2"] = 5
	best["effort"] = 5
	Game.money = Game.branch_cost() + 100
	check(Game.open_branch(), "the branch opens")
	check_eq(Game.biz.branches.size(), 1, "the old shop is kept")
	check_eq(Game.biz.branches[0]["manager"]["name"], best["name"], "the best employee becomes its manager")
	check(Game.biz.team.is_empty(), "the new shop starts without a team")
	Game.biz.month = 3
	Game.money = 100000
	var r: Dictionary = Game.biz.branch_forecast(Game.biz.branches[0])
	check(int(r["income"]) > int(r["expense"]), "a good manager makes a profit")
	_end_month()
	check(int(Game.biz.last_report["branches"]) > 0, "it is in the books")
	check(Game.biz.invest(0), "the branch can be expanded")
	Game.biz.climate = "normal"
	check(int(Game.biz.branch_forecast(Game.biz.branches[0])["income"]) > int(r["income"]), "a bigger branch earns more")


func test_share_follows_service() -> void:
	_shop()
	var s: float = Game.biz.share()
	for i in 40:
		Game.add_streak()
	check(Game.biz.share() > s + 0.05, "happy customers bring more")
	var up: float = Game.biz.share()
	for i in 40:
		Game.break_streak()
	check(Game.biz.share() < up, "unhappy ones go to the rival")
	Game.money = 100000
	up = Game.biz.share()
	check(Game.biz.start_campaign(), "a campaign can be started")
	check(Game.biz.share() > up, "and wins people")
	check(not Game.biz.start_campaign(), "only once a month")


func test_goals_and_leadership() -> void:
	_shop()
	var goals := []
	var cb := func(_d: int, g: int, _r: int): goals.append(g)
	Game.biz.goal_reached.connect(cb)
	Game.biz.policy = "fair"
	var before: float = Game.biz.price_mult()
	for i in 1500:
		Game.add_streak()
	check_eq(goals, [0, 1, 2], "every goal is reached once")
	check(Game.biz.is_leader(Game.biz.district()), "number one in the end")
	check(Game.biz.price_mult() > before, "which pays")
	for i in 1500:
		Game.break_streak()
	check(Game.biz.share() >= City.LEADER_FLOOR - 0.001, "a leader never falls all the way back")


func test_the_whole_city_can_be_won() -> void:
	_shop()
	var won := []
	Game.biz.city_won.connect(func(r: int): won.append(r))
	for d in Content.BRANCHES.size():
		check(won.is_empty(), "not before the last neighbourhood")
		Game.biz._add_share(d, 0.8)
	check_eq(won.size(), 1, "number one everywhere wins the city, once")
	check(Game.biz.leads_city(), "and it is remembered")
	Game.biz._add_share(0, 0.1)
	check_eq(won.size(), 1, "it is not paid twice")


func test_truck_pays_more_than_its_fuel() -> void:
	_shop()
	for month in 30:
		Game.biz._move_economy()
		check(Game.biz.fuel_price >= City.FUEL_RANGE.x and Game.biz.fuel_price <= City.FUEL_RANGE.y, "fuel stays in range")
		check(Game.biz.van_value(["tomato", "tomato", "egg", "egg"]) > Game.biz.fuel_cost() * 0.5, "even a small load is no disaster")
		check(Game.biz.van_value(["tomato", "egg", "corn", "milk", "corn", "corn", "egg", "milk"]) > Game.biz.fuel_cost(), "a normal load pays for the fuel")


## Nothing the player can choose may turn into a trap in a later branch.
func test_choices_pay_back_in_every_branch() -> void:
	for n in [0, 3, 6, 9]:
		_shop()
		Game.branch = n + 1
		Game.biz.climate = "normal"
		Game.biz._district(n % Content.BRANCHES.size())["share"] = 0.5
		var b := {"index": n, "level": 0, "income": 0, "expense": 0,
			"manager": {"name": "Can", "role": "manager", "s1": 3, "s2": 3, "effort": 3, "look": 0, "duty": "auto"}}
		for level in City.BRANCH_LEVEL_MAX:
			b["level"] = level
			var cost: int = Game.biz.invest_cost(b)
			var now: Dictionary = Game.biz.branch_forecast(b)
			b["level"] = level + 1
			var then: Dictionary = Game.biz.branch_forecast(b)
			var gain: int = (int(then["income"]) - int(then["expense"])) - (int(now["income"]) - int(now["expense"]))
			check(gain > 0 and cost < gain * 20, "branch %d, step %d is worth it: %d for %d a month" % [n, level + 1, cost, gain])
		Game.branch = n
		Game.biz.month = 5
		var month_sales: float = 13000.0 * Game.branch_income_mult()  # a full shop, from tools/pace.gd
		check(Game.biz.bills_total() < month_sales * 0.55, "branch %d: a full shop earns its bills (%d)" % [n, Game.biz.bills_total()])
		check(Game.biz.campaign_cost() < month_sales * 0.1, "branch %d: a campaign costs less than it brings" % n)
		Game.biz.fuel_price = City.FUEL_RANGE.y
		var load_up := []
		load_up.resize(Game.biz.van_capacity())
		load_up.fill("tomato")
		check(Game.biz.fuel_cost() * 2 < Game.biz.van_value(load_up), "branch %d: even tomatoes pay twice the dearest fuel" % n)


func test_business_survives_saving() -> void:
	_shop()
	Game.money = 70000
	Game.open_branch()
	Game.unlocked["cashier"] = true
	var name: String = Game.biz.person("cashier")["name"]
	Game.biz.month = 7
	Game.biz.clock = 100.0
	Game.biz.debt = 123
	Game.biz.climate = "slump"
	Game.biz.policy = "cheap"
	Game.biz.van_load = 55
	Game.biz._add_share(1, 0.2)
	var share: float = Game.biz.share(1)
	Game.add_money(200, "sales")
	var debt: int = Game.biz.debt
	Game.save_game()
	Game._new_game()
	check_eq(Game.biz.month, 1, "a new game starts at month 1")
	Game.load_game()
	check_eq(Game.biz.month, 7, "month")
	check_eq(Game.biz.debt, debt, "debt")
	check_eq(Game.biz.climate, "slump", "climate")
	check_eq(Game.biz.policy, "cheap", "prices")
	check_eq(Game.biz.van_load, 55, "truck on its way")
	check_eq(Game.biz.person("cashier")["name"], name, "the cashier")
	check_eq(Game.biz.branches.size(), 1, "old branches")
	check(absf(Game.biz.share(1) - share) < 0.001, "share")
	check_eq(Game.biz.line("sales"), 200, "books")
	check(Game.biz.wage(Game.biz.branches[0]["manager"]) > 0, "numbers still work after loading")
	Game.biz.close_month()
	Game._new_game()
	Game.save_game()


func test_old_saves_get_a_business() -> void:
	_shop()
	Game.save_game()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Game.SAVE_PATH))
	data.erase("business")
	var f := FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	Game.load_game()
	check_eq(Game.biz.month, 1, "starts at the first month")
	check(Game.biz.person("stocker_1")["name"] != "", "employees get names")
	Game._new_game()
	Game.save_game()
