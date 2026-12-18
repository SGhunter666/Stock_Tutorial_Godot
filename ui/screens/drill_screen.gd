class_name SmaDrillScreen
extends SmaScreen

var _body: VBoxContainer
var _run := {}
var _elapsed := 0.0
var _seal_pending := false
var _countdown: Label
var _return_screen := "challenges"
var _mobile_layout := false


func set_mobile_layout(enabled: bool) -> void:
	if enabled == _mobile_layout:
		return
	_mobile_layout = enabled
	if built:
		refresh("layout")


func open_drill(id: String, return_screen: String = "challenges") -> void:
	_return_screen = return_screen
	if not SmaScenarioDrills.DRILLS.has(id):
		_run = {}
		refresh()
		return
	var attempts := SmaScenarioDrills.attempts(game.academy, id) if game != null else []
	_start(id, mini(2, attempts.size() + 1))


func _build() -> void:
	var scroll := SmaKit.scroll()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scroll)
	_body = SmaKit.vbox(12)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_body)


func refresh(_reason: String = "") -> void:
	if game == null or not game.started or _body == null:
		return
	SmaKit.clear_children(_body)
	_countdown = null
	var header := SmaKit.flow(8)
	header.add_child(SmaKit.button(I18n.t("drill.back"), _back))
	header.add_child(SmaKit.title(I18n.t("drill.title"), 22))
	_body.add_child(header)
	if _run.is_empty():
		_show_list()
	else:
		_show_run()


func _show_list() -> void:
	for id in SmaScenarioDrills.DRILLS:
		var card := SmaKit.card(14)
		var content := SmaKit.vbox(6)
		card.add_child(content)
		content.add_child(SmaKit.label(I18n.t("drill.%s.title" % id), 18, SmaUiTheme.GOLD))
		var briefing := SmaKit.muted(I18n.t("drill.%s.brief" % id))
		briefing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(briefing)
		var attempts := SmaScenarioDrills.attempts(game.academy, id)
		content.add_child(SmaKit.button(I18n.t("drill.start" if attempts.is_empty() else "drill.retry"),
			_start.bind(id, mini(2, attempts.size() + 1)), true))
		for result: Dictionary in attempts:
			content.add_child(_result_label(result))
		_body.add_child(card)
	if _mobile_layout:
		SmaKit.set_touch_targets(self, true)
		SmaKit.set_mobile_wrap(self, true)


func _start(id: String, attempt: int) -> void:
	_run = SmaScenarioDrills.create(id, attempt)
	_elapsed = 0.0
	refresh()


func _show_run() -> void:
	var id := String(_run["id"])
	var card := SmaKit.card(14)
	var panel := SmaKit.vbox(8)
	card.add_child(panel)
	panel.add_child(SmaKit.wrapped(I18n.t("drill.%s.title" % id), 17,SmaUiTheme.speaker_color(SmaUiTheme.GOLD)))
	var who := "lin_lan"
	if id in ["squeeze_night","margin_cascade","stop_discipline","short_vol_tail"]: who = "su_he"
	elif id in ["merger_break","rate_shock_duration","earnings_trap"]: who = "zhou_heng"
	elif id in ["flash_liquidity","value_trap","iv_crush"]: who = "lao_chen"
	var done := bool(_run.done)
	var strip := SmaKit.coach_strip(who,"crisis" if _run.forced else "focus",
		I18n.t("drill.%s.%s" % [id, "lesson" if done else "brief"]))
	strip.name = "DrillCoachStrip"
	panel.add_child(strip)
	if done:
		var seal := SmaKit.award_seal(I18n.t("drill.settled"),SmaUiTheme.GOLD,"DrillSeal")
		panel.add_child(seal)
		if _seal_pending:
			SmaPixelFx.slam(seal, "C" if _run.forced else "A")
			_seal_pending = false
	var mark := SmaScenarioDrills.quote(_run)
	var step := int(_run["step"])
	var path: Array = SmaScenarioDrills.DRILLS[id]["path"]
	panel.add_child(SmaKit.label(I18n.t("drill.quote", {"step": step + 1, "total": path.size(),
		"price": SmaFormat.money(mark["price"]), "spread": SmaFormat.money(mark["spread"]),
		"depth": mark["depth"], "iv": SmaFormat.pct_plain(float(mark["iv"]) * 100.0, 0)}), 13))
	var chart := SmaLineChart.new()
	chart.custom_minimum_size = Vector2(240, 156 if _mobile_layout else 180)
	var revealed := path.slice(0, step + 1)
	chart.set_series(revealed, SmaUiTheme.ACCENT)
	chart.set_x_labels(_phase_labels(revealed.size()), I18n.t("common.price"))
	panel.add_child(chart)
	panel.add_child(_result_label(SmaScenarioDrills.summary(_run)))
	var choices := SmaKit.flow(8)
	if String(_run["choice"]).is_empty():
		for choice: String in SmaScenarioDrills.DRILLS[id]["choices"]:
			choices.add_child(SmaKit.button(I18n.t("drill.choice.%s" % choice), _choose.bind(choice)))
	elif bool(_run["done"]):
		for result: Dictionary in SmaScenarioDrills.attempts(game.academy, id):
			if int(result["attempt"]) != int(_run["attempt"]):
				panel.add_child(_result_label(result))
		_add_attempt_comparison(panel, id)
		choices.add_child(SmaKit.button(I18n.t("drill.retry"), _start.bind(id, 2)))
	else:
		choices.add_child(SmaKit.button(I18n.t("drill.next"), _next, true))
		_countdown = SmaKit.caption("")
		choices.add_child(_countdown)
		_update_countdown()
	panel.add_child(choices)
	_body.add_child(card)
	if _mobile_layout: panel.move_child(choices,chart.get_index())
	if _mobile_layout:
		SmaKit.set_touch_targets(self, true)
		SmaKit.set_mobile_wrap(self, true)


func _phase_labels(count: int) -> Array:
	return range(count).map(func(i): return "T%d" % (i + 1))


func _add_attempt_comparison(panel: VBoxContainer, id: String) -> void:
	var records := SmaScenarioDrills.attempts(game.academy, id)
	if records.size() < 2:
		return
	var first := SmaScenarioDrills.attempt_curve(id, records[0])
	var second := SmaScenarioDrills.attempt_curve(id, records[1])
	if first.is_empty() or second.is_empty():
		return
	panel.add_child(SmaKit.label(I18n.t("drill.compareTitle"), 15))
	panel.add_child(SmaKit.caption(I18n.t("drill.firstLegend")))
	var chart := SmaLineChart.new()
	chart.custom_minimum_size.x = 240
	chart.set_series(first, SmaUiTheme.ACCENT)
	chart.set_x_labels(_phase_labels(first.size()), I18n.t("drill.firstLegend"))
	chart.set_overlay_series(second, SmaUiTheme.GOLD, I18n.t("drill.secondLegend"))
	panel.add_child(chart)
	panel.add_child(SmaKit.muted(I18n.t("drill.compareDelta", {
		"equity": SmaFormat.signed_money(float(records[1]["equity"]) - float(records[0]["equity"])),
		"drawdown": SmaFormat.pct(float(records[1]["maxDrawdown"]) - float(records[0]["maxDrawdown"]), 2),
	})))


func _result_label(result: Dictionary) -> Label:
	var choice := String(result.get("choice", ""))
	var label := SmaKit.label(I18n.t("drill.result", {
		"attempt": result["attempt"], "equity": SmaFormat.money(result["equity"]),
		"drawdown": SmaFormat.pct_plain(result["maxDrawdown"], 2), "cost": SmaFormat.money(result["cost"]),
		"choice": I18n.t("drill.choice.%s" % choice) if not choice.is_empty() else "—",
	}), 13)
	if bool(result["forced"]):
		label.text += " · " + I18n.t("drill.forced")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _choose(choice: String) -> void:
	if SmaScenarioDrills.choose(_run, choice):
		refresh()


func _next() -> void:
	_elapsed = 0.0
	if SmaScenarioDrills.advance(_run):
		if bool(_run["done"]):
			_seal_pending = true
			game.record_scenario_drill(_run)
		refresh()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _countdown == null:
		return
	_elapsed += delta
	if _elapsed >= SmaScenarioDrills.STEP_SECONDS:
		_next()
	else:
		_update_countdown()


func _update_countdown() -> void:
	_countdown.text = I18n.t("drill.countdown", {"seconds": int(ceil(SmaScenarioDrills.STEP_SECONDS - _elapsed))})


func _back() -> void:
	if not _run.is_empty():
		_run = {}
		refresh()
		return
	var target := _return_screen if _return_screen != "" else "challenges"
	_return_screen = "challenges"
	var main := get_tree().get_first_node_in_group("main")
	if main != null:
		main.navigate(target)
