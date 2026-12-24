extends "res://tests/scene_case.gd"
## The live parts of the shop around the counter: delivery truck, courier, slacking staff, moving to
## a new branch, and the one-handed controls.


## A full shop without customers, so nothing but the tested thing earns money.
func _quiet_shop() -> bool:
	var ok := await _start(func():
		Game.quest_index = Content.TUTORIAL.size()
		Game.quest = {}
		Game.level = 8
		Game.daily_day = Game.today()
		for s in Content.CHAIN:
			Game.unlocked[s["id"]] = true
	)
	if ok:
		main._spawn_t = 1.0e9
		main._gift_t = 1.0e9
		main.courier.next_in = 1.0e9
	check(ok, "the game scene starts")
	return ok


func test_truck_trip_pays_minus_fuel() -> void:
	if not await _quiet_shop():
		await _finish()
		return
	var truck = main.truck
	check(truck != null, "the truck stands in its yard")
	for s in main.staff:
		s.process_mode = Node.PROCESS_MODE_DISABLED
	for i in truck.space():
		truck.stack.spawn_silent("egg")
	check_eq(truck.space(), 0, "a full bed takes nothing more")
	var pay: int = Game.biz.van_value(Array(PackedStringArray(range(truck.stack.count()).map(func(_i): return "egg"))))
	var fuel: int = Game.biz.fuel_cost()
	var money: int = Game.money
	check(await wait_until(func(): return truck.state == truck.S.AWAY, 900), "a full truck leaves by itself")
	check_eq(Game.biz.van_load, pay, "its load is remembered")
	check_eq(truck.space(), 0, "nothing can be loaded while it is gone")
	truck._away = 0.1
	check(await wait_until(func(): return truck.state == truck.S.PARKED, 900), "it comes back")
	check_eq(Game.money, money + pay - fuel, "it brings the money minus the fuel")
	check_eq(Game.biz.line("delivery"), pay, "income is in the books")
	check_eq(Game.biz.line("fuel"), fuel, "fuel is in the books")
	check_eq(truck.stack.count(), 0, "it comes back empty")
	await _finish()


func test_courier_order_is_paid() -> void:
	if not await _quiet_shop():
		await _finish()
		return
	main.courier.arrive()
	check(await wait_until(func(): return main.courier.is_waiting(), 900), "the courier parks")
	check(Game.order_active(), "there is an order")
	var need := 0
	for it in Game.order["items"]:
		need += int(it["need"])
		for i in int(it["need"]):
			main.player.stack.spawn_silent(it["product"])
	check(need <= Game.carry_capacity(), "one trip is enough")
	var money: int = Game.money
	check(await _walk(func(): return main.courier.access_point(), func(): return not Game.order_active(), 1800), "bringing the goods completes it")
	check(Game.money > money, "and pays")
	check_eq(int(Game.stats["orders"]), 1, "one order done")
	await _finish()


func test_owner_wakes_a_slacker() -> void:
	if not await _quiet_shop():
		await _finish()
		return
	var s = null
	for m in main.staff:
		if m.id == "stocker_1":
			s = m
	Game.biz.person("stocker_1")["effort"] = 1
	main.player.global_position = Vector3(6, 0, 4)
	s.global_position = Vector3(-6, 0, 2)
	s._awake_until = 0.0
	for i in 400:
		if s.state != s.S.SLACKING:
			s._maybe_slack()
	check_eq(s.state, s.S.SLACKING, "a lazy employee takes a break sooner or later")
	main.player.global_position = s.global_position + Vector3(1.0, 0, 0)
	await frames(4)
	check(s.state != s.S.SLACKING, "the owner coming by ends it")
	check_eq(int(Game.stats["nudges"]), 1, "and is counted")
	s._maybe_slack()
	check(s.state != s.S.SLACKING, "and it does not start again right away")
	await _finish()


func test_new_branch_reloads_cleanly() -> void:
	if not await _quiet_shop():
		await _finish()
		return
	Game.money = Game.branch_cost() + 50
	var old: int = main.get_instance_id()
	main._open_branch()
	check(await wait_until(func():
		var c = tree.current_scene
		return not is_instance_id_valid(old) and c != null and c.get("player") != null and c.playing, 1500), "the new branch opens")
	main = tree.current_scene
	check_eq(Game.branch, 1, "second branch")
	check(main.truck == null, "the truck has to be bought again")
	check_eq(Game.biz.branches.size(), 1, "the first shop goes on")
	Game.quest_index = Content.TUTORIAL.size()
	# Signals of the business live longer than the scene: only the new one may listen.
	check_eq(Game.biz.month_closed.get_connections().size(), 1, "one listener for the end of the month")
	for c in Game.biz.person_changed.get_connections():
		check(is_instance_valid(c["callable"].get_object()), "no listener was left behind")
	Game.biz.month = 4
	Game.biz.close_month()
	await frames(5)
	check(int(Game.biz.last_report["branches"]) > 0, "the old branch sends money")
	await _finish()


func test_one_handed_controls() -> void:
	if not await _quiet_shop():
		await _finish()
		return
	var hud = main.hud
	var view: Vector2 = hud.root.get_viewport_rect().size
	for left in [false, true]:
		Game.settings["hand"] = "left" if left else "right"
		Game.settings_changed.emit()
		await frames(3)
		check_eq(Game.left_handed(), left, "the hand setting is used")
		for b in hud._dock:
			if not b.visible:
				continue
			var r := Rect2(b.global_position, b.size)
			check(r.position.y > view.y * 0.45, "buttons sit in the lower part (%s)" % r)
			check(r.end.y <= view.y, "and stay on the screen")
			check((r.get_center().x < view.x * 0.5) == left, "on the side of the thumb")
			for c in b.get_children():
				if c is Button:
					check(c.size.x >= 96 and c.size.y >= 96, "big enough to hit without looking")
	Game.settings["hand"] = "right"
	Game.settings_changed.emit()
	await _finish()


func test_joystick_and_tap() -> void:
	if not await _quiet_shop():
		await _finish()
		return
	var j = main.hud.joystick
	var taps := []
	j.tapped.connect(func(p): taps.append(p))
	j._begin(Vector2(500, 1500))
	j._drag(Vector2(580, 1500))
	check(Game.move_vec.x > 0.9 and absf(Game.move_vec.y) < 0.05, "a short drag already gives full speed (%s)" % Game.move_vec)
	j._drag(Vector2(300, 1500))
	check(Game.move_vec.x < -0.9, "turning around works without lifting the thumb")
	j._end(Vector2(300, 1500))
	check_eq(Game.move_vec, Vector2.ZERO, "letting go stops")
	check(taps.is_empty(), "a drag is no tap")
	j._begin(Vector2(500, 1500))
	j._end(Vector2(505, 1502))
	check_eq(taps.size(), 1, "a short press is a tap")
	await _finish()


func test_many_messages_at_once() -> void:
	if not await _quiet_shop():
		await _finish()
		return
	for i in 12:
		main.hud.show_toast("message %d" % i, "coin")
	check_eq(main.hud._toasts.get_child_count(), 3, "only the last three messages stay")
	main.hud.show_toast("message 11", "coin")
	check_eq(main.hud._toasts.get_child_count(), 3, "nothing is said twice at once")
	for i in 4:
		main.hud.banner("LEVEL_UP", "gold")
	await frames(60)
	check(is_instance_valid(main), "the game goes on")
	await _finish()
