## Portfolio: account summary, equity curve, risk metrics, clickable long/short
## books, derivatives/multi-asset holdings and fill ledger.
class_name SmaPortfolioScreen
extends SmaScreen

const REFRESH_INTERVAL_MS := 350
const SECTOR_COLORS := ["#7dd3fc", "#5eead4", "#c4b5fd", "#fbbf24", "#fda4af", "#bef264",
	"#d8b4fe", "#fdba74", "#93c5fd", "#fb7185", "#86efac"]

var _stat_values: Dictionary = {}
var _risk_values: Dictionary = {}
var _risk_level_label: Label
var _risk_coach_host: VBoxContainer
var _risk_coach_sig := ""
var _diag_radar: SmaRadarChart
var _diag_archetype: Label
var _diag_metrics: Label
var _diag_biases_box: FlowContainer
var _diag_comment: Label
var _equity_chart: SmaLineChart
var _equity_meta: Label
var _equity_mode := "equity"
var _equity_tabs := {}
var _exposure_labels := {}
var _sector_segments := {}
var _sector_legend: Label
var _stress_controls := {}
var _stress_presets := {}
var _stress_result: Label
var _stress_breakdown: Label
var _stress_guidance: Label
var _long_box: VBoxContainer
var _short_box: VBoxContainer
var _other_box: VBoxContainer
var _fills_box: VBoxContainer
var _journal_summary_box: FlowContainer
var _page_scroll: ScrollContainer
var _journal_card: Control
var _journal_highlight: Label
var _status_label: Label
var _last_rebuild := 0
var _book_signatures := {}
var _book_cells := {}
var _other_sig: Array = []
var _other_cells: Array = []
var _bias_sig: Array = []
var _book_headers: Array[MarginContainer] = []
var _fills_sig := ""
var _mobile_layout := false
var _stats_grid: GridContainer
var _risk_grid: GridContainer
var _diag_root: BoxContainer
var _diag_head: BoxContainer
var _stress_field_labels: Array[Label] = []


func set_mobile_layout(enabled: bool) -> void:
	if enabled == _mobile_layout:
		return
	_mobile_layout = enabled
	if _stats_grid != null:
		_stats_grid.columns = 2 if enabled else 4
	if _risk_grid != null:
		_risk_grid.columns = 2 if enabled else 5
	if _diag_root != null:
		_diag_root.vertical = enabled
	if _diag_head != null:
		_diag_head.vertical = enabled
	if _equity_chart != null:
		_equity_chart.custom_minimum_size.x = 240.0 if enabled else 320.0
	for field in _stress_field_labels:
		field.custom_minimum_size.x = 92.0 if enabled else 132.0
	_fills_sig = ""
	if built:
		SmaKit.set_touch_targets(self, enabled)
		SmaKit.set_mobile_wrap(self, enabled)
		if game != null and game.started:
			refresh("layout")


func _build() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var root := SmaKit.vbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var scroll := SmaKit.scroll()
	_page_scroll = scroll
	root.add_child(scroll)
	var content := SmaKit.vbox(12)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)

	var heading := SmaKit.vbox(2)
	heading.add_child(SmaKit.title(I18n.t("portfolio.title"), 22))
	heading.add_child(SmaKit.muted(I18n.t("portfolio.subtitle")))
	content.add_child(heading)

	var stats_card := SmaKit.card(12)
	var grid := GridContainer.new()
	grid.columns = 2 if _mobile_layout else 4
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 12)
	_stats_grid = grid
	stats_card.add_child(grid)
	for key in ["equity", "cash", "buying_power", "maintenance", "realized", "fees", "day_pnl", "margin_status"]:
		var box := SmaKit.vbox(1)
		box.add_child(SmaKit.caption(I18n.t("portfolio.%s" % key)))
		var value := SmaKit.label("—", 17)
		box.add_child(value)
		_stat_values[key] = value
		if key == "margin_status":
			_status_label = value
		grid.add_child(box)
	content.add_child(stats_card)

	var chart_card := SmaKit.card(12)
	var chart_box := SmaKit.vbox(6)
	chart_card.add_child(chart_box)
	var chart_head := SmaKit.flow(8)
	chart_head.add_child(SmaKit.label(I18n.t("portfolio.equityCurve"), 13))
	_equity_meta = SmaKit.caption("")
	chart_head.add_child(_equity_meta)
	chart_box.add_child(chart_head)
	var tabs := SmaKit.flow(6)
	var tab_group := ButtonGroup.new()
	for mode in ["equity", "benchmark", "drawdown"]:
		var button := SmaKit.toggle(I18n.t("portfolio.chart.%s" % mode), tab_group)
		button.set_pressed_no_signal(mode == _equity_mode)
		button.pressed.connect(_select_equity_mode.bind(mode))
		_equity_tabs[mode] = button
		tabs.add_child(button)
	chart_box.add_child(tabs)
	_equity_chart = SmaLineChart.new()
	_equity_chart.custom_minimum_size = Vector2(240 if _mobile_layout else 320, 140)
	chart_box.add_child(_equity_chart)
	content.add_child(chart_card)

	var risk_card := SmaKit.card(12)
	risk_card.name = "PortfolioRiskCard"
	var risk_box := SmaKit.vbox(5)
	risk_card.add_child(risk_box)
	var risk_head := SmaKit.hbox(8)
	risk_head.add_child(SmaKit.label(I18n.t("portfolio.riskTitle"), 13))
	_risk_level_label = SmaKit.caption("")
	risk_head.add_child(SmaKit.hspacer())
	risk_head.add_child(_risk_level_label)
	risk_box.add_child(risk_head)
	_risk_coach_host = SmaKit.vbox(5)
	_risk_coach_host.name = "PortfolioRiskCoachHost"
	risk_box.add_child(_risk_coach_host)
	var risk_grid := GridContainer.new()
	risk_grid.columns = 2 if _mobile_layout else 5
	risk_grid.add_theme_constant_override("h_separation", 18)
	risk_grid.add_theme_constant_override("v_separation", 8)
	_risk_grid = risk_grid
	for key in ["annualVol", "maxDrawdown", "exposure", "hhi", "largest"]:
		var box := SmaKit.vbox(1)
		box.add_child(SmaKit.caption(I18n.t("portfolio.%s" % key)))
		var value := SmaKit.label("—", 15)
		box.add_child(value)
		_risk_values[key] = value
		risk_grid.add_child(box)
	risk_box.add_child(risk_grid)
	var risk_note := SmaKit.muted(I18n.t("portfolio.riskNote"), 10)
	risk_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	risk_box.add_child(risk_note)
	content.add_child(risk_card)
	content.add_child(_build_exposure())
	content.add_child(_build_stress_lab())

	var diag_card := SmaKit.card(12)
	var diag_root := BoxContainer.new()
	diag_root.vertical = _mobile_layout
	diag_root.add_theme_constant_override("separation", 14)
	_diag_root = diag_root
	diag_card.add_child(diag_root)
	_diag_radar = SmaRadarChart.new()
	diag_root.add_child(_diag_radar)
	var diag_info := SmaKit.vbox(6)
	diag_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diag_head = BoxContainer.new()
	_diag_head.vertical = _mobile_layout
	_diag_head.add_theme_constant_override("separation", 6)
	var diag_title := SmaKit.label(I18n.t("diag.title"), 15, SmaUiTheme.GOLD)
	diag_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diag_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diag_head.add_child(diag_title)
	_diag_archetype = SmaKit.label("—", 13, SmaUiTheme.ACCENT)
	_diag_head.add_child(_diag_archetype)
	diag_info.add_child(_diag_head)
	_diag_metrics = SmaKit.caption("")
	_diag_metrics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diag_info.add_child(_diag_metrics)
	_diag_biases_box = SmaKit.flow(6)
	diag_info.add_child(_diag_biases_box)
	_diag_comment = SmaKit.muted("", 12)
	_diag_comment.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diag_info.add_child(_diag_comment)
	diag_root.add_child(diag_info)
	content.add_child(diag_card)

	var long_section := _table_section("portfolio.positions", ["market.ticker", "market.company",
		"common.qty", "portfolio.avg_cost", "market.last", "portfolio.market_value",
		"portfolio.unrealized"], [0.7, 1.8, 0.8, 0.9, 0.9, 1.1, 1.1], true)
	content.add_child(long_section["card"])
	_long_box = long_section["body"]
	var short_section := _table_section("portfolio.shorts", ["market.ticker", "market.company",
		"common.qty", "portfolio.avg_price", "market.last", "portfolio.market_value",
		"portfolio.unrealized"], [0.7, 1.8, 0.8, 0.9, 0.9, 1.1, 1.1], false)
	content.add_child(short_section["card"])
	_short_box = short_section["body"]

	var other_card := SmaKit.card(10)
	var other_wrap := SmaKit.vbox(6)
	other_card.add_child(other_wrap)
	var other_head := SmaKit.flow(8)
	other_head.add_child(SmaKit.label(I18n.t("portfolio.otherAssets"), 13))
	other_head.add_child(SmaKit.caption(I18n.t("portfolio.otherAssetsHint")))
	other_wrap.add_child(other_head)
	_other_box = SmaKit.vbox(4)
	other_wrap.add_child(_other_box)
	content.add_child(other_card)

	var fills_card := SmaKit.card(10)
	_journal_card = fills_card
	var fills_wrap := SmaKit.vbox(6)
	fills_card.add_child(fills_wrap)
	var fills_title := SmaKit.label(I18n.t("journal.title"), 14, SmaUiTheme.GOLD)
	fills_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fills_wrap.add_child(fills_title)
	_journal_highlight = SmaKit.caption("")
	_journal_highlight.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fills_wrap.add_child(_journal_highlight)
	_journal_summary_box = SmaKit.flow(6)
	fills_wrap.add_child(_journal_summary_box)
	var fills_header := SmaKit.header_row(["common.day", "market.ticker", "common.side",
		"common.qty", "common.price", "portfolio.realized", "journal.colSetup"],
		[0.8, 0.7, 0.7, 0.7, 0.8, 1.0, 2.2])
	fills_header.custom_minimum_size.y = 24
	fills_wrap.add_child(fills_header)
	var fills_scroll := SmaKit.scroll(210)
	_fills_box = SmaKit.vbox(4)
	_fills_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fills_scroll.add_child(_fills_box)
	fills_wrap.add_child(fills_scroll)
	content.add_child(fills_card)


func _build_exposure() -> Control:
	var card := SmaKit.card(12)
	var body := SmaKit.vbox(6)
	card.add_child(body)
	body.add_child(SmaKit.label(I18n.t("portfolio.exposureTitle"), 14))
	var metrics := SmaKit.flow(14)
	body.add_child(metrics)
	for key in ["stockLong", "stockShort", "etfValue", "futuresNotional", "optionValue",
			"netExposure", "leverage", "beta", "delta", "gamma", "theta", "vega"]:
		var metric := SmaKit.vbox(2)
		metric.add_child(SmaKit.caption(I18n.t("portfolio.measure.%s" % key)))
		var value := SmaKit.label("—", 13)
		metric.add_child(value)
		_exposure_labels[key] = value
		metrics.add_child(metric)
	var stack := SmaKit.hbox(0)
	stack.custom_minimum_size.y = 12.0
	body.add_child(stack)
	var sectors := SmaCompanyCatalog.sectors()
	for index in sectors.size():
		var segment := ColorRect.new()
		segment.color = Color(SECTOR_COLORS[index % SECTOR_COLORS.size()])
		segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		segment.mouse_filter = Control.MOUSE_FILTER_STOP
		stack.add_child(segment)
		_sector_segments[sectors[index]] = segment
	_sector_legend = SmaKit.muted("", 10)
	_sector_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_sector_legend)
	return card


func _build_stress_lab() -> Control:
	var card := SmaKit.card(12)
	var body := SmaKit.vbox(6)
	card.add_child(body)
	body.add_child(SmaKit.label(I18n.t("portfolio.stressTitle"), 14))
	var presets := SmaKit.flow(6)
	for preset in SmaRiskLab.PRESETS:
		var button := SmaKit.button(I18n.t("portfolio.stress.%s" % preset), _apply_stress_preset.bind(preset))
		_stress_presets[preset] = button
		presets.add_child(button)
	body.add_child(presets)
	for spec in [["marketPct", -40.0, 40.0], ["techExtraPct", -50.0, 50.0],
			["rateBps", -300.0, 300.0], ["ivPct", -90.0, 100.0]]:
		var key: String = spec[0]
		var row := SmaKit.hbox(6)
		var field := SmaKit.caption(I18n.t("portfolio.shock.%s" % key))
		field.custom_minimum_size.x = 92 if _mobile_layout else 132
		_stress_field_labels.append(field)
		row.add_child(field)
		var slider := HSlider.new()
		slider.min_value = spec[1]
		slider.max_value = spec[2]
		slider.step = 1.0
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.accessibility_name = field.text
		row.add_child(slider)
		var number := SmaKit.caption("0")
		number.custom_minimum_size.x = 48
		row.add_child(number)
		body.add_child(row)
		_stress_controls[key] = [slider, number]
		slider.value_changed.connect(func(_value: float): _update_stress_lab())
	_stress_result = SmaKit.label("", 13)
	_stress_breakdown = SmaKit.muted("", 11)
	_stress_guidance = SmaKit.muted("", 11)
	for line in [_stress_result, _stress_breakdown, _stress_guidance]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(line)
	var shortcuts := SmaKit.flow(6)
	shortcuts.add_child(SmaKit.button(I18n.t("portfolio.hedgeOptions"), _open_hedge_desk.bind("options")))
	shortcuts.add_child(SmaKit.button(I18n.t("portfolio.hedgeFutures"), _open_hedge_desk.bind("futures")))
	body.add_child(shortcuts)
	return card


func _open_hedge_desk(screen: String) -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null:
		main.open_ticker("MKT", screen)


func _apply_stress_preset(preset: String) -> void:
	for key in _stress_controls:
		_stress_controls[key][0].set_value_no_signal(SmaRiskLab.PRESETS[preset].get(key, 0.0))
	_update_stress_lab()


func _update_stress_lab() -> void:
	if game == null or game.exchange == null or _stress_result == null:
		return
	var shock := {}
	for key in _stress_controls:
		var value: float = _stress_controls[key][0].value
		shock[key] = value
		_stress_controls[key][1].text = SmaFormat.num(value, 0) if key == "rateBps" else SmaFormat.pct(value, 0)
	var estimate := SmaRiskLab.stress_test(game.exchange.state, shock)
	_stress_result.text = I18n.t("portfolio.stressResult", {
		"equity": SmaFormat.money(estimate["projectedEquity"]),
		"pnl": SmaFormat.signed_money(estimate["pnl"]),
		"cushion": SmaFormat.signed_money(estimate["maintenanceExcess"]),
	})
	var items: Array[String] = []
	for key in estimate["assetPnl"]:
		var pnl: float = estimate["assetPnl"][key]
		if absf(pnl) >= 0.01:
			items.append("%s %s" % [I18n.t("portfolio.stressAsset.%s" % key), SmaFormat.signed_money(pnl)])
	for sector in estimate["sectorPnl"]:
		var pnl: float = estimate["sectorPnl"][sector]
		if absf(pnl) >= 0.01:
			items.append("%s %s" % [SmaKit.sector_label(sector), SmaFormat.signed_money(pnl)])
	_stress_breakdown.text = " · ".join(items)
	_stress_breakdown.visible = not items.is_empty()
	_stress_guidance.text = I18n.t(estimate["guidanceKey"])
	_stress_result.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE \
		if estimate["triggersMarginCall"] else SmaUiTheme.TEXT)


func _update_exposure() -> void:
	var stats := SmaRiskLab.portfolio_exposure(game.exchange.state)
	for key in _exposure_labels:
		var value: float = stats[key]
		var dollars: bool = key in ["stockLong", "stockShort", "etfValue", "futuresNotional", "optionValue", "netExposure"]
		_exposure_labels[key].text = SmaFormat.money(value) if dollars else SmaFormat.num(value, 2)
	var labels: Array[String] = []
	for row: Dictionary in stats["sectorWeights"]:
		var segment: ColorRect = _sector_segments[row["sector"]]
		var fraction: float = row["weight"]
		segment.visible = fraction > 0.0
		if segment.visible:
			segment.size_flags_stretch_ratio = fraction
			segment.tooltip_text = "%s %s" % [SmaKit.sector_label(row["sector"]), SmaFormat.pct_plain(fraction * 100.0, 1)]
			labels.append(segment.tooltip_text)
	_sector_legend.text = " · ".join(labels) if not labels.is_empty() else I18n.t("portfolio.noSectorExposure")


func _table_section(title_key: String, columns: Array, ratios: Array, expand: bool) -> Dictionary:
	var card := SmaKit.card(10)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	var head := SmaKit.hbox(8)
	var title := SmaKit.label(I18n.t(title_key), 13)
	title.custom_minimum_size.x = 160
	head.add_child(title)
	head.add_child(SmaKit.hspacer())
	box.add_child(head)
	var header := MarginContainer.new()
	header.add_theme_constant_override("margin_left", 6)
	header.add_child(SmaKit.header_row(columns, ratios, [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT,
		HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
		HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
	_book_headers.append(header)
	header.custom_minimum_size.y = 24
	box.add_child(header)
	var scroll := SmaKit.scroll(140 if expand else 110)
	var body := SmaKit.vbox(2)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	box.add_child(scroll)
	return {"card": card, "body": body}


func refresh(reason: String = "") -> void:
	if game == null or not game.started or game.exchange == null:
		return
	if reason == "" and Time.get_ticks_msec() - _last_rebuild < REFRESH_INTERVAL_MS:
		return
	_last_rebuild = Time.get_ticks_msec()
	_update_stats()
	_update_equity_curve()
	_update_risk()
	_update_exposure()
	_update_stress_lab()
	_update_diagnostics()
	_update_long()
	_update_short()
	_update_other_assets()
	_update_fills()
	if _mobile_layout:
		SmaKit.set_mobile_wrap(self, true)


func on_tick() -> void:
	refresh()


func _update_stats() -> void:
	var exchange: SmaExchange = game.exchange
	var account: Dictionary = exchange.state["account"]
	var snapshot := SmaMargin.margin_snapshot(exchange.state)
	var equity := exchange.equity()
	var day_start := _day_start_equity()
	var day_pnl := equity - day_start
	_stat_values["equity"].text = SmaFormat.money(equity)
	_stat_values["cash"].text = SmaFormat.money(float(account["cash"]))
	_stat_values["buying_power"].text = SmaFormat.money(game.effective_buying_power())
	_stat_values["maintenance"].text = SmaFormat.money(float(snapshot["maintenanceExcess"]))
	_stat_values["realized"].text = SmaFormat.signed_money(float(account["realizedPnl"]))
	_stat_values["realized"].add_theme_color_override("font_color",
		SmaKit.value_color(float(account["realizedPnl"])))
	_stat_values["fees"].text = SmaFormat.money(float(account["fees"]))
	_stat_values["day_pnl"].text = SmaFormat.signed_money(day_pnl)
	_stat_values["day_pnl"].add_theme_color_override("font_color", SmaKit.value_color(day_pnl))
	var status := String(snapshot["status"])
	_status_label.text = I18n.t("portfolio.margin_%s" % status)
	if status == "ok":
		_status_label.add_theme_color_override("font_color", SmaUiTheme.POSITIVE)
	elif status == "call":
		_status_label.add_theme_color_override("font_color", SmaUiTheme.WARNING)
	else:
		_status_label.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)


func _select_equity_mode(mode: String) -> void:
	_equity_mode = mode
	_update_equity_curve()


func _update_equity_curve() -> void:
	if _equity_chart == null:
		return
	var account: Dictionary = game.exchange.state["account"]
	var history: Array = account.get("equityHistory", [])
	var current_equity: float = game.get_equity()
	var today: int = game.get_day()
	var series := history.filter(func(point): return is_finite(float(point.get("equity", 0.0))))
	series.append({"day": today, "equity": current_equity,
		"benchmark": float(game.exchange.state["companies"].get("MKT", {}).get("last", 0.0))})
	var dates := series.map(func(point): return SmaCalendar.iso_date(int(point.get("day", today))))
	_equity_chart.set_overlay_series([], SmaUiTheme.GOLD)
	_equity_chart.set_zero_line(_equity_mode != "equity")
	if _equity_mode != "equity":
		var result := SmaRiskLab.benchmark_series(series)
		if _equity_mode == "drawdown":
			_equity_chart.set_series(result["drawdownPct"], SmaUiTheme.CRT_NEGATIVE, "pct",
				dates.front(), dates.back())
			_equity_chart.set_x_labels(dates, I18n.t("portfolio.chart.drawdown"))
			_equity_meta.text = I18n.t("portfolio.drawdownReadout", {
				"current": SmaFormat.pct(result["currentDrawdownPct"], 2),
				"max": SmaFormat.pct(result["maxDrawdownPct"], 2),
			})
		elif result["benchmarkPct"].is_empty():
			_equity_chart.set_series([])
			_equity_chart.set_x_labels([])
			_equity_meta.text = I18n.t("portfolio.benchmarkPending")
		else:
			var comparison_dates := dates.slice(int(result["compareStart"]))
			_equity_chart.set_series(result["equityPct"], SmaUiTheme.ACCENT, "pct",
				comparison_dates.front(), comparison_dates.back())
			_equity_chart.set_x_labels(comparison_dates, I18n.t("lineChart.accountReturn"))
			_equity_chart.set_overlay_series(result["benchmarkPct"], SmaUiTheme.GOLD, "MKT")
			_equity_meta.text = I18n.t("portfolio.benchmarkReadout", {
				"alpha": SmaFormat.pct(result["alphaPct"], 2),
				"sharpe": SmaFormat.num(result["sharpe"], 2) if result["sharpe"] != null else "—",
			})
		return
	var values := series.map(func(point): return float(point.get("equity", 0.0)))
	if values.size() == 1:
		values.push_front(float(account.get("initialCash", current_equity)))
		dates.push_front(SmaCalendar.iso_date(0))
	var total_ret: float = game.trading_return_pct()
	var line_color := SmaKit.value_color(total_ret) if absf(total_ret) > 0.001 else SmaUiTheme.ACCENT
	_equity_chart.set_series(values, line_color, "money",
		dates.front(), dates.back())
	_equity_chart.set_x_labels(dates, I18n.t("portfolio.equity"))
	_equity_meta.text = "%s %s · %s %s" % [
		I18n.t("dashboard.sinceStart"), SmaFormat.pct(total_ret, 2),
		I18n.t("market.index"), SmaFormat.pct(game.market_index_change(), 2),
	]


func _update_risk() -> void:
	var risk: Dictionary = game.portfolio_risk()
	if risk.is_empty():
		return
	_risk_values["annualVol"].text = SmaFormat.pct_plain(float(risk["annualVolPct"]), 1) \
		if bool(risk["hasVolatility"]) else "—"
	_risk_values["maxDrawdown"].text = SmaFormat.pct_plain(float(risk["maxDrawdownPct"]), 1)
	_risk_values["exposure"].text = SmaFormat.pct_plain(float(risk["exposurePct"]), 1)
	_risk_values["hhi"].text = SmaFormat.num(float(risk["hhi"]), 0)
	_risk_values["largest"].text = SmaFormat.pct_plain(float(risk["largestPct"]), 1)
	var level := String(risk["riskLevel"])
	_risk_level_label.text = I18n.t("portfolio.risk_%s" % level)
	if level == "high":
		_risk_level_label.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)
	elif level == "medium":
		_risk_level_label.add_theme_color_override("font_color", SmaUiTheme.WARNING)
	else:
		_risk_level_label.add_theme_color_override("font_color", SmaUiTheme.POSITIVE)
	if _risk_coach_host != null:
		var dd_pct := float(risk["maxDrawdownPct"])
		var largest_pct := float(risk["largestPct"])
		var sig := "%s|%d|%d" % [level, roundi(dd_pct), roundi(largest_pct)]
		if sig != _risk_coach_sig:
			_risk_coach_sig = sig
			SmaKit.clear_children(_risk_coach_host)
			var ratio := 0.92 if level == "high" else (0.56 if level == "medium" else 0.22)
			var bar_col := SmaUiTheme.NEGATIVE if level == "high" else (SmaUiTheme.WARNING if level == "medium" else SmaUiTheme.POSITIVE)
			var rbar := SmaKit.pressure_bar(ratio, bar_col, SmaUiTheme.BORDER, level == "high" and not bool(game.settings.get("reducedMotion", false)))
			rbar.name = "PortfolioRiskBar"
			_risk_coach_host.add_child(rbar)
			var mood := "crisis" if level == "high" else ("focus" if level == "medium" else "calm")
			var line := I18n.t("portfolio.coach.%s" % level, {
				"dd": SmaFormat.pct_plain(dd_pct, 1),
				"largest": SmaFormat.pct_plain(largest_pct, 0),
			})
			var strip := SmaKit.coach_strip("su_he", mood, line, 36)
			strip.name = "PortfolioRiskStrip"
			_risk_coach_host.add_child(strip)


func _update_diagnostics() -> void:
	if _diag_radar == null or game == null:
		return
	var diag: Dictionary = game.behavioral_diagnostics()
	if diag.is_empty():
		return
	var sc: Dictionary = diag.get("scores", {})
	var m: Dictionary = diag.get("metrics", {})
	var grade := String(diag.get("grade", "B"))
	var overall := float(diag.get("overallScore", 75.0))
	_diag_radar.set_data([
		{"label": I18n.t("diag.axis.disposition"), "value": float(sc.get("disposition", 75.0))},
		{"label": I18n.t("diag.axis.chaseControl"), "value": float(sc.get("chaseControl", 75.0))},
		{"label": I18n.t("diag.axis.overtrading"), "value": float(sc.get("overtrading", 75.0))},
		{"label": I18n.t("diag.axis.sizing"), "value": float(sc.get("sizing", 75.0))},
		{"label": I18n.t("diag.axis.risk"), "value": float(sc.get("risk", 75.0))},
	], grade, overall)
	_diag_archetype.text = "%s · %s (%d)" % [
		I18n.t(String(diag.get("archetypeKey", "diag.archetype.calmObserver"))),
		grade, int(round(overall)),
	]
	_diag_metrics.text = I18n.t("diag.metricsLine", {
		"winDays": SmaFormat.num(float(m.get("avgWinHoldDays", 0.0)), 1),
		"lossDays": SmaFormat.num(float(m.get("avgLossHoldDays", 0.0)), 1),
		"payoff": SmaFormat.num(float(m.get("payoffRatio", 1.0)), 2),
		"feeDrag": SmaFormat.pct_plain(float(m.get("feeDragPct", 0.0)), 2),
		"tpd": SmaFormat.num(float(m.get("tradesPerDay", 0.0)), 1),
	})
	var biases: Array = diag.get("biases", [])
	var signature := _display_key()
	for bias in biases:
		signature.append([bias.get("id"), bias.get("severity")])
	if signature != _bias_sig:
		_bias_sig = signature
		SmaKit.clear_children(_diag_biases_box)
		if biases.is_empty():
			_diag_biases_box.add_child(SmaKit.badge(I18n.t("diag.noBiases"),
				SmaUiTheme.BG_DEEP, SmaUiTheme.POSITIVE))
		else:
			for b in biases:
				var bid := String(b.get("id", ""))
				var high := String(b.get("severity", "medium")) == "high"
				_diag_biases_box.add_child(SmaKit.badge(
					I18n.t("diag.bias.%s" % bid),
					SmaUiTheme.BG_DEEP,
					SmaUiTheme.NEGATIVE if high else SmaUiTheme.WARNING))
	_diag_comment.text = "%s：%s" % [
		I18n.t(String(diag.get("mentorSpeakerKey", "story.char.lin_lan.name"))),
		I18n.t(String(diag.get("mentorCommentKey", "diag.comment.calmObserver"))),
	]


func _day_start_equity() -> float:
	var exchange: SmaExchange = game.exchange
	var history: Array = exchange.state["account"]["equityHistory"]
	var day := int(exchange.state["dayIndex"])
	var value := float(exchange.state["account"]["initialCash"])
	for point in history:
		if int(point.get("day", 0)) < day:
			value = float(point.get("equity", value))
	return value


func _clickable_row(inner: Control, callback: Callable) -> PanelContainer:
	var panel := PanelContainer.new()
	var row_rim := Color("#c49a68") if SmaUiTheme.mode == "light" else Color("#090f1d")
	panel.add_theme_stylebox_override("panel", SmaPixelArt.row_box(SmaUiTheme.PANEL_ALT, row_rim, 6, 4))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.mouse_entered.connect(func(): panel.self_modulate = Color(1.16, 1.16, 1.16))
	panel.mouse_exited.connect(func(): panel.self_modulate = Color.WHITE)
	panel.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			callback.call())
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(inner)
	return panel


func _open_ticker(ticker: String) -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main == null or not main.has_method("navigate"):
		return
	if SmaEtfs.is_etf(ticker):
		game.select_ticker(ticker)
		main.navigate("etf")
		if main._screens.has("etf"):
			main._screens["etf"]._selected = ticker
			main._screens["etf"].refresh()
	else:
		main.open_ticker(ticker)


func _open_screen(screen_id: String) -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null and main.has_method("navigate"):
		main.navigate(screen_id)


func _display_key() -> Array:
	return [SmaUiTheme.mode, SmaUiTheme.color_scheme, I18n.locale, _mobile_layout, SmaUiTheme.font_preset]


func _update_long() -> void:
	_update_book(_long_box, game.exchange.position_rows(), false)


func _update_short() -> void:
	_update_book(_short_box, game.exchange.short_rows(), true)


func _update_book(box: VBoxContainer, rows: Array, short: bool) -> void:
	var basis := "avgPrice" if short else "avgCost"
	var holdings := {}
	for row in rows:
		var ticker: String = row["ticker"]
		var available: int = game.manual_available_short_shares(ticker) if short else game.manual_available_shares(ticker)
		holdings[ticker] = [available, row["qty"], row[basis], row["name"]]
	var signature := [_display_key(), holdings]
	if signature != _book_signatures.get(short, []):
		_book_signatures[short] = signature
		_book_cells[short] = {}
		SmaKit.clear_children(box)
		var header := _book_headers[int(short)]
		header.visible = not _mobile_layout
		var scroll := box.get_parent() as ScrollContainer
		scroll.custom_minimum_size.y = 110 if short else 140
		if rows.is_empty():
			box.add_child(SmaKit.muted(I18n.t("portfolio.no_shorts" if short else "portfolio.no_positions")))
		for row in rows:
			var ticker: String = row["ticker"]
			_book_cells[short][ticker] = _build_position(box, row, short, holdings[ticker][0])
		if _mobile_layout:
			SmaKit.set_touch_targets(box, true)
			if not rows.is_empty():
				scroll.custom_minimum_size.y = box.get_child(0).get_combined_minimum_size().y + 4
		else:
			var width := 0.0
			for outer in box.get_children():
				if outer is HBoxContainer:
					width = maxf(width, outer.get_child(1).get_combined_minimum_size().x)
			for outer in box.get_children():
				if outer is HBoxContainer:
					outer.get_child(1).custom_minimum_size.x = width
			header.add_theme_constant_override("margin_right", ceili(width) + 10)
	# Quotes can change the market-value ranking without changing the holdings.
	for i in rows.size():
		var row: Dictionary = rows[i]
		var cells: Dictionary = _book_cells[short][row["ticker"]]
		if cells.outer.get_index() != i:
			box.move_child(cells.outer, i)
		cells.last.text = SmaFormat.num(row["last"], 2)
		_mark_values(cells, row["marketValue"], row["unrealized"])


func _build_position(box: VBoxContainer, row: Dictionary, short: bool, manual_qty: int) -> Dictionary:
	var ticker: String = row["ticker"]
	var side := "cover" if short else "sell"
	var outer := SmaKit.adaptive_stack(_mobile_layout, 4)
	var color := SmaUiTheme.NEGATIVE if short else SmaUiTheme.ACCENT
	var qty := SmaFormat.quantity(row["qty"])
	var avg := SmaFormat.num(row["avgPrice" if short else "avgCost"], 2)
	var cells := {"outer": outer}
	var content: Control
	if _mobile_layout:
		var stack := SmaKit.vbox(2)
		stack.add_child(SmaKit.data_row([ticker, row["name"], qty], [1, 2, 0.6], [color]))
		for pair in [["portfolio.avg_price" if short else "portfolio.avg_cost", avg, ""],
				["market.last", "", "last"], ["portfolio.market_value", "", "value"],
				["portfolio.unrealized", "", "pnl"]]:
			var line := SmaKit.data_row([I18n.t(pair[0]), pair[1]], [1, 1], [SmaUiTheme.MUTED],
				[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT])
			stack.add_child(line)
			if pair[2] != "":
				cells[pair[2]] = line.get_child(1)
		content = stack
	else:
		var line := SmaKit.data_row([ticker, row["name"], qty, avg, "", "", ""],
			[0.7, 1.8, 0.8, 0.9, 0.9, 1.1, 1.1],
			[color, SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.MUTED],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT])
		cells.last = line.get_child(4)
		cells.value = line.get_child(5)
		cells.pnl = line.get_child(6)
		content = line
	var row_btn := _clickable_row(content, _open_ticker.bind(ticker))
	row_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(row_btn)
	var actions := SmaKit.hbox(6)
	actions.size_flags_horizontal = Control.SIZE_SHRINK_END
	outer.add_child(actions)
	if manual_qty >= 2:
		var half_b := SmaKit.button(I18n.t("trade.closeHalf"),
			_quick_portfolio_close.bind(ticker, side, int(floor(manual_qty / 2.0))))
		SmaKit.set_small_font(half_b, 10)
		actions.add_child(half_b)
	var all_b := SmaKit.button(I18n.t("trade.closeAll"), _quick_portfolio_close.bind(ticker, side, manual_qty))
	all_b.disabled = manual_qty <= 0
	SmaKit.set_small_font(all_b, 10)
	actions.add_child(all_b)
	box.add_child(outer)
	return cells


func _mark_values(cells: Dictionary, value: float, pnl: float) -> void:
	cells.value.text = SmaFormat.money(value)
	cells.pnl.text = SmaFormat.signed_money(pnl)
	cells.pnl.add_theme_color_override("font_color", SmaKit.value_color(pnl))


func _quick_portfolio_close(ticker: String, side: String, qty: int) -> void:
	if game == null or qty <= 0:
		return
	game.submit_order({"ticker": ticker, "side": side, "type": "market", "qty": qty})
	refresh("quick_close")


func _update_other_assets() -> void:
	var entries: Array = []
	for opt in game.option_rows():
		var qty := int(opt.get("qty", 0))
		var label := "%s %s %s (D%d)" % [
			String(opt.get("ticker", "")),
			String(opt.get("type", "")).to_upper(),
			SmaFormat.num(float(opt.get("strike", 0.0)), 2),
			int(opt.get("expiryDay", 0)),
		]
		entries.append({"cat": I18n.t("nav.options"), "label": label, "qty": "%d" % qty,
			"value": float(opt.get("marketValue", 0.0)), "pnl": float(opt.get("unrealized", 0.0)),
			"screen": "options"})
	for fut in game.futures_rows():
		var label := "%s %s (D%d)" % [
			String(fut.get("ticker", "")),
			String(fut.get("side", "")).to_upper(),
			int(fut.get("expiryDay", 0)),
		]
		entries.append({"cat": I18n.t("nav.futures"), "label": label,
			"qty": SmaFormat.quantity(float(fut.get("qty", 0))),
			"value": float(fut.get("notional", fut.get("margin", 0.0))),
			"pnl": float(fut.get("unrealized", 0.0)), "screen": "futures"})
	for pair in [
		[game.bond_rows(), "multiasset.bondValue"],
		[game.fx_rows(), "multiasset.fxValue"],
		[game.commodity_rows(), "multiasset.commodityValue"],
		[game.crypto_rows(), "multiasset.cryptoValue"],
	]:
		var cat := I18n.t(String(pair[1]))
		for row in pair[0]:
			entries.append({"cat": cat,
				"label": String(row.get("name", row.get("id", row.get("pair", "")))),
				"qty": SmaFormat.num(float(row.get("qty", row.get("units", 0.0))), 2),
				"value": float(row.get("value", 0.0)),
				"pnl": float(row.get("pnl", 0.0)), "screen": "multiasset"})
	var signature := _display_key()
	for item in entries:
		signature.append([item.cat, item.label, item.qty, item.screen])
	if signature == _other_sig:
		for i in entries.size():
			_mark_values(_other_cells[i], entries[i].value, entries[i].pnl)
		return
	_other_sig = signature
	_other_cells.clear()
	SmaKit.clear_children(_other_box)
	if entries.is_empty():
		_other_box.add_child(SmaKit.muted(I18n.t("portfolio.noOtherAssets"), 11))
		return
	_other_box.add_child(SmaKit.header_row(
		["portfolio.assetClass", "portfolio.instrument", "common.qty",
			"portfolio.market_value", "portfolio.unrealized"],
		[0.9, 1.8, 0.7, 1.0, 1.0],
		[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
	for item in entries:
		var pnl := float(item["pnl"])
		var line := SmaKit.data_row([
			String(item["cat"]), String(item["label"]), String(item["qty"]),
			SmaFormat.money(float(item["value"])), SmaFormat.signed_money(pnl),
		], [0.9, 1.8, 0.7, 1.0, 1.0], [
			SmaUiTheme.ACCENT, SmaUiTheme.TEXT, SmaUiTheme.MUTED,
			SmaUiTheme.TEXT, SmaKit.value_color(pnl),
		], [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT])
		_other_cells.append({"value": line.get_child(3), "pnl": line.get_child(4)})
		_other_box.add_child(_clickable_row(line, _open_screen.bind(String(item["screen"]))))


func _update_fills() -> void:
	var fills: Array = game.exchange.state["account"]["trades"]
	var jmap: Dictionary = game.journal_entries()
	var sig := "%d|%d|%d" % [fills.size(), hash(fills.back()) if not fills.is_empty() else 0, jmap.hash()]
	if sig == _fills_sig:
		return
	_fills_sig = sig
	_update_journal_summary()
	SmaKit.clear_children(_fills_box)
	if fills.is_empty():
		_fills_box.add_child(SmaKit.muted(I18n.t("portfolio.no_trades")))
		return
	var trip_lookup := {}
	for trip: Dictionary in SmaTradePostmortem.build_round_trips(fills, game.exchange.state.get("corporateActions", [])):
		var lots: Array = trip_lookup.get_or_add(trip["exitIndex"], [])
		lots.append(trip)
	var start := maxi(0, fills.size() - 12)
	for index in range(fills.size() - 1, start - 1, -1):
		var fill: Dictionary = fills[index]
		var fk := SmaJournal.fill_key(fill, index)
		var jentry: Dictionary = jmap.get(fk, {})
		var cur_tag := String(jentry.get("tag", ""))
		var cur_note := String(jentry.get("note", ""))
		var side := String(fill.get("action", fill.get("side", "")))
		var labels := {
			"openLong": I18n.t("trade.buy"), "closeLong": I18n.t("trade.sell"),
			"openShort": I18n.t("trade.short"), "closeShort": I18n.t("trade.cover"),
		}
		var side_text: String = String(labels.get(side, side))
		var side_color: Color = SmaUiTheme.POSITIVE if side == "openLong" or side == "closeShort" else SmaUiTheme.NEGATIVE
		var row: Container = SmaKit.vbox(4) if _mobile_layout else SmaKit.hbox(6)
		var data := SmaKit.data_row([
			"%s %s" % [String(fill.get("date", "")).substr(5), String(fill.get("time", "")).substr(0, 5)],
			String(fill.get("ticker", "")), side_text,
			SmaFormat.quantity(float(fill.get("qty", 0))),
			SmaFormat.num(float(fill.get("price", 0.0)), 2),
			SmaFormat.signed_money(float(fill.get("realized", 0.0))),
		], [0.8, 0.7, 0.7, 0.7, 0.8, 1.0], [
			SmaUiTheme.MUTED, SmaUiTheme.ACCENT, side_color, SmaUiTheme.TEXT,
			SmaUiTheme.TEXT, SmaKit.value_color(float(fill.get("realized", 0.0))),
		], [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT,
			HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT])
		data.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		data.size_flags_stretch_ratio = 4.7
		row.add_child(data)

		var jbox: Container = SmaKit.flow(4) if _mobile_layout else SmaKit.hbox(4)
		jbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		jbox.size_flags_stretch_ratio = 2.2
		var tag_sel := OptionButton.new()
		tag_sel.custom_minimum_size.x = 96 if _mobile_layout else 112
		tag_sel.clip_text = true
		tag_sel.add_item(I18n.t("journal.tagNone"))
		tag_sel.selected = 0
		for ti in SmaJournal.TAGS.size():
			var tdef: Dictionary = SmaJournal.TAGS[ti]
			tag_sel.add_item(I18n.t(String(tdef["labelKey"])))
			if String(tdef["id"]) == cur_tag:
				tag_sel.selected = ti + 1
		var note_edit := LineEdit.new()
		note_edit.text = cur_note
		note_edit.placeholder_text = I18n.t("journal.notePlaceholder")
		note_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		note_edit.custom_minimum_size.x = 96 if _mobile_layout else 110
		tag_sel.item_selected.connect(func(sel_idx: int):
			var chosen := "" if sel_idx <= 0 else String(SmaJournal.TAGS[sel_idx - 1]["id"])
			game.set_journal_entry(fk, chosen, note_edit.text)
			_fills_sig = ""
			_update_journal_summary())
		note_edit.text_submitted.connect(func(txt: String):
			var chosen := "" if tag_sel.selected <= 0 else String(SmaJournal.TAGS[tag_sel.selected - 1]["id"])
			game.set_journal_entry(fk, chosen, txt)
			_fills_sig = ""
			_update_journal_summary())
		note_edit.focus_exited.connect(func():
			var chosen := "" if tag_sel.selected <= 0 else String(SmaJournal.TAGS[tag_sel.selected - 1]["id"])
			if note_edit.text != cur_note:
				game.set_journal_entry(fk, chosen, note_edit.text)
				_fills_sig = ""
				_update_journal_summary())
		jbox.add_child(tag_sel)
		jbox.add_child(note_edit)
		if trip_lookup.has(index):
			var review_button := SmaKit.button(I18n.t("journal.postmortem.button"), _open_postmortem.bind(trip_lookup[index]))
			review_button.name = "TradePostmortem"
			jbox.add_child(review_button)
		row.add_child(jbox)
		_fills_box.add_child(row)


func show_trade_journal() -> void:
	if _page_scroll != null and _journal_card != null:
		_page_scroll.ensure_control_visible.call_deferred(_journal_card)


func _open_postmortem(trips: Array) -> void:
	var dialog := SmaPostmortemDialog.new()
	dialog.name = "TradePostmortemDialog"
	add_child(dialog)
	dialog.setup(game.exchange.state, trips)
	dialog.popup_centered_clamped(Vector2i(780, 510), 0.92)


func _update_journal_summary() -> void:
	if _journal_summary_box == null or game == null:
		return
	SmaKit.clear_children(_journal_summary_box)
	var sum: Dictionary = game.journal_summary()
	var rows: Array = sum.get("rows", [])
	if rows.is_empty():
		_journal_highlight.text = I18n.t("journal.emptyHint")
		return
	var best: Dictionary = sum.get("bestTag", {})
	var worst: Dictionary = sum.get("worstTag", {})
	var parts: Array[String] = []
	if not best.is_empty():
		parts.append(I18n.t("journal.bestEdge", {
			"tag": I18n.t(String(best["labelKey"])),
			"pnl": SmaFormat.signed_money(float(best["realizedPnl"])),
		}))
	if not worst.is_empty():
		parts.append(I18n.t("journal.worstLeak", {
			"tag": I18n.t(String(worst["labelKey"])),
			"pnl": SmaFormat.signed_money(float(worst["realizedPnl"])),
		}))
	_journal_highlight.text = " · ".join(parts) if not parts.is_empty() else I18n.t("journal.taggedCount", {
		"count": int(sum.get("taggedCount", 0)),
	})
	for r in rows:
		var rpnl := float(r["realizedPnl"])
		var txt := "%s (%d) %s" % [
			I18n.t(String(r["labelKey"])),
			int(r["count"]),
			SmaFormat.signed_money(rpnl),
		]
		var col := SmaKit.value_color(rpnl) if not is_zero_approx(rpnl) else SmaUiTheme.ACCENT
		_journal_summary_box.add_child(SmaKit.badge(txt, SmaUiTheme.PANEL_ALT, col))
