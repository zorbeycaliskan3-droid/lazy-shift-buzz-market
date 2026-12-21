## The Buzz-Market interior behind everything.
##
## Each zone has its own store-only picture (v15):
##   L1-5   produce_dairy  -> res://assets/ui/produce_dairy_level.png / .jpg / .jpeg
##   L6-10  snacks_drinks  -> res://assets/ui/snacks_drinks_level.*
##   L11-15 cold_storage   -> res://assets/ui/cold_storage_level.*
##   L16-20 backroom_vip   -> res://assets/ui/backroom_vip_level.*
## It is shown by a TextureRect (EXPAND_IGNORE_SIZE + STRETCH_KEEP_ASPECT_COVERED,
## linear + mipmaps) that is cover-fitted to the viewport and shifted so the picture's
## yellow-red-green stripe band sits where the HUD's store banner is (sign_y, set by
## main.gd). The zone pictures carry no "Buzz-Market" text, so main.gd draws the sign
## plate on the banner (see picture_has_sign()).
##
## If a zone picture is missing, res://assets/ui/bg_store.jpg (sign baked in) is the
## safe fallback; without that too, the code drawing below is used.
## Shelves, fridges, items and FX are separate nodes above this one, so they stay crisp.
extends Control

const BG_PATHS := ["res://assets/ui/bg_store.png", "res://assets/ui/bg_store.jpg"]
const ZONE_LEVEL_BG := "res://assets/ui/%s_level"
const ZONE_EXTS := [".png", ".jpg", ".jpeg"]
const SIGN_FRACTION := 0.186        ## bg_store: centre of the baked sign, 0..1 of the height
const ZONE_SIGN_FRACTION := 0.196   ## *_level pictures: centre of the stripe band

var sign_y: float = -1.0:
	set(v):
		sign_y = v
		_layout()
var _bg: Texture2D = null
var _store_bg: Texture2D = null
var _pic: TextureRect = null
var zone: String = "snacks_drinks"
var theme_id: String = "snacks_drinks"   ## "<zone>:picture" or "<zone>:store" (fallback)
var _img_rect := Rect2()   ## where the picture is drawn

const WALL_TOP := Color("#fbf0d9")
const WALL_BOTTOM := Color("#f3e2c0")
const FLOOR_CREAM := Color("#f4ecd8")
const FLOOR_SAGE := Color("#c9d8b6")
const STRIPES := [Color("#f9c74f"), Color("#e76f51"), Color("#7fb77e")]


static func find_background() -> Texture2D:
	for path: String in BG_PATHS:
		if ResourceLoader.exists(path):
			return load(path) as Texture2D
	return null


## The zone's own picture path, or "" if none of .png / .jpg / .jpeg exists.
static func zone_picture_path(z: String) -> String:
	for ext: String in ZONE_EXTS:
		var path: String = (ZONE_LEVEL_BG % z) + ext
		if ResourceLoader.exists(path):
			return path
	return ""


static func zone_picture(z: String) -> Texture2D:
	var path := zone_picture_path(z)
	return load(path) as Texture2D if path != "" else null


func has_picture() -> bool:
	return _bg != null


## True only for bg_store, whose "Buzz-Market" sign is painted in.
func picture_has_sign() -> bool:
	return _bg != null and _bg == _store_bg


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_store_bg = find_background()
	_pic = TextureRect.new()
	_pic.name = "ZonePicture"
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_pic)
	resized.connect(_layout)
	set_zone(zone)


## Picks the zone picture; bg_store (then the code drawing) if it is missing.
func set_zone(z: String) -> void:
	zone = z if LevelData.ZONES.has(z) else "snacks_drinks"
	var pic := zone_picture(zone)
	_bg = pic if pic != null else _store_bg
	theme_id = zone + (":picture" if pic != null else ":store")
	_layout()


## Cover-fits the picture, then lines its sign / stripe band up with the HUD banner.
func _layout() -> void:
	if _pic == null:
		return
	_pic.texture = _bg
	_pic.visible = _bg != null
	if _bg == null:
		_img_rect = Rect2()
	else:
		var ts := _bg.get_size()
		var k := maxf(size.x / ts.x, size.y / ts.y)
		var dsz := ts * k
		var off := (size - dsz) / 2.0
		if sign_y >= 0.0:
			var frac := SIGN_FRACTION if picture_has_sign() else ZONE_SIGN_FRACTION
			off.y = clampf(sign_y - ts.y * frac * k, size.y - dsz.y, 0.0)
		_img_rect = Rect2(off, dsz)
		_pic.position = off
		_pic.size = dsz
	queue_redraw()


func _draw() -> void:
	if _bg == null:
		_draw_code_backdrop()


func _draw_code_backdrop() -> void:
	var w := size.x
	var h := size.y
	var floor_y := h * 0.83
	# wall gradient
	var bands := 28
	for i in bands:
		var t := float(i) / float(bands - 1)
		draw_rect(Rect2(0, floor_y * float(i) / bands, w, floor_y / bands + 1.0), WALL_TOP.lerp(WALL_BOTTOM, t))
	# soft light rays fanning from the ceiling
	var apex := Vector2(w * 0.5, -h * 0.05)
	for k in 9:
		var x := w * (float(k) - 0.5) / 7.0
		draw_line(apex, Vector2(x, h * 0.3), Color(0.93, 0.62, 0.55, 0.12), 3.0)
	# accent stripes just under the ceiling
	var sy := h * 0.006
	for k2 in 3:
		draw_rect(Rect2(0, sy + float(k2) * 9.0, w, 6.0), Color(STRIPES[k2], 0.55))
	# blurred stock shelves on both sides (soft, low-contrast boxes)
	for side in 2:
		var x0 := 0.0 if side == 0 else w * 0.86
		var x1 := w * 0.14 if side == 0 else w
		var row := 0
		var y := h * 0.3
		while y < floor_y - 20.0:
			draw_rect(Rect2(x0, y, x1 - x0, 7), Color(0.75, 0.6, 0.45, 0.25))
			var x := x0 + 4.0
			var k3 := row * 11 + side * 5
			while x < x1 - 8.0:
				k3 += 1
				var bw := 22.0 + float((k3 * 37) % 18)
				var bh := 30.0 + float((k3 * 53) % 26)
				var hue := float((k3 * 97) % 360) / 360.0
				var box := Rect2(x, y - bh, minf(bw, x1 - x - 4.0), bh)
				# two passes = a cheap blur
				draw_rect(box.grow(3), Color.from_hsv(hue, 0.4, 0.95, 0.12))
				draw_rect(box, Color.from_hsv(hue, 0.45, 0.95, 0.28))
				x += bw + 6.0
			y += h * 0.1
			row += 1
	# far back wall shelves peeking above the gondola
	var yb := h * 0.235
	var xb := w * 0.16
	var kb := 3
	while xb < w * 0.84:
		kb += 1
		var bw2 := 26.0 + float((kb * 29) % 20)
		var bh2 := 20.0 + float((kb * 41) % 16)
		var hue2 := float((kb * 83) % 360) / 360.0
		draw_rect(Rect2(xb, yb - bh2, bw2, bh2), Color.from_hsv(hue2, 0.35, 0.95, 0.22))
		xb += bw2 + 8.0
	# skirting + checkerboard floor
	draw_rect(Rect2(0, floor_y - 8, w, 8), Color("#d9c3a0"))
	draw_rect(Rect2(0, floor_y, w, h - floor_y), FLOOR_CREAM)
	var tile := 46.0
	var yy := floor_y
	var r := 0
	while yy < h:
		var xx := -tile if r % 2 == 1 else 0.0
		while xx < w:
			draw_rect(Rect2(xx, yy, tile, tile), FLOOR_SAGE)
			xx += tile * 2.0
		yy += tile
		r += 1
	draw_rect(Rect2(0, floor_y, w, 12), Color(0.3, 0.25, 0.2, 0.08))
