extends Node2D
## Transcript, newest at the bottom.

const FONT_SIZE := 27
const LINE_H := 33.0
const LEFT := 24.0
const WIDTH := 592.0

var lines: Array = []


func _width(text: String) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x


## Word wrap; the first row is shortened by the speaker tag.
func _wrap(text: String, indent: float) -> PackedStringArray:
	var out := PackedStringArray()
	var row := ""
	var limit := WIDTH - indent
	for word: String in text.replace("\n", " ").split(" ", false):
		var candidate := word if row == "" else row + " " + word
		if _width(candidate) <= limit:
			row = candidate
			continue
		if row != "":
			out.append(row)
			limit = WIDTH
		row = word
		while _width(row) > limit and row.length() > 1:
			var cut := row.length() - 1
			while cut > 1 and _width(row.left(cut)) > limit:
				cut -= 1
			out.append(row.left(cut))
			row = row.substr(cut)
			limit = WIDTH
	out.append(row)
	return out


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(0, 0, 640, 820), Color(0.015, 0.03, 0.055))
	var y := 800.0  # baseline of the lowest row
	for i in range(lines.size() - 1, -1, -1):
		var speaker: String = lines[i][0]
		var tag := speaker.to_upper().left(16) + "  "
		var indent := _width(tag)
		var rows := _wrap(lines[i][1], indent)
		var first_y := y - (rows.size() - 1) * LINE_H
		var newest := i == lines.size() - 1
		var color := Color(0.95, 0.98, 1.0) if newest else Color(0.65, 0.74, 0.84)
		draw_string(font, Vector2(LEFT, first_y), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(1.0, 0.72, 0.25))
		for r in rows.size():
			var x := LEFT + indent if r == 0 else LEFT
			draw_string(font, Vector2(x, first_y + r * LINE_H), rows[r], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)
		y = first_y - LINE_H - 8.0
		if y < 100.0:
			break
	# header last, so rows scrolling off the top pass beneath it
	draw_rect(Rect2(0, 0, 640, 70), Color(0.05, 0.12, 0.2))
	draw_string(font, Vector2(28, 49), "COMMS", HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Color(0.6, 0.85, 1.0))
