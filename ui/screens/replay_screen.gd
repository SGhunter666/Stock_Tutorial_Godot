## Timeline replay: scrub through past sessions, rebuild the stock book at any
## day and inspect the recorded equity curve, positions and events.
class_name SmaReplayScreen
extends SmaScreen

const RECENT_TRIPS := 8

var _body: VBoxContainer
var _selected_day := -1
var _playing := false
var _accum := 0.0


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
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			_playing = false)


func _process(delta: float) -> void:
	if not _playing or not is_visible_in_tree() or game == null or not game.started:
		return
	_accum += delta
	if _accum < 0.45:
		return
	_accum = 0.0
	var maximum: int = game.replay_max_day()
	if _selected_day >= maximum:
		_playing = false
		return
	_selected_day += 1
	refresh()


func refresh(reason: String = "") -> void:
	_refresh_page(reason)
	SmaKit.mobile_page(self, _mobile_layout)


func _refresh_page(_reason: String) -> void:
	if not built:
		return
	SmaKit.clear_children(_body)
	if game == null or not game.started:
		return
	var maximum: int = game.replay_max_day()
	if _selected_day < 0 or _selected_day > maximum:
		_selected_day = maximum
	var snapshot: Dictionary = game.replay_snapshot(_selected_day)
	_render_header(maximum)
	_render_controls(maximum)
	_render_stats(snapshot)
	_render_chart(snapshot)
	_render_positions(snapshot)
	_render_trades()
	_render_events(snapshot)
	_body.add_child(SmaKit.muted(I18n.t("replay.note"), 10))


func _render_header(maximum: int) -> void:
	var header := SmaKit.adaptive_stack(_mobile_layout, 10)
	var titles := SmaKit.vbox(2)
	titles.add_child(SmaKit.label(I18n.t("replay.title"), 20))
	titles.add_child(SmaKit.muted(I18n.t("replay.subtitle"), 12))
	header.add_child(titles)
	if not _mobile_layout:
		header.add_child(SmaKit.hspacer())
	header.add_child(SmaKit.label(I18n.t("replay.dayBadge", {
		"day": SmaCalendar.iso_date(_selected_day),
		"max": SmaCalendar.iso_date(maximum),
	}), 11, SmaUiTheme.speaker_color(SmaUiTheme.ACCENT)))
	_body.add_child(header)
	var coach := SmaKit.coach_strip("chen_xi", "calm", I18n.t("replay.coach"), 36)
	coach.name = "ReplayCoachStrip"
	_body.add_child(coach)


func _render_controls(maximum: int) -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	var row := SmaKit.adaptive_row(_mobile_layout, 8)
	var previous := SmaKit.button(I18n.t("replay.prev"), _previous)
	previous.disabled = _selected_day <= 0
	row.add_child(previous)
	row.add_child(SmaKit.button(I18n.t("replay.pause" if _playing else "replay.play"),
		_toggle_play, true))
	var next := SmaKit.button(I18n.t("replay.next"), _next)
	next.disabled = _selected_day >= maximum
	row.add_child(next)
	var latest := SmaKit.button(I18n.t("replay.latest"), _latest)
	latest.disabled = _selected_day >= maximum
	row.add_child(latest)
	if not _mobile_layout:
		row.add_child(SmaKit.hspacer())
	row.add_child(SmaKit.muted(I18n.t("replay.dayLabel"), 11))
	box.add_child(row)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = maximum
	slider.step = 1
	slider.value = _selected_day
	slider.custom_minimum_size.y = 26
	slider.value_changed.connect(func(value):
		_selected_day = int(value)
		_playing = false)
	slider.drag_ended.connect(func(_changed):
		refresh())
	box.add_child(slider)
	_body.add_child(card)


func _previous() -> void:
	_selected_day = maxi(0, _selected_day - 1)
	_playing = false
	refresh()


func _next() -> void:
	_selected_day = mini(game.replay_max_day(), _selected_day + 1)
	_playing = false
	refresh()


func _latest() -> void:
	_selected_day = game.replay_max_day()
	_playing = false
	refresh()


func _toggle_play() -> void:
	_playing = not _playing
	_accum = 0.0
	if _playing and _selected_day >= game.replay_max_day():
		_selected_day = 0
	refresh()


func _render_stats(snapshot: Dictionary) -> void:
	var grid := GridContainer.new()
	grid.columns = 2 if _mobile_layout else 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_child(_stat("replay.equity", SmaFormat.money(float(snapshot["equity"])),
		float(snapshot["equity"])))
	grid.add_child(_stat("replay.dailyPnl", SmaFormat.signed_money(float(
		snapshot["dailyPnl"])), float(snapshot["dailyPnl"])))
	var has_positions := bool(snapshot.get("positionDataAvailable", true))
	grid.add_child(_stat("replay.stockValue", SmaFormat.money(float(
		snapshot["stockValue"])) if has_positions else "—", 0.0))
	grid.add_child(_stat("replay.positions", SmaFormat.num(float(
		snapshot["positions"].size()), 0) if has_positions else "—", 0.0))
	_body.add_child(grid)


func _stat(label_key: String, value: String, tone: float) -> PanelContainer:
	var card := SmaKit.card(10)
	var box := SmaKit.vbox(2)
	card.add_child(box)
	box.add_child(SmaKit.caption(I18n.t(label_key)))
	box.add_child(SmaKit.label(value, 15, SmaKit.value_color(tone) if tone != 0.0
		else SmaUiTheme.TEXT))
	return card


func _render_chart(snapshot: Dictionary) -> void:
	var curve: Array = snapshot.get("curve", [])
	if curve.size() < 2:
		return
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("replay.chartTitle"), 14))
	var chart := SmaLineChart.new()
	chart.custom_minimum_size.y = 170
	box.add_child(chart)
	var values: Array = []
	var dates := []
	for point in curve:
		dates.append(SmaCalendar.iso_date(int(point["day"])))
		values.append(float(point["equity"]))
	chart.set_series(values, SmaUiTheme.ACCENT, "money", dates.front(), dates.back())
	chart.set_x_labels(dates, I18n.t("replay.equity"))
	box.add_child(SmaKit.muted(I18n.t("replay.chartNote"), 10))
	_body.add_child(card)


func _render_positions(snapshot: Dictionary) -> void:
	var positions: Array = snapshot.get("positions", [])
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("replay.positionsTitle"), 14))
	if not bool(snapshot.get("positionDataAvailable", true)):
		var note := SmaKit.muted(I18n.t("replay.positionsUnavailable"), 11)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(note)
	elif positions.is_empty():
		box.add_child(SmaKit.muted(I18n.t("replay.noPositions"), 11))
	else:
		box.add_child(SmaKit.header_row(
			["replay.ticker", "replay.qty", "replay.avgCost", "replay.close",
				"replay.value", "replay.pnl"],
			[1.0, 0.7, 1.0, 1.0, 1.0, 1.0],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
		for row in positions:
			var pnl := float(row["pnl"])
			box.add_child(SmaKit.data_row([
				String(row["ticker"]), SmaFormat.num(float(row["qty"]), 0),
				SmaFormat.money(float(row["avgCost"])),
				SmaFormat.money(float(row["close"])),
				SmaFormat.money(float(row["value"])),
				SmaFormat.signed_money(pnl),
			], [1.0, 0.7, 1.0, 1.0, 1.0, 1.0],
			[SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.MUTED, SmaUiTheme.TEXT,
				SmaUiTheme.TEXT, SmaKit.value_color(pnl)],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
	_body.add_child(card)


func _render_trades() -> void:
	var state: Dictionary = game.exchange.state
	var fills: Array = state["account"].get("trades", [])
	var review := SmaTradePostmortem.round_trips_through_day(fills, _selected_day,
		state.get("corporateActions", []))
	var day_fills: Array = review["dayFills"]
	var trips: Array = review["closedTrips"]
	var closed := int(review["closedCount"])
	var win_rate := SmaFormat.pct_plain(100.0 * int(review["winCount"]) / closed, 1) if closed > 0 else "—"
	var pnl := float(review["realizedPnl"])
	var card := SmaKit.card(12)
	card.name = "ReplayTrades"
	var box := SmaKit.vbox(8)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("replay.tradeTitle"), 14))
	box.add_child(SmaKit.label(I18n.t("replay.tradeSummary", {
		"fills": day_fills.size(), "closed": closed, "wins": win_rate,
		"pnl": SmaFormat.signed_money(pnl),
	}), 11, SmaKit.value_color(pnl)))
	if fills.size() >= SmaExchange.ACCOUNT_TRADE_LIMIT:
		box.add_child(SmaKit.muted(I18n.t("replay.tradeRetained"), 10))
	box.add_child(SmaKit.caption(I18n.t("replay.tradeFills")))
	if day_fills.is_empty():
		box.add_child(SmaKit.muted(I18n.t("replay.noFills"), 11))
	for fill: Dictionary in day_fills:
		var ticker := String(fill.get("ticker", ""))
		var side_key: Variant = SmaTradePostmortem.TRADE_ACTIONS.find_key(fill.get("action", ""))
		var side := String(fill.get("side", "")) if side_key == null else String(side_key)
		box.add_child(_trade_row(ticker, _selected_day, I18n.t("replay.tradeFill", {
			"ticker": ticker, "side": I18n.t("trade." + side) if I18n.has_key("trade." + side) else I18n.t("replay.kind.stock"),
			"qty": SmaFormat.quantity(float(fill.get("qty", 0))), "price": SmaFormat.money(float(fill.get("price", 0.0))),
		}), SmaUiTheme.TEXT))
	box.add_child(SmaKit.caption(I18n.t("replay.tradeCloses")))
	if trips.is_empty():
		box.add_child(SmaKit.muted(I18n.t("replay.noCloses"), 11))
	for trip: Dictionary in trips.slice(0, RECENT_TRIPS):
		var stats := SmaTradePostmortem.analyze(state, trip, 0, 0)
		var trip_pnl := float(trip["netPnl"])
		box.add_child(_trade_row(String(trip["ticker"]), int(trip["exitDay"]), I18n.t("replay.tradeTrip", {
			"ticker": trip["ticker"], "date": stats["exitDate"], "days": trip["holdingDays"],
			"side": I18n.t("journal.postmortem." + String(trip["direction"])),
			"pnl": SmaFormat.signed_money(trip_pnl),
			"mfe": SmaFormat.pct(float(stats["mfePct"]), 2), "mae": SmaFormat.pct(float(stats["maePct"]), 2),
		}), SmaKit.value_color(trip_pnl)))
	_body.add_child(card)


func _trade_row(ticker: String, day: int, details: String, tone: Color) -> Container:
	var row := SmaKit.adaptive_stack(_mobile_layout, 6)
	var label := SmaKit.label(details, 11, tone)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var jump := SmaKit.button(I18n.t("replay.tradeChart"), _open_trade_chart.bind(ticker, day))
	jump.disabled = ticker.is_empty()
	row.add_child(jump)
	return row


func _open_trade_chart(ticker: String, day: int) -> void:
	var main := get_tree().get_first_node_in_group("main") as SmaMain
	if main != null:
		main.open_ticker(ticker)
		var trade := main._screens["trade"] as SmaTradeScreen
		trade.show_replay_session(day)


func _render_events(snapshot: Dictionary) -> void:
	var events: Array = snapshot.get("events", [])
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("replay.eventsTitle"), 14))
	if events.is_empty():
		box.add_child(SmaKit.muted(I18n.t("replay.noEvents"), 11))
	for event in events:
		var kind := String(event.get("kind", ""))
		var line := SmaKit.adaptive_stack(_mobile_layout, 8)
		line.add_child(SmaKit.label(I18n.t("replay.kind.%s" % kind), 11,
			SmaUiTheme.ACCENT))
		line.add_child(SmaKit.label(String(event.get("ticker", "")), 11))
		if not _mobile_layout:
			line.add_child(SmaKit.hspacer())
		if event.has("qty"):
			line.add_child(SmaKit.muted(SmaFormat.num(float(event["qty"]), 0), 10))
		if event.has("side"):
			var side := String(event["side"])
			var side_key := "trade.%s" % side
			line.add_child(SmaKit.muted(I18n.t(side_key) if I18n.has_key(side_key)
				else side, 10))
		if event.has("action"):
			line.add_child(SmaKit.muted(I18n.t("corporate.type.%s" % String(
				event["action"])), 10))
		line.add_child(SmaKit.label(SmaFormat.money(float(event.get("amount", 0.0))), 10))
		box.add_child(line)
	_body.add_child(card)
