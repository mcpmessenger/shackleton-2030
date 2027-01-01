class_name VisorStatusStrip
extends PanelContainer

## Bottom-left stat strip: up to 4 stats (icon, label, segment bar, value).
## direction "low_bad": amber < 40, red < 25. "high_bad": amber > 60, red > 85.
## A bar is white unless its value is inside its warning zone.
var _row: HBoxContainer
var _cells: Dictionary = {}

func _init() -> void:
	add_theme_stylebox_override("panel", VisorTheme.panel())
	custom_minimum_size = Vector2(856, 108)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 8)
	add_child(_row)

func register_stat(id: String, icon: String, stat_label: String, direction := "low_bad") -> void:
	var cell := VBoxContainer.new()
	cell.custom_minimum_size = Vector2(196, 0)
	cell.add_theme_constant_override("separation", 8)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.add_child(VisorIcon.new(icon, VisorTheme.MUTED, 32, 4))
	top.add_child(VisorTheme.label(stat_label, 20, VisorTheme.MUTED, true))
	cell.add_child(top)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	var bar := VisorSegBar.new(138)
	bottom.add_child(bar)
	var val := VisorTheme.label("—", 26, VisorTheme.INK, true)
	bottom.add_child(val)
	cell.add_child(bottom)
	_row.add_child(cell)
	_cells[id] = {"bar": bar, "value": val, "direction": direction, "pct": -1.0}

func set_value(id: String, pct: float) -> void:
	if not _cells.has(id):
		return
	var cell: Dictionary = _cells[id]
	cell["pct"] = pct
	(cell["bar"] as VisorSegBar).pct = pct
	(cell["value"] as Label).text = "%d%%" % int(round(pct))
	(cell["bar"] as VisorSegBar).set_zone_color(zone_color(pct, cell["direction"]))

func set_value_text(id: String, pct: float, display_text: String) -> void:
	if not _cells.has(id):
		return
	var cell: Dictionary = _cells[id]
	cell["pct"] = pct
	(cell["bar"] as VisorSegBar).pct = pct
	(cell["value"] as Label).text = display_text
	(cell["bar"] as VisorSegBar).set_zone_color(zone_color(pct, cell["direction"]))

func zone_color(pct: float, direction: String) -> Color:
	if direction == "info":
		return VisorTheme.INK
	if direction == "high_bad":
		if pct > 85.0:
			return VisorTheme.RED
		if pct > 60.0:
			return VisorTheme.AMBER
	else:
		if pct < 25.0:
			return VisorTheme.RED
		if pct < 40.0:
			return VisorTheme.AMBER
	return VisorTheme.INK

func bar_color(id: String) -> Color:
	if not _cells.has(id):
		return Color.TRANSPARENT
	return (_cells[id]["bar"] as VisorSegBar).current_color()

func stat_count() -> int:
	return _cells.size()
