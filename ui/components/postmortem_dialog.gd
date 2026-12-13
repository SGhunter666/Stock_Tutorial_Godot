class_name SmaPostmortemDialog
extends Control

signal closed

var _state: Dictionary
var _trips: Array
var _chart: SmaCandleChart
var _totals: Label
var _metrics: Label
var _diagnosis: Label


func setup(state: Dictionary, trips: Array) -> void:
	_state = state
	_trips = trips
	top_level = true
	get_viewport().size_changed.connect(_fit_viewport)
	_fit_viewport()
	var panel := SmaKit.modal_shell(self, _close, 64, 18)
	SmaKit.fit_modal(self, panel, Vector2(780, 560))
	var layout := SmaKit.vbox(10)
	panel.add_child(layout)
	var header := SmaKit.hbox(8)
	header.add_child(SmaKit.wrapped(I18n.t("journal.postmortem.title", {"ticker": trips[0]["ticker"]}),
		18, SmaUiTheme.GOLD))
	header.add_child(SmaKit.button(I18n.t("common.close"), _close))
	layout.add_child(header)
	var scroll := SmaKit.scroll()
	layout.add_child(scroll)
	var root := SmaKit.vbox(8)
	scroll.add_child(root)
	if _trips.size() > 1:
		var selector := OptionButton.new()
		selector.fit_to_longest_item = false
		selector.clip_text = true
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
	_chart.custom_minimum_size = Vector2(0, 220)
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
		{"price": stats["entryPrice"], "label": I18n.t("journal.postmortem.entry"),
			"color": SmaUiTheme.CRT_NEGATIVE if is_short else SmaUiTheme.CRT_POSITIVE, "fitRange": true, "leftLabel": true},
		{"price": stats["exitPrice"], "label": I18n.t("journal.postmortem.exit"),
			"color": SmaUiTheme.CRT_POSITIVE if is_short else SmaUiTheme.CRT_NEGATIVE, "fitRange": true},
	])
	_metrics.text = I18n.t("journal.postmortem.metrics", {
		"mfe": SmaFormat.pct(float(stats["mfePct"]), 2), "mae": SmaFormat.pct(float(stats["maePct"]), 2),
		"after5": _available_percent(stats["after5Pct"]), "after10": _available_percent(stats["after10Pct"]),
	})
	_diagnosis.text = I18n.t("journal.postmortem.%s" % stats["diagnosis"])


func _available_percent(value: Variant) -> String:
	return SmaFormat.pct(float(value), 2) if value != null else "—"


func _fit_viewport() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


func popup_centered_clamped(_minsize: Vector2i = Vector2i.ZERO, _ratio: float = 0.92) -> void:
	show()
	_fit_viewport()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	hide()
	closed.emit()
	queue_free()
