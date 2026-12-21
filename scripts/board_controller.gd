## Core rules of LAZY SHIFT at the Buzz-Market: builds the rack (bay by bay) for a level,
## turns drags / taps into moves, runs match-3 clears, slides back layers forward,
## opens locked shelves and detects deadlocks.
##
## Mechanics handled here:
##   Cheats          drag a tool over its target (ItemCatalog.RECIPES) and drop it there,
##                   or HOLD for PAINT_HOLD_DURATION: red paint turns a green apple red
##                   or a cream bag into a fake red bag; orange juice poured on a cream
##                   bag makes a fake orange bag. The tool becomes its empty version.
##   Flip            tap an already-selected ball_tube, double-tap it, or right-click it.
##   Shutter shelf   lock_type "shutter": rolls up after N matches anywhere, and stays
##                   rolled at the top of the bay.
##   Fridge          lock_type "fridge", two rows: the glass door slides away from the
##                   handle after N matches. Items that start inside are frozen: they
##                   can't be moved out, but matching goods CAN be dropped next to them.
##                   A 3-of-a-kind in a fridge row shatters the ice and clears.
##   Rare items      rare_egg / limited_orange_bag: exactly 3 in their scheduled levels;
##                   matching them emits rare_cleared (+50 gold in main.gd).
##   Fake bags       3 fake bags of one colour emit trick_cleared ("Nice Trick!").
##   Boosters        Barcode Scanner (laser on 3 matching items until touched) and
##                   Broom (drop + sweep one item; leftovers that can no longer make a
##                   trio are tidied away automatically so the win check stays valid).
## Plus a small solver (static functions) used by the level validator, the hint, the
## safe shuffle and the random placement of the limited bag.
class_name BoardController
extends Control

signal move_made
signal match_cleared(points: int, combo: int, global_pos: Vector2)
signal limited_cleared(global_pos: Vector2)
signal rare_cleared(item_id: String, global_pos: Vector2)
signal trick_cleared(item_id: String, global_pos: Vector2)
signal first_touch   ## the player's first tap / click on the board (starts the timer)
signal shelf_unlocked(lock_type: String)
signal board_cleared
signal board_stuck
signal undo_changed(available: bool)
signal sfx(name: String)
signal haptic(ms: int)
signal cheat_text(text: String, global_pos: Vector2, color: Color)
signal broom_mode_changed(active: bool)
signal broom_swept(item_id: String)
signal scan_changed(active: bool)

const SHELF_SCENE := preload("res://scenes/shelf_unit.tscn")
const ITEM_SCENE := preload("res://scenes/item_node.tscn")
const COMBO_WINDOW := 3.5
const BASE_POINTS := 100
const DRAG_THRESHOLD := 10.0
const PAINT_HOLD_DURATION := 1.25
const DOUBLE_TAP_TIME := 0.35
const SNEAKY_LINES := ["Close enough!", "Shh!", "Boss didn't see!", "Nobody will notice.", "Totally legit."]
const COLUMNS := 2
## Rack art: res://assets/ui/shelf_bay_single.png (1200 x 741 px, trimmed), ONE bay.
## The rack is built cell by cell: every open or shutter cell draws its own bay, a
## fridge cell draws only the fridge. Each bay is cut into 3 horizontal slices: the top
## cap, the back panel (stretched to the row height) and floor + front lip (kept in
## proportion). The 3 slots line up with the baked price tags (21% / 50% / 80%).
const BAY_PATH := "res://assets/ui/shelf_bay_single.png"
const BAY_W := 1200.0
const BAY_H := 741.0
const B_TOP := 91.0      ## bottom of the top cap / inner top bevel
const B_FLOOR := 553.0   ## back edge of the floor
const B_FEET := 643.0    ## where the goods stand
const B_LIP := 685.0     ## top of the front lip (price-tag rail)
const B_SLOTS_X := 0.067 ## slot strip: starts at 6.7% of the bay width ...
const B_SLOTS_W := 0.8745 ## ... and is 87.45% wide (slot centres on the tags)
const B_MAX_FIXED_SHARE := 0.5   ## cap + floor + lip never take more than this of a row
const COLUMN_GAP := 0.0
const LIMITED_PLACEMENT_TRIES := 6
const LIMITED_PLACEMENT_BUDGET := 1500
const LIMITED_PLACEMENT_MS := 250   ## time box so level start never stalls on Web
const GOLD := Color("#ffc107")

var level_def: Dictionary = {}
var shelves: Array[ShelfUnit] = []
var lock_groups: Array = []      ## [{id, type, members, unlock, overlay, open}]
var matches_total: int = 0
var busy: bool = false
var input_enabled: bool = false
var combo: int = 0
var undo_stack: Array = []
var shuffle_count: int = 0
var flips_done: int = 0
var paints_done: int = 0
var limited_cleared_count: int = 0
var rare_cleared_count: int = 0
var tricks_cleared: int = 0
var touched: bool = false
var swept: Dictionary = {}       ## solver key -> items removed by the Broom
var broom_mode: bool = false
var randomize_limited: bool = true   ## tests switch this off for a fixed layout

var _clock: float = 0.0
var _last_match_time: float = -100.0
var _gondola: Rect2 = Rect2()   ## the whole rack (all rows)
var _cell_w: float = 0.0
var _row_h: float = 0.0
var _rows: int = 0
var _empty_cells: Array = []     ## Vector2i(col, row) cells without a bay
var _k: float = 1.0              ## bay art scale across (screen px per source px)
var _deck_k: float = 1.0         ## vertical scale of cap / floor / lip (<= _k when rows are short)
var _cells: Dictionary = {}      ## Vector2i(col, row) -> ShelfUnit
var _fridge_cells: Dictionary = {}   ## Vector2i -> true for cells a fridge takes over
var _lip_layer: Control          ## draws the lip of bays sitting on top of a fridge
static var _bay_tex: Texture2D = null
static var _bay_checked: bool = false


static func bay_texture() -> Texture2D:
	if not _bay_checked:
		_bay_checked = true
		if ResourceLoader.exists(BAY_PATH):
			_bay_tex = load(BAY_PATH) as Texture2D
	return _bay_tex

# input
var _press_item: ItemNode = null
var _press_pos: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _drag_origin: Vector2 = Vector2.ZERO
var _selected: ItemNode = null
var _last_tap_item: ItemNode = null
var _last_tap_time: float = -10.0

# paint hold
var _paint_target: Array = []    # [ShelfUnit, slot] currently hovered
var _paint_time: float = 0.0
var _splat_timer: float = 0.0

# hint
var _hint: Dictionary = {}
var _hint_timer: float = 0.0
var _hint_persistent: bool = false


# =================================================================== setup

func load_level(def: Dictionary) -> void:
	level_def = def
	for c in get_children():
		c.queue_free()
	shelves.clear()
	lock_groups.clear()
	matches_total = 0
	combo = 0
	_last_match_time = -100.0
	undo_stack.clear()
	shuffle_count = 0
	flips_done = 0
	paints_done = 0
	limited_cleared_count = 0
	rare_cleared_count = 0
	tricks_cleared = 0
	touched = false
	swept = {}
	broom_mode = false
	busy = false
	_selected = null
	_press_item = null
	_dragging = false
	_paint_target = []
	_paint_time = 0.0
	_hint = {}
	_hint_persistent = false
	if randomize_limited:
		place_limited_randomly(level_def)
	var data: Array = level_def["shelves"]
	for i in data.size():
		var s: ShelfUnit = SHELF_SCENE.instantiate()
		add_child(s)
		s.setup(data[i], i)
		s.item_pressed.connect(_on_item_pressed)
		s.item_flip_requested.connect(_on_flip_requested)
		s.shelf_pressed.connect(_on_shelf_pressed)
		shelves.append(s)
	_build_lock_groups()
	_layout()
	undo_changed.emit(false)
	input_enabled = true


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # gondola + fridge art
	resized.connect(_layout)


func _build_lock_groups() -> void:
	var by_id := {}
	for s in shelves:
		if not s.locked and not s.is_fridge():
			continue
		if not by_id.has(s.lock_group):
			var g := {"id": s.lock_group, "type": s.lock_type, "members": [], "unlock": s.unlock_matches, "overlay": null, "open": not s.locked}
			by_id[s.lock_group] = g
			lock_groups.append(g)
		(by_id[s.lock_group]["members"] as Array).append(s)
	for g: Dictionary in lock_groups:
		var ov: Control
		if String(g["type"]) == "fridge":
			var f := FridgeOverlay.new()
			f.handle_side = (g["members"][0] as ShelfUnit).handle_side
			f.remaining = int(g["unlock"])
			if bool(g["open"]):
				f.is_open = true
				f.door_open = 1.0
			ov = f
		else:
			var sh := ShutterOverlay.new()
			sh.remaining = int(g["unlock"])
			if bool(g["open"]):
				sh.is_open = true
				sh.open_amount = 1.0
			ov = sh
		ov.z_index = 5
		ov.z_as_relative = true
		ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(ov)
		g["overlay"] = ov


func group_of(s: ShelfUnit) -> Dictionary:
	for g: Dictionary in lock_groups:
		if (g["members"] as Array).has(s):
			return g
	return {}


## Lays the bays out on a 2-column gondola. A two-row lock group (a fridge, or a tall
## shutter) fills one column for two rows; its members are consecutive in the list.
func _layout() -> void:
	var n := shelves.size()
	if n == 0:
		return
	var pos := {}
	var occ := {}
	var i := 0
	while i < n:
		var span := 1
		var g := group_of(shelves[i])
		if not g.is_empty():
			span = (g["members"] as Array).size()
		var placed := false
		var row := 0
		while not placed:
			for col in COLUMNS:
				var free := true
				for k in span:
					if occ.has(Vector2i(col, row + k)):
						free = false
				if free:
					for k in span:
						occ[Vector2i(col, row + k)] = true
						if i + k < n:
							pos[i + k] = Vector2i(col, row + k)
					placed = true
					break
			row += 1
		i += span
	_rows = 0
	for p: Vector2i in pos.values():
		_rows = maxi(_rows, p.y + 1)
	_empty_cells.clear()
	for r in _rows:
		for col in COLUMNS:
			if not occ.has(Vector2i(col, r)):
				_empty_cells.append(Vector2i(col, r))
	_cells.clear()
	_fridge_cells.clear()
	for k3 in pos.keys():
		_cells[pos[k3]] = shelves[int(k3)]
		if shelves[int(k3)].is_fridge():
			_fridge_cells[pos[k3]] = true
	_cell_w = (size.x - COLUMN_GAP) / float(COLUMNS)
	_k = _cell_w / BAY_W
	var natural_row := BAY_H * _k
	_row_h = minf(size.y / float(_rows), natural_row)
	_deck_k = minf(_k, _row_h * B_MAX_FIXED_SHARE / (B_TOP + BAY_H - B_FLOOR))
	var total := _row_h * float(_rows)
	var top := maxf(0.0, (size.y - total) / 2.0)
	_gondola = Rect2(0, top, size.x, total)
	var art := bay_texture() != null
	for k2 in n:
		var p2: Vector2i = pos[k2]
		var sh: ShelfUnit = shelves[k2]
		sh.position = cell_origin(p2)
		sh.size = Vector2(_cell_w, _row_h)
		sh.draw_bay = not art
		sh.art_lip = (BAY_H - B_LIP) * _deck_k
		sh.art_deck = (B_LIP - B_FLOOR) * _deck_k
		sh.slot_area = Rect2(_cell_w * B_SLOTS_X, B_TOP * _deck_k, _cell_w * B_SLOTS_W, _row_h - (BAY_H - B_FEET) * _deck_k - B_TOP * _deck_k) if art else Rect2()
		sh._layout_nodes()
		sh.queue_redraw()
	for g2: Dictionary in lock_groups:
		var rect := group_rect(g2)
		var ov: Control = g2["overlay"]
		ov.position = rect.position
		ov.size = rect.size
		# goods in a fridge stand on the fridge's own shelves
		if String(g2["type"]) == "fridge" and FridgeOverlay.has_art():
			var row := 0
			for s: ShelfUnit in g2["members"]:
				var area := FridgeOverlay.row_area(rect.size, row)
				area.position += rect.position - s.position
				s.slot_area = area
				s._layout_nodes()
				s.queue_redraw()
				row += 1
	if _lip_layer == null or not is_instance_valid(_lip_layer):
		_lip_layer = Control.new()
		_lip_layer.name = "LipLayer"
		_lip_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lip_layer.z_index = 6
		_lip_layer.z_as_relative = true
		_lip_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_lip_layer.draw.connect(_draw_lips_over_fridges)
		add_child(_lip_layer)
	_lip_layer.position = Vector2.ZERO
	_lip_layer.size = size
	_lip_layer.queue_redraw()
	queue_redraw()


## The screen rect of a lock group. A fridge reaches up under the front lip of the bay
## above it (that lip is drawn on top, see _draw_lips_over_fridges).
func group_rect(g: Dictionary) -> Rect2:
	var rect := Rect2()
	var first := true
	for s: ShelfUnit in g["members"]:
		var r2 := Rect2(s.position, s.size)
		rect = r2 if first else rect.merge(r2)
		first = false
	if String(g["type"]) == "fridge" and not _cells.is_empty():
		var top_member: ShelfUnit = (g["members"] as Array)[0]
		var cell := _cell_of(top_member)
		var above := Vector2i(cell.x, cell.y - 1)
		if cell.y > 0 and (_cells.has(above) or _is_empty_cell(above)):
			rect = rect.grow_individual(0, (BAY_H - B_LIP) * _deck_k * 0.6, 0, 0)
	return rect


func _cell_of(s: ShelfUnit) -> Vector2i:
	for c: Vector2i in _cells.keys():
		if _cells[c] == s:
			return c
	return Vector2i(-1, -1)


func _is_empty_cell(c: Vector2i) -> bool:
	return _empty_cells.has(c)


## Every cell that draws shelf_bay_single.png (open bays, shutter bays, empty cells),
## as screen rects. Fridge cells are never in here.
func bay_rects() -> Array:
	var out: Array = []
	for c: Vector2i in _cells.keys():
		if not _fridge_cells.has(c):
			out.append(Rect2(cell_origin(c), Vector2(_cell_w, _row_h)))
	for c2: Vector2i in _empty_cells:
		out.append(Rect2(cell_origin(c2), Vector2(_cell_w, _row_h)))
	return out


func cell_origin(cell: Vector2i) -> Vector2:
	return Vector2(float(cell.x) * (_cell_w + COLUMN_GAP), _gondola.position.y + float(cell.y) * _row_h)


## The rack, bay by bay from shelf_bay_single.png, drawn from the BOTTOM row up so each
## bay overlaps the one below it. Fridge cells get no bay: only the fridge cabinet
## (fridge_interior.png); its door and frost are the FridgeOverlay child on top.
func _draw() -> void:
	if shelves.is_empty():
		return
	var g := _gondola
	var tex := bay_texture()
	if tex == null:
		_draw_gondola_fallback()
	else:
		var shadow := StyleBoxFlat.new()
		shadow.bg_color = Color(0, 0, 0, 0)
		shadow.shadow_color = Color(0.25, 0.2, 0.15, 0.28)
		shadow.shadow_size = 16
		shadow.shadow_offset = Vector2(0, 8)
		draw_style_box(shadow, g.grow_individual(-10.0, -6.0, -10.0, -10.0))
		for r in range(_rows - 1, -1, -1):
			for col in COLUMNS:
				var c := Vector2i(col, r)
				if _fridge_cells.has(c):
					continue
				if _cells.has(c) or _empty_cells.has(c):
					draw_bay(self, tex, Rect2(cell_origin(c), Vector2(_cell_w, _row_h)), _deck_k)
	# fridge cabinets
	for grp: Dictionary in lock_groups:
		if String(grp["type"]) == "fridge" and FridgeOverlay.has_art():
			FridgeOverlay.draw_interior(self, group_rect(grp))
	# empty cells: a little sign on the bare bay
	for cell: Vector2i in _empty_cells:
		var o := cell_origin(cell)
		var sign_r := Rect2(o + Vector2(_cell_w * 0.28, _row_h * 0.3), Vector2(_cell_w * 0.44, minf(_row_h * 0.28, 70.0)))
		var ss := StyleBoxFlat.new()
		ss.bg_color = Color("#fff3c4")
		ss.border_color = Color("#e53935")
		ss.set_border_width_all(3)
		ss.set_corner_radius_all(6)
		ss.shadow_color = Color(0, 0, 0, 0.2)
		ss.shadow_size = 3
		draw_style_box(ss, sign_r)
		var fs := int(minf(clampf(_row_h * 0.11, 12.0, 22.0), sign_r.size.x / 6.6))
		draw_string(ThemeDB.fallback_font, sign_r.position + Vector2(0, sign_r.size.y * 0.5 + fs * 0.36), "BACK SOON", HORIZONTAL_ALIGNMENT_CENTER, sign_r.size.x, fs, Color("#c62828"))


## One bay of shelf_bay_single.png in rect r: cap and floor/lip keep the vertical scale
## vk, the back panel stretches to fill the rest.
static func draw_bay(ci: CanvasItem, tex: Texture2D, r: Rect2, vk: float) -> void:
	var top_h := B_TOP * vk
	var bot_h := (BAY_H - B_FLOOR) * vk
	var mid_h := maxf(0.0, r.size.y - top_h - bot_h)
	ci.draw_texture_rect_region(tex, Rect2(r.position, Vector2(r.size.x, top_h)), Rect2(0, 0, BAY_W, B_TOP))
	ci.draw_texture_rect_region(tex, Rect2(r.position + Vector2(0, top_h), Vector2(r.size.x, mid_h)), Rect2(0, B_TOP, BAY_W, B_FLOOR - B_TOP))
	ci.draw_texture_rect_region(tex, Rect2(r.position + Vector2(0, top_h + mid_h), Vector2(r.size.x, bot_h)), Rect2(0, B_FLOOR, BAY_W, BAY_H - B_FLOOR))


## On the top layer: the front lip of every bay that sits directly above a fridge, so
## the shelf above overlaps the fridge's top edge (nothing of a rack shows behind it).
func _draw_lips_over_fridges() -> void:
	var tex := bay_texture()
	if tex == null:
		return
	for c: Vector2i in _fridge_cells.keys():
		var above := Vector2i(c.x, c.y - 1)
		if _fridge_cells.has(above) or not (_cells.has(above) or _empty_cells.has(above)):
			continue
		var r := Rect2(cell_origin(above), Vector2(_cell_w, _row_h))
		var lip_h := (BAY_H - B_LIP) * _deck_k
		_lip_layer.draw_texture_rect_region(tex, Rect2(r.position.x, r.end.y - lip_h, r.size.x, lip_h), Rect2(0, B_LIP, BAY_W, BAY_H - B_LIP))


## Only used when shelf_bay_single.png is missing: plain grey frame (the bays draw
## themselves in code then).
func _draw_gondola_fallback() -> void:
	var g := _gondola
	draw_rect(g, Color("#a7b0ba"))
	for cell: Vector2i in _empty_cells:
		draw_rect(Rect2(cell_origin(cell), Vector2(_cell_w, _row_h)), Color("#8f9aa5"))


# =================================================================== input

func can_interact() -> bool:
	return input_enabled and not busy


func _note_touch() -> void:
	if not touched:
		touched = true
		first_touch.emit()


func _on_item_pressed(item: ItemNode) -> void:
	_note_touch()
	if not can_interact():
		return
	var s := item.shelf as ShelfUnit
	if s == null or s.locked:
		return
	if item.laser_on:
		clear_scan()
	if broom_mode:
		_user_acted()
		if can_sweep(s, item.slot_index):
			sweep_item(s, item.slot_index)
		else:
			item.shake()
			sfx.emit("invalid")
			cheat_text.emit(_broom_refusal(s, item.slot_index), item.get_global_rect().get_center(), Color("#00796b"))
		return
	if s.is_frozen(item.slot_index):
		_user_acted()
		item.shake()
		sfx.emit("invalid")
		haptic.emit(15)
		cheat_text.emit("Frozen solid!", item.get_global_rect().get_center(), Color("#0277bd"))
		return
	_press_item = item
	_press_pos = get_global_mouse_position()
	_dragging = false


func _on_flip_requested(item: ItemNode) -> void:
	_note_touch()
	if can_interact() and _press_item == null and not broom_mode:
		_user_acted()
		_deselect()
		flip_item(item)


func _on_shelf_pressed(shelf: ShelfUnit, local_pos: Vector2) -> void:
	_note_touch()
	if not can_interact():
		return
	_user_acted()
	if broom_mode:
		sfx.emit("invalid")
		return
	if shelf.locked:
		shelf.shake()
		sfx.emit("invalid")
		return
	if _selected and is_instance_valid(_selected):
		var src := _selected.shelf as ShelfUnit
		var si := _selected.slot_index
		var di := shelf.nearest_empty_slot(local_pos)
		_deselect()
		if di >= 0 and src != shelf:
			try_move(src, si, shelf, di)
		else:
			sfx.emit("invalid")
			shelf.shake()


func _process(delta: float) -> void:
	_clock += delta
	if _press_item and is_instance_valid(_press_item):
		var mp := get_global_mouse_position()
		if not _dragging and mp.distance_to(_press_pos) > DRAG_THRESHOLD:
			_start_drag()
		if _dragging:
			_press_item.global_position = mp + _drag_offset
			if ItemCatalog.is_cheat_tool(_press_item.item_id):
				_update_paint_hold(mp, delta)
	if not _hint.is_empty() and not _hint_persistent:
		_hint_timer -= delta
		if _hint_timer <= 0.0:
			clear_hint()


func _input(event: InputEvent) -> void:
	if _press_item == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_release(get_global_mouse_position())


func _start_drag() -> void:
	_dragging = true
	_deselect()
	_user_acted()
	var it := _press_item
	_drag_origin = it.global_position
	_drag_offset = it.global_position - _press_pos
	it.top_level = true
	it.global_position = _drag_origin
	it.z_index = 50
	it.scale = Vector2.ONE * 1.12
	sfx.emit("pick")
	haptic.emit(10)


func _release(mp: Vector2) -> void:
	var it := _press_item
	_press_item = null
	_reset_paint()
	if it == null or not is_instance_valid(it):
		return
	it.paint_progress = 0.0
	if not _dragging:
		_tap_item(it)
		return
	_dragging = false
	var src := it.shelf as ShelfUnit
	if ItemCatalog.is_cheat_tool(it.item_id) and can_interact():
		var ct := _paint_target_at(mp, it)
		if not ct.is_empty():
			_press_item = it
			_dragging = true
			_complete_drag_paint(it, ct[0], int(ct[1]))
			return
	var target := _shelf_at(mp)
	if target and target != src and not target.locked and can_interact():
		var di := target.nearest_empty_slot(target.get_global_transform().affine_inverse() * mp)
		if di >= 0 and try_move(src, it.slot_index, target, di):
			it.queue_free()
			return
	# invalid drop (or paint released too early): tween back home
	sfx.emit("invalid")
	var tw := it.return_home(_drag_origin)
	tw.tween_callback(func() -> void:
		if is_instance_valid(it):
			it.top_level = false
			it.z_index = 0
			it.position = it.home_position
			it.queue_redraw())


func _tap_item(it: ItemNode) -> void:
	_user_acted()
	var double_tap := it == _last_tap_item and _clock - _last_tap_time <= DOUBLE_TAP_TIME
	_last_tap_item = it
	_last_tap_time = _clock
	if ItemCatalog.is_flippable(it.item_id) and (_selected == it or double_tap):
		# second tap on a selected tube (or a quick double-tap) flips it
		_deselect()
		_last_tap_item = null
		flip_item(it)
		return
	if _selected == it:
		_deselect()
		return
	_deselect()
	_selected = it
	it.set_selected(true)
	sfx.emit("pick")


func _deselect() -> void:
	if _selected and is_instance_valid(_selected):
		_selected.set_selected(false)
	_selected = null


func _shelf_at(global_point: Vector2) -> ShelfUnit:
	for s in shelves:
		if s.get_global_rect().grow(4).has_point(global_point):
			return s
	return null


func _user_acted() -> void:
	if not _hint_persistent:
		clear_hint()


# =================================================================== Paint Cheat

func _reset_paint() -> void:
	if not _paint_target.is_empty():
		var t: ShelfUnit = _paint_target[0]
		if is_instance_valid(t):
			var tn = t.item_nodes[int(_paint_target[1])]
			if tn != null and is_instance_valid(tn):
				(tn as ItemNode).set_hint(false)
	_paint_target = []
	_paint_time = 0.0
	_splat_timer = 0.0


## Which cheat target (on an unlocked front row) the pointer is over, or [].
func _paint_target_at(global_point: Vector2, jar: ItemNode) -> Array:
	for s in shelves:
		if s.locked:
			continue
		for i in 3:
			if ItemCatalog.recipe(jar.item_id, String(s.front[i])).is_empty():
				continue
			if s == jar.shelf and i == jar.slot_index:
				continue
			var r := Rect2(s.global_position + s.slot_rect(i).position, s.slot_rect(i).size).grow(4)
			if r.has_point(global_point):
				return [s, i]
	return []


func _update_paint_hold(mp: Vector2, delta: float) -> void:
	var jar := _press_item
	var target := _paint_target_at(mp, jar)
	if target.is_empty():
		if not _paint_target.is_empty():
			_reset_paint()
			jar.paint_progress = 0.0
			jar.queue_redraw()
		return
	if _paint_target.is_empty() or _paint_target[0] != target[0] or int(_paint_target[1]) != int(target[1]):
		_reset_paint()
		_paint_target = target
		var tn = (target[0] as ShelfUnit).item_nodes[int(target[1])]
		if tn != null:
			(tn as ItemNode).set_hint(true)
	_paint_time += delta
	jar.paint_progress = _paint_time / PAINT_HOLD_DURATION
	jar.global_position += Vector2(randf_range(-2.5, 2.5), randf_range(-2.5, 2.5)) * jar.paint_progress
	_splat_timer -= delta
	if _splat_timer <= 0.0:
		_splat_timer = 0.09
		var tshelf: ShelfUnit = target[0]
		var center := tshelf.position + tshelf.slot_rect(int(target[1])).get_center()
		var rc := ItemCatalog.recipe(jar.item_id, String(tshelf.front[int(target[1])]))
		_spark(center, rc[5] if not rc.is_empty() else Color("#e53935"), randf_range(3.0, 6.0), randf_range(20.0, 50.0), 0.35)
		haptic.emit(5)
	if _paint_time >= PAINT_HOLD_DURATION:
		_complete_drag_paint(jar, target[0], int(target[1]))


func _complete_drag_paint(jar: ItemNode, dst: ShelfUnit, di: int) -> void:
	var from := jar.global_position
	var src := jar.shelf as ShelfUnit
	var si := jar.slot_index
	_press_item = null
	_dragging = false
	_reset_paint()
	jar.queue_free()
	if not paint_at(src, si, dst, di):
		src.refresh()
		return
	var node: ItemNode = src.item_nodes[si]
	if node:
		var home := node.position
		node.position = home + (from - node.global_position)
		var tw := node.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(node, "position", home, 0.25)
		tw.tween_callback(node.bounce)


## Applies a cheat: the tool at (src, si) is used on the target at (dst, di)
## (red paint on a green apple / cream bag, orange juice on a cream bag).
func paint_at(src: ShelfUnit, si: int, dst: ShelfUnit, di: int) -> bool:
	if busy or src == null or dst == null or src.locked or dst.locked:
		return false
	var rc := ItemCatalog.recipe(String(src.front[si]), String(dst.front[di]))
	if rc.is_empty():
		return false
	if src == dst and si == di:
		return false
	if src.is_frozen(si) or dst.is_frozen(di):
		return false
	src.front[si] = rc[2]
	dst.front[di] = rc[3]
	paints_done += 1
	undo_stack.clear()
	clear_hint()
	_deselect()
	src.refresh()
	dst.refresh()
	var apple: ItemNode = dst.item_nodes[di]
	if apple:
		apple.splash()
	var pos := dst.global_position + dst.slot_rect(di).get_center()
	var col: Color = rc[5]
	for k in 16:
		_spark(dst.position + dst.slot_rect(di).get_center(), col.lightened(randf() * 0.3), randf_range(4.0, 9.0), randf_range(40.0, 110.0), 0.55)
	sfx.emit("paint")
	haptic.emit(40)
	cheat_text.emit(String(rc[4]), pos, col.darkened(0.15))
	cheat_text.emit(SNEAKY_LINES[(paints_done - 1) % SNEAKY_LINES.size()], pos + Vector2(0, 46), Color("#6a1b9a"))
	move_made.emit()
	_resolve()
	return true


# =================================================================== Flip

## Flips a ball tube on an unlocked front row 180 degrees.
func flip_item(it: ItemNode) -> bool:
	if it == null or not is_instance_valid(it) or not can_interact():
		return false
	var s := it.shelf as ShelfUnit
	if s == null or s.locked or s.is_frozen(it.slot_index) or not ItemCatalog.is_flippable(it.item_id):
		return false
	flip_at(s, it.slot_index)
	return true


func flip_at(s: ShelfUnit, i: int, record_undo: bool = true) -> void:
	if not can_interact() or s.locked or s.is_frozen(i) or not ItemCatalog.is_flippable(String(s.front[i])):
		return
	var new_id := ItemCatalog.flipped(String(s.front[i]))
	s.front[i] = new_id
	flips_done += 1
	if record_undo:
		undo_stack.append({"type": "flip", "shelf": s.index, "slot": i})
	clear_hint()
	var node: ItemNode = s.item_nodes[i]
	if node:
		node.set_hint(false)
		node.play_flip(new_id)
	sfx.emit("flip")
	haptic.emit(15)
	move_made.emit()
	busy = true
	await get_tree().create_timer(0.3).timeout
	busy = false
	if s.front_match_id() != "":
		cheat_text.emit("Flipped it!", s.global_position + Vector2(s.size.x / 2.0, s.size.y * 0.3), Color("#3949ab"))
	_resolve()


# =================================================================== moves & rules

func try_move(src: ShelfUnit, si: int, dst: ShelfUnit, di: int) -> bool:
	if not can_interact() or src == null or dst == null or src == dst:
		return false
	if src.locked or dst.locked or si < 0 or di < 0:
		return false
	if src.is_frozen(si):
		return false
	var id := String(src.front[si])
	if id == "" or dst.front[di] != "":
		return false
	src.front[si] = ""
	dst.front[di] = id
	undo_stack.append({"type": "move", "src": src.index, "si": si, "dst": dst.index, "di": di, "id": id})
	_hint_persistent = false
	clear_hint()
	src.refresh()
	dst.refresh("place:%d" % di)
	src.queue_redraw()
	sfx.emit("place")
	haptic.emit(8)
	move_made.emit()
	_resolve()
	return true


## Runs matches, unlocks, Broom leftovers and layer slides until the board is stable,
## then checks win / deadlock.
func _resolve() -> void:
	busy = true
	var any_change := false
	while true:
		var matched: Array[ShelfUnit] = []
		for s in shelves:
			if not s.locked and s.front_match_id() != "":
				matched.append(s)
		if not matched.is_empty():
			any_change = true
			var lasers_hit := false
			for s in matched:
				var mid := s.front_match_id()
				_register_match(s.get_global_rect().get_center())
				s.play_match()
				if ItemCatalog.is_rare(mid):
					rare_cleared_count += 1
					if ItemCatalog.base_id(mid) == ItemCatalog.LIMITED:
						limited_cleared_count += 1
					_golden_burst(s)
					rare_cleared.emit(ItemCatalog.base_id(mid), s.get_global_rect().get_center())
				elif ItemCatalog.FAKE_BAGS.has(mid):
					tricks_cleared += 1
					_burst(s, ItemCatalog.get_item(mid)["color"])
					trick_cleared.emit(mid, s.get_global_rect().get_center())
				else:
					_burst(s, ItemCatalog.get_item(mid)["color"])
				if s.has_frozen():
					_ice_shatter(s)
				if s.laser_front.has(true):
					lasers_hit = true
			haptic.emit(30)
			await get_tree().create_timer(0.3).timeout
			for s in matched:
				s.front = ["", "", ""]
				s.frozen = [false, false, false]
				s.laser_front = [false, false, false]
				s.refresh()
			if lasers_hit:
				clear_scan()
			await _update_locks()
		var tidied := _sweep_orphans()
		if tidied:
			any_change = true
		var slid := false
		for s in shelves:
			if s.is_front_empty() and not s.queue.is_empty():
				s.slide_forward()
				slid = true
		if slid:
			any_change = true
			sfx.emit("slide")
			await get_tree().create_timer(0.34).timeout
		if matched.is_empty() and not slid and not tidied:
			break
	if any_change:
		# a completed match or an auto-reveal cannot be undone
		undo_stack.clear()
	undo_changed.emit(not undo_stack.is_empty())
	busy = false
	if is_cleared():
		input_enabled = false
		cancel_broom()
		clear_scan()
		board_cleared.emit()
	elif is_deadlocked():
		input_enabled = false
		cancel_broom()
		board_stuck.emit()
	else:
		_nudge_mismatched_tubes()
		if broom_mode:
			_refresh_broom_glow()


## Three tubes on one shelf but one is upside-down: wiggle the odd one out.
func _nudge_mismatched_tubes() -> void:
	for s in shelves:
		if s.locked:
			continue
		var odd := s.mismatched_tube_slot()
		if odd >= 0 and s.item_nodes[odd] != null:
			var node: ItemNode = s.item_nodes[odd]
			node.wobble()
			node.set_hint(true)
			var node_id := node.get_instance_id()
			var timer := get_tree().create_timer(1.6)
			timer.timeout.connect(func() -> void:
				var n2 = instance_from_id(node_id)
				if n2 != null and is_instance_valid(n2) and (_hint.is_empty() or _hint.get("item") != n2):
					(n2 as ItemNode).set_hint(false))


func _register_match(global_pos: Vector2) -> void:
	matches_total += 1
	if _clock - _last_match_time <= COMBO_WINDOW:
		combo += 1
	else:
		combo = 1
	_last_match_time = _clock
	var points := BASE_POINTS * combo
	match_cleared.emit(points, combo, global_pos)


## Opens every lock group whose match requirement is met, and updates the counters on
## the others. Shutters roll up, fridge doors slide open; both stay visible.
func _update_locks() -> void:
	var opened := false
	for g: Dictionary in lock_groups:
		if bool(g["open"]):
			continue
		var remaining := int(g["unlock"]) - matches_total
		var ov: Control = g["overlay"]
		if remaining <= 0:
			g["open"] = true
			for s: ShelfUnit in g["members"]:
				s.unlock()
			if String(g["type"]) == "fridge":
				(ov as FridgeOverlay).open()
				AudioManager.play_fridge_open()
				cheat_text.emit("Fridge open!", ov.get_global_rect().get_center(), Color("#0277bd"))
			else:
				(ov as ShutterOverlay).open()
				AudioManager.play_shutter_open()
				cheat_text.emit("Shutter up!", ov.get_global_rect().get_center(), Color("#455a64"))
			opened = true
			shelf_unlocked.emit(String(g["type"]))
		else:
			for s: ShelfUnit in g["members"]:
				s.set_lock_remaining(remaining)
			if ov is FridgeOverlay:
				(ov as FridgeOverlay).set_remaining(remaining)
			else:
				(ov as ShutterOverlay).set_remaining(remaining)
	if opened:
		haptic.emit(50)
		await get_tree().create_timer(0.45).timeout


func is_cleared() -> bool:
	for s in shelves:
		if not s.is_empty():
			return false
	return true


## Deadlock = no pending match, no flip that would finish a trio, no paint available,
## and either no empty front slot on any unlocked shelf or no legal move at all.
func is_deadlocked() -> bool:
	var any_empty := false
	var tools: Array = []
	var targets: Array = []
	for s in shelves:
		if s.locked:
			continue
		if s.has_empty_slot():
			any_empty = true
		if s.front_match_id() != "" or s.mismatched_tube_slot() >= 0:
			return false
		for i in 3:
			var fid := String(s.front[i])
			if fid == "" or s.is_frozen(i):
				continue
			if ItemCatalog.is_cheat_tool(fid):
				tools.append(fid)
			targets.append(fid)
	for t: String in tools:
		for g: String in targets:
			if not ItemCatalog.recipe(t, g).is_empty():
				return false
	if not any_empty:
		return true
	return legal_moves().is_empty()


## Every legal move as [src_index, src_slot, dst_index, dst_slot].
func legal_moves() -> Array:
	var res: Array = []
	for a in shelves:
		if a.locked:
			continue
		for i in 3:
			if a.front[i] == "" or a.is_frozen(i):
				continue
			for b in shelves:
				if b == a or b.locked:
					continue
				var di := b.front.find("")
				if di >= 0:
					res.append([a.index, i, b.index, di])
	return res


# =================================================================== hint / undo / shuffle

## Highlights a helpful action. Returns its kind: "flip", "paint", "move" or "" (none).
func show_hint(duration: float = 3.0, persistent: bool = false) -> String:
	if not can_interact() or broom_mode:
		return ""
	clear_hint()
	for s in shelves:
		if s.locked:
			continue
		var odd := s.mismatched_tube_slot()
		if odd >= 0 and s.item_nodes[odd] != null:
			var node: ItemNode = s.item_nodes[odd]
			node.set_hint(true)
			_hint = {"item": node, "kind": "flip"}
			_hint_timer = duration
			_hint_persistent = persistent
			return "flip"
	var step: Array = []
	var res := solve_state(get_state(), matches_total, 900)
	if bool(res["ok"]) and not (res["moves"] as Array).is_empty():
		step = (res["moves"] as Array)[0]
	else:
		var scored := _sim_moves(get_state(), matches_total)
		if scored.is_empty():
			return ""
		step = scored[0]
	var kind := int(step[1])
	var src := shelves[int(step[2])]
	var it: ItemNode = src.item_nodes[int(step[3])]
	if it == null:
		return ""
	it.set_hint(true)
	if kind == 1:
		var dst: ShelfUnit = shelves[int(step[4])]
		var apple: ItemNode = dst.item_nodes[int(step[5])]
		if apple:
			apple.set_hint(true)
		_hint = {"item": it, "item2": apple, "kind": "paint"}
	else:
		var dst2: ShelfUnit = shelves[int(step[4])]
		dst2.set_hint_slot(dst2.front.find(""))
		_hint = {"item": it, "dst": dst2, "kind": "move"}
	_hint_timer = duration
	_hint_persistent = persistent
	return String(_hint["kind"])


func clear_hint() -> void:
	if _hint.is_empty():
		return
	for key in ["item", "item2"]:
		var it = _hint.get(key)
		if it != null and is_instance_valid(it):
			(it as ItemNode).set_hint(false)
	var dst = _hint.get("dst")
	if dst != null and is_instance_valid(dst):
		(dst as ShelfUnit).set_hint_slot(-1)
	_hint = {}
	_hint_persistent = false


func has_hint() -> bool:
	return not _hint.is_empty()


func can_undo() -> bool:
	return can_interact() and not undo_stack.is_empty()


## Reverts the last single move or flip (never a match, a reveal, a paint or a sweep).
func undo() -> bool:
	if not can_undo():
		return false
	var mv: Dictionary = undo_stack.pop_back()
	_deselect()
	clear_hint()
	if String(mv["type"]) == "flip":
		var fs := shelves[int(mv["shelf"])]
		var slot := int(mv["slot"])
		fs.front[slot] = ItemCatalog.flipped(String(fs.front[slot]))
		var node: ItemNode = fs.item_nodes[slot]
		if node:
			node.play_flip(String(fs.front[slot]))
		sfx.emit("undo")
		undo_changed.emit(not undo_stack.is_empty())
		return true
	var src := shelves[int(mv["src"])]
	var dst := shelves[int(mv["dst"])]
	if dst.front[int(mv["di"])] != mv["id"] or src.front[int(mv["si"])] != "":
		undo_stack.clear()
		undo_changed.emit(false)
		return false
	dst.front[int(mv["di"])] = ""
	src.front[int(mv["si"])] = mv["id"]
	dst.refresh()
	src.refresh("place:%d" % int(mv["si"]))
	sfx.emit("undo")
	undo_changed.emit(not undo_stack.is_empty())
	return true


## Rearranges the items on unlocked shelves (front + back layers). Never adds or removes
## items: occupied slots stay occupied and frozen fridge items stay where they are.
## Tries a few deterministic permutations and keeps one the solver can win.
## rescue = true (from "Out of Space!") also accepts a layout with an instant match.
func shuffle_items(rescue: bool = false) -> bool:
	if busy:
		return false
	_deselect()
	clear_hint()
	clear_scan()
	var slots: Array = []   # [shelf, layer(-1 = front), slot]
	var ids: Array = []
	for s in shelves:
		if s.locked:
			continue
		for i in 3:
			if s.front[i] != "" and not s.is_frozen(i):
				slots.append([s, -1, i])
				ids.append(String(s.front[i]))
		for l in s.queue.size():
			for i in 3:
				var raw := String(s.queue[l][i])
				if raw != "":
					slots.append([s, l, i])
					ids.append(LevelData.strip_mystery(raw))
	if ids.size() < 2:
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = int(level_def.get("id", 1)) * 7919 + shuffle_count * 104729
	shuffle_count += 1
	var chosen: Array = []
	var fallback: Array = []
	for attempt in 14:
		var perm := ids.duplicate()
		for i in range(perm.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = perm[i]
			perm[i] = perm[j]
			perm[j] = tmp
		var instant := false
		for s in shelves:
			if s.locked:
				continue
			var f: Array = s.front.duplicate()
			for k in slots.size():
				if slots[k][0] == s and int(slots[k][1]) == -1:
					f[int(slots[k][2])] = perm[k]
			if f[0] != "" and f[0] == f[1] and f[1] == f[2]:
				instant = true
		if instant and not rescue:
			continue
		if fallback.is_empty():
			fallback = perm
		if bool(solve_state(_state_with(slots, perm), matches_total, 500)["ok"]):
			chosen = perm
			break
	if chosen.is_empty():
		chosen = fallback
	if chosen.is_empty():
		return false
	for k in slots.size():
		var s: ShelfUnit = slots[k][0]
		var l: int = slots[k][1]
		var i: int = slots[k][2]
		if l < 0:
			s.front[i] = chosen[k]
		else:
			var was_mystery := String(s.queue[l][i]).begins_with("?")
			s.queue[l][i] = ("?" if was_mystery else "") + String(chosen[k])
	for s in shelves:
		if not s.locked:
			s.refresh("shuffle")
	undo_stack.clear()
	undo_changed.emit(false)
	sfx.emit("shuffle")
	haptic.emit(25)
	input_enabled = true
	busy = true
	await get_tree().create_timer(0.35).timeout
	busy = false
	_resolve()
	return true


## "Clear a set" rescue: removes 3 items of one kind (preferring items visible on unlocked
## front rows). Tubes count regardless of orientation. Counts as a match for locks.
func clear_one_set() -> bool:
	if busy:
		return false
	clear_scan()
	var totals := {}
	var visible := {}
	for s in shelves:
		for i in 3:
			var id := String(s.front[i])
			if id != "":
				var k := ItemCatalog.solver_key(id)
				totals[k] = int(totals.get(k, 0)) + 1
				if not s.locked:
					visible[k] = int(visible.get(k, 0)) + 1
		for layer: Array in s.queue:
			for raw: String in layer:
				if raw != "":
					var k2 := ItemCatalog.solver_key(LevelData.strip_mystery(raw))
					totals[k2] = int(totals.get(k2, 0)) + 1
	var best_id := ""
	var best_n := -1
	for id: String in totals.keys():
		if int(totals[id]) >= 3 and int(visible.get(id, 0)) > best_n:
			best_n = int(visible.get(id, 0))
			best_id = id
	if best_id == "":
		return false
	var need := 3
	var touched: Array[ShelfUnit] = []
	for pass_i in 3:
		for s in shelves:
			if need == 0:
				break
			if (pass_i < 2 and s.locked) or (pass_i == 2 and not s.locked):
				continue
			if pass_i != 1:
				for i in 3:
					if need > 0 and s.front[i] != "" and ItemCatalog.solver_key(String(s.front[i])) == best_id:
						s.front[i] = ""
						s.frozen[i] = false
						need -= 1
						if not touched.has(s):
							touched.append(s)
			if pass_i != 0:
				for l in s.queue.size():
					for i in 3:
						var raw := String(s.queue[l][i])
						if need > 0 and raw != "" and ItemCatalog.solver_key(LevelData.strip_mystery(raw)) == best_id:
							s.queue[l][i] = ""
							need -= 1
							if not touched.has(s):
								touched.append(s)
	for s in touched:
		_drop_empty_layers(s)
		_burst(s, ItemCatalog.get_item(best_id)["color"])
		s.refresh()
	if ItemCatalog.is_rare(best_id):
		rare_cleared_count += 1
		if best_id == ItemCatalog.LIMITED:
			limited_cleared_count += 1
	_register_match(touched[0].get_global_rect().get_center() if not touched.is_empty() else get_global_rect().get_center())
	undo_stack.clear()
	input_enabled = true
	busy = true
	await _update_locks()
	busy = false
	_resolve()
	return true


func _drop_empty_layers(s: ShelfUnit) -> void:
	var kept: Array = []
	for layer: Array in s.queue:
		if layer != ["", "", ""]:
			kept.append(layer)
	s.queue = kept


# =================================================================== Barcode Scanner

## Picks 3 matching items (a reachable trio when possible) and puts a sweeping red laser
## on each. The lasers stay until the player touches one of those items.
## Returns false (nothing scanned) if no 3 matching items are visible.
func scan_trio() -> bool:
	if not can_interact():
		return false
	clear_scan()
	clear_hint()
	var tiers: Array = [[], [], []]
	for s in shelves:
		var visible_shelf := not s.locked or s.is_fridge()
		if not visible_shelf:
			continue
		for i in 3:
			var id := String(s.front[i])
			if id == "":
				continue
			var e := [s, -1, i, ItemCatalog.solver_key(id)]
			if not s.locked and not s.is_frozen(i):
				tiers[0].append(e)
			tiers[1].append(e)
			tiers[2].append(e)
		if not s.locked and not s.queue.is_empty():
			for i in 3:
				var raw := String(s.queue[0][i])
				if raw == "" or raw.begins_with("?"):
					continue
				tiers[2].append([s, 0, i, ItemCatalog.solver_key(raw)])
	for tier: Array in tiers:
		var by_key := {}
		for e: Array in tier:
			var k: String = e[3]
			if not by_key.has(k):
				by_key[k] = []
			(by_key[k] as Array).append(e)
		var keys: Array = []
		for k2: String in by_key.keys():
			if (by_key[k2] as Array).size() >= 3:
				keys.append(k2)
		if keys.is_empty():
			continue
		var pick: Array = by_key[keys[randi() % keys.size()]]
		pick.shuffle()
		for e2: Array in pick.slice(0, 3):
			var s2: ShelfUnit = e2[0]
			var slot: int = e2[2]
			if int(e2[1]) < 0:
				s2.laser_front[slot] = true
				var node: ItemNode = s2.item_nodes[slot]
				if node:
					node.set_laser(true)
			else:
				s2.laser_back[slot] = true
				for p in s2.preview_nodes:
					if int((p as Node).get_meta("slot")) == slot:
						(p as ItemNode).set_laser(true)
		AudioManager.play_barcode_beep()
		haptic.emit(20)
		scan_changed.emit(true)
		return true
	return false


func has_scan() -> bool:
	for s in shelves:
		if s.has_laser():
			return true
	return false


func clear_scan() -> void:
	var had := has_scan()
	for s in shelves:
		s.clear_lasers()
	if had:
		scan_changed.emit(false)


## [[shelf_index, layer, slot], ...] of the items currently under a laser.
func scanned_slots() -> Array:
	var res: Array = []
	for s in shelves:
		for i in 3:
			if s.laser_front[i]:
				res.append([s.index, -1, i])
			if s.laser_back[i]:
				res.append([s.index, 0, i])
	return res


# =================================================================== Broom

func begin_broom() -> bool:
	if not can_interact():
		return false
	_deselect()
	clear_hint()
	broom_mode = true
	_refresh_broom_glow()
	broom_mode_changed.emit(true)
	return true


func cancel_broom() -> void:
	if not broom_mode:
		return
	broom_mode = false
	_refresh_broom_glow()
	broom_mode_changed.emit(false)


func _refresh_broom_glow() -> void:
	for s in shelves:
		for i in 3:
			var n = s.item_nodes[i]
			if n != null and is_instance_valid(n):
				(n as ItemNode).set_broom_glow(broom_mode and can_sweep(s, i))


## True while some cheat could still be applied (a tool and its target both remain).
func _paint_pending() -> bool:
	return not _pending_recipe_items().is_empty()


## Ids that take part in a cheat that can still happen (tool, target and what they turn
## into). Only these are kept from the Broom; every other item can be swept.
func _pending_recipe_items() -> Dictionary:
	var ids := {}
	for s in shelves:
		for id in s.front:
			ids[String(id)] = true
		for layer: Array in s.queue:
			for raw: String in layer:
				ids[LevelData.strip_mystery(raw)] = true
	var out := {}
	for r: Array in ItemCatalog.RECIPES:
		if ids.has(r[0]) and ids.has(r[1]):
			for k in 4:
				out[String(r[k])] = true
	return out


## Movable front item that the Broom may take: not locked, not frozen, not the Limited
## bag / Rare Egg, and not part of a cheat that can still be done (its tool, target or
## result), so the item counts always stay solvable.
func can_sweep(s: ShelfUnit, i: int) -> bool:
	if s == null or s.locked or i < 0 or i > 2 or String(s.front[i]) == "" or s.is_frozen(i):
		return false
	var id := String(s.front[i])
	if ItemCatalog.is_rare(id):
		return false
	if ItemCatalog.PAINT_FAMILY.has(id) and _pending_recipe_items().has(id):
		return false
	return true


func _broom_refusal(s: ShelfUnit, i: int) -> String:
	if s.is_frozen(i):
		return "Frozen to the shelf!"
	if ItemCatalog.is_rare(String(s.front[i])):
		return "Too precious to sweep!"
	return "Need that for the cheat!"


## Drops one item to the floor, then a broom sweeps it off-screen. Single item: if the
## remaining copies of that item can no longer make a full trio, they are tidied away
## too (see _sweep_orphans), so win and deadlock checks always stay consistent.
func sweep_item(s: ShelfUnit, i: int) -> bool:
	if not can_interact() or not can_sweep(s, i):
		return false
	var id := String(s.front[i])
	var key := ItemCatalog.solver_key(id)
	var node: ItemNode = s.item_nodes[i]
	var rect := Rect2(s.position + s.slot_rect(i).position, s.slot_rect(i).size)
	if node:
		rect.position = node.get_global_rect().position - global_position
	busy = true
	broom_mode = false
	_refresh_broom_glow()
	broom_mode_changed.emit(false)
	if s.laser_front[i]:
		clear_scan()
	clear_hint()
	_deselect()
	s.front[i] = ""
	swept[key] = int(swept.get(key, 0)) + 1
	undo_stack.clear()
	undo_changed.emit(false)
	s.refresh()
	# the ghost that falls and gets swept
	var ghost: ItemNode = ITEM_SCENE.instantiate()
	ghost.setup(id, false, true)
	ghost.position = rect.position
	ghost.size = rect.size
	ghost.z_index = 45
	add_child(ghost)
	ghost.pivot_offset = rect.size / 2.0
	var floor_y := _gondola.end.y - rect.size.y * 0.55
	var fall := ghost.create_tween()
	fall.tween_property(ghost, "position:y", rect.position.y - rect.size.y * 0.18, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fall.tween_property(ghost, "position:y", floor_y, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.parallel().tween_property(ghost, "rotation", 0.5 * (1.0 if randf() < 0.5 else -1.0), 0.42)
	fall.tween_property(ghost, "scale", Vector2(1.15, 0.85), 0.06)
	fall.tween_property(ghost, "scale", Vector2.ONE, 0.08)
	sfx.emit("place")
	haptic.emit(20)
	await fall.finished
	var broom := BroomSprite.new()
	broom.size = Vector2(rect.size.x * 1.25, rect.size.y * 1.25)
	broom.position = Vector2(-broom.size.x - 20.0, floor_y - broom.size.y * 0.35)
	broom.z_index = 46
	add_child(broom)
	AudioManager.play_broom_sweep()
	var reach := ghost.position.x - broom.size.x * 0.75
	var sweep := broom.create_tween()
	sweep.tween_property(broom, "position:x", reach, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	sweep.tween_property(broom, "rotation", -0.25, 0.08)
	sweep.tween_property(broom, "position:x", size.x + 60.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	sweep.parallel().tween_property(ghost, "position:x", size.x + broom.size.x + 80.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	sweep.parallel().tween_property(ghost, "rotation", 3.0, 0.42)
	sweep.parallel().tween_property(ghost, "modulate:a", 0.0, 0.42).set_delay(0.1)
	var dust_at := Vector2(ghost.position.x + rect.size.x * 0.5, floor_y + rect.size.y * 0.8)
	for k in 8:
		_spark(dust_at, Color(0.85, 0.8, 0.7), randf_range(4.0, 8.0), randf_range(20.0, 60.0), 0.5)
	await sweep.finished
	ghost.queue_free()
	broom.queue_free()
	cheat_text.emit("Swept it!", global_position + Vector2(size.x / 2.0, _gondola.end.y - 40.0), Color("#00796b"))
	broom_swept.emit(id)
	move_made.emit()
	busy = false
	_resolve()
	return true


## After the Broom took items: any kind whose remaining count can no longer form a full
## trio (fewer than 3 left anywhere) is tidied off the board. Returns true if it did.
func _sweep_orphans() -> bool:
	if swept.is_empty():
		return false
	var counts := {}
	for s in shelves:
		for id in s.front:
			if String(id) != "":
				var k := ItemCatalog.solver_key(String(id))
				counts[k] = int(counts.get(k, 0)) + 1
		for layer: Array in s.queue:
			for raw: String in layer:
				if raw != "":
					var k2 := ItemCatalog.solver_key(LevelData.strip_mystery(raw))
					counts[k2] = int(counts.get(k2, 0)) + 1
	var orphans: Array = []
	for k3: String in swept.keys():
		var n := int(counts.get(k3, 0))
		if n > 0 and n < 3:
			orphans.append(k3)
	if orphans.is_empty():
		return false
	for s in shelves:
		var touched := false
		for i in 3:
			if String(s.front[i]) != "" and orphans.has(ItemCatalog.solver_key(String(s.front[i]))):
				var c := s.position + s.slot_rect(i).get_center()
				for p in 6:
					_spark(c, Color(0.85, 0.82, 0.75), randf_range(4.0, 8.0), randf_range(25.0, 60.0), 0.45)
				s.front[i] = ""
				s.frozen[i] = false
				touched = true
		for layer: Array in s.queue:
			for i in 3:
				if String(layer[i]) != "" and orphans.has(ItemCatalog.solver_key(LevelData.strip_mystery(String(layer[i])))):
					layer[i] = ""
					touched = true
		if touched:
			_drop_empty_layers(s)
			s.refresh()
	cheat_text.emit("Tidied up the leftovers!", global_position + Vector2(size.x / 2.0, size.y * 0.45), Color("#00796b"))
	AudioManager.play_broom_sweep()
	return true


# =================================================================== effects

func _burst(s: ShelfUnit, color: Color) -> void:
	var center := s.position + s.size * Vector2(0.5, 0.62)
	for i in 14:
		_spark(center, color.lightened(randf() * 0.4), randf_range(4.0, 9.0), randf_range(50.0, 130.0), 0.55)


## Special celebration for the Limited Edition trio.
func _golden_burst(s: ShelfUnit) -> void:
	var center := s.position + s.size * Vector2(0.5, 0.55)
	for i in 40:
		var col := GOLD.lerp(Color.WHITE, randf() * 0.5) if i % 3 != 0 else Color("#ff8f00")
		_spark(center, col, randf_range(4.0, 11.0), randf_range(80.0, 230.0), randf_range(0.6, 1.1))
	for k in 10:
		var st := StarSpark.new()
		st.radius = randf_range(10.0, 18.0)
		st.position = center
		st.z_index = 42
		add_child(st)
		var a := TAU * float(k) / 10.0
		var tw := st.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(st, "position", center + Vector2(cos(a), sin(a)) * randf_range(110.0, 180.0), 0.9)
		tw.tween_property(st, "rotation", randf_range(-3.0, 3.0), 0.9)
		tw.tween_property(st, "modulate:a", 0.0, 0.5).set_delay(0.45)
		tw.chain().tween_callback(st.queue_free)


func _ice_shatter(s: ShelfUnit) -> void:
	AudioManager.play_ice_shatter()
	for i in 3:
		if not s.is_frozen(i):
			continue
		var c := s.position + s.slot_rect(i).get_center()
		for k in 10:
			var sh := IceShard.new()
			sh.radius = randf_range(5.0, 11.0)
			sh.position = c
			sh.rotation = randf() * TAU
			sh.z_index = 41
			add_child(sh)
			var a := randf() * TAU
			var tw := sh.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(sh, "position", c + Vector2(cos(a), sin(a)) * randf_range(40.0, 110.0) + Vector2(0, 30), 0.55)
			tw.tween_property(sh, "rotation", sh.rotation + randf_range(-4.0, 4.0), 0.55)
			tw.tween_property(sh, "modulate:a", 0.0, 0.55)
			tw.chain().tween_callback(sh.queue_free)


func _spark(center: Vector2, color: Color, radius: float, dist: float, life: float) -> void:
	var p := Spark.new()
	p.color = color
	p.radius = radius
	p.position = center
	p.z_index = 40
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)
	var a := randf() * TAU
	var tw := p.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(p, "position", center + Vector2(cos(a), sin(a)) * dist, life)
	tw.tween_property(p, "modulate:a", 0.0, life)
	tw.chain().tween_callback(p.queue_free)


class Spark extends Control:
	var color: Color = Color.WHITE
	var radius: float = 6.0

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius, color)
		draw_circle(Vector2(-radius * 0.3, -radius * 0.3), radius * 0.35, Color(1, 1, 1, 0.7))


class StarSpark extends Control:
	var radius: float = 12.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var pts := PackedVector2Array()
		for i in 10:
			var a := -PI / 2.0 + TAU * float(i) / 10.0
			var rr := radius if i % 2 == 0 else radius * 0.45
			pts.append(Vector2(cos(a), sin(a)) * rr)
		draw_colored_polygon(pts, Color("#ffd54f"))
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, Color("#ff8f00"), 2.0, true)


class IceShard extends Control:
	var radius: float = 8.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var pts := PackedVector2Array([Vector2(0, -radius), Vector2(radius * 0.6, radius * 0.2), Vector2(-radius * 0.2, radius * 0.8), Vector2(-radius * 0.7, -radius * 0.1)])
		draw_colored_polygon(pts, Color(0.85, 0.95, 1.0, 0.85))
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, Color(1, 1, 1, 0.95), 1.5, true)


## The broom that sweeps a dropped item off-screen.
class BroomSprite extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		pivot_offset = size * Vector2(0.7, 0.9)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		# handle
		draw_line(Vector2(w * 0.15, h * 0.02), Vector2(w * 0.62, h * 0.62), Color("#8d5a2b"), maxf(5.0, w * 0.07))
		draw_line(Vector2(w * 0.16, h * 0.03), Vector2(w * 0.6, h * 0.58), Color(1, 0.85, 0.6, 0.5), maxf(1.5, w * 0.02))
		# binding
		draw_rect(Rect2(w * 0.55, h * 0.55, w * 0.16, h * 0.1), Color("#c62828"))
		# bristles
		var bristles := PackedVector2Array([Vector2(w * 0.5, h * 0.62), Vector2(w * 0.78, h * 0.6), Vector2(w * 1.0, h * 0.98), Vector2(w * 0.42, h * 1.0)])
		draw_colored_polygon(bristles, Color("#f2c14e"))
		for k in 7:
			var t := float(k) / 6.0
			draw_line(Vector2(lerpf(w * 0.52, w * 0.76, t), h * 0.63), Vector2(lerpf(w * 0.44, w * 0.98, t), h * 0.98), Color("#c7962a"), 2.0)


# =================================================================== Limited Edition placement

## Moves the one visible Limited bag to a random open front slot (swapping with whatever
## was there), but only to a spot the solver can still win from. Keeps the authored
## layout when no random spot is proven safe in time. The 2 hidden bags never move.
static func place_limited_randomly(def: Dictionary) -> bool:
	var started := Time.get_ticks_msec()
	var data: Array = def["shelves"]
	var home := Vector2i(-1, -1)
	var candidates: Array = []
	for si in data.size():
		var sh: Dictionary = data[si]
		var open := int(sh.get("unlock_matches", 0)) == 0 and String(sh.get("lock_type", "")) != "fridge"
		for i in 3:
			var id := String(sh["front"][i])
			if ItemCatalog.base_id(id) == ItemCatalog.LIMITED:
				home = Vector2i(si, i)
			elif open:
				candidates.append(Vector2i(si, i))
	if home.x < 0 or candidates.is_empty():
		return false
	candidates.shuffle()
	var tries := 0
	for cand: Vector2i in candidates:
		if tries >= LIMITED_PLACEMENT_TRIES or Time.get_ticks_msec() - started > LIMITED_PLACEMENT_MS:
			break
		var trial: Dictionary = def.duplicate(true)
		var td: Array = trial["shelves"]
		var a: Array = td[home.x]["front"]
		var b: Array = td[cand.x]["front"]
		var tmp = b[cand.y]
		b[cand.y] = a[home.y]
		a[home.y] = tmp
		if not _layout_ok(td):
			continue
		tries += 1
		if bool(solve_state(state_from_level(trial), 0, LIMITED_PLACEMENT_BUDGET)["ok"]):
			def["shelves"] = td
			return true
	return false


static func _layout_ok(shelf_defs: Array) -> bool:
	var empty_open := 0
	for sh: Dictionary in shelf_defs:
		var f: Array = sh["front"]
		if f[0] != "" and f[0] == f[1] and f[1] == f[2]:
			return false
		if int(sh.get("unlock_matches", 0)) == 0 and String(sh.get("lock_type", "")) != "fridge":
			empty_open += f.count("")
	return empty_open >= 1


# =================================================================== solver (pure, static)
# A state is an Array of shelves: {"f": [3 ids], "q": [[3 ids], ...], "u": unlock_matches,
# "z": [3 frozen flags]}. Ids are solver keys: no "?" (the solver may know mystery
# items) and tubes without orientation (flipping is free and unlimited).
# Frozen fridge items never move; a match in their row clears them.
# A step is [score, kind, shelf, slot, target_shelf, target_slot]:
#   kind 0 = move (target_slot is -1: first empty slot), kind 1 = paint.

func get_state() -> Array:
	var st: Array = []
	for s in shelves:
		var q: Array = []
		for layer: Array in s.queue:
			q.append(_keys(layer))
		st.append({"f": _keys(s.front), "q": q, "u": s.unlock_matches if s.locked else 0, "z": s.frozen.duplicate()})
	return st


static func _keys(layer: Array) -> Array:
	var out: Array = []
	for raw in layer:
		var id := LevelData.strip_mystery(String(raw))
		out.append(ItemCatalog.solver_key(id) if id != "" else "")
	return out


func _state_with(slots: Array, perm: Array) -> Array:
	var st := get_state()
	for k in slots.size():
		var s: ShelfUnit = slots[k][0]
		var l: int = slots[k][1]
		var i: int = slots[k][2]
		var key := ItemCatalog.solver_key(String(perm[k]))
		if l < 0:
			st[s.index]["f"][i] = key
		else:
			st[s.index]["q"][l][i] = key
	return st


static func state_from_level(level: Dictionary) -> Array:
	var st: Array = []
	for sh: Dictionary in level["shelves"]:
		var q: Array = []
		for layer: Array in sh["queue"]:
			q.append(_keys(layer))
		var z := [false, false, false]
		if String(sh.get("lock_type", "")) == "fridge":
			for i in 3:
				z[i] = String(sh["front"][i]) != ""
		st.append({"f": _keys(sh["front"]), "q": q, "u": int(sh.get("unlock_matches", 0)), "z": z})
	return st


static func _sim_settle(st: Array, m: int) -> int:
	var changed := true
	while changed:
		changed = false
		for s: Dictionary in st:
			if int(s["u"]) <= m:
				var f: Array = s["f"]
				if f[0] != "" and f[0] == f[1] and f[1] == f[2]:
					s["f"] = ["", "", ""]
					s["z"] = [false, false, false]
					m += 1
					changed = true
		for s: Dictionary in st:
			var f2: Array = s["f"]
			var q: Array = s["q"]
			if f2[0] == "" and f2[1] == "" and f2[2] == "" and not q.is_empty():
				s["f"] = (q[0] as Array).duplicate()
				s["z"] = [false, false, false]
				q.remove_at(0)
				changed = true
	return m


static func _sim_won(st: Array) -> bool:
	for s: Dictionary in st:
		var f: Array = s["f"]
		if f[0] != "" or f[1] != "" or f[2] != "" or not (s["q"] as Array).is_empty():
			return false
	return true


static func _sim_key(st: Array, m: int) -> String:
	var parts := PackedStringArray([str(m)])
	for s: Dictionary in st:
		var f: Array = (s["f"] as Array).duplicate()
		f.sort()
		var piece := ",".join(PackedStringArray(f))
		var z: Array = s.get("z", [])
		if z.has(true):
			piece += "#%d" % z.count(true)
		for layer: Array in s["q"]:
			var l2 := layer.duplicate()
			l2.sort()
			piece += "/" + ",".join(PackedStringArray(l2))
		parts.append(piece)
	return "|".join(parts)


## Steps ordered best-first.
static func _sim_moves(st: Array, m: int) -> Array:
	var res: Array = []
	for i in st.size():
		var a: Dictionary = st[i]
		if int(a["u"]) > m:
			continue
		var af: Array = a["f"]
		var az: Array = a.get("z", [false, false, false])
		var a_empty := af.count("")
		for j in 3:
			var t: String = af[j]
			if t == "" or bool(az[j]):
				continue
			if ItemCatalog.is_cheat_tool(t):
				for k in st.size():
					var d: Dictionary = st[k]
					if int(d["u"]) > m:
						continue
					var df: Array = d["f"]
					var dz: Array = d.get("z", [false, false, false])
					for l in 3:
						if bool(dz[l]) or (k == i and l == j):
							continue
						var rc := ItemCatalog.recipe(t, String(df[l]))
						if not rc.is_empty():
							var psc := 500 + 200 * df.count(rc[3]) + 100 * af.count(rc[2])
							res.append([psc, 1, i, j, k, l])
			for k in st.size():
				if k == i:
					continue
				var b: Dictionary = st[k]
				if int(b["u"]) > m:
					continue
				var bf: Array = b["f"]
				if not bf.has(""):
					continue
				var cnt := bf.count(t)
				var sc := 0
				if cnt == 2:
					sc += 1000
				sc += cnt * 100
				if a_empty == 2 and not (a["q"] as Array).is_empty():
					sc += 60
				if af.count(t) >= 2:
					sc -= 150
				if bf.count("") == 3:
					sc -= 30
				var bz: Array = b.get("z", [])
				if bz.has(true) and cnt == 0:
					sc -= 400   # dropping a stranger next to frozen goods blocks that row
				res.append([sc, 0, i, j, k, -1])
	res.sort_custom(func(x: Array, y: Array) -> bool: return int(x[0]) > int(y[0]))
	if not res.is_empty() and int(res[0][0]) >= 1000:
		return [res[0]]
	return res


static func _sim_apply(st: Array, m: int, mv: Array) -> Array:
	var ns: Array = st.duplicate(true)
	var a: Dictionary = ns[int(mv[2])]
	var b: Dictionary = ns[int(mv[4])]
	if int(mv[1]) == 1:
		var rc := ItemCatalog.recipe(String(a["f"][int(mv[3])]), String(b["f"][int(mv[5])]))
		a["f"][int(mv[3])] = rc[2]
		b["f"][int(mv[5])] = rc[3]
	else:
		var t: String = a["f"][int(mv[3])]
		a["f"][int(mv[3])] = ""
		var bf: Array = b["f"]
		bf[bf.find("")] = t
	var nm := _sim_settle(ns, m)
	return [ns, nm]


## Depth-first search with memo + budget (iterative, so deep levels can't overflow the
## script stack). Returns {"ok": bool, "moves": Array, "nodes": int}.
static func solve_state(state: Array, matches: int, budget: int) -> Dictionary:
	var st: Array = state.duplicate(true)
	var m := _sim_settle(st, matches)
	var seen := {}
	var nodes := 0
	var stack: Array = []
	var path: Array = []
	if _sim_won(st):
		return {"ok": true, "moves": [], "nodes": 0}
	seen[_sim_key(st, m)] = true
	stack.append([st, m, _sim_moves(st, m), 0])
	while not stack.is_empty():
		var frame: Array = stack[stack.size() - 1]
		var steps: Array = frame[2]
		var idx: int = frame[3]
		if idx >= steps.size():
			stack.pop_back()
			if not path.is_empty():
				path.pop_back()
			continue
		frame[3] = idx + 1
		var mv: Array = steps[idx]
		var r: Array = _sim_apply(frame[0], int(frame[1]), mv)
		var ns: Array = r[0]
		var nm: int = r[1]
		if _sim_won(ns):
			path.append(mv)
			return {"ok": true, "moves": path, "nodes": nodes}
		var key := _sim_key(ns, nm)
		if seen.has(key):
			continue
		seen[key] = true
		nodes += 1
		if nodes > budget:
			return {"ok": false, "moves": [], "nodes": nodes}
		path.append(mv)
		stack.append([ns, nm, _sim_moves(ns, nm), 0])
	return {"ok": false, "moves": [], "nodes": nodes}
