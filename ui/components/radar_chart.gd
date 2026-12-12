## Crisp 16-bit CRT 5-axis Behavioral Finance Radar Chart for the Portfolio
## Diagnostics Lab.
class_name SmaRadarChart
extends Control

var _hover_axis := -1
var _finger := -1
var _origin := Vector2.ZERO
var axes: Array = []
var overall_grade := "B"
var overall_score := 75.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_exited.connect(_clear_hover)
	visibility_changed.connect(_clear_hover)
	custom_minimum_size = Vector2(236, 196)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func set_data(next_axes: Array, grade: String, score: float) -> void:
	if next_axes.size() != axes.size():
		_clear_hover()
	axes = next_axes
	overall_grade = grade
	overall_score = score
	queue_redraw()


func _draw() -> void:
	if size.x < 40.0 or size.y < 40.0:
		return
	var font := SmaUiTheme.pixel_font_10()
	draw_rect(Rect2(Vector2.ZERO, size), Color("#04070e"))
	draw_rect(Rect2(2, 2, size.x - 4.0, size.y - 4.0), SmaUiTheme.CRT_BG)
	draw_rect(Rect2(2, 2, size.x - 4.0, size.y - 4.0), Color("#3d608c"), false, 2.0)

	var count := axes.size()
	if count < 3:
		return
	var center := _center()
	var radius := _radius()
	var ring_col := Color("#3d608c", 0.55)
	for ring in [0.33, 0.66, 1.0]:
		var pts := PackedVector2Array()
		for i in count:
			var ang := -PI * 0.5 + float(i) * TAU / float(count)
			pts.append(center + Vector2(cos(ang), sin(ang)) * (radius * float(ring)))
		pts.append(pts[0])
		draw_polyline(pts, ring_col, 1.0, false)

	for i in count:
		var ang := -PI * 0.5 + float(i) * TAU / float(count)
		var tip := center + Vector2(cos(ang), sin(ang)) * radius
		draw_line(center, tip, Color("#ffd266") if i == _hover_axis else ring_col, 2.0 if i == _hover_axis else 1.0)

	var data_pts := PackedVector2Array()
	for i in count:
		var entry: Dictionary = axes[i]
		var val := clampf(float(entry.get("value", 50.0)), 8.0, 100.0) / 100.0
		var ang := -PI * 0.5 + float(i) * TAU / float(count)
		data_pts.append(center + Vector2(cos(ang), sin(ang)) * (radius * val))

	var fill_col := Color(SmaUiTheme.POSITIVE.r, SmaUiTheme.POSITIVE.g, SmaUiTheme.POSITIVE.b, 0.28)
	var stroke_col := SmaUiTheme.GOLD if overall_score >= 82.0 else (
		SmaUiTheme.ACCENT if overall_score >= 65.0 else SmaUiTheme.NEGATIVE)
	if overall_score < 65.0:
		fill_col = Color(SmaUiTheme.NEGATIVE.r, SmaUiTheme.NEGATIVE.g, SmaUiTheme.NEGATIVE.b, 0.28)
	draw_colored_polygon(data_pts, fill_col)
	var closed := data_pts.duplicate()
	closed.append(data_pts[0])
	draw_polyline(closed, stroke_col, 2.0, false)
	for pt in data_pts:
		draw_rect(Rect2(roundf(pt.x - 2.0), roundf(pt.y - 2.0), 4.0, 4.0), stroke_col)

	for i in count:
		var entry: Dictionary = axes[i]
		var lbl := String(entry.get("label", ""))
		var ang := -PI * 0.5 + float(i) * TAU / float(count)
		var dir := Vector2(cos(ang), sin(ang))
		var pos := center + dir * (radius + 16.0)
		var tsize := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
		var lx := clampf(pos.x - tsize.x * 0.5, 6.0, size.x - tsize.x - 6.0)
		var ly := clampf(pos.y + 4.0, 14.0, size.y - 6.0)
		draw_string(font, Vector2(roundf(lx), roundf(ly)), lbl,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#cfe2f7"))

	if _hover_axis < 0:
		var grade_txt := "%s · %d" % [overall_grade, int(round(overall_score))]
		draw_string(font, Vector2(8.0, 15.0), grade_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, stroke_col)
	else:
		var point := data_pts[_hover_axis]
		draw_circle(point, 5.0, Color("#04070e"))
		draw_circle(point, 3.5, Color("#ffd266"))
		var score := float(axes[_hover_axis].get("value", 50.0))
		var status := "strong" if score >= 82.0 else ("steady" if score >= 65.0 else "improve")
		var text := "%s  ·  %s / 100  ·  %s" % [axes[_hover_axis].get("label", ""),
			SmaFormat.num(score, 1), I18n.t("diag.readout." + status)]
		SmaKit.draw_chart_tip(self, [text], Vector2(size.x, size.y))


func _center() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.57)


func _radius() -> float:
	return minf(size.x * 0.30, size.y * 0.275)


func _axis_at(point: Vector2) -> int:
	var delta := point - _center()
	if axes.size() < 3 or delta.length() < 3.0 or delta.length() > _radius() + 20.0:
		return -1
	return posmod(roundi((delta.angle() + PI * 0.5) * axes.size() / TAU), axes.size())


func _clear_hover() -> void:
	_finger = -1
	_set_axis(-1)


func _set_axis(index: int) -> void:
	if index != _hover_axis:
		_hover_axis = index
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_set_axis(_axis_at(event.position))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_set_axis(_axis_at(event.position))
	elif event is InputEventScreenTouch:
		if event.pressed:
			_origin = event.position
			_finger = event.index
		elif event.index == _finger:
			_finger = -1
			if not event.canceled and _origin.distance_to(event.position) <= 10.0:
				_set_axis(_axis_at(event.position))
	elif event is InputEventScreenDrag and event.index == _finger and _origin.distance_to(event.position) > 10.0:
		_clear_hover()
