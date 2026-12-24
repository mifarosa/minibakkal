extends RefCounted
## Balance data for the business side: the calendar, bills, the economy, staff and Rosacity.
## Amounts are for the first shop. In later branches bills and wages grow by BRANCH_BILL_GROWTH; what
## the player may choose (fuel, campaigns, investments) follows the prices, so it stays worth it.

# ---------------------------------------------------------------- calendar and bills
const MONTH_SECONDS := 240.0  # one month of play, shown as 30 days
const WARN_DAY := 24  # from this day on the calendar shows what is due
const RENT_FULL := 1600.0  # monthly rent of a fully built shop
const RENT_MIN := 0.02  # share of it that an empty shop pays; grows faster the more is built
const RENT_CURVE := 2.8
const POWER := {"shelf": 4, "fridge": 40, "machine": 80, "register": 4}  # electricity per station
const WATER := {"bed_tomato": 7, "bed_corn": 9, "coop": 10, "barn": 40}  # water per farm building
const WAGES := {"cashier": 85, "stocker": 95, "driver": 90, "manager": 150}  # an average employee
const WAGE_GROWTH := Vector2(0.2, 2.3)  # wages in an empty shop, and what a full one adds
const WAGE_CURVE := 1.8
const DEBT_CAP := 2.0  # debt never grows past this many months of bills
const DEBT_SHARE := 0.5  # part of every income that goes to the debt
const DEBT_WORK := 0.8  # working speed of unpaid staff

const INCOME_LINES := ["sales", "orders", "delivery", "branches", "other"]
const EXPENSE_LINES := ["rent", "power", "water", "wages", "fuel", "ads"]
const LINE_ICONS := {
	"sales": "cart", "orders": "bolt", "delivery": "van", "branches": "store", "other": "gift",
	"rent": "key", "power": "plug", "water": "drop", "wages": "person", "fuel": "fuel", "ads": "megaphone",
	"invest": "arrow_up",
}

# ---------------------------------------------------------------- the economy
const CLIMATE_FROM_MONTH := 3
const CLIMATE_CHANCE := 0.55  # that a quiet month is followed by a slump or a boom
const SLUMP_SHARE := 0.58  # how many of those are slumps
# flow: customers, basket: how much they buy, broke: share of people who only look around.
const CLIMATES := {
	"normal": {"flow": 1.0, "basket": 1.0, "broke": 0.0, "icon": "", "color": Color.WHITE},
	"slump": {"flow": 0.62, "basket": 0.65, "broke": 0.16, "icon": "trend_down", "color": Color("e8554a")},
	"boom": {"flow": 1.4, "basket": 1.3, "broke": 0.0, "icon": "trend_up", "color": Color("3fae49")},
}
const FUEL_RANGE := Vector2(0.75, 1.7)

# ---------------------------------------------------------------- prices and campaigns
# price: factor on sales, flow: customers, slump: customers during a slump, share: speed of growth
const POLICIES := {
	"cheap": {"price": 0.86, "flow": 1.2, "slump": 1.45, "share": 1.35},
	"fair": {"price": 1.0, "flow": 1.0, "slump": 1.0, "share": 1.0},
	"premium": {"price": 1.18, "flow": 0.82, "slump": 0.62, "share": 0.6},
}
const POLICY_ORDER := ["cheap", "fair", "premium"]
const CAMPAIGN_COST := 160.0  # for a small shop, grows with its stage
const CAMPAIGN_SECONDS := 90.0
const CAMPAIGN_FLOW := 1.45
const CAMPAIGN_SHARE := 0.05

# ---------------------------------------------------------------- own deliveries
const VAN_CAPACITY := 12
const VAN_PAY := 1.35  # people at the other end of the city pay this many times the shelf price
const VAN_TRIP := 26.0  # seconds out of sight, for an average driver
const VAN_FUEL := 9.0

# ---------------------------------------------------------------- staff
const SKILL_MAX := 5
# What the two skills of a role are called; the third is always effort.
const SKILLS := {
	"cashier": ["SK_SPEED", "SK_SMILE"],
	"stocker": ["SK_SPEED", "SK_CARRY"],
	"driver": ["SK_SPEED", "SK_LOAD"],
	"manager": ["SK_SALES", "SK_THRIFT"],
}
const SLACK_CHANCE := [0.0, 0.4, 0.2, 0.07, 0.025, 0.0]  # per finished job, by effort
const SLACK_TIME := Vector2(7.0, 13.0)
const NUDGE_SECONDS := 45.0  # someone caught slacking works hard for this long
const NUDGE_SPEED := 1.2
const TIRED_CHANCE := 0.16  # per month that somebody loses a point of effort
const TIRED_IN_DEBT := 0.5
const DUTIES := ["auto", "shelves", "machines", "delivery"]
const DUTY_FOCUS := 3.5  # how much an employee prefers jobs of their duty
const TRAIN_COST := 26.0
const TRAIN_GROWTH := 1.42  # per skill point already there
const BONUS_WAGES := 0.7  # a bonus that restores effort costs this part of a month's wage
const SEVERANCE_WAGES := 0.5
const NAMES := ["Ayşe", "Mehmet", "Zeynep", "Emre", "Elif", "Can", "Fatma", "Burak", "Selin", "Hakan", "Derya",
	"Kerem", "Nazlı", "Oğuz", "Gül", "Tolga", "Sevgi", "Umut", "Pelin", "Cem", "Defne", "Murat", "İpek", "Ozan"]

# ---------------------------------------------------------------- old branches
const BRANCH_GROSS := 2600.0  # monthly turnover of a branch run by an average manager
const BRANCH_BILLS := 0.45  # part of the turnover that goes to rent and bills
const BRANCH_LEVEL := 0.55  # extra turnover per investment
const BRANCH_LEVEL_MAX := 4
const BRANCH_INVEST := 3600.0  # like fuel it follows the prices of the branch, so it always pays back
const BRANCH_INVEST_GROWTH := 1.5

# ---------------------------------------------------------------- Rosacity
# One neighbourhood per look in Content.BRANCHES, in the same order, each with its own rival.
const RIVALS := ["RIVAL_CORNER", "RIVAL_WAVE", "RIVAL_CLOUD", "RIVAL_GOLDEN"]
const SHARE_START := 0.25
const SHARE_RANGE := Vector2(0.05, 0.92)
const SHARE_HAPPY := 0.0032  # gained per happy customer, less the closer to everybody
const SHARE_UNHAPPY := 0.0035
const SHARE_PRESSURE := Vector2(0.01, 0.07)  # taken back by the rival per month: flat, per own share
const RIVAL_CAMPAIGN_CHANCE := 0.25
const RIVAL_CAMPAIGN_SHARE := 0.03
const RIVAL_CAMPAIGN_FLOW := 0.86
const SHARE_FLOW := Vector2(0.85, 0.75)  # customers: base plus share times this
const GOALS := [0.35, 0.5, 0.65]  # reaching the last one makes the shop number one
const GOAL_REWARDS := [150, 500, 1400]
const CITY_REWARD := 5000  # for being number one in every neighbourhood
const LEADER_BONUS := 0.1  # permanently better prices where the shop is number one
const LEADER_FLOOR := 0.5  # a leading branch keeps at least this share
