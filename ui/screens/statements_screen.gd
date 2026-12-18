## Read-only company statement view. Reports come from the deterministic
## quarterly model in SmaFundamentals; the page never invents live filings.
class_name SmaStatementsScreen
extends SmaScreen

var _body: VBoxContainer
var _ticker := "APLA"
var _quarter_index := 0
var _financial_chart: SmaFinancialChart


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
	if game == null or not game.started:
		return
	var tickers: Array = SmaCompanyCatalog.load_companies().keys()
	tickers.sort()
	if tickers.has(game.selected_ticker) and _ticker != game.selected_ticker:
		_ticker = game.selected_ticker
		_quarter_index = 0
	if not tickers.has(_ticker):
		_ticker = String(tickers[0])
	var history: Array = game.statement_history(_ticker, 8)
	if history.is_empty():
		_body.add_child(SmaKit.muted(I18n.t("exchange.noReport"), 12))
		return
	_quarter_index = clampi(_quarter_index, 0, history.size() - 1)
	var report: Dictionary = history[_quarter_index]
	_render_header(tickers, history, report)
	if game.origin_traits().researchHints:
		var pe: Variant = SmaCompanyCatalog.get_company(_ticker).get("financials",{}).get("pe")
		_body.add_child(SmaKit.wrapped(I18n.t("trait.earnings",{"ticker":_ticker,
			"pe":"%.1f"%pe if pe!=null else "-"}),12,SmaUiTheme.INFO))
	_render_summary(report)
	_render_financial_chart(history)
	_render_dupont(report)
	_render_sections(report)


func _render_header(tickers: Array, history: Array, _report: Dictionary) -> void:
	var header := SmaKit.adaptive_stack(_mobile_layout, 10)
	var titles := SmaKit.vbox(2)
	titles.add_child(SmaKit.label(I18n.t("statements.title"), 20))
	titles.add_child(SmaKit.muted(I18n.t("statements.subtitle"), 12))
	var cov := SmaFundamentals.filing_coverage(game.get_day())
	titles.add_child(SmaKit.label(I18n.t("statements.coverageBadge", {
		"companies": int(cov.get("companies", 100)),
		"perYear": int(cov.get("perYear", 400)),
		"released": int(cov.get("releasedFilings", 700)),
	}), 11, SmaUiTheme.GOLD))
	header.add_child(titles)
	if not _mobile_layout:
		header.add_child(SmaKit.hspacer())
	var ticker_select := OptionButton.new()
	for index in tickers.size():
		ticker_select.add_item(String(tickers[index]))
		if String(tickers[index]) == _ticker:
			ticker_select.selected = index
	ticker_select.custom_minimum_size.x = 110
	ticker_select.item_selected.connect(func(index):
		_quarter_index = 0
		game.record_research(String(tickers[index]))
		game.select_ticker(String(tickers[index])))
	header.add_child(ticker_select)
	var quarter_select := OptionButton.new()
	for index in history.size():
		quarter_select.add_item(String(history[index]["periodLabel"]))
	quarter_select.selected = _quarter_index
	quarter_select.custom_minimum_size.x = 140
	quarter_select.item_selected.connect(func(index):
		_quarter_index = index
		refresh())
	header.add_child(quarter_select)
	_body.add_child(header)


func _render_summary(report: Dictionary) -> void:
	var company := SmaCompanyCatalog.get_company(_ticker)
	var income: Dictionary = report["income"]
	var ratios: Dictionary = report["ratios"]
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label("%s · %s" % [_ticker, String(company.get("name", ""))], 16))
	var note := SmaKit.muted("%s · %s · %s" % [
		SmaKit.sector_label(String(company.get("sector", ""))),
		String(report["periodLabel"]),
		I18n.t("statements.note")], 10)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	var grid := SmaKit.flow(18)
	grid.add_child(_metric("exchange.reportPeriod", String(report["periodLabel"])))
	grid.add_child(_metric("exchange.reportedOnLabel", String(report["reportDate"])))
	grid.add_child(_metric("exchange.reportEps", SmaFormat.money(float(income["eps"]))))
	grid.add_child(_metric("exchange.reportNetMargin",
		SmaFormat.pct_plain(float(ratios["netMargin"]) * 100.0, 1)))
	grid.add_child(_metric("exchange.statement.sharesOutstanding",
		SmaFormat.compact(float(income["sharesOutstanding"]))))
	var highlights: Dictionary = report.get("highlights", {})
	if not highlights.is_empty():
		var gm_bps := int(highlights.get("grossMarginDeltaBps", 0))
		var gm_text := ("%+d bps" % gm_bps)
		grid.add_child(_metric("statements.yoyRevenue",
			SmaFormat.pct(float(highlights.get("yoyRevenuePct", 0.0)), 1)))
		grid.add_child(_metric("statements.yoyEps",
			SmaFormat.pct(float(highlights.get("yoyEpsPct", 0.0)), 1)))
		grid.add_child(_metric("statements.gmDelta", gm_text))
		grid.add_child(_metric("statements.capexYoY",
			SmaFormat.pct(float(highlights.get("capexYoYPct", 0.0)), 1)))
		grid.add_child(_metric("statements.forwardGuidance",
			I18n.t("earnings.guidance.%s" % String(highlights.get("guidance", "maintain")))))
	if float(report["splitFactor"]) > 1.0:
		grid.add_child(_metric("exchange.statementSplitFactor",
			"×" + SmaFormat.num(float(report["splitFactor"]), 0)))
	box.add_child(grid)
	_body.add_child(card)


func _metric(label_key: String, value: String) -> VBoxContainer:
	var box := SmaKit.vbox(0)
	box.add_child(SmaKit.caption(I18n.t(label_key)))
	box.add_child(SmaKit.label(value, 12))
	return box


func _render_financial_chart(history: Array) -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("statements.trend"), 15))
	var legend := SmaKit.flow(8)
	for spec in [["exchange.statement.revenue", SmaFinancialChart.REVENUE],
			["exchange.statement.netIncome", SmaUiTheme.POSITIVE],
			["exchange.statement.freeCashFlow", SmaFinancialChart.FREE_CASH_FLOW],
			["exchange.statement.netMargin", SmaFinancialChart.MARGIN]]:
		var tint: Color = spec[1]
		if SmaUiTheme.mode == "light" and spec[1] != SmaUiTheme.POSITIVE:
			tint = tint.darkened(0.52)
		legend.add_child(SmaKit.label(I18n.t(spec[0]), 11, tint))
	box.add_child(legend)
	var chronological := history.duplicate()
	chronological.reverse()
	var chart := SmaFinancialChart.new()
	chart.set_history(chronological, history.size() - 1 - _quarter_index)
	_financial_chart = chart
	chart.quarter_clicked.connect(func(index: int):
		var selected := history.size() - 1 - index
		if selected != _quarter_index:
			_quarter_index = selected
			refresh()
			_financial_chart._show_quarter(index))
	box.add_child(chart)
	_body.add_child(card)


func _render_dupont(report: Dictionary) -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	var breakdown := SmaFundamentals.dupont_breakdown(report)
	box.add_child(SmaKit.label(I18n.t("statements.dupont"), 15))
	var formula := SmaKit.muted(I18n.t("statements.dupontFormula"), 11)
	formula.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(formula)
	var factors := SmaKit.flow(12)
	factors.add_child(_metric("exchange.statement.roe", SmaFormat.pct_plain(breakdown["roe"] * 100.0, 2)))
	factors.add_child(_metric("exchange.statement.netMargin", SmaFormat.pct_plain(breakdown["netMargin"] * 100.0, 2)))
	factors.add_child(_metric("statements.turnover", "%.2f×" % breakdown["assetTurnover"]))
	factors.add_child(_metric("statements.multiplier", "%.2f×" % breakdown["equityMultiplier"]))
	box.add_child(factors)
	var driver := SmaKit.muted(I18n.t("statements.driver." + String(breakdown["driver"])), 11)
	driver.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(driver)
	var peers := SmaFundamentals.sector_peer_medians(_ticker, game.get_day(), int(report["quarter"]))
	if not peers.is_empty():
		var columns := [1.15, 0.75, 0.9, 0.75]
		box.add_child(SmaKit.header_row(["statements.peerMetric", "statements.peerCompany",
			"statements.peerMedian", "statements.peerRank"], columns))
		for key in ["grossMargin", "netMargin", "roe", "debtToEquity"]:
			var company := float(peers["company"][key])
			var median := float(peers["median"][key])
			box.add_child(SmaKit.data_row([I18n.t("exchange.statement." + key),
				"%.2f×" % company if key == "debtToEquity" else SmaFormat.pct_plain(company * 100.0, 1),
				"%.2f×" % median if key == "debtToEquity" else SmaFormat.pct_plain(median * 100.0, 1),
				"%d / %d" % [peers["rank"][key], peers["peerCount"]]], columns))
	_body.add_child(card)


func _render_sections(report: Dictionary) -> void:
	var income: Dictionary = report["income"]
	var balance: Dictionary = report["balance"]
	var cash_flow: Dictionary = report["cashFlow"]
	var ratios: Dictionary = report["ratios"]
	var grid := GridContainer.new()
	grid.columns = 1 if _mobile_layout else 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.add_child(_section("exchange.incomeStatement", [
		["exchange.statement.revenue", SmaFormat.money(float(income["revenue"]))],
		["exchange.statement.cogs", SmaFormat.money(float(income["cogs"]))],
		["exchange.statement.grossProfit", SmaFormat.money(float(income["grossProfit"]))],
		["exchange.statement.operatingExpenses", SmaFormat.money(float(income["operatingExpenses"]))],
		["exchange.statement.operatingIncome", SmaFormat.money(float(income["operatingIncome"]))],
		["exchange.statement.interestExpense", SmaFormat.money(float(income["interestExpense"]))],
		["exchange.statement.pretaxIncome", SmaFormat.money(float(income["pretaxIncome"]))],
		["exchange.statement.taxExpense", SmaFormat.money(float(income["taxExpense"]))],
		["exchange.statement.netIncome", SmaFormat.money(float(income["netIncome"]))],
		["exchange.statement.eps", SmaFormat.money(float(income["eps"]))],
		["exchange.statement.dividendsPaid", SmaFormat.money(float(income["dividendsPaid"]))],
	]))
	grid.add_child(_section("exchange.balanceSheet", [
		["exchange.statement.cash", SmaFormat.money(float(balance["cash"]))],
		["exchange.statement.receivables", SmaFormat.money(float(balance["receivables"]))],
		["exchange.statement.inventory", SmaFormat.money(float(balance["inventory"]))],
		["exchange.statement.ppe", SmaFormat.money(float(balance["ppe"]))],
		["exchange.statement.totalAssets", SmaFormat.money(float(balance["totalAssets"]))],
		["exchange.statement.debt", SmaFormat.money(float(balance["debt"]))],
		["exchange.statement.otherLiabilities", SmaFormat.money(float(balance["otherLiabilities"]))],
		["exchange.statement.totalLiabilities", SmaFormat.money(float(balance["totalLiabilities"]))],
		["exchange.statement.equity", SmaFormat.money(float(balance["equity"]))],
	]))
	grid.add_child(_section("exchange.cashFlowStatement", [
		["exchange.statement.operatingCashFlow", SmaFormat.money(float(cash_flow["operatingCashFlow"]))],
		["exchange.statement.capex", SmaFormat.money(float(cash_flow["capex"]))],
		["exchange.statement.investingCashFlow", SmaFormat.money(float(cash_flow["investingCashFlow"]))],
		["exchange.statement.financingCashFlow", SmaFormat.money(float(cash_flow["financingCashFlow"]))],
		["exchange.statement.debtIssuance", SmaFormat.money(float(cash_flow["debtIssuance"]))],
		["exchange.statement.dividendsPaid", SmaFormat.money(float(cash_flow["dividendsPaid"]))],
		["exchange.statement.netChange", SmaFormat.money(float(cash_flow["netChange"]))],
		["exchange.statement.freeCashFlow", SmaFormat.money(float(cash_flow["freeCashFlow"]))],
	]))
	grid.add_child(_section("exchange.statementRatios", [
		["exchange.statement.grossMargin", SmaFormat.pct_plain(float(ratios["grossMargin"]) * 100.0, 1)],
		["exchange.statement.operatingMargin", SmaFormat.pct_plain(float(ratios["operatingMargin"]) * 100.0, 1)],
		["exchange.statement.netMargin", SmaFormat.pct_plain(float(ratios["netMargin"]) * 100.0, 1)],
		["exchange.statement.roe", SmaFormat.pct_plain(float(ratios["roe"]) * 100.0, 1)],
		["exchange.statement.debtToEquity", SmaFormat.num(float(ratios["debtToEquity"]), 2)],
		["exchange.statement.bookValuePerShare", SmaFormat.money(float(ratios["bookValuePerShare"]))],
		["exchange.statement.annualDividendPerShare", SmaFormat.money(float(ratios["annualDividendPerShare"]))],
		["exchange.statement.quarterlyDividendPerShare", SmaFormat.money(float(ratios["quarterlyDividendPerShare"]))],
	]))
	_body.add_child(grid)
	var source := SmaKit.muted(I18n.t("exchange.statementsNote"), 10)
	source.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(source)


func _section(title_key: String, rows: Array) -> PanelContainer:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(3)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t(title_key), 14))
	for row in rows:
		var line := SmaKit.hbox(8)
		var label := SmaKit.muted(I18n.t(String(row[0])), 11)
		if _mobile_layout:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(label)
		line.add_child(SmaKit.hspacer())
		line.add_child(SmaKit.label(String(row[1]), 11))
		box.add_child(line)
	return card
