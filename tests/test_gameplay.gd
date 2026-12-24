extends "res://tests/test_case.gd"
## Plays the real game scene headless: the tutorial loop and a fully unlocked shop.

const Content := preload("res://scripts/data/content.gd")
const Bot := preload("res://tools/bot.gd")

var main: Node
var bot: Bot


func _start(prepare: Callable = Callable()) -> bool:
	Game._new_game()
	if prepare.is_valid():
		prepare.call()
	main = load("res://scenes/main.tscn").instantiate()
	main.skip_title = true
	tree.root.add_child(main)
	tree.current_scene = main  # as in the real game, where main.tscn is the main scene
	var ok := await wait_until(func(): return main.player != null and main.playing, 900)
	bot = Bot.new(main, Game)
	return ok


func _finish() -> void:
	Game.move_vec = Vector2.ZERO
	if is_instance_valid(main):
		main.queue_free()
	await frames(3)
	Game._new_game()
	Game.save_game()


## Walks to the target until `until` holds. Returns whether it did within the frame budget.
func _walk(target: Callable, until: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if until.call():
			bot.stop()
			return true
		bot.steer(target.call())
		await tree.process_frame
	bot.stop()
	return until.call()


func _world_rect(xf: Transform3D, local: Rect2) -> Rect2:
	var r := Rect2()
	var pts := [Vector3(local.position.x, 0, local.position.y), Vector3(local.end.x, 0, local.end.y),
		Vector3(local.position.x, 0, local.end.y), Vector3(local.end.x, 0, local.position.y)]
	for i in pts.size():
		var w: Vector3 = xf * pts[i]
		r = Rect2(w.x, w.z, 0, 0) if i == 0 else r.expand(Vector2(w.x, w.z))
	return r


## Where a path crosses the farm/shop wall (x = -0.25, z < -7.75), or "" when it does not.
func _crosses_shop_wall(from: Vector3, path: PackedVector3Array) -> String:
	var a := from
	for b in path:
		if (a.x + 0.25) * (b.x + 0.25) < 0.0:
			var z := a.z + (b.z - a.z) * (-0.25 - a.x) / (b.x - a.x)
			if z < -7.75:
				return "crosses the wall at z=%.2f" % z
		a = b
	return ""


func test_tutorial_playthrough() -> void:
	check(await _start(), "the game scene starts")
	if not failures.is_empty():
		await _finish()
		return
	var done := func(): return Game.quest_complete()
	check(await _walk(func(): return main.stations["bed_tomato_a"].access_point(), done, 900), "harvest quest")
	main.claim_quest()
	check(await _walk(func(): return main.shelf_for("tomato").access_point(), done, 900), "stock quest")
	main.claim_quest()
	check(await _walk(func(): return main.register.serve_point(), done, 3600), "serve quest")
	main.claim_quest()
	check(await _walk(func(): return main.register.cash_point(), done, 900), "collect quest")
	main.claim_quest()
	check(main.pads.has("bed_tomato_b"), "the first pad appears after the tutorial")
	var pad_pos: Vector3 = main.pads["bed_tomato_b"].global_position if main.pads.has("bed_tomato_b") else Vector3.ZERO
	check(await _walk(func(): return pad_pos, func(): return Game.is_unlocked("bed_tomato_b"), 900), "the first pad can be bought")
	check(main.stations.has("bed_tomato_b"), "buying the pad builds the bed")
	check_eq(Game.quest_index, Content.TUTORIAL.size() - 1, "tutorial reaches its last quest")
	await _finish()


func test_full_shop_paths_and_sales() -> void:
	var unlock_all := func():
		Game.quest_index = Content.TUTORIAL.size()
		Game.level = 6
		Game.daily_day = Game.today()  # an open panel would pause the shop
		for s in Content.CHAIN:
			Game.unlocked[s["id"]] = true
	check(await _start(unlock_all), "the game scene starts")
	if not failures.is_empty():
		await _finish()
		return
	var nav = main.nav
	for s in main.shelves():
		var path: PackedVector3Array = nav.find_path(Content.ENTRANCE, s.access_point())
		var end: Vector3 = path[path.size() - 1]
		check(end.distance_to(s.access_point()) < 0.8, "customers can reach shelf %s" % s.id)
	for id in main.stations:
		var st = main.stations[id]
		var path2: PackedVector3Array = nav.find_path(main.register.cashier_spot(), st.access_point())
		var end2: Vector3 = path2[path2.size() - 1]
		check(end2.distance_to(st.access_point()) < 0.8, "staff can reach %s" % id)
	# Paths between the farm and the shop must go through the opening, never through the wall.
	for fid in main.stations:
		var farm = main.stations[fid]
		if farm.global_position.x > 0.0:
			continue
		for s in main.shelves():
			var walk: PackedVector3Array = nav.find_path(farm.access_point(), s.access_point())
			check(_crosses_shop_wall(farm.access_point(), walk) == "", "path %s -> %s %s" % [fid, s.id, _crosses_shop_wall(farm.access_point(), walk)])
	check_eq(main.staff.size(), 4, "all staff are hired")
	# Interaction zones must not lie under another station.
	for id in main.stations:
		var st = main.stations[id]
		for zname in st.zones:
			var zr := _world_rect(st.global_transform, st.zones[zname]["rect"])
			for oid in main.stations:
				if oid == id:
					continue
				var o = main.stations[oid]
				var fr := _world_rect(o.global_transform, o.footprint())
				check(zr.intersection(fr).get_area() < 0.05, "zone %s of %s lies under %s" % [zname, id, oid])
	# Let the staff run the shop on their own for a while: sales must happen without the player.
	var served := int(Game.stats["served"])
	await frames(60 * 90)
	check(int(Game.stats["served"]) > served, "staff serve customers on their own")
	await _finish()
