## One 3-slot bay of the gondola rack. Holds its own state (front row, back-layer queue,
## lock, frozen slots). The bay art (back panel, deck, lip with price tags) comes from
## res://assets/ui/shelf_bay_single.png and is drawn by the Board; the Board also tells
## each bay where its slots stand (slot_area). The bay itself draws the empty-slot
## markers, the hint glow and the red "+N" badge for back layers still waiting, and
## holds the darker, smaller back-row items standing behind the front row. Without the
## PNG it falls back to drawing a grey metal bay in code.
##
## Locks are drawn by the Board (one overlay per lock group, see ShutterOverlay /
## FridgeOverlay). Fridge bays use an icy interior; the items that START inside a
## fridge are frozen: they can't be moved out, but matching goods can be brought in.
class_name ShelfUnit
extends Control

signal item_pressed(item: ItemNode)
signal item_flip_requested(item: ItemNode)
signal shelf_pressed(shelf: ShelfUnit, local_pos: Vector2)

const ITEM_SCENE := preload("res://scenes/item_node.tscn")

const PANEL_TOP := Color("#9aa4af")
const PANEL_BOTTOM := Color("#7f8a96")
const DECK := Color("#d9dee3")
const LIP := Color("#c3cad1")
const LIP_DARK := Color("#7c8792")
const FRIDGE_TOP := Color("#cfe9f7")
const FRIDGE_BOTTOM := Color("#a9d3ea")
const TAG_COLORS := [Color("#ff8a65"), Color("#81c784"), Color("#ffd54f")]

var index: int = 0
var front: Array = ["", "", ""]   ## item ids, "" = empty
var queue: Array = []             ## Array of 3-slot Arrays (back layers)
var frozen: Array = [false, false, false]
var unlock_matches: int = 0
var lock_type: String = ""        ## "", "shutter" or "fridge"
var lock_group: String = ""
var handle_side: String = "left"
var locked: bool = false
var lock_remaining: int = 0
var hint_slot: int = -1
var laser_front: Array = [false, false, false]   ## Barcode Scanner marks (front row)
var laser_back: Array = [false, false, false]    ## ... and on the first back layer

## Set by the Board from the gondola / fridge art: where the slots stand (local
## coordinates; bottom edge = where the goods stand). Empty = default geometry.
var slot_area: Rect2 = Rect2()
var art_lip: float = -1.0     ## lip height of the art (badge placement), -1 = default
var art_deck: float = -1.0
var draw_bay: bool = true     ## false when the Board draws the bay art behind us

var item_nodes: Array = [null, null, null]
var preview_nodes: Array = []
var _pulse: float = 0.0


func setup(data: Dictionary, shelf_index: int) -> void:
	index = shelf_index
	front = (data["front"] as Array).duplicate()
	queue = (data["queue"] as Array).duplicate(true)
	unlock_matches = int(data.get("unlock_matches", 0))
	lock_type = String(data.get("lock_type", "shutter" if unlock_matches > 0 else ""))
	if unlock_matches <= 0 and lock_type != "fridge":
		lock_type = ""
	lock_group = String(data.get("group", "s%d" % shelf_index))
	handle_side = String(data.get("handle_side", "left"))
	locked = unlock_matches > 0
	lock_remaining = unlock_matches
	frozen = [false, false, false]
	if lock_type == "fridge":
		for i in 3:
			frozen[i] = String(front[i]) != ""
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_on_resized)
	refresh()


func is_fridge() -> bool:
	return lock_type == "fridge"


func _on_resized() -> void:
	_layout_nodes()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			shelf_pressed.emit(self, mb.position)
			accept_event()


func _process(delta: float) -> void:
	if hint_slot >= 0:
		_pulse += delta
		queue_redraw()


# ---------------------------------------------------------------- state helpers

func is_front_empty() -> bool:
	return front[0] == "" and front[1] == "" and front[2] == ""


func is_empty() -> bool:
	return is_front_empty() and queue.is_empty()


func has_empty_slot() -> bool:
	return front.has("")


func has_frozen() -> bool:
	return frozen.has(true)


func is_frozen(i: int) -> bool:
	return i >= 0 and i < 3 and bool(frozen[i])


func front_match_id() -> String:
	if front[0] != "" and front[0] == front[1] and front[1] == front[2]:
		return String(front[0])
	return ""


## If the front row holds 3 ball tubes that are NOT all the same way up, returns the
## slot of the odd one out (the tube the player should flip). Otherwise -1.
func mismatched_tube_slot() -> int:
	for id in front:
		if not ItemCatalog.is_flippable(String(id)):
			return -1
	if front[0] == front[1] and front[1] == front[2]:
		return -1
	for i in 3:
		var others: Array = []
		for k in 3:
			if k != i:
				others.append(front[k])
		if others[0] == others[1] and front[i] != others[0]:
			return i
	return 0


func item_count() -> int:
	var n := 0
	for id: String in front:
		if id != "":
			n += 1
	for layer: Array in queue:
		for id: String in layer:
			if id != "":
				n += 1
	return n


## Pulls the next back layer forward. Mystery items are revealed as they arrive.
func slide_forward() -> void:
	if queue.is_empty():
		return
	var layer: Array = queue.pop_front()
	for i in 3:
		front[i] = LevelData.strip_mystery(String(layer[i]))
		frozen[i] = false
	laser_front = laser_back.duplicate()
	laser_back = [false, false, false]
	refresh("slide")


func has_laser() -> bool:
	return laser_front.has(true) or laser_back.has(true)


func clear_lasers() -> void:
	laser_front = [false, false, false]
	laser_back = [false, false, false]
	for it in item_nodes:
		if it:
			(it as ItemNode).set_laser(false)
	for p in preview_nodes:
		(p as ItemNode).set_laser(false)


# ---------------------------------------------------------------- geometry

func lip_height() -> float:
	if art_lip >= 0.0:
		return art_lip
	return clampf(size.y * 0.12, 12.0, 26.0)


func deck_height() -> float:
	if art_deck >= 0.0:
		return art_deck
	return clampf(size.y * 0.1, 10.0, 22.0)


## The strip the three slots stand in; its bottom edge is the line the goods stand on.
func slots_area() -> Rect2:
	if slot_area.size.x > 1.0:
		return slot_area
	var bottom := size.y - lip_height() - deck_height() * 0.3
	var top := size.y * 0.08
	return Rect2(0, top, size.x, bottom - top)


func slot_size() -> float:
	var a := slots_area()
	return minf(a.size.x / 3.0 * 0.9, a.size.y * 0.94)


func slot_rect(i: int) -> Rect2:
	var a := slots_area()
	var s := slot_size()
	var cx := a.position.x + a.size.x * (float(i) + 0.5) / 3.0
	var bottom := a.end.y
	return Rect2(Vector2(cx - s / 2.0, bottom - s), Vector2(s, s))


## Where the first back-layer item stands: a little behind, up and to the side.
func preview_rect(i: int) -> Rect2:
	var r := slot_rect(i)
	var ps := r.size.x * 0.86
	var c := r.get_center() + Vector2(r.size.x * 0.13, -r.size.y * 0.12)
	return Rect2(c - Vector2(ps, ps) / 2.0, Vector2(ps, ps))


## The empty slot closest to a point (local coordinates), or -1.
func nearest_empty_slot(local_pos: Vector2) -> int:
	var best := -1
	var best_d := INF
	for i in 3:
		if front[i] == "":
			var d := absf(slot_rect(i).get_center().x - local_pos.x)
			if d < best_d:
				best_d = d
				best = i
	return best


# ---------------------------------------------------------------- visuals

## Rebuilds the item nodes from state. anim: "", "slide", "shuffle", or "place:<slot>".
func refresh(anim: String = "") -> void:
	for i in 3:
		if String(front[i]) == "":
			frozen[i] = false
			laser_front[i] = false
	for n in item_nodes:
		if n != null and is_instance_valid(n) and not (n as ItemNode).top_level:
			(n as ItemNode).queue_free()
	for n in preview_nodes:
		if is_instance_valid(n):
			(n as Node).queue_free()
	item_nodes = [null, null, null]
	preview_nodes = []

	if not queue.is_empty():
		var layer: Array = queue[0]
		for i in 3:
			var raw := String(layer[i])
			if raw == "":
				laser_back[i] = false
				continue
			var p: ItemNode = ITEM_SCENE.instantiate()
			p.setup(LevelData.strip_mystery(raw), false, true)
			p.modulate = ItemNode.BACK_ROW_TINT
			p.laser_on = bool(laser_back[i])
			add_child(p)
			p.set_meta("slot", i)
			preview_nodes.append(p)
	else:
		laser_back = [false, false, false]

	for i in 3:
		if front[i] == "":
			continue
		var n: ItemNode = ITEM_SCENE.instantiate()
		n.setup(String(front[i]), false, false)
		n.shelf = self
		n.slot_index = i
		n.frozen = bool(frozen[i])
		n.laser_on = bool(laser_front[i])
		if locked:
			n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		n.pressed.connect(_on_item_pressed)
		n.flip_requested.connect(func(it: ItemNode) -> void: item_flip_requested.emit(it))
		add_child(n)
		item_nodes[i] = n

	_layout_nodes()

	if anim == "slide":
		for i in 3:
			var it: ItemNode = item_nodes[i]
			if it:
				var pr := preview_rect(i)
				it.slide_in(pr.position - slot_rect(i).position, 0.86)
		for p in preview_nodes:
			(p as ItemNode).pop_in(0.2)
	elif anim == "shuffle":
		for it in item_nodes:
			if it:
				(it as ItemNode).spin_shuffle()
	elif anim.begins_with("place:"):
		var si := int(anim.substr(6))
		if item_nodes[si]:
			(item_nodes[si] as ItemNode).snap_in()
	queue_redraw()


func _layout_nodes() -> void:
	for i in 3:
		var it = item_nodes[i]
		if it != null and is_instance_valid(it) and not (it as ItemNode).top_level:
			var r := slot_rect(i)
			(it as ItemNode).position = r.position
			(it as ItemNode).size = r.size
			(it as ItemNode).home_position = r.position
	for p in preview_nodes:
		var pr := preview_rect(int((p as Node).get_meta("slot")))
		(p as ItemNode).position = pr.position
		(p as ItemNode).size = pr.size


func _on_item_pressed(item: ItemNode) -> void:
	item_pressed.emit(item)


func play_match() -> void:
	for it in item_nodes:
		if it:
			(it as ItemNode).match_pop()


func set_hint_slot(i: int) -> void:
	hint_slot = i
	_pulse = 0.0
	queue_redraw()


func set_lock_remaining(n: int) -> void:
	lock_remaining = maxi(n, 0)


func unlock() -> void:
	locked = false
	lock_remaining = 0
	for it in item_nodes:
		if it:
			(it as ItemNode).mouse_filter = Control.MOUSE_FILTER_STOP
			(it as ItemNode).pop_in(0.85)


func shake() -> void:
	var base := position
	var tw := create_tween()
	for i in 4:
		tw.tween_property(self, "position", base + Vector2(6.0 if i % 2 == 0 else -6.0, 0), 0.04)
	tw.tween_property(self, "position", base, 0.04)


func _draw() -> void:
	var w := size.x
	var h := size.y
	if draw_bay:
		_draw_bay_procedural()
	# empty-slot markers + hint
	for i in 3:
		if front[i] == "":
			var r := slot_rect(i)
			var base := Rect2(r.position.x + r.size.x * 0.15, r.end.y - r.size.y * 0.1, r.size.x * 0.7, r.size.y * 0.12)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.2, 0.25, 0.3, 0.12)
			sb.set_corner_radius_all(int(base.size.y * 0.5))
			draw_style_box(sb, base)
		if i == hint_slot:
			var a := 0.5 + 0.5 * sin(_pulse * 7.0)
			var hr := StyleBoxFlat.new()
			hr.bg_color = Color(1.0, 0.85, 0.3, 0.25 * a + 0.1)
			hr.border_color = Color(1.0, 0.7, 0.0, a)
			hr.set_border_width_all(4)
			hr.set_corner_radius_all(int(slot_size() * 0.18))
			draw_style_box(hr, slot_rect(i).grow(-2))
	_draw_badge(w, h)


## Fallback when shelf_bay_single.png is missing: a grey metal bay drawn in code.
func _draw_bay_procedural() -> void:
	var w := size.x
	var h := size.y
	var lip_h := lip_height()
	var deck_h := deck_height()
	var fridge := is_fridge()
	# back panel with a soft vertical gradient
	var top_c := FRIDGE_TOP if fridge else PANEL_TOP
	var bot_c := FRIDGE_BOTTOM if fridge else PANEL_BOTTOM
	var bands := 10
	var panel_h := h - lip_h
	for k in bands:
		var t := float(k) / float(bands - 1)
		draw_rect(Rect2(0, panel_h * float(k) / bands, w, panel_h / bands + 1.0), top_c.lerp(bot_c, t))
	# shadow under the shelf above
	draw_rect(Rect2(0, 0, w, h * 0.05), Color(0, 0, 0, 0.12))
	# panel seams between the 3 slots
	for i in [1, 2]:
		var x := w * float(i) / 3.0
		draw_line(Vector2(x, 0), Vector2(x, panel_h - deck_h), Color(0, 0, 0, 0.08), 2.0)
		draw_line(Vector2(x + 2, 0), Vector2(x + 2, panel_h - deck_h), Color(1, 1, 1, 0.08), 1.0)
	if fridge:
		for k2 in 4:
			draw_rect(Rect2(0, panel_h - deck_h - float(k2 + 1) * 6.0, w, 6.0), Color(1, 1, 1, 0.08))
	# shelf deck (the surface the goods stand on), slight perspective
	var deck_y := h - lip_h - deck_h
	var deck := PackedVector2Array([Vector2(w * 0.03, deck_y), Vector2(w * 0.97, deck_y), Vector2(w, deck_y + deck_h), Vector2(0, deck_y + deck_h)])
	draw_colored_polygon(deck, Color(0.86, 0.95, 1.0, 0.55) if fridge else DECK)
	draw_line(Vector2(w * 0.03, deck_y), Vector2(w * 0.97, deck_y), Color(1, 1, 1, 0.5), 1.5)

	# shelf lip (front edge)
	var lip := Rect2(0, h - lip_h, w, lip_h)
	var ls := StyleBoxFlat.new()
	ls.bg_color = Color(0.85, 0.94, 1.0, 0.85) if fridge else LIP
	ls.border_color = LIP_DARK
	ls.border_width_bottom = 2
	ls.border_width_top = 1
	ls.set_corner_radius_all(3)
	draw_style_box(ls, lip)
	draw_line(lip.position + Vector2(4, 3), lip.position + Vector2(w - 4, 3), Color(1, 1, 1, 0.7), 2.0)
	# colourful price-tag stickers under each slot
	for i in 3:
		var cx := w * (float(i) + 0.5) / 3.0
		var tw := clampf(w * 0.09, 18.0, 34.0)
		var th := lip_h * 0.52
		var tag := Rect2(Vector2(cx - tw / 2.0, lip.position.y + lip_h * 0.28), Vector2(tw, th))
		draw_rect(tag, TAG_COLORS[i])
		draw_rect(tag, Color(0, 0, 0, 0.25), false, 1.0)
		draw_rect(Rect2(tag.position + Vector2(tw * 0.15, th * 0.3), Vector2(tw * 0.45, maxf(1.5, th * 0.14))), Color(0.2, 0.15, 0.1, 0.7))
		draw_rect(Rect2(tag.position + Vector2(tw * 0.15, th * 0.6), Vector2(tw * 0.65, maxf(1.5, th * 0.12))), Color(0.2, 0.15, 0.1, 0.5))



## Red "+N" badge: back layers still waiting.
func _draw_badge(w: float, h: float) -> void:
	if queue.size() > 0:
		var font := ThemeDB.fallback_font
		var fs := int(clampf(h * 0.1, 14.0, 22.0))
		var txt := "+%d" % queue.size()
		var bw := fs * 2.3
		var bh := fs * 1.45
		var badge := Rect2(Vector2(w - bw - w * 0.03, h * 0.05), Vector2(bw, bh))
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color("#e53935")
		bs.border_color = Color.WHITE
		bs.set_border_width_all(2)
		bs.set_corner_radius_all(int(bh * 0.5))
		bs.shadow_color = Color(0, 0, 0, 0.25)
		bs.shadow_size = 3
		bs.shadow_offset = Vector2(0, 2)
		draw_style_box(bs, badge)
		draw_string(font, badge.position + Vector2(0, bh * 0.5 + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_CENTER, bw, fs, Color.WHITE)
