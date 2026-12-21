## All 20 hand-crafted, deterministic levels of LAZY SHIFT.
##
## Shelf format:
##   "front": exactly 3 slots, "" = empty slot.
##   "queue": back layers (each exactly 3 slots), queue[0] slides forward first.
##            Back-row goods are always shown (darkened) behind the front row.
##   "unlock_matches": 0 = open shelf, N = locked until N matches are cleared anywhere.
##   "lock_type":  "shutter" (default for locked shelves) = rolling metal shutter, or
##                 "fridge" = glass-door cooler. Fridge items are FROZEN: they never move,
##                 but matching goods can be dropped into the empty fridge slots.
##   "group":      shelves sharing a group id share one lock overlay (and one counter).
##                 A group may span 2 consecutive shelves = two rows in one column.
##                 A fridge is always a 2-row group ("Holds two 3-item shelves").
##   "handle_side": fridge door handle, "left" (door slides right) or "right".
## Zones: Produce & Dairy (1-5), Snacks & Drinks (6-10), Cold Storage (11-15),
##   Backroom / VIP (16-20); see ItemCatalog.ZONE_POOLS. VIP goods never appear before 16.
## Rare items (ItemCatalog.RARE_LEVELS): rare_egg in levels 6, 12 and 18, the
##   limited_orange_bag in level 16; exactly 3 copies there and none anywhere else.
## Cheats (ItemCatalog.RECIPES): red paint on a green apple or a cream bag, orange juice
##   poured on a cream bag.
## Difficulty (v13): Hard = 8 and 15, Super Hard = 11 and 20, Normal = every other level.
##   8, 11, 15 and 20 are tight boards (1-2 free front slots, full back layers, no pair in
##   any front row) built by tools/level_forge.gd and checked by the solver. Every time
##   limit is half of the v12 one (rounded to 5 s).
## Item ids:
##   "ball_tube" = upright tube (Red-Yellow-White, top to bottom), "ball_tube:1" = flipped.
##
## Every layout was checked by the solver in board_controller.gd (it models painting,
## flipping and frozen fridge goods): each level has a winning line. The layouts were
## produced by tools/level_forge.gd, which randomly places the limited bags and the
## fridge goods and keeps a placement only when the solver proves it winnable.
class_name LevelData
extends RefCounted

const LEVELS: Array = [
	{
		"id": 1, "name": "Clock In", "difficulty": "Normal", "time_limit": 45,
		"tutorial": "Drag or tap goods so 3 identical items share a shelf.",
		"shelves": [
			{"front": ["apple_red", "apple_red", ""], "queue": [], "unlock_matches": 0},
			{"front": ["milk", "apple_red", "milk"], "queue": [], "unlock_matches": 0},
			{"front": ["milk", "", ""], "queue": [], "unlock_matches": 0},
		],
	},
	{
		"id": 2, "name": "A Little Touch-Up", "difficulty": "Normal", "time_limit": 45,
		"tutorial": "Drag the red paint over the green apple and HOLD until the ring fills.",
		"shelves": [
			{"front": ["apple_red", "apple_green", "apple_red"], "queue": [], "unlock_matches": 0},
			{"front": ["jar_empty", "", "jar_empty"], "queue": [], "unlock_matches": 0},
			{"front": ["", "paint_jar_red", ""], "queue": [], "unlock_matches": 0},
		],
	},
	{
		"id": 3, "name": "Flip It", "difficulty": "Normal", "time_limit": 50,
		"tutorial": "Tap the upside-down tube twice (or double-tap it) to flip it.",
		"shelves": [
			{"front": ["ball_tube", "ball_tube:1", "ball_tube"], "queue": [], "unlock_matches": 0},
			{"front": ["milk", "cheese", ""], "queue": [["cheese", "", "milk"]], "unlock_matches": 0},
			{"front": ["milk", "", "cheese"], "queue": [], "unlock_matches": 0},
		],
	},
	{
		"id": 4, "name": "Paint Job", "difficulty": "Normal", "time_limit": 50,
		"shelves": [
			{"front": ["egg", "milk", "egg"], "queue": [["", "apple_green", ""]], "unlock_matches": 0},
			{"front": ["cheese", "milk", "apple_red"], "queue": [["", "cheese", "jar_empty"]], "unlock_matches": 0},
			{"front": ["", "", ""], "queue": [], "unlock_matches": 0},
			{"front": ["jar_empty", "milk", "egg"], "queue": [["paint_jar_red", "apple_red", "cheese"]], "unlock_matches": 0},
		],
	},
	{
		"id": 5, "name": "Tube Trouble", "difficulty": "Normal", "time_limit": 55,
		"shelves": [
			{"front": ["ball_tube", "carrot", "carrot"], "queue": [["egg", "", ""], ["", "cheese", "milk"]], "unlock_matches": 0},
			{"front": ["milk", "", "egg"], "queue": [], "unlock_matches": 0},
			{"front": ["", "milk", "carrot"], "queue": [], "unlock_matches": 0},
			{"front": ["", "carrot", "cheese"], "queue": [], "unlock_matches": 0},
			{"front": ["ball_tube", "ball_tube:1", "cheese"], "queue": [["", "carrot", "carrot"], ["egg", "", ""]], "unlock_matches": 0},
		],
	},
	{
		"id": 6, "name": "Staff Only", "difficulty": "Normal", "time_limit": 55,
		"shelves": [
			{"front": ["", "lays", "donut"], "queue": [["", "", "lays"]], "unlock_matches": 0},
			{"front": ["ruffles", "ruffles", ""], "queue": [], "unlock_matches": 0},
			{"front": ["", "rare_egg", "soda_can"], "queue": [["soda_can", "", "soda_can"]], "unlock_matches": 0},
			{"front": ["donut", "rare_egg", "rare_egg"], "queue": [], "unlock_matches": 0},
			{"front": ["ruffles", "lays", "donut"], "queue": [], "unlock_matches": 1, "lock_type": "shutter"},
		],
	},
	{
		"id": 7, "name": "Tight Squeeze", "difficulty": "Normal", "time_limit": 60,
		"shelves": [
			{"front": ["apple_green", "lays", "ruffles"], "queue": [["", "lays", ""]], "unlock_matches": 0},
			{"front": ["apple_red", "ruffles", "soda_can"], "queue": [["lays", "", ""], ["", "jar_empty", ""]], "unlock_matches": 0},
			{"front": ["paint_jar_red", "ruffles", "choco"], "queue": [], "unlock_matches": 0},
			{"front": ["lays", "", "soda_can"], "queue": [["choco", "", ""]], "unlock_matches": 0},
			{"front": ["ruffles", "", "lays"], "queue": [["lays", "", "ruffles"], ["", "", "jar_empty"]], "unlock_matches": 0},
			{"front": ["apple_red", "ruffles", "choco"], "queue": [["", "soda_can", ""]], "unlock_matches": 0},
		],
	},
	{
		"id": 8, "name": "Special Delivery", "difficulty": "Hard", "time_limit": 60,
		"shelves": [
			{"front": ["lays", "", "choco"], "queue": [["orange_juice", "lays", "soda_can"], ["ruffles", "jar_empty", "donut"]], "unlock_matches": 0},
			{"front": ["orange_juice", "donut", "ruffles"], "queue": [["choco", "ruffles", "jar_empty"], ["choco", "orange_juice", "donut"]], "unlock_matches": 0},
			{"front": ["donut", "ruffles", "soda_can"], "queue": [["soda_can", "ball_tube:1", "lays"]], "unlock_matches": 0},
			{"front": ["donut", "lays", "soda_can"], "queue": [["", "choco", "soda_can"], ["orange_juice", "lays", "donut"]], "unlock_matches": 0},
			{"front": ["orange_juice", "", "choco"], "queue": [["ruffles", "orange_juice", "ball_tube:1"]], "unlock_matches": 0},
			{"front": ["choco", "ball_tube:1", "lays"], "queue": [["soda_can", "jar_empty", "ruffles"]], "unlock_matches": 2, "lock_type": "shutter"},
		],
	},
	{
		"id": 9, "name": "Double Coat", "difficulty": "Normal", "time_limit": 60,
		"shelves": [
			{"front": ["donut", "donut", ""], "queue": [["apple_green", "", ""]], "unlock_matches": 0},
			{"front": ["lays", "apple_red", "donut"], "queue": [["", "ruffles", ""]], "unlock_matches": 0},
			{"front": ["", "soda_can", "donut"], "queue": [["ruffles", "", ""], ["ruffles", "ruffles", "donut"]], "unlock_matches": 0},
			{"front": ["soda_can", "donut", "soda_can"], "queue": [["ruffles", "", ""], ["", "", "ruffles"]], "unlock_matches": 0},
			{"front": ["paint_jar_red", "", "lays"], "queue": [["soda_can", "apple_green", ""]], "unlock_matches": 0},
			{"front": ["soda_can", "jar_empty", "soda_can"], "queue": [["paint_jar_red", "lays", ""]], "unlock_matches": 0},
		],
	},
	{
		"id": 10, "name": "Cold Drinks", "difficulty": "Normal", "time_limit": 75,
		"tutorial": "Fridge goods are frozen in place. Bring matching items to them!",
		"shelves": [
			{"front": ["", "lays", "choco"], "queue": [["donut", "ruffles", ""]], "unlock_matches": 0},
			{"front": ["orange_juice", "orange_juice", ""], "queue": [["lays", "ruffles", ""]], "unlock_matches": 0},
			{"front": ["ruffles", "lays", "lays"], "queue": [["soda_can", "", "orange_juice"]], "unlock_matches": 0},
			{"front": ["", "lays", "lays"], "queue": [["lays", "lays", "donut"]], "unlock_matches": 0},
			{"front": ["soda_can", "donut", "choco"], "queue": [["soda_can", "", "donut"]], "unlock_matches": 1, "lock_type": "shutter", "group": "shutter"},
			{"front": ["choco", "soda_can", "donut"], "queue": [["donut", "", ""]], "unlock_matches": 1, "lock_type": "shutter", "group": "shutter"},
			{"front": ["soda_can", "soda_can", ""], "queue": [], "unlock_matches": 2, "lock_type": "fridge", "group": "fridge", "handle_side": "left"},
			{"front": ["", "lays", ""], "queue": [], "unlock_matches": 2, "lock_type": "fridge", "group": "fridge", "handle_side": "left"},
		],
	},
	{
		"id": 11, "name": "Coffee Break", "difficulty": "Super Hard", "time_limit": 60,
		"shelves": [
			{"front": ["soda_can", "orange_juice", "red_soda_can"], "queue": [["red_soda_can", "ball_tube", "fish"], ["beer", "red_soda_can", "soda_can"]], "unlock_matches": 0},
			{"front": ["soda_can", "fish", "beer"], "queue": [["soda_can", "red_soda_can", "orange_juice"], ["fish", "red_soda_can", "orange_juice"]], "unlock_matches": 0},
			{"front": ["soda_can", "red_soda_can", "fish"], "queue": [["fish", "soda_can", "beer"], ["orange_juice", "red_soda_can", "soda_can"]], "unlock_matches": 0},
			{"front": ["orange_juice", "beer", "fish"], "queue": [["orange_juice", "", "soda_can"]], "unlock_matches": 0},
			{"front": ["ball_tube", "beer", ""], "queue": [["fish", "beer", "ball_tube"], ["orange_juice", "soda_can", "beer"]], "unlock_matches": 0},
			{"front": ["orange_juice", "ball_tube:1", "red_soda_can"], "queue": [["fish", "", "beer"]], "unlock_matches": 0},
			{"front": ["ball_tube:1", "orange_juice", "fish"], "queue": [["beer", "ball_tube", "red_soda_can"]], "unlock_matches": 3, "lock_type": "shutter"},
		],
	},
	{
		"id": 12, "name": "Egg & Flip", "difficulty": "Normal", "time_limit": 70,
		"shelves": [
			{"front": ["rare_egg", "fish", "beer"], "queue": [["", "", "ball_tube:1"]], "unlock_matches": 0},
			{"front": ["red_soda_can", "orange_juice", "beer"], "queue": [["", "fish", ""], ["", "", "soda_can"], ["", "", "rare_egg"]], "unlock_matches": 0},
			{"front": ["beer", "beer", ""], "queue": [], "unlock_matches": 2, "lock_type": "fridge", "group": "fridge", "handle_side": "right"},
			{"front": ["", "fish", ""], "queue": [], "unlock_matches": 2, "lock_type": "fridge", "group": "fridge", "handle_side": "right"},
			{"front": ["soda_can", "orange_juice", "beer"], "queue": [["beer", "fish", "soda_can"]], "unlock_matches": 0},
			{"front": ["", "soda_can", "soda_can"], "queue": [["", "", "red_soda_can"], ["red_soda_can", "", ""], ["", "", "rare_egg"]], "unlock_matches": 0},
			{"front": ["", "ball_tube", "ball_tube:1"], "queue": [["ball_tube:1", "", "beer"]], "unlock_matches": 0},
			{"front": ["soda_can", "beer", "fish"], "queue": [["", "soda_can", "fish"], ["red_soda_can", "ball_tube:1", "ball_tube"]], "unlock_matches": 0},
			{"front": ["beer", "red_soda_can", "soda_can"], "queue": [["soda_can", "red_soda_can", "orange_juice"]], "unlock_matches": 2, "lock_type": "shutter"},
		],
	},
	{
		"id": 13, "name": "Plan the Shortcut", "difficulty": "Normal", "time_limit": 65,
		"shelves": [
			{"front": ["ball_tube", "orange_juice", "beer"], "queue": [], "unlock_matches": 0},
			{"front": ["fish", "ball_tube:1", "soda_can"], "queue": [["beer", "", ""]], "unlock_matches": 0},
			{"front": ["", "soda_can", ""], "queue": [["", "", "orange_juice"], ["fish", "", ""]], "unlock_matches": 0},
			{"front": ["ball_tube", "red_soda_can", "beer"], "queue": [], "unlock_matches": 0},
			{"front": ["red_soda_can", "soda_can", "orange_juice"], "queue": [["", "", "soda_can"], ["beer", "soda_can", "beer"]], "unlock_matches": 0},
			{"front": ["orange_juice", "", "beer"], "queue": [["", "soda_can", ""]], "unlock_matches": 0},
			{"front": ["orange_juice", "ball_tube:1", "orange_juice"], "queue": [["ball_tube:1", "ball_tube:1", "fish"], ["red_soda_can", "", ""]], "unlock_matches": 0},
		],
	},
	{
		"id": 14, "name": "No Elbow Room", "difficulty": "Normal", "time_limit": 70,
		"shelves": [
			{"front": ["soda_can", "orange_juice", ""], "queue": [["beer", "red_soda_can", ""]], "unlock_matches": 0},
			{"front": ["red_soda_can", "orange_juice", "ball_tube:1"], "queue": [["red_soda_can", "", ""]], "unlock_matches": 0},
			{"front": ["ball_tube", "soda_can", "soda_can"], "queue": [["fish", "fish", "beer"], ["", "orange_juice", ""]], "unlock_matches": 0},
			{"front": ["orange_juice", "fish", "soda_can"], "queue": [["", "soda_can", ""], ["", "orange_juice", ""]], "unlock_matches": 0},
			{"front": ["beer", "beer", ""], "queue": [], "unlock_matches": 3, "lock_type": "fridge", "group": "fridge", "handle_side": "right"},
			{"front": ["", "", "fish"], "queue": [], "unlock_matches": 3, "lock_type": "fridge", "group": "fridge", "handle_side": "right"},
			{"front": ["beer", "fish", "fish"], "queue": [["", "orange_juice", ""]], "unlock_matches": 0},
			{"front": ["fish", "red_soda_can", "soda_can"], "queue": [["red_soda_can", "fish", "orange_juice"]], "unlock_matches": 1, "lock_type": "shutter"},
			{"front": ["fish", "beer", "orange_juice"], "queue": [["red_soda_can", "ball_tube", "orange_juice"]], "unlock_matches": 2, "lock_type": "shutter"},
		],
	},
	{
		"id": 15, "name": "Inventory Day", "difficulty": "Hard", "time_limit": 75,
		"shelves": [
			{"front": ["beer", "red_soda_can", "ball_tube:1"], "queue": [["soda_can", "orange_juice", "red_soda_can"], ["beer", "red_soda_can", "soda_can"]], "unlock_matches": 0},
			{"front": ["red_soda_can", "beer", "soda_can"], "queue": [["soda_can", "beer", "orange_juice"], ["fish", "beer", "ball_tube"]], "unlock_matches": 0},
			{"front": ["beer", "orange_juice", "soda_can"], "queue": [["ball_tube:1", "orange_juice", "beer"]], "unlock_matches": 0},
			{"front": ["beer", "orange_juice", ""], "queue": [["orange_juice", "ball_tube", "fish"]], "unlock_matches": 0},
			{"front": ["red_soda_can", "red_soda_can", ""], "queue": [], "unlock_matches": 3, "lock_type": "fridge", "group": "fridge", "handle_side": "left"},
			{"front": ["", "", "soda_can"], "queue": [], "unlock_matches": 3, "lock_type": "fridge", "group": "fridge", "handle_side": "left"},
			{"front": ["fish", "", "orange_juice"], "queue": [["ball_tube", "beer", "fish"]], "unlock_matches": 0},
			{"front": ["beer", "red_soda_can", "fish"], "queue": [["fish", "soda_can", "beer"]], "unlock_matches": 0},
			{"front": ["ball_tube:1", "orange_juice", "red_soda_can"], "queue": [["soda_can", "fish", "red_soda_can"]], "unlock_matches": 2, "lock_type": "shutter"},
			{"front": ["beer", "fish", "soda_can"], "queue": [["fish", "orange_juice", ""]], "unlock_matches": 4, "lock_type": "shutter"},
		],
	},
	{
		"id": 16, "name": "Easy Money", "difficulty": "Normal", "time_limit": 65,
		"shelves": [
			{"front": ["ball_tube", "ball_tube:1", "phone"], "queue": [["", "phone", ""]], "unlock_matches": 0},
			{"front": ["", "ball_tube:1", ""], "queue": [["", "watch", "limited_orange_bag"]], "unlock_matches": 0},
			{"front": ["teapot", "ball_tube", "watch"], "queue": [["", "watch", ""]], "unlock_matches": 0},
			{"front": ["watch", "limited_orange_bag", ""], "queue": [], "unlock_matches": 0},
			{"front": ["teapot", "no_color_bag", ""], "queue": [["", "ball_tube:1", "no_color_bag"]], "unlock_matches": 0},
			{"front": ["watch", "limited_orange_bag", "teapot"], "queue": [["watch", "", ""]], "unlock_matches": 0},
			{"front": ["ball_tube", "", ""], "queue": [["", "no_color_bag", "phone"]], "unlock_matches": 0},
		],
	},
	{
		"id": 17, "name": "Back Room", "difficulty": "Normal", "time_limit": 75,
		"shelves": [
			{"front": ["phone", "watch", "teapot"], "queue": [["paint_jar_red", "phone", ""]], "unlock_matches": 0},
			{"front": ["", "no_color_bag", "watch"], "queue": [["", "", "watch"], ["watch", "phone", ""]], "unlock_matches": 0},
			{"front": ["teapot", "teapot", "phone"], "queue": [["", "paint_jar_red", ""]], "unlock_matches": 0},
			{"front": ["phone", "teapot", "teapot"], "queue": [["watch", "", ""], ["", "phone", ""]], "unlock_matches": 0},
			{"front": ["phone", "no_color_bag", "watch"], "queue": [["phone", "watch", ""], ["teapot", "", ""], ["", "phone", ""]], "unlock_matches": 0},
			{"front": ["watch", "", "teapot"], "queue": [["", "watch", ""]], "unlock_matches": 0},
			{"front": ["phone", "phone", ""], "queue": [], "unlock_matches": 3, "lock_type": "fridge", "group": "fridge", "handle_side": "left"},
			{"front": ["", "watch", ""], "queue": [], "unlock_matches": 3, "lock_type": "fridge", "group": "fridge", "handle_side": "left"},
			{"front": ["phone", "teapot", "no_color_bag"], "queue": [["watch", "phone", "teapot"], ["teapot", "watch", "paint_jar_red"]], "unlock_matches": 2, "lock_type": "shutter"},
			{"front": ["teapot", "teapot", "watch"], "queue": [["phone", "watch", "watch"], ["", "", "phone"]], "unlock_matches": 3, "lock_type": "shutter"},
		],
	},
	{
		"id": 18, "name": "Golden Egg Hunt", "difficulty": "Normal", "time_limit": 75,
		"shelves": [
			{"front": ["phone", "watch", "teapot"], "queue": [["phone", "", "phone"], ["teapot", "", "ball_tube:1"]], "unlock_matches": 0},
			{"front": ["no_color_bag", "phone", "ball_tube"], "queue": [["", "watch", ""], ["watch", "ball_tube", ""]], "unlock_matches": 0},
			{"front": ["rare_egg", "orange_juice", "teapot"], "queue": [["teapot", "teapot", "ball_tube:1"], ["teapot", "teapot", ""], ["watch", "", ""]], "unlock_matches": 0},
			{"front": ["ball_tube", "phone", "teapot"], "queue": [["phone", "", "teapot"], ["teapot", "", "ball_tube"]], "unlock_matches": 0},
			{"front": ["teapot", "ball_tube", "teapot"], "queue": [["phone", "teapot", "phone"], ["", "rare_egg", ""]], "unlock_matches": 0},
			{"front": ["watch", "orange_juice", "watch"], "queue": [["rare_egg", "watch", "no_color_bag"], ["", "", "no_color_bag"]], "unlock_matches": 0},
			{"front": ["", "phone", "ball_tube"], "queue": [["teapot", "", ""], ["", "ball_tube:1", "phone"]], "unlock_matches": 0},
			{"front": ["", "watch", "phone"], "queue": [["orange_juice", "", "teapot"], ["phone", "", ""], ["", "", "watch"]], "unlock_matches": 0},
		],
	},
	{
		"id": 19, "name": "Triple Lockdown", "difficulty": "Normal", "time_limit": 80,
		"shelves": [
			{"front": ["empty_juice", "watch", "watch"], "queue": [["teapot", "", ""], ["", "", "empty_juice"], ["", "phone", ""]], "unlock_matches": 0},
			{"front": ["phone", "orange_juice", "teapot"], "queue": [["", "watch", ""]], "unlock_matches": 0},
			{"front": ["teapot", "", "no_color_bag"], "queue": [["", "", "phone"], ["", "ball_tube:1", "phone"]], "unlock_matches": 0},
			{"front": ["watch", "phone", "teapot"], "queue": [["phone", "", ""]], "unlock_matches": 0},
			{"front": ["teapot", "teapot", ""], "queue": [["fake_yellow_bag", "", ""], ["", "", "teapot"]], "unlock_matches": 0},
			{"front": ["teapot", "teapot", "phone"], "queue": [["", "phone", ""]], "unlock_matches": 0},
			{"front": ["ball_tube", "watch", "teapot"], "queue": [["teapot", "watch", "ball_tube"], ["watch", "watch", "ball_tube"]], "unlock_matches": 1, "lock_type": "shutter"},
			{"front": ["phone", "teapot", "watch"], "queue": [["teapot", "watch", "phone"]], "unlock_matches": 2, "lock_type": "shutter"},
			{"front": ["teapot", "teapot", "watch"], "queue": [["ball_tube:1", "fake_yellow_bag", "ball_tube:1"], ["phone", "phone", "watch"]], "unlock_matches": 3, "lock_type": "shutter"},
		],
	},
	{
		"id": 20, "name": "Closing Time", "difficulty": "Super Hard", "time_limit": 85,
		"shelves": [
			{"front": ["jar_empty", "teapot", "ball_tube:1"], "queue": [["watch", "orange_juice", "phone"], ["paint_jar_red", "phone", "teapot"]], "unlock_matches": 0},
			{"front": ["watch", "teapot", "phone"], "queue": [["no_color_bag", "teapot", "phone"]], "unlock_matches": 0},
			{"front": ["paint_jar_red", "teapot", "ball_tube"], "queue": [["teapot", "watch", "phone"]], "unlock_matches": 0},
			{"front": ["phone", "jar_empty", "teapot"], "queue": [["ball_tube", "no_color_bag", "phone"], ["fake_red_bag", "watch", "teapot"]], "unlock_matches": 0},
			{"front": ["phone", "teapot", ""], "queue": [["ball_tube:1", "fake_red_bag", "phone"]], "unlock_matches": 0},
			{"front": ["orange_juice", "watch", "no_color_bag"], "queue": [["ball_tube", "fake_red_bag", "no_color_bag"]], "unlock_matches": 0},
			{"front": ["teapot", "phone", "no_color_bag"], "queue": [["ball_tube", "watch", "teapot"]], "unlock_matches": 0},
			{"front": ["jar_empty", "phone", "watch"], "queue": [["", "no_color_bag", "teapot"]], "unlock_matches": 3, "lock_type": "shutter"},
			{"front": ["orange_juice", "phone", "watch"], "queue": [["", "watch", "paint_jar_red"]], "unlock_matches": 5, "lock_type": "shutter"},
		],
	},
]


## The 4 zones, 5 levels each (see ItemCatalog.ZONE_POOLS for their goods).
const ZONES := ["produce_dairy", "snacks_drinks", "cold_storage", "backroom_vip"]
const ZONE_NAMES := {"produce_dairy": "Produce & Dairy", "snacks_drinks": "Snacks & Drinks",
	"cold_storage": "Cold Storage", "backroom_vip": "Backroom / VIP"}


## Levels 1-5 produce_dairy, 6-10 snacks_drinks, 11-15 cold_storage, 16-20 backroom_vip.
static func get_zone_for_level(level: int) -> String:
	return ZONES[clampi((level - 1) / 5, 0, ZONES.size() - 1)]


static func count() -> int:
	return LEVELS.size()


## Returns a deep copy, so the game can change it freely and a retry is always identical.
static func get_level(level_number: int) -> Dictionary:
	var idx: int = clampi(level_number, 1, LEVELS.size()) - 1
	return (LEVELS[idx] as Dictionary).duplicate(true)


## Removes the Mystery "?" prefix (keeps any ":1" orientation suffix).
static func strip_mystery(id: String) -> String:
	return id.substr(1) if id.begins_with("?") else id


const LIMITED_DIFFICULTIES := ["Hard", "Super Hard"]
const MAX_ROWS := 5


## Checks every level. Returns a list of problems (empty = all good).
## With check_solvable = true it also runs the solver on every level (used by tests).
static func validate_all_levels(check_solvable: bool = false) -> PackedStringArray:
	var errors := PackedStringArray()
	for level: Dictionary in LEVELS:
		errors.append_array(validate_level(level, check_solvable))
	return errors


## Checks one level:
##  - every shelf front and back layer is exactly 3 slots wide
##  - at least 1 empty front slot on an open (unlocked, non-fridge) shelf at the start
##  - every item_id total is a multiple of 3 after some set of cheat conversions
##    (ItemCatalog.RECIPES); ball_tube is counted
##    regardless of orientation
##  - lock groups: valid lock_type, consecutive members, 1-2 rows, same counter;
##    a fridge is a 2-row group with no back layers, each row's frozen goods are a
##    single plain kind (so the row can still be completed)
##  - rare items: exactly 3 in their scheduled levels, none elsewhere; no VIP goods
##    before level 16
##  - the gondola fits in MAX_ROWS rows
static func validate_level(level: Dictionary, check_solvable: bool = false) -> PackedStringArray:
	var errors := PackedStringArray()
	var tag := "Level %d" % int(level["id"])
	var counts := {}
	var empty_open_front := 0
	var shelves: Array = level["shelves"]
	var groups := {}
	for si in shelves.size():
		var shelf: Dictionary = shelves[si]
		var front: Array = shelf["front"]
		var unlock := int(shelf.get("unlock_matches", 0))
		var lock_type := String(shelf.get("lock_type", "shutter" if unlock > 0 else ""))
		if not ["", "shutter", "fridge"].has(lock_type):
			errors.append("%s shelf %d: unknown lock_type '%s'" % [tag, si, lock_type])
		if lock_type == "fridge" and unlock <= 0:
			errors.append("%s shelf %d: a fridge needs unlock_matches > 0" % [tag, si])
		if lock_type == "shutter" and unlock <= 0:
			errors.append("%s shelf %d: a shutter needs unlock_matches > 0" % [tag, si])
		if shelf.has("group"):
			var gid := String(shelf["group"])
			if not groups.has(gid):
				groups[gid] = []
			(groups[gid] as Array).append(si)
		if front.size() != 3:
			errors.append("%s shelf %d: front must have exactly 3 slots" % [tag, si])
		var is_open: bool = unlock == 0 and lock_type != "fridge"
		var frozen_kinds := {}
		for id: String in front:
			if id.begins_with("?"):
				errors.append("%s shelf %d: mystery items were removed" % [tag, si])
			if id == "":
				if is_open:
					empty_open_front += 1
			else:
				var key := ItemCatalog.base_id(id)
				counts[key] = int(counts.get(key, 0)) + 1
				if lock_type == "fridge":
					frozen_kinds[ItemCatalog.solver_key(id)] = true
					if ItemCatalog.is_flippable(id) or ItemCatalog.PAINT_FAMILY.has(id) or ItemCatalog.is_rare(id):
						errors.append("%s shelf %d: '%s' can't be a frozen fridge item" % [tag, si, id])
		if frozen_kinds.size() > 1:
			errors.append("%s shelf %d: frozen goods in one fridge row must be a single kind" % [tag, si])
		if lock_type == "fridge" and not (shelf["queue"] as Array).is_empty():
			errors.append("%s shelf %d: fridge rows have no back layers" % [tag, si])
		if front.size() == 3 and front[0] != "" and front[0] == front[1] and front[1] == front[2]:
			errors.append("%s shelf %d: starts with a finished match" % [tag, si])
		var queue: Array = shelf["queue"]
		for li in queue.size():
			var layer: Array = queue[li]
			if layer.size() != 3:
				errors.append("%s shelf %d: every back layer must have exactly 3 slots" % [tag, si])
			var filled := 0
			for id: String in layer:
				if id != "":
					filled += 1
					var key := ItemCatalog.base_id(id)
					counts[key] = int(counts.get(key, 0)) + 1
			if filled == 0:
				errors.append("%s shelf %d: empty back layer" % [tag, si])
	for gid: String in groups.keys():
		var members: Array = groups[gid]
		var first: Dictionary = shelves[int(members[0])]
		if members.size() > 2:
			errors.append("%s group '%s': at most 2 rows" % [tag, gid])
		for k in members.size():
			var sh: Dictionary = shelves[int(members[k])]
			if k > 0 and int(members[k]) != int(members[k - 1]) + 1:
				errors.append("%s group '%s': members must be consecutive shelves" % [tag, gid])
			if int(sh.get("unlock_matches", 0)) != int(first.get("unlock_matches", 0)) or String(sh.get("lock_type", "")) != String(first.get("lock_type", "")):
				errors.append("%s group '%s': members need the same lock_type and unlock_matches" % [tag, gid])
		if String(first.get("lock_type", "")) == "fridge" and members.size() != 2:
			errors.append("%s group '%s': a fridge holds exactly two 3-slot rows" % [tag, gid])
	for si2 in shelves.size():
		var sh2: Dictionary = shelves[si2]
		if String(sh2.get("lock_type", "")) == "fridge" and not sh2.has("group"):
			errors.append("%s shelf %d: a fridge row needs a group (2 rows)" % [tag, si2])
	for id: String in counts.keys():
		if not ItemCatalog.has_item(id):
			errors.append("%s: unknown item_id '%s'" % [tag, id])
	if not _counts_work_after_paint(counts):
		errors.append("%s: item totals are not multiples of 3 even after paint conversions %s" % [tag, str(counts)])
	if empty_open_front < 1:
		errors.append("%s: needs at least 1 empty front slot on an unlocked shelf" % tag)
	var lid := int(level["id"])
	for rare: String in ItemCatalog.RARE_LEVELS.keys():
		var n := int(counts.get(rare, 0))
		if (ItemCatalog.RARE_LEVELS[rare] as Array).has(lid):
			if n != 3:
				errors.append("%s: needs exactly 3 '%s', found %d" % [tag, rare, n])
		elif n > 0:
			errors.append("%s: '%s' only belongs in levels %s" % [tag, rare, str(ItemCatalog.RARE_LEVELS[rare])])
	if lid < 16:
		for id: String in counts.keys():
			if ItemCatalog.VIP_ONLY.has(id) and not ItemCatalog.RARE.has(id):
				errors.append("%s: VIP item '%s' before level 16" % [tag, id])
	if grid_rows(level) > MAX_ROWS:
		errors.append("%s: the gondola needs %d rows (max %d)" % [tag, grid_rows(level), MAX_ROWS])
	if check_solvable:
		var state := BoardController.state_from_level(level)
		var result := BoardController.solve_state(state, 0, 60000)
		if not bool(result["ok"]):
			errors.append("%s: solver found no winning line" % tag)
	return errors


## Number of gondola rows the Board will use (2 columns, 2-row groups fill one column).
static func grid_rows(level: Dictionary) -> int:
	var shelves: Array = level["shelves"]
	var occ := {}
	var rows := 0
	var i := 0
	while i < shelves.size():
		var span := 1
		var gid := String((shelves[i] as Dictionary).get("group", ""))
		if gid != "" and i + 1 < shelves.size() and String((shelves[i + 1] as Dictionary).get("group", "")) == gid:
			span = 2
		var placed := false
		var row := 0
		while not placed:
			for col in 2:
				if not occ.has(Vector2i(col, row)) and (span == 1 or not occ.has(Vector2i(col, row + 1))):
					for k in span:
						occ[Vector2i(col, row + k)] = true
					rows = maxi(rows, row + span)
					placed = true
					break
			row += 1
		i += span
	return rows


## Total count of the Limited bag in a level.
static func limited_count(level: Dictionary) -> int:
	var n := 0
	for sh: Dictionary in level["shelves"]:
		for id: String in sh["front"]:
			if ItemCatalog.base_id(id) == ItemCatalog.LIMITED:
				n += 1
		for layer: Array in sh["queue"]:
			for id: String in layer:
				if ItemCatalog.base_id(id) == ItemCatalog.LIMITED:
					n += 1
	return n


## True if some number of cheat conversions (ItemCatalog.RECIPES) leaves every item
## total a multiple of 3.
static func _counts_work_after_paint(counts: Dictionary) -> bool:
	return _counts_search(counts, 0)


static func _counts_search(counts: Dictionary, r: int) -> bool:
	if r >= ItemCatalog.RECIPES.size():
		for id: String in counts.keys():
			if int(counts[id]) % 3 != 0:
				return false
		return true
	var rec: Array = ItemCatalog.RECIPES[r]
	var most := mini(int(counts.get(rec[0], 0)), int(counts.get(rec[1], 0)))
	for k in range(0, most + 1):
		var after := counts.duplicate()
		after[rec[0]] = int(counts.get(rec[0], 0)) - k
		after[rec[1]] = int(counts.get(rec[1], 0)) - k
		after[rec[2]] = int(counts.get(rec[2], 0)) + k
		after[rec[3]] = int(counts.get(rec[3], 0)) + k
		if _counts_search(after, r + 1):
			return true
	return false
