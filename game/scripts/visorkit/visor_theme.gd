class_name VisorTheme
extends RefCounted

## VisorKit design tokens — monochrome glassmorphism.
## Default theme: OFF-BLACK glass (Will's pick, Dec 30 2026). No colour tint
## anywhere; colour exists only as alarm semantics (GREEN/AMBER/RED).

const GLASS := Color(0.063, 0.067, 0.078, 0.80) ## #101114 @ ~80%
const EDGE := Color(1, 1, 1, 0.31)
const EDGE_SOFT := Color(1, 1, 1, 0.16)
const INK := Color(0.941, 0.949, 0.961) ## #F0F2F5
const MUTED := Color(0.66, 0.675, 0.70)
const FAINT := Color(0.41, 0.42, 0.45)
const CHIP_FACE := Color(0.078, 0.082, 0.094, 0.88)
const SEGT_OFF := Color(0.23, 0.235, 0.25)
const PRIMARY := Color(0.941, 0.949, 0.961) ## the lit button fill
const ON_PRIMARY := Color(0.07, 0.075, 0.09)
const GREEN := Color(0.29, 0.87, 0.50)
const AMBER := Color(1.0, 0.706, 0.33)
const RED := Color(1.0, 0.365, 0.365)

static func _sb(bg: Color, edge: Color, edge_w: int, radius: int, m: Array, glow := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(edge_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = m[0]
	s.content_margin_top = m[1]
	s.content_margin_right = m[2]
	s.content_margin_bottom = m[3]
	if glow > 0.0:
		s.shadow_color = Color(1, 1, 1, glow)
		s.shadow_size = 16
		s.shadow_offset = Vector2.ZERO
	return s

static func panel() -> StyleBoxFlat:
	return _sb(GLASS, EDGE, 2, 22, [28, 18, 28, 18])

static func panel_big() -> StyleBoxFlat:
	return _sb(GLASS, EDGE, 2, 30, [48, 36, 48, 32], 0.10)

static func chip_idle() -> StyleBoxFlat:
	return _sb(CHIP_FACE, EDGE_SOFT, 2, 20, [6, 10, 6, 8])

static func chip_active() -> StyleBoxFlat:
	return _sb(CHIP_FACE, Color(1, 1, 1, 0.92), 3, 20, [6, 10, 6, 8], 0.22)

static func chip_primary() -> StyleBoxFlat:
	return _sb(PRIMARY, PRIMARY, 3, 20, [6, 10, 6, 8], 0.40)

static func chip_disabled() -> StyleBoxFlat:
	return _sb(Color(0.05, 0.05, 0.06, 0.6), Color(1, 1, 1, 0.07), 2, 20, [6, 10, 6, 8])

static func pill_primary() -> StyleBoxFlat:
	return _sb(PRIMARY, PRIMARY, 3, 40, [30, 8, 24, 8], 0.45)

static func tile_idle() -> StyleBoxFlat:
	return _sb(CHIP_FACE, EDGE_SOFT, 2, 26, [34, 20, 24, 20])

static func tile_primary() -> StyleBoxFlat:
	return _sb(PRIMARY, PRIMARY, 3, 26, [34, 20, 24, 20], 0.45)

static func back_chip() -> StyleBoxFlat:
	return _sb(CHIP_FACE, EDGE_SOFT, 2, 18, [18, 6, 22, 6])

static func font_regular() -> Font:
	return ThemeDB.fallback_font

static func font_tracked() -> Font:
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.spacing_glyph = 3
	return fv

static func font_bold() -> Font:
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = 0.55
	return fv

static func font_bold_tracked() -> Font:
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = 0.55
	fv.spacing_glyph = 3
	return fv

static func label(text: String, size: int, color: Color, bold := false, tracked := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	var f: Font = font_regular()
	if bold and tracked:
		f = font_bold_tracked()
	elif bold:
		f = font_bold()
	elif tracked:
		f = font_tracked()
	l.add_theme_font_override("font", f)
	return l
