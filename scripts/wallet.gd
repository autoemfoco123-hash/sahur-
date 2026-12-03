extends Node
## Coins, and what they buy: suits (skins), torch lenses, and items for one run.
## Coins come from playing (+10 a new sector, +25 a mission, +100 out the last door) and, on
## Android, from rewarded ads watched from the main menu (never during a match).
## Saved on this device only, encrypted (user://wallet.dat).

signal changed
signal earned(amount, why)

const SAVE_PATH := "user://wallet.dat"
const _K := "sahur-67-tung-wallet-v1"
const COIN_SECTOR := 10
const COIN_MISSION := 25
const COIN_RUN := 100
const AD_COINS := 50
const ADS_PER_DAY := 10
const MAX_ITEMS := 2

const TIERS := {
	"standard": Color(0.75, 0.75, 0.75),
	"common": Color(0.72, 0.86, 0.72),
	"rare": Color(0.45, 0.72, 1.0),
	"epic": Color(0.8, 0.5, 1.0),
	"legendary": Color(1.0, 0.75, 0.25),
}

const SKINS := [
	{"id": "default", "name": "hush standard", "tier": "standard", "price": 0, "desc": "the containment coverall.  it has seen things."},
	{"id": "charred", "name": "charred", "tier": "common", "price": 300, "desc": "burnt like his log.  embers still glow in the seams."},
	{"id": "brass", "name": "brass", "tier": "common", "price": 300, "desc": "tarnished brass, the keys' own metal.  a keyhole on the visor."},
	{"id": "greenhill", "name": "green hill", "tier": "common", "price": 300, "desc": "green hills and a blue sky, printed on.  sector 2 never left you."},
	{"id": "sixseven", "name": "six seven", "tier": "common", "price": 300, "desc": "black and white, covered in sixes and sevens."},
	{"id": "dummy", "name": "dummy", "tier": "rare", "price": 800, "desc": "a ventriloquist dummy's head.  the jaw clacks when you shout or talk."},
	{"id": "splinter", "name": "splinter grin", "tier": "rare", "price": 800, "desc": "a wooden mask: his grin, and two pinprick eyes."},
	{"id": "crew2011", "name": "2011 crew", "tier": "rare", "price": 800, "desc": "a retro white spacesuit, a gold visor, the 2011 patch."},
	{"id": "nightbliss", "name": "night bliss", "tier": "rare", "price": 800, "desc": "the grass grew on you.  it glows a little in the dark."},
	{"id": "vhs", "name": "vhs", "tier": "epic", "price": 2000, "desc": "you are on tape: the colour splits, you move in stops."},
	{"id": "storm", "name": "storm", "tier": "epic", "price": 2000, "desc": "a jupiter suit.  it flashes when the lightning does."},
	{"id": "ultra67", "name": "six seven ultra", "tier": "epic", "price": 2000, "desc": "a giant head of digits.  red eyes."},
	{"id": "tung", "name": "tung tung tung", "tier": "legendary", "price": 5000, "desc": "the whole costume: charred log, long arms, the bat.  your steps knock on wood.  your shout says sahur."},
	{"id": "masterkey", "name": "master key", "tier": "legendary", "price": 5000, "desc": "solid gold.  it glows on its own in the dark."},
]

const TORCHES := [
	{"id": "default", "name": "nv-7 ir", "tier": "standard", "price": 0, "desc": "the standard goggle torch.", "color": Color(1, 1, 1)},
	{"id": "tungsten", "name": "tungsten", "tier": "common", "price": 150, "desc": "warm yellow, like an old bulb.", "color": Color(1.25, 0.95, 0.55)},
	{"id": "darkroom", "name": "darkroom", "tier": "common", "price": 150, "desc": "red, like a darkroom lamp.", "color": Color(1.45, 0.42, 0.36)},
	{"id": "jupiter", "name": "jupiter", "tier": "rare", "price": 200, "desc": "amber, the colour of the storm.", "color": Color(1.35, 0.8, 0.42)},
	{"id": "tape", "name": "tape", "tier": "rare", "price": 250, "desc": "it flickers like a worn vhs.", "color": Color(0.95, 1.05, 1.15)},
	{"id": "keyhole", "name": "keyhole", "tier": "epic", "price": 300, "desc": "a keyhole cut in the lens.", "color": Color(1.15, 1.0, 0.75)},
	{"id": "t67", "name": "67", "tier": "epic", "price": 400, "desc": "a 6 and a 7 cut in the lens.", "color": Color(1.0, 1.0, 1.0)},
]

const ITEMS := [
	{"id": "flare", "name": "flare", "price": 60, "desc": "a red flare.  lights up the place you drop it for 30 s."},
	{"id": "cell", "name": "spare cell", "price": 80, "desc": "a stronger, wider torch for a whole sector."},
	{"id": "decoy", "name": "decoy tape", "price": 100, "desc": "plays your shout where you throw it.  he goes to look."},
	{"id": "lucky", "name": "lucky key", "price": 120, "desc": "your first photo in each sector counts double."},
	{"id": "wind", "name": "second wind", "price": 150, "desc": "once, when you go down, you get back up on your own."},
]

var coins = 0
var owned = {"default": true, "torch:default": true}
var skin = "default"
var torch = "default"
var stock = {}            # item id -> how many
var loadout = []          # item ids taken into the next run (at most MAX_ITEMS)
var ads_day = ""
var ads_count = 0
var last_run = 0          # coins the last run paid (an ad can double them once)
var last_run_doubled = true
var total_earned = 0

# this run (lives across a team's second chances, which reload the world)
var run_earned = 0
var run_keys = {}
var run_items = {}        # item id -> uses left this run
var run_active = false
var _off = false


func _ready() -> void:
	pause_mode = Node.PAUSE_MODE_PROCESS
	Game.trace("wallet")
	_off = "--server" in OS.get_cmdline_args() or "server" in OS.get_cmdline_args()
	if not _off:
		_load()
	if not OS.is_debug_build():
		return                         # the test switches below are for the editor only
	if "coins" in OS.get_cmdline_args():
		coins = max(coins, 99999)      # tests and screenshots: everything affordable
	for a in OS.get_cmdline_args():
		if a.begins_with("skin="):     # tests: wear this (not saved unless something else saves)
			skin = valid_skin(a.substr(5))
			owned[skin] = true
		if a.begins_with("torch="):
			torch = valid_torch(a.substr(6))
			owned["torch:" + torch] = true
		if a.begins_with("items="):    # tests: bring these into the run (items=flare,decoy)
			loadout = []
			for id in a.substr(6).split(","):
				stock[id] = int(stock.get(id, 0)) + 1
				loadout.append(id)


# ------------------------------------------------------------------ catalog
static func entry(kind: String, id: String) -> Dictionary:
	var list = SKINS if kind == "skin" else (TORCHES if kind == "torch" else ITEMS)
	for e in list:
		if e.id == id:
			return e
	return {}


static func valid_skin(id: String) -> String:
	return id if not entry("skin", id).empty() else "default"


static func valid_torch(id: String) -> String:
	return id if not entry("torch", id).empty() else "default"


static func torch_color(id: String) -> Color:
	return entry("torch", valid_torch(id)).get("color", Color(1, 1, 1))


func owns(kind: String, id: String) -> bool:
	return owned.has(id if kind == "skin" else kind + ":" + id)


# ------------------------------------------------------------------ spending
func buy(kind: String, id: String) -> bool:
	var e = entry(kind, id)
	if e.empty() or coins < int(e.price):
		return false
	if kind == "item":
		stock[id] = int(stock.get(id, 0)) + 1
	elif owns(kind, id):
		return false
	else:
		owned[id if kind == "skin" else kind + ":" + id] = true
	coins -= int(e.price)
	_save()
	emit_signal("changed")
	return true


func equip(kind: String, id: String) -> void:
	if not owns(kind, id):
		return
	if kind == "skin":
		skin = id
	else:
		torch = id
	_save()
	emit_signal("changed")


## Take an item into the next run, or leave it home. False: no room (or none left).
func toggle_item(id: String) -> bool:
	if id in loadout:
		loadout.erase(id)
	elif int(stock.get(id, 0)) <= 0 or loadout.size() >= MAX_ITEMS:
		return false
	else:
		loadout.append(id)
	_save()
	emit_signal("changed")
	return true


## What the others need to know about you: your suit, your torch, what you bring.
func look() -> Dictionary:
	var items = []
	for id in loadout:
		if int(stock.get(id, 0)) > 0:
			items.append(id)
	return {"skin": skin, "torch": torch, "items": items}


# ------------------------------------------------------------------ the run
## A new run begins (not a second chance): the items you took are used up now.
func start_run() -> void:
	if _off:
		return
	run_earned = 0
	run_keys = {}
	run_items = {}
	run_active = true
	for id in look().items:
		stock[id] = int(stock.get(id, 0)) - 1
		run_items[id] = 1
		if stock[id] <= 0:
			stock.erase(id)
	var keep = []
	for id in loadout:
		if int(stock.get(id, 0)) > 0:
			keep.append(id)
	loadout = keep
	last_run = 0
	last_run_doubled = false
	_save()
	emit_signal("changed")


func has_item(id: String) -> bool:
	return int(run_items.get(id, 0)) > 0


func use_item(id: String) -> bool:
	if not has_item(id):
		return false
	run_items[id] = int(run_items[id]) - 1
	emit_signal("changed")
	return true


## Coins for something done in this run; each key pays once per run.
func earn(key: String, amount: int, why: String) -> void:
	if _off or not run_active or run_keys.has(key):
		return
	run_keys[key] = true
	coins += amount
	run_earned += amount
	total_earned += amount
	last_run = run_earned
	_save()
	emit_signal("earned", amount, why)
	emit_signal("changed")


func sector_reached(s: int) -> void:
	earn("s%d" % s, COIN_SECTOR, "new sector")


func mission_done(s: int, i: int) -> void:
	earn("m%d_%d" % [s, i], COIN_MISSION, "mission")


func run_finished() -> void:
	earn("out", COIN_RUN, "you made it out")
	run_active = false


# ------------------------------------------------------------------ ads (main menu only)
func _today() -> String:
	var d = OS.get_date()
	return "%04d-%02d-%02d" % [d.year, d.month, d.day]


func ads_left() -> int:
	if ads_day != _today():
		return ADS_PER_DAY
	return int(max(0, ADS_PER_DAY - ads_count))


func ad_reward() -> void:
	if ads_day != _today():
		ads_day = _today()
		ads_count = 0
	ads_count += 1
	coins += AD_COINS
	_save()
	emit_signal("earned", AD_COINS, "thanks for watching")
	emit_signal("changed")


func can_double() -> bool:
	return last_run > 0 and not last_run_doubled


func double_last() -> void:
	if not can_double():
		return
	coins += last_run
	last_run_doubled = true
	_save()
	emit_signal("earned", last_run, "last run doubled")
	emit_signal("changed")


# ------------------------------------------------------------------ save
func _state() -> Dictionary:
	return {"coins": coins, "owned": owned.keys(), "skin": skin, "torch": torch, "stock": stock,
		"loadout": loadout, "ads_day": ads_day, "ads_count": ads_count, "last_run": last_run,
		"last_run_doubled": last_run_doubled, "total": total_earned}


func _save() -> void:
	if _off:
		return
	var f = File.new()
	if f.open_encrypted_with_pass(SAVE_PATH, File.WRITE, _K) != OK:
		return
	var s = _state()
	var body = to_json(s)
	f.store_string(to_json({"d": body, "h": (body + _K).sha256_text().substr(0, 16)}))
	f.close()


func _load() -> void:
	var f = File.new()
	if not f.file_exists(SAVE_PATH) or f.open_encrypted_with_pass(SAVE_PATH, File.READ, _K) != OK:
		return
	var outer = parse_json(f.get_as_text())
	f.close()
	if typeof(outer) != TYPE_DICTIONARY or typeof(outer.get("d")) != TYPE_STRING:
		return
	if (outer.d + _K).sha256_text().substr(0, 16) != outer.get("h", ""):
		return
	var s = parse_json(outer.d)
	if typeof(s) != TYPE_DICTIONARY:
		return
	coins = int(s.get("coins", 0))
	owned = {"default": true, "torch:default": true}
	for k in s.get("owned", []):
		owned[str(k)] = true
	skin = valid_skin(str(s.get("skin", "default")))
	torch = valid_torch(str(s.get("torch", "default")))
	if not owns("skin", skin):
		skin = "default"
	if not owns("torch", torch):
		torch = "default"
	stock = {}
	var st = s.get("stock", {})
	if typeof(st) == TYPE_DICTIONARY:
		for k in st:
			if not entry("item", str(k)).empty() and int(st[k]) > 0:
				stock[str(k)] = int(st[k])
	loadout = []
	for k in s.get("loadout", []):
		if stock.has(str(k)) and loadout.size() < MAX_ITEMS and not str(k) in loadout:
			loadout.append(str(k))
	ads_day = str(s.get("ads_day", ""))
	ads_count = int(s.get("ads_count", 0))
	last_run = int(s.get("last_run", 0))
	last_run_doubled = bool(s.get("last_run_doubled", true))
	total_earned = int(s.get("total", 0))
