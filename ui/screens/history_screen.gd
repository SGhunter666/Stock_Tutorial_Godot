## Historical replay lab. Datasets are loaded on demand; the run account is
## independent from the academy exchange. No candle or quote is produced beyond
## the current day and tick.
class_name SmaHistoryScreen
extends SmaScreen

const TIMEFRAMES := ["1d", "1w", "1mo", "1y"]

var _mobile_layout := false
var _show_dca := false
var _lab_mobile_layout := false
var _list_scroll: ScrollContainer
var _list_view: VBoxContainer
var _lab_view: VBoxContainer
var _lab_scroll: ScrollContainer
var _scenario_id := ""
var _dataset: Dictionary = {}
var _selected_symbol := ""
var _timeframe := "1d"
var _playing := false
var _speed := 1
var _daily_mode := true
var _accum := 0.0
var _ui_accum := 0.0
var _loading_id := ""
var _daily_check: CheckBox
var _advance_tick_button: Button

var _date_label: Label
var _tick_label: Label
var _equity_label: Label
var _return_label: Label
var _play_button: Button
var _chart: SmaCandleChart
var _benchmark_chart: SmaLineChart
var _benchmark_meta: Label
var _chart_note: Label
var _quote_labels: Dictionary = {}
var _summary_labels: Dictionary = {}
var _ticker_rows: Dictionary = {}
var _ticker_groups: Dictionary = {}
var _ticker_list: VBoxContainer
var _ticker_search: LineEdit
var _pack_filter: OptionButton
var _pack_values: Array[String] = [""]
var _position_box: VBoxContainer
var _event_list: VBoxContainer
var _qty: SpinBox
var _ticket_feedback: Label
var _estimate_label: Label
var _show_headlines := true
var _last_event_date := ""
var _finish_announced := false
var _wire_label: Label
var _wire_countdown: Label
var _finish_banner: PanelContainer
var _finish_title: Label
var _finish_sub: Label


func set_mobile_layout(enabled: bool) -> void:
	if _mobile_layout == enabled:
		return
	_mobile_layout = enabled
	if _list_view == null or not visible:
		return
	refresh("resize")


func _build() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var root := SmaKit.vbox(12)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_list_view = SmaKit.vbox(12)
	_lab_view = SmaKit.vbox(10)
	_lab_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lab_scroll = SmaKit.scroll()
	_lab_scroll.visible = false
	_list_scroll = SmaKit.scroll()
	_list_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_scroll.add_child(_list_view)
	root.add_child(_list_scroll)
	root.add_child(_lab_scroll)
	_lab_scroll.add_child(_lab_view)
	visibility_changed.connect(func(): if not visible: _playing = false)


func refresh(_reason: String = "") -> void:
	if game == null or not game.started:
		return
	if _scenario_id == "":
		_list_scroll.visible = true
		_lab_scroll.visible = false
		_rebuild_scenarios()
		return
	_list_scroll.visible = false
	_lab_scroll.visible = true
	if _lab_view.get_child_count() == 0 or _lab_mobile_layout != _mobile_layout:
		_build_lab()
	_update_all()


func on_tick() -> void:
	pass


func _process(delta: float) -> void:
	if not visible or _scenario_id == "" or _dataset.is_empty() or not _playing \
			or _daily_mode:
		return
	var interval := 1.0 / float(_speed)
	_accum += delta
	var ticks := 0
	while _accum >= interval and ticks < 4:
		_accum -= interval
		_tick()
		ticks += 1
	if ticks > 0:
		_ui_accum += delta
		if _ui_accum >= 0.12:
			_ui_accum = 0.0
			_update_ticker_prices()
			_update_all()


# ---------------------------------------------------------------------------
# Scenario selection
# ---------------------------------------------------------------------------

func _rebuild_scenarios() -> void:
	SmaKit.clear_children(_list_view)
	var heading := SmaKit.vbox(2)
	heading.add_child(SmaKit.caption(I18n.t("history.scenarioEyebrow")))
	heading.add_child(SmaKit.title(I18n.t("history.title"), 24))
	var sub_lbl := SmaKit.muted(I18n.t("history.subtitle"), 13)
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(sub_lbl)
	_list_view.add_child(heading)
	var coach := SmaKit.coach_strip("su_he", "focus", I18n.t("history.coach"), 36)
	coach.name = "HistoryCoachStrip"
	_list_view.add_child(coach)
	var total_sc: int = Game.history.scenarios().size()
	var graded_sc: int = Game.history.graded_count()
	var done_sc: int = Game.history.completed_count()
	var arch := PanelContainer.new()
	arch.name = "HistoryArchiveSummary"
	arch.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.GOLD if done_sc > 0 else SmaUiTheme.BORDER, 9, false))
	var abox := SmaKit.vbox(3)
	arch.add_child(abox)
	var albl := SmaKit.label("★ " + I18n.t("history.archiveSummary", {
		"total": total_sc, "graded": graded_sc, "done": done_sc,
	}), 12, SmaUiTheme.GOLD if done_sc > 0 else SmaUiTheme.ACCENT)
	albl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	abox.add_child(albl)
	var abar := ProgressBar.new()
	abar.max_value = float(maxi(1, total_sc))
	abar.value = float(done_sc)
	abar.show_percentage = false
	abar.custom_minimum_size.y = 6
	abox.add_child(abar)
	_list_view.add_child(arch)
	if _loading_id != "":
		_list_view.add_child(SmaKit.label(I18n.t("history.loadingData",
			{"name": I18n.t(String(Game.history.scenario(_loading_id).get("titleKey", _loading_id)))}),
			15, SmaUiTheme.ACCENT))
		return
	var grid := GridContainer.new()
	grid.columns = 1 if _mobile_layout else 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_list_view.add_child(grid)
	for entry in Game.history.scenarios():
		grid.add_child(_scenario_card(entry))
	if not Game.history.legacy_runs.is_empty():
		var legacy_note := SmaKit.caption(I18n.t("history.legacyNotice"))
		legacy_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list_view.add_child(legacy_note)
	var note := SmaKit.muted(I18n.t("history.disclaimer"))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list_view.add_child(note)
	var source_note := SmaKit.caption(I18n.t("history.sourceNote"))
	source_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list_view.add_child(source_note)
	SmaKit.set_mobile_wrap(_list_view, _mobile_layout)


func _scenario_card(entry: Dictionary) -> Control:
	var sid := String(entry["id"])
	var best: Dictionary = Game.history.best_record(sid)
	var has_best := not best.is_empty()
	var is_new_crisis := entry.has("eraTag")
	var border_col := SmaUiTheme.BORDER
	if has_best:
		var vmeta := SmaHistoryService.survival_verdict(String(best.get("grade", "C")))
		border_col = Color(String(vmeta.get("colorHex", "#fbbf24")))
	elif is_new_crisis:
		border_col = SmaUiTheme.ACCENT
	var card := PanelContainer.new()
	card.name = "HistoryCard_" + sid
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL, border_col, 14, false))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = 256
	var box := SmaKit.vbox(7)
	card.add_child(box)
	var badge_row := SmaKit.flow(8)
	var era_txt := String(entry.get("eraTag", sid.substr(0, 4)))
	badge_row.add_child(SmaKit.label("▪ " + era_txt, 10, SmaUiTheme.GOLD if is_new_crisis else SmaUiTheme.DIM))
	var ev_count: int = (entry.get("events", []) as Array).size()
	badge_row.add_child(SmaKit.caption(I18n.t("history.eventsCount", {"count": ev_count})))
	if has_best:
		var bg := String(best.get("grade", "C"))
		var bmeta := SmaHistoryService.survival_verdict(bg)
		var bcol := Color(String(bmeta.get("colorHex", "#fbbf24")))
		var btxt := I18n.t("history.bestCompleted" if bool(best.get("completed", false)) else "history.bestGrade", {
			"badge": String(bmeta["badge"]),
			"grade": bg,
			"ret": SmaFormat.pct(float(best.get("returnPct", 0.0)), 1),
		})
		badge_row.add_child(SmaKit.label(btxt, 10, bcol))
	box.add_child(badge_row)
	var title_lbl := SmaKit.label(I18n.t(String(entry["titleKey"])), 17)
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(title_lbl)
	var sub_lbl := SmaKit.label(I18n.t(String(entry["subtitleKey"])), 12, SmaUiTheme.ACCENT)
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(sub_lbl)
	var desc := SmaKit.muted(I18n.t(String(entry["descKey"])), 12)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.y = 34
	box.add_child(desc)
	var meta := SmaKit.flow(10)
	meta.custom_minimum_size.y = 18
	meta.add_child(SmaKit.caption(I18n.t(String(entry["periodKey"]))))
	meta.add_child(SmaKit.caption(I18n.t(String(entry["difficultyKey"]))))
	if entry.has("tickerCount"):
		meta.add_child(SmaKit.caption(I18n.t("history.tickersCount",
			{"count": entry["tickerCount"]})))
	box.add_child(meta)
	var tips: Array = entry.get("tips", [])
	if not tips.is_empty():
		var tip := SmaKit.muted("· " + I18n.t(String(tips[0])), 12)
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip.custom_minimum_size.y = 30
		box.add_child(tip)
	box.add_child(SmaKit.spacer(0, true))
	var has_run := not Game.history.run(sid).is_empty()
	var button := SmaKit.button(I18n.t("history.continue" if has_run else "history.start"),
		_start_scenario.bind(sid), true)
	button.name = "HistoryStart_" + sid
	button.custom_minimum_size.y = 36
	box.add_child(button)
	var hint_lbl := SmaKit.caption(I18n.t("history.startHint"))
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint_lbl)
	return card


func open_scenario_ticker(scenario_id: String, ticker: String) -> void:
	if _scenario_id != scenario_id:
		await _start_scenario(scenario_id)
	if _scenario_id == scenario_id and not SmaHistoryService.ticker_data(_dataset, ticker).is_empty():
		_selected_symbol = ticker
		_update_all()


func _start_scenario(scenario_id: String) -> void:
	if _loading_id != "":
		return
	_loading_id = scenario_id
	_rebuild_scenarios()
	await get_tree().process_frame
	var dataset: Dictionary = Game.history.load_dataset(scenario_id)
	_loading_id = ""
	if dataset.is_empty():
		game.toast(I18n.t("history.loadError"))
		_rebuild_scenarios()
		return
	_dataset = dataset
	_scenario_id = scenario_id
	var run_data: Dictionary = Game.history.ensure_run(scenario_id, dataset, true)
	_daily_mode = bool(run_data["dailyMode"])
	_selected_symbol = String(run_data.get("selectedTicker", ""))
	if SmaHistoryService.ticker_data(dataset, _selected_symbol).is_empty() \
			and not dataset.get("tickers", []).is_empty():
		_selected_symbol = String(dataset["tickers"][0]["symbol"])
	_playing = false
	_accum = 0.0
	_ui_accum = 0.0
	_last_event_date = SmaHistoryService.current_date(dataset, int(run_data.get("dayIndex", 0)))
	_finish_announced = int(run_data.get("dayIndex", 0)) >= maxi(0, SmaHistoryService.bar_count(dataset) - 1)
	_list_scroll.visible = false
	_lab_scroll.visible = true
	SmaKit.clear_children(_lab_view)
	_build_lab()
	_update_ticker_prices()
	_update_all()


# ---------------------------------------------------------------------------
# Lab layout
# ---------------------------------------------------------------------------

func _build_lab() -> void:
	var qty := _qty.value if is_instance_valid(_qty) else 10.0
	_lab_mobile_layout = _mobile_layout
	SmaKit.clear_children(_lab_view)
	var scenario := Game.history.scenario(_scenario_id)
	var top := SmaKit.card(10)
	var top_box := SmaKit.vbox(4)
	top.add_child(top_box)
	var top_row: Container = SmaKit.flow(8) if _mobile_layout else SmaKit.hbox(12)
	top_box.add_child(top_row)
	top_row.add_child(SmaKit.button(I18n.t("history.backToList"), _back_to_list))
	var title_box := SmaKit.vbox(1)
	title_box.add_child(SmaKit.label(I18n.t(String(scenario.get("titleKey", ""))), 17))
	var meta_row := SmaKit.hbox(10)
	_date_label = SmaKit.caption("—")
	_tick_label = SmaKit.caption("—")
	meta_row.add_child(_date_label)
	meta_row.add_child(_tick_label)
	title_box.add_child(meta_row)
	top_row.add_child(title_box)
	if not _mobile_layout:
		top_row.add_child(SmaKit.hspacer())
	var stats := SmaKit.vbox(1)
	stats.add_child(SmaKit.caption(I18n.t("history.statEquity")))
	_equity_label = SmaKit.label("—", 15)
	stats.add_child(_equity_label)
	top_row.add_child(stats)
	var pnl := SmaKit.vbox(1)
	pnl.add_child(SmaKit.caption(I18n.t("history.statPnl")))
	_return_label = SmaKit.label("—", 15)
	pnl.add_child(_return_label)
	top_row.add_child(pnl)
	_play_button = SmaKit.button(I18n.t("history.play"), _toggle_play)
	_play_button.disabled = _daily_mode
	top_row.add_child(_play_button)
	var speed_group := ButtonGroup.new()
	for value in [1, 5, 20]:
		var button := SmaKit.toggle("%d×" % value, speed_group)
		button.custom_minimum_size.x = 40
		button.button_pressed = value == 1
		button.pressed.connect(_set_speed.bind(value))
		top_row.add_child(button)
	_advance_tick_button = SmaKit.button(I18n.t("history.advanceTick"), _advance_tick)
	_advance_tick_button.disabled = _daily_mode
	top_row.add_child(_advance_tick_button)
	top_row.add_child(SmaKit.button(I18n.t("history.nextDay"), _advance_day))
	top_row.add_child(SmaKit.button(I18n.t("history.nextEvent"), _next_event))
	top_row.add_child(SmaKit.button(I18n.t("history.resetShort"), _reset))
	var mode_row: BoxContainer = SmaKit.vbox(4) if _mobile_layout else SmaKit.hbox(8)
	_daily_check = CheckBox.new()
	_daily_check.text = I18n.t("history.dailyMode")
	_daily_check.button_pressed = _daily_mode
	_daily_check.toggled.connect(_on_daily_mode_toggled)
	mode_row.add_child(_daily_check)
	var mode_hint := SmaKit.muted(I18n.t("history.dailyModeHint"), 10)
	if _mobile_layout:
		mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_row.add_child(mode_hint)
	var hl_check := CheckBox.new()
	hl_check.name = "HistoryHeadlineToggle"
	hl_check.text = I18n.t("history.headlineToggle")
	hl_check.button_pressed = _show_headlines
	hl_check.toggled.connect(func(v: bool): _show_headlines = v)
	mode_row.add_child(hl_check)
	top_box.add_child(mode_row)
	_lab_view.add_child(top)

	# Breaking Crisis News Wire strip + countdown to next historical shock
	var wire := PanelContainer.new()
	wire.name = "CrisisWireBanner"
	wire.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.WARNING, 8, false))
	var wrow: BoxContainer = SmaKit.vbox(4) if _mobile_layout else SmaKit.hbox(10)
	_wire_label = SmaKit.label("", 11, SmaUiTheme.TEXT)
	_wire_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wire_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrow.add_child(_wire_label)
	_wire_countdown = SmaKit.label("", 10, SmaUiTheme.GOLD)
	if _mobile_layout:
		_wire_countdown.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wrow.add_child(_wire_countdown)
	var quick_poster := SmaKit.button("★ " + I18n.t("history.posterShort"), _open_history_poster)
	quick_poster.name = "HistoryQuickPosterBtn"
	SmaKit.set_small_font(quick_poster, 10)
	wrow.add_child(quick_poster)
	wire.add_child(wrow)
	_lab_view.add_child(wire)

	# End-of-crisis survival verdict callout (visible when scenario completes)
	_finish_banner = PanelContainer.new()
	_finish_banner.name = "HistoryFinishBanner"
	_finish_banner.visible = false
	_finish_banner.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.GOLD, 10, false))
	var frow: BoxContainer = SmaKit.vbox(6) if _mobile_layout else SmaKit.hbox(12)
	var fcol := SmaKit.vbox(2)
	fcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_finish_title = SmaKit.label("", 15, SmaUiTheme.GOLD)
	_finish_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fcol.add_child(_finish_title)
	_finish_sub = SmaKit.muted("", 11)
	_finish_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fcol.add_child(_finish_sub)
	frow.add_child(fcol)
	var fbtn := SmaKit.button("★ " + I18n.t("history.openSurvivalPoster"), _open_history_poster, true)
	fbtn.name = "HistoryFinishPosterBtn"
	frow.add_child(fbtn)
	_finish_banner.add_child(frow)
	_lab_view.add_child(_finish_banner)

	var body: BoxContainer = SmaKit.vbox(10) if _mobile_layout else SmaKit.hbox(12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lab_view.add_child(body)

	var left := SmaKit.card(10)
	left.custom_minimum_size.x = 0 if _mobile_layout else 290
	var left_box := SmaKit.vbox(6)
	left.add_child(left_box)
	left_box.add_child(SmaKit.label(I18n.t("history.universeTitle"), 13))
	_ticker_search = LineEdit.new()
	_ticker_search.placeholder_text = I18n.t("history.filterPlaceholder")
	_ticker_search.text_changed.connect(func(_text): _apply_ticker_filter())
	left_box.add_child(_ticker_search)
	_pack_filter = OptionButton.new()
	_pack_filter.clip_text = _mobile_layout
	_pack_filter.fit_to_longest_item = not _mobile_layout
	_pack_filter.add_item(I18n.t("history.allGroups"))
	_pack_values = [""]
	_pack_filter.item_selected.connect(func(_index): _apply_ticker_filter())
	left_box.add_child(_pack_filter)
	var ticker_scroll := SmaKit.scroll(156 if _mobile_layout else 320)
	_ticker_list = SmaKit.vbox(1)
	ticker_scroll.add_child(_ticker_list)
	left_box.add_child(ticker_scroll)
	body.add_child(left)

	var center := SmaKit.vbox(12)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(center)
	var chart_card := SmaKit.card(10)
	var chart_box := SmaKit.vbox(6)
	chart_card.add_child(chart_box)
	var chart_head: Container = SmaKit.flow(6) if _mobile_layout else SmaKit.hbox(6)
	chart_head.add_child(SmaKit.label(I18n.t("history.chartTitle"), 14))
	if not _mobile_layout:
		chart_head.add_child(SmaKit.hspacer())
	var timeframe_group := ButtonGroup.new()
	for timeframe in TIMEFRAMES:
		var button := SmaKit.toggle(I18n.t("history.tf.%s" % timeframe), timeframe_group)
		SmaKit.set_small_font(button, 11)
		button.pressed.connect(_on_timeframe.bind(timeframe))
		if timeframe == _timeframe:
			button.button_pressed = true
		chart_head.add_child(button)
	chart_box.add_child(chart_head)
	_chart = SmaCandleChart.new()
	_chart.custom_minimum_size = Vector2(240, 240) if _mobile_layout else Vector2(270, 300)
	chart_box.add_child(_chart)
	_chart_note = SmaKit.caption("")
	chart_box.add_child(_chart_note)
	center.add_child(chart_card)
	var benchmark_card := SmaKit.card(10)
	var benchmark_box := SmaKit.vbox(6)
	benchmark_card.add_child(benchmark_box)
	var benchmark_head := SmaKit.flow(6)
	benchmark_head.add_child(SmaKit.label(I18n.t("history.benchmarkCurve"), 14))
	_benchmark_meta = SmaKit.caption("")
	_benchmark_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var dca := SmaKit.toggle(I18n.t("history.showDca"))
	dca.button_pressed = _show_dca
	dca.toggled.connect(func(enabled: bool):
		_show_dca = enabled
		_update_benchmark(Game.history.summary(_scenario_id, _dataset)))
	benchmark_head.add_child(dca)
	benchmark_head.add_child(SmaKit.button(I18n.t("history.exportPoster"), _open_history_poster))
	benchmark_box.add_child(benchmark_head)
	benchmark_box.add_child(_benchmark_meta)
	_benchmark_chart = SmaLineChart.new()
	_benchmark_chart.custom_minimum_size = Vector2(240 if _mobile_layout else 320, 132)
	benchmark_box.add_child(_benchmark_chart)
	center.add_child(benchmark_card)

	var events_card := SmaKit.card(10)
	var events_box := SmaKit.vbox(5)
	events_card.add_child(events_box)
	events_box.add_child(SmaKit.label(I18n.t("history.eventsTitle"), 13))
	var events_scroll := SmaKit.scroll(80)
	_event_list = SmaKit.vbox(3)
	events_scroll.add_child(_event_list)
	events_box.add_child(events_scroll)
	center.add_child(events_card)

	var right := SmaKit.vbox(10)
	right.custom_minimum_size.x = 0 if _mobile_layout else 330
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _mobile_layout else Control.SIZE_SHRINK_END
	body.add_child(right)

	var quote_card := SmaKit.card(10)
	var quote_box := SmaKit.vbox(4)
	quote_card.add_child(quote_box)
	quote_box.add_child(SmaKit.label(I18n.t("history.selected"), 13))
	for key in ["last", "change", "open", "high", "low", "volume"]:
		var row := SmaKit.hbox(8)
		var label_key := "history.closePrice" if key == "last" else "market.%s" % key
		row.add_child(SmaKit.caption(I18n.t(label_key)))
		row.add_child(SmaKit.hspacer())
		var value := SmaKit.label("—", 12)
		_quote_labels[key] = value
		row.add_child(value)
		quote_box.add_child(row)
	right.add_child(quote_card)

	var ticket_card := SmaKit.card(10)
	var ticket := SmaKit.vbox(6)
	ticket_card.add_child(ticket)
	ticket.add_child(SmaKit.label(I18n.t("history.ticketTitle"), 13))
	ticket.add_child(SmaKit.caption(I18n.t("history.ticketSubtitle")))
	var qty_row := SmaKit.hbox(8)
	qty_row.add_child(SmaKit.caption(I18n.t("trade.qty")))
	qty_row.add_child(SmaKit.hspacer())
	_qty = SpinBox.new()
	_qty.min_value = 1
	_qty.max_value = 1000000
	_qty.step = 1
	_qty.value = qty
	_qty.custom_minimum_size.x = 120
	_qty.value_changed.connect(func(_value): _update_ticket_estimate())
	qty_row.add_child(_qty)
	ticket.add_child(qty_row)
	var estimate_row := SmaKit.hbox(8)
	estimate_row.add_child(SmaKit.caption(I18n.t("trade.estimate")))
	estimate_row.add_child(SmaKit.hspacer())
	_estimate_label = SmaKit.label("—", 12)
	estimate_row.add_child(_estimate_label)
	ticket.add_child(estimate_row)
	var buttons := GridContainer.new()
	buttons.columns = 2
	for side in ["buy", "sell", "short", "cover"]:
		var button := SmaKit.button(I18n.t("trade." + side), _trade.bind(side), side == "buy")
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
	ticket.add_child(buttons)
	_ticket_feedback = SmaKit.muted("")
	_ticket_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ticket.add_child(_ticket_feedback)
	ticket.add_child(SmaKit.caption(I18n.t("history.fillNote")))
	right.add_child(ticket_card)

	var positions_card := SmaKit.card(10)
	var positions_box := SmaKit.vbox(4)
	positions_card.add_child(positions_box)
	positions_box.add_child(SmaKit.label(I18n.t("history.positionsTitle"), 13))
	_position_box = SmaKit.vbox(2)
	positions_box.add_child(_position_box)
	right.add_child(positions_card)

	var summary_card := SmaKit.card(10)
	var summary_box := SmaKit.vbox(4)
	summary_card.add_child(summary_box)
	summary_box.add_child(SmaKit.label(I18n.t("history.summaryTitle"), 13))
	for key in ["equity", "pnl", "benchmark", "cash", "availableCash", "shortCollateral", "drawdown", "trades", "winRate"]:
		var row := SmaKit.hbox(8)
		var label_keys := {
			"equity": "history.statEquity", "pnl": "history.statPnl",
			"benchmark": "history.statBenchmark", "cash": "history.statCash",
			"availableCash": "history.statAvailable", "shortCollateral": "history.statCollateral",
			"drawdown": "history.statDrawdown", "trades": "history.statTrades",
			"winRate": "history.statWinRate",
		}
		row.add_child(SmaKit.caption(I18n.t(String(label_keys.get(key, "")))))
		row.add_child(SmaKit.hspacer())
		var value := SmaKit.label("—", 12)
		_summary_labels[key] = value
		row.add_child(value)
		summary_box.add_child(row)
	right.add_child(summary_card)

	_build_ticker_list()
	SmaKit.set_touch_targets(_lab_view, _mobile_layout)
	SmaKit.set_mobile_wrap(_lab_view, _mobile_layout)


func _build_ticker_list() -> void:
	SmaKit.clear_children(_ticker_list)
	_ticker_rows.clear()
	_ticker_groups.clear()
	_pack_values = [""]
	SmaKit.clear_children(_pack_filter)
	_pack_filter.add_item(I18n.t("history.allGroups"))
	for ticker in _dataset.get("tickers", []):
		var symbol := String(ticker.get("symbol", ""))
		var group := String(ticker.get("pack", ""))
		if group == "":
			group = String(ticker.get("sector", ""))
		_ticker_groups[symbol] = group
		if not _pack_values.has(group):
			_pack_values.append(group)
			var label := I18n.t("history.pack.%s" % group) if I18n.has_key("history.pack.%s" % group) \
				else SmaKit.sector_label(group)
			_pack_filter.add_item(label)
		var panel := PanelContainer.new()
		var r_bg := SmaUiTheme.PANEL if _ticker_rows.size() % 2 == 0 else SmaUiTheme.PANEL_ALT
		var r_rim := Color("#c49a68") if SmaUiTheme.mode == "light" else Color("#090f1d")
		panel.add_theme_stylebox_override("panel", SmaPixelArt.row_box(r_bg, r_rim, 6, 4))
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		panel.gui_input.connect(_on_ticker_input.bind(symbol))
		var row := SmaKit.hbox(6)
		panel.add_child(row)
		row.add_child(SmaKit.cell(symbol, 0.7, HORIZONTAL_ALIGNMENT_LEFT, SmaUiTheme.ACCENT, 11))
		row.add_child(SmaKit.cell(String(ticker.get("name", "")), 1.3, HORIZONTAL_ALIGNMENT_LEFT,
			SmaUiTheme.MUTED, 10))
		var last := SmaKit.cell("—", 0.8, HORIZONTAL_ALIGNMENT_RIGHT, SmaUiTheme.TEXT, 11)
		var change := SmaKit.cell("—", 0.8, HORIZONTAL_ALIGNMENT_RIGHT, SmaUiTheme.MUTED, 10)
		row.add_child(last)
		row.add_child(change)
		_ticker_list.add_child(panel)
		_ticker_rows[symbol] = {"panel": panel, "last": last, "change": change}
	_apply_ticker_filter()


func _apply_ticker_filter() -> void:
	var query := _ticker_search.text.strip_edges().to_lower() if _ticker_search != null else ""
	var group := ""
	var selected := _pack_filter.selected if _pack_filter != null else 0
	if selected > 0 and selected < _pack_values.size():
		group = _pack_values[selected]
	var tickers_by_symbol := {}
	for ticker in _dataset.get("tickers", []):
		tickers_by_symbol[String(ticker.get("symbol", ""))] = ticker
	for symbol in _ticker_rows.keys():
		var ticker: Dictionary = tickers_by_symbol.get(symbol, {})
		var matches := (query == "" or String(symbol).to_lower().contains(query)
			or String(ticker.get("name", "")).to_lower().contains(query))
		if group != "" and String(_ticker_groups.get(symbol, "")) != group:
			matches = false
		_ticker_rows[symbol]["panel"].visible = matches
	_update_ticker_prices()


func _update_ticker_prices() -> void:
	if _dataset.is_empty() or _scenario_id == "":
		return
	var run_data := Game.history.run(_scenario_id)
	var day := int(run_data.get("dayIndex", 0))
	var tick := int(run_data.get("tick", 0))
	for symbol in _ticker_rows.keys():
		var row: Dictionary = _ticker_rows[symbol]
		if not row["panel"].visible:
			continue
		var quote := SmaHistoryService.quote_at_tick(_dataset, String(symbol), day, tick)
		var last := float(quote.get("last", 0.0))
		var change := float(quote.get("changePct", 0.0))
		row["last"].text = SmaFormat.num(last, 2)
		row["change"].text = SmaFormat.pct(change)
		row["change"].add_theme_color_override("font_color", SmaKit.value_color(change))


func _on_ticker_input(event: InputEvent, symbol: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_selected_symbol = symbol
		var run_data := Game.history.run(_scenario_id)
		if not run_data.is_empty():
			run_data["selectedTicker"] = symbol
		_update_all()


# ---------------------------------------------------------------------------
# Clock and controls
# ---------------------------------------------------------------------------

func _tick() -> void:
	var prev_date := _last_event_date
	var result: Dictionary = Game.history.advance_tick(_scenario_id, _dataset)
	if bool(result.get("dayClosed", false)) or bool(result.get("reachedEnd", false)):
		Game.history.record_best(_scenario_id, _dataset, bool(result.get("reachedEnd", false)))
		Game.history_commit()
	_check_crossed_events(prev_date, bool(result.get("reachedEnd", false)))
	if bool(result.get("reachedEnd", false)):
		_playing = false
		_play_button.text = I18n.t("history.play")
		game.toast(I18n.t("history.atEnd"))


func _toggle_play() -> void:
	if _daily_mode:
		return
	_playing = not _playing
	_play_button.text = I18n.t("history.pause" if _playing else "history.play")


func _set_speed(value: int) -> void:
	_speed = value


func _on_timeframe(timeframe: String) -> void:
	_timeframe = timeframe
	_update_chart()


func _on_daily_mode_toggled(value: bool) -> void:
	_daily_mode = value
	_playing = false
	_accum = 0.0
	_ui_accum = 0.0
	if _play_button != null:
		_play_button.text = I18n.t("history.play")
		_play_button.disabled = _daily_mode
	if _advance_tick_button != null:
		_advance_tick_button.disabled = _daily_mode
	Game.history.set_daily_mode(_scenario_id, _daily_mode)
	Game.history_commit()
	_update_all()


func _advance_tick() -> void:
	_playing = false
	_play_button.text = I18n.t("history.play")
	_tick()
	Game.history_commit()
	_update_all()


func _advance_day() -> void:
	_playing = false
	_play_button.text = I18n.t("history.play")
	var prev_date := _last_event_date
	var result: Dictionary = Game.history.advance_day(_scenario_id, _dataset, _daily_mode)
	var ended := bool(result.get("reachedEnd", false))
	Game.history.record_best(_scenario_id, _dataset, ended)
	Game.history_commit()
	_check_crossed_events(prev_date, ended)
	if ended:
		game.toast(I18n.t("history.atEnd"))
	_update_all()


func _next_event() -> void:
	_playing = false
	_play_button.text = I18n.t("history.play")
	var prev_date := _last_event_date
	var result: Dictionary = Game.history.advance_to_event(_scenario_id, _dataset, _daily_mode)
	var ended := bool(result.get("reachedEnd", false))
	Game.history.record_best(_scenario_id, _dataset, ended)
	Game.history_commit()
	_check_crossed_events(prev_date, ended)
	if ended:
		game.toast(I18n.t("history.noMoreEvents"))
	_update_all()


func _reset() -> void:
	_playing = false
	_play_button.text = I18n.t("history.play")
	var run_data: Dictionary = Game.history.reset_run(_scenario_id, _daily_mode)
	_selected_symbol = String(run_data.get("selectedTicker", ""))
	if _selected_symbol == "" and not _dataset.get("tickers", []).is_empty():
		_selected_symbol = String(_dataset["tickers"][0]["symbol"])
	_last_event_date = SmaHistoryService.current_date(_dataset, int(run_data.get("dayIndex", 0)))
	_finish_announced = false
	Game.history_commit()
	game.toast(I18n.t("history.resetDone"))
	_update_all()


func _check_crossed_events(prev_date: String, reached_end: bool) -> void:
	if _scenario_id == "" or _dataset.is_empty():
		return
	var run_data := Game.history.run(_scenario_id)
	var cur_date := SmaHistoryService.current_date(_dataset, int(run_data.get("dayIndex", 0)))
	if cur_date == "":
		return
	var crossed: Array = Game.history.events_between(_scenario_id, prev_date, cur_date)
	_last_event_date = cur_date
	var main := get_tree().get_first_node_in_group("main") as SmaMain
	if main == null:
		return
	if reached_end and not _finish_announced:
		_finish_announced = true
		var s := Game.history.summary(_scenario_id, _dataset)
		var g := String(s.get("survivalGrade", "C"))
		var verd := SmaHistoryService.survival_verdict(g)
		var sc_title := I18n.t(String(Game.history.scenario(_scenario_id).get("titleKey", _scenario_id)))
		var sfx := "award_fanfare" if g in ["S", "A"] else "ending_seal"
		Game.sound_requested.emit(sfx)
		if _show_headlines:
			main.show_headline({
				"kickerKey": "headline.kicker.history",
				"titleKey": "history.finishHeadlineTitle",
				"bodyKey": "history.finishHeadlineBody",
				"tone": "milestone" if g in ["S", "A", "B"] else "crisis",
				"badge": "%s [%s] %s" % [String(verd["badge"]), g, SmaFormat.pct(float(s["returnPct"]), 1)],
				"stamp": "%s · %s" % [cur_date, I18n.t("history.archiveStamp")],
				"params": {
					"scenario": sc_title,
					"grade": g,
					"verdict": I18n.t(String(verd["titleKey"])),
					"ret": SmaFormat.pct(float(s["returnPct"]), 2),
					"alpha": SmaFormat.pct(float(s["alphaPct"]), 2),
					"dd": SmaFormat.pct_plain(float(s["maxDrawdown"]), 1),
				},
			})
		return
	if crossed.is_empty():
		return
	var latest: Dictionary = crossed[-1]
	var tone_raw := String(latest.get("tone", "neutral"))
	var hl_tone := "crisis" if tone_raw == "down" else ("bull" if tone_raw == "up" else "wave")
	var badge_txt := I18n.t("history.wireTag.down" if tone_raw == "down" else (
		"history.wireTag.up" if tone_raw == "up" else "history.wireTag.neutral"))
	var sfx_key := "headline_crisis" if tone_raw == "down" else (
		"headline_bull" if tone_raw == "up" else "headline_wave")
	Game.sound_requested.emit(sfx_key)
	if _show_headlines:
		var ev_date := String(latest.get("date", cur_date))
		main.show_headline({
			"kickerKey": "headline.kicker.history",
			"titleKey": String(latest.get("titleKey", "")),
			"bodyKey": String(latest.get("textKey", "")),
			"tone": hl_tone,
			"badge": badge_txt,
			"stamp": "%s · %s" % [ev_date, I18n.t("history.archiveStamp")],
		})


func _back_to_list() -> void:
	_playing = false
	_scenario_id = ""
	_dataset = {}
	SmaKit.clear_children(_lab_view)
	refresh()


# ---------------------------------------------------------------------------
# Trade and dynamic updates
# ---------------------------------------------------------------------------

func _trade(side: String) -> void:
	if _selected_symbol == "":
		game.toast(I18n.t("history.noSelection"))
		return
	var result: Dictionary = Game.history.trade(_scenario_id, _dataset, {
		"symbol": _selected_symbol, "side": side, "qty": int(_qty.value),
	})
	if not bool(result.get("ok", false)):
		game.toast(I18n.t(String(result.get("error", "history.invalidOrder"))))
		return
	var price := float(result.get("price", 0.0))
	_ticket_feedback.text = "%s %s %s @ %s" % [I18n.t("trade." + side),
		SmaFormat.quantity(float(_qty.value)), _selected_symbol, SmaFormat.money(price)]
	game.toast(_ticket_feedback.text)
	Game.history_commit()
	_update_all()


func _update_all() -> void:
	if _scenario_id == "" or _dataset.is_empty() or game == null:
		return
	var run_data := Game.history.run(_scenario_id)
	if run_data.is_empty():
		return
	var day := int(run_data.get("dayIndex", 0))
	var tick := int(run_data.get("tick", 0))
	_date_label.text = SmaHistoryService.current_date(_dataset, day)
	_tick_label.text = I18n.t("history.dailyLabel") if _daily_mode \
		and tick == SmaHistoryService.TICKS_PER_DAY - 1 else I18n.t("history.tickOf", {
			"tick": tick + 1, "total": SmaHistoryService.TICKS_PER_DAY})
	if _play_button != null:
		_play_button.disabled = _daily_mode
	if _advance_tick_button != null:
		_advance_tick_button.disabled = _daily_mode
	var summary: Dictionary = Game.history.summary(_scenario_id, _dataset)
	_equity_label.text = SmaFormat.money(float(summary["equity"]))
	_return_label.text = SmaFormat.pct(float(summary["returnPct"]))
	_return_label.add_theme_color_override("font_color", SmaKit.value_color(float(summary["returnPct"])))
	_update_quote(day, tick)
	_update_chart()
	_update_positions()
	_update_summary(summary)
	_update_benchmark(summary)
	_update_events(day)
	_update_ticker_prices()
	_update_ticket_estimate()


func _update_benchmark(summary: Dictionary) -> void:
	var curve := Game.history.benchmark_curve(_scenario_id, _dataset)
	_benchmark_chart.set_series(curve["portfolio"], SmaUiTheme.ACCENT, "pct", curve["startDate"], curve["endDate"])
	var dates: Array = []
	for sample: Vector2i in curve["samples"]:
		dates.append(SmaHistoryService.current_date(_dataset, sample.x))
	_benchmark_chart.set_x_labels(dates, I18n.t("lineChart.accountReturn"))
	_benchmark_chart.set_overlay_series(curve["reference"], SmaUiTheme.GOLD, curve["symbol"])
	_benchmark_chart.set_zero_line(true)
	var dca := Game.history.dca_benchmark_curve(_scenario_id, _dataset, 12, curve) if _show_dca else {}
	_benchmark_chart.set_second_overlay_series(dca.get("dcaPct", []), Color("#f0a1df"), I18n.t("history.dcaLegend"))
	_benchmark_meta.text = I18n.t("history.benchmarkGrade", {
		"alpha": SmaFormat.pct(float(summary["alphaPct"]), 2), "grade": summary["survivalGrade"],
	})

	if not dca.get("dcaPct", []).is_empty():
		_benchmark_meta.text += " · " + I18n.t("history.dcaAlpha", {
			"return": SmaFormat.pct(float(dca["dcaReturnPct"]), 2),
			"alpha": SmaFormat.pct(float(summary["returnPct"]) - float(dca["dcaReturnPct"]), 2),
		})


func _open_history_poster() -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main == null:
		return
	var summary := Game.history.summary(_scenario_id, _dataset)
	var curve := Game.history.benchmark_curve(_scenario_id, _dataset)
	var dca := Game.history.dca_benchmark_curve(_scenario_id, _dataset, 12, curve)
	var ev_info := Game.history.next_event_info(_scenario_id, _dataset, int(summary.get("dayIndex", 0)))
	var report := {
		"scenarioId": _scenario_id,
		"scenarioTitle": I18n.t(Game.history.scenario(_scenario_id)["titleKey"]),
		"badge": I18n.t("history.badge.%s" % _scenario_id),
		"playerName": String(Game.settings.get("playerName", "")),
		"date": _date_label.text, "equity": summary["equity"], "netReturnPct": summary["returnPct"],
		"maxDrawdownPct": summary["maxDrawdown"], "winRatePct": summary["winRate"],
		"totalTrades": summary["trades"], "alphaPct": summary["alphaPct"],
		"survivalGrade": summary["survivalGrade"],
		"eventsSeen": int(ev_info.get("seenCount", 0)),
		"eventsTotal": int(ev_info.get("totalCount", 0)),
		"goldSeal": String(summary["survivalGrade"]) in ["S", "A"],
		"benchmarkCurve": curve, "dcaCurve": dca,
		"dcaAlphaPct": float(summary["returnPct"]) - float(dca["dcaReturnPct"]),
	}
	var poster := SmaReportPoster.new()
	main.add_child(poster)
	poster.setup(Game, {}, report)


func _update_quote(day: int, tick: int) -> void:
	if _selected_symbol == "":
		for key in _quote_labels.keys():
			_quote_labels[key].text = "—"
		return
	var quote := SmaHistoryService.quote_at_tick(_dataset, _selected_symbol, day, tick)
	var values := {
		"last": SmaFormat.num(float(quote.get("last", 0.0)), 2),
		"change": SmaFormat.pct(float(quote.get("changePct", 0.0))),
		"open": SmaFormat.num(float(quote.get("open", 0.0)), 2),
		"high": SmaFormat.num(float(quote.get("high", 0.0)), 2),
		"low": SmaFormat.num(float(quote.get("low", 0.0)), 2),
		"volume": SmaFormat.compact(float(quote.get("volume", 0))),
	}
	for key in values.keys():
		if _quote_labels.has(key):
			_quote_labels[key].text = String(values[key])
	if _quote_labels.has("change"):
		_quote_labels["change"].add_theme_color_override("font_color",
			SmaKit.value_color(float(quote.get("changePct", 0.0))))


func _update_chart() -> void:
	if _selected_symbol == "" or _dataset.is_empty():
		_chart.set_candles([], _timeframe, I18n.t("history.noSelection"))
		_chart_note.text = ""
		return
	var run_data := Game.history.run(_scenario_id)
	var day := int(run_data.get("dayIndex", 0))
	var tick := int(run_data.get("tick", 0))
	var quote := SmaHistoryService.quote_at_tick(_dataset, _selected_symbol, day, tick)
	var result := SmaHistoryService.history_candles(_dataset, _selected_symbol, day, tick,
		_timeframe, float(quote.get("last", 0.0)))
	var tf_label := I18n.t("history.tf.%s" % _timeframe)
	_chart.set_candles(result.get("candles", []), _timeframe,
		"%s · %s" % [_selected_symbol, tf_label])
	var count := int(result.get("candles", []).size())
	_chart_note.text = I18n.t("history.chartNote", {"count": count, "tf": tf_label})


func _update_positions() -> void:
	SmaKit.clear_children(_position_box)
	var rows: Array = Game.history.position_rows(_scenario_id, _dataset)
	if rows.is_empty():
		_position_box.add_child(SmaKit.muted(I18n.t("history.noPositions")))
		return
	for row in rows:
		_position_box.add_child(SmaKit.data_row([
			"%s %s" % [row["symbol"], I18n.t("history.direction." + String(row["side"]))],
			SmaFormat.quantity(float(row["qty"])),
			SmaFormat.num(float(row["avgCost"]), 2), SmaFormat.num(float(row["last"]), 2),
			SmaFormat.signed_money(float(row["unrealized"])),
		], [1.2, 0.7, 0.9, 0.9, 1.1], [SmaUiTheme.ACCENT, SmaUiTheme.TEXT,
			SmaUiTheme.MUTED, SmaUiTheme.TEXT, SmaKit.value_color(float(row["unrealized"]))],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))


func _update_summary(summary: Dictionary) -> void:
	var cash := float(summary["cash"])
	var available := float(summary.get("availableCash", cash))
	var collateral := maxf(0.0, cash - available)
	for key in ["availableCash", "shortCollateral"]:
		_summary_labels[key].get_parent().visible = collateral > 0.01
	var values := {
		"equity": SmaFormat.money(float(summary["equity"])),
		"pnl": SmaFormat.signed_money(float(summary["equity"]) - float(summary["initialCash"])),
		"benchmark": SmaFormat.pct(float(summary["benchmarkPct"])),
		"cash": SmaFormat.money(cash),
		"availableCash": SmaFormat.money(available),
		"shortCollateral": SmaFormat.money(collateral),
		"drawdown": SmaFormat.num(float(summary["maxDrawdown"]), 2) + "%",
		"trades": str(int(summary["trades"])),
		"winRate": SmaFormat.num(float(summary["winRate"]), 1) + "%",
	}
	for key in values.keys():
		if _summary_labels.has(key):
			_summary_labels[key].text = String(values[key])
	if _summary_labels.has("pnl"):
		_summary_labels["pnl"].add_theme_color_override("font_color",
			SmaKit.value_color(float(summary["returnPct"])))


func _update_events(day: int) -> void:
	SmaKit.clear_children(_event_list)
	var date := SmaHistoryService.current_date(_dataset, day)
	var events: Array = Game.history.events_up_to(_scenario_id, date)
	var info := Game.history.next_event_info(_scenario_id, _dataset, day)
	if is_instance_valid(_wire_label):
		if events.is_empty():
			_wire_label.text = "▪ " + I18n.t("history.wireStandby")
			_wire_label.add_theme_color_override("font_color", SmaUiTheme.MUTED)
		else:
			var lat: Dictionary = events[-1]
			var lt := String(lat.get("tone", "neutral"))
			var lcol := SmaUiTheme.NEGATIVE if lt == "down" else (
				SmaUiTheme.POSITIVE if lt == "up" else SmaUiTheme.ACCENT)
			var prefix := "! " if lt == "down" else ("▲ " if lt == "up" else "◆ ")
			_wire_label.text = "%s[%s] %s — %s" % [
				prefix,
				String(lat.get("date", "")),
				I18n.t(String(lat.get("titleKey", ""))),
				I18n.t(String(lat.get("textKey", ""))),
			]
			_wire_label.add_theme_color_override("font_color", lcol)
	if is_instance_valid(_wire_countdown):
		var sleft := int(info.get("sessionsLeft", -1))
		var seen_c := int(info.get("seenCount", 0))
		var tot_c := int(info.get("totalCount", 0))
		_wire_countdown.text = I18n.t("history.wireCountdown", {
			"days": sleft, "seen": seen_c, "total": tot_c,
		}) if sleft > 0 else I18n.t("history.wireAllSeen", {"seen": seen_c, "total": tot_c})
	if is_instance_valid(_finish_banner):
		var at_end := day >= maxi(0, SmaHistoryService.bar_count(_dataset) - 1)
		_finish_banner.visible = at_end
		if at_end:
			var sum_end := Game.history.summary(_scenario_id, _dataset)
			var g_end := String(sum_end.get("survivalGrade", "C"))
			var verd := SmaHistoryService.survival_verdict(g_end)
			_finish_title.text = "%s [%s] %s · %s" % [
				String(verd["badge"]), g_end, I18n.t(String(verd["titleKey"])),
				I18n.t("history.finishBannerTitle"),
			]
			_finish_title.add_theme_color_override("font_color", Color(String(verd["colorHex"])))
			_finish_sub.text = I18n.t("history.finishBannerSub", {
				"ret": SmaFormat.pct(float(sum_end["returnPct"]), 2),
				"alpha": SmaFormat.pct(float(sum_end["alphaPct"]), 2),
				"dd": SmaFormat.pct_plain(float(sum_end["maxDrawdown"]), 1),
			})
	if events.is_empty():
		var empty := SmaKit.muted(I18n.t("history.eventsEmpty"))
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_event_list.add_child(empty)
		return
	var start := maxi(0, events.size() - 6)
	for index in range(events.size() - 1, start - 1, -1):
		var event: Dictionary = events[index]
		var ev_date := String(event.get("date", ""))
		var is_fresh := ev_date == date
		var tone_color := SmaUiTheme.MUTED
		if String(event.get("tone", "")) == "down":
			tone_color = SmaUiTheme.NEGATIVE
		elif String(event.get("tone", "")) == "up":
			tone_color = SmaUiTheme.POSITIVE
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT if is_fresh else SmaUiTheme.PANEL,
				tone_color if is_fresh else SmaUiTheme.BORDER, 8, false))
		var box := SmaKit.vbox(2)
		card.add_child(box)
		var tag_str := " [NEW]" if is_fresh else ""
		var headline := SmaKit.label("%s%s · %s" % [ev_date, tag_str,
			I18n.t(String(event.get("titleKey", "")))], 12, tone_color)
		headline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(headline)
		var text := SmaKit.muted(I18n.t(String(event.get("textKey", ""))), 11)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(text)
		_event_list.add_child(card)


func _update_ticket_estimate() -> void:
	if _estimate_label == null:
		return
	if _selected_symbol == "" or _dataset.is_empty():
		_estimate_label.text = "—"
		return
	var run_data := Game.history.run(_scenario_id)
	if run_data.is_empty():
		return
	var quote := SmaHistoryService.quote_at_tick(_dataset, _selected_symbol,
		int(run_data.get("dayIndex", 0)), int(run_data.get("tick", 0)))
	var value := float(quote.get("last", 0.0)) * float(_qty.value if _qty != null else 0)
	_estimate_label.text = SmaFormat.money(value)
