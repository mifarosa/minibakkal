extends Node3D
## Builds the shop and runs the session: stations from the unlock chain, pads, customers, staff,
## the camera, the HUD, the guide arrow and timed events (gifts, rush hour, VIPs).

const Content := preload("res://scripts/data/content.gd")
const Models := preload("res://scripts/core/models.gd")
const Nav := preload("res://scripts/core/nav.gd")
const FX := preload("res://scripts/core/fx.gd")
const IconBaker := preload("res://scripts/core/icon_baker.gd")
const Icons := preload("res://scripts/ui/icons.gd")
const UI := preload("res://scripts/ui/ui_kit.gd")
const World := preload("res://scripts/world/world.gd")
const Traffic := preload("res://scripts/world/traffic.gd")
const Player := preload("res://scripts/actors/player.gd")
const Customer := preload("res://scripts/actors/customer.gd")
const Staff := preload("res://scripts/actors/staff.gd")
const Producer := preload("res://scripts/stations/producer.gd")
const Shelf := preload("res://scripts/stations/shelf.gd")
const Machine := preload("res://scripts/stations/machine.gd")
const Register := preload("res://scripts/stations/register.gd")
const Trash := preload("res://scripts/stations/trash.gd")
const UnlockPad := preload("res://scripts/stations/unlock_pad.gd")
const Gift := preload("res://scripts/stations/gift.gd")
const Courier := preload("res://scripts/stations/courier.gd")
const Truck := preload("res://scripts/stations/truck.gd")
const HUD := preload("res://scripts/ui/hud.gd")
const Title := preload("res://scripts/ui/title.gd")
const Panels := preload("res://scripts/ui/panels.gd")
const Business := preload("res://scripts/core/business.gd")

const CAM_DIR := Vector3(0.5, 0.7071, 0.5)  # 45 degrees down, looking toward -X -Z
const CAM_DIST := 40.0
const CAM_SIZE := 13.5
const CAM_BOUNDS := Rect2(-14.0, -14.5, 34.0, 19.5)
const CAM_LIFT := 1.1  # shows the player a bit above the middle, away from the thumb
const TAP_REACH := 110.0  # how far (UI units) a tap may miss the picture of a station
const LESSON_WAIT := 4.0  # seconds until a finished step of the tutorial moves on by itself
const BACK_WINDOW := 2500  # msec in which a second "back" quits the game

var nav: Nav
var fx: FX
var world: World
var player: Player
var camera: Camera3D
var hud: HUD
var register = null
var courier: Courier
var truck: Truck  # the shop's own deliveries, once bought
var stations := {}  # chain id -> station node
var pads := {}  # chain id -> pad
var staff: Array = []
var customers: Array = []
var _lesson_t := 0.0  # seconds since a step of the tutorial was finished
var playing := false
var skip_title := false  # tests start the game directly

var _sun: DirectionalLight3D
var _cam_target := Vector3.ZERO
var _shake := 0.0
var _spawn_t := 2.0
var _gift_t := 80.0
var _rush_t := 200.0
var _rush_until := 0.0
var _save_t := 0.0
var _stock_t := 0.0
var _arrow: Node3D
var _arrow_t := 0.0
var _pending_panels: Array = []
var _hint_shown := false
var _blocked := false
var _blocked_since := 0.0
var _last_back := -BACK_WINDOW
var _first_customer := false
var _title_t := 0.0


func _ready() -> void:
	add_to_group("branch_host")
	get_tree().paused = false
	Game.cancel_order()
	if Game.skip_title_once:
		skip_title = true
	_build_environment()
	nav = Nav.new()
	nav.setup(Rect2(-30, -20, 64, 32))
	world = World.new()
	add_child(world)
	world.build_colliders()
	world.setup_nav(nav)
	add_child(Traffic.new())
	fx = FX.new()
	add_child(fx)
	_build_camera()
	await _bake_icons()
	Game.start_first_quest()
	for s in Content.CHAIN:
		if Game.is_unlocked(s["id"]):
			_build(s, false)
	_restore_stocks()
	courier = Courier.new()
	courier.setup(self, {"id": "courier"})
	courier.position = Content.COURIER_POS
	add_child(courier)
	_refresh_pads(false)
	player = Player.new()
	player.main = self
	player.position = Content.PLAYER_START
	player.rotation.y = PI * 0.75
	add_child(player)
	_restore_player_stack()
	_arrow = Models.make("arrow", false)
	_arrow.visible = false
	add_child(_arrow)
	_cam_target = player.global_position
	_update_camera(1.0, true)
	hud = HUD.new()
	hud.main = self
	add_child(hud)
	hud.quest_claim_requested.connect(claim_quest)
	hud.quest_go_requested.connect(_walk_to_quest)
	hud.order_go_requested.connect(func(): _send_player(courier.access_point()))
	hud.joystick.tapped.connect(_on_world_tapped)
	Game.leveled_up.connect(_on_level_up)
	_connect_business()
	Sfx.start_music()
	if skip_title:
		_start_playing()
	else:
		player.active = false
		camera.size = CAM_SIZE * 1.12
		_update_camera(0.0, true)
		hud.set_visible_animated(false)
		var title := Title.new()
		hud.root.add_child(title)
		title.started.connect(_start_playing)


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	we.environment = make_environment(Color("9be0f7"))
	add_child(we)
	_sun = make_sun()
	add_child(_sun)


## Ambient light and color grading. Shared with tools/gallery.gd so models are judged in game light.
static func make_environment(background: Color) -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = background
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1.0, 0.97, 0.93)
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.04
	e.adjustment_contrast = 1.02
	return e


static func make_sun() -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.97, 0.9)
	sun.light_energy = 0.46
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_opacity = 0.9
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 70.0
	sun.transform = Transform3D.IDENTITY.looking_at(Vector3(-0.15, -0.85, -0.5), Vector3.UP)
	return sun


func _exit_tree() -> void:
	get_tree().paused = false


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = CAM_SIZE
	camera.near = 1.0
	camera.far = 140.0
	add_child(camera)
	camera.make_current()


func _bake_icons() -> void:
	var keys := ["cash", "gift", "basket", "scooter", "truck_loaded"]
	for p in Content.PRODUCTS:
		keys.append(p)
		keys.append("shelf:" + p)
	keys.append_array(["icon_bed_tomato", "icon_bed_corn", "icon_coop", "icon_barn", "machine_popcorn",
		"machine_ketchup", "machine_cheese", "staff_cashier", "staff_stocker"])
	var baker := IconBaker.new()
	add_child(baker)
	baker.bake(keys, 192)
	await baker.finished
	baker.queue_free()


func _start_playing() -> void:
	playing = true
	player.active = true
	if not is_equal_approx(camera.size, CAM_SIZE):
		var tw := camera.create_tween()
		tw.tween_property(camera, "size", CAM_SIZE, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	hud.set_visible_animated(true)
	if Game.skip_title_once:
		Game.skip_title_once = false
		_welcome_to_branch()
	if Game.offline_earned > 0:
		_show_welcome_back()
	_check_daily()
	if player.moved_time() < 0.5 and Game.quest_index == 0 and Game.stats["served"] == 0:
		hud.show_move_hint()
		_hint_shown = true


# ---------------------------------------------------------------- building

func _build(step: Dictionary, animate: bool) -> Node3D:
	var node: Node3D = null
	match step["kind"]:
		"producer":
			node = Producer.new()
		"shelf":
			node = Shelf.new()
		"machine":
			node = Machine.new()
		"register":
			node = Register.new()
		"van":
			node = Truck.new()
			truck = node
		"staff":
			_hire(step, animate)
			return null
	node.setup(self, step)
	node.position = step["pos"]
	if step["kind"] == "machine":
		node.rotation.y = -PI / 2
	add_child(node)
	node.block_nav()
	stations[step["id"]] = node
	if step["kind"] == "register":
		register = node
		var trash := Trash.new()
		trash.setup(self, {"id": "trash"})
		trash.position = Content.TRASH_POS
		add_child(trash)
		trash.block_nav()
	if animate:
		node.appear()
	return node


func _hire(step: Dictionary, animate: bool) -> void:
	var s := Staff.new()
	var pos: Vector3 = step["pos"]
	s.setup(self, step, pos)
	add_child(s)
	staff.append(s)
	if animate:
		s.scale = Vector3.ONE * 0.01
		var tw := s.create_tween()
		tw.tween_property(s, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		fx.confetti(pos + Vector3(0, 1.5, 0), 30, 5.0)


func _refresh_pads(animate: bool) -> void:
	for s in Content.CHAIN:
		var id: String = s["id"]
		if Game.is_unlocked(id) or pads.has(id):
			continue
		if not Game.requirements_met(s):
			continue
		var pad := UnlockPad.new()
		pad.setup(self, s)
		pad.position = s["pos"] + (Vector3(0, 0, 0))
		add_child(pad)
		pads[id] = pad
		if animate:
			pad.appear()
			fx.puff(pad.global_position + Vector3(0, 0.3, 0), Color.WHITE, 8, 0.4, 2.0)


func complete_pad(pad) -> void:
	var step: Dictionary = pad.step
	var id: String = step["id"]
	pads.erase(id)
	pad.vanish()
	Game.unlock(id)
	_build(step, true)
	var pos: Vector3 = step["pos"]
	fx.confetti(pos + Vector3(0, 1.0, 0), 56, 7.5)
	fx.sparkle(pos + Vector3(0, 1.0, 0), 16, 1.2)
	fx.ring(pos, Color(1, 0.95, 0.6, 0.95), 3.2, 0.5)
	Sfx.play("unlock", 1.0, 0.0)
	Sfx.play("build", 1.0, -4.0)
	Game.vibrate(40)
	shake(0.25)
	punch()
	var name_text := I18n.step_name(step)
	if step["kind"] == "staff":
		hud.show_toast(tr("HIRED") % name_text, "person")
	elif step["kind"] == "van":
		hud.banner(name_text, "blue", "FEATURE_VAN", "van")
	else:
		hud.show_toast(tr("UNLOCKED") % name_text, "star")
	get_tree().create_timer(0.6).timeout.connect(func(): _refresh_pads(true))


# ---------------------------------------------------------------- queries used by actors

func shelf_for(product: String):
	for id in stations:
		var s = stations[id]
		if s is Shelf and s.product == product:
			return s
	return null


func shelves() -> Array:
	var out := []
	for id in stations:
		if stations[id] is Shelf:
			out.append(stations[id])
	return out


func machines() -> Array:
	var out := []
	for id in stations:
		if stations[id] is Machine:
			out.append(stations[id])
	return out


## Stations that hand out `product` (farm producers and machine outputs).
func sources_for(product: String) -> Array:
	var out := []
	for id in stations:
		var s = stations[id]
		if (s is Producer or s is Machine) and s.product == product:
			out.append(s)
	return out


func reserved_out(src, except = null) -> int:
	var n := 0
	for s in staff:
		if s != except:
			n += s.reserved_from(src)
	return n


func incoming(target, except = null) -> int:
	var n := 0
	for s in staff:
		if s != except:
			n += s.incoming_to(target)
	return n


# ---------------------------------------------------------------- customers

func _spawn_logic(delta: float) -> void:
	if Game.quest_index < 1 or register == null:
		return
	var shelf_list := shelves()
	if shelf_list.is_empty():
		return
	var tutorial := Game.quest_index < Content.TUTORIAL.size()
	var rush := Game.now() < _rush_until
	var max_c := 2 if tutorial else clampi(2 + shelf_list.size() + Game.stage() / 3, 3, 14)
	if rush:
		max_c += 4
	max_c = maxi(2, roundi(max_c * clampf(Game.biz.customer_flow(), 0.6, 1.5)))
	var interval := clampf(9.0 - 0.7 * shelf_list.size(), 3.2, 9.0) * Game.spawn_interval_mult()
	if rush:
		interval /= 3.0
	if not _first_customer:
		interval = 0.5
	_spawn_t -= delta
	var alive := 0
	for c in customers:
		if c.is_shopping():
			alive += 1
	if _spawn_t <= 0.0 and alive < max_c:
		_spawn_t = interval * randf_range(0.75, 1.25)
		_spawn_customer(tutorial)


func _spawn_customer(tutorial: bool) -> void:
	var vip := not tutorial and Game.level >= 3 and randf() < 0.1
	var list := [{"product": "tomato", "count": 2}] if tutorial else _shopping_list(vip)
	if list.is_empty():
		return
	var c := Customer.new()
	# In the tutorial the player has nothing else to do yet: do not let them wait.
	c.broke = not vip and not tutorial and randf() < Game.biz.broke_chance()
	c.setup(self, list, vip, randf() < 0.5, tutorial)
	add_child(c)
	customers.append(c)
	c.tree_exited.connect(func(): customers.erase(c))
	_first_customer = true
	if vip:
		hud.show_toast(tr("VIP_ARRIVED"), "crown")
		Sfx.play("sparkle", 1.3, -6.0)


func _shopping_list(vip: bool) -> Array:
	var products := Game.sellable_products()
	if products.is_empty():
		return []
	var types := 1
	var r := randf()
	if products.size() >= 2 and r < 0.45:
		types = 2
	if products.size() >= 3 and r < 0.15:
		types = 3
	if vip:
		types = mini(products.size(), types + 1)
	var size := Game.stage()
	var max_each := clampi(2 + size / 4, 2, 4)
	var budget := maxi(1, roundi(clampi(2 + size / 2, 2, 9) * (2 if vip else 1) * Game.biz.basket_mult()))
	var list := []
	var pool := products.duplicate()
	for i in types:
		if pool.is_empty() or budget <= 0:
			break
		# Weighted toward stocked shelves so the store feels alive.
		var total := 0.0
		var weights := []
		for p in pool:
			var sh = shelf_for(p)
			# Few people ask for what is sold out: enough to show what is missing.
			var w: float = 1.5 + sh.stack.count() if sh and sh.has_stock() else 0.4
			weights.append(w)
			total += w
		var pick := randf() * total
		var idx := 0
		for k in weights.size():
			pick -= weights[k]
			if pick <= 0.0:
				idx = k
				break
		var p: String = pool[idx]
		pool.remove_at(idx)
		var n := mini(randi_range(1, max_each), budget)
		budget -= n
		list.append({"product": p, "count": n})
	return list


# ---------------------------------------------------------------- events

func _events(delta: float) -> void:
	if Game.quest_index < Content.TUTORIAL.size():
		return
	if Game.level >= 2:
		_gift_t -= delta
		if _gift_t <= 0.0:
			_gift_t = randf_range(70.0, 110.0)
			_drop_gift()
	if Game.level >= 4:
		_rush_t -= delta
		if _rush_t <= 0.0:
			_rush_t = randf_range(220.0, 300.0)
			_rush_until = Game.now() + 30.0
			hud.banner("RUSH_HOUR", "orange", "RUSH_HOUR_SUB", "megaphone")
			Sfx.play("levelup", 0.8, -4.0)


func _drop_gift() -> void:
	var pos := Vector3.ZERO
	var found := false
	for i in 30:
		var p := player.global_position + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
		if nav.is_walkable(p) and nav.is_walkable(p + Vector3(0.6, 0, 0)) and nav.is_walkable(p - Vector3(0.6, 0, 0)) \
				and p.distance_to(player.global_position) > 2.5:
			pos = p
			found = true
			break
	if not found:
		return
	var g := Gift.new()
	g.main = self
	g.kind = "speed" if randf() < 0.3 else "cash"
	g.amount = roundi((25 + Game.stage() * 15) * Game.branch_income_mult()) + roundi(Game.idle_rate_per_second() * 40.0)
	g.position = pos
	add_child(g)


func on_boost_started() -> void:
	fx.sparkle(player.global_position + Vector3(0, 1.5, 0), 18, 1.0)
	hud.banner(tr("BOOST_ACTIVE"), "purple", "", "bolt")


# ---------------------------------------------------------------- quests and levels

func claim_quest() -> void:
	if not Game.quest_complete():
		return
	var from := hud.quest_card_center()
	var reward := Game.claim_quest()
	Sfx.play("cash", 1.1, -2.0)
	Game.vibrate(25)
	if reward > 0:
		hud.fly_coins(from, clampi(reward / 5, 4, 12))
	hud.quest_swap_anim()
	if Game.quest_index == Content.TUTORIAL.size() - 1:
		_refresh_pads(true)


## The first steps bring the customers and the pads, so they must not wait for ever for a tap on the
## quest card.
func _finish_lesson(delta: float) -> void:
	if Game.quest_index >= Content.TUTORIAL.size() or not Game.quest_complete():
		_lesson_t = 0.0
		return
	_lesson_t += delta
	if _lesson_t > LESSON_WAIT:
		_lesson_t = 0.0
		claim_quest()


func _on_level_up(level: int, reward: int) -> void:
	var news := ""
	match level:
		2:
			news = tr("FEATURE_GIFTS")
		3:
			news = tr("FEATURE_VIP")
		4:
			news = tr("FEATURE_RUSH")
	Sfx.play("levelup", 1.0, 0.0)
	Game.vibrate(40)
	hud.show_level_up(level, reward, news)
	if player:
		fx.confetti(player.global_position + Vector3(0, 2.2, 0), 40, 6.0)
		player.person.hop()


# ---------------------------------------------------------------- the business: months, news, rivals

func _connect_business() -> void:
	var biz: RefCounted = Game.biz
	biz.month_closed.connect(_on_month_closed)
	biz.bills_near.connect(func(amount: int): hud.show_toast(tr("BILLS_NEAR") % UI.short_number(amount), "calendar"))
	biz.news.connect(_on_news)
	biz.goal_reached.connect(_on_goal_reached)
	biz.city_won.connect(_on_city_won)


func _on_month_closed(report: Dictionary) -> void:
	var biz: RefCounted = Game.biz
	if int(report["month"]) == 1:
		# The first bills are a month away: explain them now, on a sheet that waits to be read.
		var p := Panels.InfoPanel.new()
		p.title_key = tr("MONTH_CLOSED") % 1
		p.hero_icon = "calendar"
		p.closable = true
		p.lines = [tr("FIRST_MONTH_1") % UI.short_number(biz.income_of(report)), tr("FIRST_MONTH_2") % UI.short_number(biz.bills_total())]
		p.buttons = [["CONTINUE", "green", "", func(_b): pass]]
		_queue_panel(p)
		return
	var net: int = biz.income_of(report) - biz.expenses_of(report)
	hud.banner(tr("MONTH_CLOSED") % int(report["month"]), "green" if net >= 0 else "red",
		tr("MONTH_NET") % [UI.short_number(biz.income_of(report)), UI.short_number(biz.expenses_of(report))], "calendar")
	Sfx.play("cash" if net >= 0 else "error", 0.9, -3.0)
	if biz.debt > 0:
		hud.show_toast(tr("DEBT_LEFT") % UI.short_number(biz.debt), "wallet")


func _on_news(key: String, icon: String, good: bool) -> void:
	if key in ["NEWS_SLUMP", "NEWS_BOOM"]:
		hud.banner(key, "green" if good else "red", key + "_SUB", icon)
	else:
		hud.show_toast(tr(key), icon)


func _on_goal_reached(d: int, goal: int, reward: int) -> void:
	var place := tr(Content.BRANCHES[d]["name"])
	if goal == Business.City.GOALS.size() - 1:
		hud.banner(tr("GOAL_LEADER") % place, "gold", tr("GOAL_REWARD") % UI.short_number(reward), "crown")
		fx.confetti(player.global_position + Vector3(0, 2.2, 0), 70, 8.0)
		Sfx.play("levelup", 1.1, 0.0)
	else:
		hud.banner(tr("GOAL_SHARE") % roundi(Business.City.GOALS[goal] * 100.0), "blue", tr("GOAL_REWARD") % UI.short_number(reward), "city")
		Sfx.play("sparkle", 1.0, -2.0)


func _on_city_won(reward: int) -> void:
	hud.banner("CITY_WON", "gold", tr("GOAL_REWARD") % UI.short_number(reward), "city")
	fx.confetti(player.global_position + Vector3(0, 2.6, 0), 120, 10.0)
	Sfx.play("levelup", 0.9, 0.0)
	Game.vibrate(80)


# ---------------------------------------------------------------- new branch

## Asked from the upgrades sheet once the whole shop is built.
func ask_new_branch() -> void:
	var next := Content.branch_theme(Game.branch + 1)
	var p := Panels.InfoPanel.new()
	p.title_key = tr("BRANCH_WELCOME") % tr(next["name"])
	p.hero_icon = "store"
	p.closable = true
	var perks := [tr("BRANCH_PERK_INCOME") % str(Content.BRANCH_INCOME)]
	if Game.branch < Content.BRANCH_PERK_MAX:
		perks.append(tr("BRANCH_PERK_BASKET"))
		perks.append(tr("BRANCH_PERK_SPEED") % roundi(Content.BRANCH_SPEED * 100.0))
	p.lines = [tr("BRANCH_CONFIRM"), "  •  ".join(perks)]
	p.buttons = [
		["NOT_NOW", "white", "", func(_b): pass],
		["BRANCH_OPEN", "gold", "store", func(_b): _open_branch()],
	]
	hud.open_panel(p)


func _open_branch() -> void:
	if not Game.open_branch():
		return
	Game.skip_title_once = true
	Sfx.play("unlock", 1.0, 0.0)
	get_tree().reload_current_scene.call_deferred()


func _welcome_to_branch() -> void:
	hud.banner(tr("BRANCH_WELCOME") % tr(Content.branch_theme(Game.branch)["name"]), "gold",
		tr("BRANCH_WELCOME_SUB") % (Game.branch + 1), "store")
	fx.confetti(player.global_position + Vector3(0, 2.0, 0), 70, 8.0)
	Sfx.play("levelup", 1.0, 0.0)


# ---------------------------------------------------------------- panels at the start of a session

func _show_welcome_back() -> void:
	for open in _pending_panels + hud.modal_layer.get_children():
		if open is Panels.InfoPanel and open.title_key == "WELCOME_BACK":
			return  # its button collects everything earned so far
	var amount := Game.offline_earned
	var p := Panels.InfoPanel.new()
	p.title_key = "WELCOME_BACK"
	p.title_color = Color("8fd3ff")
	p.hero_icon = "cash"
	p.lines = [tr("OFFLINE_TEXT")]
	p.reward = amount
	p.buttons = [["COLLECT", "green", "coin", func(b: Button):
		Game.claim_offline(1)
		hud.fly_coins(b.get_global_rect().get_center(), 12)
	]]
	_queue_panel(p)


func _check_daily() -> void:
	if not Game.daily_available():
		return
	for p in _pending_panels + hud.modal_layer.get_children():
		if p is Panels.DailyPanel:
			return
	var d := Panels.DailyPanel.new()
	d.on_claim = func(b: Button, amount: int):
		if amount > 0:
			Sfx.play("cash", 1.0, -2.0)
			hud.fly_coins(b.get_global_rect().get_center(), clampi(amount / 10, 6, 14))
	_queue_panel(d)


func _queue_panel(p: Control) -> void:
	if hud.panel_open():
		_pending_panels.append(p)
	else:
		hud.open_panel(p)


## The shop stands still while a panel is open: nobody loses customers by reading.
func set_input_blocked(blocked: bool) -> void:
	if blocked != _blocked:
		_blocked = blocked
		if blocked:
			_blocked_since = Game.now()
		else:
			var stood := maxf(0.0, Game.now() - _blocked_since)
			Game.extend_timers(stood)
			if _rush_until > _blocked_since:
				_rush_until += stood
		get_tree().paused = blocked
	if player:
		player.active = playing and not blocked
	if not blocked and not _pending_panels.is_empty():
		var next: Control = _pending_panels.pop_front()
		get_tree().create_timer(0.25).timeout.connect(func(): hud.open_panel(next))


# ---------------------------------------------------------------- tap to walk

## Sends the player to what was tapped: a gift, a station, a pad or a free spot on the floor.
func _on_world_tapped(screen_pos: Vector2) -> void:
	if not playing or _blocked:
		return
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.001:
		return
	var ground := from + dir * (-from.y / dir.y)
	var target = _tapped_station(ground, screen_pos)
	_send_player(target if target != null else ground)


func _tapped_station(ground: Vector3, screen_pos: Vector2):
	for c in get_children():
		if c is Gift and camera.unproject_position(c.global_position + Vector3(0, 0.4, 0)).distance_to(screen_pos) < TAP_REACH:
			return c.global_position
	var all: Array = stations.values() + pads.values()
	if courier.is_waiting():
		all.append(courier)
	if truck != null and not truck.is_waiting():
		all.erase(truck)
	for st in all:
		if is_instance_valid(st) and st.is_tapped(ground):
			return st.tap_point(ground)
	# Tall things are drawn above their footprint: accept a tap on the picture as well.
	var best = null
	var best_d := TAP_REACH
	for st in all:
		if is_instance_valid(st):
			var d: float = camera.unproject_position(st.global_position + Vector3(0, 1.2, 0)).distance_to(screen_pos)
			if d < best_d:
				best_d = d
				best = st
	return best.tap_point(ground) if best != null else null


func _send_player(target: Vector3) -> void:
	player.walk_to(target)
	fx.ring(target, Color(1, 1, 1, 0.85), 1.1, 0.4)
	Sfx.play("click", 1.4, -10.0)


## Tapping the unfinished quest walks to where it can be worked on.
func _walk_to_quest() -> void:
	var q: Dictionary = Game.quest
	if q.is_empty():
		return
	if q["type"] == "upgrade":
		hud.open_upgrades()
		return
	if q["type"] == "order" and not courier.is_waiting():
		hud.show_toast(tr("ORDER_NONE"), "clock")
		return
	var target = _quest_target(q)
	if target != null:
		_send_player(target)


func _quest_target(q: Dictionary):
	var product: String = q.get("product", "")
	match q["type"]:
		"harvest":
			return _source_point(product)
		"stock":
			return _restock_point(product)
		"sell":
			var shelf = shelf_for(product)
			# Goods in the basket or an empty shelf: restock. Otherwise the sale happens at the register.
			if shelf != null and (player.stack.count(product) > 0 or not shelf.has_stock()):
				return _restock_point(product)
			return _register_point()
		"collect":
			return register.cash_point() if register else null
		"unlock":
			return _cheapest_pad_pos()
		"order":
			return courier.access_point()
		"delivery":
			return truck.access_point() if truck != null else null
	return _register_point()  # serve, vip, earn


## The shelf when the player carries the product, else the place that makes it.
func _restock_point(product: String):
	if player.stack.count(product) > 0:
		var shelf = shelf_for(product)
		return shelf.access_point() if shelf else null
	return _source_point(product)


func _source_point(product: String):
	var best = null
	var best_n := -1
	for src in sources_for(product):
		if src.available() > best_n:
			best_n = src.available()
			best = src
	return best.access_point() if best != null else null


func _register_point():
	if register == null:
		return null
	return register.cash_point() if register.cashier != null else register.serve_point()


# ---------------------------------------------------------------- guide arrow

func _guide_target():
	if not playing:
		return null
	var q: Dictionary = Game.quest
	if Game.quest_index < Content.TUTORIAL.size() and not q.is_empty() and not Game.quest_complete():
		return _quest_target(q)
	if courier.is_waiting() and _holds_order_goods():
		return courier.access_point()
	# After the tutorial: point at a pad the player can afford right now.
	var best = null
	var best_d := INF
	for id in pads:
		var pad = pads[id]
		if Game.money >= pad.cost - pad.paid:
			var d: float = pad.global_position.distance_to(player.global_position)
			if d < best_d:
				best_d = d
				best = pad.global_position
	return best


## Whether the basket holds everything the courier still waits for.
func _holds_order_goods() -> bool:
	if not Game.order_active():
		return false
	for it in Game.order["items"]:
		if player.stack.count(it["product"]) < int(it["need"]) - int(it["done"]):
			return false
	return true


func _cheapest_pad_pos():
	var best = null
	var best_cost := 1 << 30
	for id in pads:
		var pad = pads[id]
		if pad.cost < best_cost:
			best_cost = pad.cost
			best = pad.global_position
	return best


func _update_guide(delta: float) -> void:
	_arrow_t += delta
	var target = _guide_target()
	var show: bool = target != null and player.global_position.distance_to(target) > 1.6
	_arrow.visible = show
	if show:
		var t: Vector3 = target
		_arrow.global_position = t + Vector3(0, 2.6 + absf(sin(_arrow_t * 4.0)) * 0.45, 0)
	hud.update_pointer(camera, target if show else null)


# ---------------------------------------------------------------- camera

func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func punch() -> void:
	var tw := camera.create_tween()
	tw.tween_property(camera, "size", CAM_SIZE * 0.95, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(camera, "size", CAM_SIZE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _update_camera(delta: float, snap := false) -> void:
	var look := player.global_position + player.velocity * 0.18
	if not playing:
		# Title screen: drift slowly over the shop.
		_title_t += delta
		look = Vector3(9.0 + sin(_title_t * 0.21) * 3.0, 0.0, -4.5 + sin(_title_t * 0.16) * 1.6)
	look += Vector3(1, 0, 1) * CAM_LIFT * 0.70710678 if playing else Vector3.ZERO
	look.x = clampf(look.x, CAM_BOUNDS.position.x, CAM_BOUNDS.end.x)
	look.z = clampf(look.z, CAM_BOUNDS.position.y, CAM_BOUNDS.end.y)
	look.y = 0.0
	if snap:
		_cam_target = look
	else:
		_cam_target = _cam_target.lerp(look, 1.0 - exp(-delta * 5.0))
	var offset := Vector3.ZERO
	if _shake > 0.0:
		offset = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake
		_shake = maxf(0.0, _shake - delta * 1.5)
	camera.global_transform = Transform3D(Basis.IDENTITY, _cam_target + CAM_DIR.normalized() * CAM_DIST + offset).looking_at(_cam_target + offset, Vector3.UP)


## A few coins flying from a world position to the HUD money counter.
func coin_burst(world_pos: Vector3, count: int) -> void:
	if hud and camera:
		hud.fly_coins(camera.unproject_position(world_pos), count)


# ---------------------------------------------------------------- persistence of stocks

func _restore_stocks() -> void:
	var first_run := Game.stocks.is_empty()
	for id in stations:
		var st = stations[id]
		if st is Truck:
			st.load_items(str(Game.stocks.get(id, "")))
		elif Game.stocks.has(id):
			st.load_stock(int(Game.stocks[id]))
		elif first_run and st is Producer and st.is_bed():
			pass  # beds start fully grown
		elif st is Producer and st.is_bed():
			st.load_stock(0)


func _restore_player_stack() -> void:
	var s: String = str(Game.stocks.get("_player", ""))
	if s == "":
		return
	for p in s.split(",", false):
		if Content.PRODUCTS.has(p) and not player.stack.is_full():
			player.stack.spawn_silent(p)


func _sync_stocks() -> void:
	for id in stations:
		var st = stations[id]
		Game.stocks[id] = st.save_items() if st is Truck else st.save_stock()
	var items := []
	for e in player.stack.entries:
		items.append(String(e.get_meta("p")))
	Game.stocks["_player"] = ",".join(items)


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	if player == null:
		return
	_update_camera(delta)
	if not playing:
		return
	Game.biz.tick(delta)
	_spawn_logic(delta)
	_finish_lesson(delta)
	_events(delta)
	_update_guide(delta)
	if _hint_shown and player.moved_time() > 1.2:
		_hint_shown = false
		hud.hide_move_hint()
	_stock_t -= delta
	if _stock_t <= 0.0:
		_stock_t = 1.0
		_sync_stocks()
	_save_t += delta
	if _save_t > 15.0:
		_save_t = 0.0
		Game.save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_all()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		if playing and Game.last_time > 0.0:
			Game._compute_offline()
			if Game.offline_earned > 0:
				_show_welcome_back()
		if playing:
			_check_daily()


func _save_all() -> void:
	if player:
		_sync_stocks()
	Game.save_game()


## Android's back gesture starts at the screen edge, where a steering thumb often is: it closes a
## panel, and only a second one in a row quits.
func _go_back() -> void:
	if hud and hud.close_top_panel():
		return
	var t := Time.get_ticks_msec()
	if hud == null or t - _last_back < BACK_WINDOW:
		_save_all()
		get_tree().quit()
		return
	_last_back = t
	hud.show_toast(tr("BACK_AGAIN"), "refresh")
