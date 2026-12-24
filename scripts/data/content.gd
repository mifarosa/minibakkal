extends RefCounted
## Static game content: products, recipes, map slots, the unlock chain, upgrades and quests.
## Everything that defines pacing and balance lives here so it can be tuned in one place.

# ---------------------------------------------------------------- products
# price: base sale price, xp: store XP per item sold, color: used for particles and fallbacks.
const PRODUCTS := {
	"tomato": {"price": 5, "xp": 1, "color": Color(0.93, 0.22, 0.18), "name": "P_TOMATO"},
	"egg": {"price": 6, "xp": 1, "color": Color(0.98, 0.95, 0.86), "name": "P_EGG"},
	"corn": {"price": 8, "xp": 1, "color": Color(1.0, 0.82, 0.18), "name": "P_CORN"},
	"milk": {"price": 12, "xp": 2, "color": Color(0.95, 0.97, 1.0), "name": "P_MILK"},
	"popcorn": {"price": 20, "xp": 2, "color": Color(1.0, 0.93, 0.7), "name": "P_POPCORN"},
	"ketchup": {"price": 18, "xp": 2, "color": Color(0.85, 0.1, 0.1), "name": "P_KETCHUP"},
	"cheese": {"price": 32, "xp": 3, "color": Color(1.0, 0.8, 0.25), "name": "P_CHEESE"},
}

# Machines turn one raw item into one processed item.
const RECIPES := {
	"popcorn": {"input": "corn", "time": 2.4},
	"ketchup": {"input": "tomato", "time": 2.2},
	"cheese": {"input": "milk", "time": 3.0},
}

# Producer kinds: what they make, how many they hold and seconds per item (before upgrades).
const PRODUCERS := {
	"bed_tomato": {"product": "tomato", "capacity": 4, "time": 5.0},
	"bed_corn": {"product": "corn", "capacity": 4, "time": 7.0},
	"coop": {"product": "egg", "capacity": 6, "time": 4.5},
	"barn": {"product": "milk", "capacity": 6, "time": 6.5},
}

# ---------------------------------------------------------------- map
const STORE_RECT := Rect2(0, -14, 20, 14)  # x, z, width, depth of the shop floor
const FARM_RECT := Rect2(-15.5, -16, 15.5, 19.5)
const MAP_BOUNDS := Rect2(-24, -22, 52, 40)
const ENTRANCE := Vector3(12.5, 0, 1.2)
const SIDEWALK_Z := 7.0
const SPAWN_LEFT := Vector3(-26, 0, 7.0)
const SPAWN_RIGHT := Vector3(30, 0, 7.0)
const PLAYER_START := Vector3(6.5, 0, -3.0)
const COURIER_POS := Vector3(9.7, 0, 2.9)  # where the delivery scooter parks, next to the entrance path

const REGISTER_POS := Vector3(3.5, 0, -2.6)
const TRASH_POS := Vector3(0.9, 0, -0.7)

# ---------------------------------------------------------------- unlock chain
# Every step builds something. `requires` lists steps that must be done before its pad appears.
# kind: shelf / producer / machine / staff / van. Cost 0 means it exists from the start.
const CHAIN := [
	{"id": "register", "kind": "register", "cost": 0, "requires": [], "pos": Vector3(3.5, 0, -2.6)},
	{"id": "bed_tomato_a", "kind": "producer", "type": "bed_tomato", "cost": 0, "requires": [], "pos": Vector3(-4.0, 0, -1.5)},
	{"id": "shelf_tomato", "kind": "shelf", "product": "tomato", "cost": 0, "requires": [], "pos": Vector3(6.0, 0, -8.0)},

	{"id": "bed_tomato_b", "kind": "producer", "type": "bed_tomato", "cost": 30, "requires": ["tut_done"], "pos": Vector3(-4.0, 0, -5.0)},
	{"id": "coop_a", "kind": "producer", "type": "coop", "cost": 60, "requires": ["bed_tomato_b"], "pos": Vector3(-12.5, 0, -1.5)},
	{"id": "shelf_egg", "kind": "shelf", "product": "egg", "cost": 45, "requires": ["coop_a"], "pos": Vector3(10.0, 0, -8.0)},
	{"id": "cashier", "kind": "staff", "role": "cashier", "cost": 120, "requires": ["shelf_egg"], "pos": Vector3(1.4, 0, -4.6)},
	{"id": "bed_corn_a", "kind": "producer", "type": "bed_corn", "cost": 150, "requires": ["shelf_egg"], "pos": Vector3(-8.0, 0, -1.5)},
	{"id": "shelf_corn", "kind": "shelf", "product": "corn", "cost": 110, "requires": ["bed_corn_a"], "pos": Vector3(14.0, 0, -8.0)},
	{"id": "stocker_1", "kind": "staff", "role": "stocker", "cost": 220, "requires": ["shelf_corn"], "pos": Vector3(8.0, 0, -4.0)},
	{"id": "bed_tomato_c", "kind": "producer", "type": "bed_tomato", "cost": 180, "requires": ["shelf_corn"], "pos": Vector3(-4.0, 0, -8.5)},
	{"id": "machine_popcorn", "kind": "machine", "product": "popcorn", "cost": 380, "requires": ["stocker_1"], "pos": Vector3(18.4, 0, -11.2)},
	{"id": "shelf_popcorn", "kind": "shelf", "product": "popcorn", "cost": 260, "requires": ["machine_popcorn"], "pos": Vector3(6.0, 0, -12.6)},
	{"id": "van", "kind": "van", "role": "driver", "cost": 450, "requires": ["shelf_popcorn"], "pos": Vector3(17.3, 0, 3.6)},
	{"id": "barn_a", "kind": "producer", "type": "barn", "cost": 770, "requires": ["shelf_popcorn"], "pos": Vector3(-8.5, 0, -13.4)},
	{"id": "shelf_milk", "kind": "shelf", "product": "milk", "cost": 590, "requires": ["barn_a"], "pos": Vector3(10.0, 0, -12.6)},
	{"id": "bed_corn_b", "kind": "producer", "type": "bed_corn", "cost": 680, "requires": ["shelf_milk"], "pos": Vector3(-8.0, 0, -5.0)},
	{"id": "stocker_2", "kind": "staff", "role": "stocker", "cost": 900, "requires": ["shelf_milk"], "pos": Vector3(12.0, 0, -4.0)},
	{"id": "machine_ketchup", "kind": "machine", "product": "ketchup", "cost": 1200, "requires": ["stocker_2"], "pos": Vector3(18.4, 0, -7.4)},
	{"id": "shelf_ketchup", "kind": "shelf", "product": "ketchup", "cost": 900, "requires": ["machine_ketchup"], "pos": Vector3(14.0, 0, -12.6)},
	{"id": "coop_b", "kind": "producer", "type": "coop", "cost": 1250, "requires": ["shelf_ketchup"], "pos": Vector3(-12.5, 0, -5.6)},
	{"id": "machine_cheese", "kind": "machine", "product": "cheese", "cost": 1950, "requires": ["shelf_ketchup"], "pos": Vector3(18.4, 0, -3.6)},
	{"id": "shelf_cheese", "kind": "shelf", "product": "cheese", "cost": 1550, "requires": ["machine_cheese"], "pos": Vector3(2.5, 0, -12.6)},
	{"id": "barn_b", "kind": "producer", "type": "barn", "cost": 2250, "requires": ["shelf_cheese"], "pos": Vector3(-13.0, 0, -13.4)},
	{"id": "stocker_3", "kind": "staff", "role": "stocker", "cost": 2500, "requires": ["shelf_cheese"], "pos": Vector3(16.0, 0, -4.0)},
	{"id": "bed_corn_c", "kind": "producer", "type": "bed_corn", "cost": 2800, "requires": ["barn_b"], "pos": Vector3(-8.0, 0, -8.5)},
]

# ---------------------------------------------------------------- upgrades
# effect: per-level multiplier step. max: levels. base: price of level 1, growth: price factor per level.
const UPGRADES := {
	"speed": {"name": "U_SPEED", "desc": "U_SPEED_D", "icon": "boot", "base": 40, "growth": 1.75, "max": 6, "color": Color(0.33, 0.62, 0.98)},
	"capacity": {"name": "U_CAPACITY", "desc": "U_CAPACITY_D", "icon": "boxes", "base": 60, "growth": 1.8, "max": 6, "color": Color(0.98, 0.6, 0.22)},
	"farm": {"name": "U_FARM", "desc": "U_FARM_D", "icon": "sprout", "base": 90, "growth": 1.85, "max": 6, "color": Color(0.35, 0.78, 0.33)},
	"income": {"name": "U_INCOME", "desc": "U_INCOME_D", "icon": "coins", "base": 150, "growth": 1.9, "max": 6, "color": Color(0.98, 0.78, 0.15)},
	"staff": {"name": "U_STAFF", "desc": "U_STAFF_D", "icon": "person", "base": 200, "growth": 1.9, "max": 6, "color": Color(0.7, 0.45, 0.95)},
	"marketing": {"name": "U_MARKETING", "desc": "U_MARKETING_D", "icon": "megaphone", "base": 160, "growth": 1.9, "max": 6, "color": Color(0.95, 0.35, 0.45)},
}

# ---------------------------------------------------------------- courier orders
# A courier asks for a few goods that the player brings by hand: an active goal once staff run the shop.
const ORDER_MIN_PRODUCTS := 2  # shelves needed before couriers start coming
const ORDER_PAY := 2.2  # an order pays this many times the shelf price
const ORDER_FAST_BONUS := 0.25  # extra share when delivered in the first half of the time
const ORDER_GAP := Vector2(45.0, 75.0)  # seconds between two couriers

# ---------------------------------------------------------------- branches (long-term goal)
# With everything built the player can open a new branch: the shop starts over in a new place,
# prices and costs grow, and every branch leaves a permanent bonus.
const BRANCH_COST := 6000
const BRANCH_INCOME := 1.6  # price factor per branch
const BRANCH_COST_GROWTH := 1.82  # cost factor per branch, for what is bought once
const BRANCH_BILL_GROWTH := 1.66  # rent, energy and wages: close to the prices, or late shops only lose
const BRANCH_SPEED := 0.03  # permanent walking speed bonus per branch
const BRANCH_PERK_MAX := 5  # branches that still add to speed and basket size
# Look of each branch; the list repeats after the last one.
const BRANCHES := [
	{"name": "B_NEIGHBORHOOD", "scenery": "town", "awning": Color("e8604c"), "band": Color("3cbfa4"), "trim": Color("2a9c86"),
		"sign": Color("1f6f60"), "sign_face": Color("2fb59a"), "grass": Color("74c04f"), "farm": Color("8fcb5c")},
	{"name": "B_SEASIDE", "scenery": "beach", "awning": Color("2f8fd8"), "band": Color("ffb65c"), "trim": Color("e58a2f"),
		"sign": Color("1d5f96"), "sign_face": Color("3a9be0"), "grass": Color("ecd79c"), "farm": Color("a9cf6a")},
	{"name": "B_HIGHLAND", "scenery": "highland", "awning": Color("8a5bd0"), "band": Color("7fb8e8"), "trim": Color("4f86c0"),
		"sign": Color("553590"), "sign_face": Color("8a63d2"), "grass": Color("5cb87a"), "farm": Color("7cc98a")},
	{"name": "B_BAZAAR", "scenery": "bazaar", "awning": Color("e39a12"), "band": Color("d86a6a"), "trim": Color("b04848"),
		"sign": Color("8a4a12"), "sign_face": Color("d98a2b"), "grass": Color("a5c25a"), "farm": Color("b9d36c")},
]

# ---------------------------------------------------------------- quests
# Tutorial quests run first, in order. After that quests are generated (see Game.next_quest()).
const TUTORIAL := [
	{"type": "harvest", "product": "tomato", "goal": 4, "reward": 5, "text": "Q_T_HARVEST", "target": "bed_tomato_a"},
	{"type": "stock", "product": "tomato", "goal": 4, "reward": 5, "text": "Q_T_STOCK", "target": "shelf_tomato"},
	{"type": "serve", "goal": 1, "reward": 10, "text": "Q_T_SERVE", "target": "register"},
	{"type": "collect", "goal": 1, "reward": 10, "text": "Q_T_COLLECT", "target": "cash"},
	{"type": "unlock", "goal": 1, "reward": 15, "text": "Q_T_UNLOCK", "target": "pad"},
]

# Daily gift calendar (base coins for days 1..7 in a row; scaled by level in Game.daily_reward()).
const DAILY := [40, 60, 90, 120, 160, 220, 400]

# Level thresholds: XP needed to go from level L to L+1.
static func xp_for_level(lvl: int) -> int:
	return roundi(14.0 * pow(float(lvl), 1.45))


static func branch_theme(branch: int) -> Dictionary:
	return BRANCHES[branch % BRANCHES.size()]


static func chain_step(id: String) -> Dictionary:
	for s in CHAIN:
		if s["id"] == id:
			return s
	return {}
