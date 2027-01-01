class_name VisorState
extends RefCounted

## The single state feed the game talks to. Components render only from
## what flows through here — the "React model": one feed, dumb components.
## Game code calls these methods; action presses come back on the signal.
signal action_requested(id)

var card: VisorMissionCard
var strip: VisorStatusStrip
var pill: VisorPromptPill
var rail: VisorChipRail
var panel: VisorTilePanel

func bind(p_card: VisorMissionCard, p_strip: VisorStatusStrip, p_pill: VisorPromptPill, p_rail: VisorChipRail, p_panel: VisorTilePanel) -> void:
	card = p_card
	strip = p_strip
	pill = p_pill
	rail = p_rail
	panel = p_panel
	if rail != null:
		rail.chip_pressed.connect(func(id: String) -> void: action_requested.emit(id))
	if panel != null:
		panel.tile_pressed.connect(func(id: String) -> void: action_requested.emit(id))
		panel.back_pressed.connect(func() -> void: action_requested.emit("__back"))

func set_mission(header: String, current: String, next_line: String) -> void:
	if card != null:
		card.set_mission(header, current, next_line)

func set_stat(id: String, pct: float) -> void:
	if strip != null:
		strip.set_value(id, pct)

func set_stat_text(id: String, pct: float, display_text: String) -> void:
	if strip != null:
		strip.set_value_text(id, pct, display_text)

func show_prompt(icon: String, verb: String) -> void:
	if pill != null:
		pill.show_prompt(icon, verb)

func clear_prompt() -> void:
	if pill != null:
		pill.clear_prompt()

func set_chips(defs: Array) -> void:
	if rail != null:
		rail.set_chips(defs)

func open_panel(cfg: Dictionary) -> void:
	if panel != null:
		panel.open_panel(cfg)

func close_panel() -> void:
	if panel != null:
		panel.close_panel()
