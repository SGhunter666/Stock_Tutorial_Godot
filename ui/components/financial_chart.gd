## Quarterly amounts share the left axis. The net margin uses the right axis.
class_name SmaFinancialChart
extends Control

signal quarter_clicked(index: int)

const REVENUE := Color("#5eead4")
const FREE_CASH_FLOW := Color("#b2a4ff")
const MARGIN := Color("#fbbf24")

var interactive := true:
	set(value):
		interactive = value
		mouse_filter = Control.MOUSE_FILTER_PASS if value else Control.MOUSE_FILTER_IGNORE
		if not value:
			_clear_hover()
var _hover_index := -1
var _finger := -1
var _origin := Vector2.ZERO
var _history: Array = []
var _selected := 0


func _init() -> void:
	custom_minimum_size = Vector2(240, 170)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_exited.connect(_clear_hover)
	visibility_changed.connect(_clear_hover)


func set_history(reports: Array, selected: int) -> void:
	_clear_hover()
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
	var plot := _plot_rect()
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
		if i == _hover_index:
			var column := Rect2(x - slot * 0.5, plot.position.y, slot, plot.size.y)
			draw_rect(column, Color(MARGIN, 0.14))
			draw_rect(column, MARGIN, false)
		elif i == _selected:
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
	if _hover_index >= 0:
		var point := nodes[_hover_index]
		draw_circle(point, 5.0, Color("#04070e"))
		draw_circle(point, 3.5, MARGIN)
		SmaKit.draw_chart_tip(self, _readout_rows(_hover_index), point)


func _plot_rect() -> Rect2:
	return Rect2(46, 14, size.x - 86.0, size.y - 38.0)


func _quarter_at(x: float) -> int:
	var plot := _plot_rect()
	if _history.is_empty() or plot.size.x <= 0.0:
		return -1
	return clampi(floori((x - plot.position.x) / plot.size.x * _history.size()), 0, _history.size() - 1)


func _clear_hover() -> void:
	_finger = -1
	_show_quarter(-1)


func _show_quarter(index: int) -> void:
	if DisplayServer.get_name() == "headless" or not interactive or index >= _history.size():
		index = -1
	if _hover_index != index:
		_hover_index = index
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not interactive or _history.is_empty():
		return
	var point: Vector2
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_show_quarter(_quarter_at(event.position.x) if _plot_rect().has_point(event.position) else -1)
		return
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION \
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		point = event.position
	elif event is InputEventScreenTouch:
		if event.pressed:
			_finger = event.index
			_origin = event.position
			return
		if event.index != _finger:
			return
		_finger = -1
		if event.canceled or _origin.distance_to(event.position) > 10.0:
			return
		point = event.position
	elif event is InputEventScreenDrag and event.index == _finger:
		if _origin.distance_to(event.position) > 10.0:
			_clear_hover()
		return
	else:
		return
	if _plot_rect().has_point(point):
		var index := _quarter_at(point.x)
		_show_quarter(index)
		quarter_clicked.emit(index)


func _readout_rows(index: int) -> Array[String]:
	var filing: Dictionary = _history[index]
	var income: Dictionary = filing["income"]
	var revenue := float(income["revenue"])
	var rows: Array[String] = [String(filing["periodLabel"]),
		I18n.t("exchange.statement.revenue") + "  " + SmaFormat.money(revenue),
		I18n.t("exchange.statement.netIncome") + "  " + SmaFormat.money(income["netIncome"]),
		I18n.t("exchange.statement.freeCashFlow") + "  " + SmaFormat.money(filing["cashFlow"]["freeCashFlow"]),
		I18n.t("exchange.statement.netMargin") + "  " + SmaFormat.pct_plain(filing["ratios"]["netMargin"] * 100.0, 2)]
	for lag in [1, 4]:
		if index < lag:
			continue
		var base := float(_history[index - lag]["income"]["revenue"])
		if base > 0.0:
			var key := "statements.qoqRevenue" if lag == 1 else "statements.yoyRevenue"
			rows.append(I18n.t(key) + "  " + SmaFormat.pct((revenue / base - 1.0) * 100.0, 2))
	return rows
