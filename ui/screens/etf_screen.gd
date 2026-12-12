## ETF desk. Funds are basket products priced by the exchange order book and
## marked to basket NAV at every session close. Trading uses the same order
## pipeline, cash and position ledger as single stocks.
class_name SmaEtfScreen
extends SmaScreen

var _body: VBoxContainer
var _selected := "MKT"
var _qty: SpinBox
var _feedback: Label
var _practice_shock := ""
var _practice_output: VBoxContainer
var _practice_collapse: Button
var _summary_values: Dictionary = {}
var _detail_values: Dictionary = {}
var _quote_rows: Dictionary = {}
var _holding_rows: Dictionary = {}
var _position_rows: Dictionary = {}


var _mobile_layout := false


func set_mobile_layout(enabled: bool) -> void:
	if enabled == _mobile_layout:
		return
	_mobile_layout = enabled
	if built and visible:
		refresh("layout")


func _build() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var root := SmaKit.vbox(10)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var scroll := SmaKit.scroll()
	root.add_child(scroll)
	_body = SmaKit.vbox(12)
	scroll.add_child(_body)


func refresh(reason: String = "") -> void:
	_refresh_page(reason)
	SmaKit.mobile_page(self, _mobile_layout)


func _refresh_page(_reason: String) -> void:
	if not built:
		return
	SmaKit.clear_children(_body)
	_summary_values.clear()
	_detail_values.clear()
	_quote_rows.clear()
	_holding_rows.clear()
	_position_rows.clear()
	_qty = null
	_feedback = null
	if game == null or not game.started:
		return
	_render_header()
	_render_diversification_practice()
	var lock: Dictionary = game.market_lock_info(_selected)
	if bool(lock.get("locked", false)):
		_render_lock_banner(lock)
	_render_summary()
	_render_list()
	_render_detail()
	_render_positions()
	_body.add_child(SmaKit.muted(I18n.t("etf.note"), 10))
	on_tick()


func _render_lock_banner(lock: Dictionary) -> void:
	var card := SmaKit.card(10)
	var box := SmaKit.vbox(3)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("trade.lockedTitle"), 14, SmaUiTheme.WARNING))
	box.add_child(SmaKit.muted(I18n.t("trade.lockedBody", {
		"ticker": _selected,
		"unit": I18n.t(String(lock.get("unitTitleKey", ""))),
	}), 11))
	_body.add_child(card)


func _render_header() -> void:
	var header := SmaKit.vbox(2)
	header.add_child(SmaKit.label(I18n.t("etf.title"), 20))
	var subtitle := SmaKit.muted(I18n.t("etf.subtitle"), 12)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(subtitle)
	_body.add_child(header)


func _render_diversification_practice() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	box.add_child(SmaKit.title(I18n.t("etf.practiceTitle"), 16))
	var setup := SmaKit.muted(I18n.t("etf.practiceSetup", {
		"capital": SmaFormat.money(SmaEtfs.PRACTICE_CAPITAL),
		"stock": SmaEtfs.PRACTICE_STOCK, "etf": SmaEtfs.PRACTICE_ETF,
	}), 12)
	setup.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(setup)
	var actions := SmaKit.flow(8)
	box.add_child(actions)
	for shock in ["company", "market"]:
		var button := SmaKit.button(I18n.t("etf.practice.%s" % shock),
			_select_practice_shock.bind(shock), true)
		button.focus_mode = Control.FOCUS_ALL
		button.name = "EtfPractice" + shock.capitalize()
		actions.add_child(button)
	_practice_collapse = SmaKit.button(I18n.t("etf.practice.collapse"), _select_practice_shock.bind(""))
	_practice_collapse.focus_mode = Control.FOCUS_ALL
	actions.add_child(_practice_collapse)
	_practice_output = SmaKit.vbox(6)
	_practice_output.name = "EtfPracticeResult"
	box.add_child(_practice_output)
	_body.add_child(card)
	_select_practice_shock(_practice_shock)


func _select_practice_shock(shock: String) -> void:
	_practice_shock = shock
	SmaKit.clear_children(_practice_output)
	var result := SmaEtfs.diversification_practice(shock)
	_practice_collapse.visible = not result.is_empty()
	if result.is_empty():
		return
	var note := SmaKit.muted(I18n.t("etf.practiceNote.%s" % shock), 12)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_practice_output.add_child(note)
	_practice_output.add_child(SmaKit.header_row(
		["etf.practiceHolding", "etf.practiceClose", "etf.practicePnl", "gap.drawdown"],
		[1.6, 1.0, 1.0, 1.0]))
	for key in ["stock", "etf"]:
		var stats: Dictionary = result[key]
		var ticker := SmaEtfs.PRACTICE_STOCK if key == "stock" else SmaEtfs.PRACTICE_ETF
		_practice_output.add_child(SmaKit.data_row([
			ticker, SmaFormat.money(stats["equity"]), SmaFormat.signed_money(stats["pnl"]),
			SmaFormat.pct_plain(stats["drawdown"]),
		], [1.6, 1.0, 1.0, 1.0], [SmaUiTheme.TEXT, SmaUiTheme.TEXT,
			SmaKit.value_color(stats["pnl"]), SmaUiTheme.TEXT]))
	_practice_output.add_child(SmaKit.label(I18n.t("etf.practiceAttribution"), 13))
	_practice_output.add_child(SmaKit.header_row(
		["etf.holding", "etf.weight", "etf.change", "etf.contribution"],
		[1.6, 1.0, 1.0, 1.0]))
	for holding: Dictionary in result["components"]:
		_practice_output.add_child(SmaKit.data_row([
			holding["ticker"], SmaFormat.pct_plain(100.0 * float(holding["weight"]), 1),
			SmaFormat.pct(holding["changePct"]), SmaFormat.signed_money(holding["contribution"]),
		], [1.6, 1.0, 1.0, 1.0], [SmaUiTheme.TEXT, SmaUiTheme.MUTED,
			SmaKit.value_color(holding["changePct"]), SmaKit.value_color(holding["contribution"])]))


func _render_summary() -> void:
	var grid := GridContainer.new()
	grid.columns = 2 if _mobile_layout else 4
	grid.add_theme_constant_override("h_separation", 8)
	for key: String in ["count", "premium", "holdings", "cash"]:
		var card := SmaKit.card(10)
		var box := SmaKit.vbox(2)
		card.add_child(box)
		box.add_child(SmaKit.caption(I18n.t("etf.stats." + key)))
		var label := SmaKit.label("", 15)
		_summary_values[key] = label
		box.add_child(label)
		box.add_child(SmaKit.muted(I18n.t("etf.stats." + key + "Sub"), 10))
		grid.add_child(card)
	_body.add_child(grid)


func _render_list() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("etf.listTitle"), 15))
	box.add_child(SmaKit.header_row(
		["etf.name", "etf.price", "etf.nav", "etf.premium", "etf.change", "etf.expense", "etf.volume"],
		[2.2, 0.9, 0.9, 0.9, 0.9, 0.8, 1.0],
		[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT]))
	for row in game.etf_rows():
		var ticker := String(row["ticker"])
		var panel := PanelContainer.new()
		var sel := ticker == _selected
		panel.add_theme_stylebox_override("panel", SmaUiTheme.panel_style(
			SmaUiTheme.PANEL_ALT if sel else SmaUiTheme.PANEL,
			SmaUiTheme.ACCENT if sel else SmaUiTheme.BORDER, 7, false))
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		panel.gui_input.connect(_on_row_input.bind(ticker))
		var line := SmaKit.data_row([
			"%s · %s" % [ticker, String(row["name"])], "", "", "", "",
			SmaFormat.num(float(row["expenseRatio"]), 2) + "%", "",
		], [2.2, 0.9, 0.9, 0.9, 0.9, 0.8, 1.0],
		[SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.TEXT,
			SmaUiTheme.TEXT, SmaUiTheme.MUTED, SmaUiTheme.MUTED],
		[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT])
		_quote_rows[ticker] = line
		panel.add_child(line)
		box.add_child(panel)
	_body.add_child(card)


func _on_row_input(event: InputEvent, ticker: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_selected = ticker
		refresh()


func _render_detail() -> void:
	var definition := SmaEtfs.definition(_selected)
	if definition.is_empty():
		return
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(7)
	card.add_child(box)
	var head := SmaKit.adaptive_stack(_mobile_layout, 10)
	var titles := SmaKit.vbox(1)
	titles.add_child(SmaKit.label("%s · %s" % [_selected, String(definition["name"])], 16))
	titles.add_child(SmaKit.muted(I18n.t("etf.detailSubtitle"), 11))
	head.add_child(titles)
	if not _mobile_layout:
		head.add_child(SmaKit.hspacer())
	_detail_values["premium"] = SmaKit.label("", 15)
	head.add_child(_detail_values["premium"])
	box.add_child(head)

	var metrics := SmaKit.adaptive_row(_mobile_layout, 18)
	for key: String in ["price", "nav", "bid", "ask"]:
		var metric := _metric("etf." + key, "")
		_detail_values[key] = metric.get_child(1)
		metrics.add_child(metric)
	metrics.add_child(_metric("etf.expense", SmaFormat.num(float(definition["expenseRatio"]), 2) + "%"))
	box.add_child(metrics)
	box.add_child(SmaKit.muted(I18n.t("etf.premiumNote"), 10))

	box.add_child(SmaKit.separator())
	_render_comparison(box)
	box.add_child(SmaKit.label(I18n.t("etf.holdingsTitle"), 13))
	box.add_child(SmaKit.header_row(
		["etf.holding", "etf.weight", "etf.change", "etf.contribShort" if _mobile_layout else "etf.contribution"],
		[2.4, 1.0, 1.0, 1.0],
		[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
	for row in game.etf_holdings(_selected):
		var line := SmaKit.hbox(8)
		var symbol := String(row["ticker"])
		var title := "%s · %s" % [symbol, row["name"]]
		var link := SmaKit.button(symbol if _mobile_layout else title, _open_chart.bind(symbol))
		link.tooltip_text = title
		link.clip_text = true
		link.alignment = HORIZONTAL_ALIGNMENT_LEFT
		link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		link.size_flags_stretch_ratio = 2.4
		line.add_child(link)
		var column := SmaKit.vbox(2)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		var weight := SmaKit.label(SmaFormat.pct_plain(float(row["weight"]) * 100.0, 1), 12)
		weight.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		column.add_child(weight)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.value = float(row["weight"]) * 100.0
		bar.custom_minimum_size.y = 5
		for part in ["background", "fill"]:
			var style := StyleBoxFlat.new()
			style.bg_color = SmaUiTheme.ACCENT if part == "fill" else SmaUiTheme.BORDER
			bar.add_theme_stylebox_override(part, style)
		column.add_child(bar)
		line.add_child(column)
		line.add_child(SmaKit.cell("", 1.0, HORIZONTAL_ALIGNMENT_RIGHT))
		line.add_child(SmaKit.cell("", 1.0, HORIZONTAL_ALIGNMENT_RIGHT))
		_holding_rows[symbol] = line
		box.add_child(line)

	box.add_child(SmaKit.separator())
	var trade := SmaKit.adaptive_row(_mobile_layout, 8)
	trade.add_child(SmaKit.label(I18n.t("etf.qty"), 12))
	_qty = SpinBox.new()
	_qty.min_value = 1
	_qty.max_value = 100000
	_qty.step = 1
	_qty.value = 100
	_qty.custom_minimum_size.x = 110
	trade.add_child(_qty)
	trade.add_child(SmaKit.button(I18n.t("etf.buy"), _buy, true))
	trade.add_child(SmaKit.button(I18n.t("etf.sell"), _sell))
	_feedback = SmaKit.muted("", 11)
	box.add_child(trade)
	box.add_child(_feedback)
	_body.add_child(card)


func _metric(label_key: String, value: String) -> VBoxContainer:
	var box := SmaKit.vbox(0)
	box.add_child(SmaKit.caption(I18n.t(label_key)))
	box.add_child(SmaKit.label(value, 13))
	return box


func _buy() -> void:
	_submit("buy")


func _sell() -> void:
	_submit("sell")


func _submit(side: String) -> void:
	if _qty == null:
		return
	var result: Dictionary = game.submit_order({
		"ticker": _selected, "side": side, "type": "market", "qty": int(_qty.value),
	})
	if bool(result.get("ok", false)):
		_feedback.text = I18n.t("etf.orderSent")
		_feedback.add_theme_color_override("font_color", SmaUiTheme.POSITIVE)
	else:
		_feedback.text = I18n.error_text(String(result.get("error", "order.invalid")))
		_feedback.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)
	refresh()


func _render_positions() -> void:
	var rows: Array = []
	for position in game.exchange.position_rows():
		if SmaEtfs.is_etf(String(position["ticker"])):
			rows.append(position)
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("etf.positionTitle"), 15))
	box.add_child(SmaKit.muted(I18n.t("etf.positionSubtitle"), 11))
	if rows.is_empty():
		box.add_child(SmaKit.muted(I18n.t("etf.noPositions"), 12))
	else:
		box.add_child(SmaKit.header_row(
			["etf.holding", "etf.positionQty", "etf.positionCost", "etf.positionValue", "etf.positionPnl"],
			[2.0, 0.8, 1.0, 1.0, 1.0],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
		for row in rows:
			var line := SmaKit.data_row([
				"%s · %s" % [String(row["ticker"]), String(row["name"])],
				SmaFormat.num(float(row["qty"]), 0), SmaFormat.money(float(row["avgCost"])), "", "",
			], [2.0, 0.8, 1.0, 1.0, 1.0], [SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.MUTED],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT])
			_position_rows[String(row["ticker"])] = line
			box.add_child(line)
	_body.add_child(card)


func on_tick() -> void:
	if _summary_values.is_empty() or game.exchange == null:
		return
	var rows: Array = game.etf_rows()
	var total_premium := 0.0
	for row in rows:
		var ticker := String(row["ticker"])
		var premium := float(row["premium"])
		var change := float(row["changePct"])
		total_premium += premium
		var line: HBoxContainer = _quote_rows[ticker]
		line.get_child(1).text = SmaFormat.money(row["last"])
		line.get_child(2).text = SmaFormat.money(row["nav"])
		_set_colored(line.get_child(3), SmaFormat.pct(premium, 2), premium)
		_set_colored(line.get_child(4), SmaFormat.pct(change, 2), change)
		line.get_child(6).text = SmaFormat.compact(float(row["volume"]))
		if ticker == _selected and not _detail_values.is_empty():
			_detail_values["price"].text = SmaFormat.money(row["last"])
			_detail_values["nav"].text = SmaFormat.money(row["nav"])
			for key in ["bid", "ask"]:
				_detail_values[key].text = SmaFormat.money(float(row[key])) if row[key] != null else "—"
			_set_colored(_detail_values["premium"], SmaFormat.pct(premium, 2), premium)
	for holding in game.etf_holdings(_selected):
		var line: HBoxContainer = _holding_rows.get(String(holding["ticker"]))
		if line != null:
			var change := float(holding["changePct"])
			var contribution := float(holding["contribution"])
			_set_colored(line.get_child(2), SmaFormat.pct(change, 2), change)
			_set_colored(line.get_child(3), SmaFormat.pct(contribution, 2), contribution)
	var holdings_value := 0.0
	for position in game.exchange.position_rows():
		var line: HBoxContainer = _position_rows.get(String(position["ticker"]))
		if line == null:
			continue
		var value := float(position["marketValue"])
		var pnl := float(position["unrealized"])
		holdings_value += value
		line.get_child(3).text = SmaFormat.money(value)
		_set_colored(line.get_child(4), SmaFormat.signed_money(pnl), pnl)
	_summary_values["count"].text = SmaFormat.num(float(rows.size()), 0)
	_set_colored(_summary_values["premium"],
		SmaFormat.pct(total_premium / float(maxi(1, rows.size())), 2), total_premium)
	_summary_values["holdings"].text = SmaFormat.money(holdings_value)
	_summary_values["cash"].text = SmaFormat.money(game.get_cash())


func _set_colored(label: Label, label_text: String, amount: float) -> void:
	label.text = label_text
	label.add_theme_color_override("font_color", SmaKit.value_color(amount))


func _open_chart(ticker: String) -> void:
	var main := get_tree().get_first_node_in_group("main") as SmaMain
	if main != null:
		main.open_ticker(ticker)


func _render_comparison(box: VBoxContainer) -> void:
	var companies: Dictionary = game.exchange.state["companies"]
	var bars: Array = companies[_selected]["series"]["daily"]
	var market: Array = companies["MKT"]["series"]["daily"]
	# Join completed sessions by date, even when an old save has gaps.
	var dates := []
	var prices := []
	var benchmark := []
	var j := market.size() - 1
	for i in range(bars.size() - 1, -1, -1):
		var date := String(bars[i]["d"])
		while j >= 0 and String(market[j]["d"]) > date:
			j -= 1
		if j < 0 or dates.size() >= 60:
			break
		if market[j]["d"] == date and bars[i]["c"] > 0 and market[j]["c"] > 0:
			dates.push_front(date)
			prices.push_front(float(bars[i]["c"]))
			benchmark.push_front(float(market[j]["c"]))
	var head := SmaKit.flow(8)
	head.add_child(SmaKit.label(I18n.t("etf.comparison"), 14))
	head.add_child(SmaKit.button(I18n.t("etf.chartDesk"), _open_chart.bind(_selected)))
	box.add_child(head)
	if dates.size() < 2:
		return
	for series: Array in [prices, benchmark]:
		var base := float(series[0])
		for i in series.size():
			series[i] = (float(series[i]) / base - 1.0) * 100.0
	var chart := SmaLineChart.new()
	chart.name = "EtfComparisonChartCard"
	chart.zero_line = true
	chart.set_series(prices, Color("#5eead4"), "pct", dates.front(), dates.back())
	chart.set_x_labels(dates, _selected)
	var legend := SmaKit.flow(12)
	legend.add_child(SmaKit.label(_selected + "  " + SmaFormat.pct(prices.back()), 12, SmaUiTheme.ACCENT))
	if _selected != "MKT":
		chart.set_overlay_series(benchmark, SmaUiTheme.GOLD, "MKT")
		legend.add_child(SmaKit.label("MKT  " + SmaFormat.pct(benchmark.back()), 12,
			SmaUiTheme.TEXT if SmaUiTheme.mode == "light" else SmaUiTheme.GOLD))
	box.add_child(legend)
	box.add_child(chart)
