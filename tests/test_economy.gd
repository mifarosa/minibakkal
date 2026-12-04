extends "res://tests/test_case.gd"
## Money, XP, upgrades, quests, offline earnings and saving.

const Content := preload("res://scripts/data/content.gd")


func test_money_add_and_spend() -> void:
	Game._new_game()
	Game.add_money(50)
	check_eq(Game.money, 50, "after add")
	check(Game.spend(20), "spend 20 should work")
	check_eq(Game.money, 30, "after spend")
	check(not Game.spend(31), "cannot spend more than owned")
	check_eq(Game.money, 30, "failed spend keeps money")
	check_eq(int(Game.stats["earned"]), 50, "earned counts income only")


func test_upgrades_cost_more_and_max_out() -> void:
	Game._new_game()
	Game.money = 1_000_000
	for id in Content.UPGRADES:
		var last := 0
		var n := 0
		while not Game.upgrade_maxed(id):
			var cost := Game.upgrade_cost(id)
			check(cost > last, "%s level %d should cost more than the previous level" % [id, n])
			last = cost
			check(Game.buy_upgrade(id), "%s level %d should be buyable" % [id, n])
			n += 1
			if n > 20:
				break
		check_eq(n, int(Content.UPGRADES[id]["max"]), id + " max level")
		check(not Game.buy_upgrade(id), id + " cannot be bought past max")
	check(Game.player_speed() > 5.4, "speed upgrade raises player speed")
	check(Game.carry_capacity() > 6, "capacity upgrade raises carry capacity")
	check(Game.farm_time_mult() < 1.0, "farm upgrade shortens production")


func test_level_up_pays_a_reward() -> void:
	Game._new_game()
	var got := []
	var cb := func(lvl: int, reward: int): got.append([lvl, reward])
	Game.leveled_up.connect(cb)
	Game.add_xp(Content.xp_for_level(1) + Content.xp_for_level(2))
	Game.leveled_up.disconnect(cb)
	check_eq(Game.level, 3, "two thresholds give two levels")
	check_eq(got.size(), 2, "one signal per level")
	check(Game.money > 0, "level ups pay money")
	for lvl in range(1, 30):
		check(Content.xp_for_level(lvl + 1) > Content.xp_for_level(lvl), "xp curve rises at %d" % lvl)


func test_sale_value_multipliers() -> void:
	Game._new_game()
	var base := Game.sale_value(["tomato", "corn"], false)
	check_eq(base, Game.price_of("tomato") + Game.price_of("corn"), "plain sale")
	check_eq(Game.sale_value(["tomato", "corn"], true), base * 2, "VIP pays double")
	Game.upgrades["income"] = 2
	check(Game.sale_value(["tomato", "corn"], false) > base, "income upgrade raises sales")


func test_tutorial_rewards_cover_first_pad() -> void:
	var total := 0
	for i in Content.TUTORIAL.size() - 1:
		total += int(Content.TUTORIAL[i]["reward"])
	var first_sale := 2 * int(Content.PRODUCTS["tomato"]["price"])
	var pad := int(Content.chain_step("bed_tomato_b")["cost"])
	check(total + first_sale >= pad, "tutorial money %d must pay for the first pad (%d)" % [total + first_sale, pad])


func test_generated_quests_are_valid() -> void:
	Game._new_game()
	Game.quest_index = Content.TUTORIAL.size()
	for id in ["shelf_egg", "coop_a", "cashier", "bed_corn_a", "shelf_corn"]:
		Game.unlocked[id] = true
	for lvl in [1, 3, 6, 12]:
		Game.level = lvl
		for i in 40:
			Game.quest = {}
			Game._set_next_quest()
			var q: Dictionary = Game.quest
			check(int(q["goal"]) > 0, "quest %s has a goal" % q["type"])
			check(int(q["reward"]) > 0, "quest %s has a reward" % q["type"])
			check(q["text"] != "", "quest %s has a text" % q["type"])
			if q["type"] in ["sell", "harvest"]:
				check(q["product"] != "", "quest %s names a product" % q["type"])


func test_offline_earnings_are_capped() -> void:
	Game._new_game()
	Game.unlocked["cashier"] = true
	Game.last_time = Game.now() - 50.0 * 3600.0
	Game._compute_offline()
	var rate := Game.idle_rate_per_second()
	check(rate > 0.0, "a cashier earns while away")
	check_eq(Game.offline_earned, roundi(Game.OFFLINE_CAP_SECONDS * rate), "offline time is capped")
	var before := Game.money
	Game.claim_offline(2)
	check(Game.money > before, "claiming pays out")
	check_eq(Game.offline_earned, 0, "claim clears the amount")


func test_save_and_load_round_trip() -> void:
	Game._new_game()
	Game.money = 1234
	Game.level = 4
	Game.upgrades["speed"] = 2
	Game.unlocked["coop_a"] = true
	Game.pad_paid["shelf_egg"] = 12
	Game.save_game()
	Game._new_game()
	check_eq(Game.money, 0, "reset before load")
	Game.load_game()
	check_eq(Game.money, 1234, "money restored")
	check_eq(Game.level, 4, "level restored")
	check_eq(Game.upgrade_level("speed"), 2, "upgrade restored")
	check(Game.is_unlocked("coop_a"), "unlock restored")
	check_eq(int(Game.pad_paid.get("shelf_egg", 0)), 12, "pad payment restored")
	Game._new_game()
	Game.save_game()
