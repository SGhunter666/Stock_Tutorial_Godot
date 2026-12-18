## Live strategy racks and isolated research tools.
class_name SmaQuantScreen
extends SmaScreen

var _body: VBoxContainer
var _draft: Dictionary = {}
var _mode := "backtest"
var _result: Dictionary = {}
var _backtest_config: Dictionary = {}
var _signal_fold := {}
var _result_mode := ""
var _factor_result: Dictionary = {}
var _fields: Dictionary = {}
var _bot_ticker := ""
var _bot_strategy := "ma_cross"
var _bot_budget := 10000.0
var _bot_stop := 6.0
var _bot_params: Dictionary = {}
var _bot_intraday_stop := false
var _bot_direction := "long"
var _bot_pair_ticker := ""
var _rack := true
var _inspection := {}
var _picks := []
var _session := 0
var _mobile_layout := false


func set_mobile_layout(enabled: bool) -> void:
	if enabled == _mobile_layout:
		return
	_mobile_layout = enabled
	if built:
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
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_body)


func refresh(_reason: String = "") -> void:
	if not built:
		return
	SmaKit.clear_children(_body)
	_fields.clear()
	if game == null or not game.started:
		return
	if game.exchange.get_instance_id() != _session:
		_session = game.exchange.get_instance_id()
		_rack = true
		_clear_check(true)
		_draft = {}
		_bot_params = {}
		_bot_ticker = ""
	if _draft.is_empty():
		_draft = SmaQuant.normalize_config(game.quant)
		if String(_draft["ticker"]) == "":
			_draft["ticker"] = game.selected_ticker
		_mode = String(_draft["mode"])
	_render_header()
	if not (game.sandbox_mode or SmaAcademy.is_unit_complete(game.academy, "u16") \
			or int(game.get_day()) >= 10):
		_render_locked()
		return
	var tabs := SmaKit.flow(6)
	var group := ButtonGroup.new()
	for rack in [true, false]:
		var tab := SmaKit.toggle(I18n.t("chip.rack" if rack else "chip.lab"), group)
		tab.name = "QuantRackTab" if rack else "QuantLabTab"
		tab.set_pressed_no_signal(rack == _rack)
		tab.pressed.connect(select_rack.bind(rack))
		tabs.add_child(tab)
	_body.add_child(tabs)
	if _rack:
		_render_live_bots()
	else:
		_render_modes()
		_render_config()
		_render_result()
		_body.add_child(SmaKit.muted(I18n.t("quant.note"), 10))
	if _mobile_layout:
		SmaKit.set_touch_targets(self, true)
		SmaKit.set_mobile_wrap(self, true)


func _render_header() -> void:
	var header: Container = SmaKit.flow(8) if _mobile_layout else SmaKit.hbox(10)
	var titles := SmaKit.vbox(2)
	titles.add_child(SmaKit.label(I18n.t("quant.title"), 20))
	var subtitle := SmaKit.muted(I18n.t("quant.subtitle"), 12)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(subtitle)
	subtitle.visible = not _rack
	header.add_child(titles)
	if not _mobile_layout:
		header.add_child(SmaKit.hspacer())
	header.add_child(SmaKit.label(I18n.t("quant.pill"), 11, SmaUiTheme.ACCENT))
	_body.add_child(header)


func _render_locked() -> void:
	var card := SmaKit.card(14)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("quant.lockedTitle"), 15))
	var lock_txt := SmaKit.muted(I18n.t("quant.lockedTextDual", {"day": 11}), 12)
	lock_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(lock_txt)
	box.add_child(SmaKit.button(I18n.t("quant.goAcademy"), _go_academy, true))
	_body.add_child(card)


func _go_academy() -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null and main.has_method("navigate"):
		main.navigate("academy")


func _render_modes() -> void:
	var card := SmaKit.card(10)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	var row := SmaKit.flow(6)
	row.name = "ResearchModes"
	for mode in ["backtest", "optimize", "factor", "regression", "ml"]:
		var button := SmaKit.toggle(I18n.t("quant.mode.%s" % mode))
		button.button_pressed = mode == _mode
		button.custom_minimum_size.y = 32
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.pressed.connect(_set_mode.bind(mode))
		row.add_child(button)
	box.add_child(row)
	var description := SmaKit.muted(I18n.t("quant.mode.%sDesc" % _mode), 11)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(description)
	_body.add_child(card)


func _set_mode(mode: String) -> void:
	_mode = mode
	_result = {}
	_result_mode = ""
	_factor_result = {}
	_draft["mode"] = mode
	game.set_quant_config(_draft)
	refresh()


func _render_config() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(8)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("quant.configTitle"), 15))
	box.add_child(SmaKit.muted(I18n.t("quant.configSubtitle"), 11))
	var grid := GridContainer.new()
	grid.columns = 1 if _mobile_layout else 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	if _mode == "factor":
		grid.add_child(_factor_field())
		grid.add_child(_simple_spin("quant.factorLookbackLabel", "factorLookback", 20, 250, 1))
	elif _mode == "backtest" or _mode == "optimize":
		grid.add_child(_ticker_field())
		grid.add_child(_strategy_field())
		grid.add_child(_cash_field())
		grid.add_child(_commission_field())
		var definition := SmaQuant.strategy(String(_draft["strategy"]))
		for parameter in definition["params"]:
			grid.add_child(_param_field(parameter))
		if _mode == "backtest":
			grid.add_child(_factor_field())
			grid.add_child(_simple_spin("quant.factorLookbackLabel", "factorLookback", 20, 250, 1))
		else:
			grid.add_child(_objective_field())
			grid.add_child(_simple_spin("quant.splitLabel", "splitPct", 50, 90, 1))
	elif _mode == "regression":
		grid.add_child(_simple_spin("quant.reg.lookbackLabel", "mlLookback", 20, 50, 1))
		grid.add_child(_simple_spin("quant.reg.horizonLabel", "mlHorizon", 5, 30, 1))
	else:
		grid.add_child(_simple_spin("quant.ml.lookbackLabel", "mlLookback", 20, 50, 1))
		grid.add_child(_simple_spin("quant.ml.horizonLabel", "mlHorizon", 5, 30, 1))
		grid.add_child(_simple_spin("quant.ml.topNLabel", "mlTopN", 3, 10, 1))
		grid.add_child(_simple_spin("quant.ml.testPctLabel", "mlTestPct", 20, 50, 1))
		grid.add_child(_model_field())
		grid.add_child(_autotune_field())
	var actions := SmaKit.hbox(8)
	var run_key := "quant.run"
	if _mode == "factor":
		run_key = "quant.mode.factor"
	elif _mode == "optimize":
		run_key = "quant.runOptimize"
	elif _mode == "regression":
		run_key = "quant.runRegression"
	elif _mode == "ml":
		run_key = "quant.runMl"
	actions.add_child(SmaKit.button(I18n.t(run_key), _run, true))
	box.add_child(actions)
	var hint := "quant.mode.%sDesc" % _mode
	box.add_child(SmaKit.muted(I18n.t(hint), 10))
	_body.add_child(card)


func _field_box(label_key: String, control: Control) -> VBoxContainer:
	var box := SmaKit.vbox(1)
	box.add_child(SmaKit.caption(I18n.t(label_key)))
	box.add_child(control)
	return box


func _ticker_field() -> VBoxContainer:
	var select := OptionButton.new()
	var tickers: Array = SmaCompanyCatalog.load_companies().keys()
	tickers.sort()
	var current := String(_draft.get("ticker", ""))
	for index in tickers.size():
		var ticker := String(tickers[index])
		select.add_item(ticker)
		if ticker == current:
			select.selected = index
	select.custom_minimum_size.x = 150
	_fields["ticker"] = select
	return _field_box("quant.tickerLabel", select)


func _strategy_field() -> VBoxContainer:
	var select := OptionButton.new()
	var keys: Array = SmaQuant.STRATEGIES.keys()
	for index in keys.size():
		select.add_item(I18n.t(String(SmaQuant.STRATEGIES[keys[index]]["nameKey"])))
		if String(keys[index]) == String(_draft["strategy"]):
			select.selected = index
	select.custom_minimum_size.x = 170
	select.item_selected.connect(func(index):
		_draft["strategy"] = String(keys[index])
		_draft["params"] = SmaQuant.normalize_params(String(keys[index]), {})
		_draft = SmaQuant.normalize_config(_draft)
		_result = {}
		refresh())
	_fields["strategy"] = select
	return _field_box("quant.strategyLabel", select)


func _cash_field() -> VBoxContainer:
	var select := OptionButton.new()
	for index in SmaQuant.CASH_OPTIONS.size():
		select.add_item(SmaFormat.money(float(SmaQuant.CASH_OPTIONS[index])), index)
		if absf(float(SmaQuant.CASH_OPTIONS[index]) - float(_draft["initialCash"])) < 0.01:
			select.selected = index
	select.custom_minimum_size.x = 130
	_fields["initialCash"] = select
	return _field_box("quant.cashLabel", select)


func _commission_field() -> VBoxContainer:
	var input := SpinBox.new()
	input.min_value = 0
	input.max_value = 10
	input.step = 1
	input.value = float(_draft["commission"])
	input.custom_minimum_size.x = 100
	_fields["commission"] = input
	return _field_box("quant.commissionLabel", input)


func _param_field(parameter: Dictionary) -> VBoxContainer:
	var input := SpinBox.new()
	input.min_value = float(parameter["min"])
	input.max_value = float(parameter["max"])
	input.step = float(parameter["step"])
	var params: Dictionary = _draft.get("params", {})
	input.value = float(params.get(String(parameter["id"]), parameter["default"]))
	input.custom_minimum_size.x = 105
	_fields["param:%s" % String(parameter["id"])] = input
	return _field_box(String(parameter["labelKey"]), input)


func _factor_field() -> VBoxContainer:
	var select := OptionButton.new()
	for index in SmaQuant.FACTOR_OPTIONS.size():
		var factor := String(SmaQuant.FACTOR_OPTIONS[index])
		select.add_item(I18n.t("quant.factor.%s" % factor))
		if factor == String(_draft["factor"]):
			select.selected = index
	select.custom_minimum_size.x = 150
	select.item_selected.connect(func(_index):
		_factor_result = {}
		refresh())
	_fields["factor"] = select
	return _field_box("quant.factorLabel", select)


func _objective_field() -> VBoxContainer:
	var select := OptionButton.new()
	for index in SmaQuant.OBJECTIVES.size():
		var objective := String(SmaQuant.OBJECTIVES[index])
		select.add_item(I18n.t("quant.objective.%s" % objective))
		if objective == String(_draft["objective"]):
			select.selected = index
	select.custom_minimum_size.x = 150
	_fields["objective"] = select
	return _field_box("quant.objectiveLabel", select)


func _model_field() -> VBoxContainer:
	var select := OptionButton.new()
	for index in SmaQuant.ML_MODELS.size():
		var model := String(SmaQuant.ML_MODELS[index])
		select.add_item(I18n.t("quant.ml.model%s" % model.capitalize()))
		if model == String(_draft["mlModel"]):
			select.selected = index
	select.custom_minimum_size.x = 150
	_fields["mlModel"] = select
	return _field_box("quant.ml.modelLabel", select)


func _autotune_field() -> VBoxContainer:
	var select := OptionButton.new()
	select.add_item(I18n.t("quant.ml.autoTuneOff"))
	select.add_item(I18n.t("quant.ml.autoTuneOn"))
	select.selected = 1 if bool(_draft["mlAutoTune"]) else 0
	select.custom_minimum_size.x = 130
	_fields["mlAutoTune"] = select
	return _field_box("quant.ml.autoTuneLabel", select)


func _simple_spin(label_key: String, key: String, minimum: float, maximum: float,
		step: float) -> VBoxContainer:
	var input := SpinBox.new()
	input.min_value = minimum
	input.max_value = maximum
	input.step = step
	input.value = float(_draft.get(key, minimum))
	input.custom_minimum_size.x = 105
	_fields[key] = input
	return _field_box(label_key, input)


func _read_config() -> Dictionary:
	var config: Dictionary = _draft.duplicate(true)
	if _fields.has("ticker"):
		var ticker_select: OptionButton = _fields["ticker"]
		config["ticker"] = ticker_select.get_item_text(ticker_select.selected)
	if _fields.has("initialCash"):
		var cash_select: OptionButton = _fields["initialCash"]
		config["initialCash"] = SmaQuant.CASH_OPTIONS[cash_select.selected]
	if _fields.has("commission"):
		config["commission"] = (_fields["commission"] as SpinBox).value
	var params: Dictionary = config.get("params", {}).duplicate(true)
	for key in _fields.keys():
		if String(key).begins_with("param:"):
			params[String(key).substr(6)] = (_fields[key] as SpinBox).value
	config["params"] = params
	if _fields.has("factor"):
		var factor_select: OptionButton = _fields["factor"]
		config["factor"] = SmaQuant.FACTOR_OPTIONS[factor_select.selected]
	if _fields.has("objective"):
		var objective_select: OptionButton = _fields["objective"]
		config["objective"] = SmaQuant.OBJECTIVES[objective_select.selected]
	if _fields.has("mlModel"):
		var model_select: OptionButton = _fields["mlModel"]
		config["mlModel"] = SmaQuant.ML_MODELS[model_select.selected]
	if _fields.has("mlAutoTune"):
		config["mlAutoTune"] = (_fields["mlAutoTune"] as OptionButton).selected == 1
	for key in ["factorLookback", "splitPct", "mlLookback", "mlHorizon", "mlTopN", "mlTestPct"]:
		if _fields.has(key):
			config[key] = int((_fields[key] as SpinBox).value)
	config["mode"] = _mode
	_draft = SmaQuant.normalize_config(config)
	game.set_quant_config(_draft)
	return _draft


func _run() -> void:
	_rack = false
	var config := _read_config()
	match _mode:
		"factor":
			_factor_result = game.quant_factor_research(config.factor, config.factorLookback)
		"backtest":
			_backtest_config = config.duplicate(true)
			_result = game.quant_backtest(config)
			_factor_result = game.quant_factor_research(String(config["factor"]),
				int(config["factorLookback"]))
		"optimize":
			_result = game.quant_optimize(config)
		"regression":
			_result = game.quant_regression(int(config["mlLookback"]), int(config["mlHorizon"]))
		"ml":
			_result = game.quant_ml(config)
	_result_mode = _mode
	refresh()


func _render_result() -> void:
	if _mode == "factor":
		if not _factor_result.is_empty():
			_render_factor()
		return
	if _result.is_empty() and _mode == "backtest":
		var config := _read_config()
		_backtest_config = config.duplicate(true)
		_result = game.quant_backtest(config)
		_factor_result = game.quant_factor_research(String(config["factor"]),
			int(config["factorLookback"]))
		_result_mode = _mode
	if _result.is_empty():
		return
	if _mode != _result_mode:
		return
	if not bool(_result.get("ok", false)):
		var card := SmaKit.card(12)
		var box := SmaKit.vbox(3)
		card.add_child(box)
		box.add_child(SmaKit.label(I18n.t("quant.resultTitle"), 14))
		box.add_child(SmaKit.muted(I18n.t(String(_result.get("error",
			"quant.error.history")), {"min": SmaQuant.MIN_BARS}), 12))
		_body.add_child(card)
		return
	if _mode == "backtest":
		_render_backtest()
	elif _mode == "optimize":
		_render_optimize()
	elif _mode == "regression":
		_render_regression()
	else:
		_render_ml()


func _render_backtest() -> void:
	var metrics: Dictionary = _result["metrics"]
	var grid := _stat_grid([
		["quant.stats.totalReturn", SmaFormat.pct(float(metrics["totalReturnPct"]), 2),
			I18n.t("quant.stats.benchmark", {
				"value": SmaFormat.pct(float(metrics["benchmarkReturnPct"]), 2)}),
			float(metrics["totalReturnPct"])],
		["quant.stats.cagr", SmaFormat.pct(float(metrics["cagrPct"]), 2),
			I18n.t("quant.stats.excess", {
				"value": SmaFormat.pct(float(metrics["excessReturnPct"]), 2)}),
			float(metrics["cagrPct"])],
		["quant.stats.maxDrawdown", SmaFormat.pct_plain(float(metrics["maxDrawdownPct"]), 2),
			I18n.t("quant.stats.finalEquity", {
				"value": SmaFormat.money(float(metrics["finalEquity"]))}),
			-float(metrics["maxDrawdownPct"])],
		["quant.stats.sharpe", SmaFormat.num(float(metrics["sharpe"]), 2),
			I18n.t("quant.stats.volatility", {
				"value": SmaFormat.pct_plain(float(metrics["volatilityPct"]), 1)}), 0.0],
		["quant.stats.winRate", SmaFormat.pct_plain(float(metrics["winRatePct"]), 1),
			I18n.t("quant.stats.trades", {"count": int(metrics["trades"])}), 0.0],
		["quant.stats.exposure", SmaFormat.pct_plain(float(metrics["exposurePct"]), 1),
			I18n.t("quant.stats.openPosition") if bool(metrics["openPosition"])
				else I18n.t("quant.stats.flat"), 0.0],
	])
	_body.add_child(grid)
	var preset := SmaQuantBots.from_quant_config(_backtest_config)
	var use_result := SmaKit.button(I18n.t("bots.prefillBacktest"),
		_prefill_bot.bind(preset), true)
	use_result.disabled = not bool(preset.get("ok", false))
	use_result.tooltip_text = I18n.t(String(preset["error"])) if use_result.disabled else ""
	_body.add_child(use_result)
	_add_chart(_result["equityCurve"], "quant.chartTitle", "quant.chartNote")
	_render_signals()
	_render_trades()
	if not _factor_result.is_empty():
		_render_factor()


func _prefill_bot(preset: Dictionary) -> void:
	if not bool(preset.get("ok", false)):
		return
	_rack = true
	_clear_check(true)
	_bot_ticker = String(preset["ticker"])
	_bot_strategy = String(preset["strategy"])
	_bot_params = preset["params"].duplicate(true)
	_bot_direction = "long"
	refresh("bot_prefill")
	_body.get_parent().set_deferred("scroll_vertical", 0)


func _describe_bot_params(params: Dictionary) -> String:
	var settings_text: Array[String] = []
	for spec in SmaQuant.strategy(String(params["sourceStrategy"]))["params"]:
		settings_text.append("%s %s" % [
			I18n.t(String(spec["labelKey"])),
			SmaFormat.num(float(params[spec["id"]]), 2),
		])
	return I18n.t("bots.backtestParams", {"params": " · ".join(settings_text)})


func _stat_grid(specs: Array) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2 if _mobile_layout else 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for spec in specs:
		var card := SmaKit.card(10)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var box := SmaKit.vbox(2)
		card.add_child(box)
		box.add_child(SmaKit.caption(I18n.t(String(spec[0]))))
		box.add_child(SmaKit.label(String(spec[1]), 15, SmaKit.value_color(float(spec[3]))
			if float(spec[3]) != 0.0 else SmaUiTheme.TEXT))
		box.add_child(SmaKit.muted(String(spec[2]), 10))
		grid.add_child(card)
	return grid


func _add_chart(points: Array, title_key: String, note_key: String) -> void:
	if points.is_empty():
		return
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t(title_key), 14))
	var values: Array = []
	var dates: Array = []
	for point in points:
		values.append(float(point.get("equity", point.get("top", 0.0))))
		dates.append(str(point.get("day", "")))
	var chart := SmaLineChart.new()
	chart.custom_minimum_size = Vector2(240 if _mobile_layout else 320, 200)
	box.add_child(chart)
	var first := String(points[0].get("day", ""))
	var last := String(points[-1].get("day", ""))
	chart.set_series(values, SmaUiTheme.ACCENT, "money", first, last)
	if _mode == "backtest":
		chart.name = "QuantEquityChart"
		chart.set_x_labels(dates, I18n.t("quant.strategyLabel"))
		var baseline: Array = _result.get("benchmarkCurve", [])
		if baseline.size() == values.size():
			chart.set_overlay_series(baseline.map(func(point): return point["equity"]),
				SmaUiTheme.GOLD, I18n.t("quant.buyAndHold"))
	else:
		chart.set_x_labels(dates, I18n.t("portfolio.equity"))
	box.add_child(SmaKit.muted(I18n.t(note_key), 10))
	_body.add_child(card)


func _render_trades() -> void:
	var trades: Array = _result["trades"]
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("quant.tradesTitle"), 14))
	box.add_child(SmaKit.muted(I18n.t("quant.tradesSubtitle", {
		"count": trades.size()}), 11))
	if trades.is_empty():
		box.add_child(SmaKit.muted(I18n.t("quant.tradesEmpty"), 12))
	else:
		box.add_child(SmaKit.header_row(
			["quant.trade.entry", "quant.trade.exit", "quant.trade.qty",
				"quant.trade.pnl", "quant.trade.return", "quant.trade.bars"],
			[1.5, 1.5, 0.8, 1.0, 1.0, 0.7],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
		var rows: Array = trades.slice(maxi(0, trades.size() - 10))
		rows.reverse()
		for trade in rows:
			var pnl := float(trade["pnl"])
			var return_pct := float(trade["returnPct"])
			box.add_child(SmaKit.data_row([
				SmaFormat.money(float(trade["entryPrice"])),
				I18n.t("quant.trade.stillOpen") if bool(trade.get("open", false))
					else SmaFormat.money(float(trade["exitPrice"])),
				SmaFormat.num(float(trade["qty"]), 0),
				SmaFormat.signed_money(pnl), SmaFormat.pct(return_pct, 2),
				SmaFormat.num(float(trade["barsHeld"]), 0),
			], [1.5, 1.5, 0.8, 1.0, 1.0, 0.7],
			[SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.TEXT,
				SmaKit.value_color(pnl), SmaKit.value_color(return_pct), SmaUiTheme.MUTED],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
	_body.add_child(card)


func _render_factor() -> void:
	var rows: Array = _factor_result.get("rows", [])
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("quant.factorTitle"), 14))
	box.add_child(SmaKit.muted(I18n.t("quant.factorSubtitle", {
		"count": int(_factor_result.get("count", 0)),
		"days": int(_factor_result.get("lookback", 0)),
	}), 11))
	box.add_child(SmaKit.header_row(
		["quant.factor.ticker", "quant.factor.sector", "quant.factor.metric"],
		[1.2, 1.2, 0.8],
		[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT]))
	for row in rows.slice(0, 8):
		var metric := float(row["metric"])
		var metric_text := SmaFormat.num(metric, 1) + "×" \
			if String(_factor_result["factor"]) == "value" else SmaFormat.pct(metric, 1)
		box.add_child(SmaKit.data_row([
			"%d · %s" % [int(row["rank"]), String(row["ticker"])],
			SmaKit.sector_label(String(row["sector"])), metric_text,
		], [1.2, 1.2, 0.8], [SmaUiTheme.TEXT, SmaUiTheme.MUTED, SmaUiTheme.TEXT],
		[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT]))
	_body.add_child(card)


func _render_optimize() -> void:
	var best: Dictionary = _result["best"]
	var in_metrics: Dictionary = best["inSample"]
	var out_metrics: Dictionary = _result.get("outSample", {}).get("metrics", {})
	var baseline: Dictionary = _result.get("baselineOut", {}).get("metrics", {})
	var grid := _stat_grid([
		["quant.opt.inSampleReturn", SmaFormat.pct(float(in_metrics["totalReturnPct"]), 2),
			I18n.t("quant.opt.inSharpe", {"value": SmaFormat.num(float(in_metrics["sharpe"]), 2)}),
			float(in_metrics["totalReturnPct"])],
		["quant.opt.outSampleReturn", SmaFormat.pct(float(out_metrics.get("totalReturnPct", 0.0)), 2)
			if not out_metrics.is_empty() else "—",
			I18n.t("quant.opt.outSharpe", {"value": SmaFormat.num(float(out_metrics.get("sharpe", 0.0)), 2)})
			if not out_metrics.is_empty() else "", float(out_metrics.get("totalReturnPct", 0.0))],
		["quant.opt.outDrawdown", SmaFormat.pct_plain(float(out_metrics.get("maxDrawdownPct", 0.0)), 2)
			if not out_metrics.is_empty() else "—",
			I18n.t("quant.opt.split", {"value": int(_result["splitPct"])}), 0.0],
		["quant.opt.baseline", SmaFormat.pct(float(baseline.get("totalReturnPct", 0.0)), 2)
			if not baseline.is_empty() else "—",
			I18n.t("quant.opt.pickCount", {"count": int(_result["comboCount"])}),
			float(baseline.get("totalReturnPct", 0.0))],
	])
	_body.add_child(grid)
	_render_validation_windows(_result["windows"])
	var overfit := bool(_result.get("overfitRisk", false))
	_body.add_child(SmaKit.label(I18n.t("quant.opt.overfitWarning" if overfit
		else "quant.opt.overfitClear"), 11,
		SmaUiTheme.WARNING if overfit else SmaUiTheme.POSITIVE))
	var params_card := SmaKit.card(12)
	var params_box := SmaKit.vbox(4)
	params_card.add_child(params_box)
	params_box.add_child(SmaKit.label(I18n.t("quant.opt.bestTitle"), 14))
	if best["params"].is_empty():
		params_box.add_child(SmaKit.muted(I18n.t("quant.opt.fixedStrategy")))
	for key in best["params"].keys():
		params_box.add_child(_kv(String(key), SmaFormat.num(float(best["params"][key]), 0)))
	_body.add_child(params_card)
	var candidates: Array = _result["candidates"]
	var table_card := SmaKit.card(12)
	var table_box := SmaKit.vbox(4)
	table_card.add_child(table_box)
	table_box.add_child(SmaKit.label(I18n.t("quant.opt.tableTitle"), 14))
	table_box.add_child(SmaKit.header_row(
		["quant.opt.params", "quant.opt.inReturn", "quant.stats.sharpe", "quant.opt.score"],
		[2.0, 1.0, 0.8, 0.8],
		[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
	for candidate in candidates:
		var parts: Array = []
		for key in candidate["params"].keys():
			parts.append("%s %s" % [key, SmaFormat.num(float(candidate["params"][key]), 0)])
		table_box.add_child(SmaKit.data_row([
			I18n.t("quant.opt.fixedStrategy") if parts.is_empty() else " · ".join(parts),
			SmaFormat.pct(float(candidate["inSample"]["totalReturnPct"]), 2),
			SmaFormat.num(float(candidate["inSample"]["sharpe"]), 2),
			SmaFormat.num(float(candidate["score"]), 2),
		], [2.0, 1.0, 0.8, 0.8]))
	_body.add_child(table_card)


func _render_validation_windows(windows: Array) -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("quant.opt.validationTitle"), 14))
	var columns := SmaKit.hbox(12)
	var headings := ["quant.opt.trainWindow", "quant.opt.warmupWindow", "quant.opt.testWindow"]
	var colors := [SmaUiTheme.INFO, SmaUiTheme.WARNING, SmaUiTheme.ACCENT]
	for index in windows.size():
		var window: Dictionary = windows[index]
		var column := SmaKit.vbox(3)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var marker := ColorRect.new()
		marker.color = colors[index]
		marker.custom_minimum_size.y = 3
		column.add_child(marker)
		column.add_child(SmaKit.label(I18n.t(headings[index]), 12, colors[index]))
		column.add_child(SmaKit.muted(I18n.t("quant.opt.windowDates", {
			"from": window["from"], "to": window["to"], "count": window["bars"]}), 11))
		columns.add_child(column)
	box.add_child(columns)
	_body.add_child(card)


func _kv(label: String, value: String) -> HBoxContainer:
	var row := SmaKit.hbox(8)
	row.add_child(SmaKit.muted(label, 11))
	row.add_child(SmaKit.hspacer())
	row.add_child(SmaKit.label(value, 11))
	return row


func _render_regression() -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	for spec in [
		["quant.reg.samples", SmaFormat.num(float(_result["samples"]), 0),
			I18n.t("quant.reg.dates", {"count": int(_result["dates"])})],
		["quant.reg.r2", SmaFormat.num(float(_result["r2"]), 3),
			I18n.t("quant.reg.intercept", {"value": SmaFormat.num(float(_result["intercept"]), 3)})],
		["quant.reg.lookback", SmaFormat.num(float(_result["lookback"]), 0),
			I18n.t("quant.reg.horizon", {"value": int(_result["horizon"])})],
	]:
		var card := SmaKit.card(10)
		var box := SmaKit.vbox(1)
		card.add_child(box)
		box.add_child(SmaKit.caption(I18n.t(String(spec[0]))))
		box.add_child(SmaKit.label(String(spec[1]), 15))
		box.add_child(SmaKit.muted(String(spec[2]), 10))
		grid.add_child(card)
	_body.add_child(grid)
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("quant.reg.tableTitle"), 14))
	box.add_child(SmaKit.header_row(["quant.reg.factor", "quant.reg.coefficient", "quant.reg.ic"],
		[1.5, 1.0, 1.0],
		[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
	for factor in _result["factors"]:
		var coefficient := float(factor["coefficient"])
		var information := float(factor["ic"])
		box.add_child(SmaKit.data_row([
			I18n.t("quant.factor.%s" % String(factor["id"])),
			SmaFormat.num(coefficient, 3), SmaFormat.num(information, 3),
		], [1.5, 1.0, 1.0],
		[SmaUiTheme.TEXT, SmaKit.value_color(coefficient), SmaKit.value_color(information)],
		[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
	box.add_child(SmaKit.muted(I18n.t("quant.reg.disclaimer"), 10))
	_body.add_child(card)


func _render_ml() -> void:
	var portfolio: Dictionary = _result["portfolio"]
	var model: Dictionary = _result["model"]
	var grid := _stat_grid([
		["quant.ml.topReturn", SmaFormat.pct(float(portfolio["totalReturnPct"]), 2),
			I18n.t("quant.ml.benchmark", {
				"value": SmaFormat.pct(float(portfolio["benchmarkReturnPct"]), 2)}),
			float(portfolio["totalReturnPct"])],
		["quant.ml.excess", SmaFormat.pct(float(portfolio["excessReturnPct"]), 2),
			I18n.t("quant.ml.hitRate", {
				"value": SmaFormat.pct_plain(float(portfolio["hitRatePct"]), 1)}),
			float(portfolio["excessReturnPct"])],
		["quant.ml.testAccuracy", SmaFormat.pct_plain(float(model["testAccuracy"]) * 100.0, 1),
			I18n.t("quant.ml.trainAccuracy", {
				"value": SmaFormat.pct_plain(float(model["accuracy"]) * 100.0, 1)}), 0.0],
		["quant.ml.rebalances", SmaFormat.num(float(portfolio["rebalances"]), 0),
			I18n.t("quant.ml.avgExcess", {
				"value": SmaFormat.pct(float(portfolio["avgExcessPct"]), 2)}), 0.0],
	])
	_body.add_child(grid)
	var overfit := bool(_result.get("overfitRisk", false))
	_body.add_child(SmaKit.label(I18n.t("quant.ml.overfitWarning" if overfit
		else "quant.ml.overfitClear"), 11,
		SmaUiTheme.WARNING if overfit else SmaUiTheme.POSITIVE))
	var model_card := SmaKit.card(12)
	var model_box := SmaKit.vbox(4)
	model_card.add_child(model_box)
	model_box.add_child(SmaKit.label(I18n.t("quant.ml.modelTitle"), 14))
	model_box.add_child(SmaKit.muted(I18n.t("quant.ml.modelSubtitle", {
		"train": int(_result["trainSamples"]), "test": int(_result["testSamples"]),
	}), 11))
	model_box.add_child(_kv(I18n.t("quant.ml.modelType"),
		I18n.t("quant.ml.model%s" % String(model["type"]).capitalize())))
	model_box.add_child(_kv(I18n.t("quant.ml.hiddenUnits"),
		"%d / %d" % [int(model["hidden1"]), int(model["hidden2"])]))
	for factor in SmaQuant.ML_FACTORS:
		model_box.add_child(_kv(I18n.t("quant.factor.%s" % factor),
			SmaFormat.num(float(model["featureImportance"].get(factor, 0.0)), 3)))
	model_box.add_child(_kv(I18n.t("quant.ml.splitDate"), String(_result["splitDate"])))
	_body.add_child(model_card)
	var picks_card := SmaKit.card(12)
	var picks_box := SmaKit.vbox(4)
	picks_card.add_child(picks_box)
	picks_box.add_child(SmaKit.label(I18n.t("quant.ml.picksTitle"), 14))
	picks_box.add_child(SmaKit.header_row(
		["quant.ml.date", "quant.ml.picks", "quant.ml.pickReturn",
			"quant.ml.universeReturn", "quant.ml.excess"],
		[1.0, 2.2, 1.0, 1.0, 1.0],
		[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
	for pick in _result["picks"]:
		var excess := float(pick["excess"])
		picks_box.add_child(SmaKit.data_row([
			String(pick["date"]), " · ".join(pick["tickers"]),
			SmaFormat.pct(float(pick["topReturn"]), 2),
			SmaFormat.pct(float(pick["universeReturn"]), 2),
			SmaFormat.pct(excess, 2),
		], [1.0, 2.2, 1.0, 1.0, 1.0],
		[SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.TEXT,
			SmaKit.value_color(excess)],
		[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
	_body.add_child(picks_card)
	_add_chart(_result["curve"], "quant.ml.chartTitle", "quant.ml.chartNote")


func _render_live_bots() -> void:
	var summary: Dictionary = game.quant_bots_summary()
	var bots: Array = summary.get("bots", [])
	var max_slots := int(summary.get("maxSlots", 1))
	var total_pnl := float(summary.get("totalPnl", 0.0))

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.ACCENT, 12, false))
	var box := SmaKit.vbox(8)
	card.add_child(box)

	var head: BoxContainer = SmaKit.vbox(3) if _mobile_layout else SmaKit.hbox(8)
	head.add_child(SmaKit.label(I18n.t("bots.title"), 15, SmaUiTheme.GOLD))
	head.add_child(SmaKit.caption(I18n.t("bots.slotsBadge", {
		"used": bots.size(), "max": max_slots,
	})))
	if not _mobile_layout:
		head.add_child(SmaKit.hspacer())
	if bots.size() > 0:
		head.add_child(SmaKit.label(I18n.t("bots.totalPnl", {
			"pnl": SmaFormat.signed_money(total_pnl),
			"trades": int(summary.get("totalTrades", 0)),
		}), 12, SmaKit.value_color(total_pnl)))
	box.add_child(head)

	var linked := 0
	var fills := 0
	for bot in bots:
		linked += int(bot.fundLinked)
		for entry in bot.logs:
			if entry.get("day") == game.get_day() and entry.get("qty", 0) > 0:
				fills += 1
	box.add_child(SmaKit.caption(I18n.t("chip.summary", {"n":fills, "k":linked})))
	var sub := SmaKit.muted(I18n.t("bots.subtitle", {"max": max_slots}), 11)
	sub.visible = bots.is_empty()
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(sub)
	var bot_sources: Array = game.office_perk_sources().get("botSlots", [])
	if not bot_sources.is_empty():
		var src_lbl := SmaKit.label(I18n.t("office.source.botSlots", {
			"sources": SmaKit.format_perk_sources(bot_sources),
		}), 10, SmaUiTheme.GOLD if bool(game.office_perks().get("hasQuantCluster", false)) else SmaUiTheme.ACCENT)
		src_lbl.name = "QuantBotSlotSources"
		src_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(src_lbl)

	if bots.is_empty():
		box.add_child(SmaKit.muted(I18n.t("bots.empty"), 11))
	else:
		for bot in bots:
			var bid := int(bot["id"])
			var paused := bool(bot.get("paused", false))
			var net_pnl := float(bot.get("totalPnl", 0.0))
			var row_card := PanelContainer.new()
			row_card.add_theme_stylebox_override("panel",
				SmaUiTheme.panel_style(SmaUiTheme.PANEL, SmaUiTheme.BORDER, 8, false))
			row_card.name = "QuantRack%d" % bid
			var rb := SmaKit.vbox(6)
			row_card.add_child(rb)

			var info := SmaKit.vbox(2)
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var title_row := SmaKit.flow(6)
			var params: Dictionary = bot["params"]
			var level := int(bot.level)
			var color := Color(SmaQuantBots.CHIP_META[bot.strategy].chipColor)
			var latest: Dictionary = {} if bot.logs.is_empty() else bot.logs.back()
			var stopped := bool(latest.get("stopTriggered", false))
			var status := "pause" if paused else ("stop" if stopped else ("gain" if bot.unrealizedPnl > 0 else "live"))
			title_row.add_child(SmaKit.button("#%d %s" % [bid, bot.ticker], get_tree().get_first_node_in_group("main").open_ticker.bind(bot.ticker)))
			title_row.add_child(SmaKit.badge(I18n.t("chip." + bot.strategy), color, Color("#151932")))
			if bot.grade != "":
				title_row.add_child(_grade_stamp(bot.grade))
			title_row.add_child(SmaKit.label("● " + I18n.t("chip." + status), 12,
				SmaUiTheme.WARNING if paused or stopped else SmaUiTheme.POSITIVE))
			info.add_child(title_row)
			var meter := ProgressBar.new()
			meter.show_percentage = false
			meter.max_value = 100 if level == 1 else 250
			meter.value = bot.xp
			meter.custom_minimum_size.y = 6
			info.add_child(meter)
			var level_text := ("★ " if level == 3 else "") + "Lv.%d %s   %d XP" % [level, I18n.t("chip.lv%d" % level), bot.xp]
			info.add_child(SmaKit.wrapped(level_text, 12, SmaUiTheme.GOLD if level == 3 else SmaUiTheme.ACCENT))
			info.add_child(SmaKit.wrapped(I18n.t("chip.perks"), 10))
			var hold := SmaQuantBotLegs.units(bot)
			var reason := "hold" if hold > 0 else ("stop" if stopped else ("exit" if bot.lastAction in ["sell","cover"] else "wait"))
			info.add_child(SmaKit.wrapped(I18n.t("chip." + reason), 12))
			var active_legs: Array = []
			for leg in SmaQuantBotLegs.ALL:
				if int(bot.get(leg["qty"], 0)) > 0:
					active_legs.append(leg)
			var entry_text := "—"
			if active_legs.size() == 1:
				var only_leg: Dictionary = active_legs[0]
				entry_text = SmaFormat.money(float(bot.get(only_leg["price"], 0.0)))
			var meta_txt := I18n.t("bots.rowMeta", {
				"budget": SmaFormat.money(float(bot["budget"])),
				"sl": "-%d%%" % int(round(float(bot["stopLossPct"]))),
				"hold": hold,
				"entry": entry_text,
				"trades": int(bot.get("trades", 0)),
				"winRate": SmaFormat.pct_plain(float(bot.get("winRatePct", 0.0)), 0),
			})
			info.add_child(SmaKit.caption(meta_txt))
			if bot["direction"] != "long":
				info.add_child(SmaKit.caption(I18n.t("bots.direction.%s" % bot["direction"])))
				for leg in SmaQuantBotLegs.ALL:
					if int(bot[leg["qty"]]) > 0:
						info.add_child(SmaKit.caption(I18n.t("bots.legPosition", {
							"ticker": bot[leg["symbol"]], "qty": bot[leg["qty"]],
							"side": I18n.t("bots.direction.short" if leg["short"] else "bots.direction.long"),
							"price": SmaFormat.money(float(bot[leg["price"]])),
						})))
			if not String(bot["pairTicker"]).is_empty():
				info.add_child(SmaKit.caption(I18n.t("bots.rowPair", {"ticker": bot["pairTicker"]})))
			if not params.is_empty():
				info.add_child(SmaKit.caption(_describe_bot_params(params)))
			if bool(bot["intradayStop"]):
				info.add_child(SmaKit.caption(I18n.t("bots.stopStatus", {
					"order": String(bot["stopOrderId"]) if not String(bot["stopOrderId"]).is_empty() else "—",
				})))
			if bool(bot.get("migratedHolding", false)):
				info.add_child(SmaKit.caption(I18n.t("bots.migratedHolding")))
			var error_key := String(bot.get("lastError", ""))
			if not error_key.is_empty():
				info.add_child(SmaKit.caption(I18n.t(error_key)))
			rb.add_child(info)

			var controls := SmaKit.flow(6)
			var pnl_lbl := SmaKit.label(SmaFormat.signed_money(net_pnl), 14, SmaKit.value_color(net_pnl))
			pnl_lbl.custom_minimum_size.x = 0 if _mobile_layout else 92
			pnl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if _mobile_layout else HORIZONTAL_ALIGNMENT_RIGHT
			controls.add_child(pnl_lbl)

			var step_btn := SmaKit.button(I18n.t("bots.checkNow"), func():
				game.run_quant_bots_step(bid, true)
				refresh("bot_step"), true)
			step_btn.disabled = paused
			SmaKit.set_small_font(step_btn, 10)
			controls.add_child(step_btn)

			var tog_btn := SmaKit.button(I18n.t("bots.resume" if paused else "bots.pause"), func():
				game.toggle_quant_bot(bid)
				refresh("bot_toggle"))
			SmaKit.set_small_font(tog_btn, 10)
			controls.add_child(tog_btn)

			var rm_btn := SmaKit.button(I18n.t("bots.stopClose"), func():
				game.remove_quant_bot(bid, true)
				refresh("bot_remove"))
			SmaKit.set_small_font(rm_btn, 10)
			controls.add_child(rm_btn)
			if game.is_fund_active():
				controls.add_child(SmaKit.button(I18n.t("chip.unlink" if bot.fundLinked else "chip.link"), func():
					game.link_quant_bot_to_fund(bid, not bot.fundLinked)
					refresh("bot_link")))
			if level == 3 and bot.budget < 60000:
				controls.add_child(SmaKit.button(I18n.t("chip.expand"), game.upgrade_quant_budget.bind(bid)))
			rb.add_child(controls)

			box.add_child(row_card)

	_body.add_child(card)

	_render_chips()
	_render_setup(bots, max_slots)


func select_rack(value: bool) -> void:
	_rack = value
	refresh("tab")
	if built:
		_body.get_parent().set_deferred("scroll_vertical", 0)


func _clear_check(clear_picks := false) -> void:
	_inspection = {}
	if clear_picks:
		_picks = []


func _grade_stamp(grade: String) -> Control:
	var colors := {"S":"#fbbf24", "A":"#2dd4bf", "B":"#7dd3fc", "C":"#fb7185"}
	return SmaKit.badge(" " + grade + " ", Color(colors[grade]), Color("#151932"))


func _render_chips() -> void:
	_body.add_child(SmaKit.label(I18n.t("chip.select"), 15))
	var grid := GridContainer.new()
	grid.name = "StrategyChips"
	grid.columns = 1 if _mobile_layout else 3
	var group := ButtonGroup.new()
	for key in SmaQuantBots.CHIP_META:
		var card := SmaKit.card(7)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var box := SmaKit.vbox(4)
		var strip := ColorRect.new()
		strip.color = Color(SmaQuantBots.CHIP_META[key].chipColor)
		strip.custom_minimum_size.y = 4
		box.add_child(strip)
		var btn := SmaKit.toggle(I18n.t("chip." + key), group)
		btn.set_pressed_no_signal(_bot_strategy == key)
		btn.pressed.connect(func():
			_bot_strategy = key
			_bot_params = {}
			_clear_check(true)
			refresh("chip"))
		box.add_child(btn)
		box.add_child(SmaKit.wrapped(I18n.t("chip.edge." + key), 12))
		card.add_child(box)
		grid.add_child(card)
	_body.add_child(grid)


func _choose_pill(value: float, budget: bool) -> void:
	if budget:
		_bot_budget = value
	else:
		_bot_stop = value
	_clear_check()
	refresh("pill")


func _reveal_inspection() -> void:
	# The result changes the scroll range after the container layout pass.
	await get_tree().process_frame
	if is_inside_tree() and not _inspection.is_empty() and _rack:
		_body.get_parent().set_deferred("scroll_vertical", 99999)
		var seal := _body.find_child("InspectionSeal",true,false) as Control
		if seal: SmaPixelFx.slam(seal,_inspection.grade)


func _render_setup(bots: Array, max_slots: int) -> void:
	var card := SmaKit.card(10)
	var box := SmaKit.vbox(7)
	card.add_child(box)
	_body.add_child(card)
	var btn := SmaKit.button("★ " + I18n.t("chip.picks"), func():
		_picks = game.quant_recommend_tickers(_bot_strategy)
		refresh("recommend"))
	btn.name = "ChenXiPicks"
	box.add_child(btn)
	var picks := SmaKit.flow(6)
	for pick in _picks:
		var symbol: String = pick.ticker + ("/" + pick.pairTicker if pick.pairTicker != "" else "")
		var pill := SmaKit.button(symbol + "   " + I18n.t(pick.reasonKey, pick.reasonParams), func():
			_bot_ticker = pick.ticker
			_bot_pair_ticker = pick.pairTicker
			_clear_check()
			refresh("pick"), pick.ticker == _bot_ticker and pick.pairTicker == _bot_pair_ticker)
		picks.add_child(pill)
	picks.name = "QuantPicks"
	box.add_child(picks)
	# Deploy form
	var form := SmaKit.flow(8)
	var tickers: Array[String] = []
	for tk in game.exchange.state.get("companies", {}).keys():
		tickers.append(String(tk))
	tickers.sort()
	if _bot_ticker == "" or not tickers.has(_bot_ticker):
		_bot_ticker = String(_draft.get("ticker", game.selected_ticker))
		if not tickers.has(_bot_ticker) and not tickers.is_empty():
			_bot_ticker = tickers[0]

	var tk_sel := OptionButton.new()
	tk_sel.custom_minimum_size.x = 110
	for i in tickers.size():
		tk_sel.add_item(tickers[i])
		if tickers[i] == _bot_ticker:
			tk_sel.selected = i
	tk_sel.item_selected.connect(func(idx: int):
		_bot_ticker = tk_sel.get_item_text(idx)
		_clear_check()
		refresh("bot_ticker"))
	form.add_child(_field_box("bots.fieldTicker", tk_sel))

	var short_unlocked: bool = game.academy_is_tool_unlocked("trade.short")
	var paired := _bot_strategy == "pairs_spread"
	if paired:
		var peer_sel := OptionButton.new()
		peer_sel.custom_minimum_size.x = 100
		peer_sel.add_item(I18n.t("bots.choosePair"))
		for ticker in tickers:
			if ticker != _bot_ticker and not SmaEtfs.is_etf(ticker):
				peer_sel.add_item(ticker)
				peer_sel.set_item_metadata(peer_sel.item_count - 1, ticker)
				if ticker == _bot_pair_ticker:
					peer_sel.selected = peer_sel.item_count - 1
		if peer_sel.selected <= 0:
			_bot_pair_ticker = ""
		peer_sel.item_selected.connect(func(index: int):
			_bot_pair_ticker = String(peer_sel.get_item_metadata(index)) if index > 0 else ""
			_clear_check()
			refresh("bot_pair"))
		form.add_child(_field_box("bots.fieldPair", peer_sel))
	else:
		var directions := ["long", "short", "both"]
		var direction_sel := OptionButton.new()
		for index in directions.size():
			direction_sel.add_item(I18n.t("bots.direction.%s" % directions[index]))
			direction_sel.set_item_disabled(index, index > 0 and not short_unlocked)
		if not short_unlocked:
			_bot_direction = "long"
			direction_sel.tooltip_text = I18n.t("error.order.shortLocked")
		direction_sel.selected = directions.find(_bot_direction)
		direction_sel.item_selected.connect(func(index: int):
			_bot_direction = directions[index]
			_clear_check()
			refresh("bot_direction"))
		form.add_child(_field_box("bots.fieldDirection", direction_sel))

	box.add_child(form)
	for budget in [true, false]:
		var pills := SmaKit.flow(4)
		pills.add_child(SmaKit.caption(I18n.t("bots.fieldBudget" if budget else "bots.fieldStopLoss")))
		var group := ButtonGroup.new()
		for value in (SmaQuantBots.BUDGET_PRESETS if budget else SmaQuantBots.STOP_LOSS_PRESETS):
			var pill := SmaKit.toggle("$%dk" % (value / 1000) if budget else "%d%%" % value, group)
			pill.set_pressed_no_signal(value == (_bot_budget if budget else _bot_stop))
			pill.pressed.connect(_choose_pill.bind(value, budget))
			pills.add_child(pill)
		box.add_child(pills)

	var intraday := CheckBox.new()
	intraday.text = I18n.t("bots.intradayStop")
	var long_stop := not paired and _bot_direction != "short"
	intraday.disabled = not long_stop or not game.academy_is_tool_unlocked("order.stop")
	intraday.button_pressed = _bot_intraday_stop and not intraday.disabled
	intraday.tooltip_text = I18n.t("bots.stopLongOnly") if not long_stop \
		else (I18n.t("error.order.stopLocked") if intraday.disabled else "")
	intraday.toggled.connect(func(checked: bool): _bot_intraday_stop = checked)
	form.add_child(intraday)
	var check := SmaKit.button(I18n.t("chip.inspect"), func():
		_inspection = game.quant_grade_draft(_bot_ticker, _bot_strategy, _bot_stop, _bot_direction, _bot_pair_ticker, _bot_params)
		refresh("inspect")
		_reveal_inspection(), true)
	check.name = "QuantPreFlight"
	check.disabled = paired and _bot_pair_ticker.is_empty()
	box.add_child(check)
	if _inspection.get("ok", false):
		var row := SmaKit.hbox(8)
		row.name = "QuantInspection"
		var insp_mood := "praise" if _inspection.grade in ["S", "A"] else ("crisis" if _inspection.grade == "C" else "calm")
		row.add_child(SmaFloorActorDialog.portrait("chen_xi", insp_mood, 54))
		var details := SmaKit.vbox(4)
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var stamp := SmaKit.flow(6)
		var seal := _grade_stamp(_inspection.grade)
		seal.name = "InspectionSeal"
		stamp.add_child(seal)
		stamp.add_child(SmaKit.caption(I18n.t("chip.risk" if _inspection.overfitRisk else "chip.clear")))
		details.add_child(stamp)
		var stats: Dictionary = _inspection.metrics
		if game.origin_traits().researchHints:
			details.add_child(SmaKit.wrapped(I18n.t("trait.inspection",{"score":_inspection.score,
				"sr":"%.2f"%stats.get("sharpe",0),"excess":SmaFormat.pct(stats.totalReturnPct-stats.benchmarkReturnPct,1)}),12,SmaUiTheme.INFO))
		details.add_child(SmaKit.wrapped(I18n.t("chip.metrics", {"ret":SmaFormat.pct(stats.totalReturnPct, 1),
			"bench":SmaFormat.pct(stats.benchmarkReturnPct, 1), "dd":SmaFormat.pct_plain(absf(stats.maxDrawdownPct), 1),
			"stop":int(_inspection.recommendedStopPct)}), 12))
		details.add_child(SmaKit.wrapped(I18n.t(_inspection.verdictKey), 12, SmaUiTheme.ACCENT))
		row.add_child(details)
		box.add_child(row)
	elif not _inspection.is_empty():
		box.add_child(SmaKit.wrapped(I18n.t(_inspection.error, {"min":22}), 12))
	var deploy_btn := SmaKit.arcade_button(I18n.t("chip.deploy"), "buy", func():
		var res: Dictionary = game.deploy_quant_bot(_bot_ticker, _bot_strategy, _bot_budget,
			_bot_stop, _bot_params, intraday.button_pressed, _bot_direction, _bot_pair_ticker)
		if bool(res.get("ok", false)):
			_clear_check()
			select_rack(true))
	deploy_btn.name = "QuantLaunch"
	deploy_btn.disabled = not _inspection.get("ok", false) or bots.size() >= max_slots or (paired and (_bot_pair_ticker.is_empty()
		or not short_unlocked or SmaEtfs.is_etf(_bot_ticker)))
	if bots.size() >= max_slots:
		deploy_btn.tooltip_text = I18n.t("bots.errorSlots")
	elif paired and not short_unlocked:
		deploy_btn.tooltip_text = I18n.t("error.order.shortLocked")
	elif paired and (_bot_pair_ticker.is_empty() or SmaEtfs.is_etf(_bot_ticker)):
		deploy_btn.tooltip_text = I18n.t("bots.errorPair")
	deploy_btn.size_flags_vertical = Control.SIZE_SHRINK_END
	box.add_child(deploy_btn)
	if paired and not short_unlocked:
		box.add_child(SmaKit.wrapped(I18n.t("error.order.shortLocked"), 11))
	if not _bot_params.is_empty():
		box.add_child(SmaKit.muted(_describe_bot_params(_bot_params), 11))


func _render_signals() -> void:
	var candles: Array = _result.get("candles", [])
	if candles.is_empty():
		return
	var card := SmaKit.card(12)
	card.name = "QuantSignalChartCard"
	var box := SmaKit.vbox(6)
	card.add_child(box)
	var toggle := SmaKit.button(I18n.t("quant.signalPreview"))
	toggle.name = "QuantSignalToggle"
	toggle.toggle_mode = true
	toggle.button_pressed = _signal_fold.get(_mobile_layout, not _mobile_layout)
	box.add_child(toggle)
	var preview := SmaKit.vbox(4)
	preview.visible = toggle.button_pressed
	toggle.toggled.connect(func(expanded):
		_signal_fold[_mobile_layout] = expanded
		preview.visible = expanded)
	box.add_child(preview)
	var chart := SmaCandleChart.new()
	chart.name = "QuantSignalChart"
	chart.allow_price_actions = false
	chart.mouse_filter = Control.MOUSE_FILTER_PASS
	chart.custom_minimum_size = Vector2(240, 300)
	chart.set_candles(candles, "1D", _result["ticker"])
	chart.set_visible_count(30 if _mobile_layout else 75)
	var markers := []
	for trade in _result["trades"]:
		for side in ["buy", "sell"]:
			if side == "sell" and trade.get("open", false):
				continue
			var index := int(trade["entryIndex" if side == "buy" else "exitIndex"])
			if index >= 0 and index < candles.size():
				markers.append({"signalIndex": index, "date": candles[index]["d"], "side": side})
	chart.set_trade_markers(markers)
	if not markers.is_empty():
		chart._set_pan(candles.size() - 1 - int(markers[-1]["signalIndex"]) - chart.visible_count / 3)
	preview.add_child(chart)
	preview.add_child(SmaKit.muted(I18n.t("quant.signalHint" if not markers.is_empty() else "quant.tradesEmpty"), 11))
	_body.add_child(card)
