## The goods on the shelves. Every item id is exactly its PNG file name in
## res://assets/items/ (id "beer" -> beer.png). An item with no PNG falls back to the
## drawing in item_node.gd. Each item also has a colour (used for effects) and a short
## text badge ("symbol").
##
## Special items:
##   RECIPES (cheats)  drag a tool over its target and HOLD:
##                     paint_jar_red + apple_green  -> jar_empty + apple_red
##                     paint_jar_red + no_color_bag -> jar_empty + fake_red_bag
##                     orange_juice  + no_color_bag -> empty_juice + fake_yellow_bag
##   FAKE_BAGS         matching 3 fake bags of one colour = "Nice Trick!" (+20 gold).
##   RARE              rare_egg (levels 6, 12, 18) and limited_orange_bag (level 16):
##                     exactly 3 copies, matching all 3 = +50 gold.
##   ball_tube         orientation-sensitive. "ball_tube" is upright, "ball_tube:1" is
##                     flipped. Only tubes with the SAME orientation match.
class_name ItemCatalog
extends RefCounted

const TUBE := "ball_tube"
const PAINT_JAR := "paint_jar_red"
const EMPTY_JAR := "jar_empty"
const GREEN_APPLE := "apple_green"
const RED_APPLE := "apple_red"
const JUICE := "orange_juice"
const EMPTY_JUICE := "empty_juice"
const PLAIN_BAG := "no_color_bag"
const FAKE_RED_BAG := "fake_red_bag"
const FAKE_YELLOW_BAG := "fake_yellow_bag"
const LIMITED := "limited_orange_bag"
const RARE_EGG := "rare_egg"
const LIMITED_TEXTURE_PATH := "res://assets/items/limited_orange_bag.png"

## [tool, target, tool becomes, target becomes, pop-up text, effect colour]
const RECIPES: Array = [
	[PAINT_JAR, GREEN_APPLE, EMPTY_JAR, RED_APPLE, "Painted!", Color("#e53935")],
	[PAINT_JAR, PLAIN_BAG, EMPTY_JAR, FAKE_RED_BAG, "Painted!", Color("#e53935")],
	[JUICE, PLAIN_BAG, EMPTY_JUICE, FAKE_YELLOW_BAG, "Poured!", Color("#ffa000")],
]
const FAKE_BAGS := [FAKE_RED_BAG, FAKE_YELLOW_BAG]
const RARE := [RARE_EGG, LIMITED]
## Items the Broom refuses while a cheat could still change them.
const PAINT_FAMILY := [RED_APPLE, GREEN_APPLE, PAINT_JAR, EMPTY_JAR, JUICE, EMPTY_JUICE, PLAIN_BAG, FAKE_RED_BAG, FAKE_YELLOW_BAG]

const SPRITE_DIR := "res://assets/items/"
## Kept for compatibility: every id now equals its file name.
const SPRITE_FILES := {}

const ITEMS: Array = [
	# Produce & Dairy
	{"id": "apple_red",       "name": "Red Apple",      "color": Color("#e53935"), "icon_code": "apple",     "symbol": "RA"},
	{"id": "apple_green",     "name": "Green Apple",    "color": Color("#7cb342"), "icon_code": "apple",     "symbol": "GA"},
	{"id": "milk",            "name": "Milk",           "color": Color("#42a5f5"), "icon_code": "milk",      "symbol": "Mk"},
	{"id": "egg",             "name": "Egg",            "color": Color("#e8c9a0"), "icon_code": "egg",       "symbol": "Eg"},
	{"id": "cheese",          "name": "Cheese",         "color": Color("#fbc02d"), "icon_code": "cheese",    "symbol": "Ch"},
	{"id": "carrot",          "name": "Carrot",         "color": Color("#ef6c00"), "icon_code": "carrot",    "symbol": "Ca"},
	# Snacks & Drinks
	{"id": "donut",           "name": "Donut",          "color": Color("#f06292"), "icon_code": "donut",     "symbol": "Do"},
	{"id": "lays",            "name": "Classic Chips",  "color": Color("#ffc107"), "icon_code": "chips",     "symbol": "Cp"},
	{"id": "ruffles",         "name": "Wavy Chips",     "color": Color("#1e4fd8"), "icon_code": "chips",     "symbol": "Wv"},
	{"id": "choco",           "name": "Chocolate Bar",  "color": Color("#6d4c41"), "icon_code": "choco",     "symbol": "Co"},
	{"id": "soda_can",        "name": "Soda",           "color": Color("#1565c0"), "icon_code": "soda",      "symbol": "So"},
	{"id": "orange_juice",    "name": "Orange Juice",   "color": Color("#ffa000"), "icon_code": "juice",     "symbol": "OJ"},
	{"id": "empty_juice",     "name": "Empty Bottle",   "color": Color("#b0bec5"), "icon_code": "juice",     "symbol": "EB"},
	{"id": "paint_jar_red",   "name": "Red Paint",      "color": Color("#d50000"), "icon_code": "paint_jar", "symbol": "Pt"},
	{"id": "jar_empty",       "name": "Empty Jar",      "color": Color("#78909c"), "icon_code": "jar_empty", "symbol": "Jr"},
	{"id": "ball_tube",       "name": "Ball Tube",      "color": Color("#5c6bc0"), "icon_code": "ball_tube", "symbol": "Up"},
	# Cold Storage
	{"id": "beer",            "name": "Lager Bottle",   "color": Color("#2e7d32"), "icon_code": "beer",      "symbol": "Bt"},
	{"id": "red_soda_can",    "name": "Cherry Soda",    "color": Color("#c62828"), "icon_code": "soda",      "symbol": "Rs"},
	{"id": "fish",            "name": "Fish",           "color": Color("#00897b"), "icon_code": "fish",      "symbol": "Fi"},
	# Backroom / VIP
	{"id": "phone",           "name": "Flagship Phone", "color": Color("#e07b39"), "icon_code": "phone",     "symbol": "Ph"},
	{"id": "watch",           "name": "Gold Watch",     "color": Color("#c9a227"), "icon_code": "watch",     "symbol": "Wa"},
	{"id": "teapot",          "name": "Teapot",         "color": Color("#455a64"), "icon_code": "teapot",    "symbol": "Te"},
	{"id": "no_color_bag",    "name": "Cream Bag",      "color": Color("#efe6d6"), "icon_code": "bag",       "symbol": "Bg"},
	{"id": "fake_red_bag",    "name": "Fake Red Bag",   "color": Color("#d84315"), "icon_code": "bag",       "symbol": "FR"},
	{"id": "fake_yellow_bag", "name": "Fake Orange Bag", "color": Color("#f0a35a"), "icon_code": "bag",      "symbol": "FY"},
	# Rare
	{"id": "rare_egg",        "name": "Rare Egg",       "color": Color("#ce93d8"), "icon_code": "egg",       "symbol": "RE"},
	{"id": "limited_orange_bag", "name": "Limited Edition Bag", "color": Color("#ff8f00"), "icon_code": "limited_bag", "symbol": "LE"},
]

## Theme pools per zone (levels 1-5, 6-10, 11-15, 16-20). Cheat tools and ball tubes are
## game mechanics and may appear outside their home zone; VIP goods never appear before 16.
const ZONE_POOLS: Array = [
	["milk", "egg", "cheese", "carrot", "apple_red", "apple_green"],
	["donut", "lays", "ruffles", "choco", "soda_can", "orange_juice", "paint_jar_red", "jar_empty"],
	["beer", "red_soda_can", "fish", "soda_can", "orange_juice"],
	["limited_orange_bag", "no_color_bag", "phone", "watch", "teapot"],
]
const VIP_ONLY := ["no_color_bag", "fake_red_bag", "fake_yellow_bag", "phone", "watch", "teapot", "limited_orange_bag"]
## Which levels carry which rare item (exactly 3 copies there, none anywhere else).
const RARE_LEVELS := {"rare_egg": [6, 12, 18], "limited_orange_bag": [16]}
const RARE_BONUS_COINS := 50
const TRICK_BONUS_COINS := 20


## The cheat for this tool dropped on this target, or [] if none.
static func recipe(tool: String, target: String) -> Array:
	for r: Array in RECIPES:
		if r[0] == tool and r[1] == target:
			return r
	return []


static func is_cheat_tool(id: String) -> bool:
	for r: Array in RECIPES:
		if r[0] == id:
			return true
	return false


static func is_rare(id: String) -> bool:
	return RARE.has(base_id(id))


static var _by_id: Dictionary = {}
static var _textures: Dictionary = {}


static func _ensure_index() -> void:
	if _by_id.is_empty():
		for item: Dictionary in ITEMS:
			_by_id[item["id"]] = item


## "?ball_tube:1" -> "ball_tube"
static func base_id(id: String) -> String:
	var s := id.substr(1) if id.begins_with("?") else id
	var colon := s.find(":")
	return s.substr(0, colon) if colon >= 0 else s


## 0 = upright, 1 = flipped (only meaningful for ball_tube).
static func orientation(id: String) -> int:
	var colon := id.find(":")
	return int(id.substr(colon + 1)) if colon >= 0 else 0


static func is_flippable(id: String) -> bool:
	return base_id(id) == TUBE


## Returns the id of the same item turned upside down.
static func flipped(id: String) -> String:
	if not is_flippable(id):
		return id
	return TUBE if orientation(id) == 1 else TUBE + ":1"


## The key the solver uses: orientation is ignored because flipping is free.
static func solver_key(id: String) -> String:
	return TUBE if is_flippable(id) else id


static func has_item(id: String) -> bool:
	_ensure_index()
	return _by_id.has(base_id(id))


static func get_item(id: String) -> Dictionary:
	_ensure_index()
	return _by_id.get(base_id(id), {"id": id, "name": id, "color": Color.GRAY, "icon_code": "", "symbol": "?"})


static func symbol_for(id: String) -> String:
	if is_flippable(id):
		return "Dn" if orientation(id) == 1 else "Up"
	return String(get_item(id)["symbol"])


## res://assets/items/<file>.png for this item (orientation and "?" are ignored).
static func sprite_path(id: String) -> String:
	var base := base_id(id)
	if base == LIMITED:
		return LIMITED_TEXTURE_PATH
	return SPRITE_DIR + String(SPRITE_FILES.get(base, base + ".png"))


## The item's sprite, or null when no PNG exists (the item is then drawn in code).
static func sprite_texture(id: String) -> Texture2D:
	var path := sprite_path(id)
	if not _textures.has(path):
		_textures[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _textures[path]


static func has_sprite(id: String) -> bool:
	return sprite_texture(id) != null
