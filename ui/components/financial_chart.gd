## Quarterly amounts share the left axis. The net margin uses the right axis.
class_name SmaFinancialChart
extends Control

const REVENUE := Color("#5eead4")
const FREE_CASH_FLOW := Color("#b2a4ff")
const MARGIN := Color("#fbbf24")

var _history: Array = []
var _selected := 0


func _init() -> void:
	custom_minimum_size = Vector2(240, 170)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_history(reports: Array, selected: int) -> void:
	_history = reports
	_selected = selected
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#04070e"))
	draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color("#2b456b"))
	draw_rect(Rect2(Vector2(4, 4), size - Vector2(8, 8)), SmaUiTheme.CRT_BG)
	if _history.is_empty() or size.x < 180.0:
		return
	var font := SmaUiTheme.pixel_font_10()
	var plot := Rect2(46, 14, size.x - 86.0, size.y - 38.0)
	var amounts: Array[Vector3] = []
	var margins: Array[float] = []
	var low := 0.0
	var high := 1.0
	var margin_low := 0.0
	var margin_high := 1.0
	for filing: Dictionary in _history:
		var values := Vector3(filing["income"]["revenue"], filing["income"]["netIncome"],
			filing["cashFlow"]["freeCashFlow"])
		amounts.append(values)
		low = minf(low, minf(values.x, minf(values.y, values.z)))
		high = maxf(high, maxf(values.x, maxf(values.y, values.z)))
		var margin := float(filing["ratios"]["netMargin"]) * 100.0
		margins.append(margin)
		margin_low = minf(margin_low, margin)
		margin_high = maxf(margin_high, margin)
	var axis := Color("#a6bdd9")
	for i in 3:
		var fraction := i * 0.5
		var y := lerpf(plot.end.y, plot.position.y, fraction)
		draw_dashed_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color("#345480"), 1, 4)
		draw_string(font, Vector2(6, y + 3), SmaFormat.compact(lerpf(low, high, fraction)),
			HORIZONTAL_ALIGNMENT_LEFT, 38, 10, axis)
		draw_string(font, Vector2(plot.end.x + 3, y + 3),
			SmaFormat.pct_plain(lerpf(margin_low, margin_high, fraction), 0),
			HORIZONTAL_ALIGNMENT_LEFT, 35, 10, MARGIN)
	var slot := plot.size.x / amounts.size()
	var width := maxf(2.0, minf(16.0, floorf(slot / 4.0)))
	var zero := lerpf(plot.end.y, plot.position.y, inverse_lerp(low, high, 0.0))
	var nodes := PackedVector2Array()
	for i in amounts.size():
		var x := plot.position.x + (i + 0.5) * slot
		if i == _selected:
			draw_rect(Rect2(x - slot * 0.5, plot.position.y, slot, plot.size.y), Color("#1f4462"), false)
		var series := [REVENUE, SmaUiTheme.crt_value_color(amounts[i].y), FREE_CASH_FLOW]
		for j in 3:
			var amount: float = amounts[i][j]
			var y := lerpf(plot.end.y, plot.position.y, inverse_lerp(low, high, amount))
			draw_rect(Rect2(x + (j - 1.5) * width, minf(y, zero), width - 1.0, absf(y - zero)), series[j])
		nodes.append(Vector2(x, lerpf(plot.end.y, plot.position.y, inverse_lerp(margin_low, margin_high, margins[i]))))
		var label := String(_history[i]["periodLabel"])
		if slot < 44:
			label = label.get_slice(" ", label.get_slice_count(" ") - 1)
		draw_string(font, Vector2(x - slot * 0.5, size.y - 7), label,
			HORIZONTAL_ALIGNMENT_CENTER, slot, 10, axis)
	if nodes.size() > 1:
		draw_polyline(nodes, MARGIN, 1.5)
	for point in nodes:
		draw_rect(Rect2(point - Vector2.ONE, Vector2(3, 3)), MARGIN)
