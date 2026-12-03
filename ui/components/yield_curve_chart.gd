## Six modeled maturities shown on a categorical axis to keep short tenors legible.
class_name SmaYieldCurveChart
extends Control

var _curve: Dictionary = {}


func _init() -> void:
	custom_minimum_size = Vector2(240, 132)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_curve(curve: Dictionary) -> void:
	_curve = curve
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#04070e"))
	draw_rect(Rect2(Vector2(3, 3), size - Vector2(6, 6)), Color("#2b456b"))
	draw_rect(Rect2(Vector2(5, 5), size - Vector2(10, 10)), SmaUiTheme.CRT_BG)
	var yields: Array = _curve.get("yields", [])
	if yields.size() != 6:
		return
	var font := SmaUiTheme.pixel_font_10()
	var low := float(yields.min()) - 0.15
	var high := float(yields.max()) + 0.15
	var tint := SmaUiTheme.CRT_NEGATIVE if bool(_curve["inverted"]) else Color("#5eead4")
	var points := PackedVector2Array()
	var left := 27.0
	var right := size.x - left
	for i in 4:
		var y := lerpf(20.0, size.y - 34.0, i / 3.0)
		draw_dashed_line(Vector2(left - 14.0, y), Vector2(right + 14.0, y), Color("#345480"), 1.0, 3.0)
	for i in yields.size():
		var at := Vector2(lerpf(left, right, i / 5.0),
			lerpf(size.y - 34.0, 20.0, inverse_lerp(low, high, yields[i])))
		points.append(at.round())
	draw_polyline(points, tint, 2.0)
	for i in points.size():
		var at := points[i]
		draw_rect(Rect2(at - Vector2(2, 2), Vector2(5, 5)), tint)
		var step_width := (right - left) / 5.0
		draw_string(font, at + Vector2(-step_width * 0.5, -6), "%.1f%%" % float(yields[i]),
			HORIZONTAL_ALIGNMENT_CENTER, step_width, 10, tint)
		draw_string(font, Vector2(at.x - 18, size.y - 10), _curve["tenors"][i],
			HORIZONTAL_ALIGNMENT_CENTER, 36, 10, Color("#b4cced"))
