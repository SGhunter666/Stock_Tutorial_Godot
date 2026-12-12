## Six modeled maturities shown on a categorical axis to keep short tenors legible.
class_name SmaYieldCurveChart
extends SmaLineChart


func _init() -> void:
	custom_minimum_size = Vector2(240, 132)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func set_curve(curve: Dictionary) -> void:
	var tint := SmaUiTheme.CRT_NEGATIVE if bool(curve.get("inverted", false)) else Color("#5eead4")
	set_series(curve.get("yields", []), tint, "rate")
	set_x_labels(curve.get("tenors", []), I18n.t("lineChart.yield"))


func _plot_rect() -> Rect2:
	return Rect2(27.0, 20.0, size.x - 54.0, size.y - 54.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#04070e"))
	draw_rect(Rect2(Vector2(3, 3), size - Vector2(6, 6)), Color("#2b456b"))
	draw_rect(Rect2(Vector2(5, 5), size - Vector2(10, 10)), SmaUiTheme.CRT_BG)
	if values.size() != 6 or x_labels.size() != values.size():
		return
	var font := SmaUiTheme.pixel_font_10()
	var low := float(values.min()) - 0.15
	var high := float(values.max()) + 0.15
	var points := PackedVector2Array()
	var plot := _plot_rect()
	var left := plot.position.x
	var right := plot.end.x
	for i in 4:
		var y := lerpf(plot.position.y, plot.end.y, i / 3.0)
		draw_dashed_line(Vector2(left - 14.0, y), Vector2(right + 14.0, y), Color("#345480"), 1.0, 3.0)
	for i in values.size():
		var at := Vector2(lerpf(left, right, i / 5.0),
			lerpf(plot.end.y, plot.position.y, inverse_lerp(low, high, values[i])))
		points.append(at.round())
	draw_polyline(points, color, 2.0)
	for i in points.size():
		var at := points[i]
		draw_rect(Rect2(at - Vector2(2, 2), Vector2(5, 5)), color)
		var step_width := (right - left) / 5.0
		draw_string(font, at + Vector2(-step_width * 0.5, -6), "%.1f%%" % float(values[i]),
			HORIZONTAL_ALIGNMENT_CENTER, step_width, 10, color)
		draw_string(font, Vector2(at.x - 18, size.y - 10), x_labels[i],
			HORIZONTAL_ALIGNMENT_CENTER, 36, 10, Color("#b4cced"))
	_draw_readout(plot, low, high)
