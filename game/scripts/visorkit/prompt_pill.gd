class_name VisorPromptPill
extends PanelContainer

## The ONE contextual action prompt. Bottom-centre, primary-lit.
## Arbitration rule: a new show_prompt() replaces whatever is showing —
## there is never more than one pill.
var _icon: VisorIcon
var _verb: Label

func _init() -> void:
	add_theme_stylebox_override("panel", VisorTheme.pill_primary())
	custom_minimum_size = Vector2(430, 70)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	add_child(row)
	_icon = VisorIcon.new("gear", VisorTheme.ON_PRIMARY, 50, 6)
	row.add_child(_icon)
	_verb = VisorTheme.label("", 27, VisorTheme.ON_PRIMARY, true)
	_verb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_verb)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var click := VisorTheme.label("CLICK", 19, VisorTheme.ON_PRIMARY, true)
	click.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(click)
	visible = false

func show_prompt(icon: String, verb: String) -> void:
	_icon.kind = icon
	_verb.text = verb
	visible = true

func clear_prompt() -> void:
	visible = false

func verb_text() -> String:
	return _verb.text

func is_showing() -> bool:
	return visible
