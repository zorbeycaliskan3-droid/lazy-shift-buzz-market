## Fridge lock (lock_type = "fridge"): a glass-door cooler drawn over a two-row group
## of shelf bays (top and bottom row, 3 slots each). A vertical handle sits on the
## handle_side ("left" by default); "N matches to unlock" is printed on the frosted glass.
##
## On unlock the glass door slides horizontally AWAY from the handle (handle on the left
## -> the door slides right) and stays visibly parked at the side. While open, soft
## cold mist drifts out of the cabinet.
## The cabinet frame is always drawn. The overlay lives in the Board with a small
## relative z_index, so the popups on the top CanvasLayer always cover it.
##
## Art: res://assets/ui/fridge_interior.png is the cabinet body (drawn by the Board
## under the goods, see draw_interior) and res://assets/ui/fridge_door.png is the
## sliding glass door (drawn here, over the goods). The door's frame is opaque and its
## glass is drawn see-through so the frozen goods show. With the handle on the right
## the door art is mirrored. Without the PNGs everything is drawn in code.
class_name FridgeOverlay
extends Control

const INTERIOR_PATH := "res://assets/ui/fridge_interior.png"
const DOOR_PATH := "res://assets/ui/fridge_door.png"
## The interior PNG is drawn in 4 horizontal slices (cap, upper compartment, lower
## compartment, vent): source y in px -> fraction of the fridge height.
const SRC_Y := [0.0, 170.0, 600.0, 1000.0, 1255.0]
const DST_Y := [0.0, 0.07, 0.48, 0.89, 1.0]
## Where the goods stand in each compartment (fractions of the fridge size):
## [x0, x1, top, floor]
const ROW_AREAS := [[0.1, 0.9, 0.10, 0.447], [0.1, 0.9, 0.49, 0.83]]
## The door's opaque frame in fridge_door.png (px); the rest is glass.
const DOOR_FRAME := Rect2(76.0, 70.0, 984.0, 766.0)
const GLASS_ALPHA := 0.55

static var _tex_cache: Dictionary = {}


static func art(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _tex_cache[path]


static func has_art() -> bool:
	return art(INTERIOR_PATH) != null and art(DOOR_PATH) != null


## Draws the cabinet body into rect on any CanvasItem (the Board calls this).
static func draw_interior(ci: CanvasItem, rect: Rect2) -> void:
	var tex := art(INTERIOR_PATH)
	if tex == null:
		return
	var tw := tex.get_size().x
	for k in 4:
		var src := Rect2(0, SRC_Y[k], tw, SRC_Y[k + 1] - SRC_Y[k])
		var y0 := rect.position.y + rect.size.y * float(DST_Y[k])
		var y1 := rect.position.y + rect.size.y * float(DST_Y[k + 1])
		ci.draw_texture_rect_region(tex, Rect2(rect.position.x, y0, rect.size.x, y1 - y0), src)


## Where row 0 (top) or row 1 (bottom) of the fridge holds its goods, relative to the
## fridge rect of size sz. The bottom edge is the line the goods stand on.
static func row_area(sz: Vector2, row: int) -> Rect2:
	var a: Array = ROW_AREAS[clampi(row, 0, 1)]
	return Rect2(sz.x * float(a[0]), sz.y * float(a[2]), sz.x * (float(a[1]) - float(a[0])), sz.y * (float(a[3]) - float(a[2])))


## The glass-door opening of the cabinet art (the door covers exactly this).
static func window_of(sz: Vector2) -> Rect2:
	return Rect2(sz.x * 0.058, sz.y * float(DST_Y[1]), sz.x * 0.889, sz.y * (float(DST_Y[3]) - float(DST_Y[1])))

const FRAME := Color("#c7ced6")
const FRAME_DARK := Color("#7c8792")
const PARKED_STRIP := 0.11   ## part of the door width still visible when fully open
const MIST_INTERVAL := 0.32
const MAX_MIST := 14

var remaining: int = 2
var handle_side: String = "left"
var door_open: float = 0.0:
	set(v):
		door_open = clampf(v, 0.0, 1.0)
		queue_redraw()
var is_open: bool = false
var _mist_timer: float = 0.0
var _mist_layer: Control


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_as_relative = true
	resized.connect(queue_redraw)
	_mist_layer = Control.new()
	_mist_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mist_layer.show_behind_parent = false
	add_child(_mist_layer)


func set_remaining(n: int) -> void:
	remaining = maxi(n, 0)
	queue_redraw()
	if is_inside_tree() and not is_open:
		pivot_offset = size / 2.0
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector2(1.03, 1.03), 0.08)
		tw.tween_property(self, "scale", Vector2.ONE, 0.12)


## Slides the door open (away from the handle) and starts the cold mist.
func open() -> Tween:
	is_open = true
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.08)
	tw.tween_property(self, "door_open", 1.0, 0.7)
	return tw


func frame_width() -> float:
	return clampf(size.x * 0.025, 5.0, 10.0)


func inner_rect() -> Rect2:
	if has_art():
		return window_of(size)
	var f := frame_width()
	return Rect2(Vector2(f, f), size - Vector2(f, f) * 2.0)


func door_rect() -> Rect2:
	var inner := inner_rect()
	var dir := 1.0 if handle_side == "left" else -1.0
	var travel := inner.size.x * (1.0 - PARKED_STRIP)
	return Rect2(inner.position + Vector2(dir * travel * door_open, 0), inner.size)


func mist_count() -> int:
	return _mist_layer.get_child_count() if _mist_layer else 0


func _process(delta: float) -> void:
	if not is_open or door_open < 0.3:
		return
	_mist_timer -= delta
	if _mist_timer <= 0.0 and _mist_layer.get_child_count() < MAX_MIST:
		_mist_timer = MIST_INTERVAL * randf_range(0.7, 1.3)
		_spawn_mist()


func _spawn_mist() -> void:
	var inner := inner_rect()
	var p := MistPuff.new()
	p.radius = randf_range(10.0, 22.0) * clampf(size.x / 340.0, 0.6, 1.4)
	var from_bottom := randf() < 0.6
	var start := Vector2(randf_range(inner.position.x + 10.0, inner.end.x - 10.0),
		inner.end.y - randf_range(4.0, 26.0) if from_bottom else inner.position.y + randf_range(inner.size.y * 0.35, inner.size.y * 0.55))
	p.position = start
	p.modulate.a = 0.0
	_mist_layer.add_child(p)
	var drift := Vector2(randf_range(-40.0, 40.0), randf_range(18.0, 46.0))
	var life := randf_range(2.0, 3.2)
	var tw := p.create_tween().set_parallel(true)
	tw.tween_property(p, "position", start + drift, life).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(p, "scale", Vector2.ONE * randf_range(1.6, 2.3), life)
	tw.tween_property(p, "modulate:a", randf_range(0.45, 0.7), life * 0.3)
	tw.chain().tween_property(p, "modulate:a", 0.0, life * 0.7)
	tw.chain().tween_callback(p.queue_free)


func _draw() -> void:
	if has_art():
		_draw_art()
	else:
		_draw_procedural()


## Draws part `sub` (source px) of tex, where the whole `src` maps onto `dst`, clipped
## to `clip`.
func _blit(tex: Texture2D, src: Rect2, dst: Rect2, sub: Rect2, clip: Rect2, col: Color) -> void:
	var k := dst.size / src.size
	var d := Rect2(dst.position + (sub.position - src.position) * k, sub.size * k)
	var vis := d.intersection(clip)
	if vis.size.x < 0.5 or vis.size.y < 0.5:
		return
	var s2 := Rect2(src.position + (vis.position - dst.position) / k, vis.size / k)
	draw_texture_rect_region(tex, vis, s2, col)


func _draw_art() -> void:
	var win := inner_rect()
	var tex := art(DOOR_PATH)
	var ts := tex.get_size()
	var full := Rect2(Vector2.ZERO, ts)
	# chilly blue light spilling from the cabinet
	draw_rect(win, Color(0.7, 0.88, 1.0, 0.08))
	# work in "handle on the left" space; mirror for a right handle
	var mirrored := handle_side != "left"
	if mirrored:
		draw_set_transform(Vector2(size.x, 0), 0.0, Vector2(-1, 1))
	var mwin := win
	if mirrored:
		mwin.position.x = size.x - win.end.x
	var travel := mwin.size.x * (1.0 - PARKED_STRIP)
	var door := Rect2(mwin.position + Vector2(travel * door_open, 0), mwin.size)
	var f := DOOR_FRAME
	var opaque := Color.WHITE
	var glass := Color(1, 1, 1, GLASS_ALPHA)
	# glass (see-through), then the four opaque frame bars
	_blit(tex, full, door, f, mwin, glass)
	_blit(tex, full, door, Rect2(0, 0, ts.x, f.position.y), mwin, opaque)
	_blit(tex, full, door, Rect2(0, f.end.y, ts.x, ts.y - f.end.y), mwin, opaque)
	_blit(tex, full, door, Rect2(0, f.position.y, f.position.x, f.size.y), mwin, opaque)
	_blit(tex, full, door, Rect2(f.end.x, f.position.y, ts.x - f.end.x, f.size.y), mwin, opaque)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# lock text on the frosted glass
	if door_open < 0.12:
		var font := ThemeDB.fallback_font
		var fs := int(clampf(size.y * 0.06, 16.0, 30.0))
		var txt := "%d match%s to unlock" % [remaining, "" if remaining == 1 else "es"]
		var ty := win.position.y + win.size.y * 0.9
		var al := 1.0 - door_open / 0.12
		draw_string_outline(font, Vector2(win.position.x, ty), txt, HORIZONTAL_ALIGNMENT_CENTER, win.size.x, fs, 8, Color(0.15, 0.25, 0.35, 0.8 * al))
		draw_string(font, Vector2(win.position.x, ty), txt, HORIZONTAL_ALIGNMENT_CENTER, win.size.x, fs, Color(1, 1, 1, al))


func _draw_procedural() -> void:
	var w := size.x
	var h := size.y
	var f := frame_width()
	var inner := inner_rect()
	# chilly blue light spilling from the cabinet
	draw_rect(inner, Color(0.7, 0.88, 1.0, 0.10))
	# the glass door, clipped to the cabinet opening
	var door := door_rect()
	var vis := door.intersection(inner)
	if vis.size.x > 1.0:
		var glass := StyleBoxFlat.new()
		glass.bg_color = Color(0.82, 0.93, 1.0, 0.30 if door_open > 0.5 else 0.26)
		glass.border_color = Color("#aab6c1")
		glass.set_border_width_all(4)
		draw_style_box(glass, vis)
		# frost along the bottom and the edges of the glass
		for k in 6:
			var t := float(k) / 6.0
			var band_h := vis.size.y * 0.06
			draw_rect(Rect2(vis.position.x, vis.end.y - band_h * float(k + 1), vis.size.x, band_h), Color(1, 1, 1, 0.16 * (1.0 - t)))
		draw_rect(Rect2(vis.position.x, vis.position.y, vis.size.x, vis.size.y * 0.05), Color(1, 1, 1, 0.16))
		# diagonal shine streaks
		var sx := door.position.x + door.size.x * 0.12
		for k2 in 2:
			var x0 := sx + float(k2) * door.size.x * 0.09
			var a := Vector2(x0, door.position.y + door.size.y * 0.06)
			var b := Vector2(x0 + door.size.x * 0.22, door.position.y + door.size.y * 0.06)
			var c2 := Vector2(x0 - door.size.x * 0.12, door.position.y + door.size.y * 0.55)
			var d := Vector2(x0 - door.size.x * 0.22, door.position.y + door.size.y * 0.55)
			var pts := PackedVector2Array([a, b, c2, d])
			var clipped := Geometry2D.intersect_polygons(pts, PackedVector2Array([vis.position, Vector2(vis.end.x, vis.position.y), vis.end, Vector2(vis.position.x, vis.end.y)]))
			for poly: PackedVector2Array in clipped:
				draw_colored_polygon(poly, Color(1, 1, 1, 0.12 if k2 == 0 else 0.07))
		# vertical handle on the handle side of the door
		var hx := door.position.x + (door.size.x * 0.07 if handle_side == "left" else door.size.x * 0.93)
		if hx > inner.position.x and hx < inner.end.x:
			var handle := Rect2(hx - 5.0, door.position.y + door.size.y * 0.32, 10.0, door.size.y * 0.36)
			var hs := StyleBoxFlat.new()
			hs.bg_color = Color("#e3e8ec")
			hs.border_color = FRAME_DARK
			hs.set_border_width_all(2)
			hs.set_corner_radius_all(5)
			draw_style_box(hs, handle)
			draw_line(handle.position + Vector2(3, 4), handle.position + Vector2(3, handle.size.y - 4), Color(1, 1, 1, 0.8), 2.0)
		# lock text on the frosted glass
		if door_open < 0.12:
			var font := ThemeDB.fallback_font
			var fs := int(clampf(h * 0.06, 16.0, 30.0))
			var txt := "%d match%s to unlock" % [remaining, "" if remaining == 1 else "es"]
			var ty := door.position.y + door.size.y * 0.9
			var al := 1.0 - door_open / 0.12
			draw_string_outline(font, Vector2(door.position.x, ty), txt, HORIZONTAL_ALIGNMENT_CENTER, door.size.x, fs, 8, Color(0.15, 0.25, 0.35, 0.8 * al))
			draw_string(font, Vector2(door.position.x, ty), txt, HORIZONTAL_ALIGNMENT_CENTER, door.size.x, fs, Color(1, 1, 1, al))
	# cabinet frame (always visible)
	var fr := StyleBoxFlat.new()
	fr.draw_center = false
	fr.border_color = FRAME
	fr.set_border_width_all(int(f))
	fr.set_corner_radius_all(int(f * 1.2))
	fr.shadow_color = Color(0.1, 0.15, 0.2, 0.25)
	fr.shadow_size = 4
	draw_style_box(fr, Rect2(Vector2.ZERO, size))
	draw_rect(Rect2(Vector2.ZERO, size), FRAME_DARK, false, 2.0)
	draw_rect(inner, Color(FRAME_DARK, 0.7), false, 2.0)
	draw_line(Vector2(f * 0.5, 2), Vector2(w - f * 0.5, 2), Color(1, 1, 1, 0.6), 2.0)


## One soft puff of cold vapour.
class MistPuff extends Control:
	var radius: float = 16.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius, Color(0.92, 0.97, 1.0, 0.18))
		draw_circle(Vector2(radius * 0.35, -radius * 0.2), radius * 0.7, Color(1, 1, 1, 0.2))
		draw_circle(Vector2(-radius * 0.3, radius * 0.15), radius * 0.55, Color(0.95, 0.98, 1.0, 0.22))
