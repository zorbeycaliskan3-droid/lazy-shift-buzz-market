## One product on a shelf. The product itself is a TextureRect child showing the PNG
## from res://assets/items/ (EXPAND_IGNORE_SIZE + STRETCH_KEEP_ASPECT_CENTERED, standing
## on the shelf). Items without a PNG fall back to the drawing in _draw_icon(). Shadow
## and glows are drawn under the sprite; ice, laser, hint ring, paint ring and sparkles
## are drawn by the "Fx" child above it. Plays its own small tweens (pop in, match
## pop, shake, lift, ball-tube flip, slide forward from the back row). Input: it only reports "I was
## pressed"; the BoardController decides what dragging / tapping means.
##
## Visual states:
##   selected      golden glow + lift
##   hint_on       pulsing yellow ring
##   laser_on      Barcode Scanner: a red laser line sweeps across the item until touched
##   broom_glow    Broom target mode: soft teal glow on items that can be swept
##   frozen        Fridge: translucent ice block; the item can't be moved out
##   paint_progress  Paint Cheat hold ring
class_name ItemNode
extends Control

signal pressed(item: ItemNode)
signal flip_requested(item: ItemNode)

const TILE_COLOR := Color("#fffaf0")
const MYSTERY_COLOR := Color("#9e9aa8")
## Back-row items are drawn darker so the front row pops out (3D depth).
const BACK_ROW_TINT := Color(0.62, 0.62, 0.68, 1.0)

static var _limited_texture: Texture2D = null
static var _limited_checked: bool = false

var item_id: String = ""
var mystery: bool = false
var is_preview: bool = false
var shelf: Node = null
var slot_index: int = -1
var selected: bool = false
var hint_on: bool = false
var laser_on: bool = false
var broom_glow: bool = false
var frozen: bool = false
var home_position: Vector2 = Vector2.ZERO
var paint_progress: float = 0.0   ## 0..1, draws the Paint Cheat ring while > 0

var _pulse: float = 0.0
var _time: float = 0.0
var sprite: TextureRect = null   ## the product PNG (hidden when there is none)
var fx: Control = null           ## draws ice / laser / hint / paint ring above the sprite
var _sprite_base: Vector2 = Vector2.ZERO


static func limited_texture() -> Texture2D:
	if not _limited_checked:
		_limited_checked = true
		if ResourceLoader.exists(ItemCatalog.LIMITED_TEXTURE_PATH):
			_limited_texture = load(ItemCatalog.LIMITED_TEXTURE_PATH) as Texture2D
	return _limited_texture


func setup(id: String, is_mystery: bool, preview: bool) -> void:
	item_id = id
	mystery = false   # the "?" mystery box was removed: back rows always show the real item
	is_preview = preview
	mouse_filter = Control.MOUSE_FILTER_IGNORE if preview else Control.MOUSE_FILTER_STOP
	_time = randf() * 10.0
	_ensure_children()
	_apply_sprite()
	_redraw()


func _ready() -> void:
	pivot_offset = size / 2.0
	_ensure_children()
	_apply_sprite()
	resized.connect(_on_resized)


func _on_resized() -> void:
	pivot_offset = size / 2.0
	_layout_sprite()
	_redraw()


func _redraw() -> void:
	queue_redraw()
	if fx:
		fx.queue_redraw()


func _ensure_children() -> void:
	if sprite != null:
		return
	sprite = TextureRect.new()
	sprite.name = "Sprite"
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# smooth downscaling of the high-res PNG (mipmaps are generated on import)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(sprite)
	fx = ItemFx.new()
	fx.name = "Fx"
	fx.host = self
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fx)


## Shows the PNG for item_id (ball_tube:1 is the same PNG turned 180 degrees).
func _apply_sprite() -> void:
	if sprite == null:
		return
	var tex: Texture2D = null if mystery else ItemCatalog.sprite_texture(item_id)
	sprite.texture = tex
	sprite.visible = tex != null
	sprite.rotation = PI if ItemCatalog.orientation(item_id) == 1 and ItemCatalog.is_flippable(item_id) else 0.0
	_layout_sprite()


func has_sprite() -> bool:
	return sprite != null and sprite.visible


## Fits the sprite into the slot keeping its aspect, standing on the shelf deck.
func _layout_sprite() -> void:
	if fx:
		fx.position = Vector2.ZERO
		fx.size = size
	if sprite == null or sprite.texture == null:
		return
	var ts := sprite.texture.get_size()
	var box := Vector2(size.x * 0.92, size.y * (0.9 if is_limited() else 0.98))
	var k := minf(box.x / maxf(ts.x, 1.0), box.y / maxf(ts.y, 1.0))
	var dsz := ts * k
	_sprite_base = Vector2((size.x - dsz.x) / 2.0, size.y * 0.995 - dsz.y)
	if is_limited():
		_sprite_base.y = (size.y - dsz.y) / 2.0 - size.y * 0.02
	sprite.position = _sprite_base
	sprite.size = dsz
	sprite.pivot_offset = dsz / 2.0


func _gui_input(event: InputEvent) -> void:
	if is_preview:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			pressed.emit(self)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			# desktop convenience: right-click flips a ball tube
			flip_requested.emit(self)
			accept_event()


func is_limited() -> bool:
	return ItemCatalog.base_id(item_id) == ItemCatalog.LIMITED


func _process(delta: float) -> void:
	_time += delta
	if hint_on or selected or paint_progress > 0.0 or laser_on or broom_glow or (is_limited() and not mystery):
		_pulse += delta
		_redraw()
	if is_limited() and has_sprite():
		sprite.position.y = _sprite_base.y + sin(_time * 2.2) * minf(size.x, size.y) * 0.012


# ---------------------------------------------------------------- states

func set_selected(value: bool) -> void:
	selected = value
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2.ONE * (1.08 if value else 1.0), 0.15)
	tw.parallel().tween_property(self, "position:y", home_position.y - (size.y * 0.08 if value else 0.0), 0.15)
	_redraw()


func set_hint(value: bool) -> void:
	hint_on = value
	_pulse = 0.0
	_redraw()


func set_laser(value: bool) -> void:
	laser_on = value
	_redraw()


func set_broom_glow(value: bool) -> void:
	broom_glow = value
	_redraw()


func set_frozen(value: bool) -> void:
	frozen = value
	_redraw()


# ---------------------------------------------------------------- tweens

func pop_in(from_scale: float = 0.4) -> void:
	scale = Vector2.ONE * from_scale
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2.ONE, 0.22)


func snap_in() -> void:
	scale = Vector2.ONE * 1.18
	var tw := create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2.ONE, 0.35)


## Back row -> front row: slides forward from behind, grows and brightens.
func slide_in(from_offset: Vector2, from_scale: float) -> void:
	var target := position
	position = target + from_offset
	scale = Vector2.ONE * from_scale
	modulate = BACK_ROW_TINT
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position", target, 0.34)
	tw.tween_property(self, "scale", Vector2.ONE, 0.34)
	tw.tween_property(self, "modulate", Color.WHITE, 0.34)


func match_pop() -> void:
	var tw := create_tween().set_trans(Tween.TRANS_BACK)
	tw.tween_property(self, "scale", Vector2.ONE * 1.28, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2.ZERO, 0.16).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "modulate:a", 0.0, 0.16)


func shake() -> void:
	var base := position
	var tw := create_tween()
	for i in 4:
		var dx := 7.0 if i % 2 == 0 else -7.0
		tw.tween_property(self, "position", base + Vector2(dx, 0), 0.04)
	tw.tween_property(self, "position", base, 0.04)


func spin_shuffle() -> void:
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "scale", Vector2(0.0, 1.0), 0.14)
	tw.tween_property(self, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Turns the ball tube 180 degrees with a tween, then swaps to the flipped id. The PNG
## of "ball_tube:1" is ball_tube.png rotated by PI, so the end pose matches exactly.
func play_flip(new_id: String) -> void:
	if has_sprite():
		var target := sprite.rotation + PI
		var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(sprite, "rotation", target, 0.28)
		tw.parallel().tween_property(self, "scale", Vector2.ONE * 1.15, 0.14)
		tw.chain().tween_callback(func() -> void:
			item_id = new_id
			_apply_sprite()
			_redraw())
		tw.tween_property(self, "scale", Vector2.ONE, 0.12)
		return
	var tw2 := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw2.tween_property(self, "rotation", PI, 0.26)
	tw2.parallel().tween_property(self, "scale", Vector2.ONE * 1.15, 0.13)
	tw2.chain().tween_callback(func() -> void:
		item_id = new_id
		rotation = 0.0
		_redraw())
	tw2.tween_property(self, "scale", Vector2.ONE, 0.12)


## Small "something's off" wiggle (used on the odd tube in a mismatched trio).
func wobble() -> void:
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	for i in 3:
		tw.tween_property(self, "rotation", 0.18, 0.07)
		tw.tween_property(self, "rotation", -0.18, 0.07)
	tw.tween_property(self, "rotation", 0.0, 0.06)


func bounce() -> void:
	var tw := create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	scale = Vector2(1.2, 0.8)
	tw.tween_property(self, "scale", Vector2.ONE, 0.45)


func splash() -> void:
	scale = Vector2.ONE * 1.35
	modulate = Color(1.6, 0.7, 0.7)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2.ONE, 0.5)
	tw.tween_property(self, "modulate", Color.WHITE, 0.4)


## Tween back to where the item came from (used for invalid drops).
func return_home(global_target: Vector2) -> Tween:
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "global_position", global_target, 0.22)
	tw.parallel().tween_property(self, "scale", Vector2.ONE, 0.22)
	return tw


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	var s: float = minf(size.x, size.y)
	if s <= 2.0:
		return
	var rect := Rect2(Vector2.ZERO, size).grow(-s * 0.04)
	var info: Dictionary = ItemCatalog.get_item(item_id)
	var col: Color = info["color"]
	var c := size / 2.0
	var r := s * 0.41

	# soft contact shadow on the shelf
	if not is_preview:
		draw_colored_polygon(_ellipse(Vector2(c.x, size.y * 0.95), s * 0.36, s * 0.06), Color(0.05, 0.08, 0.12, 0.28))

	if broom_glow:
		# clear teal ring on every item the Broom can take
		var ga := 0.55 + 0.25 * sin(_pulse * 5.0)
		draw_circle(c, s * 0.52, Color(0.2, 0.85, 0.78, ga * 0.4))
		draw_arc(c, s * 0.5, 0.0, TAU, 48, Color("#00897b", ga + 0.2), maxf(4.0, s * 0.06), true)

	if selected:
		var glow := StyleBoxFlat.new()
		glow.bg_color = Color(1.0, 0.85, 0.3, 0.22)
		glow.border_color = Color("#ffb300")
		glow.set_border_width_all(int(maxf(3.0, s * 0.05)))
		glow.set_corner_radius_all(int(s * 0.22))
		draw_style_box(glow, rect)

	# the product: the PNG child draws it; without a PNG, draw it in code
	if mystery:
		_draw_mystery(c, r * 0.9)
	elif not has_sprite():
		if is_limited():
			_draw_icon("limited_bag", c, s * 0.36, col)
		else:
			_draw_icon(String(info["icon_code"]), c + Vector2(0, s * 0.02), r, col, ItemCatalog.orientation(item_id))


## Everything drawn ABOVE the product sprite (called from the Fx child's _draw).
func _draw_fx(ci: CanvasItem) -> void:
	var s: float = minf(size.x, size.y)
	if s <= 2.0:
		return
	var rect := Rect2(Vector2.ZERO, size).grow(-s * 0.04)
	var c := size / 2.0
	if is_limited() and not mystery and not is_preview:
		_draw_sparkles(ci, c, s)
	if selected and ItemCatalog.is_flippable(item_id) and not mystery:
		_draw_flip_icon(ci, s)

	if frozen:
		_draw_ice(ci, rect, s)

	if hint_on:
		var a := 0.55 + 0.45 * sin(_pulse * 7.0)
		var ring := StyleBoxFlat.new()
		ring.draw_center = false
		ring.border_color = Color(1.0, 0.78, 0.1, a)
		ring.set_border_width_all(int(maxf(4.0, s * 0.07)))
		ring.set_corner_radius_all(int(s * 0.2))
		ci.draw_style_box(ring, rect.grow(s * 0.03))

	if laser_on:
		_draw_laser(ci, rect, s)

	if paint_progress > 0.0:
		var pr := s * 0.62
		ci.draw_arc(c, pr, 0.0, TAU, 48, Color(1, 1, 1, 0.85), s * 0.11, true)
		ci.draw_arc(c, pr, -PI / 2.0, -PI / 2.0 + TAU * clampf(paint_progress, 0.0, 1.0), 48, Color("#e53935"), s * 0.08, true)
		ci.draw_arc(c, pr + s * 0.055, 0.0, TAU, 48, Color(0.5, 0.1, 0.1, 0.5), 2.0, true)


## Golden sparkle particles twinkling around the Limited Edition bag.
func _draw_sparkles(ci: CanvasItem, c: Vector2, s: float) -> void:
	for k2 in 6:
		var ph := _time * 1.3 + float(k2) * 1.047
		var life := fmod(ph, 1.0)
		var a := float(k2) * 2.39996 + floorf(ph) * 1.7
		var rad := s * (0.3 + 0.16 * fmod(float(k2) * 0.37 + floorf(ph) * 0.29, 1.0))
		var p := c + Vector2(cos(a), sin(a) * 0.9) * rad + Vector2(0, -life * s * 0.08)
		var sz := s * 0.06 * sin(life * PI)
		_star(ci, p, sz, Color(1.0, 0.86, 0.35, 0.95 * sin(life * PI)))


func _star(ci: CanvasItem, p: Vector2, sz: float, colr: Color) -> void:
	if sz <= 0.3:
		return
	var pts := PackedVector2Array()
	for i in 8:
		var a := TAU * float(i) / 8.0
		var rr := sz if i % 2 == 0 else sz * 0.28
		pts.append(p + Vector2(cos(a), sin(a)) * rr)
	ci.draw_colored_polygon(pts, colr)
	ci.draw_circle(p, sz * 0.22, Color(1, 1, 1, colr.a))


## Translucent ice block over a frozen fridge item.
func _draw_ice(ci: CanvasItem, rect: Rect2, s: float) -> void:
	var ice := StyleBoxFlat.new()
	ice.bg_color = Color(0.78, 0.92, 1.0, 0.42)
	ice.border_color = Color(0.92, 0.98, 1.0, 0.9)
	ice.set_border_width_all(int(maxf(2.0, s * 0.03)))
	ice.set_corner_radius_all(int(s * 0.14))
	var r := rect.grow(-s * 0.03)
	ci.draw_style_box(ice, r)
	# frosty highlights + cracks
	ci.draw_line(r.position + Vector2(r.size.x * 0.12, r.size.y * 0.5), r.position + Vector2(r.size.x * 0.42, r.size.y * 0.12), Color(1, 1, 1, 0.75), maxf(2.0, s * 0.03))
	ci.draw_line(r.position + Vector2(r.size.x * 0.18, r.size.y * 0.72), r.position + Vector2(r.size.x * 0.34, r.size.y * 0.52), Color(1, 1, 1, 0.55), maxf(1.5, s * 0.02))
	ci.draw_line(r.end - Vector2(r.size.x * 0.12, r.size.y * 0.2), r.end - Vector2(r.size.x * 0.3, r.size.y * 0.42), Color(1, 1, 1, 0.5), maxf(1.5, s * 0.02))
	for k in 5:
		var fp := r.position + Vector2(r.size.x * (0.15 + 0.17 * float(k)), r.size.y * (0.08 + 0.05 * float(k % 2)))
		ci.draw_circle(fp, s * 0.02, Color(1, 1, 1, 0.8))


## Barcode Scanner highlight: red scanner brackets and a sweeping laser line.
func _draw_laser(ci: CanvasItem, rect: Rect2, s: float) -> void:
	var red := Color(1.0, 0.12, 0.1)
	var r := rect.grow(s * 0.02)
	var bl := s * 0.16
	var bw := maxf(3.0, s * 0.035)
	for corner: Array in [[r.position, 1, 1], [Vector2(r.end.x, r.position.y), -1, 1], [Vector2(r.position.x, r.end.y), 1, -1], [r.end, -1, -1]]:
		var p: Vector2 = corner[0]
		ci.draw_line(p, p + Vector2(bl * float(corner[1]), 0), red, bw)
		ci.draw_line(p, p + Vector2(0, bl * float(corner[2])), red, bw)
	var t := 0.5 + 0.5 * sin(_pulse * 4.2)
	var y := r.position.y + r.size.y * (0.08 + 0.84 * t)
	ci.draw_rect(Rect2(r.position.x, y - s * 0.07, r.size.x, s * 0.14), Color(1.0, 0.1, 0.05, 0.16))
	ci.draw_rect(Rect2(r.position.x, y - s * 0.03, r.size.x, s * 0.06), Color(1.0, 0.15, 0.1, 0.3))
	ci.draw_line(Vector2(r.position.x - s * 0.04, y), Vector2(r.end.x + s * 0.04, y), Color(1.0, 0.2, 0.15, 0.95), maxf(2.5, s * 0.025))
	ci.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(1.0, 0.85, 0.85, 0.9), maxf(1.0, s * 0.008))


func _draw_flip_icon(ci: CanvasItem, s: float) -> void:
	var c := Vector2(size.x - s * 0.17, s * 0.17)
	var r := s * 0.12
	ci.draw_circle(c, r * 1.45, Color("#ffb300"))
	ci.draw_arc(c, r * 0.8, 0.3, TAU - 0.9, 18, Color.WHITE, maxf(2.0, s * 0.035), true)
	var tip := c + Vector2(cos(0.3), sin(0.3)) * r * 0.8
	ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-r * 0.5, 0), tip + Vector2(r * 0.5, 0), tip + Vector2(0, -r * 0.6)]), Color.WHITE)


func _draw_mystery(c: Vector2, r: float) -> void:
	# a wrapped parcel with a big question mark
	var box := Rect2(c - Vector2(r, r * 0.9), Vector2(r * 2.0, r * 1.9))
	var sb := StyleBoxFlat.new()
	sb.bg_color = MYSTERY_COLOR
	sb.set_corner_radius_all(int(r * 0.25))
	sb.border_color = MYSTERY_COLOR.darkened(0.35)
	sb.set_border_width_all(3)
	draw_style_box(sb, box)
	draw_rect(Rect2(c.x - r * 0.12, box.position.y, r * 0.24, box.size.y), Color("#c9b8e8"))
	draw_rect(Rect2(box.position.x, c.y - r * 0.12, box.size.x, r * 0.24), Color("#c9b8e8"))
	var font := ThemeDB.fallback_font
	draw_string(font, c + Vector2(-r, r * 0.42), "?", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 1.3), Color("#4a3f5c"))


static func _ellipse(center: Vector2, rx: float, ry: float, n: int = 28) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func _poly(pts: PackedVector2Array, fill: Color, outline: Color, width: float) -> void:
	draw_colored_polygon(pts, fill)
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, outline, width, true)


func _draw_icon(code: String, c: Vector2, r: float, col: Color, orient: int = 0) -> void:
	var dark := col.darkened(0.45)
	var w := maxf(2.0, r * 0.09)
	match code:
		"apple":
			var body := PackedVector2Array()
			for i in 40:
				var a := TAU * float(i) / 40.0
				var rr := r * (0.92 + 0.10 * cos(2.0 * a))
				var dip := r * 0.22 * maxf(0.0, -sin(a)) * pow(absf(cos(a)), 6.0)
				body.append(c + Vector2(cos(a) * rr, sin(a) * rr * 0.95 + dip + r * 0.1))
			_poly(body, col, dark, w)
			draw_line(c + Vector2(0, -r * 0.7), c + Vector2(r * 0.15, -r * 1.05), Color("#6d4c41"), w * 1.6)
			_poly(PackedVector2Array([c + Vector2(r * 0.12, -r * 0.85), c + Vector2(r * 0.6, -r * 1.1), c + Vector2(r * 0.35, -r * 0.7)]), Color("#43a047"), Color("#1b5e20"), w * 0.7)
			draw_circle(c + Vector2(-r * 0.42, -r * 0.2), r * 0.16, Color(1, 1, 1, 0.55))
		"milk":
			var body2 := PackedVector2Array([c + Vector2(-r * 0.62, -r * 0.35), c + Vector2(r * 0.62, -r * 0.35), c + Vector2(r * 0.62, r * 1.0), c + Vector2(-r * 0.62, r * 1.0)])
			_poly(body2, Color.WHITE, Color("#1e4e79"), w)
			_poly(PackedVector2Array([c + Vector2(-r * 0.62, -r * 0.35), c + Vector2(0, -r * 0.95), c + Vector2(r * 0.62, -r * 0.35)]), col, Color("#1e4e79"), w)
			draw_rect(Rect2(c + Vector2(-r * 0.18, -r * 1.12), Vector2(r * 0.36, r * 0.22)), col)
			draw_rect(Rect2(c + Vector2(-r * 0.62, r * 0.05), Vector2(r * 1.24, r * 0.4)), col)
			draw_circle(c + Vector2(0, r * 0.25), r * 0.13, Color.WHITE)
		"cheese":
			var top := PackedVector2Array([c + Vector2(-r * 1.0, -r * 0.05), c + Vector2(r * 0.55, -r * 0.75), c + Vector2(r * 1.0, -r * 0.05)])
			_poly(top, col.lightened(0.35), dark, w)
			var front := PackedVector2Array([c + Vector2(-r * 1.0, -r * 0.05), c + Vector2(r * 1.0, -r * 0.05), c + Vector2(r * 1.0, r * 0.75), c + Vector2(-r * 1.0, r * 0.75)])
			_poly(front, col, dark, w)
			draw_circle(c + Vector2(-r * 0.45, r * 0.32), r * 0.17, col.darkened(0.25))
			draw_circle(c + Vector2(r * 0.2, r * 0.18), r * 0.11, col.darkened(0.25))
			draw_circle(c + Vector2(r * 0.6, r * 0.5), r * 0.13, col.darkened(0.25))
			draw_circle(c + Vector2(r * 0.25, -r * 0.3), r * 0.1, col.darkened(0.15))
		"soda":
			var can := StyleBoxFlat.new()
			can.bg_color = col
			can.set_corner_radius_all(int(r * 0.25))
			can.border_color = dark
			can.set_border_width_all(int(w))
			draw_style_box(can, Rect2(c + Vector2(-r * 0.6, -r * 0.95), Vector2(r * 1.2, r * 1.95)))
			draw_rect(Rect2(c + Vector2(-r * 0.5, -r * 1.05), Vector2(r * 1.0, r * 0.18)), Color("#cfd8dc"))
			var wave := PackedVector2Array()
			for i in 13:
				var t := float(i) / 12.0
				wave.append(c + Vector2(-r * 0.6 + t * r * 1.2, r * 0.05 + sin(t * TAU) * r * 0.14))
			draw_polyline(wave, Color.WHITE, r * 0.2, true)
			draw_rect(Rect2(c + Vector2(-r * 0.42, -r * 0.75), Vector2(r * 0.14, r * 1.4)), Color(1, 1, 1, 0.35))
		"donut":
			draw_circle(c, r * 1.0, Color("#d7a15c"))
			draw_arc(c, r * 1.0, 0, TAU, 40, Color("#8d5a24"), w, true)
			var icing := PackedVector2Array()
			for i in 36:
				var a := TAU * float(i) / 36.0
				var rr := r * (0.82 + 0.06 * sin(a * 7.0))
				icing.append(c + Vector2(cos(a), sin(a)) * rr)
			draw_colored_polygon(icing, col)
			draw_circle(c, r * 0.32, Color("#f3e3c3"))
			draw_arc(c, r * 0.32, 0, TAU, 24, Color("#8d5a24"), w, true)
			var sprinkle_cols := [Color("#fff176"), Color("#4fc3f7"), Color.WHITE, Color("#81c784")]
			for i in 8:
				var a2 := TAU * float(i) / 8.0 + 0.3
				var p := c + Vector2(cos(a2), sin(a2)) * r * 0.58
				var d := Vector2(cos(a2 + 1.2), sin(a2 + 1.2)) * r * 0.1
				draw_line(p - d, p + d, sprinkle_cols[i % 4], w * 1.1)
		"carrot":
			var body3 := PackedVector2Array([c + Vector2(-r * 0.5, -r * 0.5), c + Vector2(r * 0.5, -r * 0.5), c + Vector2(r * 0.05, r * 1.05), c + Vector2(-r * 0.05, r * 1.05)])
			_poly(body3, col, dark, w)
			for i in 3:
				var y := -r * 0.2 + float(i) * r * 0.35
				draw_line(c + Vector2(-r * 0.3 + i * r * 0.06, y), c + Vector2(-r * 0.05, y + r * 0.05), dark, w * 0.8)
			for dx: float in [-0.3, 0.0, 0.3]:
				_poly(PackedVector2Array([c + Vector2(r * dx - r * 0.12, -r * 0.5), c + Vector2(r * dx * 2.0, -r * 1.1), c + Vector2(r * dx + r * 0.12, -r * 0.5)]), Color("#43a047"), Color("#1b5e20"), w * 0.7)
		"fish":
			var body4 := _ellipse(c + Vector2(-r * 0.15, 0), r * 0.75, r * 0.45)
			_poly(PackedVector2Array([c + Vector2(r * 0.45, 0), c + Vector2(r * 1.05, -r * 0.5), c + Vector2(r * 1.05, r * 0.5)]), col.darkened(0.15), dark, w)
			_poly(body4, col, dark, w)
			draw_circle(c + Vector2(-r * 0.5, -r * 0.08), r * 0.12, Color.WHITE)
			draw_circle(c + Vector2(-r * 0.5, -r * 0.08), r * 0.06, Color.BLACK)
			draw_arc(c + Vector2(-r * 0.1, 0), r * 0.3, -1.0, 1.0, 10, col.lightened(0.4), w)
			draw_arc(c + Vector2(r * 0.15, 0), r * 0.3, -1.0, 1.0, 10, col.lightened(0.4), w)
		"grape":
			draw_line(c + Vector2(0, -r * 0.75), c + Vector2(r * 0.15, -r * 1.05), Color("#6d4c41"), w * 1.5)
			_poly(PackedVector2Array([c + Vector2(r * 0.05, -r * 0.8), c + Vector2(r * 0.65, -r * 1.0), c + Vector2(r * 0.4, -r * 0.6)]), Color("#66bb6a"), Color("#1b5e20"), w * 0.7)
			for p2: Array in [[-0.5, -0.45], [0.0, -0.45], [0.5, -0.45], [-0.25, 0.0], [0.25, 0.0], [-0.25, 0.42], [0.25, 0.42], [0.0, 0.8]]:
				var pc := c + Vector2(float(p2[0]), float(p2[1])) * r
				draw_circle(pc, r * 0.3, col)
				draw_arc(pc, r * 0.3, 0, TAU, 20, dark, w * 0.8, true)
				draw_circle(pc + Vector2(-r * 0.09, -r * 0.09), r * 0.08, Color(1, 1, 1, 0.5))
		"cupcake":
			var wrap := PackedVector2Array([c + Vector2(-r * 0.75, r * 0.05), c + Vector2(r * 0.75, r * 0.05), c + Vector2(r * 0.5, r * 1.0), c + Vector2(-r * 0.5, r * 1.0)])
			_poly(wrap, col, dark, w)
			for i in 4:
				var x := -r * 0.45 + float(i) * r * 0.3
				draw_line(c + Vector2(x * 1.25, r * 0.1), c + Vector2(x, r * 0.95), dark, w * 0.7)
			var frost := Color("#f8bbd0")
			draw_circle(c + Vector2(-r * 0.45, -r * 0.05), r * 0.38, frost)
			draw_circle(c + Vector2(r * 0.45, -r * 0.05), r * 0.38, frost)
			draw_circle(c + Vector2(0, -r * 0.3), r * 0.5, frost)
			draw_arc(c + Vector2(0, -r * 0.3), r * 0.5, PI * 1.05, PI * 1.95, 16, Color("#c2185b"), w * 0.8)
			draw_circle(c + Vector2(0, -r * 0.88), r * 0.2, Color("#d32f2f"))
		"lime":
			draw_circle(c, r * 0.95, col.darkened(0.2))
			draw_circle(c, r * 0.8, Color("#dcedc8"))
			draw_circle(c, r * 0.7, col.lightened(0.2))
			for i in 8:
				var a3 := TAU * float(i) / 8.0
				draw_line(c, c + Vector2(cos(a3), sin(a3)) * r * 0.7, Color("#f1f8e9"), w)
			draw_arc(c, r * 0.95, 0, TAU, 40, dark, w, true)
		"teapot":
			_poly(PackedVector2Array([c + Vector2(r * 0.55, r * 0.1), c + Vector2(r * 1.1, -r * 0.45), c + Vector2(r * 1.15, -r * 0.3), c + Vector2(r * 0.7, r * 0.45)]), col, dark, w)
			draw_arc(c + Vector2(-r * 0.75, r * 0.1), r * 0.35, PI * 0.5, PI * 1.5, 16, dark, w * 2.2)
			var body5 := _ellipse(c + Vector2(0, r * 0.15), r * 0.8, r * 0.65)
			_poly(body5, col, dark, w)
			_poly(_ellipse(c + Vector2(0, -r * 0.5), r * 0.4, r * 0.14), col.lightened(0.2), dark, w * 0.8)
			draw_circle(c + Vector2(0, -r * 0.7), r * 0.12, col.lightened(0.3))
			draw_arc(c + Vector2(0, r * 0.15), r * 0.55, PI * 0.15, PI * 0.85, 16, Color("#ffcc80"), w * 1.3)
		"book":
			draw_rect(Rect2(c + Vector2(-r * 0.6, -r * 0.85), Vector2(r * 1.35, r * 1.8)), Color("#fafafa"))
			var cover := StyleBoxFlat.new()
			cover.bg_color = col
			cover.set_corner_radius_all(int(r * 0.1))
			cover.border_color = dark
			cover.set_border_width_all(int(w))
			draw_style_box(cover, Rect2(c + Vector2(-r * 0.75, -r * 0.95), Vector2(r * 1.35, r * 1.8)))
			draw_rect(Rect2(c + Vector2(-r * 0.75, -r * 0.95), Vector2(r * 0.25, r * 1.8)), col.darkened(0.3))
			draw_rect(Rect2(c + Vector2(-r * 0.3, -r * 0.4), Vector2(r * 0.75, r * 0.14)), Color("#ffd54f"))
			draw_rect(Rect2(c + Vector2(-r * 0.3, -r * 0.15), Vector2(r * 0.5, r * 0.1)), Color("#ffd54f"))
		"paint_jar", "jar_empty":
			var glass := Color(0.85, 0.93, 1.0, 0.55)
			var outline := Color("#546e7a")
			var body := Rect2(c + Vector2(-r * 0.7, -r * 0.6), Vector2(r * 1.4, r * 1.6))
			var jar := StyleBoxFlat.new()
			jar.bg_color = glass
			jar.set_corner_radius_all(int(r * 0.3))
			jar.border_color = outline
			jar.set_border_width_all(int(w))
			draw_style_box(jar, body)
			if code == "paint_jar":
				var paint := StyleBoxFlat.new()
				paint.bg_color = col
				paint.corner_radius_bottom_left = int(r * 0.28)
				paint.corner_radius_bottom_right = int(r * 0.28)
				draw_style_box(paint, Rect2(body.position + Vector2(w, r * 0.35), Vector2(body.size.x - w * 2.0, body.size.y - r * 0.35 - w)))
				draw_circle(c + Vector2(r * 0.72, -r * 0.35), r * 0.12, col)
				draw_line(c + Vector2(r * 0.72, -r * 0.6), c + Vector2(r * 0.72, -r * 0.35), col, r * 0.14)
				# little "PAINT" label band
				draw_rect(Rect2(body.position + Vector2(r * 0.15, r * 0.75), Vector2(body.size.x - r * 0.3, r * 0.32)), Color.WHITE)
				draw_rect(Rect2(body.position + Vector2(r * 0.3, r * 0.84), Vector2(r * 0.25, r * 0.14)), col)
				draw_rect(Rect2(body.position + Vector2(r * 0.65, r * 0.84), Vector2(r * 0.45, r * 0.14)), col)
			draw_rect(Rect2(body.position + Vector2(r * 0.18, r * 0.15), Vector2(r * 0.14, body.size.y - r * 0.4)), Color(1, 1, 1, 0.7))
			var lid := StyleBoxFlat.new()
			lid.bg_color = Color("#b0bec5")
			lid.set_corner_radius_all(int(r * 0.12))
			lid.border_color = outline
			lid.set_border_width_all(int(w * 0.8))
			draw_style_box(lid, Rect2(c + Vector2(-r * 0.78, -r * 0.95), Vector2(r * 1.56, r * 0.4)))
		"ball_tube":
			var tube := StyleBoxFlat.new()
			tube.bg_color = Color(0.88, 0.94, 1.0, 0.6)
			tube.set_corner_radius_all(int(r * 0.45))
			tube.border_color = col.darkened(0.2)
			tube.set_border_width_all(int(w))
			draw_style_box(tube, Rect2(c + Vector2(-r * 0.48, -r * 1.05), Vector2(r * 0.96, r * 2.1)))
			var colors := [Color("#e53935"), Color("#fdd835"), Color("#fafafa")]
			if orient == 1:
				colors.reverse()
			for i in 3:
				var bc := c + Vector2(0, -r * 0.65 + float(i) * r * 0.65)
				draw_circle(bc, r * 0.32, colors[i])
				draw_arc(bc, r * 0.32, 0, TAU, 20, Color(0, 0, 0, 0.45), maxf(1.5, w * 0.6), true)
				draw_circle(bc + Vector2(-r * 0.1, -r * 0.1), r * 0.09, Color(1, 1, 1, 0.75))
			draw_rect(Rect2(c + Vector2(-r * 0.62, -r * 1.12), Vector2(r * 1.24, r * 0.16)), col)
			draw_rect(Rect2(c + Vector2(-r * 0.62, r * 0.96), Vector2(r * 1.24, r * 0.16)), col)
		"juice":
			var bottle := StyleBoxFlat.new()
			bottle.bg_color = col
			bottle.set_corner_radius_all(int(r * 0.3))
			bottle.border_color = dark
			bottle.set_border_width_all(int(w))
			draw_style_box(bottle, Rect2(c + Vector2(-r * 0.55, -r * 0.45), Vector2(r * 1.1, r * 1.5)))
			_poly(PackedVector2Array([c + Vector2(-r * 0.55, -r * 0.35), c + Vector2(-r * 0.25, -r * 0.8), c + Vector2(r * 0.25, -r * 0.8), c + Vector2(r * 0.55, -r * 0.35)]), col, dark, w)
			draw_rect(Rect2(c + Vector2(-r * 0.27, -r * 1.08), Vector2(r * 0.54, r * 0.3)), Color("#ef6c00"))
			draw_rect(Rect2(c + Vector2(-r * 0.55, -r * 0.05), Vector2(r * 1.1, r * 0.62)), Color("#fff8e1"))
			draw_circle(c + Vector2(0, r * 0.26), r * 0.22, Color("#fb8c00"))
			draw_circle(c + Vector2(r * 0.07, r * 0.05), r * 0.07, Color("#43a047"))
			draw_rect(Rect2(c + Vector2(-r * 0.42, -r * 0.35), Vector2(r * 0.12, r * 1.2)), Color(1, 1, 1, 0.4))
		"limited_bag":
			# drawn fallback for the Limited Edition tote (used if the sprite is missing)
			var bag := StyleBoxFlat.new()
			bag.bg_color = col
			bag.set_corner_radius_all(int(r * 0.2))
			bag.border_color = dark
			bag.set_border_width_all(int(w))
			draw_style_box(bag, Rect2(c + Vector2(-r * 0.95, -r * 0.3), Vector2(r * 1.9, r * 1.3)))
			draw_arc(c + Vector2(0, -r * 0.3), r * 0.5, PI, TAU, 20, dark, w * 2.2, true)
			draw_rect(Rect2(c + Vector2(-r * 0.95, -r * 0.05), Vector2(r * 1.9, r * 0.2)), col.darkened(0.15))
			draw_rect(Rect2(c + Vector2(-r * 0.18, -r * 0.08), Vector2(r * 0.36, r * 0.26)), Color("#cfd8dc"))
		_:
			draw_circle(c, r, col)


## Draws the effects layer above the product sprite.
class ItemFx extends Control:
	var host: Node = null

	func _draw() -> void:
		if host:
			host._draw_fx(self)
