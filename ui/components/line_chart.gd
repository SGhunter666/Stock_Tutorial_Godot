## Pixel CRT line chart for NAV curves and backtest equity: recessed dark CRT
## phosphor screen, pixel-dotted grid, 4x4 Bayer ordered-dithered area fill,
## and 2px stepped-pixel staircase curve with glowing pixel endpoint cursor.
class_name SmaLineChart
extends Control

const BAYER4 := [
	[0, 8, 2, 10],
	[12, 4, 14, 6],
	[3, 11, 1, 9],
	[15, 7, 13, 5],
]
const TAP_SLOP := 12.0

var interactive := true:
	set(enabled):
		interactive = enabled
		mouse_filter = Control.MOUSE_FILTER_PASS if enabled else Control.MOUSE_FILTER_IGNORE
		if not enabled:
			_clear_hover()
var x_labels: Array = []
var primary_label := ""
var readout_digits := 2
var values: Array = []
var color := SmaUiTheme.ACCENT
var format_mode := "money"
var start_label := ""
var end_label := ""
var overlay_values: Array = []
var overlay_color := Color("#fbbf24")
var overlay_label := ""
var second_overlay_values: Array = []
var second_overlay_color := Color("#f0a1df")
var second_overlay_label := ""
var zero_line := false
var _hover_index := -1
var _pinned := false
var _touch_index := -1
var _touch_origin := Vector2.ZERO


func _init() -> void:
	custom_minimum_size = Vector2(320, 180)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_exited.connect(_on_mouse_exit)
	visibility_changed.connect(_clear_hover)


func set_series(next_values: Array, next_color: Color = Color(0, 0, 0, 0),
		next_format: String = "money", next_start: String = "",
		next_end: String = "") -> void:
	values = next_values
	color = Color("#5eead4") if next_color.a <= 0.0 else next_color
	format_mode = next_format
	start_label = next_start
	end_label = next_end
	if _hover_index >= values.size():
		_clear_hover()
	queue_redraw()


func set_x_labels(labels: Array, label: String = "") -> void:
	x_labels = labels
	primary_label = label
	queue_redraw()


func _clear_hover() -> void:
	_touch_index = -1
	_pinned = false
	_set_hover(-1)


func _on_mouse_exit() -> void:
	if not _pinned:
		_set_hover(-1)


func _set_hover(index: int) -> void:
	if index != _hover_index:
		_hover_index = index
		queue_redraw()


func _nearest_sample(x: float) -> int:
	var plot := _plot_rect()
	if values.is_empty() or plot.size.x <= 0.0 or plot.size.y <= 0.0:
		return -1
	return roundi(clampf((x - plot.position.x) / plot.size.x, 0.0, 1.0) * (values.size() - 1))


func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	# Leave wheel events and vertical drag gestures available to the parent scroll.
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_pinned = false
		_set_hover(_nearest_sample(event.position.x))
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touch_index = event.index if _touch_index == -1 else -1
			_touch_origin = event.position
		elif event.index == _touch_index:
			_touch_index = -1
			if not event.canceled and event.position.distance_to(_touch_origin) <= TAP_SLOP:
				var sample := _nearest_sample(event.position.x)
				if _pinned and sample == _hover_index:
					_clear_hover()
				else:
					_pinned = sample >= 0
					_set_hover(sample)
	elif event is InputEventScreenDrag and event.index == _touch_index:
		if event.position.distance_to(_touch_origin) > TAP_SLOP:
			_clear_hover()


func _plot_rect() -> Rect2:
	var top := 14.0
	if not overlay_values.is_empty() and not overlay_label.is_empty():
		top += 14.0
	if not second_overlay_values.is_empty() and not second_overlay_label.is_empty():
		top += 14.0
	return Rect2(68.0, top, size.x - 84.0, size.y - 26.0 - top)


func set_overlay_series(next_values: Array, next_color: Color, label: String = "") -> void:
	overlay_values = next_values
	overlay_color = next_color
	overlay_label = label
	queue_redraw()


func set_second_overlay_series(next_values: Array, next_color: Color, label: String = "") -> void:
	second_overlay_values = next_values
	second_overlay_color = next_color
	second_overlay_label = label
	queue_redraw()


func set_zero_line(enabled: bool) -> void:
	zero_line = enabled
	queue_redraw()


func _format(value: float) -> String:
	if format_mode == "pct":
		return SmaFormat.pct(value, 1)
	if format_mode == "rate":
		return SmaFormat.num(value, 1) + "%"
	if format_mode == "number":
		return SmaFormat.num(value, 2)
	return SmaFormat.compact(value)


static func _drawable_series(series: Array) -> Array:
	return [series[0], series[0]] if series.size() == 1 else series


func _format_axis(value: float, other: float) -> String:
	if format_mode != "money":
		return _format(value)
	for digits in range(1, 5):
		var text := _compact_digits(value, digits)
		if text != _compact_digits(other, digits):
			return text
	return _format(value)


func _compact_digits(value: float, digits: int) -> String:
	var absolute := absf(value)
	if absolute >= 1_000_000_000.0:
		return SmaFormat.num(value / 1_000_000_000.0, digits) + "B"
	if absolute >= 1_000_000.0:
		return SmaFormat.num(value / 1_000_000.0, digits) + "M"
	if absolute >= 1_000.0:
		return SmaFormat.num(value / 1_000.0, digits) + "K"
	return SmaFormat.num(value, digits)


func _draw() -> void:
	# Recessed pixel CRT monitor bezel
	draw_rect(Rect2(Vector2.ZERO, size), Color("#04070e"))
	draw_rect(Rect2(2, 2, maxf(0.0, size.x - 4.0), maxf(0.0, size.y - 4.0)), Color("#2b456b"))
	draw_rect(Rect2(4, 4, maxf(0.0, size.x - 8.0), maxf(0.0, size.y - 8.0)), SmaUiTheme.CRT_BG)
	if values.is_empty():
		return
	var plot_values := _drawable_series(values)
	var first_overlay := _drawable_series(overlay_values)
	var second_overlay := _drawable_series(second_overlay_values)
	var font := SmaUiTheme.pixel_font_10()
	var axis_col := Color("#88a8cc")
	var grid_col := Color("#233b5c")
	var line_col := color.lightened(0.18) if SmaUiTheme.mode == "light" else color
	var plot := _plot_rect()
	var left := plot.position.x
	var right := plot.end.x
	var has_overlay := first_overlay.size() >= 2
	var top := plot.position.y
	var bottom := plot.end.y
	if right <= left or bottom <= top:
		return
	var low := INF
	var high := -INF
	for value in plot_values:
		low = minf(low, float(value))
		high = maxf(high, float(value))
	for value in first_overlay + second_overlay:
		low = minf(low, float(value))
		high = maxf(high, float(value))
	if zero_line:
		low = minf(low, 0.0)
		high = maxf(high, 0.0)
	if high - low < 0.001:
		var pad := maxf(0.01, absf(high) * 0.01)
		high += pad
		low -= pad
	var padding := (high - low) * 0.08
	high += padding
	low -= padding

	# Pixel-dotted CRT grid
	for step in 4:
		var ratio := float(step) / 3.0
		var y := roundf(lerpf(top, bottom, ratio) / 2.0) * 2.0
		var gx := left
		while gx < right:
			draw_rect(Rect2(gx, y, 2.0, 2.0), grid_col)
			gx += 6.0
	draw_rect(Rect2(left - 2.0, top - 2.0, (right - left) + 4.0, (bottom - top) + 4.0),
		Color("#345480"), false, 2.0)

	# 4x4 Bayer ordered-dithered pixel area fill under stepped curve
	var fill_col := Color(line_col.r, line_col.g, line_col.b, 0.34)
	var origin := bottom - (0.0 - low) / (high - low) * (bottom - top) if zero_line else bottom
	if zero_line:
		draw_dashed_line(Vector2(left, origin), Vector2(right, origin), axis_col, 1.0, 4.0)
	var b_px := 4.0
	var cols := int(floor((right - left) / b_px))
	for ci in cols:
		var cx := left + float(ci) * b_px
		var t_idx := clampf((cx - left) / maxf(1.0, right - left), 0.0, 1.0) * float(plot_values.size() - 1)
		var v := float(plot_values[int(round(t_idx))])
		var cy := roundf((bottom - (v - low) / (high - low) * (bottom - top)) / 2.0) * 2.0
		if zero_line and v < 0.0:
			draw_rect(Rect2(cx, origin, b_px, maxf(0.0, cy - origin)),
				SmaUiTheme.CRT_BG.lerp(SmaUiTheme.CRT_NEGATIVE, 0.38))
			continue
		var gy_cur := cy + 2.0
		var row_i := 0
		while gy_cur < origin - 1.0:
			var depth := clampf(1.0 - (gy_cur - cy) / maxf(8.0, bottom - top), 0.15, 0.85)
			var thresh := int(depth * 16.0)
			if int(BAYER4[row_i % 4][ci % 4]) < thresh:
				draw_rect(Rect2(cx, gy_cur, 2.0, 2.0), fill_col)
			gy_cur += b_px
			row_i += 1

	# 2px stepped-pixel staircase curve
	var points := PackedVector2Array()
	for index in plot_values.size():
		var x := lerpf(left, right, float(index) / float(plot_values.size() - 1))
		var y := bottom - (float(plot_values[index]) - low) / (high - low) * (bottom - top)
		points.append(Vector2(x, y))
	for i in range(points.size() - 1):
		var x0 := roundf(points[i].x / 2.0) * 2.0
		var y0 := roundf(points[i].y / 2.0) * 2.0
		var x1 := roundf(points[i + 1].x / 2.0) * 2.0
		var y1 := roundf(points[i + 1].y / 2.0) * 2.0
		var mid_x := roundf(((x0 + x1) * 0.5) / 2.0) * 2.0
		if mid_x > x0:
			draw_rect(Rect2(x0, y0 - 1.0, mid_x - x0, 2.0), line_col)
		draw_rect(Rect2(mid_x, minf(y0, y1) - 1.0, 2.0, absf(y1 - y0) + 2.0), line_col)
		if x1 > mid_x + 2.0:
			draw_rect(Rect2(mid_x + 2.0, y1 - 1.0, x1 - (mid_x + 2.0), 2.0), line_col)
	_draw_overlay(first_overlay, overlay_color, overlay_label, 14.0, left, right, top, bottom, low, high, font)
	_draw_overlay(second_overlay, second_overlay_color, second_overlay_label,
		28.0 if has_overlay and not overlay_label.is_empty() else 14.0, left, right, top, bottom, low, high, font)

	# Glowing 6x6 pixel endpoint block
	var last_pt := points[-1]
	var lx := roundf(last_pt.x / 2.0) * 2.0
	var ly := roundf(last_pt.y / 2.0) * 2.0
	draw_rect(Rect2(lx - 4.0, ly - 4.0, 8.0, 8.0), Color("#04070e"))
	draw_rect(Rect2(lx - 2.0, ly - 2.0, 4.0, 4.0), Color("#fef08a"))

	draw_string(font, Vector2(8, top + 6), _format_axis(high, low),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, axis_col)
	draw_string(font, Vector2(8, bottom + 2), _format_axis(low, high),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, axis_col)
	if start_label != "":
		draw_string(font, Vector2(left, size.y - 8), start_label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, axis_col)
	if end_label != "" and end_label != start_label:
		draw_string(font, Vector2(left, size.y - 8), end_label,
			HORIZONTAL_ALIGNMENT_RIGHT, right - left, 10, axis_col)
	_draw_readout(plot, low, high)


func _readout_value(value: float) -> String:
	match format_mode:
		"money": return SmaFormat.money(value, readout_digits)
		"pct": return SmaFormat.pct(value, readout_digits)
		"rate": return SmaFormat.num(value, readout_digits) + "%"
		_: return SmaFormat.num(value, readout_digits)


func _readout_delta(delta: float) -> String:
	if format_mode in ["pct", "rate"]:
		return I18n.t("lineChart.percentagePoints", {"value": SmaFormat.pct(delta).trim_suffix("%")})
	if format_mode == "money":
		return SmaFormat.signed_money(delta)
	return ("+" if delta > 0.0 else "") + SmaFormat.num(delta, readout_digits)


func _readout_rows(index: int) -> Array[String]:
	var label := str(x_labels[index]) if index < x_labels.size() else ""
	if label.is_empty():
		label = "#%d/%d" % [index + 1, values.size()]
	var value := float(values[index])
	var primary := primary_label if not primary_label.is_empty() else I18n.t("lineChart.value")
	var rows: Array[String] = [label, "%s  %s" % [primary, _readout_value(value)]]
	rows.append(I18n.t("lineChart.sinceStart", {"value": _readout_delta(value - float(values[0]))}))
	if overlay_values.size() == values.size():
		var benchmark := float(overlay_values[index])
		var legend := overlay_label if not overlay_label.is_empty() else I18n.t("lineChart.reference")
		rows.append("%s  %s" % [legend, _readout_value(benchmark)])
		rows.append(I18n.t("lineChart.difference", {"value": _readout_delta(value - benchmark), "name": legend}))
	if second_overlay_values.size() == values.size():
		var legend := second_overlay_label if not second_overlay_label.is_empty() else I18n.t("lineChart.reference")
		rows.append("%s  %s" % [legend, _readout_value(float(second_overlay_values[index]))])
	return rows


func _draw_readout(plot: Rect2, low: float, high: float) -> void:
	if not interactive or DisplayServer.get_name() == "headless" or _hover_index < 0 or _hover_index >= values.size():
		return
	var index := _hover_index
	var ratio := float(index) / maxi(1, values.size() - 1)
	var x := roundf(lerpf(plot.position.x, plot.end.x, ratio))
	var light := SmaUiTheme.mode == "light"
	var ink := Color("#302012") if light else Color("#e2efff")
	var border := Color("#80613c") if light else Color("#80b6d7")
	var paper := Color("#fff5df") if light else Color("#081629")
	draw_dashed_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Color("#bed4eb"), 1.0, 4.0)
	for spec in [[values, color], [overlay_values, overlay_color], [second_overlay_values, second_overlay_color]]:
		var series: Array = spec[0]
		if series.size() != values.size():
			continue
		var y := lerpf(plot.end.y, plot.position.y, inverse_lerp(low, high, float(series[index])))
		draw_circle(Vector2(x, roundf(y)), 4.0, Color("#04070e"))
		draw_circle(Vector2(x, roundf(y)), 3.0, spec[1])
	var font := SmaUiTheme.pixel_font_10()
	var width := 0.0
	var rows := _readout_rows(index)
	for line in rows:
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x)
	const INSET := 7.0
	width = minf(width + 2.0 * INSET, size.x - 12.0)
	var paragraphs: Array[TextParagraph] = []
	var height := 2.0 * INSET
	for line in rows:
		var paragraph := TextParagraph.new()
		paragraph.width = width - 2.0 * INSET + 0.5
		paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		paragraph.add_string(line, font, 10)
		paragraphs.append(paragraph)
		height += maxf(14.0, paragraph.get_size().y + 2.0)
	var card_x := x + 9.0 if x + 9.0 + width <= size.x - 6.0 else x - 9.0 - width
	var card := Rect2(clampf(card_x, 6.0, maxf(6.0, size.x - width - 6.0)),
		minf(plot.position.y + 5.0, maxf(6.0, size.y - height - 6.0)), width, height)
	draw_rect(card, paper)
	draw_rect(card, border, false, 1.0)
	var at := card.position + Vector2(INSET, INSET)
	for paragraph in paragraphs:
		paragraph.draw(get_canvas_item(), at, ink)
		at.y += maxf(14.0, paragraph.get_size().y + 2.0)


func _draw_overlay(series: Array, tint: Color, legend: String, legend_y: float, left: float, right: float,
		top: float, bottom: float, low: float, high: float, font: Font) -> void:
	if series.size() < 2:
		return
	var previous := Vector2(left, bottom - (float(series[0]) - low) / (high - low) * (bottom - top))
	for index in range(1, series.size()):
		var x := lerpf(left, right, float(index) / float(series.size() - 1))
		var y := bottom - (float(series[index]) - low) / (high - low) * (bottom - top)
		var point := Vector2(x, y)
		if series.size() <= 30:
			draw_dashed_line(previous, point, tint, 1.0, 4.0)
		elif index % 4 != 0:
			draw_line(previous, point, tint, 1.0)
		previous = point
	if not legend.is_empty():
		draw_dashed_line(Vector2(left, legend_y), Vector2(left + 22, legend_y), tint, 1.0, 4.0)
		draw_string(font, Vector2(left + 27, legend_y + 3), legend,
			HORIZONTAL_ALIGNMENT_LEFT, right - left - 27, 10, tint)
