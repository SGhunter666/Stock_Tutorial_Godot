## Multi-asset desk: bonds, FX, commodities and crypto on the shared cash
## account. Unlocks after Unit 13. All prices are deterministic functions of the
## simulated day and seed, so saves reproduce the same market.
class_name SmaMultiAssetScreen
extends SmaScreen

var _scroll: ScrollContainer
var _body: VBoxContainer
var _active_tab := "bonds"
var _bond_select: OptionButton
var _fx_select: OptionButton
var _commodity_select: OptionButton
var _crypto_select: OptionButton
var _bond_id := "gov2"
var _fx_id := "EURUSD"
var _commodity_id := "gold"
var _crypto_id := "BTC"
var _summary_labels: Dictionary = {}
var _quote_rows: Dictionary = {}
var _position_rows: Dictionary = {}
var _history_chart: SmaLineChart
var _history_title: Label
var _history_range: Label
var _history_context: Label
var _history_buttons: ButtonGroup
var _history_day := -1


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
	_scroll = SmaKit.scroll()
	root.add_child(_scroll)
	_body = SmaKit.vbox(12)
	_scroll.add_child(_body)


func refresh(reason: String = "") -> void:
	_refresh_page(reason)
	SmaKit.mobile_page(self, _mobile_layout)


func _refresh_page(_reason: String) -> void:
	if not built:
		return
	var saved_scroll := _scroll.scroll_vertical if _scroll != null else 0
	SmaKit.clear_children(_body)
	_summary_labels.clear()
	_quote_rows.clear()
	_position_rows.clear()
	_bond_select = null
	_fx_select = null
	_commodity_select = null
	_crypto_select = null
	_history_chart = null
	_history_day = -1
	if game == null or not game.started:
		return
	if not game.multiasset_unlocked():
		_render_locked()
		return
	_render_header()
	_render_summary()
	_render_tabs()
	_render_price_history()
	match _active_tab:
		"fx":
			_render_fx()
		"commodities":
			_render_commodities()
		"crypto":
			_render_crypto()
		_:
			_render_bonds()
	var note := SmaKit.muted(I18n.t("multiasset.note"), 10)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(note)
	on_tick()
	_restore_scroll.call_deferred(saved_scroll)


func _restore_scroll(pos: int) -> void:
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = pos


func select_macro_hedge_asset(asset_id: String) -> void:
	if asset_id == "gov10":
		_active_tab = "bonds"
		_bond_id = asset_id
	elif asset_id == "gold":
		_active_tab = "commodities"
		_commodity_id = asset_id


func _render_tabs() -> void:
	var row := SmaKit.flow(6)
	var group := ButtonGroup.new()
	for spec in [
		["bonds", "multiasset.tab.bonds"],
		["fx", "multiasset.tab.fx"],
		["commodities", "multiasset.tab.commodities"],
		["crypto", "multiasset.tab.crypto"],
	]:
		var tab_id := String(spec[0])
		var btn := SmaKit.toggle(I18n.t(String(spec[1])), group)
		btn.button_pressed = _active_tab == tab_id
		btn.pressed.connect(func():
			_active_tab = tab_id
			if is_instance_valid(_scroll):
				_scroll.scroll_vertical = 0
			refresh("tab"))
		row.add_child(btn)
	_body.add_child(row)


func _render_locked() -> void:
	var card := SmaKit.card(20)
	var box := SmaKit.vbox(10)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("multiasset.lockedTitle"), 20))
	var text := SmaKit.muted(I18n.t("multiasset.lockedText"), 13)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text)
	box.add_child(SmaKit.muted(I18n.t("multiasset.lockedHint"), 12))
	box.add_child(SmaKit.button(I18n.t("multiasset.goAcademy"), _go_to_u13, true))
	_body.add_child(card)


func _go_to_u13() -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main == null:
		return
	main.navigate("academy")
	if main._screens.has("academy"):
		main._screens["academy"]._select_unit("u13")


func _render_header() -> void:
	var header := SmaKit.adaptive_stack(_mobile_layout, 10)
	var title_box := SmaKit.vbox(0)
	title_box.add_child(SmaKit.label(I18n.t("multiasset.title"), 20))
	var subtitle := SmaKit.muted(I18n.t("multiasset.subtitle"), 12)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_child(subtitle)
	header.add_child(title_box)
	if not _mobile_layout:
		header.add_child(SmaKit.hspacer())
	var macro: Dictionary = game.macro_snapshot()
	header.add_child(SmaKit.label(I18n.t(SmaMacro.regime_key(
		String(macro.get("regime", "neutral")))), 12, SmaUiTheme.ACCENT))
	_body.add_child(header)


func _render_summary() -> void:
	var grid := GridContainer.new()
	grid.columns = 2 if _mobile_layout else 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_child(_stat_card("bonds", "multiasset.bondValue"))
	grid.add_child(_stat_card("fx", "multiasset.fxValue"))
	grid.add_child(_stat_card("commodities", "multiasset.commodityValue"))
	grid.add_child(_stat_card("crypto", "multiasset.cryptoValue"))
	grid.add_child(_stat_card("cash", "multiasset.cash"))
	_body.add_child(grid)


func _sum_rows(rows: Array, key: String) -> float:
	var total := 0.0
	for row in rows:
		total += float(row.get(key, 0.0))
	return SmaFormat.round_to(total, 2)


func _stat_card(key: String, label_key: String) -> PanelContainer:
	var card := SmaKit.card(10)
	var box := SmaKit.vbox(2)
	card.add_child(box)
	box.add_child(SmaKit.caption(I18n.t(label_key)))
	var value := SmaKit.label("", 15)
	var pnl := SmaKit.muted(I18n.t("multiasset.cashSub"), 10) if key == "cash" else SmaKit.label("", 10)
	_summary_labels[key] = [value, pnl]
	box.add_child(value)
	box.add_child(pnl)
	return card


func on_tick() -> void:
	if _summary_labels.is_empty() or game.exchange == null:
		return
	var positions := {
		"bonds": game.bond_rows(), "fx": game.fx_rows(),
		"commodities": game.commodity_rows(), "crypto": game.crypto_rows(),
	}
	_summary_labels["cash"][0].text = SmaFormat.money(game.get_cash())
	for asset in positions:
		var rows: Array = positions[asset]
		var pnl := _sum_rows(rows, "pnl")
		_summary_labels[asset][0].text = SmaFormat.money(_sum_rows(rows, "value"))
		_summary_labels[asset][1].text = SmaFormat.signed_money(pnl)
		_summary_labels[asset][1].add_theme_color_override("font_color", SmaKit.value_color(pnl))
	for position in positions[_active_tab]:
		var line: HBoxContainer = _position_rows.get(String(position["id"]))
		if line == null:
			continue
		var pnl := float(position["pnl"])
		line.get_child(3).text = SmaFormat.num(float(position["currentRate"]), 4) if _active_tab == "fx" \
			else SmaFormat.money(float(position["currentPrice"]))
		line.get_child(4).text = SmaFormat.money(float(position["value"]))
		var label := line.get_child(5) as Label
		label.text = SmaFormat.signed_money(pnl)
		label.add_theme_color_override("font_color", SmaKit.value_color(pnl))
	match _active_tab:
		"fx":
			_update_live_quotes(game.fx_quotes(), _fx_select)
		"commodities":
			_update_live_quotes(game.commodity_quotes(), _commodity_select)
		"crypto":
			_update_live_quotes(game.crypto_quotes(), _crypto_select)
		_:
			_update_live_quotes(game.bond_quotes(), _bond_select)
	if _history_day != game.get_day():
		_refresh_price_history()


func _render_price_history() -> void:
	var card := SmaKit.card(10)
	card.name = "MultiAssetChartCard"
	var box := SmaKit.vbox(5)
	card.add_child(box)
	_history_title = SmaKit.label("", 14)
	_history_range = SmaKit.caption("")
	_history_context = SmaKit.muted("", 11)
	for label in [_history_title, _history_range, _history_context]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_history_chart = SmaLineChart.new()
	_history_chart.name = "MultiAssetPriceChart"
	_history_chart.custom_minimum_size = Vector2(240, 140)
	_history_buttons = ButtonGroup.new()
	box.add_child(_history_title)
	box.add_child(_history_range)
	box.add_child(_history_chart)
	box.add_child(_history_context)
	_body.add_child(card)


func _active_selector() -> OptionButton:
	match _active_tab:
		"fx": return _fx_select
		"commodities": return _commodity_select
		"crypto": return _crypto_select
		_: return _bond_select


func _add_quote_chart_button(line: HBoxContainer, asset_id: String) -> void:
	var label := line.get_child(0) as Label
	var button := SmaKit.toggle(label.text, _history_buttons)
	button.size_flags_horizontal = label.size_flags_horizontal
	button.size_flags_stretch_ratio = label.size_flags_stretch_ratio
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = _mobile_layout
	SmaKit.set_small_font(button, 11)
	button.pressed.connect(_select_chart_asset.bind(asset_id))
	line.remove_child(label)
	label.queue_free()
	line.add_child(button)
	line.move_child(button, 0)


func _select_chart_asset(asset_id: String) -> void:
	var selector := _active_selector()
	for index in selector.item_count:
		if selector.get_item_metadata(index) == asset_id:
			selector.select(index)
			selector.item_selected.emit(index)
			return


func _refresh_price_history() -> void:
	var selector := _active_selector()
	if _history_chart == null or selector == null or selector.selected < 0:
		return
	var asset_id := String(selector.get_item_metadata(selector.selected))
	var history: Dictionary = game.multiasset_history(_active_tab, asset_id)
	if history.is_empty():
		return
	_history_day = game.get_day()
	var row: HBoxContainer = _quote_rows[asset_id]
	var button := row.get_child(0) as Button
	button.button_pressed = true
	_history_title.text = I18n.t("multiasset.chartTitle", {"asset": button.text})
	var dates: Array = history["dates"]
	var digits := 4 if _active_tab == "fx" else 2
	if _active_tab == "commodities" and float(SmaCommodities.definition(asset_id)["base"]) < 10.0:
		digits = 3
	_history_chart.readout_digits = digits
	_history_chart.set_series(history["values"], SmaUiTheme.ACCENT,
		"number" if _active_tab == "fx" else "money", dates.front(), dates.back())
	_history_chart.set_x_labels(dates, I18n.t("multiasset.price"))
	_history_range.text = I18n.t("multiasset.chartRange", {
		"high": SmaFormat.num(history["high"], digits), "low": SmaFormat.num(history["low"], digits),
		"change": SmaFormat.pct(history["returnPct"])})
	var macro: Dictionary = game.macro_snapshot()
	var regime := I18n.t(SmaMacro.regime_key(String(macro["regime"])))
	match _active_tab:
		"bonds":
			_history_context.text = I18n.t("multiasset.chartBond", {"regime": regime,
				"yield": SmaFormat.pct_plain(SmaBonds.bond_yield(SmaBonds.bond_def(asset_id), macro))})
		"fx":
			_history_context.text = I18n.t("multiasset.chartFx", {"regime": regime,
				"rate": SmaFormat.num(macro["realRate"], 1) + "%"})
		"commodities":
			if SmaCommodities.definition(asset_id).get("kind") == "metal":
				_history_context.text = I18n.t("multiasset.chartMetal", {"regime": regime,
					"rate": SmaFormat.num(macro["realRate"], 1) + "%"})
			else:
				_history_context.text = I18n.t("multiasset.chartGrowth", {"regime": regime,
					"growth": SmaFormat.num(macro["growth"], 1) + "%"})
		"crypto":
			_history_context.text = I18n.t("multiasset.chartCrypto", {"regime": regime,
				"risk": macro["riskAppetite"]})


func _update_live_quotes(quotes: Array, selector: OptionButton) -> void:
	for index in quotes.size():
		var quote: Dictionary = quotes[index]
		var id := String(quote["id"])
		var line: HBoxContainer = _quote_rows.get(id)
		if line == null:
			continue
		if _active_tab == "bonds":
			line.get_child(3).text = SmaFormat.num(float(quote["yieldPct"]), 2) + "%"
			line.get_child(4).text = SmaFormat.money(float(quote["price"]))
		else:
			line.get_child(1).text = SmaFormat.num(float(quote["rate"]), 4) if _active_tab == "fx" \
				else SmaFormat.money(float(quote["price"]))
			var change := float(quote["changePct"])
			var label := line.get_child(2) as Label
			label.text = SmaFormat.pct(change, 2)
			label.add_theme_color_override("font_color", SmaKit.value_color(change))
		if _active_tab != "fx" and index < selector.item_count:
			var name_text := id if _active_tab == "crypto" else I18n.t(String(quote["nameKey"]))
			var item_text := "%s · %s" % [name_text, SmaFormat.money(float(quote["price"]))]
			if selector.get_item_text(index) != item_text:
				selector.set_item_text(index, item_text)


func _section_head(box: VBoxContainer, title_key: String, subtitle_key: String) -> void:
	box.add_child(SmaKit.label(I18n.t(title_key), 15))
	var subtitle := SmaKit.muted(I18n.t(subtitle_key), 11)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(subtitle)


func _render_bonds() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(7)
	card.add_child(box)
	_section_head(box, "multiasset.bondTitle", "multiasset.bondSubtitle")
	var quotes: Array = game.bond_quotes()
	var header := _table_header([["multiasset.bond", 2.2], ["multiasset.duration", 0.7],
		["multiasset.coupon", 0.8], ["multiasset.yield", 0.9],
		["multiasset.price", 1.0]])
	box.add_child(header)
	for row in quotes:
		var line := _table_row([I18n.t(String(row.get("nameKey", ""))),
			"%dY" % int(row.get("years", 0)),
			SmaFormat.num(float(row.get("coupon", 0.0)), 2) + "%",
			SmaFormat.num(float(row.get("yieldPct", 0.0)), 2) + "%",
			SmaFormat.money(float(row.get("price", 0.0)))],
			[2.2, 0.7, 0.8, 0.9, 1.0], [0, 1, 2, 3, 4])
		_add_quote_chart_button(line, String(row["id"]))
		_quote_rows[String(row["id"])] = line
		box.add_child(line)
	var buy_row := SmaKit.adaptive_row(_mobile_layout, 6)
	var select := OptionButton.new()
	select.custom_minimum_size.x = 170 if _mobile_layout else 240
	for index in quotes.size():
		var row: Dictionary = quotes[index]
		select.add_item("%s · %s" % [I18n.t(String(row["nameKey"])),
			SmaFormat.money(float(row["price"]))])
		select.set_item_metadata(index, String(row["id"]))
		if String(row["id"]) == _bond_id:
			select.select(index)
	select.item_selected.connect(_on_bond_selected)
	_bond_select = select
	buy_row.add_child(select)
	var qty := SpinBox.new()
	qty.min_value = 1
	qty.max_value = 10000
	qty.step = 1
	qty.value = 1
	qty.custom_minimum_size.x = 90
	buy_row.add_child(qty)
	buy_row.add_child(SmaKit.button(I18n.t("multiasset.buyBond"),
		_buy_bond.bind(qty), true))
	box.add_child(buy_row)
	box.add_child(SmaKit.muted(I18n.t("multiasset.bondNote", {
		"face": SmaFormat.money(SmaBonds.FACE)}), 10))
	var rows: Array = game.bond_rows()
	box.add_child(SmaKit.caption(I18n.t("multiasset.bondPositionsTitle")))
	if rows.is_empty():
		box.add_child(SmaKit.muted(I18n.t("multiasset.noBondPositions"), 11))
		_body.add_child(card)
		return
	box.add_child(_table_header([["multiasset.bond", 2.0], ["multiasset.qty", 0.6],
		["multiasset.avgCost", 0.9], ["multiasset.price", 0.9],
		["multiasset.value", 1.0], ["multiasset.pnl", 1.0], ["", 0.5]]))
	for row in rows:
		var name_key := "bond.%s.name" % String(row.get("id", ""))
		var line := _table_row([
			I18n.t(name_key), SmaFormat.num(float(row.get("qty", 0)), 0),
			SmaFormat.money(float(row.get("costBasis", 0.0)) / maxf(1.0, float(row.get("qty", 0)))),
			SmaFormat.money(float(row.get("currentPrice", 0.0))),
			SmaFormat.money(float(row.get("value", 0.0))),
			SmaFormat.signed_money(float(row.get("pnl", 0.0)))], [2.0, 0.6, 0.9, 0.9, 1.0, 1.0],
			[0, 1, 2, 3, 4, 5], [SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.MUTED,
				SmaUiTheme.MUTED, SmaUiTheme.TEXT, SmaKit.value_color(float(row.get("pnl", 0.0)))])
		var sell := SmaKit.button(I18n.t("multiasset.sellAll"),
			_sell_bond.bind(String(row.get("id", "")), int(row.get("qty", 0))))
		SmaKit.set_small_font(sell, 11)
		sell.custom_minimum_size.x = 64
		line.add_child(sell)
		_position_rows[String(row["id"])] = line
		box.add_child(line)
	_body.add_child(card)


func _on_bond_selected(index: int) -> void:
	if _bond_select != null:
		_bond_id = String(_bond_select.get_item_metadata(index))
		_refresh_price_history()


func _buy_bond(qty: SpinBox) -> void:
	var result: Dictionary = game.buy_bond(_bond_id, int(qty.value))
	if not bool(result.get("ok", false)):
		game.toast(I18n.t(String(result.get("error", "bond.errorUnknown"))))
		return
	game.toast(I18n.t("toast.bond_bought"))
	refresh()


func _sell_bond(bond_id: String, qty: int) -> void:
	var result: Dictionary = game.sell_bond(bond_id, qty)
	if not bool(result.get("ok", false)):
		game.toast(I18n.t(String(result.get("error", "bond.errorUnknown"))))
		return
	game.toast(I18n.t("toast.asset_sold"))
	refresh()


func _render_fx() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(7)
	card.add_child(box)
	_section_head(box, "multiasset.fxTitle", "multiasset.fxSubtitle")
	var quotes: Array = game.fx_quotes()
	box.add_child(_table_header([["multiasset.pair", 2.0], ["multiasset.rate", 1.0],
		["multiasset.change", 1.0]]))
	for row in quotes:
		var pair_id := String(row.get("id", ""))
		var line := _table_row([pair_id, SmaFormat.num(float(row.get("rate", 0.0)), 4),
			SmaFormat.pct(float(row.get("changePct", 0.0)), 2)], [2.0, 1.0, 1.0],
			[0, 1, 2], [SmaUiTheme.TEXT, SmaUiTheme.TEXT,
				SmaKit.value_color(float(row.get("changePct", 0.0)))])
		_add_quote_chart_button(line, String(row["id"]))
		_quote_rows[String(row["id"])] = line
		box.add_child(line)
	var buy_row := SmaKit.adaptive_row(_mobile_layout, 6)
	var select := OptionButton.new()
	select.custom_minimum_size.x = 170 if _mobile_layout else 240
	for index in quotes.size():
		var row: Dictionary = quotes[index]
		select.add_item("%s · %s" % [String(row["id"]), I18n.t(String(row["nameKey"]))])
		select.set_item_metadata(index, String(row["id"]))
		if String(row["id"]) == _fx_id:
			select.select(index)
	select.item_selected.connect(_on_fx_selected)
	_fx_select = select
	buy_row.add_child(select)
	var units := SpinBox.new()
	units.min_value = 1
	units.max_value = 100000000
	units.step = 100
	units.value = 1000
	units.custom_minimum_size.x = 110
	buy_row.add_child(units)
	buy_row.add_child(SmaKit.button(I18n.t("multiasset.buyFx"),
		_buy_fx.bind(units), true))
	box.add_child(buy_row)
	box.add_child(SmaKit.muted(I18n.t("multiasset.fxNote"), 10))
	var rows: Array = game.fx_rows()
	box.add_child(SmaKit.caption(I18n.t("multiasset.fxPositionsTitle")))
	if rows.is_empty():
		box.add_child(SmaKit.muted(I18n.t("multiasset.noFxPositions"), 11))
		_body.add_child(card)
		return
	box.add_child(_table_header([["multiasset.pair", 1.6], ["multiasset.units", 0.8],
		["multiasset.avgCost", 1.0], ["multiasset.rate", 1.0],
		["multiasset.value", 1.0], ["multiasset.pnl", 1.0], ["", 0.5]]))
	for row in rows:
		var line := _table_row([
			String(row.get("id", "")), SmaFormat.num(float(row.get("units", 0)), 0),
			SmaFormat.num(float(row.get("costBasis", 0.0)) / maxf(1.0, float(row.get("units", 0))), 4),
			SmaFormat.num(float(row.get("currentRate", 0.0)), 4),
			SmaFormat.money(float(row.get("value", 0.0))),
			SmaFormat.signed_money(float(row.get("pnl", 0.0)))],
			[1.6, 0.8, 1.0, 1.0, 1.0, 1.0], [0, 1, 2, 3, 4, 5],
			[SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.MUTED, SmaUiTheme.MUTED,
				SmaUiTheme.TEXT, SmaKit.value_color(float(row.get("pnl", 0.0)))])
		var sell := SmaKit.button(I18n.t("multiasset.sellAll"),
			_sell_fx.bind(String(row.get("id", "")), int(row.get("units", 0))))
		SmaKit.set_small_font(sell, 11)
		sell.custom_minimum_size.x = 64
		line.add_child(sell)
		_position_rows[String(row["id"])] = line
		box.add_child(line)
	_body.add_child(card)


func _on_fx_selected(index: int) -> void:
	if _fx_select != null:
		_fx_id = String(_fx_select.get_item_metadata(index))
		_refresh_price_history()


func _buy_fx(units: SpinBox) -> void:
	var result: Dictionary = game.buy_fx(_fx_id, int(units.value))
	if not bool(result.get("ok", false)):
		game.toast(I18n.t(String(result.get("error", "fx.errorUnknown"))))
		return
	game.toast(I18n.t("toast.fx_bought"))
	refresh()


func _sell_fx(pair_id: String, units: int) -> void:
	var result: Dictionary = game.sell_fx(pair_id, units)
	if not bool(result.get("ok", false)):
		game.toast(I18n.t(String(result.get("error", "fx.errorUnknown"))))
		return
	game.toast(I18n.t("toast.asset_sold"))
	refresh()


func _render_commodities() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(7)
	card.add_child(box)
	_section_head(box, "multiasset.commodityTitle", "multiasset.commoditySubtitle")
	var quotes: Array = game.commodity_quotes()
	box.add_child(_table_header([["multiasset.commodity", 2.0], ["multiasset.price", 1.0],
		["multiasset.change", 1.0]]))
	for row in quotes:
		var line := _table_row([I18n.t(String(row.get("nameKey", ""))),
			SmaFormat.money(float(row.get("price", 0.0))),
			SmaFormat.pct(float(row.get("changePct", 0.0)), 2)],
			[2.0, 1.0, 1.0], [0, 1, 2], [SmaUiTheme.TEXT, SmaUiTheme.TEXT,
				SmaKit.value_color(float(row.get("changePct", 0.0)))])
		_add_quote_chart_button(line, String(row["id"]))
		_quote_rows[String(row["id"])] = line
		box.add_child(line)
	var buy_row := SmaKit.adaptive_row(_mobile_layout, 6)
	var select := OptionButton.new()
	select.custom_minimum_size.x = 170 if _mobile_layout else 240
	for index in quotes.size():
		var row: Dictionary = quotes[index]
		select.add_item("%s · %s" % [I18n.t(String(row["nameKey"])),
			SmaFormat.money(float(row["price"]))])
		select.set_item_metadata(index, String(row["id"]))
		if String(row["id"]) == _commodity_id:
			select.select(index)
	select.item_selected.connect(_on_commodity_selected)
	_commodity_select = select
	buy_row.add_child(select)
	var qty := SpinBox.new()
	qty.min_value = 1
	qty.max_value = 100000
	qty.step = 1
	qty.value = 1
	qty.custom_minimum_size.x = 90
	buy_row.add_child(qty)
	buy_row.add_child(SmaKit.button(I18n.t("multiasset.buyCommodity"),
		_buy_commodity.bind(qty), true))
	box.add_child(buy_row)
	box.add_child(SmaKit.muted(I18n.t("multiasset.commodityNote"), 10))
	var rows: Array = game.commodity_rows()
	box.add_child(SmaKit.caption(I18n.t("multiasset.commodityPositionsTitle")))
	if rows.is_empty():
		box.add_child(SmaKit.muted(I18n.t("multiasset.noCommodityPositions"), 11))
		_body.add_child(card)
		return
	box.add_child(_table_header([["multiasset.commodity", 2.0], ["multiasset.qty", 0.6],
		["multiasset.avgCost", 0.9], ["multiasset.price", 0.9],
		["multiasset.value", 1.0], ["multiasset.pnl", 1.0], ["", 0.5]]))
	for row in rows:
		var name_key := "commodity.%s.name" % String(row.get("id", ""))
		var line := _table_row([
			I18n.t(name_key), SmaFormat.num(float(row.get("qty", 0)), 0),
			SmaFormat.money(float(row.get("costBasis", 0.0)) / maxf(1.0, float(row.get("qty", 0)))),
			SmaFormat.money(float(row.get("currentPrice", 0.0))),
			SmaFormat.money(float(row.get("value", 0.0))),
			SmaFormat.signed_money(float(row.get("pnl", 0.0)))],
			[2.0, 0.6, 0.9, 0.9, 1.0, 1.0], [0, 1, 2, 3, 4, 5],
			[SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.MUTED, SmaUiTheme.MUTED,
				SmaUiTheme.TEXT, SmaKit.value_color(float(row.get("pnl", 0.0)))])
		var sell := SmaKit.button(I18n.t("multiasset.sellAll"),
			_sell_commodity.bind(String(row.get("id", "")), int(row.get("qty", 0))))
		SmaKit.set_small_font(sell, 11)
		sell.custom_minimum_size.x = 64
		line.add_child(sell)
		_position_rows[String(row["id"])] = line
		box.add_child(line)
	_body.add_child(card)


func _on_commodity_selected(index: int) -> void:
	if _commodity_select != null:
		_commodity_id = String(_commodity_select.get_item_metadata(index))
		_refresh_price_history()


func _buy_commodity(qty: SpinBox) -> void:
	var result: Dictionary = game.buy_commodity(_commodity_id, int(qty.value))
	if not bool(result.get("ok", false)):
		game.toast(I18n.t(String(result.get("error", "commodity.errorUnknown"))))
		return
	game.toast(I18n.t("toast.commodity_bought"))
	refresh()


func _sell_commodity(commodity_id: String, qty: int) -> void:
	var result: Dictionary = game.sell_commodity(commodity_id, qty)
	if not bool(result.get("ok", false)):
		game.toast(I18n.t(String(result.get("error", "commodity.errorUnknown"))))
		return
	game.toast(I18n.t("toast.asset_sold"))
	refresh()


func _render_crypto() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(7)
	card.add_child(box)
	_section_head(box, "multiasset.cryptoTitle", "multiasset.cryptoSubtitle")
	var quotes: Array = game.crypto_quotes()
	box.add_child(_table_header([["multiasset.crypto", 2.0], ["multiasset.price", 1.0],
		["multiasset.change", 1.0]]))
	for row in quotes:
		var line := _table_row([String(row.get("id", "")),
			SmaFormat.money(float(row.get("price", 0.0))),
			SmaFormat.pct(float(row.get("changePct", 0.0)), 2)],
			[2.0, 1.0, 1.0], [0, 1, 2], [SmaUiTheme.TEXT, SmaUiTheme.TEXT,
				SmaKit.value_color(float(row.get("changePct", 0.0)))])
		_add_quote_chart_button(line, String(row["id"]))
		_quote_rows[String(row["id"])] = line
		box.add_child(line)
	var buy_row := SmaKit.adaptive_row(_mobile_layout, 6)
	var select := OptionButton.new()
	select.custom_minimum_size.x = 170 if _mobile_layout else 240
	for index in quotes.size():
		var row: Dictionary = quotes[index]
		select.add_item("%s · %s" % [String(row["id"]),
			SmaFormat.money(float(row["price"]))])
		select.set_item_metadata(index, String(row["id"]))
		if String(row["id"]) == _crypto_id:
			select.select(index)
	select.item_selected.connect(_on_crypto_selected)
	_crypto_select = select
	buy_row.add_child(select)
	var units := SpinBox.new()
	units.min_value = 0.001
	units.max_value = 1000000
	units.step = 0.001
	units.value = 0.01
	units.custom_minimum_size.x = 110
	buy_row.add_child(units)
	buy_row.add_child(SmaKit.button(I18n.t("multiasset.buyCrypto"),
		_buy_crypto.bind(units), true))
	box.add_child(buy_row)
	box.add_child(SmaKit.muted(I18n.t("multiasset.cryptoNote"), 10))
	var rows: Array = game.crypto_rows()
	box.add_child(SmaKit.caption(I18n.t("multiasset.cryptoPositionsTitle")))
	if rows.is_empty():
		box.add_child(SmaKit.muted(I18n.t("multiasset.noCryptoPositions"), 11))
		_body.add_child(card)
		return
	box.add_child(_table_header([["multiasset.crypto", 1.4], ["multiasset.units", 1.0],
		["multiasset.avgCost", 1.0], ["multiasset.price", 1.0],
		["multiasset.value", 1.0], ["multiasset.pnl", 1.0], ["", 0.5]]))
	for row in rows:
		var units_held := float(row.get("units", 0.0))
		var line := _table_row([
			String(row.get("id", "")), SmaFormat.quantity(units_held),
			SmaFormat.money(float(row.get("costBasis", 0.0)) / maxf(0.000001, units_held)),
			SmaFormat.money(float(row.get("currentPrice", 0.0))),
			SmaFormat.money(float(row.get("value", 0.0))),
			SmaFormat.signed_money(float(row.get("pnl", 0.0)))],
			[1.4, 1.0, 1.0, 1.0, 1.0, 1.0], [0, 1, 2, 3, 4, 5],
			[SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.MUTED, SmaUiTheme.MUTED,
				SmaUiTheme.TEXT, SmaKit.value_color(float(row.get("pnl", 0.0)))])
		var sell := SmaKit.button(I18n.t("multiasset.sellAll"),
			_sell_crypto.bind(String(row.get("id", "")), units_held))
		SmaKit.set_small_font(sell, 11)
		sell.custom_minimum_size.x = 64
		line.add_child(sell)
		_position_rows[String(row["id"])] = line
		box.add_child(line)
	_body.add_child(card)


func _on_crypto_selected(index: int) -> void:
	if _crypto_select != null:
		_crypto_id = String(_crypto_select.get_item_metadata(index))
		_refresh_price_history()


func _buy_crypto(units: SpinBox) -> void:
	var result: Dictionary = game.buy_crypto(_crypto_id, float(units.value))
	if not bool(result.get("ok", false)):
		game.toast(I18n.t(String(result.get("error", "crypto.errorUnknown"))))
		return
	game.toast(I18n.t("toast.crypto_bought"))
	refresh()


func _sell_crypto(crypto_id: String, units: float) -> void:
	var result: Dictionary = game.sell_crypto(crypto_id, units)
	if not bool(result.get("ok", false)):
		game.toast(I18n.t(String(result.get("error", "crypto.errorUnknown"))))
		return
	game.toast(I18n.t("toast.asset_sold"))
	refresh()


func _table_header(specs: Array) -> HBoxContainer:
	var row := SmaKit.hbox(8)
	for spec in specs:
		row.add_child(SmaKit.cell(I18n.t(String(spec[0])), float(spec[1]),
			HORIZONTAL_ALIGNMENT_LEFT if specs.find(spec) == 0 else HORIZONTAL_ALIGNMENT_RIGHT,
			SmaUiTheme.MUTED, 10))
	return row


func _table_row(values: Array, ratios: Array, aligns: Array,
		colors: Array = []) -> HBoxContainer:
	var row := SmaKit.hbox(8)
	for index in values.size():
		var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
		if index < aligns.size():
			align = HORIZONTAL_ALIGNMENT_LEFT if int(aligns[index]) == 0 \
				else HORIZONTAL_ALIGNMENT_RIGHT
		var color := SmaUiTheme.TEXT
		if index < colors.size():
			color = colors[index]
		row.add_child(SmaKit.cell(String(values[index]), float(ratios[index]),
			align, color, 11))
	return row
