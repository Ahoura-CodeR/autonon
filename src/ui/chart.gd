class_name MiniChart
extends Control
## Small line chart over the hourly samples. Each series is normalised to its own maximum.

var series: Array = []       # [{name, color, values: Array[float]}]


func set_series(s: Array) -> void:
	series = s
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.07, 0.1, 0.14), true)
	draw_rect(r, UiTheme.BORDER, false, 1.0)
	for i in 1:
		pass
	for g in 4:
		var y := r.size.y * float(g + 1) / 5.0
		draw_line(Vector2(0, y), Vector2(r.size.x, y), Color(1, 1, 1, 0.05), 1.0)
	var lx := 8.0
	for s in series:
		var vals: Array = s["values"]
		var col: Color = s["color"]
		if vals.size() >= 2:
			var mx := 0.001
			for v in vals:
				mx = maxf(mx, float(v))
			var pts := PackedVector2Array()
			for i in vals.size():
				pts.append(Vector2(6.0 + (r.size.x - 12.0) * float(i) / float(vals.size() - 1), r.size.y - 22.0 - (r.size.y - 36.0) * float(vals[i]) / mx))
			draw_polyline(pts, col, 2.0, true)
		var last := float(vals[vals.size() - 1]) if vals.size() > 0 else 0.0
		var txt := "%s %.0f" % [str(s["name"]), last]
		draw_rect(Rect2(lx, r.size.y - 14, 8, 8), col)
		draw_string(font, Vector2(lx + 12, r.size.y - 6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiTheme.MUTED)
		lx += 14.0 + font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0
