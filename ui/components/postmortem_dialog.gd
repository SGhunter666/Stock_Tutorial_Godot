class_name SmaPostmortemDialog
extends AcceptDialog

var _state: Dictionary
var _trips: Array
var _chart: SmaCandleChart
var _totals: Label
var _metrics: Label
var _diagnosis: Label


func setup(state: Dictionary, trips: Array) -> void:
	_state = state
	_trips = trips
	title = I18n.t("journal.postmortem.title", {"ticker": trips[0]["ticker"]})
	ok_button_text = I18n.t("common.close")
	min_size = Vector2i(420, 430)
	confirmed.connect(queue_free)
	close_requested.connect(queue_free)
	var root := SmaKit.vbox(8)
	add_child(root)
	if _trips.size() > 1:
		var selector := OptionButton.new()
		for trip: Dictionary in _trips:
			selector.add_item(I18n.t("journal.postmortem.lot", {
				"qty": trip["qty"], "date": SmaCalendar.iso_date(int(trip["entryDay"])),
				"entry": SmaFormat.money(float(trip["entryPrice"])),
			}))
		selector.item_selected.connect(_select_lot)
		root.add_child(selector)
	_totals = SmaKit.label("", 13)
	_totals.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_totals)
	_chart = SmaCandleChart.new()
	_chart.custom_minimum_size = Vector2(300, 260)
	_chart.allow_price_actions = false
	_chart.set_indicators(false, false)
	root.add_child(_chart)
	_metrics = SmaKit.label("", 12)
	_metrics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_metrics)
	_diagnosis = SmaKit.muted("", 12)
	_diagnosis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_diagnosis)
	var note := SmaKit.muted(I18n.t("journal.postmortem.note"), 10)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(note)
	_select_lot(0)


func _select_lot(index: int) -> void:
	var trip: Dictionary = _trips[index]
	var stats := SmaTradePostmortem.analyze(_state, trip)
	_totals.text = I18n.t("journal.postmortem.totals", {
		"direction": I18n.t("journal.postmortem.%s" % trip["direction"]),
		"qty": trip["qty"], "pnl": SmaFormat.signed_money(float(trip["netPnl"])),
		"entry": stats["entryDate"], "exit": stats["exitDate"],
	})
	var is_short := String(trip["direction"]) == "short"
	_chart.set_candles(stats["candles"], "1D", String(trip["ticker"]))
	_chart.set_visible_count(stats["candles"].size())
	_chart.reset_pan()
	_chart.set_trade_markers([
		{"date": stats["entryDate"], "action": "openShort" if is_short else "openLong"},
		{"date": stats["exitDate"], "action": "closeShort" if is_short else "closeLong"},
	])
	_chart.set_price_lines([
		{"price": stats["entryPrice"], "label": I18n.t("journal.postmortem.entry"), "color": SmaUiTheme.INFO, "fitRange": true},
		{"price": stats["exitPrice"], "label": I18n.t("journal.postmortem.exit"), "color": SmaUiTheme.GOLD, "fitRange": true},
	])
	_metrics.text = I18n.t("journal.postmortem.metrics", {
		"mfe": SmaFormat.pct(float(stats["mfePct"]), 2), "mae": SmaFormat.pct(float(stats["maePct"]), 2),
		"after5": _available_percent(stats["after5Pct"]), "after10": _available_percent(stats["after10Pct"]),
	})
	_diagnosis.text = I18n.t("journal.postmortem.%s" % stats["diagnosis"])


func _available_percent(value: Variant) -> String:
	return SmaFormat.pct(float(value), 2) if value != null else "—"
