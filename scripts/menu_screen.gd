## The Buzz-Market main menu: one screen with three tabs (Map / Home / Settings) and a
## bottom navigation bar that stays put while the tabs change.
##
## The Home tab uses res://assets/ui/main_menu_bg.png (9:16 illustration, cover-fitted).
## The illustration already shows the purple top bar, a "Level X" button and the nav
## bar; live Godot controls are laid exactly over those spots (see the R_* rects, in
## source pixels of the PNG) so the numbers are real:
##   top bar   avatar (button), coin balance + green "+" (shop toast), lives, and the
##             8-hour Shift clock with its mini progress bar (opens the Shift popup;
##             it replaces the painted gear, Settings is the nav bar's right tab)
##   centre    glossy green "Level N" button = the player's current unlocked level
##   bottom    our own nav bar drawn over the painted one, so the active tab can lift
##
## Map and Settings are panels that slide in between the top bar and the nav bar.
## Every popup still goes to Main's ModalLayer (CanvasLayer 10), above all of this.
class_name MenuScreen
extends Control

signal play_requested(level: int)

const BG_PATH := "res://assets/ui/main_menu_bg.png"   ## fallback only
## Zone themes for the Home screen (same 1512x2688 layout, so the R_* rects hold):
## res://assets/ui/menu/<zone>.jpg, picked from the player's unlocked level.
const ZONE_BG_DIR := "res://assets/ui/menu/"
const ZONE_NOTE_PATCH := "res://assets/ui/menu/lives_note_patch_%s.png"
## The Shift clock's backing patch, 10 rows of the top bar's purple sampled per theme.
const ZONE_SHIFT_BANDS := {
	"produce_dairy": [Color8(193, 116, 254), Color8(190, 113, 255), Color8(187, 110, 254), Color8(186, 106, 251), Color8(181, 101, 249), Color8(178, 98, 245), Color8(178, 104, 245), Color8(166, 88, 241), Color8(162, 84, 237), Color8(155, 78, 234)],
	"snacks_drinks": [Color8(196, 117, 253), Color8(194, 114, 255), Color8(190, 111, 254), Color8(191, 108, 253), Color8(184, 101, 250), Color8(182, 97, 250), Color8(181, 99, 249), Color8(170, 85, 247), Color8(164, 82, 244), Color8(157, 74, 239)],
	"cold_storage": [Color8(194, 123, 255), Color8(191, 120, 253), Color8(187, 115, 252), Color8(183, 111, 249), Color8(178, 105, 248), Color8(174, 103, 243), Color8(177, 105, 244), Color8(164, 89, 245), Color8(159, 85, 238), Color8(153, 77, 236)],
	"backroom_vip": [Color8(197, 107, 254), Color8(191, 106, 254), Color8(188, 104, 252), Color8(188, 100, 251), Color8(185, 94, 250), Color8(183, 90, 250), Color8(184, 88, 250), Color8(174, 75, 251), Color8(170, 70, 253), Color8(165, 63, 254)],
}

const NAV_ICONS := {
	"map": "res://assets/ui/menu/nav_map.png",
	"home": "res://assets/ui/menu/nav_home.png",
	"settings": "res://assets/ui/menu/nav_settings.png",
}
const TAB_NAMES := {"map": "Map", "home": "Home", "settings": "Settings"}
const TABS := ["map", "home", "settings"]
const SRC := Vector2(1512, 2688)
## Spots on main_menu_bg.png (source px).
const R_AVATAR := Rect2(66, 121, 251, 249)
const R_COIN_VALUE := Rect2(492, 212, 218, 68)
const R_PLUS := Rect2(716, 190, 112, 112)
const R_HEART_VALUE := Rect2(1016, 212, 200, 68)
const R_SHIFT := Rect2(1258, 168, 170, 158)    ## covers the painted gear + red dot
const R_LEVEL_BUTTON := Rect2(396, 2004, 720, 292)
## v16: the zone title logo sits over the painted title, just above / on the top rim of
## the Level button. Centre + width per zone were found by matching each logo against
## the title painted in that zone's background, then made 6% wider so no painted edge
## peeks out (KEEP_ASPECT_CENTERED keeps the logo's own aspect).
const ZONE_LOGO_SPOT := {   ## zone: [centre x, centre y, width] in background pixels
	"produce_dairy": [758.0, 2003.5, 772.0],
	"snacks_drinks": [755.0, 1997.0, 766.0],
	"cold_storage": [758.0, 1992.5, 700.0],
	"backroom_vip": [755.0, 2000.0, 748.0],
}
const ZONE_LOGO_COVER := 1.06
const R_ZONE_LOGO := Rect2(326, 1908, 860, 180)   ## fallback spot for an unknown zone
const ZONE_LOGO := "res://assets/ui/%s_logo.png"
const R_CONTENT_TOP := 400.0     ## below the top bar
const R_NAV_TOP := 2402.0        ## where the nav bar starts

const PURPLE_TOP := Color("#8a55cc")
const PURPLE_BOTTOM := Color("#5f3399")
const PURPLE_LIGHT := Color("#b583ea")
const PURPLE_DARK := Color("#3d1f6b")
const GOLD := Color("#f5c542")
const GOLD_DARK := Color("#b9801c")
const CREAM := Color("#f7ecd8")
const INK := Color("#3b2160")

var main: Node = null            ## main.gd (for popups and level start)
var current_tab: String = "home"
var bg_tex: Texture2D = null
var current_zone: String = ""
var _atlases: Array[AtlasTexture] = []   ## crops of bg_tex, re-pointed on a theme swap

var _bg: TextureRect
var _home: Control
var _map_view: Control
var _settings_view: Control
var _map: JourneyMap
var _journey_header: JourneyHeader
var _scroll_tw: Tween
var _map_scroll: ScrollContainer
var _settings_box: VBoxContainer
var _nav: NavBar
var _level_btn: LevelButton
var _zone_logo: TextureRect   ## above the background and the Level button
var _coins_pill: ValuePill
var _lives_pill: ValuePill
var _avatar_btn: Button
var _plus_btn: Button
var _shift_btn: ShiftClockButton
var _toast: Label
var _toast_tw: Tween
var _note_patch: TextureRect
var _life_timer: Label
var _life_acc: float = 0.0

## main_menu_bg.png already carries the Buzz-Market logo and the stripes, so no logo is
## drawn on top. Its baked "Full" under the hearts is covered by lives_note_patch.png
## (bar colour, blended from the pixels beside it) so the live "+1 in mm:ss" never
## doubles up with it.
const NOTE_PATCH_PATH := "res://assets/ui/menu/lives_note_patch.png"
const R_LIVES_NOTE := Rect2(1078, 286, 82, 40)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(BG_PATH):
		bg_tex = load(BG_PATH) as Texture2D
	_bg = TextureRect.new()
	_bg.texture = bg_tex
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	# ---- Home: the big Level button
	_home = Control.new()
	_home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_home)

	_level_btn = LevelButton.new()
	_level_btn.pressed.connect(func() -> void:
		AudioManager.play("pick")
		GameManager.vibrate(15)
		play_requested.emit(current_level()))
	_home.add_child(_level_btn)
	# added after the button, so it draws on top of the button's top rim
	_zone_logo = TextureRect.new()
	_zone_logo.name = "ZoneLogo"
	_zone_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_zone_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_zone_logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_zone_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home.add_child(_zone_logo)

	# ---- Map + Settings panels
	_map_view = _make_view(JourneyMap.NAVY_TOP)
	_map_scroll = ScrollContainer.new()
	_map_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_map_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_scroll.scroll_deadzone = 10
	_map_view.add_child(_map_scroll)
	_journey_header = JourneyHeader.new()
	_map_view.add_child(_journey_header)
	_map = JourneyMap.new()
	_map.avatar_tex = _atlas(R_AVATAR)
	_map.level_pressed.connect(func(n: int) -> void:
		AudioManager.play("pick")
		GameManager.vibrate(15)
		play_requested.emit(n))
	_map_scroll.add_child(_map)

	_settings_view = _make_view()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_view.add_child(center)
	var card := PanelContainer.new()
	var cs := StyleBoxFlat.new()
	cs.bg_color = CREAM
	cs.set_corner_radius_all(34)
	cs.border_color = PURPLE_DARK
	cs.set_border_width_all(5)
	cs.border_width_bottom = 11
	cs.shadow_color = Color(0.1, 0.05, 0.2, 0.35)
	cs.shadow_size = 12
	cs.shadow_offset = Vector2(0, 6)
	cs.content_margin_left = 34
	cs.content_margin_right = 34
	cs.content_margin_top = 26
	cs.content_margin_bottom = 30
	card.add_theme_stylebox_override("panel", cs)
	center.add_child(card)
	_settings_box = VBoxContainer.new()
	_settings_box.custom_minimum_size = Vector2(560, 0)
	_settings_box.add_theme_constant_override("separation", 18)
	card.add_child(_settings_box)

	# ---- top bar live controls (over the painted bar; visible on every tab)
	_avatar_btn = _art_button(R_AVATAR, func() -> void:
		toast("Clerk of the month: %d stars and counting." % _total_stars()))
	_coins_pill = ValuePill.new()
	add_child(_coins_pill)
	_plus_btn = _art_button(R_PLUS, func() -> void:
		toast("Shop opens soon. Finish shifts to earn coins!"))
	_lives_pill = ValuePill.new()
	add_child(_lives_pill)
	if ResourceLoader.exists(NOTE_PATCH_PATH):
		_note_patch = TextureRect.new()
		_note_patch.texture = load(NOTE_PATCH_PATH) as Texture2D
		_note_patch.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_note_patch.stretch_mode = TextureRect.STRETCH_SCALE
		_note_patch.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_note_patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_note_patch)
	_life_timer = Label.new()
	_life_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_life_timer.add_theme_color_override("font_color", Color.WHITE)
	_life_timer.add_theme_color_override("font_outline_color", Color("#5b2a86"))
	_life_timer.add_theme_constant_override("outline_size", 6)
	_life_timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_life_timer)
	GameManager.lives_changed.connect(func(_n: int) -> void: refresh())
	_shift_btn = ShiftClockButton.new()
	_shift_btn.pressed.connect(func() -> void:
		AudioManager.play("pick")
		GameManager.vibrate(10)
		if main:
			main.call("show_shift_popup"))
	add_child(_shift_btn)
	GameManager.shift_changed.connect(func(_m: int) -> void: _shift_btn.queue_redraw())

	# ---- bottom navigation
	_nav = NavBar.new()
	_nav.tab_pressed.connect(func(t: String) -> void:
		AudioManager.play("pick")
		show_tab(t))
	add_child(_nav)

	_toast = Label.new()
	_toast.add_theme_font_size_override("font_size", 26)
	_toast.add_theme_color_override("font_color", Color.WHITE)
	_toast.add_theme_color_override("font_outline_color", PURPLE_DARK)
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var ts := StyleBoxFlat.new()
	ts.bg_color = Color(0.24, 0.12, 0.42, 0.92)
	ts.set_corner_radius_all(22)
	ts.border_color = GOLD
	ts.set_border_width_all(3)
	ts.content_margin_left = 18
	ts.content_margin_right = 18
	ts.content_margin_top = 10
	ts.content_margin_bottom = 10
	_toast.add_theme_stylebox_override("normal", ts)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.modulate.a = 0.0
	add_child(_toast)

	GameManager.coins_changed.connect(func(_c: int) -> void: refresh())
	GameManager.progress_changed.connect(refresh)
	GameManager.settings_changed.connect(_sync_settings)
	resized.connect(_layout)
	_build_settings()
	_layout()
	show_tab("home", false)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			apply_zone_theme())
	refresh()


# =================================================================== geometry

## Screen rect of a spot on the background picture (follows the cover fit).
func map_rect(r: Rect2) -> Rect2:
	var k := maxf(size.x / SRC.x, size.y / SRC.y)
	var off := (size - SRC * k) / 2.0
	return Rect2(off + r.position * k, r.size * k)


func map_y(y: float) -> float:
	return map_rect(Rect2(0, y, 1, 1)).position.y


func _layout() -> void:
	_bg.position = Vector2.ZERO
	_bg.size = size
	_home.position = Vector2.ZERO
	_home.size = size
	_place(_level_btn, R_LEVEL_BUTTON)
	_place(_zone_logo, zone_logo_rect(current_zone))
	_place(_avatar_btn, R_AVATAR)
	_place(_coins_pill, R_COIN_VALUE)
	_place(_plus_btn, R_PLUS)
	_place(_lives_pill, R_HEART_VALUE)
	var hv := map_rect(R_HEART_VALUE)
	_life_timer.position = Vector2(hv.position.x, hv.end.y + 2.0)
	_life_timer.size = Vector2(hv.size.x, hv.size.y * 0.7)
	_life_timer.add_theme_font_size_override("font_size", maxi(10, int(hv.size.y * 0.5)))
	if _note_patch:
		var nr := map_rect(R_LIVES_NOTE)
		_note_patch.position = nr.position
		_note_patch.size = nr.size
		var hv2 := map_rect(R_HEART_VALUE)
		_life_timer.position = Vector2(hv2.position.x, nr.position.y)
		_life_timer.size = Vector2(hv2.size.x, nr.size.y)
	_place(_shift_btn, R_SHIFT)
	var top := map_y(R_CONTENT_TOP)
	var nav_top := map_y(R_NAV_TOP)
	for v: Control in [_map_view, _settings_view]:
		v.position = Vector2(0, top)
		v.size = Vector2(size.x, nav_top - top + 30.0)   # tucks under the nav's top trim
	var hh := clampf(size.x * 0.15, 64.0, 120.0)
	_journey_header.position = Vector2.ZERO
	_journey_header.size = Vector2(size.x, hh)
	_map_scroll.offset_top = hh
	_map.custom_minimum_size = Vector2(size.x, 0)
	_map.size.x = size.x
	_nav.position = Vector2(0, nav_top)
	_nav.size = Vector2(size.x, size.y - nav_top)
	_toast.size = Vector2(size.x * 0.8, 0)
	_toast.position = Vector2(size.x * 0.1, top + 16.0)


func _place(c: Control, r: Rect2) -> void:
	var sr := map_rect(r)
	c.position = sr.position
	c.size = sr.size
	c.pivot_offset = sr.size / 2.0


func _make_view(bg_color: Color = Color("#efe2c8")) -> Control:
	var v := Control.new()
	v.clip_contents = true
	v.visible = false
	add_child(v)
	var bg := ColorRect.new()
	bg.color = bg_color
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bg)
	return v


## A piece of the background picture as a live button: identical at rest, it pops
## bigger while pressed (so the painted copy underneath is covered).
func _art_button(r: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var tr := TextureRect.new()
	tr.texture = _atlas(r)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(tr)
	b.button_down.connect(func() -> void: _bounce(b, 1.12))
	b.button_up.connect(func() -> void: _bounce(b, 1.0))
	b.pressed.connect(func() -> void:
		AudioManager.play("pick")
		GameManager.vibrate(10)
		cb.call())
	add_child(b)
	return b


func _atlas(r: Rect2) -> Texture2D:
	if bg_tex == null:
		return null
	var at := AtlasTexture.new()
	at.atlas = bg_tex
	at.region = r
	_atlases.append(at)
	return at


static func get_zone_for_level(level: int) -> String:
	return LevelData.get_zone_for_level(level)


## Where the zone logo goes on the background picture (source pixels). The rect is
## a little taller than the logo so KEEP_ASPECT_CENTERED fits it by width.
static func zone_logo_rect(zone: String) -> Rect2:
	if not ZONE_LOGO_SPOT.has(zone):
		return R_ZONE_LOGO
	var s: Array = ZONE_LOGO_SPOT[zone]
	var w: float = float(s[2]) * ZONE_LOGO_COVER
	var h := w * 0.25
	return Rect2(float(s[0]) - w / 2.0, float(s[1]) - h / 2.0, w, h)


## res://assets/ui/<zone>_logo.png, or "" if it is missing.
static func zone_logo_path(zone: String) -> String:
	var p := ZONE_LOGO % zone
	return p if ResourceLoader.exists(p) else ""


static func zone_bg_path(zone: String) -> String:
	for ext: String in [".jpg", ".png", ".jpeg"]:
		var p := ZONE_BG_DIR + zone + ext
		if ResourceLoader.exists(p):
			return p
	return BG_PATH


## Swaps the Home background (and the patches that sit on its top bar) to the zone of
## the player's current level. main_menu_bg.png is the fallback.
func apply_zone_theme() -> void:
	var zone := get_zone_for_level(current_level())
	if zone == current_zone and bg_tex != null:
		return
	var path := zone_bg_path(zone)
	if not ResourceLoader.exists(path):
		return
	current_zone = zone
	var lp := zone_logo_path(zone)
	_zone_logo.texture = load(lp) as Texture2D if lp != "" else null
	_zone_logo.visible = lp != ""
	_place(_zone_logo, zone_logo_rect(zone))
	bg_tex = load(path) as Texture2D
	_bg.texture = bg_tex
	for at in _atlases:
		at.atlas = bg_tex
	if _note_patch:
		var np := ZONE_NOTE_PATCH % zone
		_note_patch.texture = load(np if ResourceLoader.exists(np) and path != BG_PATH else NOTE_PATCH_PATH) as Texture2D
	if _shift_btn:
		_shift_btn.bands = ZONE_SHIFT_BANDS.get(zone, []) if path != BG_PATH else []
		_shift_btn.queue_redraw()


static func _bounce(c: Control, to: float) -> void:
	var tw := c.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2.ONE * to, 0.12)


# =================================================================== state

func current_level() -> int:
	return clampi(GameManager.unlocked_level, 1, LevelData.count())


func _total_stars() -> int:
	var t := 0
	for i in range(1, LevelData.count() + 1):
		t += GameManager.get_stars(i)
	return t


func _process(delta: float) -> void:
	_life_acc += delta
	if _life_acc >= 0.5:
		_life_acc = 0.0
		_update_life_timer()


## "Full" or the countdown to the next life under the hearts.
func _update_life_timer() -> void:
	if _life_timer == null:
		return
	var wait := GameManager.next_life_in()
	_life_timer.text = "Full" if GameManager.lives >= GameManager.MAX_LIVES else "+1 in " + GameManager.format_mmss(wait)


func refresh() -> void:
	if _level_btn == null:
		return
	# only while the menu is on screen: loading a 1512x2688 theme mid-level would hitch
	if is_visible_in_tree():
		apply_zone_theme()
	_level_btn.text = "Level %d" % current_level()
	_level_btn.queue_redraw()
	_coins_pill.text = str(GameManager.coins)
	_coins_pill.queue_redraw()
	_lives_pill.text = str(GameManager.lives)
	_lives_pill.queue_redraw()
	_update_life_timer()
	_map.queue_redraw()


## Switches tab with a short slide + fade. The nav bar and top bar stay put.
func show_tab(tab: String, animate: bool = true) -> void:
	if not TABS.has(tab):
		return
	var prev := current_tab
	current_tab = tab
	_nav.set_active(tab, animate)
	refresh()
	if tab == "settings":
		_sync_settings()
	var views := {"home": _home, "map": _map_view, "settings": _settings_view}
	var dir := signf(float(TABS.find(tab) - TABS.find(prev)))
	for k: String in views.keys():
		var v: Control = views[k]
		if k == tab:
			v.visible = true
			if animate and prev != tab:
				var base_x := 0.0
				v.position.x = base_x + dir * size.x * 0.18
				if v == _home:
					v.position.x = 0.0
				v.modulate.a = 0.0
				var tw := v.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				tw.tween_property(v, "position:x", base_x, 0.28)
				tw.tween_property(v, "modulate:a", 1.0, 0.22)
			else:
				v.position.x = 0.0
				v.modulate.a = 1.0
		else:
			v.visible = false
	if tab == "map":
		_scroll_map_to_current.call_deferred()


func _scroll_map_to_current() -> void:
	_map.size.x = size.x
	_map.custom_minimum_size = Vector2(size.x, _map.map_height())
	await get_tree().process_frame
	var y := _map.node_pos(current_level()).y - _map_scroll.size.y * 0.5
	var target := int(clampf(y, 0.0, maxf(0.0, _map.map_height() - _map_scroll.size.y)))
	if _scroll_tw:
		_scroll_tw.kill()
	# Start from the nearer end so the player sees the track glide to their level.
	var start := target + int(_map_scroll.size.y * 0.35)
	if _map_scroll.scroll_vertical != 0 and absi(_map_scroll.scroll_vertical - target) < int(_map_scroll.size.y):
		start = _map_scroll.scroll_vertical
	_map_scroll.scroll_vertical = start
	_scroll_tw = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_scroll_tw.tween_property(_map_scroll, "scroll_vertical", target, 0.55)


## Fixed "Journey" banner at the top of the Map tab: two-tone yellow -> orange
## lettering with a crisp dark-blue outline, on a navy ribbon. The orange lower
## half is drawn by a clipping child, which gives the gradient look.
class JourneyHeader extends Control:
	const TEXT := "Journey"
	var _lower: Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lower = Control.new()
		_lower.clip_contents = true
		_lower.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lower.draw.connect(_draw_lower)
		add_child(_lower)
		resized.connect(_layout)

	func _metrics() -> Dictionary:
		var font := ThemeDB.fallback_font
		var fs := int(size.y * 0.62)
		var tw := font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base := Vector2((size.x - tw) / 2.0, size.y * 0.5 + fs * 0.36)
		return {"font": font, "fs": fs, "base": base, "mid": base.y - fs * 0.34}

	func _layout() -> void:
		if size.y < 8.0:
			return
		var m := _metrics()
		_lower.position = Vector2(0, m.mid)
		_lower.size = Vector2(size.x, size.y - m.mid)
		_lower.queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if h < 8.0:
			return
		var top := Color("#0A1D55")
		var bot := Color("#0F286E")
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([top, top, bot, bot]))
		draw_rect(Rect2(0, h - 5.0, w, 5.0), Color(0, 0, 0, 0.30))
		draw_rect(Rect2(0, h - 7.0, w, 2.0), Color(1, 1, 1, 0.10))
		var m := _metrics()
		var fs: int = m.fs
		if fs < 6:
			return
		var font: Font = m.font
		var base: Vector2 = m.base
		var outline := maxi(4, int(fs * 0.17))
		draw_string_outline(font, base + Vector2(0, fs * 0.08), TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline + 3, Color(0, 0, 0, 0.45))
		draw_string_outline(font, base, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, Color("#0A1640"))
		draw_string(font, base, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#FFE24A"))

	func _draw_lower() -> void:
		if size.y < 8.0:
			return
		var m := _metrics()
		var fs: int = m.fs
		if fs < 6:
			return
		var off: Vector2 = m.base - _lower.position
		_lower.draw_string(m.font, off, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#FF9A1F"))


func toast(text: String) -> void:
	_toast.text = text
	_toast.size = Vector2(size.x * 0.8, 0)
	if _toast_tw:
		_toast_tw.kill()
	_toast_tw = create_tween()
	_toast_tw.tween_property(_toast, "modulate:a", 1.0, 0.15)
	_toast_tw.tween_interval(1.8)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.35)


# =================================================================== settings tab

var _setting_widgets: Dictionary = {}


func _build_settings() -> void:
	var title := Label.new()
	title.text = "Settings"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", CREAM)
	title.add_theme_color_override("font_outline_color", PURPLE_DARK)
	title.add_theme_constant_override("outline_size", 14)
	var stripes := StripeTitle.new()
	stripes.custom_minimum_size = Vector2(0, 78)
	stripes.add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_box.add_child(stripes)
	_setting_widgets = build_settings_rows(_settings_box)
	var reset := Button.new()
	reset.text = "Reset Progress"
	reset.flat = true
	reset.add_theme_font_size_override("font_size", 22)
	reset.add_theme_color_override("font_color", Color("#c0392b"))
	reset.add_theme_color_override("font_hover_color", Color("#e74c3c"))
	reset.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	reset.pressed.connect(func() -> void:
		AudioManager.play("pick")
		if main:
			main.call("_confirm_reset", func() -> void:
				main.call("_clear_modal")
				show_tab("settings", false)))
	_settings_box.add_child(reset)


func _sync_settings() -> void:
	sync_settings_rows(_setting_widgets)


## Builds the Music / Sound / Haptics rows into box (used by the Settings tab and the
## in-game Settings popup). Returns the widgets so they can be re-synced.
static func build_settings_rows(box: VBoxContainer) -> Dictionary:
	var w := {}
	for key: String in ["music", "sfx", "haptics"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		box.add_child(row)
		var icon := SettingIcon.new()
		icon.kind = key
		icon.custom_minimum_size = Vector2(58, 58)
		row.add_child(icon)
		var lbl := Label.new()
		lbl.text = {"music": "Music", "sfx": "Sound", "haptics": "Haptics"}[key]
		lbl.custom_minimum_size = Vector2(150, 0)
		lbl.add_theme_font_size_override("font_size", 32)
		lbl.add_theme_color_override("font_color", INK)
		row.add_child(lbl)
		var slider: HSlider = null
		if key != "haptics":
			slider = HSlider.new()
			slider.min_value = 0.0
			slider.max_value = 1.0
			slider.step = 0.05
			slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			slider.custom_minimum_size = Vector2(0, 44)
			_style_slider(slider)
			slider.value = GameManager.get_volume(key)
			slider.value_changed.connect(func(v: float) -> void:
				if absf(GameManager.get_volume(key) - v) > 0.001:
					GameManager.set_volume(key, v)
					if key == "sfx":
						AudioManager.play("pick"))
			row.add_child(slider)
		else:
			var note := Label.new()
			note.text = "Phones that can vibrate"
			note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			note.add_theme_font_size_override("font_size", 19)
			note.add_theme_color_override("font_color", Color("#7a6a8e"))
			row.add_child(note)
		var tog := ToggleSwitch.new()
		tog.custom_minimum_size = Vector2(104, 54)
		tog.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tog.on = GameManager.get_setting(key)
		tog.toggled_to.connect(func(v: bool) -> void:
			GameManager.set_setting(key, v)
			AudioManager.play("pick"))
		row.add_child(tog)
		w[key] = {"toggle": tog, "slider": slider}
	return w


static func sync_settings_rows(w: Dictionary) -> void:
	for key: String in w.keys():
		var tog: ToggleSwitch = w[key]["toggle"]
		if is_instance_valid(tog):
			tog.set_on(GameManager.get_setting(key), false)
		var sl = w[key]["slider"]
		if sl != null and is_instance_valid(sl):
			(sl as HSlider).set_value_no_signal(GameManager.get_volume(key))


static func _style_slider(s: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#dccbe9")
	track.set_corner_radius_all(10)
	track.border_color = PURPLE_DARK
	track.set_border_width_all(3)
	track.content_margin_top = 8
	track.content_margin_bottom = 8
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = Color("#8a55cc")
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	var img := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 40:
		for x in 40:
			var d := Vector2(x - 19.5, y - 19.5).length()
			if d < 19.5:
				img.set_pixel(x, y, PURPLE_DARK if d > 15.5 else GOLD.lerp(Color.WHITE, 0.25 if y < 14 else 0.0))
	var tex := ImageTexture.create_from_image(img)
	s.add_theme_icon_override("grabber", tex)
	s.add_theme_icon_override("grabber_highlight", tex)


# =================================================================== widgets

## Top-right of the status bar: icon_shift_clock.png plus a slim vertical bar showing
## the 8-hour shift (0-480 min). Drawn on a patch of the bar's own purple so the
## painted gear underneath is hidden. A pulsing gold sparkle badge appears when a full
## shift is ready to claim. Pops on press.
class ShiftClockButton extends Button:
	const CLOCK_PATH := "res://assets/ui/icon_shift_clock.png"
	var _clock: Texture2D
	var _t: float = 0.0
	var bands: Array = []   ## zone theme purple rows (empty = main_menu_bg.png colours)

	func _ready() -> void:
		flat = true
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		_clock = load(CLOCK_PATH) as Texture2D if ResourceLoader.exists(CLOCK_PATH) else null
		button_down.connect(func() -> void: MenuScreen._bounce(self, 1.1))
		button_up.connect(func() -> void: MenuScreen._bounce(self, 1.0))

	func _process(delta: float) -> void:
		_t += delta
		if GameManager.shift_ready():
			queue_redraw()

	func _draw() -> void:
		if size.y < 4.0:
			return
		var w := size.x
		var h := size.y
		# patch of the bar's purple (vertical gradient sampled from the art)
		var nb := 10
		for k in nb:
			var t := float(k) / float(nb - 1)
			var col: Color = bands[k] if bands.size() == nb else Color8(196, 126, 254).lerp(Color8(156, 86, 227), t)
			draw_rect(Rect2(0, h * 0.02 + (h * 0.96) * float(k) / float(nb), w * 0.985, h * 0.96 / float(nb) + 1.0), col)
		# clock
		var cs := h * 0.86
		var cc := Vector2(w * 0.38, h * 0.5)
		if _clock:
			var ts := _clock.get_size()
			var k2 := cs / maxf(ts.x, ts.y)
			draw_texture_rect(_clock, Rect2(cc - ts * k2 / 2.0, ts * k2), false)
		# mini vertical shift bar
		var bar := Rect2(w * 0.76, h * 0.14, w * 0.15, h * 0.72)
		var tr := StyleBoxFlat.new()
		tr.bg_color = Color("#2b1650")
		tr.set_corner_radius_all(int(bar.size.x * 0.5))
		tr.border_color = Color("#fff3d6")
		tr.set_border_width_all(2)
		draw_style_box(tr, bar)
		var r := GameManager.shift_ratio()
		if r > 0.0:
			var inner := bar.grow(-3.0)
			var fh := maxf(inner.size.y * r, inner.size.x)
			var fill := StyleBoxFlat.new()
			fill.bg_color = Color("#3fcf3a").lerp(Color("#f2c22e"), r)
			fill.set_corner_radius_all(int(inner.size.x * 0.5))
			draw_style_box(fill, Rect2(inner.position.x, inner.end.y - fh, inner.size.x, fh))
			draw_rect(Rect2(inner.position.x + inner.size.x * 0.2, inner.end.y - fh + 3, inner.size.x * 0.25, maxf(fh - 6, 0.0)), Color(1, 1, 1, 0.35))
		# reward-ready badge
		if GameManager.shift_ready():
			var p := Vector2(w * 0.6, h * 0.16)
			var pulse := 0.5 + 0.5 * sin(_t * 6.0)
			draw_circle(p, h * (0.13 + 0.04 * pulse), Color(1.0, 0.85, 0.2, 0.35 + 0.3 * pulse))
			draw_circle(p, h * 0.1, Color("#f5c542"))
			draw_circle(p, h * 0.1, Color("#8a5a1e"), false, 2.0)
			for i in 4:
				var a := TAU * float(i) / 4.0 + _t * 2.0
				draw_line(p + Vector2(cos(a), sin(a)) * h * 0.04, p + Vector2(cos(a), sin(a)) * h * (0.17 + 0.05 * pulse), Color(1, 1, 0.85, 0.9), 2.0)


## Cream pill with a live number, laid over the painted value field.
class ValuePill extends Control:
	var text: String = "0"

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if size.y < 4.0 or size.x < 4.0:
			return
		var r := Rect2(Vector2.ZERO, size)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#f6ead6")
		sb.set_corner_radius_all(int(size.y * 0.42))
		draw_style_box(sb, r)
		draw_rect(Rect2(size.x * 0.06, size.y * 0.08, size.x * 0.88, size.y * 0.22), Color(1, 1, 1, 0.35))
		var font := ThemeDB.fallback_font
		var fs := int(size.y * 0.78)
		var ty := size.y * 0.5 + fs * 0.36
		draw_string(font, Vector2(0, ty), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, INK)
		draw_string(font, Vector2(1.2, ty), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, INK)


## Glossy green "Level N" button with a gold bevelled frame and a punchy press.
class LevelButton extends Button:
	var _down: bool = false

	func _ready() -> void:
		flat = true
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		add_theme_color_override("font_color", Color(0, 0, 0, 0))
		add_theme_color_override("font_hover_color", Color(0, 0, 0, 0))
		add_theme_color_override("font_pressed_color", Color(0, 0, 0, 0))
		add_theme_color_override("font_focus_color", Color(0, 0, 0, 0))
		button_down.connect(func() -> void:
			_down = true
			var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(self, "scale", Vector2(0.9, 0.88), 0.07)
			queue_redraw())
		button_up.connect(func() -> void:
			_down = false
			var tw := create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(self, "scale", Vector2.ONE, 0.45)
			queue_redraw())
		mouse_entered.connect(func() -> void:
			if not _down:
				create_tween().tween_property(self, "scale", Vector2.ONE * 1.03, 0.1))
		mouse_exited.connect(func() -> void:
			if not _down:
				create_tween().tween_property(self, "scale", Vector2.ONE, 0.1))

	func _draw() -> void:
		if size.y < 4.0 or size.x < 4.0:
			return
		var h := size.y
		var outer := Rect2(Vector2.ZERO, size)
		# gold frame with a darker bottom bevel
		var gold := StyleBoxFlat.new()
		gold.bg_color = Color("#f2c44f")
		gold.set_corner_radius_all(int(h * 0.42))
		gold.border_color = Color("#8a5a1e")
		gold.set_border_width_all(int(maxf(2.0, h * 0.025)))
		gold.shadow_color = Color(0.2, 0.12, 0.02, 0.35)
		gold.shadow_size = int(h * 0.06)
		gold.shadow_offset = Vector2(0, h * 0.04)
		draw_style_box(gold, outer)
		var bevel := StyleBoxFlat.new()
		bevel.bg_color = Color("#c8862e")
		bevel.set_corner_radius_all(int(h * 0.36))
		draw_style_box(bevel, Rect2(h * 0.05, h * 0.5, size.x - h * 0.1, h * 0.44))
		draw_rect(Rect2(h * 0.25, h * 0.06, size.x - h * 0.5, h * 0.06), Color(1, 0.97, 0.75, 0.6))
		# green body
		var press := h * 0.03 if _down else 0.0
		var body := Rect2(h * 0.075, h * 0.075 + press, size.x - h * 0.15, h * 0.78)
		var dark := StyleBoxFlat.new()
		dark.bg_color = Color("#23731a")
		dark.set_corner_radius_all(int(h * 0.34))
		draw_style_box(dark, body)
		var green := StyleBoxFlat.new()
		green.bg_color = Color("#4cbf2a")
		green.set_corner_radius_all(int(h * 0.31))
		var inner := body.grow(-h * 0.035)
		draw_style_box(green, inner)
		var light := StyleBoxFlat.new()
		light.bg_color = Color("#79dd45")
		light.set_corner_radius_all(int(h * 0.28))
		draw_style_box(light, Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.62)))
		var gloss := StyleBoxFlat.new()
		gloss.bg_color = Color(1, 1, 1, 0.28)
		gloss.set_corner_radius_all(int(h * 0.12))
		draw_style_box(gloss, Rect2(inner.position + Vector2(inner.size.y * 0.35, inner.size.y * 0.08), Vector2(inner.size.x - inner.size.y * 0.7, inner.size.y * 0.2)))
		draw_circle(inner.position + Vector2(inner.size.y * 0.45, inner.size.y * 0.2), inner.size.y * 0.05, Color(1, 1, 1, 0.7))
		# label
		var font := ThemeDB.fallback_font
		var fs := int(h * 0.36)
		var ty := body.position.y + body.size.y * 0.5 + fs * 0.36
		draw_string_outline(font, Vector2(0, ty + 3), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, int(h * 0.09), Color(0.08, 0.3, 0.05, 0.6))
		draw_string_outline(font, Vector2(0, ty), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, int(h * 0.07), Color("#1d5e14"))
		draw_string(font, Vector2(0, ty), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color("#fff6d8"))


## Purple bottom navigation with a gold top trim. The active tab lifts on a lighter
## raised panel and shows its name; the others sit lower and a little dimmer.
class NavBar extends Control:
	signal tab_pressed(tab: String)
	var active: String = "home"
	var _lift: Dictionary = {"map": 0.0, "home": 1.0, "settings": 0.0}
	var _icons: Dictionary = {}

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		for k: String in NAV_ICONS.keys():
			var p: String = NAV_ICONS[k]
			_icons[k] = load(p) as Texture2D if ResourceLoader.exists(p) else null
		resized.connect(queue_redraw)

	var _tweens: Array[Tween] = []

	func set_active(tab: String, animate: bool) -> void:
		active = tab
		# a quick second tap must not be overwritten by the previous tab's tweens
		for old_tw in _tweens:
			if old_tw and old_tw.is_valid():
				old_tw.kill()
		_tweens.clear()
		for k: String in TABS:
			var to := 1.0 if k == tab else 0.0
			if animate:
				var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				_tweens.append(tw)
				tw.tween_method(func(v: float) -> void:
					_lift[k] = v
					queue_redraw(), float(_lift[k]), to, 0.3)
			else:
				_lift[k] = to
		queue_redraw()

	func lift_of(tab: String) -> float:
		return float(_lift.get(tab, 0.0))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var i := clampi(int((event as InputEventMouseButton).position.x / (size.x / 3.0)), 0, 2)
			tab_pressed.emit(TABS[i])
			accept_event()

	func _draw() -> void:
		if size.y < 4.0 or size.x < 4.0:
			return
		var w := size.x
		var h := size.y
		var trim := maxf(6.0, h * 0.045)
		var bar_top := h * 0.09
		# bar body (vertical gradient) + gold trim
		var bands := 12
		for k in bands:
			var t := float(k) / float(bands - 1)
			var y0 := bar_top + (h - bar_top) * float(k) / float(bands)
			draw_rect(Rect2(0, y0, w, (h - bar_top) / float(bands) + 1.0), PURPLE_TOP.lerp(PURPLE_BOTTOM, t))
		draw_rect(Rect2(0, bar_top - trim, w, trim), GOLD)
		draw_rect(Rect2(0, bar_top - trim, w, 2.0), GOLD_DARK)
		draw_rect(Rect2(0, bar_top, w, 2.5), GOLD_DARK)
		draw_rect(Rect2(0, bar_top - trim + 2.5, w, trim * 0.35), Color(1, 0.95, 0.7, 0.5))
		var cell := w / 3.0
		var font := ThemeDB.fallback_font
		for i in 3:
			var key: String = TABS[i]
			var lift := lift_of(key)
			var cx := cell * (float(i) + 0.5)
			if lift > 0.01:
				# raised panel for the active tab
				var pw := cell * 0.98
				var top := bar_top - h * 0.12 * lift
				var panel := Rect2(cx - pw / 2.0, top, pw, h - top + 20.0)
				var gs := StyleBoxFlat.new()
				gs.bg_color = GOLD
				gs.border_color = GOLD_DARK
				gs.set_border_width_all(2)
				gs.corner_radius_top_left = int(h * 0.16)
				gs.corner_radius_top_right = int(h * 0.16)
				draw_style_box(gs, panel.grow(trim * 0.8))
				var ps := StyleBoxFlat.new()
				ps.bg_color = PURPLE_LIGHT.lerp(PURPLE_TOP, 0.25)
				ps.corner_radius_top_left = int(h * 0.15)
				ps.corner_radius_top_right = int(h * 0.15)
				ps.border_color = PURPLE_DARK
				ps.set_border_width_all(2)
				draw_style_box(ps, panel)
				draw_rect(Rect2(panel.position.x + 14, panel.position.y + 6, panel.size.x - 28, 5), Color(1, 1, 1, 0.18))
			var tex: Texture2D = _icons.get(key)
			# the active icon grows and pops up out of its raised panel (like the art)
			var box := h * (0.5 + 0.44 * lift)
			var iy := h * (0.52 - 0.235 * lift)
			if tex:
				var ts := tex.get_size()
				var k2 := box / maxf(ts.x, ts.y)
				var dsz := ts * k2
				var col := Color(1, 1, 1, 1) if lift > 0.5 else Color(0.85, 0.82, 0.95, 1)
				draw_texture_rect(tex, Rect2(Vector2(cx, iy) - dsz / 2.0, dsz), false, col)
			if lift > 0.05:
				var fs := int(h * 0.15)
				var ty := h * 0.9
				var name: String = TAB_NAMES[key]
				var c := Color(CREAM, lift)
				draw_string_outline(font, Vector2(cx - cell / 2.0, ty), name, HORIZONTAL_ALIGNMENT_CENTER, cell, fs, 10, Color(PURPLE_DARK, lift))
				draw_string(font, Vector2(cx - cell / 2.0, ty), name, HORIZONTAL_ALIGNMENT_CENTER, cell, fs, c)


## Round ON / OFF switch (green / grey), animated knob.
class ToggleSwitch extends Control:
	signal toggled_to(on: bool)
	var on: bool = true
	var _k: float = 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_k = 1.0 if on else 0.0

	func set_on(v: bool, emit: bool) -> void:
		on = v
		var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_method(func(x: float) -> void:
			_k = x
			queue_redraw(), _k, 1.0 if v else 0.0, 0.2)
		if emit:
			toggled_to.emit(v)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			set_on(not on, true)
			accept_event()

	func _draw() -> void:
		if size.y < 4.0 or size.x < 4.0:
			return
		var h := size.y
		var r := Rect2(Vector2.ZERO, size)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#bdb2c9").lerp(Color("#4e9a51"), _k)
		sb.set_corner_radius_all(int(h * 0.5))
		sb.border_color = PURPLE_DARK
		sb.set_border_width_all(3)
		sb.border_width_bottom = 6
		draw_style_box(sb, r)
		var font := ThemeDB.fallback_font
		var fs := int(h * 0.34)
		var label := "ON" if on else "OFF"
		var tx := h * 0.25 if on else h * 0.9
		draw_string(font, Vector2(tx, h * 0.5 + fs * 0.33), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		var kx := lerpf(h * 0.5, size.x - h * 0.5, _k)
		draw_circle(Vector2(kx, h * 0.46), h * 0.36, PURPLE_DARK)
		draw_circle(Vector2(kx, h * 0.44), h * 0.31, Color("#fff8ea"))
		draw_circle(Vector2(kx - h * 0.08, h * 0.34), h * 0.09, Color(1, 1, 1, 0.9))


## Little round icon for a settings row: note, speaker or phone.
class SettingIcon extends Control:
	var kind: String = "music"

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) * 0.48
		var col: Color = {"music": Color("#F2B830"), "sfx": Color("#D9544D"), "haptics": Color("#4E9A51")}.get(kind, Color.GRAY)
		draw_circle(c, r, PURPLE_DARK)
		draw_circle(c, r * 0.86, col)
		var ink := Color.WHITE if kind != "music" else Color("#3A2808")
		match kind:
			"music":
				draw_circle(c + Vector2(-r * 0.22, r * 0.3), r * 0.17, ink)
				draw_circle(c + Vector2(r * 0.3, r * 0.18), r * 0.17, ink)
				draw_line(c + Vector2(-r * 0.07, r * 0.3), c + Vector2(-r * 0.07, -r * 0.4), ink, r * 0.1)
				draw_line(c + Vector2(r * 0.45, r * 0.18), c + Vector2(r * 0.45, -r * 0.52), ink, r * 0.1)
				draw_line(c + Vector2(-r * 0.07, -r * 0.4), c + Vector2(r * 0.45, -r * 0.52), ink, r * 0.14)
			"sfx":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.5, -r * 0.18), c + Vector2(-r * 0.25, -r * 0.18),
					c + Vector2(r * 0.05, -r * 0.45), c + Vector2(r * 0.05, r * 0.45), c + Vector2(-r * 0.25, r * 0.18), c + Vector2(-r * 0.5, r * 0.18)]), ink)
				draw_arc(c + Vector2(r * 0.05, 0), r * 0.3, -0.9, 0.9, 10, ink, r * 0.08)
				draw_arc(c + Vector2(r * 0.05, 0), r * 0.5, -0.9, 0.9, 12, ink, r * 0.08)
			"haptics":
				var ph := Rect2(c - Vector2(r * 0.25, r * 0.45), Vector2(r * 0.5, r * 0.9))
				draw_rect(ph, ink, false, r * 0.09)
				for sx: float in [-1.0, 1.0]:
					draw_line(c + Vector2(sx * r * 0.42, -r * 0.2), c + Vector2(sx * r * 0.55, 0), ink, r * 0.07)
					draw_line(c + Vector2(sx * r * 0.55, 0), c + Vector2(sx * r * 0.42, r * 0.2), ink, r * 0.07)


## "Settings" title on Buzz-Market yellow-red-green stripes.
class StripeTitle extends Control:
	func _draw() -> void:
		var cols := [Color("#F2B830"), Color("#D9544D"), Color("#4E9A51")]
		var sh := size.y * 0.12
		var y0 := size.y * 0.5 - sh * 1.5
		for k in 3:
			draw_rect(Rect2(0, y0 + sh * float(k), size.x, sh * 0.8), cols[k])
		var pill := StyleBoxFlat.new()
		pill.bg_color = Color("#7e4cc2")
		pill.set_corner_radius_all(int(size.y * 0.4))
		pill.border_color = PURPLE_DARK
		pill.set_border_width_all(4)
		pill.border_width_bottom = 8
		draw_style_box(pill, Rect2(size.x * 0.2, 0, size.x * 0.6, size.y))
