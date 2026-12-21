## The Map tab: a vertical "Journey" (read from the bottom up). Lives in a
## ScrollContainer under the fixed "Journey" header.
##
##   - deep navy gradient backdrop with a faint repeating star pattern
##   - a thick glossy pipe down the middle: green up to the current level, slate after
##   - a zone medallion (zone_*.png) on the pipe at the start of each aisle, its title
##     above; locked zones are dimmed with a padlock badge
##       Produce & Dairy 1-5, Snacks & Drinks 6-10, Cold Storage 11-15, Backroom / VIP 16-20
##   - one glossy blue "Level N" pill per level across the pipe:
##       done = green check + stars, current = pulsing gold border + play arrow,
##       locked = dim blue-grey + padlock
## Tapping an unlocked pill emits level_pressed (a drag still scrolls).
class_name JourneyMap
extends Control

signal level_pressed(level: int)

const ZONES := [
	{"title": "Produce & Dairy", "tex": "res://assets/ui/zone_produce.png"},
	{"title": "Snacks & Drinks", "tex": "res://assets/ui/zone_snacks.png"},
	{"title": "Cold Storage", "tex": "res://assets/ui/zone_cold.png"},
	{"title": "Backroom / VIP", "tex": "res://assets/ui/zone_vip.png"},
]
const PER_ZONE := 5
## design units (720 wide)
const PAD_BOTTOM := 90.0
const PAD_TOP := 110.0
const MEDAL := 250.0
const TITLE_H := 46.0
const PILL_W := 430.0
const PILL_H := 82.0
const PILL_STEP := 122.0
const ZONE_GAP := 70.0
const TRACK_W := 34.0
const NAVY_TOP := Color("#0F286E")
const NAVY_BOTTOM := Color("#17368A")
const GREEN := Color("#2EE81A")
const SLATE := Color("#2C3F78")

var avatar_tex: Texture2D = null   ## kept for API compatibility (unused here)
var _t: float = 0.0
var _press_pos: Vector2 = Vector2.ZERO
var _pressing: bool = false
var _medals: Array = []            ## TextureRect per zone
var _overlay: Control              ## titles + padlocks above the medallions
static var _gray_mat: ShaderMaterial   ## desaturates locked medallions


static func gray_material() -> ShaderMaterial:
	if _gray_mat == null:
		var sh := Shader.new()
		sh.code = """shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float g = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(mix(c.rgb, vec3(g) * vec3(0.78, 0.82, 1.0), 0.8), c.a);
}"""
		_gray_mat = ShaderMaterial.new()
		_gray_mat.shader = sh
	return _gray_mat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for z in ZONES.size():
		var tr := TextureRect.new()
		var path := String(ZONES[z]["tex"])
		tr.texture = load(path) as Texture2D if ResourceLoader.exists(path) else null
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tr)
		_medals.append(tr)
	_overlay = JourneyOverlay.new()
	_overlay.host = self
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)
	custom_minimum_size = Vector2(720, map_height())
	resized.connect(_relayout)
	GameManager.progress_changed.connect(_relayout)
	_relayout()


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_t += delta
		queue_redraw()
		_overlay.queue_redraw()


func u() -> float:
	return maxf(size.x, 1.0) / 720.0


func zone_h() -> float:
	return TITLE_H + MEDAL + float(PER_ZONE) * PILL_STEP + ZONE_GAP


func map_height() -> float:
	return (PAD_BOTTOM + PAD_TOP + float(ZONES.size()) * zone_h()) * u()


func zone_of(level: int) -> int:
	return clampi((level - 1) / PER_ZONE, 0, ZONES.size() - 1)


func is_zone_open(z: int) -> bool:
	return GameManager.is_unlocked(z * PER_ZONE + 1)


## Centre of zone z's medallion.
func medal_center(z: int) -> Vector2:
	var k := u()
	var y := map_height() - (PAD_BOTTOM + float(z) * zone_h() + MEDAL * 0.5) * k
	return Vector2(size.x * 0.5, y)


func node_pos(level: int) -> Vector2:
	var z := zone_of(level)
	var j := (level - 1) % PER_ZONE
	var k := u()
	var mc := medal_center(z)
	return Vector2(size.x * 0.5, mc.y - (MEDAL * 0.5 + PILL_STEP * 0.62 + float(j) * PILL_STEP) * k)


func pill_rect(level: int) -> Rect2:
	var k := u()
	var c := node_pos(level)
	return Rect2(c - Vector2(PILL_W, PILL_H) * k / 2.0, Vector2(PILL_W, PILL_H) * k)


func level_at(p: Vector2) -> int:
	for n in range(1, LevelData.count() + 1):
		if pill_rect(n).grow(6.0).has_point(p):
			return n
	return -1


func _relayout() -> void:
	custom_minimum_size = Vector2(custom_minimum_size.x, map_height())
	var k := u()
	for z in _medals.size():
		var tr: TextureRect = _medals[z]
		var c := medal_center(z)
		tr.position = c - Vector2(MEDAL, MEDAL) * k / 2.0
		tr.size = Vector2(MEDAL, MEDAL) * k
		tr.modulate = Color.WHITE if is_zone_open(z) else Color(0.62, 0.64, 0.74, 1.0)
		tr.material = null if is_zone_open(z) else gray_material()
	_overlay.position = Vector2.ZERO
	_overlay.size = size
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_pressing = true
			_press_pos = mb.position
		elif _pressing:
			_pressing = false
			if mb.position.distance_to(_press_pos) < 14.0:
				var n := level_at(mb.position)
				if n > 0 and GameManager.is_unlocked(n):
					level_pressed.emit(n)
				elif n > 0:
					AudioManager.play("invalid")


# =================================================================== drawing

func _draw() -> void:
	var k := u()
	# navy gradient
	var bands := 24
	for i in bands:
		var t := float(i) / float(bands - 1)
		draw_rect(Rect2(0, size.y * float(i) / float(bands), size.x, size.y / float(bands) + 1.0), NAVY_TOP.lerp(NAVY_BOTTOM, t))
	# faint repeating stars
	var cell := 90.0 * k
	var rows := int(size.y / cell) + 1
	var cols := int(size.x / cell) + 1
	for r in rows:
		for c in cols:
			var p := Vector2((float(c) + (0.5 if r % 2 == 0 else 0.0)) * cell, (float(r) + 0.5) * cell)
			_star4(p, (7.0 + 4.0 * float((r * 7 + c * 3) % 3)) * k, Color(1, 1, 1, 0.06))
	_draw_track()
	for n in range(1, LevelData.count() + 1):
		_draw_pill(n)


## Thick glossy pipe from the first medallion to the last pill: green up to the
## current level, slate beyond.
func _draw_track() -> void:
	var k := u()
	var x := size.x * 0.5
	var bottom := medal_center(0).y
	var top := node_pos(LevelData.count()).y - 40.0 * k
	var cur := clampi(GameManager.unlocked_level, 1, LevelData.count())
	var split := node_pos(cur).y
	var w := TRACK_W * k
	_pipe(Rect2(x - w / 2.0, top, w, split - top), SLATE)
	_pipe(Rect2(x - w / 2.0, split, w, bottom - split), GREEN)


func _pipe(r: Rect2, col: Color) -> void:
	if r.size.y <= 0.0:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_color = col.darkened(0.6)
	sb.set_border_width_all(int(maxf(3.0, r.size.x * 0.12)))
	sb.set_corner_radius_all(int(r.size.x * 0.5))
	draw_style_box(sb, r)
	draw_rect(Rect2(r.position.x + r.size.x * 0.28, r.position.y + 6, r.size.x * 0.16, maxf(r.size.y - 12, 0.0)), Color(1, 1, 1, 0.35 if col == GREEN else 0.12))


func _draw_pill(n: int) -> void:
	var k := u()
	var r := pill_rect(n)
	var unlocked := GameManager.is_unlocked(n)
	var stars := GameManager.get_stars(n)
	var current := unlocked and n == clampi(GameManager.unlocked_level, 1, LevelData.count()) and stars == 0
	var rad := int(r.size.y * 0.5)
	# drop shadow + silver bevel
	var sh := StyleBoxFlat.new()
	sh.bg_color = Color(0, 0, 0, 0.35)
	sh.set_corner_radius_all(rad)
	draw_style_box(sh, Rect2(r.position + Vector2(0, 7 * k), r.size))
	var rim := StyleBoxFlat.new()
	rim.bg_color = Color("#e6ecf5") if unlocked else Color("#8d97ad")
	rim.set_corner_radius_all(rad)
	rim.border_color = Color("#0b1f55")
	rim.set_border_width_all(3)
	draw_style_box(rim, r)
	var body := r.grow(-5 * k)
	var top_c := Color("#1C6EFF") if unlocked else Color("#4a5a80")
	var bot_c := Color("#0D4FD6") if unlocked else Color("#36446a")
	var b1 := StyleBoxFlat.new()
	b1.bg_color = bot_c
	b1.set_corner_radius_all(int(body.size.y * 0.5))
	draw_style_box(b1, body)
	var b2 := StyleBoxFlat.new()
	b2.bg_color = top_c
	b2.set_corner_radius_all(int(body.size.y * 0.45))
	draw_style_box(b2, Rect2(body.position, Vector2(body.size.x, body.size.y * 0.58)))
	var gl := StyleBoxFlat.new()
	gl.bg_color = Color(1, 1, 1, 0.22)
	gl.set_corner_radius_all(int(body.size.y * 0.15))
	draw_style_box(gl, Rect2(body.position + Vector2(body.size.y * 0.4, body.size.y * 0.1), Vector2(body.size.x - body.size.y * 0.8, body.size.y * 0.2)))
	if current:
		var pulse := 0.5 + 0.5 * sin(_t * 5.0)
		var ring := StyleBoxFlat.new()
		ring.draw_center = false
		ring.border_color = Color(1.0, 0.8, 0.15, 0.6 + 0.4 * pulse)
		ring.set_border_width_all(int((4.0 + 3.0 * pulse) * k))
		ring.set_corner_radius_all(rad + 6)
		draw_style_box(ring, r.grow((5.0 + 4.0 * pulse) * k))
	# divider + left text
	var div_x := r.position.x + r.size.x * 0.64
	draw_line(Vector2(div_x, body.position.y + 8 * k), Vector2(div_x, body.end.y - 8 * k), Color(0.02, 0.12, 0.4, 0.6), 3.0)
	var font := ThemeDB.fallback_font
	var fs := int(32 * k)
	var ty := r.get_center().y + fs * 0.36
	var col := Color.WHITE if unlocked else Color("#c3cbe0")
	var tx := r.position.x + 26 * k
	draw_string_outline(font, Vector2(tx, ty), "Level", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(7 * k), Color("#08205e"))
	draw_string(font, Vector2(tx, ty), "Level", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	var lw := font.get_string_size("Level ", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var nfs := int(38 * k)
	draw_string_outline(font, Vector2(tx + lw, ty + 2 * k), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, int(8 * k), Color("#08205e"))
	draw_string(font, Vector2(tx + lw, ty + 2 * k), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, col)
	draw_string(font, Vector2(tx + lw + 1.2, ty + 2 * k), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, col)
	# Hard / Super Hard tag sitting on the pill's top edge (Normal levels have none)
	var diff := String(LevelData.LEVELS[n - 1].get("difficulty", "Normal"))
	if diff == "Hard" or diff == "Super Hard":
		var tfs := int(20 * k)
		var tw := font.get_string_size(diff, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs).x + 24 * k
		var tag := Rect2(Vector2(r.position.x + 22 * k, r.position.y - 16 * k), Vector2(tw, 30 * k))
		var tsb := StyleBoxFlat.new()
		tsb.bg_color = Color("#e53935") if diff == "Hard" else Color("#8e24aa")
		tsb.set_corner_radius_all(int(15 * k))
		tsb.border_color = Color("#fff3d6")
		tsb.set_border_width_all(2)
		draw_style_box(tsb, tag)
		draw_string(font, Vector2(tag.position.x + 12 * k, tag.get_center().y + tfs * 0.36), diff, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, Color.WHITE)
	# right side
	var rc := Vector2((div_x + r.end.x) / 2.0, r.get_center().y)
	if stars > 0:
		_check(rc + Vector2(-34 * k, -4 * k), 20 * k)
		for s in 3:
			_star5(rc + Vector2((14.0 + float(s) * 22.0) * k, 0), 10 * k, Color("#ffc107") if s < stars else Color(0.45, 0.5, 0.65))
	elif current:
		var bob := sin(_t * 6.0) * 3.0 * k
		var a := rc + Vector2(bob, 0)
		draw_circle(a, 24 * k, Color("#0b1f55"))
		draw_circle(a, 20 * k, Color("#f5c542"))
		draw_colored_polygon(PackedVector2Array([a + Vector2(-6, -11) * k, a + Vector2(-6, 11) * k, a + Vector2(11, 0) * k]), Color("#5a3a06"))
	else:
		_lock(rc, 17 * k)


func _check(c: Vector2, r: float) -> void:
	draw_circle(c, r, Color("#0b5e10"))
	draw_circle(c, r * 0.84, Color("#2EE81A"))
	draw_polyline(PackedVector2Array([c + Vector2(-r * 0.45, 0), c + Vector2(-r * 0.1, r * 0.38), c + Vector2(r * 0.5, -r * 0.38)]), Color.WHITE, r * 0.22, true)


func _lock(c: Vector2, s: float) -> void:
	draw_arc(c + Vector2(0, -s * 0.35), s * 0.55, PI, TAU, 16, Color("#cfd8e8"), s * 0.22, true)
	var body := Rect2(c + Vector2(-s * 0.8, -s * 0.35), Vector2(s * 1.6, s * 1.25))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#f5c542")
	sb.border_color = Color("#5a3a06")
	sb.set_border_width_all(int(maxf(2.0, s * 0.12)))
	sb.set_corner_radius_all(int(s * 0.25))
	draw_style_box(sb, body)
	draw_circle(body.get_center() + Vector2(0, -s * 0.08), s * 0.17, Color("#5a3a06"))


func _star4(p: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 0.25, -r * 0.25), p + Vector2(r, 0), p + Vector2(r * 0.25, r * 0.25),
		p + Vector2(0, r), p + Vector2(-r * 0.25, r * 0.25), p + Vector2(-r, 0), p + Vector2(-r * 0.25, -r * 0.25)]), col)


func _star5(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + TAU * float(i) / 10.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, Color("#3a2805"))
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(c + (p - c) * 0.75)
	draw_colored_polygon(inner, col)


## Titles above the medallions and padlock badges on locked ones (drawn above the
## medallion TextureRects).
func _draw_overlay(ci: CanvasItem) -> void:
	var k := u()
	var font := ThemeDB.fallback_font
	for z in ZONES.size():
		var c := medal_center(z)
		var open := is_zone_open(z)
		var title := String(ZONES[z]["title"])
		var fs := int(40 * k)
		var ty := c.y - MEDAL * 0.5 * k + 12 * k
		ci.draw_string_outline(font, Vector2(0, ty + 4 * k), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, int(14 * k), Color(0, 0, 0, 0.35))
		ci.draw_string_outline(font, Vector2(0, ty), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, int(12 * k), Color("#1e0f4d"))
		ci.draw_string(font, Vector2(0, ty), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color.WHITE if open else Color("#c9cfe6"))
		if not open:
			var bp := c + Vector2(MEDAL * 0.3, MEDAL * 0.28) * k
			ci.draw_circle(bp, 34 * k, Color("#0b1f55"))
			ci.draw_circle(bp, 29 * k, Color("#2C3F78"))
			ci.draw_arc(bp + Vector2(0, -8 * k), 10 * k, PI, TAU, 14, Color("#dfe6f5"), 4 * k, true)
			ci.draw_rect(Rect2(bp + Vector2(-14, -8) * k, Vector2(28, 22) * k), Color("#f5c542"))
			ci.draw_rect(Rect2(bp + Vector2(-14, -8) * k, Vector2(28, 22) * k), Color("#5a3a06"), false, 2.0)


class JourneyOverlay extends Control:
	var host: Node = null

	func _draw() -> void:
		if host:
			host._draw_overlay(self)
