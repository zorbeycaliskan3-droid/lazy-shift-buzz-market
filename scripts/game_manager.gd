## Autoload "GameManager": current level, saved progress (user://save.cfg, a ConfigFile;
## an older user://save.json is migrated once), stars, best scores, coins, the booster
## inventory, lives (5 max, +1 every 15 minutes, offline time included), the 8-hour
## Shift meter and haptics.
## Sound effects and music live in the AudioManager autoload (it reads the SFX / Music
## toggles from here).
extends Node

signal progress_changed
signal coins_changed(coins: int)
signal settings_changed
signal lives_changed(lives: int)

const SAVE_PATH := "user://save.cfg"
const LEGACY_SAVE_PATH := "user://save.json"
## One life comes back every 15 minutes (real Unix time, so offline time counts).
const LIFE_REGEN_SECONDS := 15 * 60
## Audio / haptics settings live in their own ConfigFile (progress stays in save.json).
const SETTINGS_PATH := "user://settings.cfg"
const MAX_LIVES := 5
## 8-hour Shift meter: every second left on the clock when a level is won adds one
## shift minute. 480 minutes = a full shift = one random reward.
const SHIFT_MINUTES := 480
const SHIFT_MAX_STORED := SHIFT_MINUTES * 3
const SHIFT_BOOSTERS := ["barcode_scanner", "broom", "freeze", "turtle"]
const SAVE_VERSION := 3
const STARTING_COINS := 60
## Booster inventory a fresh save starts with (matches the reference screenshot).
const BOOSTER_DEFAULTS := {"barcode_scanner": 3, "broom": 1, "freeze": 1, "turtle": 1}

var current_level: int = 1
var unlocked_level: int = 1
var stars: Dictionary = {}        # "level" -> 0..3
var best_scores: Dictionary = {}  # "level" -> int
var coins: int = STARTING_COINS
var boosters: Dictionary = BOOSTER_DEFAULTS.duplicate()
var sfx_on: bool = true
var music_on: bool = true
var haptics_on: bool = true
var music_volume: float = 0.8   ## 0..1, Music bus
var sfx_volume: float = 1.0     ## 0..1, SFX bus
var lives: int = MAX_LIVES      ## spent when the clock runs out
var life_timer_start: int = 0   ## Unix time the next life started regenerating (0 = full)
var shift_minutes: int = 0      ## progress toward the next 8-hour shift reward
var seen_rare_egg: bool = false ## the one-time rare item intro popups were shown
var seen_rare_bag: bool = false
var seen_paint_intro: bool = false  ## one-time mechanic intros (Paint Cheat, Tube Flip)
var seen_tube_intro: bool = false
var seen_bag_paint_intro: bool = false  ## Sneaky Trick intros: red paint / orange juice on a plain bag
var seen_bag_juice_intro: bool = false
## Readable aliases matching the settings.cfg keys; the two never affect each other.
var sound_enabled: bool:
	get:
		return sfx_on
	set(v):
		set_setting("sfx", v)
var haptics_enabled: bool:
	get:
		return haptics_on
	set(v):
		set_setting("haptics", v)
var vibrate_count: int = 0          ## vibrations sent (tests check Haptics on its own)

signal shift_changed(minutes: int)

signal boosters_changed


func _ready() -> void:
	load_game()
	load_settings()
	regen_lives()
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(regen_lives)
	add_child(t)
	if OS.is_debug_build():
		var errors := LevelData.validate_all_levels(false)
		if errors.is_empty():
			print("[levels] all %d levels valid" % LevelData.count())
		else:
			for e in errors:
				push_error("[levels] " + e)


# ---------------------------------------------------------------- progress

func get_stars(level: int) -> int:
	return int(stars.get(str(level), 0))


func is_unlocked(level: int) -> bool:
	return level <= unlocked_level


## Records a win. Returns coins earned.
func complete_level(level: int, earned_stars: int, score: int) -> int:
	var key := str(level)
	var first_time := get_stars(level) == 0
	stars[key] = maxi(get_stars(level), earned_stars)
	best_scores[key] = maxi(int(best_scores.get(key, 0)), score)
	unlocked_level = maxi(unlocked_level, mini(level + 1, LevelData.count()))
	var earned := earned_stars * 10 + (20 if first_time else 0)
	add_coins(earned)
	save_game()
	progress_changed.emit()
	return earned


func add_coins(amount: int) -> void:
	coins = maxi(0, coins + amount)
	coins_changed.emit(coins)
	save_game()


func spend_coins(amount: int) -> bool:
	if coins < amount:
		return false
	add_coins(-amount)
	return true


# ---------------------------------------------------------------- boosters

func booster_count(key: String) -> int:
	return int(boosters.get(key, 0))


func add_booster(key: String, amount: int = 1) -> void:
	boosters[key] = maxi(0, booster_count(key) + amount)
	save_game()
	boosters_changed.emit()


## Spends one charge. Returns false when there are none.
func use_booster(key: String) -> bool:
	if booster_count(key) <= 0:
		return false
	add_booster(key, -1)
	return true


# ---------------------------------------------------------------- 8-hour shift

## Adds shift minutes (1 second left on a win = 1 minute). Returns the minutes added.
func add_shift_minutes(minutes: int) -> int:
	var add := clampi(minutes, 0, SHIFT_MAX_STORED - shift_minutes)
	if add <= 0:
		return 0
	shift_minutes += add
	save_game()
	shift_changed.emit(shift_minutes)
	return add


func shift_ratio() -> float:
	return clampf(float(shift_minutes) / float(SHIFT_MINUTES), 0.0, 1.0)


func shift_ready() -> bool:
	return shift_minutes >= SHIFT_MINUTES


## "2h 30m"
static func format_minutes(m: int) -> String:
	return "%dh %02dm" % [m / 60, m % 60]


## Claims a full shift: a random reward of 100-250 coins OR 1-2 of a random booster.
## Leftover minutes carry over to the next shift. Returns the reward:
## {"type": "coins", "amount": n} or {"type": "booster", "key": k, "amount": n}; {} if not ready.
func claim_shift_reward() -> Dictionary:
	if not shift_ready():
		return {}
	shift_minutes -= SHIFT_MINUTES
	var reward := {}
	if randf() < 0.5:
		var amount := randi_range(10, 25) * 10
		reward = {"type": "coins", "amount": amount}
		coins += amount
		coins_changed.emit(coins)
	else:
		var key: String = SHIFT_BOOSTERS[randi() % SHIFT_BOOSTERS.size()]
		var n := randi_range(1, 2)
		reward = {"type": "booster", "key": key, "amount": n}
		boosters[key] = booster_count(key) + n
		boosters_changed.emit()
	save_game()
	shift_changed.emit(shift_minutes)
	return reward


# ---------------------------------------------------------------- rare item intros

func has_seen_rare(id: String) -> bool:
	return seen_rare_egg if id == "rare_egg" else seen_rare_bag


## One-time intro popups: "rare_egg", "limited_orange_bag", "paint", "tube",
## "bag_paint" or "bag_juice".
func has_seen_intro(key: String) -> bool:
	match key:
		"paint":
			return seen_paint_intro
		"tube":
			return seen_tube_intro
		"bag_paint":
			return seen_bag_paint_intro
		"bag_juice":
			return seen_bag_juice_intro
	return has_seen_rare(key)


func mark_intro_seen(key: String) -> void:
	match key:
		"paint":
			seen_paint_intro = true
			save_game()
		"tube":
			seen_tube_intro = true
			save_game()
		"bag_paint":
			seen_bag_paint_intro = true
			save_game()
		"bag_juice":
			seen_bag_juice_intro = true
			save_game()
		_:
			mark_rare_seen(key)


func mark_rare_seen(id: String) -> void:
	if id == "rare_egg":
		seen_rare_egg = true
	else:
		seen_rare_bag = true
	save_game()


# ---------------------------------------------------------------- lives

static func now() -> int:
	return int(Time.get_unix_time_from_system())


## Adds the lives earned since life_timer_start (+1 per LIFE_REGEN_SECONDS, up to 5).
func regen_lives() -> void:
	if lives >= MAX_LIVES:
		if life_timer_start != 0:
			life_timer_start = 0
			save_game()
		return
	var t := now()
	if life_timer_start <= 0 or life_timer_start > t:
		life_timer_start = t
		save_game()
		return
	var gained := (t - life_timer_start) / LIFE_REGEN_SECONDS
	if gained <= 0:
		return
	lives = mini(MAX_LIVES, lives + gained)
	life_timer_start = 0 if lives >= MAX_LIVES else life_timer_start + gained * LIFE_REGEN_SECONDS
	save_game()
	lives_changed.emit(lives)


## Seconds until the next life (0 when full).
func next_life_in() -> int:
	if lives >= MAX_LIVES or life_timer_start <= 0:
		return 0
	return maxi(0, LIFE_REGEN_SECONDS - (now() - life_timer_start))


## "12:05"
static func format_mmss(secs: int) -> String:
	return "%d:%02d" % [secs / 60, secs % 60]


func lose_life() -> void:
	if lives <= 0:
		return
	if lives >= MAX_LIVES:
		life_timer_start = now()
	lives -= 1
	save_game()
	lives_changed.emit(lives)


## Gives back a life (the paid Continue keeps the player's life).
func refund_life() -> void:
	lives = mini(MAX_LIVES, lives + 1)
	if lives >= MAX_LIVES:
		life_timer_start = 0
	save_game()
	lives_changed.emit(lives)


## Caught by the boss: the 8-hour Shift starts over. Returns the minutes lost.
func reset_shift() -> int:
	var lost := shift_minutes
	shift_minutes = 0
	save_game()
	shift_changed.emit(shift_minutes)
	return lost


func restore_shift(minutes: int) -> void:
	shift_minutes = clampi(minutes, 0, SHIFT_MAX_STORED)
	save_game()
	shift_changed.emit(shift_minutes)


# ---------------------------------------------------------------- settings

func set_setting(key: String, value: bool) -> void:
	match key:
		"sfx":
			sfx_on = value
		"music":
			music_on = value
			AudioManager.apply_music()
		"haptics":
			haptics_on = value
			if value:
				vibrate(40)
	save_settings()
	AudioManager.apply_volumes()
	settings_changed.emit()


## key: "music" or "sfx"; value 0..1. 0 behaves like muted.
func set_volume(key: String, value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	if key == "music":
		music_volume = value
	elif key == "sfx":
		sfx_volume = value
	save_settings()
	AudioManager.apply_volumes()
	settings_changed.emit()


func get_volume(key: String) -> float:
	return music_volume if key == "music" else sfx_volume


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music_on", music_on)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sound_enabled", sfx_on)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("device", "haptics_enabled", haptics_on)
	cfg.save(SETTINGS_PATH)


## Reads user://settings.cfg. Without it, the values from an older save.json stay.
func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	music_on = bool(cfg.get_value("audio", "music_on", music_on))
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", music_volume)), 0.0, 1.0)
	# sound_enabled / haptics_enabled are separate keys (older files used sfx_on / haptics_on)
	sfx_on = bool(cfg.get_value("audio", "sound_enabled", cfg.get_value("audio", "sfx_on", sfx_on)))
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", sfx_volume)), 0.0, 1.0)
	haptics_on = bool(cfg.get_value("device", "haptics_enabled", cfg.get_value("device", "haptics_on", haptics_on)))


func get_setting(key: String) -> bool:
	match key:
		"sfx":
			return sfx_on
		"music":
			return music_on
		"haptics":
			return haptics_on
	return false


## Mobile vibration. On browsers / desktops without vibration support this is a no-op.
## Checks ONLY the Haptics setting: Sound (sfx_on) and Music never affect it.
func vibrate(ms: int) -> void:
	if not haptics_on:
		return
	vibrate_count += 1
	# Input.vibrate_handheld is a safe no-op where the device / browser can't vibrate
	if OS.has_feature("web") or OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", SAVE_VERSION)
	cfg.set_value("progress", "unlocked_level", unlocked_level)
	cfg.set_value("progress", "stars", stars)
	cfg.set_value("progress", "best_scores", best_scores)
	cfg.set_value("wallet", "coins", coins)
	cfg.set_value("wallet", "boosters", boosters)
	cfg.set_value("lives", "lives", lives)
	cfg.set_value("lives", "timer_start", life_timer_start)
	cfg.set_value("shift", "minutes", shift_minutes)
	cfg.set_value("intro", "seen_rare_egg", seen_rare_egg)
	cfg.set_value("intro", "seen_rare_bag", seen_rare_bag)
	cfg.set_value("intro", "seen_paint_intro", seen_paint_intro)
	cfg.set_value("intro", "seen_tube_intro", seen_tube_intro)
	cfg.set_value("intro", "seen_bag_paint_intro", seen_bag_paint_intro)
	cfg.set_value("intro", "seen_bag_juice_intro", seen_bag_juice_intro)
	cfg.save(SAVE_PATH)


func load_game() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		_apply_save({
			"unlocked_level": cfg.get_value("progress", "unlocked_level", 1),
			"stars": cfg.get_value("progress", "stars", {}),
			"best_scores": cfg.get_value("progress", "best_scores", {}),
			"coins": cfg.get_value("wallet", "coins", STARTING_COINS),
			"boosters": cfg.get_value("wallet", "boosters", {}),
			"lives": cfg.get_value("lives", "lives", MAX_LIVES),
			"life_timer_start": cfg.get_value("lives", "timer_start", 0),
			"shift_minutes": cfg.get_value("shift", "minutes", 0),
			"seen_rare_egg": cfg.get_value("intro", "seen_rare_egg", false),
			"seen_rare_bag": cfg.get_value("intro", "seen_rare_bag", false),
			"seen_paint_intro": cfg.get_value("intro", "seen_paint_intro", false),
			"seen_tube_intro": cfg.get_value("intro", "seen_tube_intro", false),
			"seen_bag_paint_intro": cfg.get_value("intro", "seen_bag_paint_intro", false),
			"seen_bag_juice_intro": cfg.get_value("intro", "seen_bag_juice_intro", false),
		})
		return
	# one-time migration from the older JSON save
	if not FileAccess.file_exists(LEGACY_SAVE_PATH):
		return
	var f := FileAccess.open(LEGACY_SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	_apply_save(d)
	# older saves kept the settings here; settings.cfg (loaded after this) wins
	var st = d.get("settings", {})
	if typeof(st) == TYPE_DICTIONARY:
		sfx_on = bool(st.get("sfx", true))
		music_on = bool(st.get("music", true))
		haptics_on = bool(st.get("haptics", true))
	save_game()


func _apply_save(d: Dictionary) -> void:
	unlocked_level = clampi(int(d.get("unlocked_level", 1)), 1, LevelData.count())
	stars = d.get("stars", {}) if typeof(d.get("stars")) == TYPE_DICTIONARY else {}
	best_scores = d.get("best_scores", {}) if typeof(d.get("best_scores")) == TYPE_DICTIONARY else {}
	coins = int(d.get("coins", STARTING_COINS))
	boosters = BOOSTER_DEFAULTS.duplicate()
	var saved_boosters = d.get("boosters", {})
	if typeof(saved_boosters) == TYPE_DICTIONARY:
		for k: String in BOOSTER_DEFAULTS.keys():
			if (saved_boosters as Dictionary).has(k):
				boosters[k] = maxi(0, int(saved_boosters[k]))
	lives = clampi(int(d.get("lives", MAX_LIVES)), 0, MAX_LIVES)
	life_timer_start = int(d.get("life_timer_start", 0))
	shift_minutes = clampi(int(d.get("shift_minutes", 0)), 0, SHIFT_MAX_STORED)
	seen_rare_egg = bool(d.get("seen_rare_egg", false))
	seen_rare_bag = bool(d.get("seen_rare_bag", false))
	seen_paint_intro = bool(d.get("seen_paint_intro", false))
	seen_tube_intro = bool(d.get("seen_tube_intro", false))
	seen_bag_paint_intro = bool(d.get("seen_bag_paint_intro", false))
	seen_bag_juice_intro = bool(d.get("seen_bag_juice_intro", false))


## Wipes stars, unlocks, coins and boosters back to a fresh save (settings are kept).
func reset_progress() -> void:
	unlocked_level = 1
	stars = {}
	best_scores = {}
	coins = STARTING_COINS
	boosters = BOOSTER_DEFAULTS.duplicate()
	lives = MAX_LIVES
	life_timer_start = 0
	shift_minutes = 0
	seen_rare_egg = false
	seen_rare_bag = false
	seen_paint_intro = false
	seen_tube_intro = false
	seen_bag_paint_intro = false
	seen_bag_juice_intro = false
	save_game()
	lives_changed.emit(lives)
	shift_changed.emit(shift_minutes)
	progress_changed.emit()
	coins_changed.emit(coins)
	boosters_changed.emit()


# ---------------------------------------------------------------- audio (forwarded)

## Kept for older call sites: every sound now lives in the AudioManager autoload.
func play(sound_name: String, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	AudioManager.play(sound_name, pitch, volume_db)


func play_match(combo: int) -> void:
	AudioManager.play_match(combo)
