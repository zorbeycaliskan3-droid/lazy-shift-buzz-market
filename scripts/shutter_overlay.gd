## Shutter lock (lock_type = "shutter"): a ribbed grey metal rolling shutter drawn over
## one or two shelf bays, showing "N match(es) to unlock". No padlock, only slats.
##
## open_amount goes 0 (closed) -> 1 (open). When open, the shutter is rolled up into a
## drum that STAYS visible, tucked at the top edge of the bay; it is never freed.
## It lives inside the Board with a small relative z_index, so it can never draw over
## the Pause / Settings / Win / Fail popups (those are on a top CanvasLayer).
class_name ShutterOverlay
extends Control

const SLAT := Color("#aeb7c0")
const SLAT_LIGHT := Color("#d5dbe0")
const SLAT_DARK := Color("#6f7a85")
const DRUM := Color("#8f9aa5")

var remaining: int = 1
var open_amount: float = 0.0:
	set(v):
		open_amount = clampf(v, 0.0, 1.0)
		queue_redraw()
var is_open: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_as_relative = true
	resized.connect(queue_redraw)


func set_remaining(n: int) -> void:
	remaining = maxi(n, 0)
	queue_redraw()
	if is_inside_tree() and not is_open:
		pivot_offset = size / 2.0
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector2(1.03, 1.03), 0.08)
		tw.tween_property(self, "scale", Vector2.ONE, 0.12)


## Rolls the shutter up. It stays rolled at the top of the bay afterwards.
func open() -> Tween:
	is_open = true
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "open_amount", 1.0, 0.75)
	return tw


func drum_height() -> float:
	return clampf(size.y * 0.075, 12.0, 26.0)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var dh := drum_height()
	# how far down the curtain reaches: full height when closed, a short lip when open
	var curtain_bottom := lerpf(h, dh + 6.0, open_amount)
	if curtain_bottom > dh:
		var slat_h := clampf(h * 0.055, 9.0, 18.0)
		var y := dh
		var k := 0
		# the visible slats scroll upward as the shutter rolls
		var scroll := fmod(open_amount * (h - dh), slat_h)
		y -= scroll
		while y < curtain_bottom:
			var top := maxf(y, dh)
			var bottom := minf(y + slat_h, curtain_bottom)
			if bottom > top:
				draw_rect(Rect2(4, top, w - 8, bottom - top), Color(SLAT, 0.95))
				var hl_y := y + slat_h * 0.22
				if hl_y > top and hl_y < bottom:
					draw_line(Vector2(6, hl_y), Vector2(w - 6, hl_y), Color(SLAT_LIGHT, 0.95), 2.0)
				var gap_y := y + slat_h - 1.5
				if gap_y > top and gap_y < bottom:
					draw_line(Vector2(4, gap_y), Vector2(w - 4, gap_y), Color(SLAT_DARK, 0.65), 2.0)
			y += slat_h
			k += 1
		# two faint vertical rails (like the reference grille)
		for fx: float in [0.34, 0.66]:
			draw_line(Vector2(w * fx, dh), Vector2(w * fx, curtain_bottom), Color(1, 1, 1, 0.14), 2.0)
		# bottom bar with a small pull handle
		var bar_h := clampf(h * 0.05, 8.0, 14.0)
		var bar := Rect2(2, curtain_bottom - bar_h, w - 4, bar_h)
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color("#9aa4ae")
		bs.border_color = SLAT_DARK
		bs.set_border_width_all(2)
		bs.set_corner_radius_all(3)
		draw_style_box(bs, bar)
		var handle := Rect2(w / 2.0 - w * 0.06, bar.position.y + bar_h * 0.25, w * 0.12, bar_h * 0.5)
		var hs := StyleBoxFlat.new()
		hs.bg_color = Color("#dfe4e8")
		hs.border_color = SLAT_DARK
		hs.set_border_width_all(1)
		hs.set_corner_radius_all(int(bar_h * 0.25))
		draw_style_box(hs, handle)
	# side guide rails
	draw_rect(Rect2(0, 0, 5, curtain_bottom), Color("#7d8892"))
	draw_rect(Rect2(w - 5, 0, 5, curtain_bottom), Color("#7d8892"))
	# the drum the shutter rolls into (always visible)
	var drum := StyleBoxFlat.new()
	drum.bg_color = DRUM
	drum.border_color = SLAT_DARK
	drum.set_border_width_all(2)
	drum.set_corner_radius_all(int(dh * 0.45))
	var bulge := dh * 0.7 * open_amount
	draw_style_box(drum, Rect2(0, 0, w, dh + bulge))
	draw_line(Vector2(dh * 0.5, (dh + bulge) * 0.32), Vector2(w - dh * 0.5, (dh + bulge) * 0.32), Color(1, 1, 1, 0.35), 2.0)
	# "N matches to unlock" label
	if open_amount < 0.15:
		var font := ThemeDB.fallback_font
		var fs := int(clampf(h * 0.085, 16.0, 30.0))
		var txt := "%d match%s to unlock" % [remaining, "" if remaining == 1 else "es"]
		var ty := h * 0.82
		var a := 1.0 - open_amount / 0.15
		draw_string_outline(font, Vector2(0, ty), txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 8, Color(0.2, 0.24, 0.3, 0.85 * a))
		draw_string(font, Vector2(0, ty), txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(1, 1, 1, a))
