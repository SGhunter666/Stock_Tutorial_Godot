## Watchlist and alert center: one place to review every followed ticker and
## every price alert, with quick jumps into the trading desk.
class_name SmaWatchlistScreen
extends SmaScreen

var _body: VBoxContainer
var _watch_rows: Dictionary = {}
var _alerts_box: VBoxContainer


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
	_watch_rows.clear()
	_alerts_box = null
	if game == null or not game.started:
		return
	_render_header()
	_render_watchlist()
	_render_alerts()


func on_tick() -> void:
	if game == null or game.exchange == null:
		return
	for ticker in _watch_rows.keys():
		var labels: Dictionary = _watch_rows[ticker]
		var quote: Dictionary = game.exchange.quote(String(ticker))
		var change := float(quote.get("changePct", 0.0))
		labels["gap"].text = _alert_gap(ticker, quote["last"])
		labels["last"].text = SmaFormat.money(float(quote.get("last", 0.0)))
		labels["change"].text = SmaFormat.pct(change, 2)
		labels["change"].add_theme_color_override("font_color",
			SmaKit.value_color(change))


func _render_header() -> void:
	var header := SmaKit.adaptive_stack(_mobile_layout, 10)
	var title_box := SmaKit.vbox(2)
	title_box.add_child(SmaKit.label(I18n.t("watchlist.title"), 22))
	title_box.add_child(SmaKit.muted(I18n.t("watchlist.subtitle"), 12))
	header.add_child(title_box)
	if not _mobile_layout:
		header.add_child(SmaKit.hspacer())
	header.add_child(SmaKit.button(I18n.t("watchlist.goMarket"), _go_market))
	_body.add_child(header)


func _render_watchlist() -> void:
	var tickers: Array = game.watchlist()
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	var title_row := SmaKit.adaptive_row(_mobile_layout, 8)
	title_row.add_child(SmaKit.label(I18n.t("watchlist.watchTitle"), 15))
	title_row.add_child(SmaKit.muted(I18n.t("watchlist.watchCount", {
		"count": tickers.size()}), 11))
	if not _mobile_layout:
		title_row.add_child(SmaKit.hspacer())
	title_row.add_child(SmaKit.muted(I18n.t("watchlist.watchHint"), 10))
	box.add_child(title_row)
	if tickers.is_empty():
		box.add_child(SmaKit.muted(I18n.t("watchlist.watchEmpty"), 12))
		_body.add_child(card)
		return
	if not _mobile_layout:
		box.add_child(SmaKit.header_row(
			["watchlist.ticker", "watchlist.company", "watchlist.sector", "watchlist.trend",
				"watchlist.last", "watchlist.change", "watchlist.alertCount", "", "", ""],
			[0.7, 1.7, 1.0, 1.0, 0.9, 0.9, 1.45, 0.8, 0.8, 0.5],
			[0, 0, 0, 1, 2, 2, 1, 1, 1, 1]))
	for ticker in tickers:
		box.add_child(_watch_row(String(ticker)))
	_body.add_child(card)


func _watch_row(ticker: String) -> Control:
	var companies := SmaCompanyCatalog.load_companies()
	var etfs := SmaEtfs.instruments()
	var info: Dictionary = companies.get(ticker, etfs.get(ticker, {}))
	var quote: Dictionary = game.exchange.quote(ticker)
	var change := float(quote.get("changePct", 0.0))
	var row := SmaKit.hbox(8)
	var ticker_cell := SmaKit.cell(ticker, 0.7)
	ticker_cell.add_theme_color_override("font_color", SmaUiTheme.ACCENT)
	row.add_child(ticker_cell)
	if not _mobile_layout:
		row.add_child(SmaKit.cell(String(info.get("name", ticker)), 1.7))
		var sector := SmaEtfs.ETF_SECTOR if SmaEtfs.is_etf(ticker) else String(info.get("sector", ""))
		row.add_child(SmaKit.cell(SmaKit.sector_label(sector), 1.0, HORIZONTAL_ALIGNMENT_LEFT, SmaUiTheme.MUTED))
	var spark := SmaSparkline.daily_cell(game.exchange.state["companies"][ticker]["series"]["daily"], change)
	row.add_child(spark)
	var last_cell := SmaKit.cell(SmaFormat.money(float(quote.get("last", 0.0))),
		0.9, HORIZONTAL_ALIGNMENT_RIGHT)
	var change_cell := SmaKit.cell(SmaFormat.pct(change, 2), 0.9,
		HORIZONTAL_ALIGNMENT_RIGHT, SmaKit.value_color(change))
	row.add_child(last_cell)
	row.add_child(change_cell)
	var actions := SmaKit.hbox(5) if _mobile_layout else row
	var gap := SmaKit.cell(_alert_gap(ticker, quote["last"]), 1.45, HORIZONTAL_ALIGNMENT_CENTER)
	gap.mouse_filter = Control.MOUSE_FILTER_PASS
	gap.tooltip_text = "%s · %d" % [I18n.t("watchlist.alertCount"), _active_alerts(ticker)]
	actions.add_child(gap)
	var alert := SmaKit.button(I18n.t("watchlist.newAlert"), _new_alert.bind(ticker))
	alert.name = "WatchAlert" + ticker
	actions.add_child(_action_cell(alert, 0.8))
	var open_button := SmaKit.button(I18n.t("watchlist.trade"),
		_open_ticker.bind(ticker))
	open_button.custom_minimum_size.x = 64
	actions.add_child(_action_cell(open_button, 0.8))
	var remove_button := SmaKit.button("★", _remove_watch.bind(ticker))
	remove_button.custom_minimum_size.x = 36
	remove_button.tooltip_text = I18n.t("watchlist.removeWatch", {"ticker": ticker})
	actions.add_child(_action_cell(remove_button, 0.5))
	_watch_rows[ticker] = {"last": last_cell, "change": change_cell, "gap": gap, "spark": spark}
	if _mobile_layout:
		var stack := SmaKit.vbox(4)
		stack.add_child(row)
		stack.add_child(actions)
		stack.add_child(SmaKit.separator())
		return stack
	return row


func _action_cell(button: Button, ratio: float) -> HBoxContainer:
	var holder := SmaKit.hbox(0)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_stretch_ratio = ratio
	holder.alignment = BoxContainer.ALIGNMENT_CENTER
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.add_child(button)
	return holder


func _new_alert(ticker: String) -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null:
		var dialog := SmaPriceAlertDialog.new()
		main.add_child(dialog)
		dialog.setup(game, ticker)


func _active_alerts(ticker: String) -> int:
	var count := 0
	for alert in game.price_alerts():
		if String(alert.get("ticker", "")) == ticker \
				and bool(alert.get("active", false)):
			count += 1
	return count


func _alert_gap(ticker: String, last: float) -> String:
	var nearest := INF
	var side := ""
	if last > 0:
		for alert in game.alerts["alerts"]:
			if alert["ticker"] != ticker or not alert["active"]:
				continue
			var gap := (float(alert["price"]) / last - 1.0) * 100.0
			if absf(gap) < absf(nearest):
				nearest = gap
				side = alert["side"]
	return "—" if side.is_empty() else I18n.t("watchlist.gap." + side, {"gap": SmaFormat.pct(nearest, 1)})


func _render_alerts() -> void:
	var alerts: Array = game.price_alerts()
	alerts.sort_custom(func(a, b):
		var a_active := bool(a.get("active", false))
		var b_active := bool(b.get("active", false))
		if a_active != b_active:
			return a_active
		return String(a.get("ticker", "")) < String(b.get("ticker", "")))
	var active_count := 0
	for alert in alerts:
		if bool(alert.get("active", false)):
			active_count += 1
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	var title_row := SmaKit.adaptive_row(_mobile_layout, 8)
	title_row.add_child(SmaKit.label(I18n.t("watchlist.alertsTitle"), 15))
	title_row.add_child(SmaKit.muted(I18n.t("watchlist.alertsCount", {
		"active": active_count, "total": alerts.size()}), 11))
	if not _mobile_layout:
		title_row.add_child(SmaKit.hspacer())
	if alerts.size() > active_count:
		title_row.add_child(SmaKit.button(I18n.t("watchlist.clearTriggered"),
			_clear_triggered))
	box.add_child(title_row)
	if alerts.is_empty():
		box.add_child(SmaKit.muted(I18n.t("watchlist.alertsEmpty"), 12))
		_body.add_child(card)
		return
	if not _mobile_layout:
		box.add_child(SmaKit.header_row(
			["watchlist.ticker", "watchlist.direction", "watchlist.target",
				"watchlist.status", "watchlist.created", "watchlist.triggered",
				"watchlist.action", ""],
			[0.7, 0.8, 0.9, 0.8, 0.8, 1.2, 0.7, 0.5],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_CENTER,
				HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_LEFT,
				HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_CENTER]))
	var scroll := SmaKit.scroll(clampf(40.0 + float(alerts.size()) * 26.0, 80.0, 300.0))
	_alerts_box = SmaKit.vbox(3)
	scroll.add_child(_alerts_box)
	for alert in alerts:
		_alerts_box.add_child(_alert_row(alert))
	box.add_child(scroll)
	_body.add_child(card)


func _alert_row(alert: Dictionary) -> Control:
	var ticker := String(alert.get("ticker", ""))
	var active := bool(alert.get("active", false))
	if _mobile_layout:
		var compact := SmaKit.hbox(5)
		var status := I18n.t("alerts.active" if active else "alerts.triggered")
		var info := SmaKit.vbox(1)
		info.add_child(SmaKit.label(ticker + " · " + status, 12))
		info.add_child(SmaKit.muted(I18n.t("alerts." + alert["side"]) + " " + SmaFormat.money(alert["price"]), 11))
		compact.add_child(info)
		compact.add_child(SmaKit.button(I18n.t("watchlist.trade"), _open_ticker.bind(ticker)))
		compact.add_child(SmaKit.button("×", _delete_alert.bind(alert["id"])))
		return compact
	var row := SmaKit.hbox(8)
	row.add_child(SmaKit.cell(ticker, 0.7, HORIZONTAL_ALIGNMENT_LEFT, SmaUiTheme.ACCENT))
	row.add_child(SmaKit.cell(I18n.t("alerts.%s" % String(alert.get("side", "above"))),
		0.8, HORIZONTAL_ALIGNMENT_LEFT))
	row.add_child(SmaKit.cell(SmaFormat.money(float(alert.get("price", 0.0))),
		0.9, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(SmaKit.cell(
		I18n.t("watchlist.statusActive" if active else "watchlist.statusTriggered"),
		0.8, HORIZONTAL_ALIGNMENT_CENTER,
		SmaUiTheme.POSITIVE if active else SmaUiTheme.DIM))
	row.add_child(SmaKit.cell(I18n.t("alerts.createdDay", {
		"day": int(alert.get("createdDay", 0))}), 0.8,
		HORIZONTAL_ALIGNMENT_CENTER, SmaUiTheme.MUTED))
	var triggered_text := "—"
	if not active:
		triggered_text = "%s · %s" % [
			SmaFormat.money(float(alert.get("triggeredPrice", 0.0))),
			I18n.t("alerts.createdDay", {
				"day": int(alert.get("triggeredDay", 0))})]
	row.add_child(SmaKit.cell(triggered_text, 1.2,
		HORIZONTAL_ALIGNMENT_LEFT, SmaUiTheme.MUTED))
	var open_button := SmaKit.button(I18n.t("watchlist.trade"),
		_open_ticker.bind(ticker))
	open_button.custom_minimum_size.x = 64
	row.add_child(_action_cell(open_button, 0.7))
	var delete_button := SmaKit.button("×",
		_delete_alert.bind(String(alert.get("id", ""))))
	delete_button.custom_minimum_size.x = 32
	delete_button.tooltip_text = I18n.t("watchlist.deleteAlert")
	row.add_child(_action_cell(delete_button, 0.5))
	return row


func _remove_watch(ticker: String) -> void:
	game.toggle_watch(ticker)
	refresh("watchlist")


func _delete_alert(alert_id: String) -> void:
	if alert_id == "":
		return
	game.remove_price_alert(alert_id)
	refresh("alerts")


func _clear_triggered() -> void:
	var removed: int = game.clear_triggered_alerts()
	if removed > 0:
		game.toast(I18n.t("watchlist.cleared", {"count": removed}))
	refresh("alerts")


func _open_ticker(ticker: String) -> void:
	if game == null or ticker == "":
		return
	game.select_ticker(ticker)
	var main := get_tree().get_first_node_in_group("main")
	if main == null or not main.has_method("navigate"):
		return
	if SmaEtfs.is_etf(ticker):
		main.navigate("etf")
		if main._screens.has("etf"):
			main._screens["etf"]._selected = ticker
			main._screens["etf"].refresh()
	else:
		main.navigate("trade")


func _go_market() -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null and main.has_method("navigate"):
		main.navigate("market")
