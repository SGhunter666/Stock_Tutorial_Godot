## Flash Chart Trainer Screen (K-Line Blind Arcade Drill).
## Masks stock identity & dates on a 40-bar chart with VOL/MACD/RSI, lets the
## player decide Long / Short / Pass, animates the next 15 candles bar-by-bar,
## unmasks the real ticker & P&L, and awards Combo streaks + Academy XP.
class_name SmaFlashTrainerScreen
extends SmaScreen

var _scroll: ScrollContainer
var _stats_label: Label
var _combo_label: Label
var _round_title: Label
var _chart: SmaCandleChart
var _subpane_buttons: Dictionary = {}
var _action_box: HFlowContainer
var _heading: BoxContainer
var _keyboard_help: Label
var _coach: VBoxContainer
var _reveal_box: VBoxContainer
var _verdict_label: Label
var _reveal_detail: Label
var _setup_signals: HFlowContainer
var _skip_btn: Button
var _next_btn: Button
var _jump_btn: Button
var _history_jump: Button
var _source_picker: OptionButton
var _scenario_picker: OptionButton
var _scenario_id := ""
var _scenario_ids: Array[String] = []

var _round: Dictionary = {}
var _phase := "decide" # "decide" | "animating" | "done"
var _reveal_idx := 0
var _anim_accum := 0.0
var _last_result: Dictionary = {}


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
	_scroll = SmaKit.scroll()
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_scroll)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(root)

	var head := BoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_heading = head
	var titles := SmaKit.vbox(2)
	titles.add_child(SmaKit.title(I18n.t("flash.title"), 22))
	titles.add_child(SmaKit.wrapped(I18n.t("flash.subtitle"), 12, SmaUiTheme.MUTED))
	head.add_child(titles)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var stats_box := SmaKit.vbox(2)
	_combo_label = SmaKit.label("", 15, SmaUiTheme.GOLD)
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stats_label = SmaKit.caption("")
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stats_box.add_child(_combo_label)
	stats_box.add_child(_stats_label)
	head.add_child(stats_box)
	root.add_child(head)
	var modes := SmaKit.flow(8)
	_source_picker = OptionButton.new()
	_source_picker.add_item(I18n.t("flash.sourceSim"))
	_source_picker.add_item(I18n.t("flash.sourceHistory"))
	_scenario_picker = OptionButton.new()
	for entry: Dictionary in game.history.scenarios():
		_scenario_ids.append(entry["id"])
		_scenario_picker.add_item(I18n.t(entry["titleKey"]))
	_scenario_picker.hide()
	_source_picker.item_selected.connect(func(index: int):
		_scenario_picker.visible = index == 1
		_scenario_id = _scenario_ids[_scenario_picker.selected] if index == 1 else ""
		_start_new_round())
	_scenario_picker.item_selected.connect(func(index: int):
		_scenario_id = _scenario_ids[index]
		_start_new_round())
	modes.add_child(_source_picker)
	modes.add_child(_scenario_picker)
	root.add_child(modes)

	var chart_card := SmaKit.card(10)
	chart_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var chart_wrap := SmaKit.vbox(6)
	chart_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chart_card.add_child(chart_wrap)

	var bar := SmaKit.flow(8)
	_round_title = SmaKit.label("", 14, SmaUiTheme.ACCENT)
	_round_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chart_wrap.add_child(_round_title)
	var sp_grp := ButtonGroup.new()
	for sp in [["volume", "VOL"], ["macd", "MACD"], ["rsi", "RSI"]]:
		var sid := String(sp[0])
		var btn := SmaKit.toggle(String(sp[1]), sp_grp)
		btn.button_pressed = sid == "macd"
		SmaKit.set_small_font(btn, 10)
		btn.pressed.connect(func():
			if _chart != null:
				_chart.set_subpane_mode(sid))
		_subpane_buttons[sid] = btn
		bar.add_child(btn)
	chart_wrap.add_child(bar)

	_chart = SmaCandleChart.new()
	_chart.custom_minimum_size = Vector2(560, 380)
	_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chart.allow_price_actions = false
	_chart.subpane_mode = "macd"
	_chart.show_ma = true
	chart_wrap.add_child(_chart)
	root.add_child(chart_card)

	var control_card := SmaKit.card(12)
	var ctrl_wrap := SmaKit.vbox(8)
	control_card.add_child(ctrl_wrap)

	_action_box = SmaKit.flow(12)
	var long_btn := SmaKit.arcade_button(I18n.t("flash.btnLong"), "buy", _choose.bind("long"))
	long_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	long_btn.custom_minimum_size.y = 44
	var short_btn := SmaKit.arcade_button(I18n.t("flash.btnShort"), "sell", _choose.bind("short"))
	short_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	short_btn.custom_minimum_size.y = 44
	var pass_btn := SmaKit.arcade_button(I18n.t("flash.btnPass"), "amber", _choose.bind("pass"))
	pass_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pass_btn.custom_minimum_size.y = 44
	_action_box.add_child(long_btn)
	_action_box.add_child(short_btn)
	_action_box.add_child(pass_btn)
	ctrl_wrap.add_child(_action_box)

	_reveal_box = SmaKit.vbox(6)
	_coach = SmaKit.vbox(4)
	_reveal_box.add_child(_coach)
	_reveal_box.visible = false
	_verdict_label = SmaKit.label("", 16, SmaUiTheme.GOLD)
	_verdict_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reveal_box.add_child(_verdict_label)
	_reveal_detail = SmaKit.muted("", 12)
	_reveal_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reveal_box.add_child(_reveal_detail)
	_setup_signals = SmaKit.flow(6)
	_setup_signals.name = "FlashSetupSignals"
	_reveal_box.add_child(_setup_signals)
	var nav_row := SmaKit.flow(8)
	_skip_btn = SmaKit.button(I18n.t("flash.btnSkip"), _finish_reveal_now)
	_next_btn = SmaKit.arcade_button(I18n.t("flash.btnNext"), "buy", _start_new_round)
	_jump_btn = SmaKit.button(I18n.t("flash.btnInspect"), func():
		var tk := String(_round.get("ticker", ""))
		var m := get_tree().get_first_node_in_group("main")
		if tk != "" and m != null and m.has_method("open_ticker"):
			m.open_ticker(tk))
	nav_row.add_child(_skip_btn)
	nav_row.add_child(_next_btn)
	nav_row.add_child(_jump_btn)
	_history_jump = SmaKit.button(I18n.t("flash.openHistory"), func():
		var main := get_tree().get_first_node_in_group("main")
		if main == null:
			return
		main.navigate("history")
		main._screens["history"].open_scenario_ticker(_round["scenarioId"], _round["ticker"]))
	nav_row.add_child(_history_jump)
	_keyboard_help = SmaKit.caption(I18n.t("flash.keysHint"))
	_reveal_box.add_child(_keyboard_help)
	_reveal_box.add_child(nav_row)
	_reveal_box.move_child(nav_row,2)
	ctrl_wrap.add_child(_reveal_box)
	root.add_child(control_card)


func refresh(reason: String = "") -> void:
	_heading.vertical = _mobile_layout
	_keyboard_help.visible = not _mobile_layout
	_chart.custom_minimum_size = Vector2(240, 255) if _mobile_layout else Vector2(560, 380)
	_scenario_picker.custom_minimum_size.x = 230 if _mobile_layout else 0
	_refresh_page(reason)
	SmaKit.mobile_page(self, _mobile_layout)


func _refresh_page(_reason: String) -> void:
	if not built or game == null or not game.started:
		return
	_update_stats_header()
	if _round.is_empty():
		_start_new_round()


func _process(delta: float) -> void:
	if _phase != "animating" or not visible:
		return
	_anim_accum += delta
	if _anim_accum < 0.085:
		return
	_anim_accum = 0.0
	var fut: Array = _round.get("futureBars", [])
	_reveal_idx += 1
	if _reveal_idx >= fut.size():
		_finish_reveal_now()
	else:
		_render_chart_slice(_reveal_idx)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or game == null or not game.started:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.ctrl_pressed or key.meta_pressed:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if _phase == "decide":
		match key.keycode:
			KEY_L:
				_choose("long")
				get_viewport().set_input_as_handled()
			KEY_S:
				_choose("short")
				get_viewport().set_input_as_handled()
			KEY_P:
				_choose("pass")
				get_viewport().set_input_as_handled()
	elif _phase == "done" and key.keycode == KEY_ENTER:
		_start_new_round()
		get_viewport().set_input_as_handled()


func _update_stats_header() -> void:
	if game == null:
		return
	var st: Dictionary = game.flash_trainer_stats()
	var played := int(st.get("played", 0))
	var wins := int(st.get("wins", 0))
	var wr := (float(wins) / float(played) * 100.0) if played > 0 else 0.0
	_combo_label.text = I18n.t("flash.comboBanner", {
		"streak": int(st.get("streak", 0)),
		"score": int(st.get("score", 0)),
	})
	_stats_label.text = I18n.t("flash.statsLine", {
		"played": played,
		"winRate": SmaFormat.pct_plain(wr, 0),
		"bestStreak": int(st.get("bestStreak", 0)),
		"bestScore": int(st.get("bestScore", 0)),
	})


func _start_new_round() -> void:
	if game == null or not game.started:
		return
	_scroll.scroll_vertical = 0
	_round = game.flash_trainer_next_round(0, _scenario_id)
	_last_result = {}
	SmaKit.clear_children(_coach)
	_setup_signals.hide()
	SmaKit.clear_children(_setup_signals)
	_phase = "decide"
	_reveal_idx = 0
	_anim_accum = 0.0
	if not bool(_round.get("ok", false)):
		_round_title.text = I18n.t("flash.unavailable")
		_action_box.hide()
		_reveal_box.hide()
		_chart.set_candles([], "1D")
		return
	_round_title.text = I18n.t("flash.maskedTitle", {
		"code": String(_round["mysteryCode"]),
		"price": SmaFormat.money(float(_round["entryPrice"])),
	})
	_action_box.visible = true
	_reveal_box.visible = false
	_chart.set_rr_plan({})
	_chart.set_price_lines([{"price": float(_round["entryPrice"]), "label": I18n.t("flash.entry"), "color": SmaUiTheme.GOLD}])
	_render_chart_slice(0)
	_update_stats_header()


func _render_chart_slice(future_count: int) -> void:
	var vis: Array = _round.get("visibleBars", [])
	var fut: Array = _round.get("futureBars", [])
	var combined: Array = vis.duplicate()
	for i in mini(future_count, fut.size()):
		combined.append(fut[i])
	if _phase == "done" and _round.get("source") == "history":
		combined = combined.duplicate(true)
		for bar: Dictionary in combined:
			bar["d"] = bar["realDate"]
	_chart.visible_count = maxi(44, combined.size())
	var label := String(_round.get("mysteryCode", ""))
	if _phase == "done":
		label = "%s · %s (%s → %s)" % [
			String(_round["ticker"]), String(_round["companyName"]),
			String(_round["decisionDate"]), String(_round["endDate"]),
		]
	_chart.set_candles(combined, "1D", label)


func _choose(choice: String) -> void:
	if _phase != "decide" or not _round.get("ok", false):
		return
	_last_result = game.flash_trainer_submit(_round, choice)
	_phase = "animating"
	_reveal_idx = 1
	_anim_accum = 0.0
	_action_box.visible = false
	_reveal_box.visible = true
	_skip_btn.visible = true
	_next_btn.visible = false
	_jump_btn.visible = false
	_history_jump.visible = false
	_verdict_label.text = I18n.t("flash.revealing")
	_verdict_label.add_theme_color_override("font_color", SmaUiTheme.ACCENT)
	_reveal_detail.text = ""
	_render_chart_slice(1)
	if DisplayServer.get_name() == "headless":
		_finish_reveal_now()


func _finish_reveal_now() -> void:
	if _round.is_empty() or _phase == "done":
		return
	_phase = "done"
	var fut: Array = _round.get("futureBars", [])
	_reveal_idx = fut.size()
	_render_chart_slice(fut.size())
	_skip_btn.visible = false
	_next_btn.visible = true
	var historical: bool = _round.get("source") == "history"
	_jump_btn.visible = not historical or not SmaCompanyCatalog.get_company(_round["ticker"]).is_empty()
	_history_jump.visible = historical
	var tone := String(_last_result.get("tone", "neutral"))
	var pass_win: bool = tone == "win" and _last_result.get("choice") == "pass"
	var strong: bool = int(game.flash_trainer_stats().streak) >= 2 or float(_last_result.playerReturnPct) >= 3.0
	var grade := ("S" if strong and not pass_win else "A") if tone == "win" else ("C" if tone == "loss" else "B")
	var who := ("lao_chen" if pass_win else "chen_xi") if tone == "win" else "su_he"
	var strip := SmaKit.coach_strip(who, "praise" if tone == "win" else "focus",
		I18n.t("flash.coach."+("miss" if tone == "neutral" else who)))
	strip.name = "FlashCoachStrip"
	_coach.add_child(strip)
	var seal := SmaKit.award_seal(grade, SmaUiTheme.NEGATIVE if grade == "C" else SmaUiTheme.GOLD,"FlashSeal")
	seal.size_flags_horizontal = SIZE_SHRINK_CENTER
	seal.custom_minimum_size.x = 42
	strip.add_child(seal)
	SmaPixelFx.slam(seal, grade)
	if grade == "S": game.sound_requested.emit("streak_up")

	var col := SmaUiTheme.POSITIVE if tone == "win" else (SmaUiTheme.NEGATIVE if tone == "loss" else SmaUiTheme.GOLD)
	_verdict_label.text = I18n.t("flash.verdictScore") % [
		I18n.t(String(_last_result.get("verdictKey", "flash.verdict.passChop"))),
		SmaFormat.pct(float(_last_result.get("playerReturnPct", 0.0)), 2),
		int(_last_result.get("scoreDelta", 0)),
		int(_last_result.get("xp", 0)),
	]
	_verdict_label.add_theme_color_override("font_color", col)
	SmaKit.clear_children(_setup_signals)
	for clue in _last_result.get("setupSignals", []):
		_setup_signals.add_child(SmaKit.badge(I18n.t(clue["key"], clue["params"]),
			SmaUiTheme.BG_DEEP, SmaUiTheme.INFO))
	_setup_signals.visible = _setup_signals.get_child_count() > 0
	_reveal_detail.text = I18n.t("flash.revealMeta", {
		"ticker": String(_round["ticker"]),
		"name": String(_round["companyName"]),
		"date": String(_round["decisionDate"]),
		"rawRet": SmaFormat.pct(float(_round["rawReturnPct"]), 2),
		"maxUp": SmaFormat.pct(float(_round["maxUpPct"]), 1),
		"maxDn": SmaFormat.pct(float(_round["maxDownPct"]), 1),
	})
	if historical:
		var entry: Dictionary = game.history.scenario(_round["scenarioId"])
		_reveal_detail.text += "\n" + I18n.t("flash.historyReveal", {
			"ticker": _round["ticker"], "scenario": I18n.t(entry["titleKey"]),
			"start": _round["periodStart"], "end": _round["periodEnd"]})
	_round_title.text = "%s · %s" % [String(_round["ticker"]), String(_round["companyName"])]
	_update_stats_header()
	_show_result_after_layout()


func _show_result_after_layout() -> void:
	await get_tree().process_frame
	if _phase == "done" and is_visible_in_tree():
		_scroll.ensure_control_visible(_reveal_box)
		_scroll.ensure_control_visible(_coach)
