class_name VisorChipRail
extends HBoxContainer

## Up to 4 backlit chips (icon + short label), auto-laid-out.
## More than 4 defs: the first 3 stay, the rest fold into a MENU chip.
signal chip_pressed(id)

const MAX_CHIPS := 7
var _chips: Array[Dictionary] = []

func _init() -> void:
	add_theme_constant_override("separation", 8)

func set_chips(defs: Array) -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_chips.clear()
	var use: Array = defs.duplicate()
	if use.size() > MAX_CHIPS:
		use = use.slice(0, MAX_CHIPS - 1)
		use.append({"id": "__menu", "icon": "grid", "label": "MENU", "state": "idle"})
	var chip_w := 140
	var sep := 8
	if use.size() > 6:
		chip_w = 80
		sep = 5
	elif use.size() > 5:
		chip_w = 92
		sep = 6
	elif use.size() > 4:
		chip_w = 112
		sep = 6
	add_theme_constant_override("separation", sep)
	custom_minimum_size = Vector2(use.size() * chip_w + maxi(0, use.size() - 1) * sep, 108) if use.size() > 0 else Vector2.ZERO
	for def in use:
		_chips.append(def)
		add_child(_make_chip(def, chip_w))

func _make_chip(def: Dictionary, chip_w: int = 140) -> PanelContainer:
	var state: String = def.get("state", "idle")
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(chip_w, 108)
	var icon_col := VisorTheme.INK
	var lab_col := VisorTheme.MUTED
	match state:
		"primary":
			pc.add_theme_stylebox_override("panel", VisorTheme.chip_primary())
			icon_col = VisorTheme.ON_PRIMARY
			lab_col = VisorTheme.ON_PRIMARY
		"active":
			pc.add_theme_stylebox_override("panel", VisorTheme.chip_active())
			lab_col = VisorTheme.INK
		"disabled":
			pc.add_theme_stylebox_override("panel", VisorTheme.chip_disabled())
			icon_col = VisorTheme.FAINT
			lab_col = VisorTheme.FAINT
		_:
			pc.add_theme_stylebox_override("panel", VisorTheme.chip_idle())
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	pc.add_child(vb)
	var ic := VisorIcon.new(def.get("icon", "grid"), icon_col, 54)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(ic)
	var lab_text: String = def.get("label", "")
	var lab_size := 17 if chip_w <= 84 else (23 if lab_text.length() <= 7 else 19)
	var lab := VisorTheme.label(lab_text, lab_size, lab_col, true)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(lab)
	if state != "disabled":
		var cid: String = def.get("id", "")
		pc.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				chip_pressed.emit(cid))
	else:
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pc

func chip_count() -> int:
	return _chips.size()

func chip_id(i: int) -> String:
	return _chips[i].get("id", "") if i >= 0 and i < _chips.size() else ""

func chip_label(i: int) -> String:
	return _chips[i].get("label", "") if i >= 0 and i < _chips.size() else ""
