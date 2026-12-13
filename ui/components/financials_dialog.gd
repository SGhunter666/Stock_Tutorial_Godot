## Company financial statement summary used by unit 11 and the trade screen.
## Values are the simulated catalog figures, clearly labelled as teaching data.
class_name SmaFinancialsDialog
extends Control

signal closed

var game: Node
var ticker: String


func setup(game_ref: Node, target_ticker: String) -> void:
	game = game_ref
	ticker = target_ticker
	_build()
	if game != null and game.has_method("academy_record_financials"):
		game.academy_record_financials(ticker)


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 58
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.07, 0.84)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := SmaKit.modal_card(20)
	SmaKit.fit_modal(self, panel, Vector2(820, 680))
	center.add_child(panel)
	var shell := SmaKit.vbox(10)
	panel.add_child(shell)
	var company: Dictionary = game.exchange.company(ticker)
	var quote: Dictionary = game.exchange.quote(ticker) if game.exchange != null else {}
	var live_price := float(quote.get("last", company.get("price", 0.0)))
	var split_factor := float(game.exchange.state.get("companies", {}).get(ticker, {})
		.get("splitFactor", 1.0)) if game.exchange != null else 1.0
	var live_fin := SmaFundamentals.live_valuation(ticker, live_price,
		game.get_day() if game != null else 0, split_factor)
	var financials: Dictionary = live_fin if not live_fin.is_empty() else company.get("financials", {})
	var header := SmaKit.hbox(10)
	header.add_child(SmaKit.label(ticker, 22, SmaUiTheme.ACCENT))
	header.add_child(SmaKit.wrapped(String(company.get("name", ticker)), 15))
	header.add_child(SmaKit.button(I18n.t("common.close"), _close))
	shell.add_child(header)
	var scroll := SmaKit.scroll()
	shell.add_child(scroll)
	var root := SmaKit.vbox(10)
	scroll.add_child(root)
	var desc_text := String(company.get("descriptionZh", "")) if I18n.locale == "zh_CN" else ""
	if desc_text == "":
		desc_text = String(company.get("description", ""))
	if desc_text != "":
		var desc_lbl := SmaKit.label(desc_text, 12, SmaUiTheme.GOLD)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		root.add_child(desc_lbl)
	root.add_child(SmaKit.muted(I18n.t("financials.subtitle"), 12))
	if not live_fin.is_empty():
		root.add_child(SmaKit.label(I18n.t("financials.ttmBadge", {
			"range": String(live_fin.get("periodRange", "TTM")),
			"price": SmaFormat.money(live_price),
			"split": SmaFormat.num(split_factor, 1),
		}), 11, SmaUiTheme.ACCENT))
	if game.exchange != null:
		var last_earnings: Dictionary = game.exchange.state.get("companies", {}) \
			.get(ticker, {}).get("lastEarnings", {})
		if last_earnings.is_empty():
			var seed_str := String(game.exchange.state.get("seed", "sim-exchange-v1"))
			var latest_q := SmaFundamentals.latest_quarter(game.get_day(), ticker)
			last_earnings = SmaEarnings.historical_event(ticker, latest_q, seed_str)
		if not last_earnings.is_empty():
			var earnings_card := SmaKit.card(10)
			var earnings_box := SmaKit.vbox(4)
			earnings_card.add_child(earnings_box)
			earnings_box.add_child(SmaKit.label("%s · %s (%s)" % [
				I18n.t("financials.lastEarnings"),
				String(last_earnings.get("periodLabel", "")),
				SmaFormat.pct(float(last_earnings.get("pct", 0.0)), 1)], 12, SmaUiTheme.INFO))
			earnings_box.add_child(SmaKit.muted(I18n.t("news.earningsDetail", {
				"eps": SmaFormat.num(float(last_earnings.get("eps", 0.0)), 2),
				"expected": SmaFormat.num(float(last_earnings.get("expectedEps", 0.0)), 2),
				"surprise": SmaFormat.pct(float(last_earnings.get("surprisePct", 0.0)), 1),
				"guidance": I18n.t("news.guidance.%s" % String(
					last_earnings.get("guidance", "maintain"))),
			}), 10))
			var reason := String(last_earnings.get("reactionReason", ""))
			if reason != "":
				var reason_lbl := SmaKit.label(I18n.t("news.earningsReasonLine", {
					"short": I18n.t("earnings.reasonShort.%s" % reason),
					"desc": I18n.t("earnings.reasonDesc.%s" % reason),
				}), 10, SmaUiTheme.GOLD)
				reason_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				earnings_box.add_child(reason_lbl)
			root.add_child(earnings_card)
	root.add_child(SmaKit.separator())
	var columns := GridContainer.new()
	columns.columns = 2
	columns.add_theme_constant_override("h_separation", 16)
	columns.add_theme_constant_override("v_separation", 12)
	root.add_child(columns)
	columns.add_child(_section("financials.income", [
		["financials.revenue", _compact(financials.get("revenue", 0.0))],
		["financials.grossProfit", _compact(financials.get("grossProfit", 0.0))],
		["financials.operatingIncome", _compact(financials.get("operatingIncome", 0.0))],
		["financials.netIncome", _compact(financials.get("netIncome", 0.0))],
		["financials.eps", SmaFormat.num(float(financials.get("eps", 0.0)), 2)],
	]))
	columns.add_child(_section("financials.balance", [
		["financials.assets", _compact(financials.get("totalAssets", 0.0))],
		["financials.liabilities", _compact(financials.get("totalLiabilities", 0.0))],
		["financials.equity", _compact(financials.get("equity", 0.0))],
		["financials.cash", _compact(financials.get("cash", 0.0))],
		["financials.debt", _compact(financials.get("debt", 0.0))],
	]))
	columns.add_child(_section("financials.cashflow", [
		["financials.ocf", _compact(financials.get("operatingCashFlow", 0.0))],
		["financials.capex", _compact(financials.get("capex", 0.0))],
		["financials.fcf", _compact(financials.get("freeCashFlow", 0.0))],
	]))
	var raw_pe: Variant = financials.get("pe", null)
	var raw_pb: Variant = financials.get("pb", null)
	columns.add_child(_section("financials.ratios", [
		["financials.pe", SmaFormat.num(float(raw_pe), 1) if raw_pe != null and float(raw_pe) > 0.0 else "—"],
		["financials.pb", SmaFormat.num(float(raw_pb), 2) if raw_pb != null and float(raw_pb) > 0.0 else "—"],
		["financials.roe", SmaFormat.pct(_number(financials.get("roe", 0.0)) * 100.0)],
		["financials.roic", SmaFormat.pct(_number(financials.get("roic", 0.0)) * 100.0)],
		["financials.dividend", SmaFormat.money(_number(financials.get("dividendPerShare", 0.0)))],
	]))
	SmaKit.set_mobile_wrap(root, true)
	var note := SmaKit.muted(I18n.t("financials.note"), 11)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(note)


func _section(title_key: String, rows: Array) -> Control:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t(title_key), 14, SmaUiTheme.ACCENT))
	for row in rows:
		var line := BoxContainer.new()
		line.add_theme_constant_override("separation", 4)
		var reflow := func(): line.vertical = size.x < 720
		resized.connect(reflow)
		reflow.call()
		line.add_child(SmaKit.wrapped(I18n.t(String(row[0])), 11, SmaUiTheme.DIM))
		line.add_child(SmaKit.label(String(row[1]), 12))
		box.add_child(line)
	return card


func _compact(value: Variant) -> String:
	var number := _number(value)
	if absf(number) >= 1_000_000.0:
		return "$" + SmaFormat.compact(number)
	return SmaFormat.money(number, 0)


func _number(value: Variant) -> float:
	return float(value) if value != null else 0.0


func _close() -> void:
	closed.emit()
	queue_free()
