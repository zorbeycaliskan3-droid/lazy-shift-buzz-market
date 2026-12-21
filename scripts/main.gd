## LAZY SHIFT at the Buzz-Market - wires everything together:
##   Main Menu -> Level Select -> Game (HUD card + gondola board + booster bar) ->
##   Win / Fail popups, plus Settings (SFX, Music, Haptics, Reset Progress) reachable
##   from the main menu and from the in-game Pause button.
##
## Every popup (Pause, Settings, Win, Fail, Turtle offer, ad stub) is built on the
## ModalLayer, a CanvasLayer (layer 10) above the whole game, so no shelf, lock
## overlay, particle or floating text can ever render over them.
##
## Boosters (inventory saved in user://save.cfg via GameManager):
##   barcode_scanner  red laser on 3 matching items until one of them is touched
##   broom            tap an item: it drops to the floor and gets swept away
##   freeze           countdown paused for FREEZE_SECONDS
##   turtle           countdown runs at TURTLE_SPEED for the rest of the level;
##                    with 0 charges it opens the IAP / rewarded-ads offer (stubbed)
extends Control

enum State { MENU, PLAYING, PAUSED, WON, LOST }

const HINT_IDLE_SECONDS := 6.0
const FREEZE_SECONDS := 15.0
const TURTLE_SPEED := 0.5
const BOOSTER_COST := 30
const RESCUE_CLEAR_COST := 40
const AD_SECONDS := 3.0          ## length of the simulated rewarded ad
## Out of Boosters popup: +1 of the tapped booster for 1,000 gold, or free after one ad.
const BOOSTER_BUY_COST := 1000
## Levels 1-5 have few goods: only Freeze and Turtle work there.
const BOOSTER_UNLOCK_LEVEL := 6
const EARLY_LOCKED_BOOSTERS := ["barcode_scanner", "broom"]
const BOOSTER_BLURBS := {
	"barcode_scanner": "Highlights 3 items that belong together.",
	"broom": "Sweeps one item off the shelves.",
	"freeze": "Stops the clock for 15 seconds.",
	"turtle": "Runs the clock at half speed for the rest of this shift.",
}
const LIMITED_BONUS_SCORE := 1000
const LIMITED_BONUS_COINS := ItemCatalog.RARE_BONUS_COINS
## Fail modal: +30 s for 900 gold (keeps the life and the Shift bar).
const CONTINUE_COST := 900
const CONTINUE_SECONDS := 30.0
const BOOSTERS := [
	["barcode_scanner", Color("#ffa000")],
	["broom", Color("#26a69a")],
	["freeze", Color("#29b6f6")],
	["turtle", Color("#66bb6a")],
]
const DIFF_COLORS := {
	"Easy": Color("#43a047"), "Normal": Color("#1e88e5"),
	"Hard": Color("#e53935"), "Super Hard": Color("#8e24aa"),
}
const INK := Color("#4a3a2a")
const ACCENT := Color("#2e7d32")
const STORE_NAME := "Buzz-Market"
const MENU_ICONS := ["apple_red", "limited_orange_bag", "paint_jar_red", "ball_tube", "milk", "cheese", "soda_can",
	"donut", "carrot", "fish", "orange_juice", "choco", "ball_tube:1", "watch", "teapot", "rare_egg"]
const WIN_REMARKS := [
	"Shift's over. Nobody noticed a thing.",
	"Fastest restock in store history. Allegedly.",
	"The manager is impressed. Don't ask how.",
	"Work smarter, not harder.",
	"Time for a well-earned break room nap.",
]
const TIME_REMARKS := [
	"The boss is back from lunch...",
	"Clocked out before the shelves did.",
	"So close. Customers are judging you.",
]
const STUCK_REMARKS := [
	"Even cheaters run out of shelf space.",
	"Nowhere to hide the evidence!",
	"That's a lot of stuff and nowhere to put it.",
]
const COMBO_REMARKS := ["Speed-stocking!", "On a roll!", "Is this... effort?", "Unstoppable slacker!"]

@onready var background: Control = $Background
@onready var main_menu: Control = $MainMenu
@onready var level_select: Control = $LevelSelect
@onready var game_ui: Control = $GameUI
@onready var hud: PanelContainer = $GameUI/HUD
@onready var banner: Control = $GameUI/Banner
var _store_banner: StoreBanner = null
@onready var board: BoardController = $GameUI/Board
@onready var booster_bar: HBoxContainer = $GameUI/BoosterBar
@onready var tip_label: Label = $GameUI/TipLabel
@onready var modal_layer: CanvasLayer = $ModalLayer

var state: State = State.MENU
var level_num: int = 1
var level_def: Dictionary = {}
var time_limit: float = 90.0
var time_left: float = 90.0
## The countdown waits at full time until the player's first tap on the board.
var timer_running: bool = false
## What a time-up took away, so a paid Continue can give it back.
var _fail_penalty: Dictionary = {}
var freeze_left: float = 0.0
var hud_ice: HudIceOverlay = null
var turtle_active: bool = false
var score: int = 0
var idle_time: float = 0.0
var offer_key: String = ""      ## booster shown on the Out of Boosters popup
var _offer_hint: Label = null
var _last_tick_second: int = -1
var _remark_i: int = 0
var _tutorial_kind: String = ""

# widgets built in code
var lbl_level: Label
var lbl_diff: Label
var lbl_score: Label
var lbl_coins: Label
var timer_bar: TimerBar
var lbl_combo: Label
var booster_buttons: Dictionary = {}
var menu: MenuScreen
var _menu_coins: Label


func _ready() -> void:
	_build_hud()
	_build_boosters()
	_build_main_menu()
	board.match_cleared.connect(_on_match_cleared)
	board.rare_cleared.connect(_on_rare_cleared)
	board.trick_cleared.connect(_on_trick_cleared)
	board.first_touch.connect(func() -> void: timer_running = true)
	board.board_cleared.connect(_on_board_cleared)
	board.board_stuck.connect(_on_board_stuck)
	board.move_made.connect(_on_move_made)
	board.undo_changed.connect(func(_a: bool) -> void: _refresh_boosters())
	board.shelf_unlocked.connect(_on_shelf_unlocked)
	board.broom_mode_changed.connect(_on_broom_mode_changed)
	board.broom_swept.connect(_on_broom_swept)
	board.scan_changed.connect(func(_a: bool) -> void: _refresh_boosters())
	board.sfx.connect(func(n: String) -> void: AudioManager.play(n))
	board.haptic.connect(func(ms: int) -> void: GameManager.vibrate(ms))
	board.cheat_text.connect(_float_text)
	GameManager.coins_changed.connect(func(_c: int) -> void: _refresh_coins())
	GameManager.boosters_changed.connect(_refresh_boosters)
	resized.connect(_layout)
	_layout()
	show_main_menu()


func _layout() -> void:
	var w := size.x
	var h := size.y
	var pad := 14.0
	var hud_h := 196.0
	var banner_h := 70.0
	var bar_h := 150.0
	var content_w := minf(w - pad * 2.0, 760.0)
	var left := (w - content_w) / 2.0
	hud.position = Vector2(left, 12.0)
	hud.size = Vector2(content_w, hud_h)
	if hud_ice:
		hud_ice.position = hud.position - Vector2(6, 6)
		hud_ice.size = hud.size + Vector2(12, 26)   # a little extra below for the icicles
	banner.position = Vector2(0, 12.0 + hud_h + 4.0)
	banner.size = Vector2(w, banner_h)
	booster_bar.position = Vector2(left, h - bar_h - pad)
	booster_bar.size = Vector2(content_w, bar_h)
	var board_top := banner.position.y + banner_h + 2.0
	board.position = Vector2(left, board_top)
	board.size = Vector2(content_w, booster_bar.position.y - board_top - 10.0)
	# tips appear in place of the store sign, so they never cover shelves or boosters
	tip_label.position = Vector2(left + 10.0, banner.position.y + 2.0)
	tip_label.size = Vector2(content_w - 20.0, banner_h - 4.0)
	# the store picture has the "Buzz-Market" sign baked in: line it up with the banner
	var backdrop := get_node_or_null("Background")
	if backdrop and backdrop.has_method("has_picture"):
		backdrop.set("sign_y", banner.position.y + banner_h / 2.0)


## bg_store has the "Buzz-Market" sign painted in, so nothing is drawn over it. The zone
## pictures (v15) only have the stripe band: a sign plate with the name goes on top.
## With no picture at all, the full banner (stripes + name) is drawn.
func _sync_store_banner() -> void:
	if _store_banner == null:
		return
	var bd := get_node_or_null("Background")
	var has_pic: bool = bd != null and bd.has_method("has_picture") and bd.call("has_picture")
	var baked: bool = has_pic and bd.has_method("picture_has_sign") and bd.call("picture_has_sign")
	_store_banner.visible = not baked
	_store_banner.plate_only = has_pic and not baked
	_store_banner.queue_redraw()


# =================================================================== UI helpers

static func sb(color: Color, radius: int = 16, border: Color = Color.TRANSPARENT, border_w: int = 0, shadow: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	if border_w > 0:
		s.border_color = border
		s.set_border_width_all(border_w)
	if shadow > 0:
		s.shadow_color = Color(0.2, 0.15, 0.1, 0.25)
		s.shadow_size = shadow
		s.shadow_offset = Vector2(0, shadow * 0.5)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func make_label(text: String, font_size: int, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Buzz-Market wall stripe colours (yellow / red / green, top to bottom) used for the
## popup buttons: [fill, border + bottom bevel, text]. Retry / Restart is always red,
## Menu is always green, the top action (Next Level / Resume) is yellow.
const STRIPE_BUTTONS := {
	"yellow": [Color("#F2B830"), Color("#C28C1A"), Color("#3A2808")],
	"red": [Color("#D9544D"), Color("#A63630"), Color.WHITE],
	"green": [Color("#4E9A51"), Color("#356E37"), Color.WHITE],
}


## Popup button in a Buzz-Market stripe colour: same rounded casual style, border
## and shadow as style_button, plus a darker bottom bevel and a hover / press bounce.
func make_stripe_button(text: String, stripe: String, cb: Callable, font_size: int = 30) -> Button:
	var pal: Array = STRIPE_BUTTONS[stripe]
	var fill: Color = pal[0]
	var edge: Color = pal[1]
	var ink: Color = pal[2]
	var b := Button.new()
	b.text = text
	b.set_meta("stripe", stripe)
	var normal := sb(fill, 18, edge, 3, 6)
	normal.border_width_bottom = 8
	var hover := sb(fill.lightened(0.08), 18, edge, 3, 6)
	hover.border_width_bottom = 8
	var pressed := sb(fill.darkened(0.08), 18, edge, 3, 2)
	pressed.border_width_bottom = 4
	pressed.content_margin_top = 4
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_size_override("font_size", font_size)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, ink)
	if stripe == "yellow":
		# dark brown text with a subtle light shadow for contrast on yellow
		b.add_theme_color_override("font_shadow_color", Color(1, 0.95, 0.75, 0.7))
		b.add_theme_constant_override("shadow_offset_x", 0)
		b.add_theme_constant_override("shadow_offset_y", 2)
	else:
		b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.18))
		b.add_theme_constant_override("shadow_offset_y", 2)
	b.custom_minimum_size = Vector2(0, 76)
	b.resized.connect(func() -> void: b.pivot_offset = b.size / 2.0)
	var bounce := func(to: float) -> void:
		var tw := b.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "scale", Vector2.ONE * to, 0.1)
	b.mouse_entered.connect(func() -> void: bounce.call(1.04))
	b.mouse_exited.connect(func() -> void: bounce.call(1.0))
	b.button_down.connect(func() -> void: bounce.call(0.95))
	b.button_up.connect(func() -> void: bounce.call(1.0))
	b.pressed.connect(func() -> void:
		AudioManager.play("pick")
		GameManager.vibrate(10)
		cb.call())
	return b


static func style_button(b: Button, color: Color, font_size: int = 30, text_color: Color = Color.WHITE) -> void:
	b.add_theme_stylebox_override("normal", sb(color, 18, color.darkened(0.3), 3, 6))
	b.add_theme_stylebox_override("hover", sb(color.lightened(0.1), 18, color.darkened(0.3), 3, 6))
	b.add_theme_stylebox_override("pressed", sb(color.darkened(0.12), 18, color.darkened(0.35), 3, 2))
	b.add_theme_stylebox_override("disabled", sb(Color("#bdb5a6"), 18, Color("#9e9585"), 3, 0))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_size_override("font_size", font_size)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, text_color)
	b.add_theme_color_override("font_disabled_color", Color("#f5f0e6"))


func make_button(text: String, color: Color, cb: Callable, font_size: int = 30) -> Button:
	var b := Button.new()
	b.text = text
	style_button(b, color, font_size)
	b.custom_minimum_size = Vector2(0, 76)
	b.pressed.connect(func() -> void:
		AudioManager.play("pick")
		GameManager.vibrate(10)
		cb.call())
	return b


# =================================================================== main menu

func _build_main_menu() -> void:
	menu = MenuScreen.new()
	menu.main = self
	menu.play_requested.connect(func(n: int) -> void: start_level(n))
	main_menu.add_child(menu)


func show_main_menu(tab: String = "home") -> void:
	_clear_modal()
	state = State.MENU
	board.input_enabled = false
	board.clear_hint()
	game_ui.visible = false
	level_select.visible = false
	main_menu.visible = true
	menu.show_tab(tab, false)
	menu.refresh()
	_refresh_coins()


# =================================================================== settings

## In-game Settings popup (from Pause). Same rows as the menu's Settings tab.
## return_to: called when it closes (e.g. re-open the Pause popup). Empty = just close.
func _show_settings(return_to: Callable) -> void:
	var panel := _open_panel("Settings")
	var v: VBoxContainer = panel.get_meta("vbox")
	MenuScreen.build_settings_rows(v)
	v.add_child(make_button("Reset Progress", Color("#e53935"), func() -> void:
		_confirm_reset(func() -> void: _show_settings(return_to)), 26))
	v.add_child(make_button("Done", Color("#8d6e63"), func() -> void:
		_clear_modal()
		if return_to.is_valid():
			return_to.call(), 30))


## Confirmation popup (on the modal CanvasLayer). back: shows whatever was open before.
func _confirm_reset(back: Callable) -> void:
	var panel := _open_panel("Reset Progress?")
	var v: VBoxContainer = panel.get_meta("vbox")
	var l := make_label("All stars, unlocked levels and coins will be wiped. Your settings stay.", 24)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	v.add_child(make_stripe_button("Yes, wipe it", "red", func() -> void:
		GameManager.reset_progress()
		if state == State.MENU:
			_clear_modal()
			menu.refresh()
			menu.toast("Progress reset. Fresh start, same attitude.")
		elif back.is_valid():
			back.call(), 28))
	v.add_child(make_stripe_button("Cancel", "green", func() -> void:
		if back.is_valid():
			back.call()
		else:
			_clear_modal(), 28))


# =================================================================== HUD

func _build_hud() -> void:
	var card := sb(Color("#fff8ea"), 28, Color("#eadcc0"), 3, 10)
	card.content_margin_left = 18
	card.content_margin_right = 18
	card.content_margin_top = 14
	card.content_margin_bottom = 16
	hud.add_theme_stylebox_override("panel", card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	hud.add_child(v)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var btn_pause := Button.new()
	btn_pause.tooltip_text = "Pause / Settings"
	style_button(btn_pause, Color("#5f86a3"), 30)
	btn_pause.custom_minimum_size = Vector2(78, 80)
	var pi := PauseIcon.new()
	pi.set_anchors_preset(Control.PRESET_FULL_RECT)
	pi.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_pause.add_child(pi)
	btn_pause.pressed.connect(pause_game)
	row.add_child(btn_pause)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 6)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(title_box)
	lbl_level = make_label("Level 1", 24)
	lbl_level.clip_text = true
	lbl_level.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_box.add_child(lbl_level)
	lbl_diff = make_label("Easy", 22, Color.WHITE)
	lbl_diff.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.25))
	lbl_diff.add_theme_constant_override("outline_size", 4)
	var diff_wrap := HBoxContainer.new()
	diff_wrap.add_child(lbl_diff)
	title_box.add_child(diff_wrap)

	var score_box := VBoxContainer.new()
	score_box.add_theme_constant_override("separation", 0)
	score_box.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(score_box)
	lbl_score = make_label("0", 40)
	lbl_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_box.add_child(lbl_score)
	var coin_row := HBoxContainer.new()
	coin_row.alignment = BoxContainer.ALIGNMENT_END
	coin_row.add_theme_constant_override("separation", 6)
	score_box.add_child(coin_row)
	var coin := CoinIcon.new()
	coin.custom_minimum_size = Vector2(24, 24)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin_row.add_child(coin)
	lbl_coins = make_label("0 coins", 22, Color("#c98a00"))
	coin_row.add_child(lbl_coins)

	var btn_restart := Button.new()
	btn_restart.text = "Restart"
	style_button(btn_restart, Color("#5f86a3"), 24)
	btn_restart.custom_minimum_size = Vector2(112, 80)
	btn_restart.pressed.connect(func() -> void:
		if state == State.PLAYING:
			AudioManager.play("pick")
			request_restart())
	row.add_child(btn_restart)

	timer_bar = TimerBar.new()
	timer_bar.custom_minimum_size = Vector2(0, 58)
	v.add_child(timer_bar)

	# Freeze booster: ice sheet over the whole HUD card (laid out in _layout)
	hud_ice = HudIceOverlay.new()
	hud_ice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_ice.z_index = 20
	game_ui.add_child(hud_ice)

	lbl_combo = make_label("", 36, Color("#e65100"))
	lbl_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_combo.add_theme_color_override("font_outline_color", Color.WHITE)
	lbl_combo.add_theme_constant_override("outline_size", 10)
	lbl_combo.z_index = 60
	game_ui.add_child(lbl_combo)

	var banner_draw := StoreBanner.new()
	banner_draw.name = "StoreBanner"
	banner_draw.title = STORE_NAME
	_store_banner = banner_draw
	_sync_store_banner()
	banner_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(banner_draw)

	tip_label.add_theme_font_size_override("font_size", 22)
	tip_label.add_theme_color_override("font_color", INK)
	tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tip_bg := sb(Color(1.0, 0.98, 0.92, 0.97), 22, Color("#e0cfa8"), 2, 6)
	tip_bg.content_margin_top = 2
	tip_bg.content_margin_bottom = 2
	tip_label.add_theme_stylebox_override("normal", tip_bg)
	tip_label.z_index = 55
	tip_label.visible = false


func _refresh_hud() -> void:
	lbl_level.text = "Level %d  ·  %s" % [level_num, String(level_def.get("name", ""))]
	var diff := String(level_def.get("difficulty", "Easy"))
	lbl_diff.text = "  %s  " % diff
	var pill := sb(DIFF_COLORS.get(diff, Color.GRAY), 14, DIFF_COLORS.get(diff, Color.GRAY).darkened(0.25), 2)
	pill.content_margin_top = 2
	pill.content_margin_bottom = 2
	pill.content_margin_left = 10
	pill.content_margin_right = 10
	lbl_diff.add_theme_stylebox_override("normal", pill)
	lbl_score.text = str(score)
	_refresh_coins()
	_update_timer_ui()


func _refresh_coins() -> void:
	if lbl_coins:
		lbl_coins.text = "%d coins" % GameManager.coins
	if _menu_coins:
		_menu_coins.text = "%d coins in your tip jar" % GameManager.coins


func _update_timer_ui() -> void:
	var t := maxf(time_left, 0.0)
	timer_bar.ratio = t / time_limit if time_limit > 0.0 else 0.0
	var secs := int(ceil(t))
	timer_bar.text = "%d:%02d" % [secs / 60, secs % 60]
	timer_bar.frozen = freeze_left > 0.0
	timer_bar.freeze_left = freeze_left
	timer_bar.turtle = turtle_active
	if hud_ice:
		hud_ice.set_frozen(freeze_left > 0.0)
	if freeze_left > 0.0:
		timer_bar.fill_color = Color("#4fc3f7")
	else:
		var pct := timer_bar.ratio
		if pct > 0.5:
			timer_bar.fill_color = Color("#5cc85a")
		elif pct > 0.25:
			timer_bar.fill_color = Color("#ffa726")
		else:
			var flash := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 90.0) if secs <= 10 else 1.0
			timer_bar.fill_color = Color("#e53935") * Color(flash, flash, flash, 1.0)
	timer_bar.queue_redraw()


# =================================================================== boosters

func _build_boosters() -> void:
	booster_bar.add_theme_constant_override("separation", 18)
	booster_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	for d: Array in BOOSTERS:
		var key: String = d[0]
		var col: Color = d[1]
		var b := Button.new()
		b.tooltip_text = key.capitalize()
		b.add_theme_stylebox_override("normal", _booster_box(col, false))
		b.add_theme_stylebox_override("hover", _booster_box(col.lightened(0.08), false))
		b.add_theme_stylebox_override("pressed", _booster_box(col.darkened(0.1), true))
		b.add_theme_stylebox_override("disabled", _booster_box(col.lerp(Color("#bdb5a6"), 0.65), false))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 150)
		var icon := BoosterIcon.new()
		icon.kind = key
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		b.add_child(icon)
		var badge := make_label("1", 26, Color.WHITE)
		badge.add_theme_stylebox_override("normal", _badge_box())
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.custom_minimum_size = Vector2(46, 46)
		badge.position = Vector2(-8, -10)
		b.add_child(badge)
		b.set_meta("badge", badge)
		b.set_meta("icon", icon)
		b.pressed.connect(_on_booster.bind(key))
		booster_bar.add_child(b)
		booster_buttons[key] = b


func _booster_box(col: Color, pressed_look: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(26)
	s.border_color = col.darkened(0.28)
	s.set_border_width_all(3)
	s.border_width_bottom = 4 if pressed_look else 9
	s.shadow_color = Color(0.2, 0.15, 0.1, 0.3)
	s.shadow_size = 3 if pressed_look else 8
	s.shadow_offset = Vector2(0, 2 if pressed_look else 5)
	return s


func _badge_box() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color("#e53935")
	s.set_corner_radius_all(23)
	s.border_color = Color.WHITE
	s.set_border_width_all(3)
	s.shadow_color = Color(0, 0, 0, 0.25)
	s.shadow_size = 3
	s.shadow_offset = Vector2(0, 2)
	return s


func _refresh_boosters() -> void:
	for key: String in booster_buttons.keys():
		var b: Button = booster_buttons[key]
		var badge: Label = b.get_meta("badge")
		var icon: BoosterIcon = b.get_meta("icon")
		var n := GameManager.booster_count(key)
		badge.text = str(n) if n > 0 else "+"
		var locked := is_booster_locked(key)
		if locked:
			badge.text = "Lv%d" % BOOSTER_UNLOCK_LEVEL
		badge.add_theme_font_size_override("font_size", 18 if locked else 26)
		b.modulate = Color(0.55, 0.55, 0.55, 0.75) if locked else Color.WHITE
		b.set_meta("locked", locked)
		var usable := state == State.PLAYING
		match key:
			"freeze":
				usable = usable and freeze_left <= 0.0
			"turtle":
				usable = usable and not turtle_active
		icon.active = (key == "broom" and board.broom_mode) or (key == "barcode_scanner" and board.has_scan()) \
			or (key == "freeze" and freeze_left > 0.0) or (key == "turtle" and turtle_active)
		icon.queue_redraw()
		b.disabled = not usable


## Spends a saved charge. Empty boosters go through the Out of Boosters popup instead.
func _consume(key: String) -> bool:
	if GameManager.use_booster(key):
		return true
	show_booster_offer(key)
	return false


var force_unlock_boosters: bool = false   ## tests only: use any booster on any level


func is_booster_locked(key: String) -> bool:
	return not force_unlock_boosters and level_num < BOOSTER_UNLOCK_LEVEL and EARLY_LOCKED_BOOSTERS.has(key)


func _on_booster(key: String) -> void:
	if state != State.PLAYING:
		return
	idle_time = 0.0
	if is_booster_locked(key):
		# no charge used, no Out of Boosters popup
		AudioManager.play("invalid")
		_flash_tip("Unlocks at Level %d" % BOOSTER_UNLOCK_LEVEL)
		return
	if key == "broom" and board.broom_mode:
		board.cancel_broom()
		_flash_tip("Broom put away.")
		return
	if board.busy:
		return
	var in_use: bool = (key == "barcode_scanner" and board.has_scan()) \
		or (key == "freeze" and freeze_left > 0.0) or (key == "turtle" and turtle_active)
	if GameManager.booster_count(key) <= 0 and not in_use:
		show_booster_offer(key)
		return
	match key:
		"barcode_scanner":
			if board.has_scan():
				_flash_tip("Touch a scanned item first.")
				return
			if board.scan_trio():
				_consume(key)
				_flash_tip("Scanned! Those 3 belong together.")
			else:
				_flash_tip("Nothing to scan right now.")
		"broom":
			if board.begin_broom():
				_flash_tip("Tap an item to sweep it away. Tap the broom again to cancel.")
		"freeze":
			if freeze_left <= 0.0 and _consume(key):
				freeze_left = FREEZE_SECONDS
				AudioManager.play_freeze()
				GameManager.vibrate(30)
				_flash_tip("Clock frozen for 15 seconds. Nobody saw that.")
		"turtle":
			if turtle_active:
				_flash_tip("The clock is already crawling.")
			else:
				activate_turtle()
	_refresh_boosters()


func activate_turtle() -> bool:
	if turtle_active or not GameManager.use_booster("turtle"):
		return false
	turtle_active = true
	AudioManager.play_turtle()
	GameManager.vibrate(30)
	_flash_tip("Slow-mo! The clock runs at half speed for the rest of this shift.")
	_refresh_boosters()
	_update_timer_ui()
	return true


func _on_broom_mode_changed(active: bool) -> void:
	_refresh_boosters()
	if not active and tip_label.text.begins_with("Tap an item to sweep"):
		_set_tip("")


## The Broom charge (or its coins) is only spent once an item is actually swept.
func _on_broom_swept(_id: String) -> void:
	_consume("broom")
	_refresh_boosters()


func _on_shelf_unlocked(lock_type: String) -> void:
	_flash_tip("The fridge is open! Frozen goods stay put." if lock_type == "fridge" else "Shutter's up! Those shelves are open.")


# ------------------------------------------------------------------ Out of Boosters popup

## Tapping a booster with 0 charges opens this popup on the ModalLayer and pauses the
## level timer. "Buy" spends 1,000 gold; "Watch Ad" runs a 3-second simulated rewarded
## ad (there is no ad SDK in the WebGL build). Either one adds +1 of that booster,
## saves to user://save.cfg right away and updates the HUD badge.
func show_booster_offer(key: String) -> void:
	if state != State.PLAYING:
		return
	offer_key = key
	state = State.PAUSED
	board.input_enabled = false
	board.cancel_broom()
	_refresh_boosters()
	var panel := _open_panel("Out of Boosters!")
	var v: VBoxContainer = panel.get_meta("vbox")
	# glossy round badge with the booster's icon
	var holder := CenterContainer.new()
	var disc := PanelContainer.new()
	var ds := sb(_booster_color(key), 80, Color("#fff3d6"), 6, 10)
	disc.add_theme_stylebox_override("panel", ds)
	disc.custom_minimum_size = Vector2(160, 160)
	var icon := BoosterIcon.new()
	icon.kind = key
	icon.big = true
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.add_child(icon)
	holder.add_child(disc)
	v.add_child(holder)
	var name_l := make_label(String(BOOSTER_NAMES.get(key, key.capitalize())), 34)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_l)
	var blurb := make_label(String(BOOSTER_BLURBS.get(key, "")), 22, Color("#6d5d50"))
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(blurb)
	var afford := GameManager.coins >= BOOSTER_BUY_COST
	var buy := make_button("Buy +1  —  1,000 Gold", Color("#f5a623"), buy_offer_booster, 28)
	buy.name = "BuyButton"
	if not afford:
		buy.modulate = Color(1, 1, 1, 0.5)   # dimmed, but still tappable to explain why
	v.add_child(buy)
	_offer_hint = make_label("You have %s gold" % _fmt_gold(GameManager.coins), 20, Color("#7a6a5e"))
	_offer_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_offer_hint)
	var ad := make_button("Watch Ad  —  +1 Free", Color("#43a047"), start_booster_ad, 28)
	ad.name = "AdButton"
	v.add_child(ad)
	v.add_child(make_button("No thanks", Color("#8d6e63"), _close_offer, 24))


func _booster_color(key: String) -> Color:
	for d: Array in BOOSTERS:
		if d[0] == key:
			return d[1]
	return Color("#8e24aa")


static func _fmt_gold(n: int) -> String:
	var t := str(n)
	var out := ""
	while t.length() > 3:
		out = "," + t.substr(t.length() - 3) + out
		t = t.substr(0, t.length() - 3)
	return t + out


## "Buy +1 — 1,000 Gold": spends the gold and grants the booster, or (not enough gold)
## shows a hint and keeps the popup open.
func buy_offer_booster() -> bool:
	if offer_key == "":
		return false
	if not GameManager.spend_coins(BOOSTER_BUY_COST):
		AudioManager.play("invalid")
		if is_instance_valid(_offer_hint):
			_offer_hint.text = "Not enough gold (%s / 1,000)" % _fmt_gold(GameManager.coins)
			_offer_hint.add_theme_color_override("font_color", Color("#d84315"))
			var tw := _offer_hint.create_tween()
			var x0 := _offer_hint.position.x
			for dx: float in [10.0, -10.0, 6.0, -6.0, 0.0]:
				tw.tween_property(_offer_hint, "position:x", x0 + dx, 0.05)
		return false
	_grant_offer_booster("Bought +1 %s for 1,000 gold." % String(BOOSTER_NAMES.get(offer_key, offer_key)))
	return true


## "Watch Ad — +1 Free": a 3-second simulated rewarded ad with a 3-2-1 countdown.
func start_booster_ad() -> void:
	if offer_key == "":
		return
	var key := offer_key
	var panel := _open_panel("Playing Ad...")
	var v: VBoxContainer = panel.get_meta("vbox")
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", sb(Color("#1f2933"), 18, Color("#37474f"), 3, 0))
	card.custom_minimum_size = Vector2(0, 230)
	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(cv)
	var al := make_label("Rewarded ad (simulated)", 24, Color("#b0bec5"))
	al.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(al)
	var count := make_label("3", 96, Color("#eceff1"))
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.name = "Countdown"
	cv.add_child(count)
	v.add_child(card)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0
	bar.custom_minimum_size = Vector2(0, 30)
	bar.add_theme_stylebox_override("background", sb(Color("#e6e0d4"), 14))
	bar.add_theme_stylebox_override("fill", sb(Color("#43a047"), 14))
	v.add_child(bar)
	var note := make_label("+1 %s when the ad ends" % String(BOOSTER_NAMES.get(key, key)), 20, Color("#7a6a5e"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)
	v.add_child(make_button("Skip (no reward)", Color("#8d6e63"), _close_offer, 24))
	bar.set_meta("ad", true)
	var tw := bar.create_tween()
	tw.tween_method(func(f: float) -> void:
		bar.value = f
		count.text = str(clampi(int(ceil(AD_SECONDS * (1.0 - f))), 1, int(AD_SECONDS))), 0.0, 1.0, AD_SECONDS)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(bar) or not bar.is_inside_tree():
			return
		count.text = "+1 Booster!"
		count.add_theme_font_size_override("font_size", 64)
		count.add_theme_color_override("font_color", Color("#7ee081"))
		al.text = "Thanks for watching!"
		GameManager.add_booster(key, 1)   # saves user://save.cfg
		AudioManager.play("unlock"))
	tw.tween_interval(0.9)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(bar) or not bar.is_inside_tree():
			return
		_close_offer()
		_bounce_badge(key)
		_flash_tip("+1 Booster! Tap the %s to use it." % String(BOOSTER_NAMES.get(key, key))))


func _grant_offer_booster(message: String) -> void:
	var key := offer_key
	GameManager.add_booster(key, 1)   # saves user://save.cfg (coins included)
	AudioManager.play("unlock")
	_close_offer()
	_bounce_badge(key)
	_flash_tip(message)


## A little pop on the HUD booster badge when it gains a charge.
func _bounce_badge(key: String) -> void:
	if not booster_buttons.has(key):
		return
	var badge: Label = booster_buttons[key].get_meta("badge")
	badge.pivot_offset = badge.size / 2.0
	var tw := badge.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(badge, "scale", Vector2.ONE * 1.5, 0.15)
	tw.tween_property(badge, "scale", Vector2.ONE, 0.25)


func _close_offer() -> void:
	_clear_modal()
	offer_key = ""
	_offer_hint = null
	if state == State.PAUSED:
		state = State.PLAYING
		board.input_enabled = true
	_refresh_boosters()


func _hint_tip(kind: String) -> void:
	match kind:
		"paint":
			_flash_tip("Drag the tool onto its target to use the cheat.")
		"flip":
			_flash_tip("Tap the glowing tube twice to flip it.")


# =================================================================== game flow


## paid = the restart already took a life, so 0 lives left still lets this try run.
func start_level(n: int, paid: bool = false) -> void:
	_clear_modal()
	GameManager.regen_lives()
	if GameManager.lives <= 0 and not paid:
		_show_out_of_lives()
		return
	level_num = clampi(n, 1, LevelData.count())
	GameManager.current_level = level_num
	level_def = LevelData.get_level(level_num)
	time_limit = float(level_def["time_limit"])
	time_left = time_limit
	timer_running = false
	_fail_penalty = {}
	freeze_left = 0.0
	turtle_active = false
	score = 0
	idle_time = 0.0
	_last_tick_second = -1
	main_menu.visible = false
	level_select.visible = false
	game_ui.visible = true
	board.load_level(level_def)
	# zone look behind the shelves (Produce & Dairy / Snacks & Drinks / Cold / VIP)
	var backdrop := get_node_or_null("Background")
	if backdrop and backdrop.has_method("set_zone"):
		backdrop.set_zone(LevelData.get_zone_for_level(level_num))
	_sync_store_banner()
	state = State.PLAYING
	_refresh_hud()
	_refresh_boosters()
	_maybe_show_rare_intro()
	_set_tip("")
	_tutorial_kind = ""
	var tut := String(level_def.get("tutorial", ""))
	if tut != "":
		_set_tip(tut)
		await get_tree().process_frame
		if state == State.PLAYING and level_num <= 3:
			_tutorial_kind = board.show_hint(0.0, true)
	elif level_num == 6:
		_flash_tip("Shutter shelf: clear matches anywhere to roll it up.")
	elif level_num == 17:
		_flash_tip("Drag red paint onto a cream bag to fake a red one. 3 fakes = +20 gold!")
	elif level_num == 18 or level_num == 19:
		_flash_tip("Drag orange juice onto a cream bag to fake an orange one. 3 fakes = +20 gold!")
	elif LevelData.limited_count(level_def) > 0:
		_flash_tip("Limited Edition bags in stock! Match all 3 for +50 gold.")
	elif ItemCatalog.RARE_LEVELS["rare_egg"].has(level_num):
		_flash_tip("A Rare Egg delivery! Match all 3 for +50 gold.")
	else:
		_flash_tip("The clock starts on your first tap.")


func _process(delta: float) -> void:
	if state != State.PLAYING:
		return
	if not timer_running:
		pass   # waiting for the first tap: the bar stays full
	elif freeze_left > 0.0:
		freeze_left -= delta
		if freeze_left <= 0.0:
			freeze_left = 0.0
			_refresh_boosters()
	else:
		time_left -= delta * (TURTLE_SPEED if turtle_active else 1.0)
		var secs := int(ceil(time_left))
		if secs <= 10 and secs != _last_tick_second and secs > 0:
			_last_tick_second = secs
			AudioManager.play("tick", 1.0, -6.0)
		if time_left <= 0.0:
			time_left = 0.0
			_update_timer_ui()
			_on_time_up()
			return
	_update_timer_ui()
	if board.can_interact() and not board.has_hint() and not board.broom_mode and not board.has_scan():
		idle_time += delta
		if idle_time >= HINT_IDLE_SECONDS:
			idle_time = 0.0
			_hint_tip(board.show_hint(3.0))
	else:
		idle_time = 0.0


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		idle_time = 0.0
	if event.is_action_pressed("ui_cancel"):
		if state == State.PLAYING:
			pause_game()
		elif state == State.PAUSED:
			resume_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == State.PLAYING:
		pause_game()


func _on_move_made() -> void:
	idle_time = 0.0
	if _tutorial_kind != "" and tip_label.text == String(level_def.get("tutorial", "")):
		match level_num:
			1:
				_set_tip("Nice. 3 identical goods on one shelf vanish.")
			2:
				_set_tip("Sneaky! Now finish the job.")
			3:
				_set_tip("Tubes only match when they all face the same way.")
	_refresh_boosters()


func _on_match_cleared(points: int, combo: int, global_pos: Vector2) -> void:
	score += points
	lbl_score.text = str(score)
	AudioManager.play_match(combo)
	_float_text("+%d" % points, global_pos, Color("#2e7d32"))
	if combo >= 2:
		var line := "Combo x%d!" % combo
		if combo >= 3:
			line += "  " + String(COMBO_REMARKS[(combo - 3) % COMBO_REMARKS.size()])
		lbl_combo.text = line
		lbl_combo.size = Vector2(board.size.x, 54)
		lbl_combo.position = Vector2(board.position.x, board.position.y - 8)
		lbl_combo.pivot_offset = lbl_combo.size / 2.0
		lbl_combo.modulate.a = 1.0
		lbl_combo.scale = Vector2.ONE * 0.5
		var tw := lbl_combo.create_tween()
		tw.tween_property(lbl_combo, "scale", Vector2.ONE * 1.15, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(lbl_combo, "scale", Vector2.ONE, 0.1)
		tw.tween_interval(0.8)
		tw.tween_property(lbl_combo, "modulate:a", 0.0, 0.3)


func _float_text(text: String, global_pos: Vector2, color: Color) -> void:
	var l := make_label(text, 38, color)
	l.add_theme_color_override("font_outline_color", Color.WHITE)
	l.add_theme_constant_override("outline_size", 10)
	l.z_index = 70
	add_child(l)
	l.size = Vector2(320, 50)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.global_position = global_pos - Vector2(160, 40)
	l.pivot_offset = l.size / 2.0
	l.scale = Vector2.ONE * 0.6
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:y", l.position.y - 90.0, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.6).set_delay(0.5)
	tw.chain().tween_callback(l.queue_free)


## All 3 copies of a rare item (rare egg / Limited bag) matched: golden pop-text,
## bonus score and +50 gold.
func _on_rare_cleared(item_id: String, global_pos: Vector2) -> void:
	AudioManager.play_limited_match()
	GameManager.vibrate(60)
	score += LIMITED_BONUS_SCORE
	lbl_score.text = str(score)
	GameManager.add_coins(LIMITED_BONUS_COINS)
	_big_pop("Limited Edition!" if item_id == ItemCatalog.LIMITED else "Rare Egg!", Color("#ffb300"), Color("#6d3d00"), global_pos)
	_float_text("+%d  ·  +%d gold" % [LIMITED_BONUS_SCORE, LIMITED_BONUS_COINS], global_pos + Vector2(0, 30), Color("#ff8f00"))


## 3 fake bags of one colour matched: "Nice Trick!" and +20 gold.
func _on_trick_cleared(_item_id: String, global_pos: Vector2) -> void:
	AudioManager.play("unlock")
	GameManager.vibrate(40)
	GameManager.add_coins(ItemCatalog.TRICK_BONUS_COINS)
	_big_pop("Nice Trick!", Color("#ffffff"), Color("#6a1b9a"), global_pos)
	_float_text("+%d gold" % ItemCatalog.TRICK_BONUS_COINS, global_pos + Vector2(0, 30), Color("#8e24aa"))


func _big_pop(text: String, col: Color, outline: Color, global_pos: Vector2) -> void:
	var l := make_label(text, 60, col)
	l.set_meta("pop_text", text)
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", 14)
	l.z_index = 80
	add_child(l)
	l.size = Vector2(size.x, 80)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.global_position = Vector2(0, clampf(global_pos.y - 120.0, 260.0, size.y - 300.0))
	l.pivot_offset = l.size / 2.0
	l.scale = Vector2.ONE * 0.3
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2.ONE * 1.15, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "scale", Vector2.ONE, 0.12)
	tw.tween_interval(1.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)


func _set_tip(text: String) -> void:
	tip_label.text = text
	tip_label.modulate.a = 1.0
	tip_label.visible = text != ""
	banner.modulate.a = 0.0 if text != "" else 1.0


func _flash_tip(text: String) -> void:
	_set_tip(text)
	var tw := tip_label.create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(tip_label, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func() -> void:
		if tip_label.text == text:
			_set_tip("")
		tip_label.modulate.a = 1.0)


func stars_for_time() -> int:
	var pct := time_left / time_limit if time_limit > 0.0 else 1.0
	if pct >= 0.5:
		return 3
	if pct >= 0.25:
		return 2
	return 1


func _pick(list: Array) -> String:
	_remark_i += 1
	return String(list[(level_num + _remark_i) % list.size()])


func _fmt_time(t: float) -> String:
	var secs := int(ceil(maxf(t, 0.0)))
	return "%d:%02d" % [secs / 60, secs % 60]


func _on_board_cleared() -> void:
	if state != State.PLAYING:
		return
	state = State.WON
	board.clear_hint()
	board.cancel_broom()
	var stars := stars_for_time()
	# 8-hour shift: every second left becomes one shift minute
	var shift_gain := GameManager.add_shift_minutes(int(time_left))
	var time_bonus := int(time_left) * 10
	score += time_bonus
	lbl_score.text = str(score)
	var coins := GameManager.complete_level(level_num, stars, score)
	AudioManager.play_win()
	GameManager.vibrate(80)
	_refresh_boosters()
	# Progress (stars, coins, Shift minutes, unlock) is already saved by complete_level()
	# and add_shift_minutes(). "Next" saves and opens the Home tab.
	var buttons: Array = []
	buttons.append(["Next", "green", go_next_level])
	buttons.append(["Retry", "red", func() -> void: start_level(level_num)])
	var title := "Shift Done!" if level_num < LevelData.count() else "You Survived Closing Time!"
	var body := "Time left: %s\nScore %d  ·  +%d coins\n\n\"%s\"" % [_fmt_time(time_left), score, coins, _pick(WIN_REMARKS)]
	var panel := _show_modal(title, body, stars, buttons)
	if shift_gain > 0:
		_add_shift_gain_badge(panel, shift_gain)


## v18: "Next" saves the win (stars, coins, Shift minutes, unlocked level) and goes to
## the Home tab, so the player sees the new Level N button, coins, Shift clock and any
## new zone background + logo. The Level button there starts the next level.
func go_next_level() -> void:
	GameManager.save_game()
	show_main_menu("home")


## "+30m Shift!" chip that pops in on the Win popup, under the stars.
func _add_shift_gain_badge(panel: PanelContainer, minutes: int) -> void:
	var v: VBoxContainer = panel.get_meta("vbox")
	var chip := make_label("+%dm Shift!%s" % [minutes, "  Reward ready!" if GameManager.shift_ready() else ""], 28, Color.WHITE)
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.add_theme_color_override("font_outline_color", Color("#3d1f6b"))
	chip.add_theme_constant_override("outline_size", 8)
	var cs := sb(Color("#7e4cc2"), 22, Color("#F2B830"), 3, 4)
	cs.content_margin_left = 18
	cs.content_margin_right = 18
	chip.add_theme_stylebox_override("normal", cs)
	var row := CenterContainer.new()
	row.add_child(chip)
	v.add_child(row)
	v.move_child(row, 2)
	chip.resized.connect(func() -> void: chip.pivot_offset = chip.size / 2.0)
	chip.scale = Vector2.ZERO
	var tw := chip.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.45)
	tw.tween_property(chip, "scale", Vector2.ONE * 1.15, 0.25)
	tw.tween_property(chip, "scale", Vector2.ONE, 0.15)


# =================================================================== 8-hour shift popup

const SHIFT_INFO := "Beat levels with time to spare! Every 1 second left adds 1 minute to your 8-hour shift. Reach 8h for a random Gold or Booster reward!"
const BOOSTER_NAMES := {"barcode_scanner": "Barcode Scanner", "broom": "Broom", "freeze": "Freeze", "turtle": "Turtle"}


## The Shift popup (on the modal CanvasLayer): progress bar 0-8h with the reward box,
## the rule, and Claim Reward! when the shift is full. reward: what was just won.
func show_shift_popup(reward: Dictionary = {}) -> void:
	var m := GameManager.shift_minutes
	var panel := _open_panel("My Shift (%d / 8h)" % (mini(m, GameManager.SHIFT_MINUTES) / 60))
	var v: VBoxContainer = panel.get_meta("vbox")
	panel.set_meta("shift_popup", true)
	var prog := make_label("%s / 8h 00m" % GameManager.format_minutes(mini(m, GameManager.SHIFT_MINUTES)), 30, Color("#3d1f6b"))
	prog.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(prog)
	var bar := ShiftBar.new()
	bar.ratio = GameManager.shift_ratio()
	bar.custom_minimum_size = Vector2(0, 150)
	v.add_child(bar)
	var info := make_label(SHIFT_INFO, 21, Color("#5b4a6e"))
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info)
	if not reward.is_empty():
		var txt := ""
		if String(reward["type"]) == "coins":
			txt = "You won +%d coins!" % int(reward["amount"])
		else:
			txt = "You won +%d %s!" % [int(reward["amount"]), BOOSTER_NAMES.get(String(reward["key"]), String(reward["key"]))]
		var won := make_label(txt, 32, Color.WHITE)
		won.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		won.add_theme_color_override("font_outline_color", Color("#1d5e14"))
		won.add_theme_constant_override("outline_size", 10)
		won.add_theme_stylebox_override("normal", sb(Color("#4E9A51"), 20, Color("#F2B830"), 4, 6))
		v.add_child(won)
		won.resized.connect(func() -> void: won.pivot_offset = won.size / 2.0)
		won.scale = Vector2(0.3, 0.3)
		var tw := won.create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(won, "scale", Vector2.ONE, 0.7)
		AudioManager.play_limited_match()
	if GameManager.shift_ready():
		var claim := make_stripe_button("Claim Reward!", "yellow", func() -> void:
			var r := GameManager.claim_shift_reward()
			GameManager.vibrate(60)
			show_shift_popup(r), 34)
		claim.custom_minimum_size = Vector2(0, 92)
		v.add_child(claim)
		var pulse := claim.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		pulse.tween_property(claim, "scale", Vector2.ONE * 1.05, 0.45)
		pulse.tween_property(claim, "scale", Vector2.ONE, 0.45)
	v.add_child(make_stripe_button("Close", "green", func() -> void:
		_clear_modal()
		if state == State.MENU:
			menu.refresh(), 28))


func _on_time_up() -> void:
	state = State.LOST
	board.input_enabled = false
	board.clear_hint()
	board.cancel_broom()
	AudioManager.play_fail()
	GameManager.vibrate(120)
	_refresh_boosters()
	# Caught by the boss: the 8-hour Shift starts over and a life is lost. A paid
	# Continue gives both back.
	_fail_penalty = {"shift": GameManager.shift_minutes, "life": GameManager.lives > 0}
	GameManager.reset_shift()
	GameManager.lose_life()
	var body := "Caught by the boss!\n-1 life  ·  Shift bar reset to 0h\n\n\"%s\"" % _pick(TIME_REMARKS)
	var panel := _show_modal("Time's Up!", body, 0, [
		["+30s Extra Time — %d Gold" % CONTINUE_COST, "yellow", _continue_level],
		["Retry", "red", func() -> void: start_level(level_num)],
		["Menu", "green", show_main_menu],
	])
	var cont := _find_button(panel, "+30s Extra Time — %d Gold" % CONTINUE_COST)
	if cont:
		cont.set_meta("continue", true)
		if GameManager.coins < CONTINUE_COST:
			cont.modulate = Color(1, 1, 1, 0.55)
			cont.tooltip_text = "Needs %d gold (you have %d)" % [CONTINUE_COST, GameManager.coins]


## Fail modal's paid Continue: 900 gold -> +30 s, the life and the Shift bar come back.
func _continue_level() -> bool:
	if state != State.LOST or _fail_penalty.is_empty():
		return false
	if not GameManager.spend_coins(CONTINUE_COST):
		AudioManager.play("invalid")
		_flash_tip("Not enough gold: Extra Time costs %d." % CONTINUE_COST)
		var cont := _find_button(modal_layer, "+30s Extra Time — %d Gold" % CONTINUE_COST)
		if cont:
			cont.modulate = Color(1, 0.6, 0.6, 0.7)
			var tw := cont.create_tween()
			tw.tween_property(cont, "position:x", cont.position.x + 10.0, 0.05)
			tw.tween_property(cont, "position:x", cont.position.x - 10.0, 0.08)
			tw.tween_property(cont, "position:x", cont.position.x, 0.05)
		return false
	if bool(_fail_penalty.get("life", false)):
		GameManager.refund_life()
	GameManager.restore_shift(int(_fail_penalty.get("shift", 0)))
	_fail_penalty = {}
	_clear_modal()
	time_left = CONTINUE_SECONDS
	_last_tick_second = -1
	timer_running = true
	state = State.PLAYING
	board.input_enabled = true
	_refresh_hud()
	_refresh_boosters()
	_update_timer_ui()
	AudioManager.play("unlock")
	_float_text("+30s!", timer_bar.get_global_rect().get_center() + Vector2(0, 40), Color("#2e7d32"))
	return true


func _find_button(n: Node, text: String) -> Button:
	if n is Button and (n as Button).text == text:
		return n
	for c in n.get_children():
		var f := _find_button(c, text)
		if f:
			return f
	return null


const RARE_INTRO_TEXT := "Match the rare items, get your bonus gold! (+50 Gold)"


## The first time a rare item shows up (rare_egg on level 6, the Limited bag on 16), a
## one-time intro popup on the modal layer. The level waits (the clock only starts on
## the first tap on the board after the popup is closed). Seen flags: user://save.cfg.
## One-time intro popups for this level, in order: Paint Cheat, Tube Flip, the two
## Sneaky Tricks (paint / juice on a plain bag), then a rare item. They are queued: closing
## one opens the next, and the level stays paused until the last one is closed. Each is shown once ever (flags in save.cfg [intro], cleared by Reset Progress).
func level_intros(def: Dictionary) -> Array:
	var ids := {}
	for sh: Dictionary in def["shelves"]:
		var all: Array = (sh["front"] as Array).duplicate()
		for layer: Array in sh["queue"]:
			all.append_array(layer)
		for raw in all:
			if String(raw) != "":
				ids[ItemCatalog.base_id(String(raw))] = true
	var out: Array = []
	if ids.has(ItemCatalog.PAINT_JAR) and ids.has(ItemCatalog.GREEN_APPLE) and not GameManager.has_seen_intro("paint"):
		out.append("paint")
	if ids.has("ball_tube") and not GameManager.has_seen_intro("tube"):
		out.append("tube")
	if ids.has(ItemCatalog.PAINT_JAR) and ids.has(ItemCatalog.PLAIN_BAG) and not GameManager.has_seen_intro("bag_paint"):
		out.append("bag_paint")
	if ids.has(ItemCatalog.JUICE) and ids.has(ItemCatalog.PLAIN_BAG) and not GameManager.has_seen_intro("bag_juice"):
		out.append("bag_juice")
	for rare: String in ItemCatalog.RARE:
		if ids.has(rare) and not GameManager.has_seen_rare(rare):
			out.append(rare)
	return out


var _intro_queue: Array = []


func _maybe_show_rare_intro() -> void:
	_intro_queue = level_intros(level_def)
	_show_next_intro()


func _show_next_intro() -> void:
	if _intro_queue.is_empty():
		return
	var key: String = _intro_queue.pop_front()
	GameManager.mark_intro_seen(key)
	state = State.PAUSED
	board.input_enabled = false
	if MECHANIC_INTROS.has(key):
		_show_mechanic_intro(key)
		return
	_show_rare_intro(key)


## The "Rare Item!" card: the same layout for the Rare Egg (L6) and the Limited Edition
## Bag (L16): title, the sprite over rotating golden rays, the amber item name, the
## +50 Gold caption and the yellow Got It! button.
func _show_rare_intro(rare: String) -> void:
	var panel := _open_panel("Rare Item!")
	panel.set_meta("rare_intro", rare)
	panel.set_meta("intro_layout", "rare_card")
	var v: VBoxContainer = panel.get_meta("vbox")
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 260)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(holder)
	var glow := RareGlow.new()
	glow.name = "RareGlow"
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(glow)
	var pic := TextureRect.new()
	pic.texture = ItemCatalog.sprite_texture(rare)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pic.offset_top = 18
	pic.offset_bottom = -18
	holder.add_child(pic)
	pic.resized.connect(func() -> void: pic.pivot_offset = pic.size / 2.0)
	pic.scale = Vector2.ONE * 0.4
	var tw := pic.create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(pic, "scale", Vector2.ONE, 0.8)
	var bob := pic.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	bob.tween_property(pic, "rotation", 0.06, 0.9)
	bob.tween_property(pic, "rotation", -0.06, 0.9)
	var name_l := make_label(String(ItemCatalog.get_item(rare)["name"]), 30, Color("#b26a00"))
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_l)
	var msg := make_label(RARE_INTRO_TEXT, 26)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(msg)
	var ok := make_stripe_button("Got It!", "yellow", _close_rare_intro, 32)
	ok.custom_minimum_size = Vector2(0, 88)
	v.add_child(ok)
	AudioManager.play_limited_match()


func _close_rare_intro() -> void:
	_clear_modal()
	if not _intro_queue.is_empty():
		_show_next_intro()
		return
	if state == State.PAUSED:
		state = State.PLAYING
		board.input_enabled = true


const PAINT_INTRO_TEXT := "Hold the red paint jar over a green apple for 1.25s to paint it red!"
const TUBE_INTRO_TEXT := "Double-tap (or double-click) a ball tube to flip it upside down!"
const BAG_PAINT_INTRO_TEXT := "Hold red paint over a plain bag to make a fake red bag! Match 3 for +20 Bonus Gold."
const BAG_JUICE_INTRO_TEXT := "Hold orange juice over a plain bag to stain it yellow! Match 3 for +20 Bonus Gold."
## key: [title, caption, tool, target, result, used-up tool] (tube is drawn differently)
const MECHANIC_INTROS := {
	"paint": ["Paint Cheat!", PAINT_INTRO_TEXT, ItemCatalog.PAINT_JAR, ItemCatalog.GREEN_APPLE, ItemCatalog.RED_APPLE, ""],
	"tube": ["Tube Flip!", TUBE_INTRO_TEXT, "ball_tube", "", "", ""],
	"bag_paint": ["Sneaky Trick!", BAG_PAINT_INTRO_TEXT, ItemCatalog.PAINT_JAR, ItemCatalog.PLAIN_BAG, ItemCatalog.FAKE_RED_BAG, ItemCatalog.EMPTY_JAR],
	"bag_juice": ["Sneaky Trick!", BAG_JUICE_INTRO_TEXT, ItemCatalog.JUICE, ItemCatalog.PLAIN_BAG, ItemCatalog.FAKE_YELLOW_BAG, ItemCatalog.EMPTY_JUICE],
}


## Same white card as the rare item intro: title, a picture formula, caption, Got It!
##   paint: [red paint jar] + [green apple] = [red apple]
##   tube:  [tube] -> Double Tap / Click -> [tube turned 180 degrees]
##   bag_paint: [red paint] + [plain bag] = [fake red bag]   (small empty jar: "jar empties")
##   bag_juice: [orange juice] + [plain bag] = [fake yellow bag] (small empty bottle)
func _show_mechanic_intro(key: String) -> void:
	var spec: Array = MECHANIC_INTROS[key]
	var panel := _open_panel(String(spec[0]))
	panel.set_meta("mechanic_intro", key)
	panel.set_meta("intro_layout", "formula_card")
	var v: VBoxContainer = panel.get_meta("vbox")
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	row.custom_minimum_size = Vector2(0, 150)
	v.add_child(row)
	if key != "tube":
		row.add_child(_intro_pic(String(spec[2]), false))
		row.add_child(_intro_sign("+", 56))
		row.add_child(_intro_pic(String(spec[3]), false))
		row.add_child(_intro_sign("=", 56))
		row.add_child(_intro_pic(String(spec[4]), false))
		if String(spec[5]) != "":
			v.add_child(_used_up_note(String(spec[5]), "The %s turns empty after use." % ("jar" if key == "bag_paint" else "bottle")))
	else:
		row.add_child(_intro_pic("ball_tube", false))
		row.add_child(_intro_sign("→\nDouble Tap\n/ Click\n→", 22))
		var flipped := _intro_pic("ball_tube", true)
		row.add_child(flipped)
		flipped.resized.connect(func() -> void: flipped.pivot_offset = flipped.size / 2.0)
		var spin := flipped.create_tween().set_loops()
		spin.tween_interval(1.2)
		spin.tween_property(flipped, "rotation", TAU / 2.0, 0.35).as_relative().set_trans(Tween.TRANS_BACK)
	var msg := make_label(String(spec[1]), 26)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(msg)
	var ok := make_stripe_button("Got It!", "yellow", _close_rare_intro, 32)
	ok.custom_minimum_size = Vector2(0, 88)
	v.add_child(ok)
	AudioManager.play("unlock")


## Small "the tool is used up" note under a Sneaky Trick formula: tiny sprite + text.
func _used_up_note(id: String, text: String) -> HBoxContainer:
	var note := HBoxContainer.new()
	note.name = "UsedUpNote"
	note.alignment = BoxContainer.ALIGNMENT_CENTER
	note.add_theme_constant_override("separation", 8)
	var pic := _intro_pic(id, false)
	pic.custom_minimum_size = Vector2(44, 52)
	note.add_child(pic)
	var l := make_label(text, 20, Color("#8a7a66"))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.add_child(l)
	return note


func _intro_pic(id: String, flipped: bool) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = ItemCatalog.sprite_texture(id)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.custom_minimum_size = Vector2(118, 140)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.flip_h = flipped
	pic.flip_v = flipped   # both flips = turned 180 degrees
	pic.set_meta("flipped", flipped)
	pic.set_meta("item", id)
	return pic


func _intro_sign(text: String, font_size: int) -> Label:
	var l := make_label(text, font_size, Color("#b26a00"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(44 if font_size > 30 else 120, 0)
	return l


## Soft golden rays behind the rare item in its intro popup.
class RareGlow extends Control:
	var _t: float = 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) * 0.5
		if r < 4.0:
			return
		for k in 12:
			var a := _t * 0.4 + TAU * float(k) / 12.0
			var pts := PackedVector2Array([c, c + Vector2.from_angle(a - 0.12) * r * 1.25, c + Vector2.from_angle(a + 0.12) * r * 1.25])
			draw_colored_polygon(pts, Color(1.0, 0.82, 0.3, 0.22))
		for i in 6:
			var rr := r * (1.0 - float(i) * 0.15)
			draw_circle(c, rr * 0.8, Color(1.0, 0.9, 0.55, 0.07))


## No lives left: when the next one arrives, and back to the menu.
func _show_out_of_lives() -> void:
	board.input_enabled = false
	var wait := GameManager.next_life_in()
	_show_modal("Out of Lives", "Take a coffee break.\nNext life in %s" % GameManager.format_mmss(wait), -1, [
		["Menu", "green", show_main_menu],
	])


func _on_board_stuck() -> void:
	if state != State.PLAYING:
		return
	state = State.LOST
	board.clear_hint()
	AudioManager.play_fail()
	GameManager.vibrate(120)
	_refresh_boosters()
	# Out of Space takes no life by itself, so its Retry costs one (like Restart)
	var buttons: Array = [["Retry (-1 Life)", "red", confirm_restart]]
	buttons.append(["Shuffle (%d coins)" % BOOSTER_COST, Color("#26a69a"), _rescue_shuffle])
	buttons.append(["Clear a set (%d coins)" % RESCUE_CLEAR_COST, Color("#7e57c2"), _rescue_clear])
	buttons.append(["Menu", "green", show_main_menu])
	_show_modal("Out of Space!", "Time left: %s\n\n\"%s\"" % [_fmt_time(time_left), _pick(STUCK_REMARKS)], 0, buttons)


func _rescue_shuffle() -> void:
	if not GameManager.spend_coins(BOOSTER_COST):
		_flash_tip("Not enough coins!")
		AudioManager.play("invalid")
		return
	_clear_modal()
	state = State.PLAYING
	board.input_enabled = true
	_refresh_boosters()
	board.shuffle_items(true)


func _rescue_clear() -> void:
	if not GameManager.spend_coins(RESCUE_CLEAR_COST):
		_flash_tip("Not enough coins!")
		AudioManager.play("invalid")
		return
	_clear_modal()
	state = State.PLAYING
	board.input_enabled = true
	_refresh_boosters()
	board.clear_one_set()


func pause_game() -> void:
	if state != State.PLAYING:
		return
	state = State.PAUSED
	board.input_enabled = false
	board.cancel_broom()
	_refresh_boosters()
	_show_pause()


func _show_pause() -> void:
	_show_modal("On Break", "Level %d · %s\nTime left: %s" % [level_num, String(level_def.get("name", "")), _fmt_time(time_left)], -1, [
		["Resume", "yellow", resume_game],
		["Retry", "red", func() -> void: request_restart(true)],
		["Settings", Color("#8d6e63"), func() -> void: _show_settings(_show_pause)],
		["Menu", "green", show_main_menu],
	])


## Restart (HUD) and Retry (Pause menu) cost 1 life, after a confirmation. The Time's
## Up popup's Retry stays free: that fail already took the life.
const RESTART_LIFE_COST := 1


func request_restart(from_pause: bool = false) -> void:
	if state == State.PLAYING:
		state = State.PAUSED
		board.input_enabled = false
		board.cancel_broom()
		_refresh_boosters()
	elif state != State.PAUSED:
		return
	var panel := _show_modal("Restart Level?", "Restarting this level will cost 1 life.", -1, [
		["Restart (-1 Life)", "red", confirm_restart],
		["Cancel", "yellow", func() -> void:
			if from_pause:
				_show_pause()
			else:
				resume_game()],
	])
	panel.set_meta("restart_confirm", true)
	var hint := make_label("Lives: %d" % GameManager.lives, 22, Color("#7a6a5e"))
	hint.name = "LivesHint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	(panel.get_meta("vbox") as VBoxContainer).add_child(hint)


func confirm_restart() -> bool:
	GameManager.regen_lives()
	if GameManager.lives <= 0:
		AudioManager.play("invalid")
		var hint := modal_layer.find_child("LivesHint", true, false) as Label
		if hint:
			hint.text = "No lives left!"
			hint.add_theme_color_override("font_color", Color("#d84315"))
		_flash_tip("No lives left!")
		return false
	GameManager.lose_life()   # saves user://save.cfg
	start_level(level_num, true)
	return true


func resume_game() -> void:
	if state != State.PAUSED:
		return
	_clear_modal()
	state = State.PLAYING
	board.input_enabled = true
	_refresh_boosters()


# =================================================================== modal

func _clear_modal() -> void:
	for c in modal_layer.get_children():
		c.queue_free()
	modal_layer.visible = false


## Opens an empty popup panel; returns it (its VBoxContainer is in meta "vbox").
func _open_panel(title: String) -> PanelContainer:
	_clear_modal()
	modal_layer.visible = true
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.08, 0.05, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(center)
	var panel := PanelContainer.new()
	var ps := sb(Color("#fffdf6"), 28, Color("#78909c"), 6, 16)
	ps.content_margin_left = 36
	ps.content_margin_right = 36
	ps.content_margin_top = 30
	ps.content_margin_bottom = 30
	panel.add_theme_stylebox_override("panel", ps)
	panel.custom_minimum_size = Vector2(minf(580.0, size.x - 40.0), 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	panel.set_meta("vbox", v)
	var t := make_label(title, 50)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	_pop_in(panel)
	return panel


func _pop_in(panel: Control) -> void:
	panel.modulate.a = 0.0
	await get_tree().process_frame
	if not is_instance_valid(panel):
		return
	panel.pivot_offset = panel.size / 2.0
	panel.scale = Vector2.ONE * 0.7
	var tw := panel.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.3)
	tw.tween_property(panel, "modulate:a", 1.0, 0.2)


## stars: 1..3 shows earned stars, 0 shows three empty stars, -1 hides the row.
func _show_modal(title: String, body: String, stars: int, buttons: Array) -> PanelContainer:
	var panel := _open_panel(title)
	var v: VBoxContainer = panel.get_meta("vbox")
	if stars >= 0:
		var sr := StarRow.new()
		sr.count = stars
		sr.custom_minimum_size = Vector2(0, 96)
		v.add_child(sr)
	var b := make_label(body, 26)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(b)
	for bd: Array in buttons:
		if bd[1] is String:
			v.add_child(make_stripe_button(String(bd[0]), String(bd[1]), bd[2]))
		else:
			v.add_child(make_button(String(bd[0]), bd[1], bd[2]))
	return panel


# =================================================================== level select

## The old grid level select is replaced by the Map tab (vertical Journey map).
func show_level_select() -> void:
	show_main_menu("map")


# =================================================================== small drawn widgets

## 0-8h bar for the Shift popup: dark track, glossy green-to-yellow fill, then
## shift_bar_frame.png (frame + hour ticks) on top, 0h..8h labels underneath and
## icon_shift_reward.png sitting on the 8h end.
class ShiftBar extends Control:
	const FRAME_PATH := "res://assets/ui/shift_bar_frame.png"
	const REWARD_PATH := "res://assets/ui/icon_shift_reward.png"
	## inner (fillable) part of the frame PNG, as fractions of its size
	const INNER := Rect2(78.0 / 1616.0, 78.0 / 283.0, 1460.0 / 1616.0, 128.0 / 283.0)
	var ratio: float = 0.0
	var _shown: float = 0.0
	var _t: float = 0.0
	var _frame: Texture2D
	var _gift: Texture2D

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_frame = load(FRAME_PATH) as Texture2D if ResourceLoader.exists(FRAME_PATH) else null
		_gift = load(REWARD_PATH) as Texture2D if ResourceLoader.exists(REWARD_PATH) else null
		var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_method(func(v: float) -> void:
			_shown = v
			queue_redraw(), 0.0, ratio, 0.8)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	## Stadium-shaped polygon whose colour runs from c0 (bar start) to c1 (bar end).
	## bottom_only: the shape is the lower part of a capsule (for the shading band).
	func _capsule(r: Rect2, bar: Rect2, c0: Color, c1: Color, _unused: float, bottom_only: bool = false) -> void:
		var full_h := bar.size.y
		var rad := full_h * 0.5
		var cy := bar.position.y + rad
		var x0 := r.position.x + rad
		var x1 := maxf(r.end.x - rad, x0)
		var pts := PackedVector2Array()
		var steps := 14
		for i in steps + 1:   # right cap, top -> bottom
			var a := -PI * 0.5 + PI * float(i) / float(steps)
			pts.append(Vector2(x1 + cos(a) * rad, cy + sin(a) * rad))
		for i in steps + 1:   # left cap, bottom -> top
			var a := PI * 0.5 + PI * float(i) / float(steps)
			pts.append(Vector2(x0 + cos(a) * rad, cy + sin(a) * rad))
		if bottom_only:
			for i in pts.size():
				pts[i].y = maxf(pts[i].y, r.position.y)
		var cols := PackedColorArray()
		for p in pts:
			cols.append(c0.lerp(c1, clampf((p.x - bar.position.x) / maxf(bar.size.x, 1.0), 0.0, 1.0)))
		draw_polygon(pts, cols)

	func frame_rect() -> Rect2:
		var gift_w := size.y * 0.62
		var w := size.x - gift_w * 0.55
		var h := minf(size.y * 0.58, w * 283.0 / 1616.0)
		return Rect2(0, size.y * 0.1, w, h)

	func _draw() -> void:
		if size.x < 10.0:
			return
		var fr := frame_rect()
		var inner := Rect2(fr.position + fr.size * INNER.position, fr.size * INNER.size)
		var rad := int(inner.size.y * 0.5)
		var track := StyleBoxFlat.new()
		track.bg_color = Color("#14202c")
		track.set_corner_radius_all(rad)
		draw_style_box(track, inner)
		if _shown > 0.001:
			var fw := maxf(inner.size.x * _shown, inner.size.y)
			var fill_r := Rect2(inner.position, Vector2(fw, inner.size.y))
			# glossy capsule: green -> yellow along the bar, darker lower band
			_capsule(fill_r, inner, Color("#2EE81A"), Color("#ffe44a"), 1.0)
			_capsule(Rect2(fill_r.position + Vector2(0, fill_r.size.y * 0.55), Vector2(fw, fill_r.size.y * 0.45)).grow_individual(0, 0, 0, 0), inner, Color(0.05, 0.35, 0.05, 0.16), Color(0.6, 0.35, 0.0, 0.16), 0.0, true)
			var hi := StyleBoxFlat.new()
			hi.bg_color = Color(1, 1, 1, 0.32)
			hi.set_corner_radius_all(int(rad * 0.5))
			draw_style_box(hi, Rect2(fill_r.position + Vector2(rad * 0.5, inner.size.y * 0.12), Vector2(maxf(fw - rad, 0.0), inner.size.y * 0.24)))
			# moving shine
			var sx := inner.position.x + fmod(_t * 160.0, fw + 60.0) - 30.0
			if sx < inner.position.x + fw - 6.0:
				draw_rect(Rect2(sx, inner.position.y + 3, 10, inner.size.y - 6), Color(1, 1, 1, 0.18))
		if _frame:
			draw_texture_rect(_frame, fr, false)
		else:
			draw_rect(fr, Color("#2e7d32"), false, 4.0)
		# 0h .. 8h under the bar
		var font := ThemeDB.fallback_font
		var fs := int(clampf(size.y * 0.15, 14.0, 22.0))
		for hr in 9:
			var x := inner.position.x + inner.size.x * float(hr) / 8.0
			var txt := "%dh" % hr
			draw_string_outline(font, Vector2(x - 30, fr.end.y + fs + 4), txt, HORIZONTAL_ALIGNMENT_CENTER, 60, fs, 5, Color.WHITE)
			draw_string(font, Vector2(x - 30, fr.end.y + fs + 4), txt, HORIZONTAL_ALIGNMENT_CENTER, 60, fs, Color("#3d1f6b"))
		# reward box on the 8h end (wiggles when the shift is full)
		if _gift:
			var gs := size.y * 0.62
			var full := ratio >= 1.0
			var wob := sin(_t * 9.0) * 0.08 if full else 0.0
			var c := Vector2(fr.end.x - gs * 0.1, fr.get_center().y - gs * 0.05)
			draw_set_transform(c, wob, Vector2.ONE * (1.0 + (0.06 * sin(_t * 5.0) if full else 0.0)))
			var ts := _gift.get_size()
			var k := gs / maxf(ts.x, ts.y)
			draw_texture_rect(_gift, Rect2(-ts * k / 2.0, ts * k), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


class StarRow extends Control:
	var count: int = 0
	var total: int = 3

	func _draw() -> void:
		var h := size.y
		var r := h * 0.45
		var spacing := r * 2.3
		var start := size.x / 2.0 - spacing * float(total - 1) / 2.0
		for i in total:
			var c := Vector2(start + spacing * float(i), h / 2.0 + (0.0 if i == 1 else h * 0.06))
			var pts := PackedVector2Array()
			for k in 10:
				var a := -PI / 2.0 + TAU * float(k) / 10.0
				var rr := r if k % 2 == 0 else r * 0.45
				pts.append(c + Vector2(cos(a), sin(a)) * rr)
			var on := i < count
			draw_colored_polygon(pts, Color("#ffc107") if on else Color(0, 0, 0, 0.18))
			var closed := pts.duplicate()
			closed.append(pts[0])
			draw_polyline(closed, Color("#e65100") if on else Color(1, 1, 1, 0.35), maxf(2.0, r * 0.1), true)


## Icon-only booster art: barcode scanner, broom, snowflake, turtle.
## Booster icon: the PNG from res://assets/ui/ (icon_scanner / icon_broom /
## icon_freeze / icon_turtle), no text. Drawn in code only if the PNG is missing.
class BoosterIcon extends Control:
	const ICON_FILES := {
		"barcode_scanner": "res://assets/ui/icon_scanner.png",
		"broom": "res://assets/ui/icon_broom.png",
		"freeze": "res://assets/ui/icon_freeze.png",
		"turtle": "res://assets/ui/icon_turtle.png",
	}
	static var _cache: Dictionary = {}
	var kind: String = ""
	var active: bool = false   ## the booster is currently doing its thing
	var big: bool = false      ## used on the Out of Boosters popup
	var _t: float = 0.0

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	static func icon_texture(k: String) -> Texture2D:
		if not _cache.has(k):
			var path := String(ICON_FILES.get(k, ""))
			_cache[k] = load(path) as Texture2D if path != "" and ResourceLoader.exists(path) else null
		return _cache[k]

	func _draw_texture_icon(tex: Texture2D) -> void:
		var c := size / 2.0
		var box := minf(size.x, size.y) * (0.86 if big else 0.74)
		if active:
			var a := 0.35 + 0.25 * sin(_t * 6.0)
			draw_circle(c, box * 0.58, Color(1, 1, 1, a * 0.55))
		var ts := tex.get_size()
		var k := box / maxf(ts.x, ts.y)
		if active:
			k *= 1.0 + 0.05 * sin(_t * 5.0)
		var dsz := ts * k
		var bob := sin(_t * 4.0) * 3.0 if active else 0.0
		draw_texture_rect(tex, Rect2(c - dsz / 2.0 + Vector2(0, bob + (0.0 if big else 3.0)), dsz), false)

	func _process(delta: float) -> void:
		if active:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var tex := icon_texture(kind)
		if tex:
			_draw_texture_icon(tex)
			return
		var c := size / 2.0 + Vector2(0, 4 if not big else 0)
		var r := minf(size.x, size.y) * 0.34
		if active:
			var a := 0.35 + 0.25 * sin(_t * 6.0)
			draw_circle(c, r * 1.25, Color(1, 1, 1, a * 0.5))
		match kind:
			"barcode_scanner":
				# red beam
				var beam := PackedVector2Array([c + Vector2(-r * 0.55, -r * 0.45), c + Vector2(-r * 1.35, -r * 0.95), c + Vector2(-r * 1.35, r * 0.15)])
				draw_colored_polygon(beam, Color(1.0, 0.2, 0.1, 0.45 + (0.3 * sin(_t * 10.0) if active else 0.0)))
				draw_line(c + Vector2(-r * 1.3, -r * 0.4), c + Vector2(-r * 0.6, -r * 0.4), Color("#ff1744"), 3.0)
				# head
				var head := PackedVector2Array([c + Vector2(-r * 0.7, -r * 0.85), c + Vector2(r * 0.75, -r * 0.6), c + Vector2(r * 0.75, -r * 0.05), c + Vector2(-r * 0.7, r * 0.05)])
				draw_colored_polygon(head, Color("#37474f"))
				draw_polyline(_closed(head), Color("#1c262b"), 3.0, true)
				draw_rect(Rect2(c + Vector2(-r * 0.55, -r * 0.7), Vector2(r * 0.95, r * 0.16)), Color("#42a5f5"))
				# handle + trigger
				var handle := PackedVector2Array([c + Vector2(r * 0.05, -r * 0.1), c + Vector2(r * 0.6, -r * 0.1), c + Vector2(r * 0.85, r * 1.05), c + Vector2(r * 0.3, r * 1.1)])
				draw_colored_polygon(handle, Color("#263238"))
				draw_polyline(_closed(handle), Color("#11181b"), 3.0, true)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.05, r * 0.02), c + Vector2(r * 0.12, r * 0.02), c + Vector2(r * 0.12, r * 0.4)]), Color("#ff6f00"))
			"broom":
				draw_line(c + Vector2(r * 0.95, -r * 1.05), c + Vector2(-r * 0.05, r * 0.2), Color("#8d5a2b"), r * 0.16)
				draw_line(c + Vector2(r * 0.9, -r * 1.0), c + Vector2(-r * 0.0, r * 0.12), Color(1, 0.85, 0.6, 0.5), r * 0.05)
				draw_rect(Rect2(c + Vector2(-r * 0.25, r * 0.05), Vector2(r * 0.4, r * 0.22)), Color("#c62828"))
				var straw := PackedVector2Array([c + Vector2(-r * 0.3, r * 0.15), c + Vector2(r * 0.2, r * 0.3), c + Vector2(-r * 0.25, r * 1.15), c + Vector2(-r * 1.05, r * 0.85)])
				draw_colored_polygon(straw, Color("#f2c14e"))
				draw_polyline(_closed(straw), Color("#b8860b"), 2.5, true)
				for k in 5:
					var t := float(k + 1) / 6.0
					draw_line(c + Vector2(lerpf(-r * 0.3, r * 0.2, t), lerpf(r * 0.15, r * 0.3, t)), c + Vector2(lerpf(-r * 1.05, -r * 0.25, t), lerpf(r * 0.85, r * 1.15, t)), Color("#c7962a"), 2.0)
				for sp: Vector2 in [Vector2(-0.95, -0.55), Vector2(0.75, 0.75)]:
					_sparkle(c + sp * r, r * 0.22)
			"freeze":
				var spin := _t * 0.8 if active else 0.0
				for k in 6:
					var a := TAU * float(k) / 6.0 + spin
					var d := Vector2(cos(a), sin(a))
					var n := Vector2(-d.y, d.x)
					draw_line(c, c + d * r * 1.05, Color("#e3f2fd"), r * 0.2)
					draw_line(c, c + d * r * 1.05, Color.WHITE, r * 0.11)
					for f: float in [0.5, 0.78]:
						var m := c + d * r * f
						draw_line(m, m + (d + n) * r * 0.24, Color.WHITE, r * 0.1)
						draw_line(m, m + (d - n) * r * 0.24, Color.WHITE, r * 0.1)
				draw_circle(c, r * 0.16, Color.WHITE)
			"turtle":
				var bob := sin(_t * 4.0) * 3.0 if active else 0.0
				# legs + head + tail
				for lx: float in [-0.6, 0.45]:
					draw_circle(c + Vector2(r * lx, r * 0.5), r * 0.2, Color("#9ccc65"))
				draw_circle(c + Vector2(r * 1.05, -r * 0.05 + bob), r * 0.32, Color("#9ccc65"))
				draw_circle(c + Vector2(r * 1.13, -r * 0.12 + bob), r * 0.07, Color("#1b1b1b"))
				draw_arc(c + Vector2(r * 1.05, r * 0.02 + bob), r * 0.14, 0.3, 1.4, 8, Color("#33691e"), 2.0)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.95, r * 0.3), c + Vector2(-r * 1.25, r * 0.4), c + Vector2(-r * 0.95, r * 0.45)]), Color("#9ccc65"))
				# shell
				var shell := PackedVector2Array()
				for k in 21:
					var a2 := PI + PI * float(k) / 20.0
					shell.append(c + Vector2(cos(a2) * r * 0.98, sin(a2) * r * 0.9 + r * 0.38))
				draw_colored_polygon(shell, Color("#2e7d32"))
				draw_polyline(shell, Color("#1b5e20"), 3.0, true)
				draw_rect(Rect2(c + Vector2(-r * 1.0, r * 0.32), Vector2(r * 2.0, r * 0.14)), Color("#558b2f"))
				for hx: Array in [[-0.45, -0.05], [0.1, -0.2], [0.55, 0.0], [-0.15, -0.5]]:
					var hc := c + Vector2(float(hx[0]), float(hx[1])) * r
					var hex := PackedVector2Array()
					for k2 in 6:
						var a3 := TAU * float(k2) / 6.0
						hex.append(hc + Vector2(cos(a3), sin(a3)) * r * 0.2)
					draw_colored_polygon(hex, Color("#66bb6a"))

	func _sparkle(p: Vector2, s: float) -> void:
		var pts := PackedVector2Array()
		for i in 8:
			var a := TAU * float(i) / 8.0
			var rr := s if i % 2 == 0 else s * 0.3
			pts.append(p + Vector2(cos(a), sin(a)) * rr)
		draw_colored_polygon(pts, Color.WHITE)

	func _closed(pts: PackedVector2Array) -> PackedVector2Array:
		var out := pts.duplicate()
		out.append(pts[0])
		return out


## Rounded progress-bar countdown: green -> amber -> red, icy blue + frost while frozen,
## a little turtle while Slow-Mo is active.
class TimerBar extends Control:
	var ratio: float = 1.0
	var text: String = ""
	var fill_color: Color = Color("#5cc85a")
	var frozen: bool = false
	var freeze_left: float = 0.0
	var turtle: bool = false
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		if frozen or turtle:
			queue_redraw()

	func _draw() -> void:
		var h := size.y
		# while frozen, the right end is a separate zone for the freeze icon + "13s",
		# so neither ever overlaps the bar or the time digits
		var zone := h * 2.3 if frozen else 0.0
		var full := size
		var bs := Vector2(full.x - zone, full.y)
		var track := StyleBoxFlat.new()
		track.bg_color = Color("#ece3d2")
		track.border_color = Color("#d8cbb2")
		track.set_border_width_all(2)
		track.set_corner_radius_all(int(h * 0.5))
		draw_style_box(track, Rect2(Vector2.ZERO, bs))
		var inset := 5.0
		var fw := maxf((bs.x - inset * 2.0) * clampf(ratio, 0.0, 1.0), h - inset * 2.0)
		if ratio > 0.0:
			var fill := StyleBoxFlat.new()
			fill.bg_color = fill_color
			fill.border_color = fill_color.darkened(0.25)
			fill.set_border_width_all(2)
			fill.set_corner_radius_all(int((h - inset * 2.0) * 0.5))
			var fr := Rect2(Vector2(inset, inset), Vector2(fw, h - inset * 2.0))
			draw_style_box(fill, fr)
			# glossy highlight
			var gloss := StyleBoxFlat.new()
			gloss.bg_color = Color(1, 1, 1, 0.35)
			gloss.set_corner_radius_all(int(fr.size.y * 0.25))
			draw_style_box(gloss, Rect2(fr.position + Vector2(fr.size.y * 0.35, fr.size.y * 0.14), Vector2(maxf(fr.size.x - fr.size.y * 0.7, 0.0), fr.size.y * 0.26)))
			if frozen:
				for k in 9:
					var px := fr.position.x + fmod(float(k) * 53.0 + _t * 14.0, maxf(fr.size.x, 1.0))
					var py := fr.position.y + fr.size.y * (0.25 + 0.5 * fmod(float(k) * 0.37, 1.0)) + sin(_t * 2.0 + float(k)) * 3.0
					draw_circle(Vector2(px, py), 2.2, Color(1, 1, 1, 0.85))
		var font := ThemeDB.fallback_font
		var fs := int(h * 0.56)
		var ty := h * 0.5 + fs * 0.36
		draw_string_outline(font, Vector2(0, ty), text, HORIZONTAL_ALIGNMENT_CENTER, bs.x, fs, 8, Color(0.1, 0.3, 0.12, 0.65) if not frozen else Color(0.05, 0.25, 0.45, 0.7))
		draw_string(font, Vector2(0, ty), text, HORIZONTAL_ALIGNMENT_CENTER, bs.x, fs, Color.WHITE)
		if frozen:
			# the Freeze booster sprite (gently pulsing) and the seconds left, right of the bar
			var icon := BoosterIcon.icon_texture("freeze")
			var isz := h * (0.92 + 0.05 * sin(_t * 5.0))
			var ic := Vector2(bs.x + h * 0.08 + h * 0.5, h * 0.5)
			if icon:
				var ts := icon.get_size()
				var k := isz / maxf(ts.x, ts.y)
				draw_texture_rect(icon, Rect2(ic - ts * k / 2.0, ts * k), false)
			var cfs := int(fs * 0.78)
			var cx := bs.x + h * 1.06
			var cty := h * 0.5 + cfs * 0.36
			var ctxt := "%ds" % int(ceil(freeze_left))
			draw_string_outline(font, Vector2(cx, cty), ctxt, HORIZONTAL_ALIGNMENT_LEFT, full.x - cx, cfs, 6, Color.WHITE)
			draw_string(font, Vector2(cx, cty), ctxt, HORIZONTAL_ALIGNMENT_LEFT, full.x - cx, cfs, Color("#01579b"))
		if turtle:
			var tc := Vector2(h * 0.62, h * 0.52 + sin(_t * 3.0) * 1.5)
			draw_circle(tc, h * 0.36, Color("#2e7d32"))
			draw_circle(tc + Vector2(h * 0.34, -h * 0.04), h * 0.13, Color("#9ccc65"))
			draw_arc(tc, h * 0.24, PI, TAU, 12, Color("#a5d6a7"), 3.0)
			draw_string(font, Vector2(h * 1.05, ty - fs * 0.1), "x0.5", HORIZONTAL_ALIGNMENT_LEFT, h * 1.4, int(fs * 0.62), Color("#1b5e20"))


## Freeze booster: the whole top HUD card freezes over. Uses
## res://assets/ui/hud_ice_overlay.png when it exists (stretched over the card, a soft
## blue tint and a shimmer on top); otherwise draws frosted edges, a cool tint and
## hanging icicles in code. The centre stays mostly clear so the title, coins, score
## and timer stay readable. Fades in / out over 0.35 s.
class HudIceOverlay extends Control:
	const OVERLAY_PATH := "res://assets/ui/hud_ice_overlay.png"
	var frozen: bool = false
	var _t: float = 0.0
	var _tex: Texture2D = null
	var _tw: Tween = null

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		modulate.a = 0.0
		visible = false
		if ResourceLoader.exists(OVERLAY_PATH):
			_tex = load(OVERLAY_PATH) as Texture2D
		resized.connect(queue_redraw)

	func has_texture() -> bool:
		return _tex != null

	func set_frozen(v: bool) -> void:
		if v == frozen:
			return
		frozen = v
		if _tw:
			_tw.kill()
		visible = true
		_tw = create_tween()
		_tw.tween_property(self, "modulate:a", 1.0 if v else 0.0, 0.35)
		if not v:
			_tw.tween_callback(func() -> void: visible = false)

	func _process(delta: float) -> void:
		if visible:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var card := Rect2(Vector2(6, 6), size - Vector2(12, 26))
		var rad := 28
		# cool-blue tint over the whole card
		var tint := StyleBoxFlat.new()
		tint.bg_color = Color(0.55, 0.82, 1.0, 0.16)
		tint.set_corner_radius_all(rad)
		tint.border_color = Color(0.85, 0.95, 1.0, 0.95)
		tint.set_border_width_all(4)
		draw_style_box(tint, card)
		if _tex:
			draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)
		else:
			_draw_frost(card)
		# frost shimmer: a soft light band sliding across every few seconds
		var ph := fmod(_t * 0.45, 1.6) - 0.3
		var x := card.position.x + card.size.x * ph
		var band := PackedVector2Array([Vector2(x, card.position.y + 4), Vector2(x + 46, card.position.y + 4),
			Vector2(x + 6, card.end.y - 4), Vector2(x - 40, card.end.y - 4)])
		var clip := PackedVector2Array([card.position + Vector2(8, 4), Vector2(card.end.x - 8, card.position.y + 4), card.end - Vector2(8, 4), Vector2(card.position.x + 8, card.end.y - 4)])
		for poly: PackedVector2Array in Geometry2D.intersect_polygons(band, clip):
			draw_colored_polygon(poly, Color(1, 1, 1, 0.16))

	## Code fallback: frosted rim fading inward, frost crystals in the corners and
	## icicles hanging from the bottom edge. The middle stays clear.
	func _draw_frost(card: Rect2) -> void:
		for k in 6:
			var g := float(k) * 4.0
			var sb := StyleBoxFlat.new()
			sb.draw_center = false
			sb.border_color = Color(0.92, 0.97, 1.0, 0.22 - float(k) * 0.035)
			sb.set_border_width_all(5)
			sb.set_corner_radius_all(maxi(28 - int(g), 6))
			draw_style_box(sb, card.grow(-g))
		# frost crystals in the corners
		var corners := [card.position + Vector2(22, 20), Vector2(card.end.x - 22, card.position.y + 20),
			Vector2(card.position.x + 22, card.end.y - 20), card.end - Vector2(22, 20)]
		for c: Vector2 in corners:
			for k2 in 6:
				var a := TAU * float(k2) / 6.0 + 0.3
				var d := Vector2(cos(a), sin(a))
				draw_line(c, c + d * 15.0, Color(1, 1, 1, 0.75), 2.5)
				draw_line(c + d * 8.0, c + d * 8.0 + d.rotated(0.8) * 6.0, Color(1, 1, 1, 0.6), 2.0)
				draw_line(c + d * 8.0, c + d * 8.0 + d.rotated(-0.8) * 6.0, Color(1, 1, 1, 0.6), 2.0)
		# snowy cap along the top edge
		var top := card.position.y
		var x := card.position.x + 26.0
		var i := 0
		while x < card.end.x - 26.0:
			draw_circle(Vector2(x, top + 1.0), 7.0 + 3.0 * sin(float(i) * 1.7), Color(0.97, 0.99, 1.0, 0.9))
			x += 14.0
			i += 1
		# icicles hanging from the bottom edge
		var by := card.end.y - 2.0
		x = card.position.x + 30.0
		i = 0
		while x < card.end.x - 30.0:
			var ilen := 10.0 + 12.0 * absf(sin(float(i) * 2.3)) + (6.0 if i % 4 == 0 else 0.0)
			var wdt := 6.0 + 3.0 * absf(cos(float(i) * 1.3))
			var drip := sin(_t * 2.0 + float(i)) * 0.8
			var pts := PackedVector2Array([Vector2(x - wdt, by), Vector2(x + wdt, by), Vector2(x + 0.5, by + ilen + drip)])
			draw_colored_polygon(pts, Color(0.86, 0.95, 1.0, 0.92))
			draw_line(Vector2(x - wdt * 0.4, by + 1.0), Vector2(x, by + ilen * 0.8), Color(1, 1, 1, 0.9), 1.5)
			x += 22.0 + 6.0 * absf(sin(float(i) * 0.9))
			i += 1


## "Buzz-Market" store sign with yellow-red-green accent stripes on both sides.
class StoreBanner extends Control:
	var title: String = "Buzz-Market"
	var plate_only: bool = false   ## over a zone picture: its stripes are painted, add the name plate

	func _ready() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var fs := int(size.y * 0.78)
		var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var gap := 26.0
		var stripes := [Color("#f9c74f"), Color("#e76f51"), Color("#7fb77e")]
		var sh := size.y * 0.13
		var y0 := size.y * 0.5 - sh * 1.5
		var left_end := size.x / 2.0 - tw / 2.0 - gap
		var right_start := size.x / 2.0 + tw / 2.0 + gap
		if plate_only:
			var plate := Rect2(left_end + gap * 0.35, size.y * 0.06, right_start - left_end - gap * 0.7, size.y * 0.88)
			var ps := StyleBoxFlat.new()
			ps.bg_color = Color("#fdf3dc")
			ps.set_corner_radius_all(int(size.y * 0.22))
			ps.border_color = Color("#2f6b4f")
			ps.set_border_width_all(3)
			ps.shadow_color = Color(0.2, 0.12, 0.05, 0.28)
			ps.shadow_size = 6
			ps.shadow_offset = Vector2(0, 3)
			draw_style_box(ps, plate)
		for k in (0 if plate_only else 3):
			draw_rect(Rect2(0, y0 + sh * float(k), left_end, sh * 0.82), stripes[k])
			draw_rect(Rect2(right_start, y0 + sh * float(k), size.x - right_start, sh * 0.82), stripes[k])
		var ty := size.y * 0.5 + fs * 0.36
		var x := size.x / 2.0 - tw / 2.0
		draw_string_outline(font, Vector2(x, ty + 3), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 16, Color(0.2, 0.15, 0.1, 0.18))
		draw_string_outline(font, Vector2(x, ty), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 12, Color("#fffaf0"))
		draw_string(font, Vector2(x, ty), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#2f6b4f"))
		draw_string(font, Vector2(x + 1.5, ty), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#2f6b4f"))


class PauseIcon extends Control:
	func _draw() -> void:
		var c := size / 2.0
		var bh := size.y * 0.42
		var bw := size.x * 0.13
		for dx: float in [-1.0, 1.0]:
			var r := Rect2(c + Vector2(dx * bw * 0.95 - bw / 2.0, -bh / 2.0), Vector2(bw, bh))
			var s := StyleBoxFlat.new()
			s.bg_color = Color.WHITE
			s.set_corner_radius_all(int(bw * 0.4))
			draw_style_box(s, r)


class CoinIcon extends Control:
	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) * 0.48
		draw_circle(c, r, Color("#f9a825"))
		draw_circle(c, r * 0.78, Color("#ffd54f"))
		draw_circle(c + Vector2(-r * 0.3, -r * 0.3), r * 0.22, Color(1, 1, 1, 0.7))
		draw_arc(c, r, 0, TAU, 24, Color("#c17900"), 1.5, true)
