class_name VisorTilePanel
extends PanelContainer

## The one terminal component: title + status, optional step indicator,
## a 2-column grid of big tiles (exactly one primary), BACK chip.
## Serves airlock, processor, elevator, ship status — data differs, the
## component doesn't. Typeform rule: one decision per screen.
signal tile_pressed(id)
signal back_pressed

class Dot:
	extends Control
	var color: Color = VisorTheme.GREEN
	func _init(c: Color = VisorTheme.GREEN) -> void:
		color = c
		custom_minimum_size = Vector2(18, 18)
		mouse_filter = MOUSE_FILTER_IGNORE
	func _draw() -> void:
		draw_circle(size * 0.5, 8.0, color)

class StepDots:
	extends Control
	var count: int = 3
	var active: int = 0
	func _init(p_count := 3, p_active := 0) -> void:
		count = p_count
		active = p_active
		custom_minimum_size = Vector2(0, 26)
		mouse_filter = MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if count < 2:
			return
		var cy := 12.0
		var first := size.x * 0.5 / float(count)
		var last := size.x * (float(count) - 0.5) / float(count)
		draw_line(Vector2(first, cy), Vector2(last, cy), VisorTheme.SEGT_OFF, 4.0, true)
		for i in range(count):
			var x := size.x * (float(i) + 0.5) / float(count)
			var ctr := Vector2(x, cy)
			if i < active:
				draw_circle(ctr, 12.0, VisorTheme.INK)
				draw_line(ctr + Vector2(-6, 0), ctr + Vector2(-1, 6), VisorTheme.ON_PRIMARY, 3.0, true)
				draw_line(ctr + Vector2(-1, 6), ctr + Vector2(7, -6), VisorTheme.ON_PRIMARY, 3.0, true)
			elif i == active:
				draw_circle(ctr, 12.0, VisorTheme.INK)
				draw_arc(ctr, 12.0, 0.0, TAU, 24, VisorTheme.INK, 3.0, true)
			else:
				draw_circle(ctr, 12.0, VisorTheme.CHIP_FACE)
				draw_arc(ctr, 12.0, 0.0, TAU, 24, VisorTheme.FAINT, 3.0, true)

var _title: Label
var _sub: Label
var _status_text: Label
var _status_sub: Label
var _status_dot: Dot
var _steps_box: VBoxContainer
var _grid: GridContainer
var _note: Label
var _back_btn: PanelContainer
var _tiles: Array[Dictionary] = []

func _init() -> void:
	add_theme_stylebox_override("panel", VisorTheme.panel_big())
	custom_minimum_size = Vector2(940, 690)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	add_child(vb)
	# Header
	var header := HBoxContainer.new()
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 2)
	_title = VisorTheme.label("", 44, VisorTheme.INK, true)
	_sub = VisorTheme.label("", 22, VisorTheme.MUTED, true, true)
	titles.add_child(_title)
	titles.add_child(_sub)
	header.add_child(titles)
	var hsp := Control.new()
	hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(hsp)
	var status := VBoxContainer.new()
	status.add_theme_constant_override("separation", 2)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 10)
	srow.alignment = BoxContainer.ALIGNMENT_END
	_status_dot = Dot.new()
	srow.add_child(_status_dot)
	_status_text = VisorTheme.label("", 24, VisorTheme.INK, true)
	srow.add_child(_status_text)
	status.add_child(srow)
	_status_sub = VisorTheme.label("", 22, VisorTheme.MUTED)
	_status_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.add_child(_status_sub)
	header.add_child(status)
	vb.add_child(header)
	# Steps
	_steps_box = VBoxContainer.new()
	_steps_box.add_theme_constant_override("separation", 2)
	vb.add_child(_steps_box)
	# Tiles
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 24)
	_grid.add_theme_constant_override("v_separation", 20)
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_grid)
	# Footer
	var footer := HBoxContainer.new()
	_back_btn = PanelContainer.new()
	_back_btn.add_theme_stylebox_override("panel", VisorTheme.back_chip())
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	var bic := VisorIcon.new("back", VisorTheme.INK, 40)
	brow.add_child(bic)
	var blab := VisorTheme.label("BACK", 24, VisorTheme.INK, true)
	blab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	brow.add_child(blab)
	_back_btn.add_child(brow)
	_back_btn.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			back_pressed.emit())
	footer.add_child(_back_btn)
	var fsp := Control.new()
	fsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(fsp)
	_note = VisorTheme.label("", 21, VisorTheme.FAINT, true)
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_note)
	vb.add_child(footer)
	visible = false

func open_panel(cfg: Dictionary) -> void:
	_title.text = cfg.get("title", "")
	_sub.text = cfg.get("sub", "")
	_status_text.text = cfg.get("status_text", "")
	_status_sub.text = cfg.get("status_sub", "")
	match cfg.get("status_state", "nominal"):
		"caution":
			_status_dot.color = VisorTheme.AMBER
		"warning":
			_status_dot.color = VisorTheme.RED
		_:
			_status_dot.color = VisorTheme.GREEN
	_status_dot.queue_redraw()
	# Steps
	for ch in _steps_box.get_children():
		_steps_box.remove_child(ch)
		ch.queue_free()
	var steps: Array = cfg.get("steps", [])
	if steps.size() > 0:
		_steps_box.add_child(StepDots.new(steps.size(), int(cfg.get("active_step", 0))))
		var lrow := HBoxContainer.new()
		for s in steps:
			var l := VisorTheme.label(s, 21, VisorTheme.MUTED, true)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lrow.add_child(l)
		_steps_box.add_child(lrow)
		_steps_box.visible = true
	else:
		_steps_box.visible = false
	# Tiles
	for ch in _grid.get_children():
		_grid.remove_child(ch)
		ch.queue_free()
	_tiles.clear()
	for def in cfg.get("tiles", []):
		_tiles.append(def)
		_grid.add_child(_make_tile(def))
	_note.text = cfg.get("note", "")
	_back_btn.visible = bool(cfg.get("back", true))
	visible = true

func _make_tile(def: Dictionary) -> PanelContainer:
	var state: String = def.get("state", "idle")
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(422, 148)
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var icon_col := VisorTheme.INK
	var lab_col := VisorTheme.INK
	if state == "primary":
		pc.add_theme_stylebox_override("panel", VisorTheme.tile_primary())
		icon_col = VisorTheme.ON_PRIMARY
		lab_col = VisorTheme.ON_PRIMARY
	elif state == "disabled":
		pc.add_theme_stylebox_override("panel", VisorTheme.chip_disabled())
		icon_col = VisorTheme.FAINT
		lab_col = VisorTheme.FAINT
	else:
		pc.add_theme_stylebox_override("panel", VisorTheme.tile_idle())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	pc.add_child(row)
	row.add_child(VisorIcon.new(def.get("icon", "grid"), icon_col, 68, 6))
	var texts := VBoxContainer.new()
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	var lab := VisorTheme.label(def.get("label", ""), 30, lab_col, true)
	texts.add_child(lab)
	var sub_text: String = def.get("sub", "")
	if sub_text != "":
		var sub_col := VisorTheme.ON_PRIMARY if state == "primary" else VisorTheme.MUTED
		texts.add_child(VisorTheme.label(sub_text, 22, sub_col, true))
	row.add_child(texts)
	if state != "disabled":
		var tid: String = def.get("id", "")
		pc.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				tile_pressed.emit(tid))
	return pc

func close_panel() -> void:
	visible = false

func is_open() -> bool:
	return visible

func tile_count() -> int:
	return _tiles.size()

func primary_tile_id() -> String:
	for t in _tiles:
		if t.get("state", "") == "primary":
			return t.get("id", "")
	return ""
