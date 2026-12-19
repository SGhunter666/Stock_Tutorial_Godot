extends Node

const GapStage := SmaOpeningGap.Stage
const RivalFixture := preload("res://tests/rival_fixture.gd")
const LicenseFixture := preload("res://tests/test_licenses_studio.gd")

var _test_dir := ProjectSettings.globalize_path("res://.godot/sma-integration-%d" % OS.get_process_id())

## Headless integration smoke test. Runs the real main scene with autoloads,
## starts a game, trades, navigates every screen, saves, loads and quits.

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_test_dir)
	Game.save_path = _test_dir.path_join("career.json")
	Game.settings_path = ""
	Game.daily_records_path = _test_dir.path_join("daily_records.json")
	Game.daily_records = []
	var failures: Array[String] = []
	await _check_line_chart_cursor(failures)
	var main_scene: PackedScene = load("res://ui/main.tscn")
	var main := main_scene.instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame

	if DisplayServer.get_name() == "headless":
		await _check_mobile_launch(main, failures)
		await _check_v20_cutscene_flow(main, failures)

	Game.new_game("integration-seed")
	await get_tree().process_frame
	if not Game.started:
		failures.append("game did not start")
	if Game.narrative == null or not Game.narrative.is_active():
		failures.append("opening story did not start")
	if DisplayServer.get_name() == "headless":
		var launch_window := get_window()
		var saved_size := launch_window.size
		var saved_locale: String = I18n.locale
		launch_window.size = Vector2i(390, 720)
		for locale: String in ["zh_CN", "en"]:
			I18n.set_locale(locale)
			for frame in 3:
				await get_tree().process_frame
			_check_mobile_width(main._dialogue, main.size.x, locale + " opening dialogue", failures)
			if not main._dialogue._continue.is_visible_in_tree() or main._dialogue._continue.size.y < 36.0:
				failures.append("opening dialogue hides its mobile continue action")
		launch_window.size = saved_size
		I18n.set_locale(saved_locale)
	var opening_second := int(Game.exchange.state["second"])
	Game._advance_live_clock(2.0)
	if int(Game.exchange.state["second"]) != opening_second:
		failures.append("the market clock ran during the opening story")
	if main._dialogue == null or not main._dialogue._portrait_frame.visible:
		failures.append("opening dialogue portrait is not visible")
	# Walk the opening story to the first choice and pick a path.
	for i in 8:
		if not Game.narrative.is_active():
			break
		var view: Dictionary = Game.narrative.current_view()
		if String(view.get("type", "")) == "choice":
			await get_tree().process_frame
			for option: Button in main._dialogue._choices.get_children():
				if option.focus_mode != Control.FOCUS_ALL:
					failures.append("dialogue choices cannot receive keyboard focus")
			Game.narrative.choose(0)
		else:
			Game.narrative.advance()
	if Game.narrative.is_active():
		failures.append("opening story did not finish")
	if String(Game.narrative.flags.get("path", "")) != "value":
		failures.append("story choice did not set the path flag")
	if main._current_screen != "dashboard" or not Game.has_intro_task():
		failures.append("opening did not lead to today's task")
	_check_guided_nav(main, failures)
	main.navigate("opening_gap")
	if main._current_screen == "opening_gap" or Game.opening_gap_active:
		failures.append("opening-gap chapter unlocked before the first review")
	var intro_dashboard: SmaDashboardScreen = main._screens["dashboard"]
	var intro_card := intro_dashboard.find_child("IntroTask", true, false) as Control
	var before_dashboard_equity := intro_dashboard._portfolio_labels[0].text
	var dashboard_account: Dictionary = Game.exchange.state["account"]
	var before_dashboard_cash := float(dashboard_account["cash"])
	dashboard_account["cash"] = before_dashboard_cash + 123.0
	Game.tick.emit()
	if intro_dashboard._portfolio_labels[0].text == before_dashboard_equity \
			or intro_dashboard.find_child("IntroTask", true, false) != intro_card:
		failures.append("dashboard tick did not update equity in place")
	dashboard_account["cash"] = before_dashboard_cash
	Game.tick.emit()
	var intro_action := intro_dashboard.find_child("IntroNextAction", true, false) as Button
	if intro_card == null or intro_action == null \
			or intro_dashboard.find_child("OpeningDesk", true, false).get_index() != 1:
		failures.append("the opening decision did not lead the trading floor")
	else:
		intro_dashboard._edit_intro_plan()
		await get_tree().process_frame
		var dialog := intro_dashboard.get_node("IntroPlanDialog") as ConfirmationDialog
		if dialog.size.y >= 600:
			failures.append("the first-trade plan is too tall for a 720px browser")
		dialog.canceled.emit()
		intro_action.pressed.emit()
	if main._current_screen != "trade" or Game.selected_ticker != "APLA":
		failures.append("first task did not open the APLA ticket")
	var first_trade: SmaTradeScreen = main._screens["trade"]
	var first_chart: SmaCandleChart = first_trade._chart
	if first_chart.timeframe != "1D" or first_chart.candles.size() < 20:
		failures.append("new careers do not open with populated 1D historical candles")
	else:
		var pressed_tfs: Array[String] = []
		for tf in first_trade._timeframe_buttons:
			if (first_trade._timeframe_buttons[tf] as Button).button_pressed:
				pressed_tfs.append(String(tf))
		if pressed_tfs != ["1D"]:
			failures.append("expected only 1D timeframe toggle pressed on Day 01, got %s" % [pressed_tfs])
		Game.set_chart_timeframe("1m")
		await get_tree().process_frame
		if first_chart.timeframe != "1m" or first_chart.candles.size() < 1:
			failures.append("switching Day 01 chart to 1m did not display a live 1m candle")
		else:
			var opening_price := float(first_chart.candles[-1]["c"])
			await get_tree().create_timer(1.5).timeout
			var live_second := int(Game.exchange.state["second"])
			if live_second <= opening_second \
					or main._clock_label.text != SmaCalendar.session_clock(live_second) \
					or float(first_chart.candles[-1]["c"]) == opening_price:
				failures.append("clock and 1m candle did not start automatically after the opening story")
		Game.set_chart_timeframe("1D")
		await get_tree().process_frame
	Game.set_paused(true)
	if not Game.set_intro_plan("Check the spread", "Exit below the morning range", 100.0):
		failures.append("trade plan did not save before the fill")

	await get_tree().process_frame
	var order := Game.submit_order({
		"ticker": "APLA", "side": "buy", "type": "market", "qty": 10,
	})
	if not bool(order.get("ok", false)):
		failures.append("market buy rejected: %s" % order.get("error", ""))
	if int(Game.get_position_qty("APLA")) != 10:
		failures.append("position did not update")
	var first_receipt: Dictionary = Game.intro["receipt"]
	if first_receipt.get("qty") != 10 or first_receipt.get("ticker") != "APLA" \
			or not bool(Game.intro["plan"].get("beforeFill", false)):
		failures.append("first fill did not capture the trade and its plan")
	var first_company: Dictionary = Game.exchange.state["companies"]["APLA"]
	var original_mark := float(first_company["last"])
	first_company["last"] = float(first_receipt["price"]) - 15.0
	Game._sample_intro_open_loss()
	first_company["last"] = float(first_receipt["price"]) + 2.0
	Game._sample_intro_open_loss()
	first_company["last"] = original_mark
	if not is_equal_approx(float(Game.intro["risk"]["maxLoss"]), 150.0):
		failures.append("the first trade lost its intraday loss after recovering")
	if Game.narrative == null or not Game.narrative.is_active():
		failures.append("first-trade story did not trigger")
	# Close the first-trade story so it does not block the clock.
	for i in 10:
		if not Game.narrative.is_active():
			break
		var view: Dictionary = Game.narrative.current_view()
		if String(view.get("type", "")) == "choice":
			Game.narrative.choose(0)
		else:
			Game.narrative.advance()

	var first_ticket: SmaTradeScreen = main._screens["trade"]
	if not first_ticket._intro_review.is_visible_in_tree():
		failures.append("the first fill did not make its review route visible")
	first_ticket._intro_review.pressed.emit()
	await get_tree().process_frame
	intro_action = intro_dashboard.find_child("IntroNextAction", true, false) as Button
	if main._current_screen != "dashboard" or intro_dashboard._scroll.scroll_vertical != 0 \
			or intro_action == null or intro_action.text != I18n.t("intro.advanceClose"):
		failures.append("the first fill did not bring the player to the next tutorial action")
	main.navigate("trade")

	var expected_minute_step := int(Game.exchange.state["second"]) + 60
	Game.step_minute()
	await get_tree().process_frame
	if int(Game.exchange.state["second"]) != expected_minute_step:
		failures.append("minute step did not advance the clock")

	var speed_key := InputEventKey.new()
	speed_key.keycode = KEY_3
	speed_key.pressed = true
	main._unhandled_input(speed_key)
	if int(Game.speed) != 10:
		failures.append("number shortcut did not select 10x speed")
	Game.set_speed(1)
	var pause_key := InputEventKey.new()
	pause_key.keycode = KEY_SPACE
	pause_key.pressed = true
	var paused_before := Game.paused
	main._unhandled_input(pause_key)
	if Game.paused == paused_before:
		failures.append("space shortcut did not toggle pause")
	Game.set_paused(true)
	var help_key := InputEventKey.new()
	help_key.keycode = KEY_F1
	help_key.pressed = true
	main._unhandled_input(help_key)
	if main._help_dialog == null or not is_instance_valid(main._help_dialog):
		failures.append("F1 did not open the shortcut reference")
	elif main._help_dialog.visible:
		main._help_dialog.hide()

	# Progressive market access must block new exposure but not exits.
	if not bool(Game.market_lock_info("SLDY").get("locked", false)):
		failures.append("energy sector should start locked")
	var locked_buy := Game.submit_order({
		"ticker": "SLDY", "side": "buy", "type": "market", "qty": 1})
	if String(locked_buy.get("error", "")) != "order.marketLocked":
		failures.append("locked-sector buy was not rejected")
	var disguised_open := Game.submit_order({
		"ticker": "SLDY", "side": "sell", "action": "openLong",
		"type": "market", "qty": 1})
	if String(disguised_open.get("error", "")) != "order.marketLocked":
		failures.append("explicit openLong bypassed the market lock")

	for screen_id in ["market", "trade", "portfolio"]:
		main.navigate(screen_id)
		await get_tree().process_frame
		await get_tree().process_frame

	main.navigate("market")
	await get_tree().process_frame
	var market_screen = main._screens["market"]
	if market_screen._heat_tiles.size() < 2:
		failures.append("sector heatmap did not render")
	else:
		market_screen._on_heatmap_sector("technology")
		if market_screen._sector_filter.selected <= 0:
			failures.append("heatmap click did not select a sector")
		market_screen._sector_filter.select(0)
		market_screen._apply_filter()
	market_screen._on_watch_pressed("APLA")
	if not Game.is_watched("APLA"):
		failures.append("market star did not add to watchlist")
	market_screen._watch_only.button_pressed = true
	market_screen._apply_filter()
	await get_tree().process_frame
	var visible_rows := 0
	var visible_unwatched := 0
	for ticker in market_screen._rows.keys():
		var row: Dictionary = market_screen._rows[ticker]
		if row["panel"].visible:
			visible_rows += 1
			if not Game.is_watched(String(ticker)):
				visible_unwatched += 1
	if visible_rows != 1 or visible_unwatched != 0:
		failures.append("watch-only filter did not isolate the watchlist")
	market_screen._watch_only.button_pressed = false
	market_screen._apply_filter()
	market_screen._on_watch_pressed("APLA")
	if Game.is_watched("APLA"):
		failures.append("market star did not remove from watchlist")
	main.navigate("trade")
	await get_tree().process_frame
	_check_trade_language_draft(main, failures)

	main.navigate("academy")
	await get_tree().process_frame
	var section_result := Game.academy_mark_section_read("u1", "s1")
	if not bool(section_result.get("ok", false)):
		failures.append("academy section read failed")
	if not SmaAcademy.is_section_read(Game.academy, "u1", "s1"):
		failures.append("academy section was not recorded")
	var academy_screen = main._screens["academy"]
	academy_screen._open_quiz("u1")
	await get_tree().process_frame
	for child in main.get_children():
		if child is SmaQuizDialog:
			for entry in child._controls.values():
				if String(entry["type"]) == "numeric":
					entry["control"].text = "1"
				elif String(entry["type"]) == "multi":
					entry["checks"][0]["control"].button_pressed = true
				else:
					entry["checks"][0].button_pressed = true
			child._submit()
			child._close()
	await get_tree().process_frame
	if int(SmaAcademy.ensure_unit(Game.academy, "u1").get("quizAttempts", 0)) < 1:
		failures.append("academy quiz submission did not record an attempt")

	academy_screen._open_demo("candle")
	await get_tree().process_frame
	var demo_dialog: SmaDemoDialog = null
	for child in main.get_children():
		if child is SmaDemoDialog:
			demo_dialog = child
	if demo_dialog == null:
		failures.append("candle demo did not open")
	else:
		for i in 3:
			var bullish := demo_dialog.close_price_from_illustration() \
				>= demo_dialog.open_price_from_illustration()
			demo_dialog._answer_candle("bull" if bullish else "bear")
		demo_dialog._close()
	await get_tree().process_frame
	if not bool(Game.academy["demosCompleted"].get("candle", false)):
		failures.append("candle demo was not recorded")
	if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u9"), {})["done"]):
		failures.append("candle demo did not satisfy u9 practice")

	main.navigate("trade")
	await get_tree().process_frame
	var trade_screen = main._screens["trade"]
	trade_screen._open_financials()
	await get_tree().process_frame
	var financials_dialog: SmaFinancialsDialog = null
	for child in main.get_children():
		if child is SmaFinancialsDialog:
			financials_dialog = child
	if financials_dialog == null:
		failures.append("financials dialog did not open")
	else:
		financials_dialog._close()
	if not Game.academy["financialsViewed"].has(Game.selected_ticker):
		failures.append("financials view was not recorded")
	Game.academy_record_financials("NVDO")
	await get_tree().process_frame
	if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u11"), {})["done"]):
		failures.append("two financials views did not satisfy u11 practice")

	Game.toggle_watch("APLA")
	if not Game.is_watched("APLA"):
		failures.append("watchlist toggle failed")
	main.navigate("watchlist")
	await get_tree().process_frame
	var watchlist_screen = main._screens["watchlist"]
	if not watchlist_screen._watch_rows.has("APLA"):
		failures.append("watchlist page did not render the followed ticker")
	if watchlist_screen.get_child_count() == 0:
		failures.append("watchlist page did not render")
	main.navigate("trade")
	await get_tree().process_frame
	trade_screen = main._screens["trade"]
	var alert_reference := float(Game.exchange.quote("APLA").get("last", 0.0))
	var alert_added := Game.add_price_alert("APLA", "above", alert_reference + 1.0)
	if not bool(alert_added.get("ok", false)):
		failures.append("price alert creation failed")
	trade_screen._open_alerts()
	await get_tree().process_frame
	var alert_dialog: SmaPriceAlertDialog = null
	for child in main.get_children():
		if child is SmaPriceAlertDialog:
			alert_dialog = child
	if alert_dialog == null:
		failures.append("price alert dialog did not open")
	else:
		var dialog_price := alert_dialog._current_price()
		alert_dialog._side_option.select(1)
		alert_dialog._price_spin.value = dialog_price * 0.9
		var alerts_before_dialog := Game.price_alerts().size()
		alert_dialog._add_alert()
		if Game.price_alerts().size() != alerts_before_dialog + 1:
			failures.append("price alert dialog did not add an alert")
		else:
			var dialog_alert_id := String(Game.price_alerts()[-1]["id"])
			alert_dialog._remove_alert(dialog_alert_id)
			if Game.price_alerts().size() != alerts_before_dialog:
				failures.append("price alert dialog did not remove an alert")
		alert_dialog._close()
	await get_tree().process_frame

	var trigger_reference := float(Game.exchange.quote("APLA").get("last", 0.0))
	var trigger_result := Game.add_price_alert("APLA", "above", trigger_reference + 0.01)
	if not bool(trigger_result.get("ok", false)):
		failures.append("triggerable price alert creation failed")
	else:
		var trigger_id := String(trigger_result["alert"]["id"])
		var company_state: Dictionary = Game.exchange.state["companies"]["APLA"]
		var original_last := float(company_state["last"])
		var original_second := int(Game.exchange.state["second"])
		company_state["last"] = trigger_reference + 0.02
		Game.exchange.state["second"] = 10
		Game._check_price_alerts()
		var trigger_fired := false
		for entry in Game.price_alerts():
			if String(entry.get("id", "")) == trigger_id:
				trigger_fired = not bool(entry.get("active", true))
		if not trigger_fired:
			failures.append("price alert did not trigger on threshold")
		company_state["last"] = original_last
		Game.exchange.state["second"] = original_second
		Game.remove_price_alert(trigger_id)

	main.navigate("watchlist")
	await get_tree().process_frame
	watchlist_screen = main._screens["watchlist"]
	if watchlist_screen._alerts_box == null \
			or watchlist_screen._alerts_box.get_child_count() == 0:
		failures.append("watchlist page did not render the alert list")
	main.navigate("trade")
	await get_tree().process_frame

	for demo_id in ["macro", "allocation", "risk", "strategies"]:
		academy_screen._open_demo(demo_id)
		await get_tree().process_frame
		var stage_demo: SmaDemoDialog = null
		for child in main.get_children():
			if child is SmaDemoDialog:
				stage_demo = child
		if stage_demo == null:
			failures.append("%s demo did not open" % demo_id)
			continue
		match demo_id:
			"macro":
				stage_demo._macro_fields["inflation"].value = 3.5
			"allocation":
				stage_demo._allocation_fields["stocks"].value = 70.0
			"risk":
				stage_demo._risk_fields["account"].value = 15000.0
			"strategies":
				stage_demo._on_strategy_changed(2)
		stage_demo._close()
		await get_tree().process_frame
		if not bool(Game.academy["demosCompleted"].get(demo_id, false)):
			failures.append("%s demo was not recorded" % demo_id)

	for demo_id in ["shortPnl", "margin", "stopOrder", "orderBook"]:
		academy_screen._open_demo(demo_id)
		await get_tree().process_frame
		var stage_demo: SmaDemoDialog = null
		for child in main.get_children():
			if child is SmaDemoDialog:
				stage_demo = child
		if stage_demo == null:
			failures.append("%s demo did not open" % demo_id)
			continue
		match demo_id:
			"shortPnl":
				stage_demo._short_fields["exit"].value = 45.0
			"margin":
				stage_demo._margin_fields["price"].value = 60.0
			"stopOrder":
				stage_demo._stop_fields["trail"].value = 8.0
			"orderBook":
				stage_demo._book_qty.value = 1000.0
		stage_demo._close()
		await get_tree().process_frame
		var recorded := bool(Game.academy["demosCompleted"].get(demo_id, false))
		if demo_id in ["margin", "orderBook"] and not recorded:
			failures.append("%s demo was not recorded" % demo_id)
		if demo_id in ["shortPnl", "stopOrder"] and recorded:
			failures.append("%s demo should not complete a practice" % demo_id)

	# Verify tool locks are enforced before their lessons are read.
	if String(Game.submit_order({"ticker": "APLA", "side": "buy", "type": "limit",
			"qty": 1, "limitPrice": 10.0}).get("error", "")) != "order.limitLocked":
		failures.append("limit order should stay locked before u4/s3")
	if String(Game.submit_order({"ticker": "APLA", "side": "sell", "type": "stop",
			"qty": 1, "stopPrice": 10.0}).get("error", "")) != "order.stopLocked":
		failures.append("stop order should stay locked before u19/s1")
	if String(Game.submit_order({"ticker": "NVDO", "side": "short", "type": "market",
			"qty": 5}).get("error", "")) != "order.shortLocked":
		failures.append("short selling should stay locked before u17/s1")
	if String(Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market",
			"qty": 1000}).get("error", "")) != "order.marginLocked":
		failures.append("margin leverage should stay locked before u18/s1")
	if String(Game.buy_bond("gov2", 1).get("error", "")) != "order.multiassetLocked":
		failures.append("multi-asset bond should stay locked before u13")

	Game.academy_mark_section_read("u4", "s3")
	Game.academy_mark_section_read("u17", "s1")
	Game.academy_mark_section_read("u18", "s1")
	Game.academy_mark_section_read("u19", "s1")
	Game.academy_mark_section_read("u20", "s1")

	main.navigate("trade")
	await get_tree().process_frame
	_check_trade_stop_language_draft(main, failures)
	trade_screen = main._screens["trade"]
	trade_screen._on_side("sell")
	trade_screen._on_type("stop")
	trade_screen._qty.value = 10
	var stop_reference := float(Game.exchange.quote("APLA").get("last", 0.0)) * 1.2
	trade_screen._stop_price.value = stop_reference
	trade_screen._submit()
	Game.step_minute()
	await get_tree().process_frame
	if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u19"),
			Game.academy_snapshot())["done"]):
		failures.append("filled stop order did not satisfy u19 practice")

	Game.submit_order({"ticker": "VISO", "side": "buy", "type": "market", "qty": 10})
	Game.selected_ticker = "VISO"
	main.navigate("trade")
	await get_tree().process_frame
	trade_screen = main._screens["trade"]
	if not trade_screen._oco_card.visible:
		failures.append("OCO card should show for an open long")
	else:
		var oco_last := float(Game.exchange.quote("VISO").get("last", 0.0))
		trade_screen._oco_qty.value = 10
		trade_screen._oco_tp.value = oco_last * 1.2
		trade_screen._oco_stop.value = oco_last * 0.8
		trade_screen._submit_oco()
		await get_tree().process_frame
		var oco_legs: Array = []
		for row in Game.exchange.open_order_rows("player"):
			if not String(row.get("ocoGroup", "")).is_empty():
				oco_legs.append(row)
		if oco_legs.size() != 2:
			failures.append("OCO UI did not create two legs")
		else:
			Game.cancel_order(String(oco_legs[0]["id"]))
			await get_tree().process_frame
			var live_legs := 0
			for row in Game.exchange.open_order_rows("player"):
				if String(row.get("ocoGroup", "")) == String(oco_legs[0]["ocoGroup"]):
					live_legs += 1
			if live_legs != 0:
				failures.append("cancelling one OCO leg left the sibling working")
	Game.submit_order({"ticker": "VISO", "side": "sell", "type": "market", "qty": 10})
	Game.selected_ticker = "APLA"
	await get_tree().process_frame

	Game.set_layout("advanced")
	await get_tree().process_frame
	main.navigate("trade")
	await get_tree().process_frame
	var advanced_trade = main._screens["trade"]
	if not advanced_trade._indicators_card.visible:
		failures.append("advanced layout should show technical indicators")
	Game.set_layout("beginner")
	await get_tree().process_frame
	academy_screen = main._screens["academy"]

	var short_open := Game.submit_order({
		"ticker": "NVDO", "side": "short", "type": "market", "qty": 5,
	})
	if not bool(short_open.get("ok", false)):
		failures.append("short open rejected: %s" % short_open.get("error", ""))
	var short_cover := Game.submit_order({
		"ticker": "NVDO", "side": "cover", "type": "market", "qty": 5,
	})
	if not bool(short_cover.get("ok", false)):
		failures.append("short cover rejected: %s" % short_cover.get("error", ""))
	if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u17"),
			Game.academy_snapshot())["done"]):
		failures.append("short round trip did not satisfy u17 practice")

	Game.academy_mark_section_read("u21", "s1")
	if Game.option_style() != "european":
		failures.append("options should start European")
	if not bool(Game.set_option_style("american").get("ok", false)):
		failures.append("option style should switch on a flat book")
	if Game.option_style() != "american":
		failures.append("American option style did not persist")
	if not bool(Game.set_option_style("european").get("ok", false)):
		failures.append("option style should switch back")
	main.navigate("options")
	await get_tree().process_frame
	var options_screen = main._screens["options"]
	if options_screen._chain.is_empty():
		failures.append("options chain did not render")
	else:
		options_screen._submit()
		await get_tree().process_frame
		options_screen._select_contract("put", options_screen._selected_strike)
		options_screen._submit()
		await get_tree().process_frame
		if Game.exchange.state["account"]["options"].size() != 2:
			failures.append("option purchases were not recorded")
		if bool(Game.set_option_style("american").get("ok", false)):
			failures.append("option style must lock while contracts are open")
		if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u22"),
				Game.academy_snapshot())["done"]):
			failures.append("call purchase did not satisfy u22 practice")
		if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u23"),
				Game.academy_snapshot())["done"]):
			failures.append("put purchase did not satisfy u23 practice")
		var option_rows: Array = Game.option_rows()
		_check_derivative_position_tick(options_screen, option_rows, "value", failures)
		for row in option_rows:
			if String(row.get("type", "")) == "put":
				options_screen._close_position(String(row["key"]), 1)
				break
		await get_tree().process_frame
		if Game.exchange.state["account"]["options"].size() != 1:
			failures.append("closing an option did not update the position")

	academy_screen._open_demo("greeks")
	await get_tree().process_frame
	var greeks_demo: SmaDemoDialog = null
	for child in main.get_children():
		if child is SmaDemoDialog:
			greeks_demo = child
	if greeks_demo == null:
		failures.append("greeks demo did not open")
	else:
		greeks_demo._greeks_fields["spot"].value = 55.0
		greeks_demo._close()
	await get_tree().process_frame
	if not bool(Game.academy["demosCompleted"].get("greeks", false)):
		failures.append("greeks demo was not recorded")

	academy_screen._open_demo("strategyPayoff")
	await get_tree().process_frame
	var strategy_demo: SmaDemoDialog = null
	for child in main.get_children():
		if child is SmaDemoDialog:
			strategy_demo = child
	if strategy_demo == null:
		failures.append("strategy payoff demo did not open")
	else:
		strategy_demo._payoff_strategy_preset.select(4)
		strategy_demo._update_strategy_payoff()
		if strategy_demo._payoff_strategy_labels["maxProfit"].text \
				!= I18n.t("demo.strategyPayoff.unlimited"):
			failures.append("long straddle should show unlimited profit")
		if strategy_demo._payoff_strategy_chart.values.size() != 41:
			failures.append("strategy payoff chart did not render")
		strategy_demo._close()
	await get_tree().process_frame

	var locked_strategy: Dictionary = Game.open_option_strategy(
		"cashSecuredPut", "APLA", 30, 1)
	if String(locked_strategy.get("error", "")) != "error.optionsSellLocked":
		failures.append("option strategies should stay locked before u25")

	Game.academy_mark_section_read("u25", "s1")
	await get_tree().process_frame
	var uncovered_call: Dictionary = Game.open_option_strategy(
		"coveredCall", "APLA", 30, 1)
	if String(uncovered_call.get("error", "")) != "error.needCoveredShares":
		failures.append("covered call without 100 shares should be rejected")
	main.navigate("options")
	await get_tree().process_frame
	options_screen = main._screens["options"]
	options_screen._select_contract("put", float(options_screen._chain["strikes"][1]))
	options_screen._set_mode("sell")
	await get_tree().process_frame
	options_screen._submit()
	await get_tree().process_frame
	if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u25"),
			Game.academy_snapshot())["done"]):
		failures.append("selling an option did not satisfy u25 practice")
	if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u26"),
			Game.academy_snapshot())["done"]):
		failures.append("cash-secured put did not satisfy u26 practice")
	var spread_result: Dictionary = Game.open_option_strategy(
		"bullCallSpread", "APLA", 30, 1)
	if not bool(spread_result.get("ok", false)):
		failures.append("bull call spread rejected: %s" % spread_result.get("error", ""))
	if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u27"),
			Game.academy_snapshot())["done"]):
		failures.append("call spread did not satisfy u27 practice")
	var volatility_result: Dictionary = Game.open_option_strategy(
		"longStraddle", "APLA", 30, 1)
	if not bool(volatility_result.get("ok", false)):
		failures.append("long straddle rejected: %s" % volatility_result.get("error", ""))
	if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u28"),
			Game.academy_snapshot())["done"]):
		failures.append("long straddle did not satisfy u28 practice")
	var has_short_option := false
	for position in Game.exchange.state["account"]["options"]:
		if int(position.get("qty", 0)) < 0:
			has_short_option = true
	if not has_short_option:
		failures.append("short option position was not recorded")

	var locked_future: Dictionary = Game.open_future("APLA", 30, "long", 1)
	if String(locked_future.get("error", "")) != "error.futuresLocked":
		failures.append("futures should stay locked before u29")
	Game.academy_mark_section_read("u29", "s1")
	await get_tree().process_frame
	main.navigate("futures")
	await get_tree().process_frame
	var futures_screen = main._screens["futures"]
	if futures_screen._chain.is_empty():
		failures.append("futures chain did not render")
	else:
		futures_screen._submit()
		await get_tree().process_frame
		if Game.exchange.state["account"]["futures"].size() != 1:
			failures.append("futures position was not recorded")
		if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u29"),
				Game.academy_snapshot())["done"]):
			failures.append("opening a future did not satisfy u29 practice")
		_check_derivative_position_tick(futures_screen, Game.futures_rows(), "current", failures)
	Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 10})
	var hedge_open: Dictionary = Game.open_future("APLA", 30, "short", 1)
	if not bool(hedge_open.get("ok", false)):
		failures.append("hedge future rejected: %s" % hedge_open.get("error", ""))
	if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u30"),
			Game.academy_snapshot())["done"]):
		failures.append("stock plus short future did not satisfy u30 practice")
	academy_screen._open_demo("stressTest")
	await get_tree().process_frame
	var stress_demo: SmaDemoDialog = null
	for child in main.get_children():
		if child is SmaDemoDialog:
			stress_demo = child
	if stress_demo == null:
		failures.append("stress test demo did not open")
	else:
		stress_demo._stress_fields["equity"].value = 15000.0
		stress_demo._close()
	await get_tree().process_frame
	if not bool(Game.academy["demosCompleted"].get("stressTest", false)):
		failures.append("stress test demo was not recorded")
	if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u31"),
			Game.academy_snapshot())["done"]):
		failures.append("stress test demo did not satisfy u31 practice")
	if not bool(SmaAcademy.evaluate_practice(Game.academy, SmaAcademy.unit("u32"),
			Game.academy_snapshot())["done"]):
		failures.append("stock, option and futures trades did not satisfy u32")

	for section_id in ["s1", "s2", "s3"]:
		Game.academy_mark_section_read("u32", section_id)
	SmaAcademy.record_practice(Game.academy, "u32", Game.get_day())
	var u32_quiz := SmaAcademy.build_quiz("u32", 1)
	var u32_answers := {}
	for question in u32_quiz["questions"]:
		var question_id := String(question["id"])
		if String(question["type"]) == "numeric":
			u32_answers[question_id] = float(question.get("answer", 0.0))
		elif String(question["type"]) == "multi":
			u32_answers[question_id] = question.get("correctIds", [])
		else:
			var ids: Array = question.get("correctIds", [])
			u32_answers[question_id] = ids[0] if not ids.is_empty() else ""
	var u32_grade := SmaAcademy.grade_quiz(u32_quiz, u32_answers)
	SmaAcademy.record_quiz(Game.academy, "u32", int(u32_grade["score"]), Game.get_day())
	if not SmaAcademy.is_unit_unlocked(Game.academy, "b1"):
		failures.append("completing u32 did not unlock branch b1")
	main.navigate("academy")
	await get_tree().process_frame
	academy_screen._select_unit("b1")
	await get_tree().process_frame
	if academy_screen._selected_unit != "b1":
		failures.append("branch b1 did not open in the academy")

	Game.academy["units"]["u13"]["completed"] = true
	main.navigate("multiasset")
	await get_tree().process_frame
	var multiasset_screen = main._screens["multiasset"]
	if multiasset_screen._body.get_child_count() == 0:
		failures.append("multi-asset screen did not render")
	if not bool(Game.buy_bond("gov2", 1).get("ok", false)):
		failures.append("bond purchase failed")
	if not bool(Game.buy_fx("EURUSD", 1000).get("ok", false)):
		failures.append("FX purchase failed")
	if not bool(Game.buy_commodity("gold", 1).get("ok", false)):
		failures.append("commodity purchase failed")
	if not bool(Game.buy_crypto("BTC", 0.01).get("ok", false)):
		failures.append("crypto purchase failed")
	if Game.bond_rows().size() != 1:
		failures.append("bond position was not recorded")
	if Game.fx_rows().size() != 1:
		failures.append("FX position was not recorded")
	if Game.commodity_rows().size() != 1:
		failures.append("commodity position was not recorded")
	if Game.crypto_rows().size() != 1:
		failures.append("crypto position was not recorded")
	_check_multiasset_tick(multiasset_screen, failures)

	main.navigate("history")
	await get_tree().process_frame
	var history_screen = main._screens["history"]
	await history_screen._start_scenario("2008-crisis")
	await get_tree().process_frame
	if history_screen._dataset.is_empty():
		failures.append("history dataset did not load")
	history_screen._selected_symbol = "F001"
	history_screen._trade("buy")
	var history_run: Dictionary = Game.history.run("2008-crisis")
	if history_run.is_empty() or int(history_run["account"]["positions"].get("F001", {}).get("qty", 0)) != 10:
		failures.append("history trade did not reach the run account")
	history_screen._advance_day()
	await get_tree().process_frame

	for screen_id in ["story", "market"]:
		main.navigate(screen_id)
		await get_tree().process_frame
		await get_tree().process_frame

	# --- Phase 9 surfaces: ETFs, challenges, career, fund, quant, tax and utility pages.
	Game.academy["units"]["u7"]["completed"] = true
	var etf_buy: Dictionary = Game.submit_order({"ticker": "MKT", "side": "buy",
		"type": "market", "qty": 5})
	if not bool(etf_buy.get("ok", false)):
		failures.append("ETF order failed")
	if int(Game.exchange.state["account"]["positions"].get("MKT", {}).get("qty", 0)) != 5:
		failures.append("ETF position missing")
	Game.academy["units"]["u3"]["completed"] = true
	var challenge: Dictionary = Game.start_challenge("firstProfit")
	if not bool(challenge.get("ok", false)):
		failures.append("challenge did not start")
	if Game.challenge_progress().is_empty():
		failures.append("challenge progress missing")
	Game.career["rank"] = 5
	var fund_created: Dictionary = Game.create_fund({
		"name": "Integration Fund", "strategy": "longOnly", "riskProfile": "balanced",
		"initialAum": 1000000.0, "managementRate": 0.02, "performanceRate": 0.2,
		"benchmarkId": "index", "hurdleRate": 0.0, "leverageEnabled": false,
		"taxProfileId": "none",
	})
	if not bool(fund_created.get("ok", false)):
		failures.append("fund creation failed")
	if not bool(Game.narrative.flags.get("had_fund", false)):
		failures.append("fund creation did not set had_fund")
	var fund_clients_before: int = Game.fund.get("clients", []).size()
	if not bool(Game.fund_buy("APLA", 10).get("ok", false)):
		failures.append("fund purchase failed")
	var fund_plan: Dictionary = Game.fund_generate_plan()
	if not bool(fund_plan.get("ok", false)):
		failures.append("fund plan generation failed")
	var quant_result: Dictionary = Game.quant_backtest({
		"ticker": "APLA", "strategy": "smaCross", "initialCash": 100000.0,
	})
	if not bool(quant_result.get("ok", false)):
		failures.append("quant backtest failed")
	var tax_result: Dictionary = Game.tax_estimate({"fxRate": 1.0, "accountType": "gia",
		"incomeBand": "basic", "taxableIncome": 0.0, "isaContributions": 0.0,
		"ukShares": false})
	if not bool(tax_result.get("ok", false)):
		failures.append("tax estimate failed")
	var reports: Array = Game.statement_history("APLA", 8)
	if reports.size() != 8:
		failures.append("quarterly statement history missing")
	if Game.review_summary().is_empty():
		failures.append("review summary missing")
	if Game.review_timeline(5).is_empty():
		failures.append("review timeline missing")
	Game.set_layout("advanced")
	if absf(SmaUiTheme.density - 0.88) > 0.001:
		failures.append("advanced layout density not applied")
	Game.set_layout("beginner")
	if absf(SmaUiTheme.density - 1.0) > 0.001:
		failures.append("beginner layout density not restored")
	Game.set_theme("light")
	if SmaUiTheme.mode != "light":
		failures.append("light theme not applied")
	Game.set_theme("dark")
	if SmaUiTheme.mode != "dark":
		failures.append("dark theme not restored")
	Game.set_theme("pixel")
	if SmaUiTheme.mode != "pixel" or not SmaUiTheme.is_pixel():
		failures.append("pixel theme not applied")
	Game.set_font_scale("large")
	if SmaUiTheme.font_preset != "large" or SmaUiTheme.font_scale < 1.30:
		failures.append("large font scale not applied")
	Game.set_font_scale("xlarge")
	if SmaUiTheme.font_preset != "xlarge" or SmaUiTheme.font_scale < 1.45:
		failures.append("xlarge font scale not applied")
	Game.set_font_scale("comfortable")
	if SmaUiTheme.font_preset != "comfortable":
		failures.append("comfortable font scale not restored")
	Game.set_color_scheme("cn")
	if SmaUiTheme.color_scheme != "cn" or SmaUiTheme.POSITIVE.r <= SmaUiTheme.POSITIVE.g:
		failures.append("CN color scheme not applied")
	Game.set_color_scheme("colorblind")
	if SmaUiTheme.color_scheme != "colorblind" or SmaUiTheme.POSITIVE.b <= SmaUiTheme.POSITIVE.r:
		failures.append("colorblind color scheme not applied")
	Game.set_color_scheme("cn")
	var replay := Game.replay_snapshot(Game.replay_max_day())
	if replay.is_empty() or not (replay.get("positions", []) is Array):
		failures.append("replay snapshot missing")

	for screen_id in ["etf", "challenges", "career", "fund", "quant", "tax",
			"statements", "glossary", "sandbox", "roadmap", "boundaries", "settings",
			"replay", "news", "watchlist", "screener", "earnings"]:
		if not main._screens.has(screen_id):
			failures.append("screen not registered: %s" % screen_id)
			continue
		main.navigate(screen_id)
		await get_tree().process_frame
		await get_tree().process_frame
		var surface = main._screens[screen_id]
		if surface.get_child_count() == 0:
			failures.append("screen did not render: %s" % screen_id)
	main.navigate("dashboard")
	await get_tree().process_frame

	main.navigate("screener")
	var screener: SmaScreenerScreen = main._screens["screener"]
	screener.apply_preset("value")
	if Game.settings.get("screener", {}).get("peMax", 0) != 16.0 or screener._pe_spin.value != 16.0:
		failures.append("screener preset did not update filters and persist")
	screener._reset()
	main.open_ticker("APLA")
	var drawing_chart: SmaCandleChart = main._screens["trade"]._chart
	drawing_chart._visible = [{"d": "2026-01-02", "time": "09:30"}, {"d": "2026-01-02", "time": "09:31"}]
	drawing_chart._left = 12.0
	drawing_chart._right = 312.0
	drawing_chart._top = 50.0
	drawing_chart._price_bottom = 250.0
	drawing_chart._low = 100.0
	drawing_chart._high = 200.0
	drawing_chart._slot = 150.0
	drawing_chart.set_tool_mode("trendline")
	for position in [Vector2(50, 130), Vector2(210, 150)]:
		var anchor_click := InputEventMouseButton.new()
		anchor_click.button_index = MOUSE_BUTTON_LEFT
		anchor_click.pressed = true
		anchor_click.position = position
		drawing_chart._gui_input(anchor_click)
	var saved_drawings := Game.chart_drawings_for("APLA").duplicate(true)
	if saved_drawings.get("trendlines", []).size() != 1:
		failures.append("two chart clicks did not produce one persisted trend line")
	var prev_tf := Game.chart_timeframe()
	Game.set_chart_timeframe("1m")
	await get_tree().process_frame
	drawing_chart.set_vwap(true)
	drawing_chart._ensure_series_cache()
	if drawing_chart._vwap_cache.size() != drawing_chart.candles.size():
		failures.append("intraday candle chart did not populate cached VWAP series")
	Game.set_chart_timeframe(prev_tf)
	var rate_chart := SmaLineChart.new()
	rate_chart.set_series([3.5], SmaUiTheme.ACCENT, "rate", "2026-01-01", "2026-01-01")
	if SmaLineChart._drawable_series(rate_chart.values).size() != 2 or rate_chart._format(3.5) != "3.5%":
		failures.append("line chart single-point rate baseline formatting broke")
	rate_chart.free()
	main.navigate("dashboard")
	var save_ok := Game.save_game(false)
	if not save_ok:
		failures.append("save failed")
	var equity_before := Game.get_equity()
	var day_before := Game.get_day()
	if not Game.load_game():
		failures.append("load failed")
	elif Game.paused:
		failures.append("loading a career left the market clock paused")
	main.open_ticker("APLA")
	var restored_chart: SmaCandleChart = main._screens["trade"]._chart
	if Game.chart_drawings_for("APLA") != saved_drawings \
			or restored_chart.user_trendlines != saved_drawings.get("trendlines", []):
		failures.append("trend line was not restored after loading the career")
	main.navigate("dashboard")
	var restored_receipt: Dictionary = Game.intro.get("receipt", {})
	if float(Game.intro.get("risk", {}).get("maxLoss", 0.0)) < 149.99:
		failures.append("reloading the career lost the first trade's intraday loss")
	if restored_receipt.get("orderId") != first_receipt.get("orderId") \
			or not is_equal_approx(float(restored_receipt.get("price", 0.0)), float(first_receipt["price"])) \
			or not is_equal_approx(float(restored_receipt.get("weight", 0.0)), float(first_receipt["weight"])):
		failures.append("first-fill receipt changed across save/load")
	var import_path := Game.save_path.get_basename() + "-import.json"
	if not Game.export_save(import_path) or not Game.import_save(import_path):
		failures.append("valid career export did not import")
	var exported_raw_json := FileAccess.get_file_as_string(import_path)
	if not Game.import_save_json_text(exported_raw_json):
		failures.append("import_save_json_text failed on valid exported JSON")
	if Game.import_save_json_text("{bad json"):
		failures.append("import_save_json_text accepted malformed JSON")
	var valid_save := FileAccess.get_file_as_bytes(Game.save_path)
	var bad_save := SmaSaveService.read(Game.save_path)
	bad_save["exchange"]["account"]["positions"]["APLA"] = {"qty": 5}
	if not SmaSaveService.export_to(import_path, bad_save):
		failures.append("could not create invalid import fixture")
	elif Game.import_save(import_path) or FileAccess.get_file_as_bytes(Game.save_path) != valid_save:
		failures.append("invalid import overwrote the career slot")
	SmaSaveService.clear(import_path)
	if not Game.save_game(false) or not SmaSaveService.export_to(Game.save_path,
			{"version": 1, "exchange": []}) or not Game.load_game():
		failures.append("valid backup did not recover a corrupt primary save")
	elif not Game.save_game(false):
		failures.append("recovered career could not be saved")
	if absf(Game.get_equity() - equity_before) > 0.01:
		failures.append("equity changed across save/load")
	if Game.get_day() != day_before:
		failures.append("day changed across save/load")
	if not SmaAcademy.is_section_read(Game.academy, "u1", "s1"):
		failures.append("academy progress was not restored")
	if not bool(Game.academy["demosCompleted"].get("candle", false)):
		failures.append("demo completion was not restored")
	if not Game.academy["financialsViewed"].has("NVDO"):
		failures.append("financials views were not restored")
	if not Game.is_watched("APLA"):
		failures.append("watchlist was not restored")
	if String(Game.settings.get("colorScheme", "")) != "cn" or SmaUiTheme.color_scheme != "cn":
		failures.append("color scheme did not persist across save/load")
	Game.set_color_scheme("intl")
	if Game.price_alerts().size() != 1:
		failures.append("price alert was not restored")
	if not bool(Game.academy["demosCompleted"].get("greeks", false)):
		failures.append("greeks demo completion was not restored")
	var restored_short := false
	for position in Game.exchange.state["account"]["options"]:
		if int(position.get("qty", 0)) < 0:
			restored_short = true
	if not restored_short:
		failures.append("short option position was not restored")
	if String(Game.fund.get("status", "none")) != "active":
		failures.append("fund was not restored")
	if int(Game.career.get("rank", 0)) != 5:
		failures.append("career rank was not restored")
	if String(Game.challenges.get("active", {}).get("id", "")) != "firstProfit":
		failures.append("challenge was not restored")
	if int(Game.exchange.state["account"]["positions"].get("MKT", {}).get("qty", 0)) != 5:
		failures.append("ETF position was not restored")
	if Game.exchange.state["account"]["futures"].size() != 2:
		failures.append("futures positions were not restored")
	if Game.bond_rows().size() != 1 or Game.fx_rows().size() != 1 \
			or Game.commodity_rows().size() != 1 or Game.crypto_rows().size() != 1:
		failures.append("multi-asset positions were not restored")
	var restored_history: Dictionary = Game.history.run("2008-crisis")
	if restored_history.is_empty() \
			or int(restored_history["account"]["positions"].get("F001", {}).get("qty", 0)) != 10:
		failures.append("history run was not restored")
	main.navigate("portfolio")
	await get_tree().process_frame
	await get_tree().process_frame

	# Consume any milestone story that queued during the long integration run.
	for i in 40:
		if not Game.narrative.is_active():
			break
		var queued_view: Dictionary = Game.narrative.current_view()
		if String(queued_view.get("type", "")) == "choice":
			Game.narrative.choose(0)
		else:
			Game.narrative.advance()

	if bool(Game.narrative.seen.get("client_trust", false)) \
			and Game.fund.get("clients", []).size() <= fund_clients_before:
		failures.append("client trust did not create a real fund client")
	if bool(Game.narrative.seen.get("client_trust", false)):
		var clients_before_retry: int = Game.fund.get("clients", []).size()
		Game.story_add_fund_client("王先生", 50000.0, "client_trust", "low")
		if Game.fund.get("clients", []).size() != clients_before_retry:
			failures.append("story client subscription was not idempotent")

	# Full-day fast-forward runs in chunks so the UI stays responsive.
	Game.step_day()
	for i in 1200:
		await get_tree().process_frame
		if not Game.is_fast_forwarding():
			break
	if Game.is_fast_forwarding():
		failures.append("fast-forward did not finish")
	if Game.get_day() != day_before + 1:
		failures.append("fast-forward did not advance one day")
	var review: Dictionary = Game.intro["review"]
	if review.get("day") != day_before or not review.has("cashPct") or not review.has("fees") \
			or not review.has("firstTradePnl"):
		failures.append("first fill did not produce a session close review")
	if float(review.get("maxOpenLoss", 0.0)) < 149.99:
		failures.append("closing review did not report the maximum intraday loss")
	for i in 12:
		if not Game.narrative.is_active():
			break
		var view: Dictionary = Game.narrative.current_view()
		if String(view.get("type", "")) == "choice":
			Game.narrative.choose(0)
		else:
			Game.narrative.advance()
	Game.set_intro_exit_outcome("notTriggered")
	main.navigate("dashboard")
	var finish_action := main._screens["dashboard"].find_child("IntroNextAction", true, false) as Button
	if finish_action == null or finish_action.text != I18n.t("intro.finishReview"):
		failures.append("the closing review did not offer a completion button")
	else:
		finish_action.pressed.emit()
	if Game.has_intro_task() or not bool(Game.intro.get("complete", false)):
		failures.append("close review did not complete the task")
	if Game.intro["review"].get("exitOutcome") != "notTriggered":
		failures.append("close review did not keep the player's exit assessment")
	var next_chapter := main._screens["dashboard"].find_child("OpeningGapCard", true, false) as Control
	if next_chapter == null:
		failures.append("Opening Gap disappeared from the trading floor after the first close")
	await _check_opening_gap(main, failures)
	main.navigate("etf")
	var etf: SmaEtfScreen = main._screens["etf"]
	var before_etf_practice := Game.exchange.equity()
	var market_shock := etf.find_child("EtfPracticeMarket", true, false) as Button
	if market_shock == null:
		failures.append("ETF desk did not offer the diversification practice")
	else:
		market_shock.pressed.emit()
		if etf._practice_output.get_child_count() == 0 or Game.exchange.equity() != before_etf_practice:
			failures.append("ETF practice did not show results independently of the career")
		var qty_id := etf._qty.get_instance_id()
		etf._qty.value = 37
		var etf_mark: Dictionary = Game.exchange.state["companies"][etf._selected]
		var old_etf_price := float(etf_mark["last"])
		var practice_id := etf._practice_output.get_instance_id()
		etf_mark["last"] = old_etf_price + 10.0
		Game.tick.emit()
		if etf._detail_values["price"].text != SmaFormat.money(old_etf_price + 10.0) \
				or etf._qty.get_instance_id() != qty_id or etf._qty.value != 37 \
				or etf._practice_output.get_instance_id() != practice_id \
				or etf._practice_output.get_child_count() == 0:
			failures.append("ETF tick did not update quotes while preserving its trade and practice controls")
		etf_mark["last"] = old_etf_price
		Game.tick.emit()
	await _check_black_friday(main, failures)
	await _check_core_quality_wps(main, failures)
	main.navigate("portfolio")
	await get_tree().process_frame
	await get_tree().process_frame

	main.navigate("portfolio")
	await get_tree().process_frame
	await get_tree().process_frame

	# Sandbox runs on a separate book and restores the career save on exit.
	var career_day := Game.get_day()
	var sandbox_start: Dictionary = Game.start_sandbox(50000.0, "sandbox-it", "hard")
	if not bool(sandbox_start.get("ok", false)):
		failures.append("sandbox did not start")
	if not Game.sandbox_mode:
		failures.append("sandbox flag missing")
	if absf(Game.exchange.fee_bps - 3.0) > 0.001:
		failures.append("sandbox difficulty did not change commission")
	if absf(float(Game.exchange.state["account"]["cash"]) - 50000.0) > 0.01:
		failures.append("sandbox cash not applied")
	Game.exit_sandbox()
	await get_tree().process_frame
	if Game.sandbox_mode:
		failures.append("sandbox did not exit")
	if Game.get_day() != career_day:
		failures.append("career day changed after sandbox")
	if String(Game.fund.get("status", "none")) != "active":
		failures.append("career fund was not restored after sandbox")

	# Sweep every teaching demo and quiz dialog so missing fields or signals
	# surface even when a flow is not covered above.
	main.navigate("academy")
	await get_tree().process_frame
	academy_screen = main._screens["academy"]
	for demo_id in SmaDemoDialog.SUPPORTED:
		academy_screen._open_demo(String(demo_id))
		await get_tree().process_frame
		var sweep_demo: SmaDemoDialog = null
		for child in main.get_children():
			if child is SmaDemoDialog:
				sweep_demo = child
		if sweep_demo == null:
			failures.append("demo did not open: %s" % demo_id)
			continue
		sweep_demo._close()
		await get_tree().process_frame
	for unit in SmaAcademy.units():
		var unit_id := String(unit.get("id", ""))
		if unit_id == "" or SmaAcademy.build_quiz(unit_id, 1).is_empty():
			continue
		academy_screen._open_quiz(unit_id)
		await get_tree().process_frame
		var sweep_quiz: SmaQuizDialog = null
		for child in main.get_children():
			if child is SmaQuizDialog:
				sweep_quiz = child
		if sweep_quiz == null:
			failures.append("quiz did not open: %s" % unit_id)
			continue
		sweep_quiz._close()
		await get_tree().process_frame

	main.navigate("fund")
	await get_tree().process_frame
	var fund_screen = main._screens["fund"]
	fund_screen._run_optimizer()
	await get_tree().process_frame
	if fund_screen._optimizer.is_empty():
		failures.append("fund optimizer did not produce weights")
	else:
		fund_screen._apply_optimizer()
		await get_tree().process_frame

	main.navigate("replay")
	await get_tree().process_frame
	var replay_screen = main._screens["replay"]
	replay_screen._previous()
	replay_screen._next()
	replay_screen._latest()
	await get_tree().process_frame
	await _check_v15_charts(replay_screen, "replay", 1, failures)
	if replay_screen._selected_day < 0 \
			or Game.replay_snapshot(replay_screen._selected_day).is_empty():
		failures.append("replay snapshot did not render")

	main.navigate("statements")
	await get_tree().process_frame
	var statements_screen = main._screens["statements"]
	var statement_history: Array = Game.statement_history(statements_screen._ticker, 8)
	if statement_history.size() > 1:
		statements_screen._quarter_index = 1
		statements_screen.refresh()
		await get_tree().process_frame
	if statements_screen._quarter_index >= statement_history.size():
		failures.append("statement quarter selection is out of range")

	main.navigate("screener")
	await get_tree().process_frame
	var screener_screen = main._screens["screener"]
	var all_screener_rows: int = screener_screen._rows.size()
	if all_screener_rows <= 0:
		failures.append("screener did not render any rows")
	screener_screen._pe_spin.value = 20.0
	screener_screen._apply()
	if screener_screen._rows.size() >= all_screener_rows:
		failures.append("screener P/E filter did not narrow the results")
	screener_screen._reset()
	if screener_screen._rows.size() != all_screener_rows:
		failures.append("screener reset did not restore all rows")

	main.navigate("earnings")
	await get_tree().process_frame
	var earnings_screen = main._screens["earnings"]
	if earnings_screen._ticker_option == null or earnings_screen._selected_ticker == "":
		failures.append("earnings center did not render the company selector")
	else:
		earnings_screen._on_ticker_changed(1)
		var research_ticker: String = earnings_screen._selected_ticker
		Game.set_chart_timeframe("1W")
		earnings_screen._go_trade()
		await get_tree().process_frame
		if main._current_screen != "trade" or Game.selected_ticker != research_ticker \
				or main._screens["trade"]._timeframe != "1W":
			failures.append("research ticker and timeframe did not reach the trade desk")
		main.navigate("earnings")
		if earnings_screen._selected_ticker != research_ticker:
			failures.append("returning to earnings lost the research selection")

	main.navigate("history")
	await get_tree().process_frame
	var sweep_history = main._screens["history"]
	for scenario_id in ["2008-crisis", "2015-long", "2020-covid", "2022-hikes",
			"1987-crash", "1997-asia", "2000-dotcom", "2023-banks"]:
		await sweep_history._start_scenario(scenario_id)
		await get_tree().process_frame
		if sweep_history._dataset.is_empty():
			failures.append("history scenario did not load: %s" % scenario_id)
			continue
		sweep_history._advance_day()
		await get_tree().process_frame
	if main._headline_banner != null:
		main._headline_banner.dismiss()

	if not SmaDisplay.MODES.has(String(Game.settings.get("displayMode", ""))):
		failures.append("stored display mode is not supported")
	if not SmaDisplay.PRESETS.has(String(Game.settings.get("windowPreset", ""))):
		failures.append("stored window preset is not supported")

	for preset in SmaDisplay.PRESETS:
		Game.set_window_preset(preset)
		if String(Game.settings.get("windowPreset", "")) != preset:
			failures.append("window preset did not persist: %s" % preset)
	Game.set_window_preset("bogus")
	if String(Game.settings.get("windowPreset", "")) != "auto":
		failures.append("invalid window preset did not fall back to auto")

	for mode in SmaDisplay.MODES:
		Game.set_display_mode(mode)
		if String(Game.settings.get("displayMode", "")) != mode:
			failures.append("display mode did not persist: %s" % mode)
	Game.set_display_mode("bogus")
	if String(Game.settings.get("displayMode", "")) != "windowed":
		failures.append("invalid display mode did not fall back to windowed")

	Game.set_display_mode("fullscreen")
	for preset in SmaDisplay.PRESETS:
		Game.set_window_preset(preset)
		if String(Game.settings.get("displayMode", "")) != "fullscreen":
			failures.append("preset changes escaped fullscreen: %s" % preset)

	if DisplayServer.get_name() != "headless" \
			and OS.get_environment("SMA_KEEP_WINDOW") != "1":
		await get_tree().process_frame
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
			failures.append("fullscreen mode was not applied to the window")
		Game.set_display_mode("windowed")
		await get_tree().process_frame
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
			failures.append("windowed mode was not restored")
		if Game.get_window().min_size != SmaDisplay.MIN_SIZE:
			failures.append("window minimum size was not applied")

	Game.set_display_mode("windowed")
	Game.set_window_preset("auto")

	if DisplayServer.get_name() == "headless":
		var window := get_window()
		var original_size := window.size
		var original_scale := window.content_scale_factor
		var original_locale: String = I18n.locale
		I18n.set_locale("en")
		window.size = Vector2i(2560, 1600)
		window.content_scale_factor = 1.25
		main.navigate("trade")
		for frame in 3:
			await get_tree().process_frame
		var compact_trade: SmaTradeScreen = main._screens["trade"]
		var compact_actions := main._speed_picker.get_parent() as Control
		if not main._nav_menu.visible or main._sidebar.visible or not main._speed_picker.visible:
			failures.append("compact layout did not switch to navigation and speed menus")
		if compact_actions.get_global_rect().end.x > main.size.x + 1.0 \
				or compact_trade._submit_button.get_global_rect().end.x > main.size.x + 1.0:
			failures.append("125% English layout clips actions or the order ticket")
		window.size = original_size
		window.content_scale_factor = original_scale
		I18n.set_locale(original_locale)

	_check_live_trade_clock(main, failures)
	await _check_pixel_beta10(main, failures)
	await _check_pixel_beta12(main, failures)
	_check_beta23_orders(main, failures)
	_check_intraday_bot_stop(main, failures)
	_check_manual_short_isolation(failures)
	await _check_mobile_trading_desk(main, failures)
	await _check_bilingual_mobile_details(main, failures)
	await _check_chart_order_actions(main, failures)
	await _check_market_treemap(main, failures)
	await _check_risk_lab(main, failures)
	await _check_trade_postmortem(main, failures)
	await _check_scenario_drill(main, failures)
	_check_beta23_close_save(failures)
	_check_legacy_nav_mode(failures)
	_check_poster_colors(failures)
	await _check_steam_desktop(main, failures)
	await _check_opening_desk_career(main, failures)
	await _check_opening_preview_without_trade(main, failures)
	await _check_opening_mandate_live_and_dashboard(main, failures)
	await _check_rival_crash_and_intelligence(main, failures)
	await _check_wallet_and_restructure(main, failures)
	await _check_license_studio_integration(main, failures)
	await _check_v11_close_and_event_spacing(main, failures)
	await _check_v11_macro_hedges_and_practical_tasks(main, failures)
	await _check_v11_live_office_and_milestones(main, failures)
	await _check_v12_instrument_charts(main, failures)
	await _check_v12_derivatives(main, failures)
	await _check_v12_market_tape(main, failures)
	await _check_v12_fund_archive(main, failures)
	await _check_v12_trade_workflow(main, failures)
	await _check_v13_1(main, failures)
	await _check_v13_2(main, failures)
	await _check_v13_3(main, failures)
	await _check_v13_4(main, failures)
	await _check_v13_5(main, failures)
	await _check_v14_actions(main, failures)
	await _check_v15_tick_stability(main, failures)
	await _check_v15_dialogs(main, failures)
	await _check_v21_living_floor_and_quant(main, failures)
	await _check_v22_institutional_desk_and_presets(main, failures)
	await _check_v23_eras_cgs_and_floor(main, failures)
	await _check_v24_dialogue(main, failures)
	await _check_v25_staging_and_title(main, failures)
	await _check_v26_ceremony_modifiers_and_polish(main, failures)
	await _check_v27_season_two_and_core_rpg(main, failures)
	await _check_v28_final_polish(main, failures)
	await _check_staging_matrix(main,failures,"v29",preload("res://tests/staging_fixture_v29.gd"))

	var test_files := DirAccess.get_files_at(_test_dir)
	for file in test_files:
		DirAccess.remove_absolute(_test_dir.path_join(file))
	DirAccess.remove_absolute(_test_dir)
	if failures.is_empty():
		print("INTEGRATION OK equity=%.2f day=%d stories=%d" % [
			Game.get_equity(), Game.get_day(), Game.narrative.stories.size()])
		get_tree().quit(0)
	else:
		for failure in failures:
			printerr("INTEGRATION FAIL: ", failure)
		get_tree().quit(1)


func _check_v11_close_and_event_spacing(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("v11-close.json")
	Game.new_game("v11-close-and-events")
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 10})
	Game.create_fund({"name": "V11 Test Fund", "strategy": "quant"})
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	Game.exchange.state["dayIndex"] = 20
	Game._last_day = 20
	SmaMindset.ensure_state(Game.career)["disciplineDays"] = [20]
	var wallet_before := float(Game.wallet["cash"])
	for day in range(21, 25):
		Game.exchange.state["second"] = SmaExchange.SESSION_SECONDS - 1
		Game._advance_steps(1, false)
		var board := SmaFundEvents.ensure_boardroom(Game.fund)
		var hedge := SmaHedgeOps.ensure_state(Game.fund)
		var visitors := SmaVisitors.ensure_state(Game.office)
		var ipo := SmaIpoDesk.ensure_state(Game.career)
		var spawn_days := [board["lastEventDay"], hedge["lastSpecialDay"],
			visitors["lastSpawnDay"], ipo["lastSpawnDay"]]
		if spawn_days.count(day) != 1 or spawn_days[day - 21] != day:
			failures.append("expected boardroom, hedge, visitor then IPO on separate days: %s" % [spawn_days])
		if day != 21:
			continue
		if Game.active_halt_auction().is_empty() or Game.active_earnings_qa().get("report", {}).is_empty() \
				or int(hedge["spawnSpecialCount"]) != 0 \
				or int(visitors["spawnCount"]) != 0 or int(ipo["spawnCount"]) != 0:
			failures.append("new boardroom event blocked a halt or formal earnings, or consumed a deferred spawn")
		var recap: Dictionary = Game.last_close_recap
		var summary: Dictionary = recap.get("fundSummary", {})
		var expected_change := SmaFormat.round_to((float(Game.fund_metrics()["navPerUnit"]) - 1.0) * 100.0, 2)
		if not recap.has("walletDelta") or is_equal_approx(float(recap["walletDelta"]), 0.0) \
				or not is_equal_approx(float(recap["walletDelta"]), float(Game.wallet["cash"]) - wallet_before) \
				or int(recap.get("disciplineDelta", 0)) != 3 or not recap.has("mindsetScore") \
				or summary.get("strategyStatus") != "drift" \
				or not is_equal_approx(float(summary.get("navChangePct", INF)), expected_change) \
				or recap.get("sessionUpdates", []).is_empty():
			failures.append("close recap did not capture settled wallet, fund, discipline, or existing updates")
		var current: Dictionary = SmaSaveService.read(Game.save_path)
		var decoded := Game._decode_save(current)
		var decoded_summary: Dictionary = decoded.get("lastCloseRecap", {}).get("fundSummary", {})
		if decoded_summary.get("strategyStatus") != summary.get("strategyStatus") \
				or not is_equal_approx(float(decoded_summary.get("navChangePct", INF)), expected_change) \
				or not is_equal_approx(float(decoded_summary.get("navPerUnit", INF)), float(summary.get("navPerUnit", 0.0))):
			failures.append("version 1 save did not preserve the fund recap")
		for key in ["walletDelta", "mindsetScore", "mindsetState", "disciplineDelta", "fundSummary"]:
			current["lastCloseRecap"].erase(key)
		var old := Game._decode_save(current)
		if old.get("lastCloseRecap", {}).get("date") != recap["date"] \
				or old.get("fund", {}).get("status") != "active" \
				or not old.get("exchange", Game.exchange).state["account"]["positions"].has("APLA"):
			failures.append("legacy recap without optional fields lost career data")
		main.navigate("dashboard", true)
		await get_tree().process_frame
		var badges := main._screens["dashboard"].find_child("CloseRecapBadges", true, false) as HFlowContainer
		if badges == null or badges.get_child_count() < 4:
			failures.append("dashboard did not render the wallet, mindset, discipline and fund badges")


func _check_v11_macro_hedges_and_practical_tasks(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("v11-practical.json")
	Game.new_game("v11-practical")
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	if not Game.career_practical_tasks().is_empty():
		failures.append("practical assignments appeared before their desks unlocked")
	Game.intro["complete"] = true
	var seed_text := String(Game.exchange.state["seed"])
	var day := maxi(SmaAcademy.tool_unlock_day("options.trade"), SmaAcademy.MULTIASSET_UNLOCK_DAY)
	while SmaMacro.world(day, seed_text)["regime"] != "inflation":
		day += 1
		if day > 400:
			failures.append("no inflation regime in the practical assignment fixture")
			return
	Game.exchange.state["dayIndex"] = day
	Game._last_day = day
	var order := Game.submit_order({"ticker": "APLA", "type": "market", "side": "buy", "qty": 110})
	if not order.get("ok", false):
		failures.append("could not build the protective-put fixture")
		return
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	var career_screen: SmaCareerScreen = main._screens["career"]
	career_screen._active_tab = "tasks"
	main.navigate("career", true)
	await get_tree().process_frame
	var link := career_screen.find_child("CareerPracticalOpen_hedge_protective_put", true, false) as Button
	if link == null:
		failures.append("unlocked protective put assignment is missing")
		return
	link.pressed.emit()
	await get_tree().process_frame
	var option_screen: SmaOptionsScreen = main._screens["options"]
	if main._current_screen != "options" or option_screen._ticker != "APLA" or option_screen._selected_type != "put" \
			or option_screen._submit_button.disabled:
		failures.append("protective put link did not open the selected stock's buy-put ticket")
		return
	option_screen._submit_button.pressed.emit()
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	main.navigate("career")
	await get_tree().process_frame
	var macro_link := career_screen.find_child("CareerPracticalOpen_macro_safe_haven", true, false) as Button
	if macro_link == null:
		failures.append("unlocked personal safe-haven assignment is missing")
		return
	macro_link.pressed.emit()
	await get_tree().process_frame
	var multi: SmaMultiAssetScreen = main._screens["multiasset"]
	if main._current_screen != "multiasset" or multi._active_tab != "commodities" or multi._commodity_id != "gold":
		failures.append("safe-haven assignment did not preselect gold in the personal desk during inflation")
	var wallet_before := float(Game.wallet["cash"])
	var xp_before := int(Game.academy["xp"])
	var discipline_before := SmaMindset.discipline_points(Game.career["mindset"], day - 1, day)
	main.navigate("career")
	await get_tree().process_frame
	var claim := career_screen.find_child("CareerPracticalClaim_hedge_protective_put", true, false) as Button
	if claim == null:
		failures.append("actual purchase of an APLA put did not unlock the claim button")
		return
	claim.pressed.emit()
	if not is_equal_approx(float(Game.wallet["cash"]), wallet_before + 600.0) \
			or int(Game.academy["xp"]) != xp_before + 100 \
			or SmaMindset.discipline_points(Game.career["mindset"], day - 1, day) != discipline_before + 1:
		failures.append("practical claim failed to grant all three rewards")
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	Game.create_fund({"name": "Macro Integration", "strategy": "macro"})
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	main.navigate("career")
	await get_tree().process_frame
	macro_link = career_screen.find_child("CareerPracticalOpen_macro_safe_haven", true, false) as Button
	if macro_link == null:
		failures.append("safe-haven assignment link disappeared after fund launch")
		return
	macro_link.pressed.emit()
	await get_tree().process_frame
	var fund_screen: SmaFundScreen = main._screens["fund"]
	var card := fund_screen.find_child("FundMacroHedgeCard", true, false) as Control
	var buy := fund_screen.find_child("FundMacroBuy25000_gold", true, false) as Button
	if main._current_screen != "fund" or fund_screen._active_tab != "hedge" or card == null or buy == null or buy.disabled:
		failures.append("safe-haven link did not display a usable FundMacroHedgeCard")
		return
	var quotes: Dictionary = Game.fund_macro_hedge_quotes()
	var gold_qty := floori(25000.0 / float(quotes["gold"]["price"]))
	var fund_cash := float(Game.fund["account"]["cash"])
	buy.pressed.emit()
	if int(Game.fund["account"]["macroHedges"].get("gold", {}).get("qty", 0)) != gold_qty \
			or absf(float(Game.fund["account"]["cash"]) - fund_cash + gold_qty * float(quotes["gold"]["price"])) > 0.01 \
			or not Game.career["practicalTasks"].has("macro_safe_haven"):
		failures.append("the macro card's $25k button did not fill at the official price and complete the assignment")
	var fund_ask := float(Game.fund_quotes()["APLA"]["ask"])
	var long_order := Game.fund_buy("APLA", floori(220000.0 / fund_ask))
	var hedge := Game.execute_fund_beta_hedge()
	if not long_order.get("ok", false) or not hedge.get("ok", false) \
			or not Game.career["practicalTasks"].has("beta_control_drill"):
		failures.append("a qualifying fund MKT hedge did not complete the beta assignment")
	wallet_before = float(Game.wallet["cash"])
	xp_before = int(Game.academy["xp"])
	if not Game.save_game(false) or not Game.load_game():
		failures.append("version 1 save with macros and practical tasks did not reload")
		return
	if int(Game.fund["account"]["macroHedges"].get("gold", {}).get("qty", 0)) != gold_qty \
			or Game.claim_career_practical_task("hedge_protective_put").get("ok", false) \
			or float(Game.wallet["cash"]) != wallet_before or int(Game.academy["xp"]) != xp_before:
		failures.append("macro holdings or once-only claim state did not survive reload")
	fund_screen = main._screens["fund"]
	fund_screen.select_hedge_tab("gold")
	main.navigate("fund")
	await get_tree().process_frame
	var close := fund_screen.find_child("FundMacroSell_gold", true, false) as Button
	if close == null or close.disabled:
		failures.append("fund card cannot close the held hedge after reloading")
	else:
		close.pressed.emit()
		if Game.fund["account"]["macroHedges"].has("gold"):
			failures.append("fund card close did not liquidate the hedge")
	var legacy: Dictionary = SmaSaveService.read(Game.save_path)
	legacy["fund"]["account"].erase("macroHedges")
	legacy["career"].erase("practicalTasks")
	legacy["career"]["mindset"].erase("disciplineBonus")
	var old := Game._decode_save(legacy)
	if old.is_empty() or not old["fund"]["account"]["macroHedges"].is_empty() \
			or not old["career"]["practicalTasks"].is_empty() \
			or not old["fund"]["account"]["positions"].has("APLA") \
			or int(old["academy"]["xp"]) != xp_before:
		failures.append("legacy save without the new fields failed to preserve stock, fund and academy state")


func _check_steam_desktop(main: SmaMain, failures: Array[String]) -> void:
	Game.settings_path = _test_dir.path_join("settings.json")
	Game._saved_preferences = {}
	var legacy := SmaSaveService.read(Game.save_path)
	legacy["settings"]["locale"] = "zh_CN"
	legacy["settings"]["displayMode"] = "fullscreen"
	legacy["settings"]["musicVolume"] = 0.37
	legacy.settings.erase("ambientVolume")
	Game.settings.ambientVolume = 0.91
	if not SmaSaveService.write(legacy, Game.save_path) or not Game.load_game():
		failures.append("desktop settings: cannot load an isolated legacy save")
		return
	var migrated := SmaSaveService.read(Game.settings_path)
	if not is_equal_approx(float(migrated.get("ambientVolume", -1)), 0.35):
		failures.append("legacy ambient volume should default to 35%")
	if migrated.get("locale") != "zh_CN" or migrated.get("displayMode") != "fullscreen" \
			or not is_equal_approx(float(migrated.get("musicVolume", -1)), 0.37):
		failures.append("desktop settings: migration did not persist legacy language, display and audio")
	Game.set_locale("en")
	Game.set_display_mode("windowed")
	Game.set_muted(true)
	Game.set_reduced_motion(true)
	Game.set_show_pixel_office(false)
	Game.set_audio_volume("musicVolume", 0.52)
	Game.set_audio_volume("ambientVolume", 0.65)
	Game.settings.ambientVolume = 0.0
	var saved_path: String = Game.save_path
	Game.select_save_slot(3)
	Game._load_preferences()
	var relaunch_slot := Game.active_slot
	Game.save_path = saved_path
	if not is_equal_approx(Game.settings.ambientVolume, 0.65):
		failures.append("ambient preference did not reload")
	if relaunch_slot != 3 or I18n.locale != "en" or not bool(Game.settings["muted"]):
		failures.append("desktop settings: preferences did not reload at startup")
	if not Game.load_game() or I18n.locale != "en" or Game.settings["displayMode"] != "windowed" \
			or not is_equal_approx(float(Game.settings["ambientVolume"]), 0.65) \
			or not is_equal_approx(float(Game.settings["musicVolume"]), 0.52):
		failures.append("desktop settings: legacy slot overwrote saved device settings")
	var window := get_window()
	window.size = Vector2i(390, 720)
	window.content_scale_factor = 1.0
	for locale: String in ["zh_CN", "en"]:
		Game.set_locale(locale)
		main.navigate("settings", true)
		await get_tree().process_frame
		var screen: SmaSettingsScreen = main._screens["settings"]
		if screen.find_child("SettingsReturnToTitle", true, false) == null:
			failures.append("desktop settings: return to title action is missing")
		screen._show_licenses()
		await get_tree().process_frame
		var licenses := screen.find_child("CreditsLicensesDialog", true, false) as AcceptDialog
		var notices := licenses.find_child("LicenseNotices", true, false) as TextEdit
		if licenses.size.x > 390 or notices.editable or not notices.text.contains("SIL OPEN FONT LICENSE") \
				or not notices.text.contains("Godot Engine"):
			failures.append(locale + " credits dialog is clipped or missing its bundled notices")
		licenses.hide()
		licenses.confirmed.emit()
		var quit := screen.find_child("SettingsQuitGame", true, false) as Button
		if quit == null:
			failures.append("desktop settings: quit action is missing")
		else:
			quit.pressed.emit()
			await get_tree().process_frame
			var confirm := screen.find_child("QuitGameDialog", true, false) as ConfirmationDialog
			if confirm == null or confirm.size.x > 390:
				failures.append(locale + " quit confirmation is missing or clipped")
			if confirm != null:
				confirm.hide()
				confirm.canceled.emit()
		if not Game.started:
			failures.append("canceling quit stopped the game")
	Game.active_slot = 1
	main.return_to_title()
	await get_tree().process_frame
	if Game.started or not Game.paused or not main._start_overlay.visible:
		failures.append("desktop settings: return to title did not pause and hide the career")
	if main._start_overlay.find_child("StartQuitGame", true, false) == null:
		failures.append("desktop title: quit action missing")
	var fullscreen_key := InputEventKey.new()
	fullscreen_key.pressed = true
	fullscreen_key.keycode = KEY_F11
	main._unhandled_input(fullscreen_key)
	if Game.settings["displayMode"] != "fullscreen":
		failures.append("desktop title: F11 failed to enter fullscreen")
	fullscreen_key.keycode = KEY_KP_ENTER
	fullscreen_key.alt_pressed = true
	main._unhandled_input(fullscreen_key)
	if Game.settings["displayMode"] != "windowed":
		failures.append("desktop title: Alt + keypad Enter failed to leave fullscreen")
	main._continue_game()
	if not Game.started:
		failures.append("desktop title: the career did not resume after returning to title")


func _check_manual_short_isolation(failures: Array[String]) -> void:
	if not Game.start_sandbox(100000.0, "short-bot-ownership", "normal").get("ok", false):
		failures.append("could not start short ownership test sandbox")
		return
	Game.set_paused(true)
	var symbol := "APLA"
	var manual := Game.submit_order({"ticker": symbol, "side": "short", "type": "market", "qty": 3})
	var company: Dictionary = Game.exchange.state["companies"][symbol]
	var price := float(company["last"])
	var bars: Array = company["series"]["daily"]
	for index in range(30):
		bars[-30 + index]["c"] = price * (1.6 - 0.02 * index)
	var deployed := Game.deploy_quant_bot(symbol, "ma_cross", 5000.0, 6.0, {}, false, "both")
	if not manual.get("ok", false) or not deployed.get("ok", false):
		failures.append("could not seed manual and bot short ownership")
		Game.exit_sandbox()
		return
	var bot_id := int(deployed["bot"]["id"])
	Game.run_quant_bots_step(bot_id, true)
	var bot: Dictionary = Game.quant_bots_summary()["bots"][0]
	var qty := int(bot["shortQty"])
	if qty <= 0 or Game.manual_available_short_shares(symbol) != 3:
		failures.append("bot short shares leaked into the manual cover quantity")
	else:
		var denied := Game.submit_order({"ticker": symbol, "side": "cover", "type": "market", "qty": 4})
		if denied.get("error") != "order.insufficientShortShares":
			failures.append("a manual market order could cover bot-owned shares")
		var denied_oco := Game.submit_oco({"ticker": symbol, "action": "closeShort", "qty": 4,
			"takeProfit": price * 0.9, "stopLoss": price * 1.1})
		if denied_oco.get("error") != "order.insufficientShortShares":
			failures.append("a manual OCO could reserve bot-owned shares")
		var cover := Game.submit_order({"ticker": symbol, "side": "cover", "type": "market", "qty": 3})
		if not cover.get("ok", false) or Game.exchange.available_short_shares(symbol) != qty:
			failures.append("a manual cover changed the bot-owned lot")
		if not Game.remove_quant_bot(bot_id, true) or Game.exchange.available_short_shares(symbol) != 0:
			failures.append("Stop & Close did not cover the remaining bot shares")
	Game.exit_sandbox()


func _check_mobile_trading_desk(main: SmaMain, failures: Array[String]) -> void:
	if DisplayServer.get_name() != "headless":
		return
	var window := get_window()
	var original_size := window.size
	var original_scale := window.content_scale_factor
	Game.set_paused(true)
	main.open_ticker("APLA")
	window.content_scale_factor = 1.0
	window.size = Vector2i(900, 720)
	for frame in 3:
		await get_tree().process_frame
	var trade: SmaTradeScreen = main._screens["trade"]
	trade._select_mobile_tab("order")
	if not trade._mobile_tabs.visible or not trade._mobile_order.visible or trade._left_scroll.visible:
		failures.append("900 px did not reveal the mobile order tab")
	var ticket := trade._qty
	ticket.value = 7
	trade._select_mobile_tab("positions")
	if not trade._mobile_book.visible or trade._book_card.get_parent() != trade._mobile_book:
		failures.append("book and positions did not share the mobile tab")
	trade._select_mobile_tab("chart")
	if trade._right_column.visible or not trade._left_scroll.visible:
		failures.append("mobile chart tab left the order column visible")
	var chart := trade._chart
	chart.set_visible_count(60)
	var magnify := InputEventMagnifyGesture.new()
	magnify.factor = 1.5
	chart._gui_input(magnify)
	if chart.visible_count != 40:
		failures.append("magnification did not zoom into the candle chart")
	chart._left = 12.0
	chart._right = 300.0
	chart._top = 50.0
	chart._price_bottom = 250.0
	chart._low = 90.0
	chart._high = 110.0
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = Vector2(100, 150)
	chart._gui_input(touch)
	await get_tree().create_timer(0.50).timeout
	if chart._ctx_menu == null or not is_equal_approx(chart._ctx_price, 100.0):
		failures.append("holding a touch did not open the correct chart price actions")
	if chart._ctx_menu != null:
		chart._ctx_menu.hide()
	chart._ctx_price = 0.0
	chart._gui_input(touch)
	var drag := InputEventScreenDrag.new()
	drag.position = touch.position + Vector2(12, 0)
	chart._gui_input(drag)
	await get_tree().create_timer(0.50).timeout
	if chart._ctx_price != 0.0:
		failures.append("dragging the chart was mistaken for a long press")
	touch.pressed = false
	chart._gui_input(touch)
	window.size = Vector2i(390, 720)
	trade._select_mobile_tab("order")
	for frame in 3:
		await get_tree().process_frame
	if trade._submit_button.get_global_rect().end.x > main.size.x + 1.0:
		failures.append("390 px clipped the mobile order button")
	if trade._submit_button.custom_minimum_size.y < 36.0:
		failures.append("mobile order buttons have small touch targets")
	if trade._body_scroll.size.y < 200.0:
		failures.append("the phone header left too little room for the trading controls")
	trade._select_mobile_tab("positions")
	for frame in 2:
		await get_tree().process_frame
	if trade._book_card.get_global_rect().end.x > main.size.x + 1.0:
		failures.append("390 px clipped the mobile order book")
	for mobile_id in ["trade", "portfolio", "options", "futures", "quant", "drill", "academy", "dashboard",
			"market", "screener", "news", "challenges", "history", "macro"]:
		main.navigate(mobile_id)
		for frame in 2:
			await get_tree().process_frame
		var mscreen: SmaScreen = main._screens[mobile_id]
		if not bool(mscreen._mobile_layout):
			failures.append("390 px did not activate mobile layout on %s" % mobile_id)
		if mobile_id == "options":
			var mobile_opt: SmaOptionsScreen = mscreen
			if mobile_opt._payoff_chart != null and mobile_opt._payoff_chart.get_global_rect().end.x > main.size.x + 1.0:
				failures.append("390 px clipped the options payoff chart")
		elif mobile_id == "portfolio":
			var mobile_port: SmaPortfolioScreen = mscreen
			if mobile_port._equity_chart.get_global_rect().end.x > main.size.x + 1.0:
				failures.append("390 px clipped the portfolio equity chart")
		elif mobile_id == "futures":
			var mobile_fut: SmaFuturesScreen = mscreen
			if mobile_fut._submit_button != null and mobile_fut._submit_button.get_global_rect().end.x > main.size.x + 1.0:
				failures.append("390 px clipped the futures order button")
		_check_mobile_width(mscreen, main.size.x, mobile_id, failures)
		if mobile_id == "history":
			var history_screen := mscreen as SmaHistoryScreen
			await history_screen._start_scenario("2008-crisis")
			for frame in 3:
				await get_tree().process_frame
			_check_mobile_width(history_screen, main.size.x, "history trading lab", failures)
			history_screen._back_to_list()
	main.open_ticker("APLA")
	window.size = Vector2i(1440, 900)
	for frame in 3:
		await get_tree().process_frame
	if trade._mobile_tabs.visible or not trade._mobile_left.visible or not trade._mobile_order.visible \
			or trade._book_card.get_parent() != trade._mobile_left or trade._qty != ticket or ticket.value != 7:
		failures.append("wide layout did not restore both columns and retain the drafted order")
	window.size = original_size
	window.content_scale_factor = original_scale


func _check_bilingual_mobile_details(main: SmaMain, failures: Array[String]) -> void:
	if DisplayServer.get_name() != "headless":
		return
	if not Game.start_sandbox(100000.0, "mobile-bilingual", "normal").get("ok", false):
		failures.append("could not start bilingual mobile sandbox")
		return
	Game.set_paused(true)
	var mobile_buy := Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 2})
	var mobile_sell := Game.submit_order({"ticker": "APLA", "side": "sell", "type": "market", "qty": 2})
	if not mobile_buy.get("ok", false) or not mobile_sell.get("ok", false):
		failures.append("could not seed both sides for bilingual FIFO replay")
	var prev_locale: String = I18n.locale
	var original_size := get_window().size
	var original_scale := get_window().content_scale_factor
	get_window().content_scale_factor = 1.0
	get_window().size = Vector2i(390, 720)
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		await _check_mobile_dialogs(main, locale, failures)
		var visited := 0
		for id: String in main._screens.keys():
			if id in ["opening_gap", "black_friday"]:
				continue
			main.navigate(id)
			for frame in 3:
				await get_tree().process_frame
			var page: SmaScreen = main._screens[id]
			if not page._mobile_layout or not main._native_trade_scale or absf(main.size.x - 390.0) > 1.0:
				failures.append("390 px native scaling did not reach %s %s" % [locale, id])
			if page.is_visible_in_tree() and page.get_child_count() > 0:
				visited += 1
			_check_mobile_width(page, main.size.x, locale + " " + id, failures)
			if id == "replay":
				var card := page.find_child("ReplayTrades", true, false)
				var actions := [] if card == null else card.find_children("*", "Button", true, false)
				if actions.size() < 3 or not actions[0].is_visible_in_tree() or actions[0].size.y < 36.0:
					failures.append("390 px %s replay omitted a touch target for a fill or FIFO close" % locale)
		if visited != 30:
			failures.append("390 px %s visited %d ordinary screens instead of 30" % [locale, visited])
		main.navigate("trade")
		var trade: SmaTradeScreen = main._screens["trade"]
		for tab: String in ["chart", "order", "positions"]:
			trade._select_mobile_tab(tab)
			for frame in 3:
				await get_tree().process_frame
			_check_mobile_width(trade, main.size.x, locale + " trade " + tab, failures)
		main.navigate("quant")
		for frame in 3:
			await get_tree().process_frame
		_check_mobile_width(main._screens["quant"], main.size.x, locale + " unlocked quant", failures)
		main.navigate("history")
		var history: SmaHistoryScreen = main._screens["history"]
		await history._start_scenario("2008-crisis")
		for frame in 3:
			await get_tree().process_frame
		_check_mobile_width(history, main.size.x, locale + " history order view", failures)
		history._back_to_list()
	Game.exit_sandbox()
	var intro_before := Game.intro.duplicate(true)
	var gap_before := Game.opening_gap.duplicate(true)
	var crisis_before := Game.black_friday.duplicate(true)
	var seen_before := Game.narrative.seen.duplicate(true)
	var story_pause_before := Game._story_pause
	Game.intro["complete"] = true
	Game.narrative.seen["black_friday"] = true
	Game._story_pause = false
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		for chapter: String in ["opening_gap", "black_friday"]:
			main.navigate(chapter)
			for frame in 3:
				await get_tree().process_frame
			var page: SmaScreen = main._screens[chapter]
			var control: Control = page._focus
			if main._current_screen != chapter or not page._mobile_layout or not is_instance_valid(control) \
					or not control.is_visible_in_tree() or control.size.y < 36.0:
				failures.append("390 px %s chapter %s has no visible touch action" % [locale, chapter])
			_check_mobile_width(page, main.size.x, locale + " " + chapter, failures)
		if failures.is_empty():
			print("MOBILE 390x720 %s: 32/32 screens" % locale)
	main.navigate("dashboard")
	Game.intro = intro_before
	Game.opening_gap = gap_before
	Game.black_friday = crisis_before
	Game.narrative.seen = seen_before
	Game._story_pause = story_pause_before
	Game.save_game(false)
	get_window().size = original_size
	get_window().content_scale_factor = original_scale
	I18n.set_locale(prev_locale)


func _check_mobile_launch(main: SmaMain, failures: Array[String]) -> void:
	var window := get_window()
	var original_size := window.size
	var original_scale := window.content_scale_factor
	var original_locale: String = I18n.locale
	window.content_scale_factor = 1.0
	window.size = Vector2i(390, 720)
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		for frame in 3:
			await get_tree().process_frame
		var overlay: Control = main._start_overlay
		var play := overlay.find_child("StartOpenSetup", true, false) as Button
		if not overlay.is_visible_in_tree() or not main._start_overlay_mobile or play == null \
				or not play.is_visible_in_tree() or play.get_global_rect().end.y > window.size.y:
			failures.append("390 px %s startup does not expose the new career button" % locale)
		_check_mobile_width(overlay, main.size.x, locale + " start menu", failures)
	window.size = original_size
	window.content_scale_factor = original_scale
	I18n.set_locale(original_locale)


func _check_mobile_width(screen: Control, viewport_width: float, label: String, failures: Array[String]) -> void:
	var widest: Control
	var end := viewport_width + 1.0
	for child: Control in screen.find_children("*", "Control", true, false):
		if not child.is_visible_in_tree():
			continue
		var right := child.get_global_rect().end.x
		if right > end:
			end = right
			widest = child
	if widest != null:
		failures.append("390 px overflow on %s: %s reaches x=%.1f, viewport ends at %.1f"
			% [label, str(screen.get_path_to(widest)), end, viewport_width])


func _check_scenario_drill(main: SmaMain, failures: Array[String]) -> void:
	var equity := Game.get_equity()
	var live_second := int(Game.exchange.state["second"])
	main.navigate("drill")
	await get_tree().process_frame
	var screen: SmaDrillScreen = main._screens["drill"]
	screen._start("iv_crush", 1)
	screen._choose("heavy_call")
	Game._advance_live_clock(4.0)
	for index in range(6):
		screen._next()
	if not screen._run["done"] or SmaScenarioDrills.attempts(Game.academy, "iv_crush").is_empty():
		failures.append("training drill did not finish and record its result")
	if not is_equal_approx(Game.get_equity(), equity) or int(Game.exchange.state["second"]) != live_second:
		failures.append("training drill changed career equity or advanced its trading clock")
	main.navigate("academy")
	await get_tree().process_frame
	if not Game.desk_intelligence().any(func(card: Dictionary): return card["tipKey"] == "pixelOffice.reaction.drill"):
		failures.append("returning to the live floor after a drill missed its non-modal recognition")
	var academy_screen: SmaAcademyScreen = main._screens["academy"]
	academy_screen._select_unit("u21")
	academy_screen._open_drill("iv_crush")
	await get_tree().process_frame
	if main._current_screen != "drill" or screen._run.get("id", "") != "iv_crush" \
			or screen._return_screen != "academy":
		failures.append("academy unit drill launcher did not open iv_crush with academy return")
	screen._back()
	screen._back()
	if main._current_screen != "academy":
		failures.append("backing out of academy-launched drill did not return to academy")
	main.navigate("history")
	var lab: SmaHistoryScreen = main._screens["history"]
	if lab._scenario_id.is_empty():
		await lab._start_scenario("2008-crisis")
	var benchmark := Game.history.benchmark_curve(lab._scenario_id, lab._dataset)
	if benchmark["symbol"] != "SMA-MKT" or benchmark["reference"].size() != benchmark["portfolio"].size():
		failures.append("historical equity and SMA-MKT curves did not align")
	Game.history.reset_run(lab._scenario_id, true)
	var shorted := Game.history.trade(lab._scenario_id, lab._dataset,
		{"side": "short", "symbol": lab._selected_symbol, "qty": 1})
	lab._update_all()
	if not shorted.get("ok", false) or not lab._summary_labels["availableCash"].get_parent().visible \
			or not lab._summary_labels["shortCollateral"].get_parent().visible:
		failures.append("historical short did not expose available and locked cash: " + String(shorted.get("error", "display")))
	Game.history.advance_day(lab._scenario_id, lab._dataset, true)
	benchmark = Game.history.benchmark_curve(lab._scenario_id, lab._dataset)
	var dca := Game.history.dca_benchmark_curve(lab._scenario_id, lab._dataset, 12, benchmark)
	var png_path := _test_dir.path_join("history_poster.png")
	if not SmaReportPoster.write_headless_png({"netReturnPct": 0.0, "benchmarkCurve": benchmark, "dcaCurve": dca,
			"dcaAlphaPct": -float(dca["dcaReturnPct"])}, png_path):
		failures.append("historical report could not export a PNG")
	else:
		var poster := Image.load_from_file(png_path)
		if poster == null or poster.get_size() != Vector2i(920, 540):
			failures.append("historical report did not export a valid sized PNG")
		elif not poster.get_pixel(68, 474).is_equal_approx(Color("#f0a1df")):
			failures.append("historical report PNG omitted its DCA footer")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(png_path))


func _check_poster_colors(failures: Array[String]) -> void:
	var previous_scheme := SmaUiTheme.color_scheme
	var previous_theme := SmaUiTheme.mode
	var png_path := _test_dir.path_join("poster_palette.png")
	Game.set_theme("light")
	for scheme: String in ["intl", "cn", "colorblind"]:
		Game.set_color_scheme(scheme)
		var colors: Array = {
			"intl": [Color("#4ade80"), Color("#f87171")],
			"cn": [Color("#f87171"), Color("#4ade80")],
			"colorblind": [Color("#60a5fa"), Color("#fb923c")],
		}[scheme]
		for index in colors.size():
			var expected: Color = colors[index]
			var report := {"netReturnPct": 5.0 if index == 0 else -5.0}
			for history: bool in [false, true]:
				if history:
					report["benchmarkCurve"] = {"portfolio": [1.0, 3.0]}
				if not SmaReportPoster.write_headless_png(report, png_path):
					failures.append("poster color export failed for " + scheme)
					continue
				var image := Image.load_from_file(png_path)
				var column := 56 if history else 52
				var matched := false
				if image != null and not image.is_empty():
					for y in range(124, 476):
						if image.get_pixel(column, y).to_rgba32() == expected.to_rgba32():
							matched = true
							break
				if not matched:
					failures.append("poster PNG used the wrong %s color for %s return %s" % [
						"curve" if history else "bar", scheme, report["netReturnPct"]])
	Game.set_color_scheme(previous_scheme)
	Game.set_theme(previous_theme)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(png_path))


func _check_trade_postmortem(main: SmaMain, failures: Array[String]) -> void:
	if not Game.start_sandbox(100000.0, "integration-postmortem", "normal").get("ok", false):
		failures.append("could not start sandbox for trade review")
		return
	Game.set_paused(true)
	Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 2})
	Game.submit_order({"ticker": "APLA", "side": "sell", "type": "market", "qty": 2})
	main.navigate("portfolio")
	await get_tree().process_frame
	var screen: SmaPortfolioScreen = main._screens["portfolio"]
	var review: Button = screen._fills_box.find_child("TradePostmortem", true, false)
	if review == null:
		failures.append("closed trade has no review button")
	else:
		review.pressed.emit()
		var dialog: SmaPostmortemDialog = screen.get_node_or_null("TradePostmortemDialog")
		if dialog == null or not dialog.visible or dialog._chart.trade_markers.size() != 2:
			failures.append("trade review did not show the opening and closing markers")
		if dialog != null:
			dialog.hide()
			dialog.queue_free()
	main.open_ticker("APLA")
	var trade: SmaTradeScreen = main._screens["trade"]
	trade._on_chart_price_action(105.0, "limit_sell")
	if trade._side != "sell" or trade._order_type != "limit" \
			or not trade._side_buttons["sell"].button_pressed \
			or trade._side_buttons["buy"].button_pressed \
			or not trade._type_buttons["limit"].button_pressed \
			or trade._type_buttons["market"].button_pressed:
		failures.append("chart price action did not sync trade side/type toggle buttons")
	trade._on_side("buy")
	trade._on_type("market")
	trade._on_timeframe("1D")
	trade._compare_toggle.button_pressed = true
	trade._chart._visible = trade._chart.candles.slice(-30)
	var comparison := trade._chart._comparison_points()
	if int(comparison["matched"]) < 2 or trade._compare_toggle.disabled:
		failures.append("trading desk did not align the comparison series with the stock candles")
	main.open_ticker("MKT")
	if not trade._compare_toggle.disabled or not trade._chart.comparison_closes.is_empty():
		failures.append("trading desk compared MKT with itself")
	main.navigate("replay")
	var replay: SmaReplayScreen = main._screens["replay"]
	replay._latest()
	var card := replay.find_child("ReplayTrades", true, false)
	var links := [] if card == null else card.find_children("*", "Button", true, false)
	if links.size() < 3:
		failures.append("timeline replay did not show both fills and their closed FIFO lot")
	else:
		links[-1].pressed.emit()
		if main._current_screen != "trade" or Game.selected_ticker != "APLA" or trade._chart.timeframe != "1D":
			failures.append("timeline replay did not open the stock's daily trading chart")
		trade._chart._visible = trade._chart.candles.slice(-20)
		var future_marker := {"day": Game.get_day() + 1, "action": "closeLong"}
		if trade._chart._bar_index_for_trade(future_marker, 0) >= 0:
			failures.append("a future fill was projected onto the last candle of the replay window")
	Game.exit_sandbox()


func _check_risk_lab(main: SmaMain, failures: Array[String]) -> void:
	main.navigate("portfolio")
	var screen: SmaPortfolioScreen = main._screens["portfolio"]
	screen._equity_tabs["benchmark"].pressed.emit()
	if screen._equity_chart.format_mode != "pct" or screen._equity_chart.overlay_values.size() < 2:
		failures.append("portfolio MKT tab did not show a normalized overlay")
	screen._equity_tabs["drawdown"].pressed.emit()
	if not screen._equity_chart.zero_line or not screen._equity_chart.overlay_values.is_empty():
		failures.append("portfolio drawdown tab did not show the zero baseline")
	screen._equity_tabs["equity"].pressed.emit()
	if screen._equity_chart.zero_line or screen._equity_chart.format_mode != "money":
		failures.append("portfolio equity tab did not restore monetary navigation")
	var equity := Game.get_equity()
	for preset in SmaRiskLab.PRESETS:
		screen._stress_presets[preset].pressed.emit()
		for key in screen._stress_controls:
			if screen._stress_controls[key][0].value != SmaRiskLab.PRESETS[preset].get(key, 0.0):
				failures.append("stress preset did not apply its shocks: %s" % preset)
	if screen._stress_result.text.is_empty() or not is_equal_approx(Game.get_equity(), equity):
		failures.append("stress test omitted the estimate or changed the live account")
	screen._open_hedge_desk("options")
	await get_tree().process_frame
	var options_screen: SmaOptionsScreen = main._screens["options"]
	if main._current_screen != "options" or options_screen._ticker != "MKT" \
			or options_screen._chain.get("ticker", "") != "MKT":
		failures.append("portfolio options hedge shortcut did not select MKT")
	if options_screen._payoff_chart == null or options_screen._payoff_chart._data.get("spots", []).size() < 20:
		failures.append("options screen did not populate the live payoff diagram")
	else:
		options_screen._preview_strategy_payoff("bullCallSpread")
		if options_screen._preview_strategy != "bullCallSpread" \
				or not options_screen._payoff_reset_btn.visible:
			failures.append("options strategy payoff preview did not activate")
		options_screen._payoff_reset_btn.pressed.emit()
		if options_screen._preview_strategy != "" or options_screen._payoff_reset_btn.visible:
			failures.append("options payoff reset did not return to single leg")
	screen._open_hedge_desk("futures")
	await get_tree().process_frame
	var futures_screen: SmaFuturesScreen = main._screens["futures"]
	if main._current_screen != "futures" or futures_screen._ticker != "MKT" \
			or futures_screen._chain.get("ticker", "") != "MKT":
		failures.append("portfolio futures hedge shortcut did not select MKT")
	main.navigate("portfolio")


func _check_market_treemap(main: SmaMain, failures: Array[String]) -> void:
	Game.set_paused(true)
	main.navigate("market")
	var screen: SmaMarketScreen = main._screens["market"]
	screen._sector_view_button.pressed.emit()
	if screen._treemap.visible or not screen._sector_grid.visible:
		failures.append("market did not switch to the sector overview")
	screen._tree_view_button.pressed.emit()
	await get_tree().process_frame
	var tree := screen._treemap
	var company: Dictionary = Game.exchange.state["companies"]["APLA"]
	var original := float(company["last"])
	company["last"] = original * 1.02
	screen._next_treemap_update = 0
	Game.tick.emit()
	var rows: Array = tree._tree.get("stocks", [])
	var apple := {}
	for row: Dictionary in rows:
		if row["ticker"] == "APLA":
			apple = row
	company["last"] = original
	if not tree.visible or screen._sector_grid.visible or tree != screen._treemap \
			or rows.size() != 100 or not is_equal_approx(float(apple.get("last", 0.0)), original * 1.02):
		failures.append("market treemap did not refresh 100 stock tiles in place")
		return
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.position = Rect2(apple["rect"]).get_center()
	click.button_index = MOUSE_BUTTON_RIGHT
	tree._gui_input(click)
	if screen._sector_values[screen._sector_filter.selected] != apple["sector"]:
		failures.append("right clicking a stock tile did not filter its sector")
	click.button_index = MOUSE_BUTTON_LEFT
	tree._gui_input(click)
	if main._current_screen != "trade" or Game.selected_ticker != "APLA":
		failures.append("stock tile did not open its trading desk")


func _check_guided_nav(main: SmaMain, failures: Array[String]) -> void:
	var visible_pages: Array = []
	for id in main._nav_buttons:
		var button: Button = main._nav_buttons[id]
		if button.visible and button.get_parent().visible:
			visible_pages.append(id)
	visible_pages.sort()
	var core := SmaMain.CORE_NAV.duplicate()
	core.sort()
	if Game.settings.get("navMode") != "guided" or visible_pages != core \
			or main._nav_menu.get_popup().item_count != core.size() + 4:
		failures.append("new careers did not use the same guided navigation in the sidebar and menu")
	main._nav_mode_button.pressed.emit()
	if Game.settings.get("navMode") != "full" \
			or main._nav_menu_entries.size() != main._nav_buttons.size() \
			or not main._nav_buttons["quant"].visible:
		failures.append("the sidebar switch did not reveal the full terminal")
	if main._nav_buttons.has("boundaries") or main._nav_buttons.has("roadmap"):
		failures.append("reference pages still occupy sidebar rows")
	for id in ["boundaries", "roadmap"]:
		main.navigate(id)
		if main._current_screen != id:
			failures.append("reference page was not directly accessible: %s" % id)
	main._nav_mode_button.pressed.emit()
	main.navigate("dashboard")


func _check_opening_desk_career(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("opening_desk.json")
	main._start_new_game()
	await _walk_opening_dialogue(main)
	var dashboard: SmaDashboardScreen = main._screens["dashboard"]
	var start_order := dashboard.find_child("OpeningDeskTrade", true, false) as Button
	if start_order == null or not start_order.is_visible_in_tree():
		failures.append("opening market opportunity did not offer a usable trade ticket")
		return
	start_order.pressed.emit()
	var ticket: SmaTradeScreen = main._screens["trade"]
	ticket._qty.value = 10
	ticket._submit_button.pressed.emit()
	await _walk_opening_dialogue(main)
	if Game.get_position_qty("APLA") != 10 or not Game.intro["plan"].is_empty():
		failures.append("opening order did not fill through the ticket without a plan")
		return
	ticket._intro_review.pressed.emit()
	if not await _advance_opening_desk(main, failures):
		return
	if not Game.opening_gap_unlocked() or Game.intro["complete"]:
		failures.append("an unread first-trade review prevented access to Opening Gap")
		return
	main.navigate("opening_gap")
	if not Game.load_game() or not Game.opening_gap_unlocked() or Game.opening_gap.is_empty():
		failures.append("save with a started Opening Gap and unread review did not reload")
		return
	dashboard = main._screens["dashboard"]
	var adjust := dashboard.find_child("OpeningDeskTrade", true, false) as Button
	adjust.pressed.emit()
	ticket = main._screens["trade"]
	ticket._side_buttons["sell"].pressed.emit()
	ticket._qty.value = 4
	ticket._submit_button.pressed.emit()
	if Game.get_position_qty("APLA") != 6:
		failures.append("the opening preview ticket did not allow reducing exposure")
		return
	ticket._intro_review.pressed.emit()
	if not await _advance_opening_desk(main, failures):
		return
	var event := Game.opening_preview_result()
	var marked_shares := int(Game.intro.get("openingPreviewShares", 0))
	var pnl := (float(event.get("priceAfter", 0.0)) - float(event.get("priceBefore", 0.0))) * 6.0
	var result := dashboard.find_child("OpeningPreviewPnl", true, false) as Label
	if event.is_empty() or is_zero_approx(pnl) or marked_shares != 6 or result == null \
			or not result.text.contains(SmaFormat.signed_money(pnl)):
		failures.append("market preview did not show the actual repricing of the remaining shares")
		return
	if not Game.load_game():
		failures.append("could not reload the career after the market preview")
		return
	var restored := Game.opening_preview_result()
	if int(restored.get("id", -1)) != int(event["id"]) \
			or float(restored.get("priceBefore", 0.0)) != float(event["priceBefore"]) \
			or float(restored.get("priceAfter", 0.0)) != float(event["priceAfter"]) \
			or int(Game.intro.get("openingPreviewShares", 0)) != 6:
		failures.append("market preview and overnight exposure did not survive reload")
		return
	while Game.get_day() < Game.FIRST_MANDATE_DAY:
		if not await _advance_opening_desk(main, failures):
			return
	dashboard = main._screens["dashboard"]
	var invite := dashboard.find_child("OpeningMandateInvite", true, false)
	if invite == null or not invite.is_visible_in_tree() or Game.is_fund_active():
		failures.append("Day 05 did not show the client offer independently of the fund")
	var original_locale: String = I18n.locale
	var original_size := get_window().size
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		get_window().size = Vector2i(390, 720)
		for frame in 3:
			await get_tree().process_frame
		_check_mobile_width(main._screens["dashboard"], main.size.x, locale + " opening mandate", failures)
	get_window().size = original_size
	I18n.set_locale(original_locale)
	await get_tree().process_frame
	var legacy := SmaSaveService.read(Game.save_path)
	legacy["exchange"].erase("openingPreview")
	legacy["intro"].erase("openingPreviewShares")
	legacy["openingGap"] = {}
	var loaded := Game._decode_save(legacy)
	if loaded.is_empty() or loaded["exchange"].state.get("openingPreview", true):
		failures.append("old careers should load without an unscheduled opening preview")
	var next := main._screens["dashboard"].find_child("OpeningMandateNext", true, false) as Button
	if next == null:
		failures.append("opening mandate did not link to the career requirements")
		return
	next.pressed.emit()
	if main._current_screen != "career" or Game.is_fund_active():
		failures.append("opening mandate did not lead to the career screen")
	main.navigate("dashboard")
	if not await _advance_opening_desk(main, failures):
		return
	var objective := Game.current_objective()
	if objective["act"] != 2 or objective["target"] != "career":
		failures.append("the first five sessions did not hand off to the career objective")
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	main.navigate("dashboard")
	next = main._screens["dashboard"].find_child("OpeningMandateNext", true, false) as Button
	if next == null:
		failures.append("the mandate disappeared before a fund was founded")
		return
	next.pressed.emit()
	if main._current_screen != "fund" or Game.current_objective()["target"] != "fund":
		failures.append("the mandate did not lead to the fund setup once eligible")
	if not Game.create_fund({"name": "Opening Desk Test"}).get("ok", false):
		failures.append("could not found a fund from the mandate's career path")
		return
	await _walk_opening_dialogue(main)
	main.navigate("dashboard")
	if Game.opening_mandate_available() \
			or main._screens["dashboard"].find_child("OpeningMandateInvite", true, false) != null \
			or Game.current_objective()["target"] != "black_friday":
		failures.append("the opening invitation or goal displaced the active fund's crisis objective")


func _check_opening_preview_without_trade(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("opening_desk_cash.json")
	main._start_new_game()
	await _walk_opening_dialogue(main)
	var original_size := get_window().size
	var original_locale: String = I18n.locale
	for locale: String in ["zh_CN", "en"]:
		get_window().size = Vector2i(390, 720)
		I18n.set_locale(locale)
		await get_tree().process_frame
		_check_mobile_width(main._topbar, main.size.x, locale + " event jump toolbar", failures)
	get_window().size = original_size
	I18n.set_locale(original_locale)
	var company: Dictionary = Game.exchange.state["companies"]["APLA"]
	var original_price := float(company["last"])
	var alert := Game.add_price_alert("APLA", "above", original_price * 1.02)
	if not alert.get("ok", false):
		failures.append("could not set up a price alert for event jump")
		return
	company["last"] = original_price * 1.15
	if not await _jump_using_topbar(main, failures):
		return
	var alert_stop: Dictionary = Game.last_close_recap.get("jump", {})
	if Game.get_day() != 0 or alert_stop.get("stopReasonKey") != "jump.reason.priceAlert" \
			or alert_stop.get("stopParams", {}).get("ticker") != "APLA":
		failures.append("event jump did not stop intraday at the price alert")
	company["last"] = original_price
	Game.exchange.state["quotes"].erase("APLA")
	var jump := main._topbar.find_child("JumpToEvent", true, false) as Button
	jump.pressed.emit()
	var cancel := main._ff_overlay.find_child("JumpCancel", true, false) as Button
	cancel.pressed.emit()
	if Game.is_fast_forwarding() or Game.last_close_recap["jump"]["stopReasonKey"] != "jump.reason.cancelled":
		failures.append("cancel did not finish an in-progress event jump")
	while Game.get_day() < SmaEarnings.OPENING_PREVIEW_DAY:
		var before := Game.get_day()
		if not await _jump_using_topbar(main, failures):
			return
		if Game.get_day() <= before or Game.get_day() > SmaEarnings.OPENING_PREVIEW_DAY:
			failures.append("event jump passed the opening preview or failed to advance")
			return
		await _walk_opening_dialogue(main)
	var preview_stop: Dictionary = Game.last_close_recap.get("jump", {})
	if preview_stop.get("stopReasonKey") not in ["jump.reason.openingPreview", "jump.reason.story"] \
			or main._screens["dashboard"].find_child("JumpResult", true, false) == null:
		failures.append("the trading floor did not recap why the jump stopped at the preview")
	var saved := SmaSaveService.read(Game.save_path)
	saved["settings"].erase("ffStopDailyMovePct")
	saved["lastCloseRecap"].erase("jump")
	if Game._decode_save(saved).is_empty():
		failures.append("old saves without jump fields stopped loading")
	saved["settings"]["ffStopDailyMovePct"] = "3.0"
	if not Game._decode_save(saved).is_empty():
		failures.append("save codec accepted a text-only jump threshold")
	var result := main._screens["dashboard"].find_child("OpeningPreviewPnl", true, false) as Label
	if Game.get_trade_count() != 0 or not Game.intro["receipt"].is_empty() \
			or Game.opening_preview_result().is_empty() or Game.intro["openingPreviewShares"] != 0 \
			or result == null or result.text != I18n.t("desk.resultFlat"):
		failures.append("waiting in cash did not reach the preview with zero position impact")


func _check_opening_mandate_live_and_dashboard(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("opening_mandate_live.json")
	main._start_new_game()
	await _walk_opening_dialogue(main)
	var gu := SmaRivals.gu_yan_snapshot(Game.exchange.state, Game.START_CASH)
	if not gu["holdings"].has("APLA"):
		failures.append("Gu Yan's displayed holdings did not include APLA in opening desk career")
		return
	while Game.get_day() < Game.FIRST_MANDATE_DAY:
		if not await _advance_opening_desk(main, failures):
			return
	var dashboard: SmaDashboardScreen = main._screens["dashboard"]
	if dashboard.find_child("DashboardActionInbox", true, false) == null:
		failures.append("dashboard did not render DashboardActionInbox on Day 05")
	var day5_mkt_evt := Game.active_market_event()
	if not day5_mkt_evt.is_empty() and String(day5_mkt_evt.get("kind", "")) in ["ipo", "earnings_call"]:
		failures.append("modern career should not spawn legacy duplicate IPO or earnings_call market events")
	var dep := Game.deploy_quant_bot("APLA", "ma_cross", 10000.0, 6.0)
	if bool(dep.get("ok", false)):
		dashboard.refresh("bot")
		if dashboard.find_child("DashboardBotChip", true, false) == null:
			failures.append("dashboard header did not display active quant bot chip")
		Game.remove_quant_bot(int(dep["bot"]["id"]))
		dashboard.refresh("bot")
	var personal_cash_before := float(Game.exchange.state["account"]["cash"])
	var accept := dashboard.find_child("OpeningMandateAccept", true, false) as Button
	if accept == null or not accept.is_visible_in_tree():
		failures.append("Day 05 mandate card did not offer a sign button")
		return
	accept.pressed.emit()
	await get_tree().process_frame
	if not Game.is_mandate_active() or Game.is_fund_active():
		failures.append("signing Mr. Wang's mandate did not start an independent active mandate")
		return
	var buy_res := Game.mandate_buy("APLA", 25)
	if not bool(buy_res.get("ok", false)):
		failures.append("could not buy APLA inside Mr. Wang's mandate account")
		return
	if not is_equal_approx(float(Game.exchange.state["account"]["cash"]), personal_cash_before):
		failures.append("buying inside Mr. Wang's mandate mutated personal account cash")
	dashboard.refresh("mandate")
	var original_locale: String = I18n.locale
	var original_size := get_window().size
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		get_window().size = Vector2i(390, 720)
		for frame in 3:
			await get_tree().process_frame
		_check_mobile_width(main._screens["dashboard"], main.size.x, locale + " active mandate", failures)
		main.navigate("fund")
		for frame in 2:
			await get_tree().process_frame
		_check_mobile_width(main._screens["fund"], main.size.x, locale + " fund screen mandate", failures)
		main.navigate("dashboard")
	get_window().size = original_size
	I18n.set_locale(original_locale)
	await get_tree().process_frame
	if not Game.load_game() or not Game.is_mandate_active() \
			or int(Game.mandate["positions"].get("APLA", {}).get("qty", 0)) != 25:
		failures.append("active mandate holdings did not survive save/reload")
	var bad_save := SmaSaveService.read(Game.save_path)
	bad_save["mandate"] = {"status": "invalid_state"}
	if not Game._decode_save(bad_save).is_empty():
		failures.append("save codec accepted an invalid mandate status")
	var active_save := SmaSaveService.read(Game.save_path)
	Game.mandate["endDay"] = Game.get_day() + 1
	Game.exchange.state["second"] = SmaExchange.SESSION_SECONDS - 1
	if not await _jump_using_topbar(main, failures):
		return
	if Game.mandate.get("status") != "completed" \
			or Game.last_close_recap.get("jump", {}).get("stopReasonKey") != "jump.reason.mandateComplete":
		failures.append("event jump did not stop on mandate maturity")
	Game._apply_loaded_save(Game._decode_save(active_save))
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	if not Game.create_fund({"name": "Graduated Desk Fund"}).get("ok", false):
		failures.append("could not found formal fund while seed mandate was active")
		return
	await _walk_opening_dialogue(main)
	if Game.is_mandate_active() or String(Game.mandate.get("status", "")) != "graduated":
		failures.append("founding a formal fund did not graduate the active seed mandate")
	await _check_option_a_waves_headlines_and_roster(main, failures)


func _check_option_a_waves_headlines_and_roster(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("option_a_juice.json")
	main._start_new_game()
	await _walk_opening_dialogue(main)
	main.navigate("trade")
	await get_tree().process_frame
	var trade_scr: SmaTradeScreen = main._screens["trade"]
	if trade_scr._timeframe != "1D" or trade_scr._chart.candles.size() < 20:
		failures.append("Day 01 trade desk did not open with populated 1D historical candles")
	main.navigate("dashboard")
	await get_tree().process_frame
	if main._screens["dashboard"].find_child("DashboardThemeWave", true, false) == null:
		failures.append("dashboard did not render active market theme wave card")
	main.navigate("market")
	await get_tree().process_frame
	var mwave := main._screens["market"].find_child("MarketThemeWave", true, false) as Label
	if mwave == null or not mwave.visible or mwave.text.is_empty():
		failures.append("market screen did not render active theme wave strip")
	Game.set_paused(false)
	Game.push_headline("headline.kicker.flash", "headline.rivalMargin.title",
		"headline.rivalMargin.body", "crisis", "-24.5%", "dashboard", {"ret": "-24.5%"})
	await get_tree().process_frame
	await get_tree().process_frame
	if main._headline_banner == null or not main._headline_banner.visible or Game.paused:
		failures.append("newspaper headline banner failed to appear non-blockingly")
	elif main._headline_banner.size.y > 260.0:
		failures.append("newspaper headline banner stretched vertically too tall: %.1fpx" % main._headline_banner.size.y)
	var close_btn := main._headline_banner.find_child("HeadlineCloseBtn", true, false) as Button
	close_btn.pressed.emit()
	if main._headline_banner.visible:
		failures.append("newspaper headline banner did not dismiss cleanly")
	Game.set_paused(true)
	Game.mandate["clientId"] = SmaMandate.CLIENT_ID
	Game.mandate["status"] = "completed"
	Game.mandate["completedClients"] = [SmaMandate.CLIENT_ID]
	Game.career["rank"] = 4
	main.navigate("fund")
	await get_tree().process_frame
	var roster: Node = main._screens["fund"].find_child("MandateRoster", true, false)
	if roster == null or main._screens["fund"].find_child("MandateSign_zhao_tech", true, false) == null \
			or main._screens["fund"].find_child("MandateSign_fang_endow", true, false) == null:
		failures.append("fund screen did not display expanded Rank 4 multi-client mandate roster")
		return
	var orig_locale: String = I18n.locale
	var orig_size := get_window().size
	var orig_scale := get_window().content_scale_factor
	var orig_day := int(Game.exchange.state["dayIndex"])
	get_window().content_scale_factor = 1.0
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		get_window().size = Vector2i(390, 720)
		main.navigate("fund")
		for _f in 3:
			await get_tree().process_frame
		_check_mobile_width(main._screens["fund"], main.size.x, locale + " mandate roster", failures)
		for wave_idx in SmaMarketThemes.WAVES.size():
			Game.exchange.state["dayIndex"] = wave_idx * SmaMarketThemes.DURATION
			main.navigate("dashboard")
			for _f in 2:
				await get_tree().process_frame
			var wid := String(Game.active_market_theme().get("id", ""))
			_check_mobile_width(main._screens["dashboard"], main.size.x,
				"%s dashboard wave (%s)" % [locale, wid], failures)
		Game.exchange.state["dayIndex"] = orig_day
		main.navigate("market")
		for _f in 2:
			await get_tree().process_frame
		_check_mobile_width(main._screens["market"], main.size.x, locale + " market wave", failures)
		main.navigate("fund")
	Game.exchange.state["dayIndex"] = orig_day
	get_window().size = orig_size
	get_window().content_scale_factor = orig_scale
	I18n.set_locale(orig_locale)
	await get_tree().process_frame
	# Rare tender roster check before signing zhao_tech
	var rare_list: Array[Dictionary] = Game.available_rare_tenders()
	if rare_list.is_empty() or main._screens["fund"].find_child("RareTenderRoster", true, false) == null:
		failures.append("fund screen did not render rotating RareTenderRoster card")
	else:
		var sample_tid := String(rare_list[0]["id"])
		if not Game.accept_client_mandate(sample_tid).get("ok", false):
			failures.append("could not sign rare institutional tender %s" % sample_tid)
		else:
			if not Game.save_game(false) or not Game.load_game() \
					or String(Game.mandate.get("clientId", "")) != sample_tid:
				failures.append("rare institutional tender %s failed save/load round-trip" % sample_tid)
			# Restore pre-tender completed state so zhao_tech test proceeds cleanly
			Game.mandate = SmaMandate.create_state()
			Game.mandate["clientId"] = SmaMandate.CLIENT_ID
			Game.mandate["status"] = "completed"
			Game.mandate["completedClients"] = [SmaMandate.CLIENT_ID]
			Game.opening_mandate_record = {}
	var signed_sounds: Array[String] = []
	var sound_cb := func(s: String): signed_sounds.append(s)
	Game.sound_requested.connect(sound_cb)
	if not Game.accept_client_mandate("zhao_tech").get("ok", false) \
			or String(Game.mandate.get("clientId", "")) != "zhao_tech":
		failures.append("could not sign Zhao Tech client mandate from expanded roster")
	else:
		if not signed_sounds.has("mandate_sign"):
			failures.append("signing client mandate did not emit mandate_sign sound cue")
		if not Game.save_game(false) or not Game.load_game() \
				or String(Game.mandate.get("clientId", "")) != "zhao_tech":
			failures.append("post-Wang Zhao Tech mandate failed save/load round-trip")
	# Option B: prestige office perk attribution badges & post-fund boardroom events
	Game.office["owned"] = ["espresso_bar", "bloomberg_rig", "server_rack", "vip_lounge",
		"bull_statue", "macro_globe", "private_vault", "quant_cluster", "skyline_penthouse"]
	Game._sync_office_financial_perks()
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	if not Game.create_fund({"name": "Option B Alpha Fund"}).get("ok", false):
		failures.append("could not create formal fund for Option B boardroom verification")
		Game.sound_requested.disconnect(sound_cb)
		return
	await _walk_opening_dialogue(main)
	SmaFundEvents.spawn_specific(Game.fund, "lp_roadshow", Game.get_day())
	main.navigate("fund")
	await get_tree().process_frame
	if main._screens["fund"].find_child("FundPerkStrip", true, false) == null:
		failures.append("active fund screen did not render FundPerkStrip attribution bar")
	if main._screens["fund"].find_child("FundBoardroomEvent", true, false) == null:
		failures.append("active fund screen did not render live FundBoardroomEvent card")
	# Active specialist skills check on formal fund
	Game.fund["companyCash"] = 25000.0
	Game.fund_hire("research")
	Game.fund_hire("macro")
	main._screens["fund"].refresh("hire")
	await get_tree().process_frame
	if main._screens["fund"].find_child("StaffSkillDeck", true, false) == null:
		failures.append("fund screen did not render StaffSkillDeck for hired specialists")
	else:
		var cast_btn := main._screens["fund"].find_child("StaffSkillBtn_macro", true, false) as Button
		if cast_btn == null or cast_btn.disabled:
			failures.append("StaffSkillBtn_macro should be ready immediately after hiring")
		else:
			signed_sounds.clear()
			cast_btn.pressed.emit()
			await get_tree().process_frame
			if not signed_sounds.has("skill_cast") or Game.staff_skill_intel("macro").is_empty():
				failures.append("macro wave_forecast skill did not populate intel or emit skill_cast sound")
	# Desk character bonds & playable side-story check
	main.navigate("story")
	await get_tree().process_frame
	if main._screens["story"].find_child("DeskBondsPanel", true, false) == null:
		failures.append("story screen did not render DeskBondsPanel")
	else:
		var talk_btn := main._screens["story"].find_child("BondTalk_gu_yan", true, false) as Button
		signed_sounds.clear()
		if talk_btn == null or talk_btn.disabled:
			failures.append("BondTalk_gu_yan should be enabled initially")
		else:
			talk_btn.pressed.emit()
			await get_tree().process_frame
			if not signed_sounds.has("bond_chime") \
					or SmaDeskBonds.affinity(Game.career["bonds"], "gu_yan") < SmaDeskBonds.TALK_GAIN:
				failures.append("talking to Gu Yan did not raise affinity or emit bond_chime")
		SmaDeskBonds.add_affinity(Game.career["bonds"], "gu_yan", 20)
		var launch_res := Game.launch_bond_story("gu_yan")
		if not bool(launch_res.get("ok", false)) or not Game.narrative.is_active():
			failures.append("failed to launch playable Gu Yan bond side story")
		else:
			await _walk_opening_dialogue(main)
			if not SmaDeskBonds.is_story_completed(Game.career["bonds"], "gu_yan"):
				failures.append("completing Gu Yan side story did not record completedStories")
	main.navigate("fund")
	await get_tree().process_frame
	Game.academy["units"]["u16"]["completed"] = true
	main.navigate("quant")
	await get_tree().process_frame
	if main._screens["quant"].find_child("QuantBotSlotSources", true, false) == null:
		failures.append("quant screen did not render QuantBotSlotSources attribution line")
	main.navigate("career")
	main._screens["career"]._active_tab = "tasks"
	main._screens["career"].refresh("tab")
	await get_tree().process_frame
	if main._screens["career"].find_child("CareerResearchBonus", true, false) == null:
		failures.append("career screen did not render CareerResearchBonus attribution pill")
	main.navigate("dashboard")
	await get_tree().process_frame
	if main._screens["dashboard"].find_child("DashboardBoardroomEvent", true, false) == null:
		failures.append("dashboard did not render active DashboardBoardroomEvent card")
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		get_window().size = Vector2i(390, 720)
		for screen_key: String in ["fund", "dashboard", "quant", "career"]:
			main.navigate(screen_key)
			for _f in 2:
				await get_tree().process_frame
			_check_mobile_width(main._screens[screen_key], main.size.x,
				"%s option_b %s" % [locale, screen_key], failures)
	get_window().size = orig_size
	I18n.set_locale(orig_locale)
	main.navigate("fund")
	await get_tree().process_frame
	signed_sounds.clear()
	var br_btn := main._screens["fund"].find_child("BoardroomChoice_lp_roadshow_data_letter", true, false) as Button
	if br_btn == null:
		failures.append("missing BoardroomChoice_lp_roadshow_data_letter button")
	else:
		br_btn.pressed.emit()
		await get_tree().process_frame
		if not Game.active_fund_event().is_empty():
			failures.append("resolving boardroom event did not clear active event")
		if int(Game.fund.get("boardroom", {}).get("resolvedCount", 0)) != 1:
			failures.append("resolving boardroom event did not increment resolvedCount")
		if not signed_sounds.has("fund_event_win"):
			failures.append("resolving positive boardroom event did not emit fund_event_win sound cue")
		if not Game.save_game(false) or not Game.load_game() \
				or int(Game.fund.get("boardroom", {}).get("resolvedCount", 0)) != 1:
			failures.append("boardroom resolvedCount did not survive save/load")
	# Endgame: seasonal fund awards, multi-ending codex, poster badge, and NG+ legacy archive
	var award_day := int(Game.fund.get("createdDay", 0)) + SmaEndgame.AWARD_INTERVAL
	Game.exchange.state["dayIndex"] = award_day
	var s1_award := SmaEndgame.evaluate_season_award(Game.fund, Game.wallet,
		{"nav": 1200000.0, "totalReturn": 14.0, "drawdown": 2.5}, Game.fund_leaderboard(), award_day)
	if s1_award.is_empty() or SmaEndgame.total_fund_trophies(Game.fund) < 1:
		failures.append("seasonal fund award failed to award trophy")
	if not Game.save_game(false) or not Game.load_game() or Game.fund_awards().size() != 1:
		failures.append("seasonal fund award did not survive save/load")
	main.navigate("fund")
	await get_tree().process_frame
	if main._screens["fund"].find_child("FundAwardsCabinet", true, false) == null:
		failures.append("fund screen did not render FundAwardsCabinet")
	var poster: SmaReportPoster = main.open_poster()
	await get_tree().process_frame
	if poster.find_child("PosterEndingLine", true, false) == null:
		failures.append("report poster did not display multi-ending title line")
	poster._close()
	Game.legacy_path = _test_dir.path_join("legacy.json")
	Game.legacy = SmaEndgame.create_legacy()
	main.navigate("career")
	main._screens["career"]._active_tab = "legacy"
	main._screens["career"].refresh("tab")
	await get_tree().process_frame
	if main._screens["career"].find_child("CareerEndingPreview", true, false) == null \
			or main._screens["career"].find_child("EndingCodexGrid", true, false) == null \
			or main._screens["career"].find_child("LegacyHallOfFame", true, false) == null:
		failures.append("career legacy tab failed to render ending preview, codex, or Hall of Fame")
	var arch_btn := main._screens["career"].find_child("ArchiveEndingBtn", true, false) as Button
	if arch_btn == null or arch_btn.disabled:
		failures.append("ArchiveEndingBtn should be enabled once formal fund is active")
	else:
		arch_btn.pressed.emit()
		await get_tree().process_frame
		Game.load_legacy()
		if int(Game.legacy.get("cycle", 0)) != 1 or (Game.legacy.get("unlockedEndings", []) as Array).is_empty():
			failures.append("archiving career ending did not persist to legacy.json")
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		get_window().size = Vector2i(390, 720)
		main.navigate("career")
		main._screens["career"]._active_tab = "legacy"
		main._screens["career"].refresh("tab")
		for _f in 2:
			await get_tree().process_frame
		_check_mobile_width(main._screens["career"], main.size.x, locale + " career legacy", failures)
		main.navigate("fund")
		for _f in 2:
			await get_tree().process_frame
		_check_mobile_width(main._screens["fund"], main.size.x, locale + " fund awards", failures)
		main.navigate("story")
		for _f in 2:
			await get_tree().process_frame
		_check_mobile_width(main._screens["story"], main.size.x, locale + " story bonds", failures)
	get_window().size = orig_size
	I18n.set_locale(orig_locale)
	await get_tree().process_frame
	Game.new_game_preset("crisis_gauntlet")
	await _walk_opening_dialogue(main)
	if not is_equal_approx(float(Game.exchange.state["account"]["initialCash"]), 80000.0) \
			or not is_equal_approx(Game.exchange.fee_bps, 1.5) \
			or int(Game.career.get("ngCycle", 0)) != 1 \
			or float(Game.wallet["cash"]) <= SmaWallet.STARTING_CASH:
		failures.append("NG+ crisis_gauntlet preset did not apply pure $80k cash, 1.5 bps fee, cycle, and legacy wallet grant")
	Game.legacy_path = ""
	Game.legacy = SmaEndgame.create_legacy()
	Game.sound_requested.disconnect(sound_cb)
	await _check_mindset_hedge_and_visitors(main, failures)


func _check_mindset_hedge_and_visitors(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("bcd_pack.json")
	Game.new_game("bcd-test-seed")
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	var bcd_sounds: Array[String] = []
	var bcd_cb := func(sk: String): bcd_sounds.append(sk)
	Game.sound_requested.connect(bcd_cb)

	# 1. B: Mindset system on Dashboard & Trade ticket + recovery action + save/load
	var mst := SmaMindset.ensure_state(Game.career)
	mst["composure"] = 24.0
	mst["intensity"] = 66.0
	mst["state"] = "tilted"
	mst["lossStreak"] = 3
	main.navigate("dashboard")
	await get_tree().process_frame
	if main._screens["dashboard"].find_child("DashboardMindsetCard", true, false) == null:
		failures.append("dashboard did not render DashboardMindsetCard")
	main.navigate("trade")
	await get_tree().process_frame
	var tscr: SmaTradeScreen = main._screens["trade"]
	if tscr.find_child("TradeMindsetStrip", true, false) == null or not tscr._mindset_warn_label.visible:
		failures.append("trade screen did not show TradeMindsetStrip tilted warning")
	var b_res := Game.apply_mindset_action("breath")
	if not bool(b_res.get("ok", false)) or not bcd_sounds.has("mindset_calm"):
		failures.append("mindset breath recovery did not succeed or emit mindset_calm SFX")

	# 2. C: Formal Fund Hedge Desk (Beta-neutral MKT hedge, atomic pair trade, special situation)
	Game.career["rank"] = 5
	Game.wallet["cash"] = 5000.0
	var f_create := Game.create_fund({
		"name": "Farview Hedge Desk", "strategy": "quant", "riskProfile": "balanced",
		"aum": 1000000.0, "managementRate": 0.02, "performanceRate": 0.20,
		"benchmarkId": "mkt", "hurdleRate": 0.0, "leverageEnabled": true, "taxProfileId": "none",
	})
	if not bool(f_create.get("ok", false)):
		failures.append("could not create leveraged fund for hedge desk test")
		Game.sound_requested.disconnect(bcd_cb)
		return
	Game.fund["companyCash"] = 12000.0
	Game.fund_buy("APLA", 1000)
	var pair_res := Game.execute_fund_pair("NVDO", "INTL", 25000.0)
	if not bool(pair_res.get("ok", false)) or not bcd_sounds.has("hedge_exec"):
		failures.append("atomic fund pair trade failed or missed hedge_exec SFX")
	var exp_pre := Game.fund_exposure_summary()
	var beta_res := Game.execute_fund_beta_hedge()
	if not bool(beta_res.get("ok", false)) or absf(float(beta_res["betaAfter"])) >= absf(float(exp_pre["portfolioBeta"])):
		failures.append("one-click Beta-neutral MKT hedge did not reduce absolute Beta")
	Game.fund["hedgeOps"]["activeSpecial"] = {
		"id": "short_raid", "ticker": "NVDO",
		"spawnDay": Game.get_day(), "expiresDay": Game.get_day() + 4,
	}

	# 3. D: Random Floor Visitor + Interactive Desk Cat ("橘宝") + banner hotspots
	SmaVisitors.ensure_state(Game.office)["active"] = {
		"id": "barista", "spawnDay": Game.get_day(), "expiresDay": Game.get_day() + 1, "ticker": "NVDO",
	}
	if main._office_banner != null:
		var ob: SmaPixelOfficeBanner = main._office_banner
		var old_ob_size := ob.size
		ob.size = Vector2(1180, 118)
		var win_x := ob._win_x_grid()
		if String(ob._hit_test(Vector2(210, 80)).get("zone", "")) != "coffee":
			failures.append("adding desk cat / guest broke existing coffee hotspot at (210, 80)")
		if String(ob._hit_test(Vector2(float((win_x + 22) * 2), 90.0)).get("zone", "")) != "pet":
			failures.append("pixel office banner did not hit-test desk cat pet zone")
		if String(ob._hit_test(Vector2(float((win_x + 106) * 2), 80.0)).get("zone", "")) != "guest":
			failures.append("pixel office banner did not hit-test active floor visitor guest zone")
		ob.size = old_ob_size

	# Bilingual 390x720 mobile overflow audit with ALL new cards simultaneously visible!
	var prev_loc: String = I18n.locale
	var prev_size := get_window().size
	var prev_scale := get_window().content_scale_factor
	get_window().content_scale_factor = 1.0
	get_window().size = Vector2i(390, 720)
	for loc: String in ["zh_CN", "en"]:
		I18n.set_locale(loc)
		main.navigate("dashboard")
		for _f in 3:
			await get_tree().process_frame
		if main._screens["dashboard"].find_child("DashboardVisitorCard", true, false) == null \
				or main._screens["dashboard"].find_child("DashboardHedgeSpecial", true, false) == null:
			failures.append("%s dashboard missing visitor or hedge special card" % loc)
		_check_mobile_width(main._screens["dashboard"], main.size.x, loc + " dashboard B+C+D", failures)
		main.navigate("trade")
		for _f in 2:
			await get_tree().process_frame
		_check_mobile_width(main._screens["trade"], main.size.x, loc + " trade mindset", failures)
		main.navigate("fund")
		main._screens["fund"]._active_tab = "hedge"
		main._screens["fund"].refresh("tab")
		for _f in 3:
			await get_tree().process_frame
		if main._screens["fund"].find_child("HedgeExposureCard", true, false) == null \
				or main._screens["fund"].find_child("PairTradeBuilderCard", true, false) == null \
				or main._screens["fund"].find_child("FundSpecialOpCard", true, false) == null:
			failures.append("%s fund hedge desk missing expected cards" % loc)
		_check_mobile_width(main._screens["fund"], main.size.x, loc + " fund hedge desk", failures)
	get_window().size = prev_size
	get_window().content_scale_factor = prev_scale
	I18n.set_locale(prev_loc)
	await get_tree().process_frame

	# Resolve special situation, pet/treat cat, resolve floor visitor, verify save/load persistence
	if not bool(Game.resolve_hedge_special("squeeze_counter").get("ok", false)):
		failures.append("failed to resolve short_raid hedge special situation")
	if not bool(Game.pet_desk_cat().get("ok", false)) or not bcd_sounds.has("cat_purr"):
		failures.append("pet_desk_cat failed or missed cat_purr SFX")
	if not bool(Game.treat_desk_cat().get("ok", false)):
		failures.append("treat_desk_cat failed with sufficient wallet cash")
	if not bool(Game.resolve_floor_visitor("treat_floor").get("ok", false)):
		failures.append("resolve_floor_visitor(treat_floor) failed")
	if not bool(Game.save_game(false)) or not bool(Game.load_game()):
		failures.append("save/load failed with mindset + hedgeOps + MKT short + visitors state")
	else:
		if int(Game.fund.get("hedgeOps", {}).get("pairsExecuted", 0)) != 1 \
				or int(Game.fund.get("hedgeOps", {}).get("resolvedSpecialCount", 0)) != 1 \
				or int(Game.office.get("visitors", {}).get("resolvedCount", 0)) != 1 \
				or int(Game.office.get("visitors", {}).get("petCount", 0)) != 1 \
				or int(Game.career.get("mindset", {}).get("calmActionsUsed", 0)) != 1:
			failures.append("mindset / hedgeOps / visitors counters did not survive save/load round-trip")
	if not bool(Game.clear_fund_mkt_hedge().get("ok", false)):
		failures.append("clear_fund_mkt_hedge failed to unwind MKT short position")
	Game.sound_requested.disconnect(bcd_cb)
	await _check_expanded_history_crises(main, failures)


func _check_expanded_history_crises(main: SmaMain, failures: Array[String]) -> void:
	main.navigate("history")
	await get_tree().process_frame
	var hscr: SmaHistoryScreen = main._screens["history"]
	hscr._back_to_list()
	await get_tree().process_frame
	if hscr.find_child("HistoryArchiveSummary", true, false) == null \
			or hscr.find_child("HistoryCard_1987-crash", true, false) == null \
			or hscr.find_child("HistoryCard_1997-asia", true, false) == null \
			or hscr.find_child("HistoryCard_2000-dotcom", true, false) == null \
			or hscr.find_child("HistoryCard_2023-banks", true, false) == null:
		failures.append("history gallery missing archive summary or one of the 4 new crisis cards")
		return
	var hist_sounds: Array[String] = []
	var hcb := func(sk: String): hist_sounds.append(sk)
	Game.sound_requested.connect(hcb)
	await hscr._start_scenario("1987-crash")
	await get_tree().process_frame
	if hscr.find_child("CrisisWireBanner", true, false) == null:
		failures.append("1987-crash lab did not render CrisisWireBanner")
	# Jump to first event -> must display non-blocking retro broadsheet headline with 1987 stamp
	hscr._next_event()
	await get_tree().process_frame
	await get_tree().process_frame
	if main._headline_banner == null or not main._headline_banner.visible \
			or not main._headline_banner._stamp.text.begins_with("1987-"):
		failures.append("crossing a 1987-crash event did not trigger historical broadsheet headline")
	elif main._headline_banner.size.y > 260.0:
		failures.append("historical headline banner stretched too tall: %.1fpx" % main._headline_banner.size.y)
	if not (hist_sounds.has("headline_bull") or hist_sounds.has("headline_crisis") or hist_sounds.has("headline_wave")):
		failures.append("historical crisis headline did not emit headline SFX")
	main._headline_banner.dismiss()

	# Jump directly to last bar to test completion banner, bestRecords persistence, and survival poster
	var r87: Dictionary = Game.history.run("1987-crash")
	r87["dayIndex"] = SmaHistoryService.bar_count(hscr._dataset) - 2
	hscr._last_event_date = SmaHistoryService.current_date(hscr._dataset, int(r87["dayIndex"]))
	hscr._advance_day()
	await get_tree().process_frame
	await get_tree().process_frame
	if hscr._finish_banner == null or not hscr._finish_banner.visible:
		failures.append("completing 1987-crash did not display HistoryFinishBanner")
	if not bool(Game.history.best_record("1987-crash").get("completed", false)):
		failures.append("completing 1987-crash did not save completed best_record")
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	hscr._open_history_poster()
	await get_tree().process_frame
	var poster: SmaReportPoster = null
	for ch in main.get_children():
		if ch is SmaReportPoster:
			poster = ch
	if poster == null or poster.find_child("PosterCrisisVerdict", true, false) == null:
		failures.append("crisis survival poster missing PosterCrisisVerdict stamp line")
	if poster != null:
		poster.queue_free()
		await get_tree().process_frame

	# Verify bestRecords survives full career save/load
	if not bool(Game.save_game(false)) or not bool(Game.load_game()) \
			or not bool(Game.history.best_record("1987-crash").get("completed", false)):
		failures.append("history crisis bestRecords did not survive career save/load round-trip")

	# Bilingual 390x720 mobile overflow check on both expanded 8-scenario gallery and 1987 lab
	var orig_loc: String = I18n.locale
	var orig_sz := get_window().size
	var orig_sc := get_window().content_scale_factor
	get_window().content_scale_factor = 1.0
	get_window().size = Vector2i(390, 720)
	for loc: String in ["zh_CN", "en"]:
		I18n.set_locale(loc)
		main.navigate("history")
		var hs: SmaHistoryScreen = main._screens["history"]
		hs._back_to_list()
		for _f in 3:
			await get_tree().process_frame
		_check_mobile_width(hs, main.size.x, loc + " history 8-crisis gallery", failures)
		await hs._start_scenario("1987-crash")
		for _f in 3:
			await get_tree().process_frame
		_check_mobile_width(hs, main.size.x, loc + " history 1987 lab", failures)
	get_window().size = orig_sz
	get_window().content_scale_factor = orig_sc
	I18n.set_locale(orig_loc)
	await get_tree().process_frame
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	Game.sound_requested.disconnect(hcb)
	await _check_ipo_duels_and_micro(main, failures)


func _check_ipo_duels_and_micro(main: SmaMain, failures: Array[String]) -> void:
	var p_sounds: Array[String] = []
	var pcb := func(sk: String): p_sounds.append(sk)
	Game.sound_requested.connect(pcb)

	var d0 := Game.get_day()
	var seed_str := String(Game.exchange.state.get("seed", "default"))
	Game.wallet["cash"] = maxf(float(Game.wallet.get("cash", 0.0)), 6000.0)
	Game.career["rank"] = maxi(int(Game.career.get("rank", 1)), 2)

	# Spawn all three live surfaces simultaneously first so bilingual 390px sweep covers everything
	SmaIpoDesk.spawn_offering(Game.career, d0, seed_str, 3.25, {"hot": ["technology"], "cold": []}, "CLDA")
	SmaMicroEvents.spawn_qa(Game.career, d0, seed_str, "qa_nvdo")
	SmaMicroEvents.spawn_halt(Game.career, d0, seed_str, {"LLLY": 195.0}, "halt_fda")

	# Verify desktop node presence & interactive flows
	main.navigate("news")
	await get_tree().process_frame
	var nscr: Control = main._screens["news"]
	if nscr.find_child("IpoBookbuildCard", true, false) == null:
		failures.append("news screen missing IpoBookbuildCard for active CLDA offering")
	if nscr.find_child("NewsHaltAuctionCard", true, false) == null:
		failures.append("news screen missing NewsHaltAuctionCard for active halt_fda")

	main.navigate("earnings")
	await get_tree().process_frame
	var escr: Control = main._screens["earnings"]
	if escr.find_child("EarningsQaCard", true, false) == null:
		failures.append("earnings screen missing EarningsQaCard")

	main.navigate("challenges")
	await get_tree().process_frame
	var cscr: Control = main._screens["challenges"]
	if cscr.find_child("RivalDuelArenaCard", true, false) == null:
		failures.append("challenges screen missing RivalDuelArenaCard")

	main.navigate("dashboard")
	await get_tree().process_frame
	var dscr: Control = main._screens["dashboard"]
	if dscr.find_child("DashboardIpoStrip", true, false) == null:
		failures.append("dashboard missing DashboardIpoStrip when IPO bookbuild is open")
	if dscr.find_child("DashboardHaltCard", true, false) == null:
		failures.append("dashboard missing DashboardHaltCard when trading halt is active")

	# Bilingual 390x720 mobile overflow check with IPO, Halt, Q&A (step 1 & step 2), and Duel Arena (idle & active)
	var orig_loc: String = I18n.locale
	var orig_sz := get_window().size
	var orig_sc := get_window().content_scale_factor
	get_window().content_scale_factor = 1.0
	get_window().size = Vector2i(390, 720)
	for loc: String in ["zh_CN", "en"]:
		I18n.set_locale(loc)
		for key_name: String in ["news", "earnings", "challenges", "dashboard"]:
			main.navigate(key_name)
			for _f in 3:
				await get_tree().process_frame
			_check_mobile_width(main._screens[key_name], main.size.x, "%s %s ipo/duel/micro" % [loc, key_name], failures)
	get_window().size = orig_sz
	get_window().content_scale_factor = orig_sc
	I18n.set_locale(orig_loc)
	await get_tree().process_frame

	# 1. Execute IPO roadshow -> retail subscribe -> debut headline -> ipo_bell -> manual exit
	var rs_res: Dictionary = Game.inspect_ipo_roadshow()
	if not bool(rs_res.get("ok", false)):
		failures.append("inspect_ipo_roadshow failed: %s" % str(rs_res))
	var sub_res: Dictionary = Game.subscribe_ipo("retail")
	if not bool(sub_res.get("ok", false)):
		failures.append("subscribe_ipo(retail) failed: %s" % str(sub_res))
	if not p_sounds.has("ipo_bell"):
		failures.append("subscribe_ipo did not emit ipo_bell SFX")

	# 2. Start 1v1 gu_yan duel -> verify ActiveDuelBoard & DashboardDuelStrip & duel_gong
	var d_start: Dictionary = Game.start_rival_duel("gu_yan")
	if not bool(d_start.get("ok", false)):
		failures.append("start_rival_duel(gu_yan) failed: %s" % str(d_start))
	if not p_sounds.has("duel_gong"):
		failures.append("start_rival_duel did not emit duel_gong SFX")
	main.navigate("challenges")
	await get_tree().process_frame
	if (main._screens["challenges"] as Control).find_child("ActiveDuelBoard", true, false) == null:
		failures.append("challenges screen missing ActiveDuelBoard while duel is live")
	main.navigate("dashboard")
	await get_tree().process_frame
	if (main._screens["dashboard"] as Control).find_child("DashboardDuelStrip", true, false) == null:
		failures.append("dashboard missing DashboardDuelStrip while duel is live")

	# Check mobile 390px with ActiveDuelBoard & Q&A step 2 visible
	var qa_ask: Dictionary = Game.ask_earnings_qa("q_capex")
	if not bool(qa_ask.get("ok", false)) or not bool(qa_ask.get("sharp", false)):
		failures.append("ask_earnings_qa(q_capex) did not return sharp clue on qa_nvdo")
	get_window().content_scale_factor = 1.0
	get_window().size = Vector2i(390, 720)
	for loc: String in ["zh_CN", "en"]:
		I18n.set_locale(loc)
		for key_name: String in ["earnings", "challenges", "dashboard"]:
			main.navigate(key_name)
			for _f in 3:
				await get_tree().process_frame
			_check_mobile_width(main._screens[key_name], main.size.x, "%s %s active-duel/qa2" % [loc, key_name], failures)
	get_window().size = orig_sz
	get_window().content_scale_factor = orig_sc
	I18n.set_locale(orig_loc)
	await get_tree().process_frame

	# Save/load round-trip while IPO, Duel, Q&A step 2, and Halt are all active
	if not bool(Game.save_game(false)) or not bool(Game.load_game()):
		failures.append("save/load failed with active ipo/duels/microEvents state")
	else:
		if String(Game.active_ipo_offering().get("symbol", "")) != "CLDA" \
				or String(Game.active_rival_duel().get("formatId", "")) != "gu_yan" \
				or String(Game.active_earnings_qa().get("askedQuestion", "")) != "q_capex" \
				or String(Game.active_halt_auction().get("id", "")) != "halt_fda":
			failures.append("active ipo/duels/microEvents state lost during save/load round-trip")

	# 3a. Answer Q&A step 2
	var qa_ans: Dictionary = Game.answer_earnings_qa("drop")
	if not bool(qa_ans.get("ok", false)) or not bool(qa_ans.get("hit", false)):
		failures.append("answer_earnings_qa(drop) did not score hit on qa_nvdo")

	# 3b. Resolve intraday halt call-auction -> headline payload requests auction_chime SFX
	var h_res: Dictionary = Game.resolve_halt_auction("bid_limit")
	if not bool(h_res.get("ok", false)):
		failures.append("resolve_halt_auction(bid_limit) failed: %s" % str(h_res))
	if String(Game.last_headline.get("kickerKey", "")) != "headline.kicker.auction" \
			or String(Game.last_headline.get("sound", "")) != "auction_chime":
		failures.append("resolve_halt_auction did not queue auction_chime headline payload")
	await get_tree().process_frame
	if main._headline_banner != null:
		main._headline_banner.dismiss()

	# Advance to IPO debut day -> verify listed state, IpoExitBtn, and manual exit
	var debut_day := int(Game.career["ipo"]["active"]["debutDay"])
	Game.exchange.state["dayIndex"] = debut_day
	Game._advance_mindset_and_visitors(debut_day)
	await get_tree().process_frame
	if String(Game.active_ipo_offering().get("phase", "")) != "listed":
		failures.append("CLDA IPO did not transition to listed phase on debutDay")
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	main.navigate("news")
	await get_tree().process_frame
	if (main._screens["news"] as Control).find_child("IpoExitBtn", true, false) == null:
		failures.append("news screen missing IpoExitBtn after IPO debut")
	var ex_res: Dictionary = Game.exit_ipo_position()
	if not bool(ex_res.get("ok", false)):
		failures.append("exit_ipo_position failed after debut: %s" % str(ex_res))

	# Advance to duel endDay -> verify settlement & persistence
	var duel_end := int(Game.career["duels"]["active"]["endDay"])
	Game.exchange.state["dayIndex"] = duel_end
	Game._advance_mindset_and_visitors(duel_end)
	await get_tree().process_frame
	if not Game.active_rival_duel().is_empty():
		failures.append("gu_yan duel did not settle on endDay")
	var dsum: Dictionary = Game.duel_record_summary()
	if int(dsum["wins"]) + int(dsum["losses"]) + int(dsum["draws"]) < 1:
		failures.append("duel settlement did not increment wins/losses/draws counter")
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	if not bool(Game.save_game(false)) or not bool(Game.load_game()):
		failures.append("save/load failed after settling ipo/duels/microEvents")
	else:
		if int(Game.career.get("ipo", {}).get("totalCompleted", 0)) < 1 \
				or int(Game.career.get("microEvents", {}).get("qaHits", 0)) < 1 \
				or int(Game.career.get("microEvents", {}).get("haltResolved", 0)) < 1:
			failures.append("settled ipo/microEvents counters lost after save/load")

	Game.sound_requested.disconnect(pcb)


func _check_wallet_and_restructure(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("wallet_career.json")
	main._start_new_game()
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	var starting_equity := Game.get_equity()
	var purchase := Game.purchase_office_item("espresso_bar")
	if not purchase.get("ok", false) or not is_equal_approx(float(Game.wallet["cash"]), 1140.0) \
			or not is_equal_approx(starting_equity, Game.get_equity()):
		failures.append("shop purchase did not debit only the operating wallet")
	var legacy := Game._decode_save(SmaSaveService.read(Game.save_path))
	var payload := SmaSaveService.read(Game.save_path)
	payload.erase("wallet")
	payload["career"].erase("riskReview")
	payload["career"]["rank"] = 3
	var migrated := Game._decode_save(payload)
	if migrated.is_empty() or not SmaOffice.is_owned(migrated["office"], "espresso_bar") \
			or not is_equal_approx(float(migrated["wallet"]["cash"]), 2500.0):
		failures.append("v1.0.0 wallet migration lost furniture or seeded the wrong balance")
	payload["wallet"] = {"cash": -1.0}
	if not Game._decode_save(payload).is_empty():
		failures.append("negative operating cash was accepted by save validation")
	if legacy.is_empty() or not is_equal_approx(float(legacy["wallet"]["cash"]), 1140.0):
		failures.append("saved wallet did not restore its debited balance")
	Game.exchange.state["dayIndex"] = 5
	var signed_mandate := Game.accept_opening_mandate()
	Game.exchange.state["dayIndex"] = 15
	Game._advance_mandate()
	if not signed_mandate.get("ok", false) or Game.mandate["status"] != "completed" \
			or not is_equal_approx(float(Game.wallet["cash"]), 1140.0 + SmaMandate.BASE_FEE) \
			or not is_equal_approx(Game.get_equity(), starting_equity):
		failures.append("completed mandate did not credit only the operating wallet")
	Game.exchange.state["dayIndex"] = 21
	Game.career["rank"] = 2
	Game._advance_career()
	var booked_kinds: Array = Game.wallet["ledger"].map(func(entry: Dictionary): return entry["kind"])
	if "salary" not in booked_kinds or "rent" not in booked_kinds \
			or not is_equal_approx(Game.get_equity(), starting_equity):
		failures.append("monthly salary or rent touched the trading account")
	Game.exchange.state["account"]["cash"] = 50000.0
	Game._check_career_recovery(21)
	if not Game.is_career_suspended() or Game.jump_to_next_event():
		failures.append("restructuring did not pause the trading clock")
	var return_before := Game.trading_return_pct()
	if not Game.resolve_career_review(false) or not is_equal_approx(Game.get_equity(), 65000.0) \
			or not is_equal_approx(Game.trading_return_pct(), return_before) \
			or not Game.load_game() or Game.career["riskReview"]["status"] != "watch":
		failures.append("restart capital, trading return or restored restriction was incorrect")


func _check_license_studio_integration(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("license_studio.json")
	Game.new_game()
	await _walk_opening_dialogue(main)
	var exam := SmaAcademy.build_license_exam("seat")
	var outcome := Game.academy_submit_license("seat", LicenseFixture.exam_answers(exam))
	if not outcome["grade"].get("passed", false) or not is_equal_approx(float(Game.wallet["cash"]), 2000.0):
		failures.append("license exam did not pay the one-time $500 wallet grant")
	Game.academy_submit_license("seat", LicenseFixture.exam_answers(exam))
	if not is_equal_approx(float(Game.wallet["cash"]), 2000.0):
		failures.append("repeated exam improperly paid the seat grant again")
	Game.submit_order({"ticker": "APLA", "type": "market", "side": "buy", "qty": 50})
	var fills: Array = Game.exchange.state["account"]["trades"]
	if fills.is_empty():
		failures.append("licensed stock order did not fill")
	else:
		var fill: Dictionary = fills.back()
		var gross := float(fill["price"]) * int(fill["qty"])
		var fee := maxf(0.01, SmaFormat.round_to(gross * Game.exchange.fee_bps * 0.9 / 10000.0, 2))
		if not is_equal_approx(float(fill["fee"]), fee):
			failures.append("licensed stock fill charged the wrong fee")
	await _walk_opening_dialogue(main)
	Game.career["rank"] = 3
	main.navigate("fund")
	await get_tree().process_frame
	var studio: Node = main._screens["fund"]
	var hire := studio.find_child("StudioHire_quant", true, false) as Button
	var before := main._office_banner._hired_staff_ids().size()
	if hire == null or hire.disabled:
		failures.append("studio hiring action missing")
	else:
		hire.pressed.emit()
		if main._office_banner._hired_staff_ids().size() != before + 1 or Game.office_perks()["botSlots"] != 2:
			failures.append("studio hire did not add one office specialist and bot slot")
	if not Game.load_game() or Game.office_staff().size() != 1:
		failures.append("studio team did not survive reload")
	Game.career["rank"] = 5
	var wallet_before := float(Game.wallet["cash"])
	if not Game.create_fund({"name": "Integration Fund"}).get("ok", false) \
			or Game.office_staff().size() != 1 or not is_equal_approx(wallet_before, float(Game.wallet["cash"])):
		failures.append("studio team transfer lost staff or charged wallet again")


func _walk_opening_dialogue(main: SmaMain) -> void:
	for index in 64:
		if not Game.is_story_paused():
			return
		if Game.narrative.current_view().get("type") == "choice":
			var option := main._dialogue._choices.get_child(0) as Button
			option.pressed.emit()
		else:
			main._dialogue._continue.pressed.emit()
		await get_tree().process_frame


func _check_rival_crash_and_intelligence(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("rival_desk.json")
	main._start_new_game()
	await _walk_opening_dialogue(main)
	RivalFixture.close_with_selloff(Game)
	if not Game.is_rival_gu_margin_called() or Game.narrative.active_id != "rival_margin_call" \
			or not Game.academy["achievements"].has("rivalMarginWitness"):
		failures.append("a 12% basket fall did not produce Gu Yan's real call, story and achievement")
		return
	var entries := Game.news_items().filter(func(item: Dictionary): return item.get("template") == "rivalMargin")
	if entries.size() != 1:
		failures.append("the rival call did not create exactly one news headline")
	await _walk_opening_dialogue(main)
	await get_tree().process_frame
	if not Game.load_game() or Game.is_story_paused():
		failures.append("a completed rival dialogue did not stay dismissed after reloading")
		return
	Game._record_rival_activity(Game.get_day())
	var restored := Game.news_items().filter(func(item: Dictionary): return item.get("template") == "rivalMargin")
	if restored.size() != 1 or Game.is_story_paused():
		failures.append("a restored margin call repeated its headline or dialogue")
	var original_size := get_window().size
	get_window().size = Vector2i(1440, 900)
	Game.set_show_pixel_office(true)
	Game.set_theme("pixel")
	main.navigate("portfolio")
	await get_tree().process_frame
	var banner := main._office_banner
	var index := banner._intel.find_custom(func(card: Dictionary): return card["tipKey"] == "desk.intel.rivalMargin")
	if index < 0 or not banner.is_visible_in_tree():
		failures.append("the office did not expose its current rival intelligence")
	else:
		banner._intel_elapsed = index * banner.INTEL_SECONDS
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = banner._compact_mentor_rect().get_center() if banner.compact_mode \
			else Vector2(banner.size.x - 140.0, banner.size.y - 40.0)
		banner._gui_input(click)
		if main._current_screen != "dashboard":
			failures.append("clicking the rival intelligence did not open the leaderboard")
	get_window().size = original_size


func _jump_using_topbar(main: SmaMain, failures: Array[String]) -> bool:
	var jump := main._topbar.find_child("JumpToEvent", true, false) as Button
	if jump == null or jump.disabled:
		failures.append("the trading toolbar has no usable event jump")
		return false
	jump.pressed.emit()
	for frame in 1200:
		await get_tree().process_frame
		if not Game.is_fast_forwarding():
			return true
	failures.append("event jump did not finish within the test budget")
	return false


func _advance_opening_desk(main: SmaMain, failures: Array[String]) -> bool:
	var before := Game.get_day()
	var dashboard: SmaDashboardScreen = main._screens["dashboard"]
	var action := dashboard.find_child("OpeningDeskAdvance", true, false) as Button
	if action == null or action.disabled:
		failures.append("opening desk has no advance action on Day %d" % (before + 1))
		return false
	action.pressed.emit()
	for index in 1200:
		await get_tree().process_frame
		if not Game.is_fast_forwarding():
			break
	await _walk_opening_dialogue(main)
	if Game.get_day() != before + 1:
		failures.append("opening desk did not reach the next session")
		return false
	return true


func _check_legacy_nav_mode(failures: Array[String]) -> void:
	var legacy := SmaSaveService.read(Game.save_path)
	legacy["settings"].erase("navMode")
	var loaded := Game._decode_save(legacy)
	if loaded.is_empty():
		failures.append("a save without a navigation setting did not load")
		return
	loaded["intro"]["complete"] = true
	Game._apply_loaded_save(loaded)
	if Game.get_day() < 3 or Game.settings.get("navMode") != "full":
		failures.append("an established career did not retain full navigation after migration")


func _check_derivative_position_tick(screen, rows: Array, quote_label: String,
		failures: Array[String]) -> void:
	if rows.is_empty():
		return
	var row: Dictionary = rows[0]
	var key: String = row["key"]
	var refs: Dictionary = screen._position_row_refs.get(key, {})
	if refs.is_empty():
		failures.append("derivative position did not render")
		return
	var close_id: int = refs["close"].get_instance_id()
	var old_value: String = refs[quote_label].text
	var old_pnl: String = refs["pnl"].text
	var company: Dictionary = Game.exchange.state["companies"][row["ticker"]]
	var original := float(company["last"])
	for multiplier in [0.4, 1.6]:
		company["last"] = original * multiplier
		Game.tick.emit()
	var updated: Dictionary = screen._position_row_refs[key]
	if updated["close"].get_instance_id() != close_id or updated[quote_label].text == old_value \
			or updated["pnl"].text == old_pnl:
		failures.append("derivative mark or P&L did not update without replacing the close button")
	company["last"] = original
	Game.tick.emit()


func _check_multiasset_tick(screen: SmaMultiAssetScreen, failures: Array[String]) -> void:
	screen._active_tab = "fx"
	screen.refresh("tab")
	var quantity := screen.find_children("*", "SpinBox", true, false).back() as SpinBox
	var row: HBoxContainer = screen._quote_rows["EURUSD"]
	var label := row.get_child(1) as Label
	var quote_before := label.text
	var qty_id := quantity.get_instance_id()
	quantity.value = 2000
	var draft_quantity := quantity.value
	var day := Game.get_day()
	Game.exchange.state["dayIndex"] = day + 15
	Game.tick.emit()
	var expected_quote := ""
	for quote in Game.fx_quotes():
		if quote["id"] == "EURUSD":
			expected_quote = SmaFormat.num(float(quote["rate"]), 4)
	if label.text == quote_before or label.text != expected_quote \
			or screen._quote_rows["EURUSD"] != row or not is_instance_valid(quantity) \
			or quantity.get_instance_id() != qty_id or quantity.value != draft_quantity:
		failures.append("multi-asset tick did not update the active tab in place (%s → %s, expected %s)" % [
			quote_before, label.text, expected_quote])
	Game.exchange.state["dayIndex"] = day
	screen._active_tab = "bonds"
	screen.refresh("tab")


func _check_beta23_orders(main: SmaMain, failures: Array[String]) -> void:
	if not Game.start_sandbox(100000.0, "integration-beta23", "normal").get("ok", false):
		failures.append("could not start beta-23 trade test sandbox")
		return
	Game.set_paused(true)
	main.navigate("trade")
	var trade: SmaTradeScreen = main._screens["trade"]
	trade.set_risk_sizer_open(true)
	for side in ["sell", "cover"]:
		trade._side_buttons[side].pressed.emit()
		if not trade._rr_bracket_btn.disabled:
			failures.append("risk bracket remained available on %s" % side)
		trade._rr_bracket_btn.pressed.emit()
	if not Game.exchange.state["account"]["trades"].is_empty():
		failures.append("a close-side risk button opened a position")
	for setup in [["APLA", "buy", "closeLong"], ["NVDO", "short", "closeShort"]]:
		var ticker := String(setup[0])
		var side := String(setup[1])
		var quote := Game.exchange.quote(ticker)
		var last := float(quote["last"])
		var book: SmaOrderBook = Game.exchange.state["companies"][ticker]["book"]
		if side == "buy":
			book.mm_asks = [{"price": float(quote["ask"]), "size": 3}]
		else:
			book.mm_bids = [{"price": float(quote["bid"]), "size": 3}]
		var levels := SmaRiskSizer.default_levels(last, side)
		var open := Game.submit_risk_bracket(ticker, side, 10, levels["target"], levels["stop"])
		if open.get("filledQty", 0) != 3 or open.get("protectedQty", 0) != 3:
			failures.append("partial %s entry did not protect exactly the three filled shares" % side)
		var legs := 0
		for order: Dictionary in Game.exchange.state["orders"]:
			if order["ticker"] == ticker and Game.exchange.is_live_order(order):
				if order["action"] == setup[2] and order["qty"] == 3:
					legs += 1
		if legs != 2:
			failures.append("incorrect OCO legs for %s bracket" % side)

	Game.submit_order({"ticker": "MSFY", "side": "buy", "type": "market", "qty": 5})
	var company: Dictionary = Game.exchange.state["companies"]["MSFY"]
	var current := float(company["last"])
	for i in 25:
		company["series"]["daily"][-25 + i]["c"] = current * (0.7 + i * 0.01)
	var store := Game._quant_bots_store()
	for i in 2:
		store = SmaQuantBots.deploy(store, "MSFY", "ma_cross", 5000.0, 6.0, 2, 0)["store"]
	Game._save_quant_bots_store(store)
	Game.run_quant_bots_step()
	var bots: Array = Game.quant_bots_summary()["bots"]
	var held_by_second := int(bots[1]["holdingQty"])
	if held_by_second <= 0 or int(bots[0]["holdingQty"]) <= 0 or Game.manual_available_shares("MSFY") != 5:
		failures.append("manual and bot shares were not tracked separately")
	if Game.submit_order({"ticker": "MSFY", "side": "sell", "qty": 6}).get("ok", false):
		failures.append("manual sell was allowed to use bot shares")
	company["haltedUntilDay"] = Game.get_day()
	if Game.remove_quant_bot(1) or Game.quant_bots_summary()["count"] != 2:
		failures.append("bot with a rejected liquidation was removed")
	company["haltedUntilDay"] = null
	if not Game.remove_quant_bot(1) or Game.get_position_qty("MSFY") != 5 + held_by_second:
		failures.append("bot liquidation changed another bot or manual shares")
	Game.exit_sandbox()


func _check_intraday_bot_stop(main: SmaMain, failures: Array[String]) -> void:
	if not Game.start_sandbox(100000.0, "integration-bot-stop", "normal").get("ok", false):
		failures.append("could not start bot stop sandbox")
		return
	Game.set_paused(true)
	main.navigate("quant")
	var screen: SmaQuantScreen = main._screens["quant"]
	var preset := SmaQuantBots.from_quant_config({
		"ticker": "APLA", "strategy": "momentum", "params": {"lookback": 10, "threshold": 5.0},
	})
	screen._prefill_bot(preset)
	if screen._bot_ticker != "APLA" or screen._bot_params != preset["params"]:
		failures.append("backtest configuration did not prefill the bot's deploy form")
	Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 5})
	var company: Dictionary = Game.exchange.state["companies"]["APLA"]
	var original_mark := float(company["last"])
	for index in 25:
		company["series"]["daily"][-25 + index]["c"] = original_mark * (0.6 + 0.01 * index)
	var deployed := Game.deploy_quant_bot("APLA", "momentum_break", 5000.0, 6.0, preset["params"], true)
	if not deployed.get("ok", false):
		failures.append("could not deploy a bot with a custom intraday stop")
		Game.exit_sandbox()
		return
	var bot_id := int(deployed["bot"]["id"])
	Game.run_quant_bots_step(bot_id, true)
	var bot: Dictionary = Game.quant_bots_summary()["bots"][0]
	var stop_id := String(bot["stopOrderId"])
	var order := Game.exchange._find_order(stop_id)
	var held := int(bot["holdingQty"])
	if not Game.exchange.is_live_order(order) or order.get("qty", 0) != held or held < 2:
		failures.append("the bot did not place a stop for its actual filled quantity")
		Game.exit_sandbox()
		return
	if Game.manual_available_shares("APLA") != 5 or Game.exchange.available_shares("APLA") != 5:
		failures.append("the bot stop double-counted the reservation of its shares")
	var stop_price := float(order["stopPrice"])
	var book: SmaOrderBook = company["book"]
	company["last"] = stop_price - 2.0
	Game.exchange._dirty_liquidity.clear()
	book.mm_bids = [{"price": stop_price - 3.0, "size": 1}]
	Game._advance_steps(1, false)
	var partial: Dictionary = Game.quant_bots_summary()["bots"][0]
	var residual_stop := Game.exchange._find_order(String(partial["stopOrderId"]))
	if int(partial["holdingQty"]) != held - 1 or int(partial["trades"]) != 1 \
			or not Game.exchange.is_live_order(residual_stop) or not residual_stop.has("triggeredAt"):
		failures.append("partial intraday stop was not settled and rearmed for the remainder")
	else:
		Game.exchange._dirty_liquidity.clear()
		book.mm_bids = [{"price": stop_price - 4.0, "size": held}]
		Game._advance_steps(1, false)
		var settled: Dictionary = Game.quant_bots_summary()["bots"][0]
		var expected := (float(order["avgPrice"]) - float(bot["entryPrice"])) \
			+ (float(residual_stop["avgPrice"]) - float(bot["entryPrice"])) * (held - 1) \
			- float(bot["entryFees"]) - float(order["fees"]) - float(residual_stop["fees"])
		if settled["holdingQty"] != 0 or settled["stopOrderId"] != "" \
				or absf(float(settled["realizedPnl"]) - expected) > 0.02 \
				or Game.get_position_qty("APLA") != 5:
			failures.append("intraday stop did not account for actual fill prices and fees")
	Game.remove_quant_bot(bot_id)
	Game.exchange.refresh_liquidity("APLA")
	var replacement := Game.deploy_quant_bot("APLA", "momentum_break", 5000.0, 6.0, preset["params"], true)
	if replacement.get("ok", false):
		bot_id = int(replacement["bot"]["id"])
		Game.run_quant_bots_step(bot_id, true)
		var replacement_bot: Dictionary = Game.quant_bots_summary()["bots"][0]
		var replacement_stop := Game.exchange._find_order(String(replacement_bot["stopOrderId"]))
		if replacement_stop.is_empty() or not Game.remove_quant_bot(bot_id) \
				or replacement_stop.get("status") != "cancelled" or Game.get_position_qty("APLA") != 5:
			failures.append("retiring the bot did not cancel its stop before liquidating its position")
	else:
		failures.append("could not deploy the replacement bot")
	Game.exit_sandbox()


func _check_chart_order_actions(main: SmaMain, failures: Array[String]) -> void:
	if not Game.start_sandbox(100000.0, "integration-chart-orders", "normal").get("ok", false):
		failures.append("could not start chart order sandbox")
		return
	Game.set_paused(true)
	main.open_ticker("APLA")
	var reference := float(Game.exchange.quote("APLA")["last"])
	var initial := SmaFormat.round_to(reference - 1.0, 2)
	var placed := Game.submit_order({"ticker": "APLA", "side": "buy", "type": "limit",
		"qty": 1, "limitPrice": initial})
	if not placed.get("ok", false):
		failures.append("could not place chart test order")
		Game.exit_sandbox()
		return
	var order: Dictionary = placed["order"]
	var chart: SmaCandleChart = main._screens["trade"]._chart
	# Supply the same axis geometry the chart draws in a graphical viewport.
	chart._font = SmaUiTheme.pixel_font_10()
	chart._left = 12.0
	chart._right = 490.0
	chart._top = 50.0
	chart._price_bottom = 250.0
	chart._plot = Rect2(12, 50, 478, 200)
	chart._low = reference - 10.0
	chart._high = reference + 10.0
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(485.0, chart._price_y(initial) - 4.0)
	chart._gui_input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = press.position + Vector2(0.0, 20.0)
	chart._gui_input(motion)
	if chart._drag_order_id != order["id"] or order["limitPrice"] != initial:
		failures.append("chart drag did not preview the amendment independently of the order")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = motion.position
	chart._gui_input(release)
	var revised := SmaFormat.round_to(initial - 2.0, 2)
	if order["limitPrice"] != revised:
		failures.append("releasing the dragged label did not amend the order")
	if chart._order_line_at(Vector2(485.0, chart._price_y(revised) - 12.0), true).get("orderId", "") != order["id"]:
		failures.append("upper half of the chart order label was not clickable")
	var right_click := InputEventMouseButton.new()
	right_click.button_index = MOUSE_BUTTON_RIGHT
	right_click.pressed = true
	right_click.position = Vector2(485.0, chart._price_y(revised) - 4.0)
	chart._gui_input(right_click)
	if chart._ctx_menu == null or chart._ctx_menu.get_item_index(5) < 0:
		failures.append("the working order has no chart context-menu cancel action")
	else:
		chart._ctx_menu.id_pressed.emit(5)
		chart._ctx_menu.hide()
		if order["status"] != "cancelled":
			failures.append("chart cancel did not remove the working order")
	await _check_chart_drawing_actions(main._screens["trade"], failures)
	Game.exit_sandbox()


func _check_chart_drawing_actions(trade: SmaTradeScreen, failures: Array[String]) -> void:
	var chart := trade._chart
	var bars := Game.exchange.get_candles("APLA", "1D").slice(-20)
	chart.set_candles(bars, "1D")
	chart.clear_user_drawings()
	chart._visible = bars
	chart._visible_start = 0
	chart._slot = (chart._right - chart._left) / bars.size()
	chart.add_user_hline(chart._price_from_y(90.0))
	chart.add_user_hline(chart._price_from_y(220.0))
	chart._select_trend_anchor(Vector2(110, 135))
	chart._select_trend_anchor(Vector2(400, 155))
	chart._select_trend_anchor(Vector2(110, 170))
	chart._select_trend_anchor(Vector2(400, 190))
	var remaining_line: float = chart.user_hlines[1]
	var remaining_trend: Dictionary = chart.user_trendlines[0]
	var line_point := Vector2(250, chart._price_y(float(chart.user_hlines[0])) + 4.0)
	var target: Dictionary = chart.user_trendlines[1]
	var anchors := chart._trend_anchors()
	var trend_point := (chart._trend_point(anchors, target["d1"], target["p1"])
		+ chart._trend_point(anchors, target["d2"], target["p2"])) * 0.5
	if chart._hit_user_drawing(line_point) != {"kind": "hline", "index": 0} \
			or chart._hit_user_drawing(trend_point) != {"kind": "trendline", "index": 1} \
			or not chart._hit_user_drawing(Vector2(chart._right + 1.0, line_point.y)).is_empty():
		failures.append("chart hit testing did not identify the closest visible drawing")

	var right_click := InputEventMouseButton.new()
	right_click.button_index = MOUSE_BUTTON_RIGHT
	right_click.pressed = true
	right_click.position = line_point
	chart._gui_input(right_click)
	var item := chart._ctx_menu.get_item_index(SmaCandleChart.CONTEXT_DELETE_DRAWING)
	if item < 0 or chart._ctx_menu.get_item_text(item) != I18n.t("chart.ctx.deleteHline"):
		failures.append("right click did not offer to delete the hit horizontal line")
	else:
		chart._ctx_menu.id_pressed.emit(SmaCandleChart.CONTEXT_DELETE_DRAWING)
	chart._ctx_menu.hide()
	if Game.chart_drawings_for("APLA").get("hlines") != [remaining_line] or chart.user_trendlines.size() != 2:
		failures.append("deleting one horizontal line did not persist only that deletion")

	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = trend_point
	chart._gui_input(touch)
	await get_tree().create_timer(0.5).timeout
	item = chart._ctx_menu.get_item_index(SmaCandleChart.CONTEXT_DELETE_DRAWING)
	if item < 0 or chart._ctx_menu.get_item_text(item) != I18n.t("chart.ctx.deleteTrendline"):
		failures.append("long press did not offer to delete the hit trendline")
	else:
		chart._ctx_menu.id_pressed.emit(SmaCandleChart.CONTEXT_DELETE_DRAWING)
	chart._ctx_menu.hide()
	if Game.chart_drawings_for("APLA").get("trendlines") != [remaining_trend] or chart.user_hlines != [remaining_line]:
		failures.append("deleting one trendline did not persist only that deletion")

	trade._tool_buttons["trendline"].button_pressed = true
	chart._select_trend_anchor(Vector2(110, 135))
	trade._on_side("buy")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_ESCAPE
	get_viewport().push_input(key)
	if chart.tool_mode != "pan" or not chart._trend_start.is_empty() \
			or trade._tool_buttons["trendline"].button_pressed:
		failures.append("Esc did not cancel the chart tool and clear its active button")
	key.keycode = KEY_S
	get_viewport().push_input(key)
	if trade._side != "sell":
		failures.append("S did not switch the trade ticket to sell")
	key.keycode = KEY_B
	get_viewport().push_input(key)
	if trade._side != "buy":
		failures.append("B did not switch the trade ticket to buy")
	var edit := trade._qty.get_line_edit()
	edit.grab_focus()
	key.keycode = KEY_S
	trade._unhandled_input(key)
	if not edit.has_focus() or trade._side != "buy":
		failures.append("the sell shortcut fired while the quantity LineEdit had focus")
	edit.release_focus()
	key.alt_pressed = true
	trade._unhandled_input(key)
	if trade._side != "buy":
		failures.append("Alt+S fired the unmodified sell shortcut")


func _check_beta23_close_save(failures: Array[String]) -> void:
	var close_day := SmaCareer.SALARY_INTERVAL - 1
	Game.exchange.state["dayIndex"] = close_day
	Game.exchange.state["second"] = SmaExchange.SESSION_SECONDS - 1
	Game._last_day = close_day
	Game.career["rank"] = 5
	Game.career["salaryPaidDay"] = 0
	Game.fund["lastFeeDay"] = 0
	var checkpoints: Array = []
	var saved := func(): checkpoints.append(SmaSaveService.read(Game.save_path))
	Game.game_saved.connect(saved)
	Game._advance_steps(1)
	Game.game_saved.disconnect(saved)
	var snapshot := SmaSaveService.read(Game.save_path)
	if checkpoints.size() != 1 or int(snapshot.get("career", {}).get("salaryPaidDay", -1)) != close_day + 1:
		failures.append("the closing save did not include salary in its only checkpoint")
	if int(snapshot.get("fund", {}).get("lastFeeDay", -1)) != close_day + 1:
		failures.append("the closing save did not include fund settlement")
	var income := float(Game.exchange.state["account"].get("careerIncome", 0.0))
	if not Game.load_game() or not Game.load_game() \
			or float(Game.exchange.state["account"].get("careerIncome", 0.0)) != income \
			or int(Game.last_close_recap.get("closedDay", -1)) != close_day:
		failures.append("loading the close changed career income or lost the closing recap")


func _check_pixel_beta10(main: SmaMain, failures: Array[String]) -> void:
	Game.set_theme("pixel")
	for frame in 2:
		await get_tree().process_frame
	if main._office_banner == null or main._pixel_fx == null:
		failures.append("pixel theme did not mount SmaPixelOfficeBanner and SmaPixelFx")
		return
	main.navigate("trade")
	var trade_scr: SmaTradeScreen = main._screens["trade"]
	if trade_scr._px_step_toggle == null or not trade_scr._px_step_toggle.visible:
		failures.append("trade screen missing visible StepPX toggle in pixel mode")
	else:
		trade_scr._px_step_toggle.button_pressed = false
		if trade_scr._chart.pixel_stepped or bool(Game.settings.get("chartPixelStepped", true)):
			failures.append("StepPX toggle did not disable chart.pixel_stepped")
		trade_scr._px_step_toggle.button_pressed = true
		if not trade_scr._chart.pixel_stepped or not bool(Game.settings.get("chartPixelStepped", false)):
			failures.append("StepPX toggle did not restore chart.pixel_stepped")

	var prev_office_mode := Game.pixel_office_mode()
	Game.set_pixel_office_mode("expanded")
	await get_tree().process_frame
	var banner := main._office_banner
	banner.size = Vector2(1180, 118)
	if String(banner._hit_test(Vector2(1180 - 40, 118 - 32)).get("zone", "")) != "mentor":
		failures.append("office banner right avatar did not hit mentor hotspot")
	if String(banner._hit_test(Vector2(30, 60)).get("zone", "")) != "honors":
		failures.append("office banner left plaque did not hit honors hotspot")
	var ticker_hit := banner._hit_test(Vector2(520, 12))
	if String(ticker_hit.get("zone", "")) != "ticker" or String(ticker_hit.get("ticker", "")) == "":
		failures.append("office banner LED strip did not hit ticker hotspot")
	if String(banner._hit_test(Vector2(210, 80)).get("zone", "")) != "coffee":
		failures.append("office banner player desk did not hit coffee hotspot")
	Game.set_pixel_office_mode(prev_office_mode)

	for mode in ["mentor", "honors"]:
		main._on_office_hotspot(mode, {"mentor": "lin_lan"})
		await get_tree().process_frame
		var found_popup: SmaOfficePopupDialog = null
		for child in main.get_children():
			if child is SmaOfficePopupDialog:
				found_popup = child
				break
		if found_popup == null:
			failures.append("office hotspot '%s' did not open SmaOfficePopupDialog" % mode)
		else:
			found_popup._close()
			await get_tree().process_frame


func _check_pixel_beta12(main: SmaMain, failures: Array[String]) -> void:
	# 1. Portrait micro-animator wired into dialogue panel
	if main._dialogue == null or main._dialogue._portrait_anim == null:
		failures.append("dialogue panel missing SmaPortraitAnimator")

	# 2. Kairosoft Pixel Office Renovation (zero-cash-impact RP + persistence + shop hotspot)
	var prev_office_mode2 := Game.pixel_office_mode()
	Game.set_pixel_office_mode("expanded")
	await get_tree().process_frame
	var banner := main._office_banner
	banner.size = Vector2(1180, 118)
	if String(banner._hit_test(Vector2(24, 14)).get("zone", "")) != "shop":
		failures.append("office banner top-left badge did not hit shop hotspot")
	Game.set_pixel_office_mode(prev_office_mode2)

	var eq_before_shop := Game.get_equity()
	var cash_before_shop := Game.get_cash()
	var buy_res := Game.purchase_office_item("espresso_bar")
	if not bool(buy_res.get("ok", false)) or not SmaOffice.is_displayed(Game.office, "espresso_bar"):
		failures.append("purchase_office_item('espresso_bar') failed")
	if absf(Game.get_equity() - eq_before_shop) > 0.001 or absf(Game.get_cash() - cash_before_shop) > 0.001:
		failures.append("purchasing office furniture mutated trading cash or equity")
	Game.save_game(false)
	Game.office = SmaOffice.create_state()
	Game.load_game()
	await get_tree().process_frame
	if not SmaOffice.is_displayed(Game.office, "espresso_bar"):
		failures.append("purchased office furniture did not persist across save/load")

	main._on_office_hotspot("shop", {})
	await get_tree().process_frame
	var shop_dlg: SmaOfficePopupDialog = null
	for child in main.get_children():
		if child is SmaOfficePopupDialog:
			shop_dlg = child
			break
	if shop_dlg == null or shop_dlg.mode != "shop":
		failures.append("shop hotspot did not open SmaOfficePopupDialog in shop mode")
	else:
		shop_dlg._close()
		await get_tree().process_frame

	# 3. Pixel Diploma / Battle Poster modal & headless PNG export
	var poster := main.open_poster()
	await get_tree().process_frame
	await get_tree().process_frame
	if poster == null or not is_instance_valid(poster):
		failures.append("open_poster() did not instantiate SmaReportPoster")
	else:
		var poster_png := _test_dir.path_join("poster_check.png")
		if not await poster.capture_to_png(poster_png):
			failures.append("SmaReportPoster.capture_to_png failed")
		else:
			var png_img := Image.load_from_file(ProjectSettings.globalize_path(poster_png))
			if png_img == null or png_img.get_width() < 400 or png_img.get_height() < 250:
				failures.append("exported poster PNG dimensions invalid")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(poster_png))
		if poster._saved_user_path != "":
			DirAccess.remove_absolute(ProjectSettings.globalize_path(poster._saved_user_path))
		poster._close()
		await get_tree().process_frame

	# 4. Daily Same-Seed 10-Day Sprint isolation & career restoration
	var had_daily_file := SmaSaveService.exists(Game.daily_records_path)
	var prev_daily_records := Game.daily_records.duplicate(true)
	var career_eq := Game.get_equity()
	var career_rank := Game.get_career_rank()
	var career_exchange := Game.exchange
	Game.shared_daily_code = "2026-11-26"
	main._offer_shared_daily()
	var challenge_screen: SmaChallengesScreen = main._screens["challenges"]
	if main._current_screen != "challenges" or challenge_screen._daily_code_edit == null \
			or challenge_screen._daily_code_edit.text != "2026-11-26":
		failures.append("shared daily date did not open the challenge with a prefilled code")
	if Game.exchange != career_exchange or Game.daily_sprint_active:
		failures.append("opening a share invite replaced the active career")
	Game.shared_daily_code = ""
	var sprint := Game.start_daily_sprint("2026-11-26")
	await get_tree().process_frame
	if not bool(sprint.get("ok", false)) or not Game.daily_sprint_active \
			or String(Game.exchange.state["seed"]) != "daily-2026-11-26":
		failures.append("start_daily_sprint did not launch deterministic daily-2026-11-26 sandbox")
	if not Game.academy_is_tool_unlocked("order.limit") or not Game.academy_is_tool_unlocked("trade.short"):
		failures.append("daily sprint did not unlock advanced trading tools")
	Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 5})
	var rec_status := Game.record_daily_sprint()
	if int(rec_status.get("trades", 0)) < 1 or Game.daily_records.is_empty():
		failures.append("record_daily_sprint did not record trade participation")
	main.navigate("challenges")
	await get_tree().process_frame
	Game.exit_sandbox()
	await get_tree().process_frame
	if Game.daily_sprint_active or Game.sandbox_mode:
		failures.append("exit_sandbox did not clear daily_sprint_active")
	if absf(Game.get_equity() - career_eq) > 0.05 or Game.get_career_rank() != career_rank \
			or not SmaOffice.is_displayed(Game.office, "espresso_bar"):
		failures.append("exiting daily sprint did not cleanly restore career save & office state")
	Game.daily_records = prev_daily_records
	if had_daily_file:
		SmaSaveService.export_to(Game.daily_records_path, {"records": prev_daily_records})
	else:
		SmaSaveService.clear(Game.daily_records_path)


func _check_live_trade_clock(main: SmaMain, failures: Array[String]) -> void:
	main.navigate("trade")
	Game.set_chart_timeframe("1m")
	Game.set_speed(1)
	Game.set_paused(false)
	Game._accum = 0.0
	var original_second := int(Game.exchange.state["second"])
	var remaining := mini(62, SmaExchange.SESSION_SECONDS - 1 - original_second)
	var chart: SmaCandleChart = main._screens["trade"]._chart
	var previous_price := float(chart.candles.back()["c"])
	for elapsed in range(1, remaining + 1):
		for frame in 16:
			Game._advance_live_clock(1.0 / 16.0)
		var second := original_second + elapsed
		if int(Game.exchange.state["second"]) != second \
				or main._clock_label.text != SmaCalendar.session_clock(second):
			failures.append("1× clock did not display simulated second %d" % second)
			break
		var expected_bars := SmaMinuteSeries.minute_index_for_second(second) + 1
		if chart.candles.size() != expected_bars \
				or not chart.title_text.ends_with(I18n.t("chart.nextMinute", {"seconds": 60 - second % 60})):
			failures.append("1m chart went out of sync at simulated second %d" % second)
			break
		var price := float(chart.candles.back()["c"])
		if price == previous_price:
			failures.append("1m candle price stayed flat at simulated second %d" % second)
			break
		previous_price = price
	var before_slow_frames := int(Game.exchange.state["second"])
	Game._accum = 0.0
	for frame in 5:
		Game._last_clock_frame_usec = Time.get_ticks_usec() - 200000
		Game._process(0.01)
	if int(Game.exchange.state["second"]) != before_slow_frames + 1:
		failures.append("1× clock slowed down when the engine capped its frame delta")
	Game._last_clock_frame_usec = Time.get_ticks_usec() - 5000000
	Game._process(0.01)
	if int(Game.exchange.state["second"]) != before_slow_frames + 1:
		failures.append("clock jumped after the game was suspended")
	Game.set_paused(true)
	var paused_time := main._clock_label.text
	var paused_bar: Dictionary = chart.candles.back().duplicate()
	Game._advance_live_clock(2.0)
	if main._clock_label.text != paused_time or chart.candles.back() != paused_bar:
		failures.append("pausing did not freeze the live clock and candle")


func _check_trade_language_draft(main: SmaMain, failures: Array[String]) -> void:
	var ticket: SmaTradeScreen = main._screens["trade"]
	var original := ticket.capture_draft()
	var locale: String = I18n.locale
	ticket._on_side("sell")
	# Before u19/s1 is read, selecting stop should remain blocked at market.
	ticket._on_type("stop")
	if ticket._order_type != "market":
		failures.append("locked stop order type should not activate before u19/s1")
	ticket._qty.get_line_edit().text = "27"
	I18n.toggle()
	ticket = main._screens["trade"]
	var side := ticket._side_group.get_pressed_button()
	var order_type := ticket._type_group.get_pressed_button()
	if ticket._qty.value != 27 \
			or side == null or side.text != I18n.t("trade.sell") \
			or order_type == null or order_type.text != I18n.t("trade.market"):
		failures.append("language switch discarded the trade order draft")
	I18n.set_locale(locale)
	ticket = main._screens["trade"]
	ticket.restore_draft(original)


func _check_trade_stop_language_draft(main: SmaMain, failures: Array[String]) -> void:
	var ticket: SmaTradeScreen = main._screens["trade"]
	var original := ticket.capture_draft()
	var locale: String = I18n.locale
	ticket._on_side("sell")
	ticket._on_type("stop")
	# Leave the edits in the LineEdits, as when the player switches without pressing Enter.
	ticket._qty.get_line_edit().text = "27"
	ticket._stop_price.get_line_edit().text = "41.25"
	I18n.toggle()
	ticket = main._screens["trade"]
	var side := ticket._side_group.get_pressed_button()
	var order_type := ticket._type_group.get_pressed_button()
	if ticket._qty.value != 27 or ticket._stop_price.value != 41.25 \
			or side == null or side.text != I18n.t("trade.sell") \
			or order_type == null or order_type.text != I18n.t("trade.stop") \
			or not ticket._stop_row.visible:
		failures.append("language switch discarded the unlocked stop trade order draft")
	I18n.set_locale(locale)
	ticket = main._screens["trade"]
	ticket.restore_draft(original)


func _check_opening_gap(main: SmaMain, failures: Array[String]) -> void:
	# Earlier checks can leave several queued story scenes after the close.
	for line in 128:
		if not Game.narrative.is_active():
			break
		if Game.narrative.current_view().get("type") == "choice":
			Game.narrative.choose(0)
		else:
			Game.narrative.advance()
	var legacy := SmaSaveService.read(Game.save_path)
	var corrupt := legacy.duplicate(true)
	corrupt["intro"]["risk"]["openBasis"] = -1.0
	if not Game._decode_save(corrupt).is_empty():
		failures.append("a corrupt first-trade risk tracker was accepted")
	legacy.erase("openingGap")
	legacy["intro"].erase("risk")
	legacy["intro"]["review"].erase("maxOpenLoss")
	if Game._decode_save(legacy).is_empty():
		failures.append("a completed beta-02.1 save could not unlock the new chapter")
	main.navigate("dashboard")
	var entry := main.find_child("OpeningGapEntry", true, false) as Button
	if entry == null or entry.disabled or entry.focus_mode != Control.FOCUS_ALL:
		failures.append("dashboard did not offer a keyboard-accessible assessment entry")
		return
	Game.set_paused(false)
	var career: Dictionary = JSON.parse_string(JSON.stringify(Game.exchange.to_dict()))
	entry = main.find_child("OpeningGapEntry", true, false) as Button
	entry.pressed.emit()
	if not Game.opening_gap_active or main._current_screen != "opening_gap":
		failures.append("opening-gap entry did not navigate to the chapter")
		return
	Game._advance_live_clock(3.0)
	Game.step_minute()
	if JSON.parse_string(JSON.stringify(Game.exchange.to_dict())) != career or main._topbar.visible:
		failures.append("the chapter did not suspend the career clock and controls")
	main.navigate("dashboard")
	if Game.paused or Game.opening_gap_active:
		failures.append("leaving the chapter did not preserve the running clock")
	Game.set_paused(true)
	main.navigate("opening_gap")
	if not Game.apply_opening_gap(0, GapStage.BRIEFING, "advance") \
			or not _resume_gap(main, GapStage.OPEN):
		failures.append("opening quotes could not be resumed")
		return

	var saved_path := Game.save_path
	Game.save_path = saved_path.path_join("invalid-slot.json")
	var failed_order := Game.apply_opening_gap(0, GapStage.OPEN, "confirm", "buy")
	Game.save_path = saved_path
	if failed_order or Game.opening_gap["attempts"][0]["stage"] != GapStage.OPEN:
		failures.append("a failed write consumed the opening decision")
	var screen: SmaOpeningGapScreen = main._screens["opening_gap"]
	await _check_v15_charts(screen, "opening_gap", 1, failures)
	var buy := screen.find_child("Choice_buy", true, false) as Button
	var confirm := screen.find_child("ConfirmDecision", true, false) as Button
	if buy == null or confirm == null or confirm.visible or buy.focus_mode != Control.FOCUS_ALL:
		failures.append("opening decision controls did not render correctly")
		return
	buy.button_pressed = true
	buy.pressed.emit()
	if not confirm.visible or confirm.focus_mode != Control.FOCUS_ALL:
		failures.append("the preview did not enable keyboard confirmation")
	I18n.toggle()
	screen = main._screens["opening_gap"]
	buy = screen.find_child("Choice_buy", true, false) as Button
	confirm = screen.find_child("ConfirmDecision", true, false) as Button
	if buy == null or not buy.button_pressed or confirm == null or not confirm.visible \
			or Game.opening_gap["attempts"][0]["stage"] != GapStage.OPEN:
		failures.append("language switch discarded or submitted the opening decision draft")
		return
	confirm.pressed.emit()
	if Game.apply_opening_gap(0, GapStage.OPEN, "confirm", "sell") \
			or not _resume_gap(main, GapStage.DECIDED):
		failures.append("confirmed decision was not persisted exactly once")
		return
	if not Game.apply_opening_gap(0, GapStage.DECIDED, "advance") \
			or not _resume_gap(main, GapStage.INTRADAY) \
			or not Game.apply_opening_gap(0, GapStage.INTRADAY, "advance") \
			or not _resume_gap(main, GapStage.CLOSED):
		failures.append("the intraday or close reveal could not be resumed")
		return
	var review := main.find_child("Reflection", true, false) as LineEdit
	var outcome := main.find_child("ExitOutcome", true, false) as OptionButton
	if review == null or outcome == null:
		failures.append("the closing reflection or exit-condition assessment was not displayed")
		return
	outcome.select(1)
	var draft_text := "Adding at the open used more cash and crossed my risk budget."
	review.text = draft_text
	I18n.toggle()
	review = main.find_child("Reflection", true, false) as LineEdit
	outcome = main.find_child("ExitOutcome", true, false) as OptionButton
	var submit_review := main.find_child("SaveReflection", true, false) as Button
	if review == null or review.text != draft_text or outcome == null or outcome.selected != 1 \
			or submit_review == null or submit_review.disabled:
		failures.append("language switch discarded the opening-gap review draft")
		return
	review.text_submitted.emit(review.text)
	if not SmaOpeningGap.is_complete(Game.opening_gap) \
			or not Game.apply_opening_gap(0, GapStage.REVIEWED, "compare") \
			or not Game.apply_opening_gap(1, GapStage.BRIEFING, "advance") \
			or not Game.apply_opening_gap(1, GapStage.OPEN, "confirm", "hold") \
			or not Game.apply_opening_gap(1, GapStage.DECIDED, "advance") \
			or not Game.apply_opening_gap(1, GapStage.INTRADAY, "advance") \
			or not _resume_gap(main, GapStage.CLOSED):
		failures.append("the comparison was not playable or persisted")
		return
	if Game.opening_gap["attempts"][0]["action"] != "buy" \
			or Game.opening_gap["attempts"][0]["exitOutcome"] != "triggered" \
			or Game.opening_gap["attempts"][1]["action"] != "hold" \
			or JSON.parse_string(JSON.stringify(Game.exchange.to_dict())) != career:
		failures.append("the comparison changed the first result or the career account")
	await _check_gap_layout(main, failures)
	main.navigate("dashboard")


func _resume_gap(main: SmaMain, expected: int) -> bool:
	if not Game.load_game() or Game.opening_gap.is_empty():
		return false
	main.navigate("opening_gap")
	return Game.opening_gap_active and Game.opening_gap["attempts"].back()["stage"] == expected


func _check_gap_layout(main: SmaMain, failures: Array[String]) -> void:
	var window := get_window()
	var original_size := window.size
	var original_scale := window.content_scale_factor
	var original_locale: String = I18n.locale
	for locale in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		for resolution in [Vector2i(1280, 800), Vector2i(1920, 1200), Vector2i(2560, 1600)]:
			window.size = resolution
			window.content_scale_factor = SmaDisplay.resolve_ui_scale("1.25", resolution)
			for frame in 3:
				await get_tree().process_frame
			var screen: SmaOpeningGapScreen = main._screens["opening_gap"]
			if screen._splits.size() != 2 or screen._body.get_global_rect().end.x > screen.get_global_rect().end.x + 1.0:
				failures.append("comparison layout clips at %s (%s)" % [resolution, locale])
	window.size = original_size
	window.content_scale_factor = original_scale
	I18n.set_locale(original_locale)


func _check_black_friday(main: SmaMain, failures: Array[String]) -> void:
	Game.set_player_name("林小望")
	if Game.display_player_name() != "林小望":
		failures.append("custom trainee name did not apply")
	var obj: Dictionary = Game.current_objective()
	if String(obj.get("title", "")).is_empty() or String(obj.get("target", "")).is_empty():
		failures.append("global objective tracker returned empty objective")
	if Game.side_comments().is_empty():
		failures.append("expected at least one non-blocking mentor side-comment")
	if not Game.black_friday_unlocked():
		failures.append("black friday campaign should unlock when fund is active")
		return
	main.navigate("black_friday")
	await _walk_opening_dialogue(main)
	await get_tree().process_frame
	if not Game.black_friday_active or Game.black_friday.is_empty():
		failures.append("black friday campaign did not enter cleanly")
		return
	var BfStage := SmaBlackFriday.Stage
	if not Game.apply_black_friday(0, BfStage.BRIEFING, "advance") \
			or not Game.apply_black_friday(0, BfStage.OPEN_0930, "confirm_open", "protect") \
			or not Game.apply_black_friday(0, BfStage.AFTER_0930, "advance") \
			or not Game.apply_black_friday(0, BfStage.CRUNCH_1100, "confirm_crunch", "protect") \
			or not Game.apply_black_friday(0, BfStage.AFTER_1100, "advance") \
			or not Game.apply_black_friday(0, BfStage.CLOSED, "review",
				"Liquidity buffers must be planned before panic strikes."):
		failures.append("black friday attempt 1 could not complete")
		return
	await _walk_opening_dialogue(main)
	main._screens.black_friday.refresh("chart")
	await _check_v15_charts(main._screens.black_friday, "black_friday", 1, failures)
	if String(Game.narrative.flags.get("crisis_choice", "")) != "protect":
		failures.append("black friday attempt 1 did not write crisis_choice into narrative flags")
	if not Game.apply_black_friday(0, BfStage.REVIEWED, "compare") \
			or not Game.apply_black_friday(1, BfStage.BRIEFING, "advance") \
			or not Game.apply_black_friday(1, BfStage.OPEN_0930, "confirm_open", "gate") \
			or not Game.apply_black_friday(1, BfStage.AFTER_0930, "advance") \
			or not Game.apply_black_friday(1, BfStage.CRUNCH_1100, "confirm_crunch", "gate") \
			or not Game.apply_black_friday(1, BfStage.AFTER_1100, "advance"):
		failures.append("black friday comparison attempt 2 failed")
		return
	if not Game.load_game() or not SmaBlackFriday.is_complete(Game.black_friday) \
			or Game.display_player_name() != "林小望":
		failures.append("black friday state or playerName did not survive save/load")
	var capstone_progress: Dictionary = Game.academy["units"].get("u32", {})
	Game.academy["units"].erase("u32")
	if not Game.has_opening_desk() or Game.is_unit_complete("u32") \
			or Game.current_objective()["target"] != "fund":
		failures.append("Black Friday handoff without u32: opening=%s capstone=%s target=%s" % [
			Game.has_opening_desk(), Game.is_unit_complete("u32"), Game.current_objective()["target"]])
	var new_career: bool = Game.exchange.state.get("openingPreview", false)
	Game.exchange.state["openingPreview"] = false
	if Game.current_objective()["target"] != "academy":
		failures.append("a legacy career must still offer the u32 graduation goal")
	Game.exchange.state["openingPreview"] = new_career
	Game.academy["units"]["u32"] = capstone_progress
	var report := Game.graduation_report()
	if String(report.get("playerName", "")) != "林小望" or float(report.get("equity", 0.0)) <= 0.0:
		failures.append("graduation report card did not compute expected fields")
	var report_path := Game.save_path.get_basename() + "-report.json"
	if not Game.export_graduation_report(report_path) \
			or SmaSaveService.import_from(report_path).get("playerName", "") != "林小望":
		failures.append("graduation report JSON export failed")
	SmaSaveService.clear(report_path)
	# Verify tabbed dense screens render cleanly across all tabs.
	main.navigate("fund")
	await get_tree().process_frame
	var fund_screen: SmaFundScreen = main._screens["fund"]
	for tab in ["overview", "quant", "clients", "risk"]:
		fund_screen._active_tab = tab
		fund_screen.refresh("tab")
		if fund_screen._body.get_child_count() == 0:
			failures.append("fund tab did not render: %s" % tab)
	main.navigate("career")
	await get_tree().process_frame
	var career_screen: SmaCareerScreen = main._screens["career"]
	for tab in ["promotion", "tasks", "certs"]:
		career_screen._active_tab = tab
		career_screen.refresh("tab")
		if career_screen._body.get_child_count() == 0:
			failures.append("career tab did not render: %s" % tab)
	main.navigate("multiasset")
	await get_tree().process_frame
	var ma_screen: SmaMultiAssetScreen = main._screens["multiasset"]
	for tab in ["bonds", "fx", "commodities", "crypto"]:
		ma_screen._active_tab = tab
		ma_screen.refresh("tab")
		if ma_screen._body.get_child_count() == 0:
			failures.append("multiasset tab did not render: %s" % tab)
	main.navigate("dashboard")
	await get_tree().process_frame


func _check_v12_instrument_charts(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("v12-instruments.json")
	Game.new_game("v12-instruments")
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.exchange.state["dayIndex"] = 70
	Game._last_day = 70
	var window := get_window()
	var original_size := window.size
	var original_locale := I18n.locale
	window.size = Vector2i(390, 720)
	for locale in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		main.navigate("multiasset", true)
		var desk: SmaMultiAssetScreen = main._screens["multiasset"]
		for asset: Array in [["bonds", "gov10"], ["fx", "GBPUSD"], ["commodities", "oil"], ["crypto", "ETH"]]:
			desk._active_tab = asset[0]
			desk.refresh("v12-2")
			await get_tree().process_frame
			var line: HBoxContainer = desk._quote_rows.get(asset[1])
			if line == null or not line.get_child(0) is Button:
				failures.append("instrument chart selector missing for " + asset[1])
				continue
			var chooser := line.get_child(0) as Button
			chooser.pressed.emit()
			await get_tree().process_frame
			var expected := Game.multiasset_history(asset[0], asset[1])
			if not chooser.button_pressed or desk._history_chart.values != expected["values"] \
					or desk._history_chart.x_labels != expected["dates"]:
				failures.append("instrument chart did not follow row selection for " + asset[1])
			_check_mobile_width(desk, main.size.x, locale + " chart " + asset[0], failures)
		main.navigate("futures", true)
		var futures: SmaFuturesScreen = main._screens["futures"]
		if Game.futures_rows().is_empty() and not Game.open_future("APLA", 30, "long", 1)["ok"]:
			failures.append("futures chart fixture could not open a live position")
		futures.select_ticker("APLA")
		await get_tree().process_frame
		await get_tree().process_frame
		if futures._spot_chart == null or futures._spot_chart.values.size() != 60 \
				or futures._margin_gauge == null or futures._margin_gauge.value <= 0.0 \
				or futures._basis_label.text.is_empty():
			failures.append("futures spot chart or margin gauge did not render")
		_check_mobile_width(futures, main.size.x, locale + " futures chart", failures)
	window.size = original_size
	I18n.set_locale(original_locale)


func _check_line_chart_cursor(failures: Array[String]) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(360, 220)
	add_child(viewport)
	var scroll := ScrollContainer.new()
	scroll.size = Vector2(360, 220)
	viewport.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	var chart := SmaLineChart.new()
	column.add_child(chart)
	var trailing := Control.new()
	trailing.custom_minimum_size.y = 400
	column.add_child(trailing)
	chart.set_series([100.0, 105.0, 97.0, 112.0])
	chart.set_x_labels(["2026-01-05", "2026-01-06", "2026-01-07", "2026-01-08"], "Equity")
	chart.set_overlay_series([100.0, 102.0, 98.0, 110.0], Color.YELLOW, "MKT")
	chart.set_second_overlay_series([100.0, 101.0], Color.HOT_PINK)
	await get_tree().process_frame
	await get_tree().process_frame
	var plot := chart._plot_rect()
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(lerpf(plot.position.x, plot.end.x, 2.0 / 3.0), 70.0)
	chart._gui_input(motion)
	if chart._hover_index != 2 or chart._readout_rows(2)[0] != "2026-01-07" \
			or chart._readout_rows(2).size() != 5 or not chart._readout_rows(2)[4].contains("-$1.00"):
		failures.append("line chart did not line up dates, primary values and overlapping benchmark")
	motion.position.x = -50
	chart._gui_input(motion)
	if chart._hover_index != 0:
		failures.append("line chart did not clamp the left coordinate")
	motion.position.x = 500
	chart._gui_input(motion)
	if chart._hover_index != 3:
		failures.append("line chart did not clamp the right coordinate")
	chart.mouse_exited.emit()
	if chart._hover_index != -1:
		failures.append("line chart mouse exit did not clear the crosshair")
	var tap := InputEventScreenTouch.new()
	tap.index = 0
	tap.position = Vector2(plot.position.x + 4.0, 72.0)
	for expected: int in [0, -1]:
		tap.pressed = true
		chart._gui_input(tap)
		tap.pressed = false
		chart._gui_input(tap)
		if chart._hover_index != expected:
			failures.append("a repeated touch did not toggle the line chart selection")
	tap.pressed = true
	chart._gui_input(tap)
	var drag := InputEventScreenDrag.new()
	drag.position = tap.position + Vector2(0.0, 36.0)
	chart._gui_input(drag)
	tap.pressed = false
	chart._gui_input(tap)
	if chart._hover_index != -1:
		failures.append("dragging across the chart was mistaken for a tap")
	var wheel := InputEventMouseButton.new()
	wheel.position = Vector2(120.0, 80.0)
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.factor = 1.0
	viewport.push_input(wheel, true)
	await get_tree().process_frame
	if scroll.scroll_vertical <= 0:
		failures.append("line chart intercepted the parent scroll wheel")
	chart.set_series([8.0])
	chart.set_x_labels([])
	chart._gui_input(motion)
	if chart._hover_index != 0 or chart._readout_rows(0)[0] != "#1/1":
		failures.append("line chart single point does not expose the discrete index")
	chart.set_series([])
	chart._gui_input(motion)
	if chart._hover_index != -1:
		failures.append("empty line chart retained a sample index")
	chart.set_series([1.0, 2.0])
	chart.interactive = false
	chart._gui_input(motion)
	if chart._hover_index != -1 or chart.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		failures.append("static line chart accepts pointer input")
	viewport.queue_free()


func _check_core_quality_wps(main: SmaMain, failures: Array[String]) -> void:
	# Test the toolbar and each nested flow at both desktop resolutions.
	var window := get_window()
	var orig_size := window.size
	var orig_scale := window.content_scale_factor
	var orig_locale: String = I18n.locale
	var orig_office_mode := Game.pixel_office_mode()
	Game.set_pixel_office_mode("auto")
	main.navigate("market")
	for dimensions in [Vector2i(1440, 900), Vector2i(1280, 720)]:
		window.size = dimensions
		window.content_scale_factor = 1.0
		for locale in ["zh_CN", "en"]:
			I18n.set_locale(locale)
			for _frame in 3:
				await get_tree().process_frame
			var tag := "%s %s" % [dimensions, locale]
			var bar := main._topbar
			if bar == null or not bar.is_visible_in_tree():
				failures.append("topbar missing at " + tag)
				continue
			if bar.size.y > 68.0:
				failures.append("%s topbar height %.1f exceeds 68 px" % [tag, bar.size.y])
			if bar.find_child("ToastHistoryButton", true, false) == null:
				failures.append("topbar missing ToastHistoryButton at " + tag)
			for flow: HFlowContainer in bar.find_children("*", "HFlowContainer", true, false):
				if flow.get_line_count() != 1:
					failures.append("%s topbar flow %s has %d rows" % [tag, flow.name, flow.get_line_count()])
				for child in flow.get_children():
					if child is Control and child.is_visible_in_tree() \
							and not bar.get_global_rect().grow(1.0).encloses(child.get_global_rect()):
						failures.append("%s topbar control %s exceeds the toolbar bounds" % [tag, child.name])
			for metric: Control in main._top_metric_pills.values():
				if not metric.is_visible_in_tree():
					failures.append("topbar metric hidden at " + tag)
			print("DESKTOP TOPBAR %dx%d %s height=%.1f" % [dimensions.x, dimensions.y, locale, bar.size.y])

	# 2. WP-2: Trade submit button visible without scrolling at 1440x900 and 1280x720
	I18n.set_locale("zh_CN")
	main.navigate("trade")
	var trade_scr: SmaTradeScreen = main._screens["trade"]
	for res: Vector2i in [Vector2i(1440, 900), Vector2i(1280, 720)]:
		window.size = res
		window.content_scale_factor = 1.0
		for _f in 3:
			await get_tree().process_frame
		var sub_rect := trade_scr._submit_button.get_global_rect()
		if sub_rect.end.y > main.size.y + 1.0:
			failures.append("trade submit button clipped below viewport at %s: end_y=%.1f vs %.1f" % [
				res, sub_rect.end.y, main.size.y])
	# Verify pixel office banner 3-mode behavior
	main.navigate("dashboard")
	window.size = Vector2i(1440, 900)
	for _f in 2:
		await get_tree().process_frame
	if main._office_banner != null and main._office_banner.compact_mode:
		failures.append("auto pixel office mode should expand on 1440x900 dashboard")
	main.navigate("market")
	for _f in 2:
		await get_tree().process_frame
	if main._office_banner != null and not main._office_banner.compact_mode:
		failures.append("auto pixel office mode should use compact strip on data screens")
	Game.set_pixel_office_mode("hidden")
	await get_tree().process_frame
	if main._office_banner != null and main._office_banner.visible:
		failures.append("hidden pixel office mode left office banner visible")
	Game.set_pixel_office_mode(orig_office_mode)
	window.size = orig_size
	window.content_scale_factor = orig_scale
	I18n.set_locale(orig_locale)
	for _f in 2:
		await get_tree().process_frame

	# 3. WP-1: FIFO toast queue & history cap
	main._clear_toasts()
	for i in range(24):
		main.show_toast("WP toast %d" % i)
	if main._recent_toasts.size() != 20:
		failures.append("toast history should keep recent 20 messages, got %d" % main._recent_toasts.size())
	main._clear_toasts()
	if not main._toast_queue.is_empty() or not main._recent_toasts.is_empty():
		failures.append("clear_toasts did not reset toast queue and history")

	# 4. WP-6.1: Academy playable micro-drill prominence + idempotent XP / practice award
	var saved_u1: Dictionary = Game.academy.get("units", {}).get("u1", {}).duplicate(true)
	var saved_u2: Dictionary = Game.academy.get("units", {}).get("u2", {}).duplicate(true)
	SmaAcademy.ensure_unit(Game.academy, "u1")["completed"] = true
	SmaAcademy.ensure_unit(Game.academy, "u2")["completed"] = true
	main.navigate("academy")
	await get_tree().process_frame
	var acad: SmaAcademyScreen = main._screens["academy"]
	acad._select_unit("u3")
	await get_tree().process_frame
	var drill_card := acad._content.find_child("AcademyUnitDrill_stop_discipline", true, false)
	if drill_card == null:
		failures.append("u3 did not display AcademyUnitDrill_stop_discipline card")
	else:
		if drill_card.get_index() > 4:
			failures.append("u3 micro-drill card should appear above lesson text, got index %d" % drill_card.get_index())
	var saved_drills: Dictionary = Game.academy.get("drills", {}).duplicate(true)
	var saved_milestones: Dictionary = Game.academy.get("milestones", {}).duplicate(true)
	var saved_xp_awards: Dictionary = Game.academy.get("xpAwards", {}).duplicate(true)
	var saved_xp := int(Game.academy.get("xp", 0))
	var saved_u3: Dictionary = Game.academy.get("units", {}).get("u3", {}).duplicate(true)
	var saved_u19: Dictionary = Game.academy.get("units", {}).get("u19", {}).duplicate(true)
	Game.academy["milestones"].erase("scenarioDrills")
	Game.academy["xpAwards"].erase("drill:stop_discipline:first")
	Game.academy["xpAwards"].erase("drill:stop_discipline:compare")
	SmaAcademy.ensure_unit(Game.academy, "u3")["practiceDone"] = true
	SmaAcademy.ensure_unit(Game.academy, "u19")["practiceDone"] = true
	var d_run1 := SmaScenarioDrills.create("stop_discipline", 1)
	SmaScenarioDrills.choose(d_run1, "honor_stop")
	for _s in 6:
		SmaScenarioDrills.advance(d_run1)
	Game.record_scenario_drill(d_run1)
	if int(Game.academy["xp"]) != saved_xp + SmaScenarioDrills.XP_FIRST_COMPLETE:
		failures.append("completing first drill did not award first-clear XP")
	var d_run2 := SmaScenarioDrills.create("stop_discipline", 2)
	SmaScenarioDrills.choose(d_run2, "average_down")
	for _s in 6:
		SmaScenarioDrills.advance(d_run2)
	Game.record_scenario_drill(d_run2)
	if int(Game.academy["xp"]) != saved_xp + SmaScenarioDrills.XP_FIRST_COMPLETE + SmaScenarioDrills.XP_COMPARE_COMPLETE:
		failures.append("completing compare drill did not award compare XP")
	Game.academy["drills"] = saved_drills
	Game.academy["milestones"] = saved_milestones
	Game.academy["xpAwards"] = saved_xp_awards
	Game.academy["xp"] = saved_xp
	if not saved_u1.is_empty():
		Game.academy["units"]["u1"] = saved_u1
	else:
		Game.academy["units"].erase("u1")
	if not saved_u2.is_empty():
		Game.academy["units"]["u2"] = saved_u2
	else:
		Game.academy["units"].erase("u2")
	if not saved_u3.is_empty():
		Game.academy["units"]["u3"] = saved_u3
	if not saved_u19.is_empty():
		Game.academy["units"]["u19"] = saved_u19

	# 5. WP-6.2: Fund strategy mandate card & bear-stress banner rendering
	main.navigate("fund")
	await get_tree().process_frame
	var fscreen: SmaFundScreen = main._screens["fund"]
	fscreen._active_tab = "overview"
	var prev_stress: Dictionary = Game.fund.get("bearStress", {}).duplicate(true)
	Game.fund["bearStress"] = {"active": true, "marketDropPct": -9.4, "lastWaveDay": 0, "wavesTriggered": 1}
	fscreen.refresh("wp6")
	await get_tree().process_frame
	if fscreen._body.find_child("FundStrategyMandate", true, false) == null:
		failures.append("fund overview did not render FundStrategyMandate card")
	if fscreen._body.find_child("FundBearStressBanner", true, false) == null:
		failures.append("fund overview did not render FundBearStressBanner under bear stress")
	Game.fund["bearStress"] = prev_stress
	fscreen.refresh("wp6")
	main.navigate("dashboard")
	await get_tree().process_frame


func _check_v11_live_office_and_milestones(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("v11-live-office.json")
	Game.new_game("v11-live-office")
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	for id: String in Game.narrative.stories:
		if id not in SmaStoryService.MILESTONE_ARCS:
			Game.narrative.seen[id] = true
	var seed := String(Game.exchange.state["seed"])
	var day := 2
	var before := String(SmaMacro.snapshot(day - 1, seed)["regime"])
	var macro := SmaMacro.snapshot(day, seed)
	while day < 400 and (macro["regime"] not in ["inflation", "slowdown"] or macro["regime"] == before):
		day += 1
		before = String(macro["regime"])
		macro = SmaMacro.snapshot(day, seed)
	if day >= 400:
		failures.append("live office fixture could not find a macro transition")
		return
	Game.exchange.state["dayIndex"] = day - 1
	Game._last_day = day - 1
	Game.exchange.state["second"] = SmaExchange.SESSION_SECONDS - 1
	Game._start_fast_forward(1)
	Game._advance_steps(1, false)
	var macro_arc := SmaStoryService.MACRO_ARC
	var queued: Dictionary = Game.narrative.flags.get(macro_arc, {})
	if Game.is_story_paused() or not Game.is_fast_forwarding() or queued.is_empty() or queued.get("started", true):
		failures.append("actual fast-forward close did not queue the macro transition without pausing")
		Game.cancel_fast_forward()
		return
	Game.scenario_drill_active = true
	Game.cancel_fast_forward()
	if Game.is_story_paused():
		failures.append("ending fast-forward inside a drill interrupted the drill")
	Game.scenario_drill_active = false
	for mode in ["sandbox_mode", "daily_sprint_active", "opening_gap_active", "black_friday_active"]:
		Game.set(mode, true)
		if Game._offer_milestone_story() or Game.is_story_paused():
			failures.append("pending milestone opened inside " + mode)
		Game.set(mode, false)
	if not Game.load_game() or not Game._offer_milestone_story() or Game.narrative.active_id != macro_arc:
		failures.append("saved pending macro transition did not open from the main career")
		return
	Game.set_paused(true)
	var macro_line := String(Game.narrative.current_view()["text"])
	if not macro_line.contains(SmaFormat.pct_plain(float(macro["policyRate"]), 1)) \
			or not macro_line.contains(SmaFormat.pct_plain(float(macro["inflation"]), 1)) \
			or not macro_line.contains(I18n.t(SmaMacro.regime_key(String(macro["regime"])))) or "{" in macro_line:
		failures.append("macro story does not render the economic readings from its trigger day")
	var points := SmaMindset.discipline_points(Game.career["mindset"], day - 1, day)
	var academy_xp := int(Game.academy["xp"])
	var macro_path: Dictionary = JSON.parse_string(JSON.stringify(SmaSaveCodec.build_payload(Game, 1)))
	await _choose_milestone_in_ui(main, 0)
	if int(Game.academy["xp"]) != academy_xp + 40:
		failures.append("macro yield comparison did not award Academy XP")
	Game._apply_loaded_save(Game._decode_save(macro_path))
	Game.set_paused(true)
	await _choose_milestone_in_ui(main, 1)
	if SmaMindset.discipline_points(Game.career["mindset"], day - 1, day) != points + 1:
		failures.append("macro hedge plan did not award one discipline point")
	Game.career["mindset"]["state"] = "calm"
	Game.state_changed.emit("story_choice")
	var banner := main._office_banner
	if not Game.desk_intelligence().any(func(card: Dictionary): return card["tipKey"] == "pixelOffice.reaction.discipline") \
			or Game.is_story_paused():
		failures.append("calm with a same-day discipline point did not produce non-modal praise")
	Game.career["mindset"]["state"] = "tilted"
	if Game.desk_intelligence().any(func(card: Dictionary): return card["tipKey"] == "pixelOffice.reaction.discipline"):
		failures.append("trading floor praises discipline while the player is tilted")
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	Game.intro["complete"] = true
	if not Game.create_fund({"name": "Live Office Fund", "strategy": "macro"}).get("ok", false):
		failures.append("could not open the milestone fund fixture")
		return
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	Game.fund["bearStress"]["active"] = true
	Game.set_show_pixel_office(true)
	main.navigate("dashboard", true)
	banner = main._office_banner
	if banner._mentor_tip_info(false).get("tipKey") != "pixelOffice.reaction.bear.macro":
		failures.append("macro fund did not receive its strategy-specific bear pressure tip")
	var stress_sky := banner._sky_bands(false, 0.0)
	Game.fund["bearStress"]["active"] = false
	if stress_sky == banner._sky_bands(false, 0.0):
		failures.append("bear pressure did not tint the office skyline")
	var client: Dictionary = Game.fund["clients"][0]
	client["trust"] = 62.0
	client["request"] = {"units": 500.0, "requestedDay": day, "dueDay": day + 4, "reason": "bearMarket"}
	var lp_path: Dictionary = JSON.parse_string(JSON.stringify(SmaSaveCodec.build_payload(Game, 1)))
	var reputation := int(Game.career["reputation"])
	if not Game.fund_settle_redemption(String(client["id"])).get("ok", false) \
			or Game.narrative.active_id != SmaStoryService.BEAR_ARC:
		failures.append("settling the last real bear redemption did not start the survival story")
		return
	await _choose_milestone_in_ui(main, 0)
	if not is_equal_approx(float(Game.fund["clients"][0]["trust"]), 67.0):
		failures.append("bear-wave letter did not grant 5 LP trust")
	Game._apply_loaded_save(Game._decode_save(lp_path))
	Game.set_paused(true)
	Game.fund_settle_redemption(String(Game.fund["clients"][0]["id"]))
	await _choose_milestone_in_ui(main, 1)
	if not is_equal_approx(float(Game.fund["clients"][0]["trust"]), 65.0) \
			or int(Game.career["reputation"]) != reputation + 2 \
			or SmaMindset.discipline_points(Game.career["mindset"], day - 1, day) != points + 2:
		failures.append("publishing bear-wave stress data did not update trust, reputation and discipline")
	var award_day := day + SmaEndgame.AWARD_INTERVAL
	Game.exchange.state["dayIndex"] = award_day
	Game._last_day = award_day
	Game.celebrate_day = award_day
	if Game.office_new_trophy():
		failures.append("unrelated celebration lit the trophy frame")
	Game.fund["account"]["cash"] += float(Game.fund["initialAum"]) * 0.45
	Game._advance_fund()
	if not Game.office_new_trophy() or not Game._offer_milestone_story() or Game.narrative.active_id != SmaStoryService.TROPHY_ARC:
		failures.append("first actual podium did not activate both the award frame and the trophy story")
		return
	banner = main._office_banner
	var previous_motion := bool(Game.settings["reducedMotion"])
	Game.settings["reducedMotion"] = true
	banner._frame = 0
	var first := banner._trophy_glow()
	banner._frame = 4
	if first <= 0.0 or not is_equal_approx(first, banner._trophy_glow()):
		failures.append("reduced motion did not keep the award frame's light steady")
	Game.settings["reducedMotion"] = false
	var brighter := banner._trophy_glow()
	banner._frame = 12
	if brighter <= banner._trophy_glow():
		failures.append("the live honors frame did not gently pulse after a trophy")
	Game.settings["reducedMotion"] = previous_motion
	var award_path: Dictionary = JSON.parse_string(JSON.stringify(SmaSaveCodec.build_payload(Game, 1)))
	var cash := float(Game.wallet["cash"])
	var lp_trust := float(Game.fund["clients"][0]["trust"])
	var bonds := SmaDeskBonds.ensure_state(Game.career)
	var affinity := SmaDeskBonds.affinity(bonds, "chen_xi")
	await _choose_milestone_in_ui(main, 0)
	if not is_equal_approx(float(Game.wallet["cash"]), cash + 500.0):
		failures.append("trophy research decision did not credit the operating wallet")
	Game._apply_loaded_save(Game._decode_save(award_path))
	Game.set_paused(true)
	await _choose_milestone_in_ui(main, 1)
	if not is_equal_approx(float(Game.fund["clients"][0]["trust"]), minf(lp_trust + 3.0, 100.0)) \
			or SmaDeskBonds.affinity(SmaDeskBonds.ensure_state(Game.career), "chen_xi") != affinity + 6 \
			or not is_equal_approx(float(Game.wallet["cash"]), cash):
		failures.append("trophy dinner did not grant its LP trust and team affinity")
	Game.narrative.set_flag("rival_margin_call", award_day - 4)
	Game.narrative.set_flag(SmaRivals.LEAD_DAY, award_day)
	main._office_banner.refresh_state()
	if not Game.office_rival_reflecting() \
			or Game.desk_intelligence().any(func(card: Dictionary): return card["tipKey"] == "desk.intel.rivalLead") \
			or not main._office_banner._visitor_quip("gu_yan").contains(I18n.t("pixelOffice.reaction.guQuip")):
		failures.append("rival reflection did not replace Gu Yan's aggressive office lines")
	if not Game.save_game(false) or not Game.load_game() or not Game.office_new_trophy() \
			or Game._offer_milestone_story() or Game.is_story_paused() or not Game.office_rival_reflecting():
		failures.append("reload repeated a completed arc or lost the same-day trophy or rival reaction")
	for id: String in SmaStoryService.MILESTONE_ARCS:
		if not bool(Game.narrative.flags.get(id, {}).get("started", false)):
			failures.append("milestone completion flag did not survive v1 reload: " + id)
	Game.exchange.state["dayIndex"] = award_day + 1
	if Game.office_rival_reflecting() or Game.office_new_trophy():
		failures.append("rival's fifth session or trophy day reaction did not expire")


func _choose_milestone_in_ui(main: SmaMain, index: int) -> void:
	for step in 8:
		if not Game.is_story_paused():
			return
		if Game.narrative.current_view().get("type") == "choice":
			var button := main._dialogue._choices.get_child(index) as Button
			button.pressed.emit()
		else:
			main._dialogue._finish_typewriter()
			main._dialogue._continue.pressed.emit()
		await get_tree().process_frame


func _check_v12_derivatives(main: SmaMain, failures: Array[String]) -> void:
	main.navigate("options", true)
	var screen: SmaOptionsScreen = main._screens["options"]
	var card := screen.find_child("OptionPortfolioGreeksCard", true, false)
	var before := Game.option_portfolio_greeks()
	if card == null or before["contractCount"] != 0:
		failures.append("portfolio Greeks do not show the empty options book")
		return
	var chain := Game.option_chain("APLA")
	var contract := SmaOptions.find_contract(chain, "call", float(chain["strikes"][3]), Game.get_day() + 90)
	var order := Game.buy_option("APLA", "call", float(contract["strike"]), int(contract["expiryDay"]), 1)
	if not order.get("ok", false):
		failures.append("portfolio Greeks fixture could not buy a call")
		return
	await get_tree().process_frame
	var after := Game.option_portfolio_greeks()
	var position: Dictionary = Game.option_rows().front()
	var rate := float(Game.macro_snapshot()["policyRate"])
	if after["contractCount"] != 1 or after["netDelta"] <= 0.0 or after["dailyTheta"] >= 0.0 \
			or after["netVega"] <= 0.0 or not is_equal_approx(after["riskRatePct"], rate) \
			or screen._greek_values["netDelta"].text != SmaFormat.num(after["netDelta"], 2) \
			or not screen._greek_values["pricing"].text.contains(SmaFormat.pct_plain(rate, 2)) \
			or not is_equal_approx(float(Game.futures_chain("APLA")["rate"]) * 100.0, rate):
		failures.append("derivatives did not mark from the same policy rate or update portfolio Greeks")
	Game.close_option(String(position["key"]), 1)
	await get_tree().process_frame
	if Game.option_portfolio_greeks()["contractCount"] != 0 \
			or screen._greek_values["netDelta"].text != SmaFormat.num(0.0, 2):
		failures.append("closing an option did not clear the live Greeks totals")


func _check_v12_market_tape(main: SmaMain, failures: Array[String]) -> void:
	var window := get_window()
	var original_size := window.size
	var original_locale := I18n.locale
	Game.select_ticker("APLA")
	var order := Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 2})
	if not order.get("ok", false):
		failures.append("market tape fixture could not execute a player order")
		return
	for dimensions in [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]:
		window.size = dimensions
		for locale in ["zh_CN", "en"]:
			I18n.set_locale(locale)
			main.navigate("trade", true)
			var desk: SmaTradeScreen = main._screens["trade"]
			if dimensions.x == 390:
				desk._select_mobile_tab("positions")
			for frame in 3:
				await get_tree().process_frame
			var context := "V12-4 %s %s" % [dimensions, locale]
			if desk.find_child("OrderBookImbalanceBar", true, false) == null \
					or not desk._imbalance_bar.is_visible_in_tree() \
					or desk.find_child("TimeAndSalesPanel", true, false) == null \
					or not desk._tape_rows[0]["own"].is_visible_in_tree():
				failures.append(context + " missing OBI or the latest player print")
			if not is_equal_approx(desk._imbalance_bar.ratio, float(Game.order_book_imbalance("APLA")["ratio"])):
				failures.append(context + " OBI does not match the exchange")
			if dimensions.x == 390:
				if desk._book_columns.columns != 1:
					failures.append(context + " ladder and prints did not stack")
				_check_mobile_width(desk, main.size.x, context, failures)
				continue
			var button := desk._submit_button
			var rect := button.get_global_rect()
			if not button.is_visible_in_tree() or rect.end.y > main.size.y + 1.0 or rect.end.x > main.size.x + 1.0:
				failures.append(context + " submit button is outside the first screen")
			for flow: HFlowContainer in main._topbar.find_children("*", "HFlowContainer", true, false):
				if flow.get_line_count() != 1:
					failures.append(context + " topbar wrapped")
	window.size = original_size
	I18n.set_locale(original_locale)


func _check_v12_fund_archive(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("v12-fund-archive.json")
	Game.new_game("v12-fund-archive")
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	if not Game.create_fund({"name": "Archive Fund", "strategy": "longOnly"}).get("ok", false):
		failures.append("fund archive fixture could not launch fund")
		return
	await _walk_opening_dialogue(main)
	Game.exchange.state["dayIndex"] = 60
	Game._last_day = 60
	SmaFund.advance_day(Game.fund, Game.exchange, 60)
	main.navigate("fund", true)
	var fund_screen: SmaFundScreen = main._screens["fund"]
	fund_screen._selected_ticker = "APLA"
	fund_screen._active_tab = "overview"
	fund_screen._trade_qty = 1000000
	fund_screen.refresh("v12-5")
	await get_tree().process_frame
	if fund_screen._liquidity_warning == null or not fund_screen._liquidity_warning.is_visible_in_tree():
		failures.append("fund did not surface the market impact of a large order")
	fund_screen._trade_qty = 1
	fund_screen.on_tick()
	if fund_screen._liquidity_warning != null and fund_screen._liquidity_warning.visible:
		failures.append("small fund order still shows a market impact warning")
	Game.save_game(false)
	if not Game.load_game() or Game.fund.get("quarterlyReports", []).size() != 1:
		failures.append("version-one fund save did not restore the quarterly report")
		return
	# Loading a career rebuilds the screen tree. Verify the restored view.
	await get_tree().process_frame
	main.navigate("fund", true)
	fund_screen = main._screens["fund"]
	fund_screen._active_tab = "risk"
	fund_screen.refresh("v12-5")
	await get_tree().process_frame
	var archive := fund_screen.find_child("FundQuarterlyReportsCard", true, false)
	if archive == null or archive.get_child(0).get_child_count() < 3:
		failures.append("fund insights omitted the stored quarterly report")


func _check_v12_trade_workflow(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("v12-trade-workflow.json")
	Game.new_game("v12-trade-workflow")
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.exchange.state["dayIndex"] = 75
	Game._last_day = 75
	var window := get_window()
	var original_size := window.size
	window.size = Vector2i(1440, 900)
	main.open_ticker("APLA")
	var desk: SmaTradeScreen = main._screens["trade"]
	await get_tree().process_frame
	for ticker in ["APLA", "MSFY"]:
		if not Game.is_watched(ticker):
			Game.toggle_watch(ticker)
	_push_trade_key(KEY_BRACKETRIGHT)
	if Game.selected_ticker != "MSFY":
		failures.append("right bracket did not select the next watchlist ticker")
	_push_trade_key(KEY_BRACKETLEFT)
	if Game.selected_ticker != "APLA":
		failures.append("left bracket did not select the previous watchlist ticker")
	var line := desk._qty.get_line_edit()
	line.grab_focus()
	await get_tree().process_frame
	_push_trade_key(KEY_BRACKETRIGHT)
	if Game.selected_ticker != "APLA":
		failures.append("text input did not suppress trade hotkeys")
	line.release_focus()
	main._toggle_shortcuts()
	desk._unhandled_input(_trade_key(KEY_BRACKETRIGHT))
	if Game.selected_ticker != "APLA":
		failures.append("modal did not suppress trade hotkeys")
	main._help_dialog.hide()
	desk._on_side("buy")
	desk._on_type("market")
	_push_trade_key(KEY_L)
	if desk._order_type != "limit":
		failures.append("L did not switch to limit")
	_push_trade_key(KEY_L)
	if desk._order_type != "market":
		failures.append("L did not switch back to market")
	desk._qty.value = 2
	# Exercise shortcuts even with keyboard navigation enabled on the side toggle.
	desk._side_buttons["buy"].focus_mode = Control.FOCUS_ALL
	desk._side_buttons["buy"].grab_focus()
	_push_trade_key(KEY_ENTER, true)
	await get_tree().process_frame
	if Game.get_position_qty("APLA") != 2:
		failures.append("Ctrl+Enter did not run the order button's stock buy")
	await _walk_opening_dialogue(main)
	for ticker in Game.watchlist().duplicate():
		Game.toggle_watch(ticker)
	Game.select_ticker("MSFY")
	_push_trade_key(KEY_BRACKETLEFT)
	if Game.selected_ticker != "APLA":
		failures.append("empty watchlist did not fall back to current holdings")
	desk._on_side("sell")
	desk._qty.value = 2
	_push_trade_key(KEY_ENTER, false, true)
	await get_tree().process_frame
	if Game.get_position_qty("APLA") != 0 or not desk._close_review_card.is_visible_in_tree():
		failures.append("Cmd+Enter did not close the trade and show its micro-review")
	for dimensions in [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]:
		window.size = dimensions
		await get_tree().process_frame
		await get_tree().process_frame
		if dimensions.x == 390:
			desk._select_mobile_tab("order")
			await get_tree().process_frame
			_check_mobile_width(desk, main.size.x, "V12-6 micro-review", failures)
		var submit := desk._submit_button.get_global_rect()
		if not desk._submit_button.is_visible_in_tree() or submit.end.y > main.size.y + 1.0:
			failures.append("micro-review displaced the submit button at %s" % dimensions)
	_push_trade_key(KEY_BRACKETRIGHT)
	if Game.selected_ticker == "APLA" or Game.market_lock_info(Game.selected_ticker).get("locked", false):
		failures.append("no holdings or watchlist did not cycle unlocked symbols")
	desk._open_trade_journal()
	await get_tree().process_frame
	await get_tree().process_frame
	var portfolio: SmaPortfolioScreen = main._screens["portfolio"]
	if main._current_screen != "portfolio" or not portfolio._page_scroll.get_global_rect().intersects(
			portfolio._journal_card.get_global_rect()):
		failures.append("micro-review link missed the portfolio journal")
	window.size = original_size


func _trade_key(code: Key, ctrl: bool = false, meta: bool = false) -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	key.ctrl_pressed = ctrl
	key.meta_pressed = meta
	return key


func _push_trade_key(code: Key, ctrl: bool = false, meta: bool = false) -> void:
	get_viewport().push_input(_trade_key(code, ctrl, meta))


func _check_v13_1(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("v13-chart.json")
	Game.new_game("v13-terminal")
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.exchange.state["dayIndex"] = 75
	Game._last_day = 75
	Game.select_ticker("APLA")
	main.navigate("statements", true)
	await get_tree().process_frame
	await get_tree().process_frame
	var screen: SmaStatementsScreen = main._screens["statements"]
	var chart := screen._financial_chart
	if chart == null or chart._history.size() != 8:
		failures.append("missing eight-quarter financial chart")
		return
	var plot := chart._plot_rect()
	if chart._quarter_at(-80) != 0 or chart._quarter_at(chart.size.x + 80) != 7 \
			or chart._quarter_at(plot.get_center().x) != 4 or chart._readout_rows(7).size() != 7 \
			or chart._readout_rows(0).size() != 5 or chart.mouse_filter != Control.MOUSE_FILTER_PASS:
		failures.append("financial column bounds or relative comparisons invalid")
	var clicked: Array = []
	chart.quarter_clicked.connect(func(i): clicked.append(i))
	var click := InputEventMouseButton.new()
	click.position = plot.position + Vector2(plot.size.x * 0.3125, 20)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	chart.interactive = false
	chart._gui_input(click)
	if not clicked.is_empty():
		failures.append("noninteractive chart accepted a click")
	chart.interactive = true
	chart._gui_input(click)
	await get_tree().process_frame
	await get_tree().process_frame
	chart = screen._financial_chart
	if clicked != [2] or screen._quarter_index != 5 or chart._selected != 2:
		failures.append("statement chart failed to reverse the displayed quarter index")
	var tap := InputEventScreenTouch.new()
	tap.position = chart._plot_rect().get_center()
	tap.pressed = true
	chart._gui_input(tap)
	tap.pressed = false
	tap.position.y += 28.0
	chart._gui_input(tap)
	if screen._quarter_index != 5:
		failures.append("statement scrolling inadvertently selected a quarter")
	tap.pressed = true
	chart._gui_input(tap)
	tap.pressed = false
	chart._gui_input(tap)
	if screen._quarter_index != 3 or (DisplayServer.get_name() == "headless" and screen._financial_chart._hover_index != -1):
		failures.append("quarter tap or headless hover fallback failed")
	var radar := SmaRadarChart.new()
	radar.size = radar.custom_minimum_size
	var north := radar._center() + Vector2.UP * radar._radius()
	if radar._axis_at(north) != -1:
		failures.append("empty radar selected an axis")
	radar.set_data([{}, {}], "", 0.0)
	if radar._axis_at(north) != -1:
		failures.append("two-axis radar selected an axis")
	radar.set_data([{}, {}, {}, {}, {}], "", 0.0)
	for i in 5:
		var motion := InputEventMouseMotion.new()
		motion.position = radar._center() + Vector2.UP.rotated(i * TAU / 5.0) * radar._radius()
		radar._gui_input(motion)
		if radar._hover_axis != i:
			failures.append("radar hover missed axis %d" % i)
	radar.mouse_exited.emit()
	if radar._hover_axis != -1 or radar._axis_at(Vector2.ZERO) != -1:
		failures.append("radar hover did not clear")
	radar.free()


func _check_v13_2(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("v13-research.json")
	Game.new_game("v13-terminal")
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.exchange.state["dayIndex"] = 75
	Game._last_day = 75
	main.navigate("etf", true)
	var etf: SmaEtfScreen = main._screens["etf"]
	etf._selected = "MKT"
	etf.refresh()
	var chart := etf.find_child("EtfComparisonChartCard", true, false) as SmaLineChart
	if chart == null or not chart.overlay_values.is_empty():
		failures.append("MKT must use one line")
	etf._selected = "TECH"
	etf.refresh()
	chart = etf.find_child("EtfComparisonChartCard", true, false)
	var bars: Array = Game.exchange.state["companies"]["TECH"]["series"]["daily"]
	if chart == null or chart.values.size() != 60 or chart.overlay_values.size() != 60 			or chart.values[0] != 0.0 or chart.overlay_values[0] != 0.0 or chart.x_labels[-1] != bars[-1]["d"] 			or not is_equal_approx(chart.values[-1], (bars[-1]["c"] / bars[-60]["c"] - 1.0) * 100):
		failures.append("ETF comparison requires 60 aligned rebased closes")
	etf._holding_rows["NVDO"].get_child(0).pressed.emit()
	if Game.selected_ticker != "NVDO" or main._current_screen != "trade":
		failures.append("ETF holding failed to open trading desk")
	main.navigate("screener", true)
	var screener: SmaScreenerScreen = main._screens["screener"]
	screener._reset()
	var first := screener._rows.keys().slice(0, 10)
	Game.add_to_watchlist([first[0]])
	screener._watch_top.pressed.emit()
	var saved := Game.watchlist()
	screener._watch_results()
	if first.size() != 10 or saved != first or Game.watchlist() != first or not screener._watch_top.disabled:
		failures.append("screener must add only the first ten sorted tickers once")
	Game.add_to_watchlist(["APLA"])
	var last := float(Game.exchange.quote("APLA")["last"])
	Game.add_price_alert("APLA", "above", last * 1.06)
	main.navigate("watchlist", true)
	var watch: SmaWatchlistScreen = main._screens["watchlist"]
	watch.find_child("WatchAlertAPLA", true, false).pressed.emit()
	for child in main.get_children():
		if child is SmaPriceAlertDialog and child._ticker == "APLA":
			child._side_option.select(1)
			child._price_spin.value = last * 0.98
			child._add_alert()
			child._close()
	var entry: Dictionary = watch._watch_rows["APLA"]
	if Game.price_alerts().size() != 2 or entry["spark"]._values.size() != 20 			or entry["gap"].text != I18n.t("watchlist.gap.below", {"gap": SmaFormat.pct(-2.0, 1)}) 			or main._current_screen != "watchlist":
		failures.append("watchlist alert, nearest live gap or 20-day series missing")
	await get_tree().process_frame


func _check_v13_3(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("v13-quant.json")
	Game.new_game("v13-terminal")
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.exchange.state["dayIndex"] = 75
	Game._last_day = 75
	main.navigate("quant", true)
	var lab: SmaQuantScreen = main._screens["quant"]
	lab._mode = "backtest"
	lab._draft = SmaQuant.normalize_config({"ticker": "APLA", "strategy": "smaCross"})
	lab.refresh()
	lab._run()
	var curve := lab.find_child("QuantEquityChart", true, false) as SmaLineChart
	if curve == null or curve.overlay_values.size() != curve.values.size() or curve._readout_rows(1).size() != 5:
		failures.append("missing strategy vs buy-and-hold readout")
	lab.set_mobile_layout(true)
	lab.size.x = 390
	var card := lab.find_child("QuantSignalChartCard", true, false) as Control
	var chart := lab.find_child("QuantSignalChart", true, false) as SmaCandleChart
	if card == null or chart == null:
		failures.append("missing quant preview")
		return
	var toggle := lab.find_child("QuantSignalToggle", true, false) as Button
	toggle.button_pressed = false
	if chart.is_visible_in_tree():
		failures.append("signal preview did not collapse")
	toggle.button_pressed = true
	await get_tree().process_frame
	await get_tree().process_frame
	if not chart.is_visible_in_tree() or chart.candles != lab._result["candles"] or card.get_combined_minimum_size().x > 390:
		failures.append("quant preview exceeds phone or uses stale bars")
	var expected := []
	for trade in lab._result["trades"]:
		expected.append(["buy", trade["entryIndex"]])
		if not trade.get("open", false):
			expected.append(["sell", trade["exitIndex"]])
	if expected.is_empty() or chart.trade_markers.map(func(m): return [m["side"], m["signalIndex"]]) != expected:
		failures.append("backtest fill markers do not match closed and open trades")
	lab.set_mobile_layout(false)


func _check_v13_4(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("v13-drills.json")
	Game.new_game("v13-terminal")
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	Game.intro["complete"] = true
	var ids := SmaScenarioDrills.DRILLS.keys()
	main.navigate("drill", true)
	var screen: SmaDrillScreen = main._screens["drill"]
	for i in ids.size():
		if i == 9:
			if not Game.save_game(false) or not Game.load_game():
				failures.append("nine-drill career failed to reload")
				return
			main.navigate("academy", true)
			var academy: SmaAcademyScreen = main._screens["academy"]
			if academy._drill_header_btn.text != I18n.t("drill.progressBtn", {"done": 9, "total": 12}):
				failures.append("expected 9/12 in legacy career")
			for number in range(1, 31):
				SmaAcademy.ensure_unit(Game.academy, "u" + str(number))["completed"] = true
			for id in ids.slice(9):
				for unit in SmaScenarioDrills.DRILLS[id]["units"]:
					academy._select_unit(unit)
					var card := academy._content.find_child("AcademyUnitDrill_" + id, true, false)
					if card == null or card.get_index() > 5:
						failures.append("missing drill above lesson " + unit)
			main.navigate("drill", true)
			screen = main._screens["drill"]
		var id: String = ids[i]
		var choices: Array = SmaScenarioDrills.DRILLS[id]["choices"]
		for attempt in (2 if i >= 9 else 1):
			screen.open_drill(id)
			screen._choose(choices[attempt])
			for phase in 6:
				screen._next()
			if not screen._run["done"] or SmaScenarioDrills.attempts(Game.academy, id).size() != attempt + 1:
				failures.append("UI drill did not complete " + id)
			await _check_v15_charts(screen, "drill", attempt + 1, failures)
	await get_tree().process_frame
	if not Game.save_game(false) or not Game.load_game() or SmaScenarioDrills.completed_count(Game.academy) != 12:
		failures.append("complete twelve-drill career did not reload")


func _check_v13_5(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("v13-trade.json")
	if not Game.start_sandbox(100000.0, "v13-trade", "normal").get("ok", false):
		failures.append("could not start V13 trade sandbox")
		return
	Game.set_paused(true)
	main.open_ticker("APLA")
	var desk: SmaTradeScreen = main._screens["trade"]
	var chart := desk._chart
	for side in ["buy", "short"]:
		var key := "positions" if side == "buy" else "shorts"
		var order := Game.submit_order({"ticker": "APLA", "type": "market", "side": side, "qty": 4})
		if not order["ok"]:
			failures.append("failed to open " + side + " " + str(order.get("error")))
			continue
		var company: Dictionary = Game.exchange.state["companies"]["APLA"]
		company["haltedUntilDay"] = Game.get_day()
		desk.on_tick()
		var button := desk._position_box.find_child("FlattenPositionBtn", true, false) as Button
		if button == null or not button.disabled:
			failures.append("flatten must be disabled during a halt")
		company.erase("haltedUntilDay")
		desk.on_tick()
		button = desk._position_box.find_child("FlattenPositionBtn", true, false)
		if button == null:
			failures.append("missing flatten button")
			continue
		var ledger: Dictionary = Game.exchange.state["account"][key]
		button.pressed.emit()
		if button.text != I18n.t("trade.flattenConfirm") or not ledger.has("APLA"):
			failures.append("first flatten click should arm only")
		if side == "buy":
			await get_tree().create_timer(3.15).timeout
			if button.text != I18n.t("trade.closeAll"):
				failures.append("flatten timeout did not reset")
			button.pressed.emit()
		button.pressed.emit()
		var direction := "long" if side == "buy" else "short"
		if ledger.has("APLA") or not desk._close_review_card.visible or Game.last_stock_close_review.get("direction") != direction:
			failures.append("flatten did not close and review " + side)
	var last := float(Game.exchange.quote("APLA")["last"])
	chart._left = 12.0
	chart._right = 300.0
	chart._top = 50.0
	chart._price_bottom = 250.0
	chart._low = last - 10.0
	chart._high = last + 10.0
	for side in ["above", "below", "above"]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_RIGHT
		click.pressed = true
		click.position = Vector2(101, 100 if side == "above" else 200)
		chart._gui_input(click)
		if chart._ctx_menu == null or chart._ctx_menu.get_item_index(SmaCandleChart.CONTEXT_ALERT) < 0:
			failures.append("missing chart alert action")
			break
		chart._ctx_menu.id_pressed.emit(SmaCandleChart.CONTEXT_ALERT)
		chart._ctx_menu.hide()
	for invalid in [-1.0, 1000001.0]:
		chart._open_context_menu(Vector2(101, 100), invalid, "", {})
		chart._ctx_menu.id_pressed.emit(SmaCandleChart.CONTEXT_ALERT)
		chart._ctx_menu.hide()
	desk._on_chart_price_action(last, "alert")
	var alerts := Game.price_alerts()
	if alerts.size() != 2 or alerts[0]["side"] != "above" or alerts[1]["side"] != "below" \
			or not is_equal_approx(alerts[0]["price"], SmaFormat.round_to(last + 5, 2)):
		failures.append("chart alerts duplicated or wrong direction")
	var day := SmaCorporate.QUARTER_DAYS * 6
	Game.exchange.state["dayIndex"] = day - 1
	Game.exchange.state["second"] = SmaExchange.SESSION_SECONDS - 1
	if not SmaCorporate.upcoming_actions(Game.exchange.state, "APLA").any(func(e): return e["kind"] == "split"):
		failures.append("missing scheduled split")
	Game.submit_order({"ticker": "APLA", "type": "market", "side": "buy", "qty": 1})
	Game.exchange.advance_second()
	desk._on_timeframe("1D")
	desk.refresh()
	var events: Array = chart._events_by_date.get(SmaCalendar.iso_date(day), [])
	var payments: Array = Game.exchange.state["account"]["dividends"]
	if payments.is_empty() or events.size() < 2 or not events.any(func(e): return e["kind"] == "split" and e["ratio"] == 4.0) \
			or not events.any(func(e): return e["kind"] == "dividend" and e["dps"] == payments[-1]["dps"]):
		failures.append("same-session split and dividend must match the exchange records")
	if not chart.event_markers.any(func(e): return e["kind"] == "earnings"):
		failures.append("daily earnings marker missing")
	desk._on_timeframe("1m")
	if not chart.event_markers.is_empty():
		failures.append("daily markers leaked to minute candles")
	Game.exit_sandbox()


func _check_mobile_dialogs(main: SmaMain, locale: String, failures: Array[String]) -> void:
	var before := failures.size()
	for id in SmaDemoDialog.SUPPORTED + ["glossary", "financials", "palette"]:
		var dialog: Control
		match id:
			"palette": dialog = main.open_command_palette()
			"glossary":
				dialog = SmaGlossaryDialog.new()
				main.add_child(dialog)
				dialog.setup(Game, "stock")
			"financials":
				dialog = SmaFinancialsDialog.new()
				main.add_child(dialog)
				dialog.setup(Game, "APLA")
			_:
				dialog = SmaDemoDialog.new()
				main.add_child(dialog)
				dialog.setup(Game, id)
		for frame in 5:
			await get_tree().process_frame
		var panel: Control = dialog.find_child("DialogPanel", true, false)
		var rect := panel.get_global_rect()
		var tag := "%s %s" % [locale, id]
		if not Rect2(0, 0, 390, 720).encloses(rect) or rect.get_center().distance_to(Vector2(195, 360)) > 1:
			failures.append("Mobile dialog %s off center or clipped %s" % [tag, rect])
		_check_mobile_width(panel, rect.end.x, tag, failures)
		if id == "glossary" and dialog._detail.get_parent().size.y < 150:
			failures.append(tag + " definition viewport too short")
		if id == "palette" and dialog._list_box.get_parent().size.y < 200:
			failures.append(tag + " results viewport too short")
		if id in ["optionPayoff", "strategyPayoff"]:
			var chart: SmaPayoffChart = dialog._payoff_chart if id == "optionPayoff" else dialog._payoff_strategy_chart
			var motion := InputEventMouseMotion.new()
			motion.position = Vector2(-10, 50)
			chart._gui_input(motion)
			if chart._hover_index != 0 or chart._price_text(0) != chart.low_text:
				failures.append(tag + " left sample or start price incorrect")
			var tap := InputEventScreenTouch.new()
			tap.pressed = true
			tap.position = Vector2(chart.size.x + 10, 50)
			chart._gui_input(tap)
			if chart._hover_index != chart.values.size() - 1 or chart._price_text(chart._hover_index) != chart.high_text:
				failures.append(tag + " touch or end price incorrect")
			chart.mouse_exited.emit()
			if chart._hover_index != -1 or chart.mouse_filter != Control.MOUSE_FILTER_PASS:
				failures.append(tag + " cursor exit or scroll propagation incorrect")
		dialog.queue_free()
		await get_tree().process_frame
	if before == failures.size():
		print("MOBILE DIALOGS ", locale, " 4/4, demos ", SmaDemoDialog.SUPPORTED.size())


func _check_v14_actions(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("v14-actions.json")
	Game.new_game("v14-actions")
	await _walk_opening_dialogue(main)
	Game.set_paused(true)
	Game.intro["complete"] = true
	var original := get_window().size
	var lang := I18n.locale
	get_window().size = Vector2i(390, 720)
	for locale in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		main.navigate("flash_trainer", true)
		var flash: SmaFlashTrainerScreen = main._screens["flash_trainer"]
		flash._choose("long")
		for frame in 3:
			await get_tree().process_frame
		var clues: Control = flash.find_child("FlashSetupSignals", true, false)
		if not clues.is_visible_in_tree() or clues.get_child_count() < 2 or clues.get_child_count() > 3:
			failures.append("missing setup clues " + locale)
		_check_mobile_width(flash, 390, locale + " flash result", failures)
		flash._start_new_round()
		if clues.visible or clues.get_child_count() > 0:
			failures.append("setup leaked to a new puzzle")
		for test in [["iv", "drill", "iv_crush"], ["止损", "drill", "stop_discipline"],
				["Beta", "term", "beta"], ["iv", "term", "impliedVolatility"], ["止损", "term", "stopOrder"]]:
			var pal := main.open_command_palette()
			await get_tree().process_frame
			if pal._items.any(func(item): return item.kind in ["term", "drill"]):
				failures.append("learning items in empty search")
			if test[0] == "Beta":
				for id: String in SmaScenarioDrills.DRILLS:
					pal._refresh_results(I18n._lookup("en" if locale == "zh_CN" else "zh_CN", "drill.%s.title" % id))
					if not pal._items.any(func(item): return item.kind == "drill" and item.id == id):
						failures.append("missing bilingual drill " + id)
			pal._search.text = test[0]
			pal._search.text_changed.emit(test[0])
			var index := pal._items.find_custom(func(item): return item.kind == test[1] and item.id == test[2])
			if index < 0:
				failures.append("missing command result " + str(test))
				pal._close()
				await get_tree().process_frame
				continue
			var key := InputEventKey.new()
			key.pressed = true
			key.keycode = KEY_DOWN
			for step in index:
				pal._input(key)
			key.keycode = KEY_ENTER
			pal._input(key)
			for frame in 4:
				await get_tree().process_frame
			if test[1] == "drill":
				if main._current_screen != "drill" or main._screens["drill"]._run.get("id") != test[2]:
					failures.append("command did not start " + test[2])
				main.navigate("market")
			else:
				var found := false
				for child in main.get_children():
					if child is SmaGlossaryDialog:
						found = child._selected_id == test[2] and child._detail.get_child_count() > 0
						child._close()
				if not found:
					failures.append("command did not open " + test[2])
			await get_tree().process_frame

		if Game.get_position_qty("APLA") == 0:
			Game.submit_order({"ticker": "APLA", "type": "market", "side": "buy", "qty": 5})
		Game.select_ticker("MSFY")
		var count: int = Game.exchange.state["account"]["trades"].size()
		var company: Dictionary = Game.exchange.state["companies"]["APLA"]
		var last: float = company["last"]
		company["last"] = last * 1.2
		main.navigate("tax", true)
		var tax: SmaTaxScreen = main._screens["tax"]
		if tax._harvest_card.visible:
			failures.append("winning position in loss list")
		company["last"] = last * 0.8
		Game.tick.emit()
		for frame in 4:
			await get_tree().process_frame
		_check_mobile_width(tax, 390, locale + " tax losses", failures)
		var jump := tax.find_child("Harvest_APLA", true, false) as Button
		if jump == null or not jump.is_visible_in_tree():
			failures.append("live loss missing from TaxHarvestCard")
		else:
			jump.pressed.emit()
			if main._current_screen != "trade" or Game.selected_ticker != "APLA" or count != Game.exchange.state["account"]["trades"].size():
				failures.append("tax shortcut must select APLA without trading")
		company["last"] = last
	get_window().size = original
	I18n.set_locale(lang)


func _check_v15_tick_stability(main: SmaMain, failures: Array[String]) -> void:
	Game.save_path = _test_dir.path_join("v15-ticks.json")
	if not Game.start_sandbox(100000, "v15-ticks", "normal").ok:
		failures.append("could not start tick stability sandbox")
		return
	Game.set_paused(true)
	for order in [["APLA", "buy"], ["NVDO", "short"]]:
		if not Game.submit_order({"ticker": order[0], "side": order[1], "type": "market", "qty": 8}).ok:
			failures.append("could not open " + order[0])
			return
	var companies: Dictionary = Game.exchange.state.companies
	await _walk_opening_dialogue(main)
	var avg: float = Game.exchange.state.account.positions.APLA.avgCost
	main.navigate("portfolio", true)
	await get_tree().process_frame
	var book: SmaPortfolioScreen = main._screens.portfolio
	var ids := _v15_position_ids(book)
	for step in range(1, 6):
		companies.APLA.last = avg - step
		companies.NVDO.last += 0.25
		book._last_rebuild = -book.REFRESH_INTERVAL_MS
		book.on_tick()
		if _v15_position_ids(book) != ids:
			failures.append("price tick replaced position controls or diagnosis")
		for short in [false, true]:
			var row: Dictionary = Game.exchange.short_rows()[0] if short else Game.exchange.position_rows()[0]
			var cells: Dictionary = book._book_cells[short][row.ticker]
			if cells.last.text != SmaFormat.num(row.last, 2) or cells.value.text != SmaFormat.money(row.marketValue) \
					or cells.pnl.text != SmaFormat.signed_money(row.unrealized) \
					or cells.pnl.get_theme_color("font_color") != SmaKit.value_color(row.unrealized):
				failures.append("stale position " + row.ticker)
	var old := book._long_box.get_child(0)
	old.find_children("*", "Button", true, false)[0].pressed.emit()
	if Game.get_position_qty("APLA") != 4 or old.get_parent() != null or book._long_box.get_child_count() != 1:
		failures.append("half close failed to replace the changed row")
	companies.APLA.last = avg + 1
	main.navigate("tax", true)
	var tax: SmaTaxScreen = main._screens.tax
	if tax._harvest_card.visible:
		failures.append("profit listed for harvest")
	var jump_id := 0
	for step in range(1, 6):
		companies.APLA.last = avg - step
		tax.on_tick()
		var jump := tax.find_child("Harvest_APLA", true, false) as Button
		if jump == null:
			failures.append("missing loss jump")
			return
		if step == 1:
			jump_id = jump.get_instance_id()
		if jump_id != jump.get_instance_id() or tax._harvest_labels.APLA.text != "APLA  " + SmaFormat.signed_money(-4 * step):
			failures.append("loss jump replaced or stale amount")
		if step == 5:
			jump.pressed.emit()
	if main._current_screen != "trade" or Game.selected_ticker != "APLA":
		failures.append("stable loss jump failed")
	companies.APLA.last = avg + 1
	tax.on_tick()
	if tax._harvest_card.get_child_count() or not tax._harvest_labels.is_empty():
		failures.append("stale loss after recovery")
	Game.exit_sandbox()


func _v15_position_ids(book: SmaPortfolioScreen) -> Array:
	var ids := [book._diag_biases_box.get_child(0).get_instance_id()]
	for box in [book._long_box, book._short_box]:
		ids.append(box.get_child(0).get_instance_id())
		for button in box.find_children("*", "Button", true, false):
			ids.append(button.get_instance_id())
	return ids


func _check_v15_charts(screen: Control, page: String, expected: int, failures: Array[String]) -> void:
	for frame in 3:
		await get_tree().process_frame
	var count := 0
	for chart in screen.find_children("*", "Control", true, false):
		if not chart is SmaLineChart:
			continue
		count += 1
		if chart.values.is_empty() or chart.x_labels.size() != chart.values.size() or chart.primary_label.is_empty():
			failures.append(page + " missing sample labels or legend")
			continue
		var motion := InputEventMouseMotion.new()
		motion.position = Vector2(9999, 50)
		chart._gui_input(motion)
		var end: int = chart.values.size() - 1
		if chart._hover_index != end or chart._readout_rows(end)[0] != chart.x_labels[end] \
				or chart._readout_rows(end)[1].is_empty():
			failures.append(page + " missing hover readout")
		chart.mouse_exited.emit()
	if count != expected:
		failures.append("%s expected %d charts, found %d" % [page, expected, count])


func _check_v15_dialogs(main: SmaMain, failures: Array[String]) -> void:
	var window := get_window()
	var original := window.size
	var locale := I18n.locale
	Game.save_path = _test_dir.path_join("v15-dialogs.json")
	if not Game.start_sandbox(100000, "v15-dialogs", "normal").ok:
		failures.append("modal sandbox unavailable")
		return
	Game.set_paused(true)
	for side in ["buy", "buy", "sell"]:
		Game.submit_order({"ticker": "APLA", "type": "market", "side": side, "qty": 6 if side == "sell" else 4})
	await _walk_opening_dialogue(main)
	Game.add_price_alert("APLA", "above", 250.0)
	for lang in ["zh_CN", "en"]:
		I18n.set_locale(lang)
		for id in ["postmortem", "mentor", "shop", "honors", "visitor", "price_alert"]:
			window.size = Vector2i(1440, 900)
			main.navigate("portfolio", true)
			for frame in 4:
				await get_tree().process_frame
			var dialog: Control
			if id == "postmortem":
				var book: SmaPortfolioScreen = main._screens.portfolio
				var review := book.find_child("TradePostmortem", true, false) as Button
				if review == null:
					failures.append("missing review for modal test")
					continue
				review.pressed.emit()
				dialog = book.get_node("TradePostmortemDialog")
				var lines: Array = dialog._chart.price_lines
				if lines.size() != 2 or lines[0].get("leftLabel", false) == lines[1].get("leftLabel", false):
					failures.append("entry and exit price labels can overlap")
			elif id == "price_alert":
				dialog = SmaPriceAlertDialog.new()
				main.add_child(dialog)
				dialog.setup(Game, "APLA")
				dialog._price_spin.value = 234.56
			else:
				dialog = SmaOfficePopupDialog.new()
				main.add_child(dialog)
				dialog.setup(Game, id)
			for width in [1440, 390]:
				if width == 390:
					window.size = Vector2i(390, 720)
				for frame in 6:
					await get_tree().process_frame
				var panel: Control = dialog.find_child("DialogPanel", true, false)
				var rect := panel.get_global_rect()
				var bounds := Rect2(Vector2.ZERO, Vector2(window.size))
				var tag := "%s %s %d" % [lang, id, width]
				if not bounds.encloses(rect) or rect.get_center().distance_to(bounds.get_center()) > 1.0:
					failures.append("%s clipped or off center %s" % [tag, rect])
				_check_mobile_width(panel, rect.end.x, tag, failures)
				if id == "price_alert" and not is_equal_approx(dialog._price_spin.value, 234.56):
					failures.append(tag + " lost alert draft")
			if lang == "en":
				var esc := InputEventKey.new()
				esc.pressed = true
				esc.keycode = KEY_ESCAPE
				dialog._unhandled_input(esc)
			else:
				var click := InputEventMouseButton.new()
				click.pressed = true
				click.button_index = MOUSE_BUTTON_LEFT
				dialog.get_child(0).gui_input.emit(click)
			if not dialog.is_queued_for_deletion():
				failures.append(id + " failed to dismiss")
				dialog.queue_free()
			await get_tree().process_frame
		print("V15 DIALOGS ", lang, " 1440 -> 390 checked 6 layouts")
	window.size = original
	I18n.set_locale(locale)
	Game.exit_sandbox()


func _check_v20_cutscene_flow(main: SmaMain, failures: Array[String]) -> void:
	var original := get_window().size
	var locale := I18n.locale
	Game.preview_films = true
	for resolution in [Vector2i(1440,900),Vector2i(1280,720),Vector2i(390,720)]:
		get_window().size = resolution
		for language in ["zh_CN","en"]:
			I18n.set_locale(language)
			Game.new_game_preset("standard")
			for j in 4:
				await get_tree().process_frame
			var player := main.get_node("CutscenePlayer") as SmaCutscenePlayer
			if not player.visible or player.z_index!=88 or Game.narrative.is_active():
				failures.append("prologue order")
			_check_mobile_width(player,main.size.x,"cinema "+language,failures)
			player.advance()
			Game.skip_cutscene()
			if Game.narrative.active_id!="opening" or Game.is_cutscene_active():
				failures.append("skip failed")
			if Game.localize("{playerName} {originTitle} {fundName}").contains("{"):
				failures.append("unresolved profile")
	await _walk_opening_dialogue(main)
	var ending_player := main.get_node("CutscenePlayer") as SmaCutscenePlayer
	var archive_before := Game.legacy.duplicate(true)
	var snapshot := Game.career.duplicate(true)
	for film in SmaProtagonist.FILMS:
		Game.play_cutscene(film,"replay")
		await get_tree().process_frame
		if not ending_player.visible or Game.film_id!=film:
			failures.append("replay unavailable "+film)
		Game.skip_cutscene()
	if snapshot!=Game.career or archive_before!=Game.legacy:
		failures.append("film replay changed career or legacy")
	for language in ["zh_CN","en"]:
		I18n.set_locale(language)
		await get_tree().process_frame
		ending_player = main.get_node("CutscenePlayer")
		var account: Dictionary = Game.exchange.state.account
		var history: Array = account.equityHistory
		account.equityHistory = [{"day": 0, "equity": account.initialCash * 0.946}]
		Game.play_cutscene("ending_crisis_survivor","credits")
		ending_player.skip()
		for frame in 4:
			await get_tree().process_frame
		if not is_instance_valid(ending_player.credits) or ending_player.credits.get_child(0).size.y>get_window().size.y:
			failures.append("credits layout "+language)
		account.equityHistory = history
		var stats := ending_player.credits.find_child("CreditStats", true, false) as Label
		if stats == null or not stats.text.contains("5.40%") or stats.text.contains("+5.40%"):
			failures.append("incorrect drawdown on credits " + language)
		var roll:Control = ending_player.credits.find_child("CreditRoll",true,false)
		# Tweening the cast can perturb its current height by a fraction of a pixel.
		# Check the space needed for the wrapped lines, independent of scroll position.
		if roll == null or roll.size.y < roll.get_child(0).get_combined_minimum_size().y:
			failures.append("clipped credits roll "+language)
		_check_mobile_width(ending_player,main.size.x,"credits "+language,failures)
		ending_player.archive_and_exit()
		var action := ending_player.credits.find_child("ArchiveCareer", true, false) as Button
		if not Game.is_cutscene_active() or action == null or not action.text.contains(I18n.t("legacy.errorTooEarly")):
			failures.append("early archive must explain eligibility and leave credits open")
		main._clear_toasts()
		Game.skip_cutscene()
	Game.legacy = archive_before
	Game.preview_films = false
	for language in ["zh_CN","en"]:
		I18n.set_locale(language)
		main.navigate("dashboard",true)
		if not main._screens.dashboard.find_child("QuestTracker",true,false):
			failures.append("missing quest tracker")
		main.navigate("story",true)
		for id in ["quests","chapters","bonds","endings","gallery"]:
			var buttons: Dictionary = main._screens.story._buttons
			buttons[id].pressed.emit()
			for key in buttons:
				if buttons[key].button_pressed != (key == id):
					failures.append("story tab selection %s %s" % [language, id])
			for frame in 3:
				await get_tree().process_frame
			_check_mobile_width(main._screens.story,main.size.x,"story "+id+language,failures)
			if id=="gallery" and main._screens.story._gallery.get_child_count()!=8:
				failures.append("eight gallery films")
		await _check_gallery_replays(main._screens.story, main.get_node("CutscenePlayer"), language, failures)
	main.navigate("dashboard",true)
	get_window().size = original
	I18n.set_locale(locale)


func _check_gallery_replays(story: SmaStoryScreen, player: SmaCutscenePlayer,
		language: String, failures: Array[String]) -> void:
	# Inspect locked cards before temporarily unlocking the full catalogue.
	for id in SmaProtagonist.FILMS:
		var card := story._gallery.get_node_or_null("Film_" + id)
		if card == null:
			failures.append("missing gallery film " + id)
			continue
		var thumb := card.find_child("Thumbnail", true, false) as TextureRect
		var unlocked: bool = id in Game.legacy.unlockedCutscenes or id in Game.career.protagonist.cutscenesSeen
		if thumb == null or (thumb.texture != null) != unlocked:
			failures.append("gallery preview visibility " + id)
		if (card.find_child("Replay", true, false) != null) != unlocked:
			failures.append("gallery replay visibility " + id)
	var saved: Array = Game.legacy.unlockedCutscenes
	Game.legacy.unlockedCutscenes = SmaProtagonist.FILMS.duplicate()
	Game.preview_films = true
	story.refresh("gallery")
	for frame in 4:
		await get_tree().process_frame
	_check_mobile_width(story, story.get_viewport_rect().size.x, "unlocked gallery " + language, failures)
	var before := Game.career.duplicate(true)
	var archive := Game.legacy.duplicate(true)
	var seen_thumbs := {}
	for id in SmaProtagonist.FILMS:
		var card := story._gallery.get_node_or_null("Film_" + id)
		if card == null:
			failures.append("missing unlocked film " + id)
			continue
		var thumb := card.find_child("Thumbnail", true, false) as TextureRect
		var replay := card.find_child("Replay", true, false) as Button
		if thumb == null or thumb.texture == null or replay == null:
			failures.append("missing thumbnail or replay " + id)
			continue
		if thumb.size != Vector2(112, 63) or thumb.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
			failures.append("pixel thumbnail geometry " + id)
		seen_thumbs[thumb.texture.resource_path] = true
		replay.pressed.emit()
		if Game.film_id != id:
			failures.append("gallery replay did not start film " + id)
		var visited := {}
		var matched_poster := false
		for step in 40:
			if not Game.is_cutscene_active():
				break
			visited[player.index] = true
			if player.stage.plate == thumb.texture:
				matched_poster = true
			if player.stage.plate == null or player.caption.text.is_empty() or player.caption.text.contains("{"):
				failures.append("unresolved shot " + id)
				break
			player.advance()
		if not matched_poster:
			failures.append("thumbnail does not match any film shot " + id)
		if Game.is_cutscene_active() or visited.size() != player.shots.size():
			failures.append("incomplete replay " + id)
			Game.skip_cutscene()
	if seen_thumbs.size() != SmaProtagonist.FILMS.size():
		failures.append("gallery thumbnails are not distinct " + language)
	if Game.career != before or Game.legacy != archive:
		failures.append("gallery replay changed progression " + language)
	Game.preview_films = false
	Game.legacy.unlockedCutscenes = saved
	story.refresh("gallery")


func _check_v21_living_floor_and_quant(main: SmaMain, failures: Array[String]) -> void:
	const FloorFixture := preload("res://tests/living_floor_fixture.gd")
	Game.save_path = _test_dir.path_join("v21.json")
	Game.new_game("living-floor")
	await _walk_opening_dialogue(main)
	var original := get_window().size
	var locale := I18n.locale
	get_window().size = Vector2i(1440,900)
	for day in [0, Game.FIRST_MANDATE_DAY]:
		Game.exchange.state.dayIndex = day
		var step := Game.next_player_guidance()
		if step != Game.next_player_guidance() or step.title.is_empty() or step.button.is_empty():
			failures.append("unstable desk guidance day %d" % day)
	FloorFixture.configure(main)
	for i in 5: await get_tree().process_frame
	var banner := main._office_banner
	banner._layout_seats()
	for id in ["protagonist","gu_yan","lin_lan","wang"]:
		if not FloorFixture.click(main,id):
			failures.append("missing seat "+id)
			continue
		var card := main.get_node_or_null("FloorActorDialog") as SmaFloorActorDialog
		if not card or card.actor_id != id:
			failures.append("wrong seat card "+id)
			continue
		if id == "protagonist" and not card.find_child("NextAction",true,false):
			failures.append("missing next action")
		if id != "protagonist" and (not card.find_child("BondTalk",true,false) or not card.find_child("LiveStatus",true,false)):
			failures.append("missing live profile "+id)
		card.dismiss()
		await get_tree().process_frame
	if not FloorFixture.click(main,"research") or Game.staff_skill_cooldown("research") <= 0:
		failures.append("research seat did not cast")
	if not FloorFixture.click(main,"rack"):
		failures.append("missing rack")
		main.navigate("quant",true)
	var lab := main._screens.quant as SmaQuantScreen
	if not lab._rack or not lab.find_child("ChenXiPicks",true,false):
		failures.append("bad default rack")
	else:
		FloorFixture.inspect(lab)
		if lab._picks.size()!=3 or lab._bot_ticker!=lab._picks[0].ticker or not lab.find_child("QuantInspection",true,false) or lab._inspection.grade not in ["S","A","B","C"]:
			failures.append("bad pre-flight")
		lab.find_child("QuantLaunch",true,false).pressed.emit()
		if not lab.find_child("QuantRack1",true,false):
			failures.append("missing deployed rack")
		lab.select_rack(false)
		if lab.find_child("ResearchModes",true,false).get_child_count()!=5 or lab.find_child("QuantRackTab",true,false).button_pressed:
			failures.append("research mode lost")
	Game.set_pixel_office_mode("auto")
	if Game.pending_close_recap_dialog():
		failures.append("unexpected headless report")
	for resolution in [Vector2i(1440,900), Vector2i(1280,720), Vector2i(390,720)]:
		get_window().size = resolution
		for lang in ["zh_CN","en"]:
			I18n.set_locale(lang)
			main.navigate("trade",true)
			main._sync_compact_layout()
			for frame in 5: await get_tree().process_frame
			banner = main._office_banner
			banner._on_fill({"ticker":"APLA","realized":600})
			if not banner.compact_mode or banner._actor_hits.is_empty() or not Rect2(Vector2.ZERO,banner.size).encloses(banner._compact_mentor_rect()):
				failures.append("compact avatar "+str(resolution))
			main.open_close_recap()
			for frame in 5: await get_tree().process_frame
			var dialog := main.get_node_or_null("CloseRecapDialog") as SmaCloseRecapDialog
			if not dialog:
				failures.append("missing report")
				continue
			for key in ["CloseMetrics","CloseComment"]:
				var part := dialog.find_child(key,true,false) as Control
				if not part or not dialog.get_global_rect().encloses(part.get_global_rect()):
					failures.append("report overflow "+key+" "+str(resolution)+" "+lang)
			dialog.dismiss()
			await get_tree().process_frame
			if main.has_node("CloseRecapDialog"): failures.append("report remained open")
	Game.career.quests.currentChapter = 4
	Game.fund = SmaFund.setup("Atlas Capital","longOnly","balanced",1000000.0,0.02,0.2,"index",0.0,false,"none",0,"v21",Game.exchange.market_index()).fund
	if Game.next_player_guidance().title.is_empty(): failures.append("missing fund guidance")
	var store := {}
	for ticker in ["APLA","MKT","TECH"]:
		store = SmaQuantBots.deploy(store,ticker,"ma_cross",5000,6,3,24).store
	Game._save_quant_bots_store(store)
	if Game.link_quant_bot_to_fund(1,true): failures.append("unqualified link")
	for bot in store.bots: bot.grade = "A"
	Game._save_quant_bots_store(store)
	if not Game.link_quant_bot_to_fund(1,true) or not Game.link_quant_bot_to_fund(2,true) or Game.link_quant_bot_to_fund(3,true):
		failures.append("two sleeve limit")
	get_window().size = original
	I18n.set_locale(locale)


func _check_v22_institutional_desk_and_presets(main: SmaMain, failures: Array[String]) -> void:
	const Fixture := preload("res://tests/institutional_fixture.gd")
	Game.save_path = _test_dir.path_join("v22.json")
	Game.selected_origin = "broker_clerk"
	Game.new_game("v22")
	await _walk_opening_dialogue(main)
	Game.career.protagonist = SmaProtagonist.create_state("broker_clerk")
	Game.career.presetId = "iron_fiduciary"
	Game._apply_run_rules()
	if not Game.save_game(false) or not Game.load_game() or Game.protagonist_origin()!="broker_clerk" \
			or Game.exchange.state.presetMutators.drawdownTightenPct!=2.0 or not is_equal_approx(Game.exchange.fee_bps,0.96):
		failures.append("v22 preset and origin round trip")
	Game.selected_origin = "career_switcher"
	Fixture.client(Game)
	if Game.mandate.trust!=mini(100,SmaMandate.START_TRUST+5): failures.append("broker trust")
	for tk in SmaEtfs.tickers():
		if not Game.fund_quotes().has(tk): failures.append("missing ETF "+tk)
	var personal: Array = Game.exchange.state.account.trades.duplicate(true)
	var feedback := []
	var listener := func(fill): feedback.append(fill.book)
	Game.institutional_trade_filled.connect(listener)
	main.navigate("trade",true)
	Game.open_trade_for("APLA","mandate")
	for i in 5: await get_tree().process_frame
	var desk: SmaTradeScreen = main._screens.trade
	var ticket := desk._institution
	if not desk._book_buttons.mandate.visible or not ticket.visible or not ticket.meter.visible:
		failures.append("mandate switch and meter")
	var previous := ticket.preview.text
	ticket.find_child("NAV10",true,false).pressed.emit()
	if ticket.qty.value<=1 or ticket.preview.text==previous or ticket.submit.disabled:
		failures.append("mandate NAV sizing "+ticket.preview.text)
	ticket.submit.pressed.emit()
	ticket.prefill(Game.exchange.quote("APLA").last*0.8,"limit_buy")
	ticket.qty.value = 1
	ticket.submit.pressed.emit()
	if Game.mandate.pendingOrders.size()!=1: failures.append("mandate limit")
	var payload := SmaSaveCodec.build_payload(Game,Game.SAVE_VERSION).duplicate(true)
	var restored := Game._decode_save(payload)
	if payload.version!=1 or restored.is_empty() or restored.mandate.pendingOrders.size()!=1:
		failures.append("v1 client orders")
	payload.career.erase("presetId")
	payload.career.erase("protagonist")
	payload.mandate.erase("pendingOrders")
	payload.fund.erase("pendingOrders")
	restored = Game._decode_save(payload)
	if restored.is_empty() or restored.career.presetId!="standard" or restored.career.protagonist.originId!="career_switcher" \
			or not restored.fund.pendingOrders.is_empty() or not restored.mandate.pendingOrders.is_empty():
		failures.append("legacy v1 defaults")
	main.navigate("fund",true)
	for i in 4: await get_tree().process_frame
	var page: SmaFundScreen = main._screens.fund
	var jump := page.find_child("MandateChart_APLA",true,false) as Button
	Game.active_trade_book = "personal"
	Game.select_ticker("TECH")
	if jump: jump.pressed.emit()
	if main._current_screen!="trade" or Game.active_trade_book!="mandate" or Game.selected_ticker!="APLA":
		failures.append("mandate chart jump")
	Fixture.launch(Game)
	Game.open_trade_for("TECH","fund")
	for i in 4: await get_tree().process_frame
	if not desk._book_buttons.fund.visible or not ticket.controls.short.visible: failures.append("fund switch")
	ticket.size_order(10)
	ticket.submit.pressed.emit()
	if not Game.fund.account.positions.has("TECH"): failures.append("fund ETF "+ticket.preview.text)
	ticket.qty.value = 1
	for action in ["stop_sell","limit_buy"]:
		ticket.prefill(Game.exchange.quote("TECH").last*0.75,action)
		ticket.submit.pressed.emit()
		if Game.fund.pendingOrders.size()!=1 or ticket.orders.get_child_count()<2:
			failures.append("working "+action)
			continue
		restored = Game._decode_save(SmaSaveCodec.build_payload(Game,1))
		if restored.is_empty() or restored.fund.pendingOrders.size()!=1:
			failures.append("v1 fund orders")
		ticket.orders.get_child(1).get_child(1).pressed.emit()
		if not Game.fund.pendingOrders.is_empty(): failures.append("cancel "+action)
	page._active_tab = "overview"
	main.navigate("fund",true)
	for i in 4: await get_tree().process_frame
	jump = page.find_child("FundChart_TECH",true,false) as Button
	Game.active_trade_book = "personal"
	Game.select_ticker("APLA")
	if jump: jump.pressed.emit()
	if main._current_screen!="trade" or Game.active_trade_book!="fund" or Game.selected_ticker!="TECH":
		failures.append("fund chart jump")
	page._active_tab = "hedge"
	main.navigate("fund",true)
	for i in 4: await get_tree().process_frame
	var hedge := page.find_child("CrisisExecute",true,false) as Button
	if hedge and not hedge.disabled: hedge.pressed.emit()
	if int(Game.fund.account.positions.get("MKT",{}).get("qty",0))>=0: failures.append("execute hedge")
	var stop_order := {"ticker":"TECH","type":"stop","price":1.0,"side":"sell","qty":1}
	var working := Game.submit_institutional_order("fund",stop_order)
	if working.ok:
		Game.fund.pendingOrders[0].price = 10000.0
		Game._advance_steps(1)
	if not working.ok or not Game.fund.pendingOrders.is_empty() or not Game.fund.account.trades.back().get("stopTriggered",false):
		failures.append("intraday stop")
	Game.institutional_trade_filled.disconnect(listener)
	Game.active_trade_book = "personal"
	if not feedback.has("mandate") or feedback.count("fund")<2 or Game.exchange.state.account.trades!=personal:
		failures.append("book isolation and feedback")
	var original := get_window().size
	var locale := I18n.locale
	for res in [Vector2i(1440,900),Vector2i(1280,720),Vector2i(390,720)]:
		get_window().size = res
		for language in ["zh_CN","en"]:
			I18n.set_locale(language)
			main.navigate("trade",true)
			main._sync_compact_layout()
			var active_desk: SmaTradeScreen = main._screens.trade
			for book in ["mandate","fund","personal"]:
				active_desk._switch_book(book)
				for frame in 4: await get_tree().process_frame
				for tab: Button in active_desk._book_buttons.values():
					if not tab.is_visible_in_tree(): continue
					var font := tab.get_theme_font("font")
					var width := font.get_string_size(tab.text,HORIZONTAL_ALIGNMENT_LEFT,-1,tab.get_theme_font_size("font_size")).x
					var padding := tab.get_theme_stylebox("pressed" if tab.button_pressed else "normal").get_minimum_size().x
					if tab.size.x+0.5 < width+padding or tab.get_global_rect().end.x>main.size.x:
						failures.append("book label clipped %s %s %s"%[tab.text,language,res])
				var action := active_desk._submit_button if book=="personal" else active_desk._institution.submit
				if not action.is_visible_in_tree() or action.get_global_rect().end.x>main.size.x+1:
					failures.append("ticket bounds %s %s %s"%[book,language,res])
				if res.x==390 and active_desk._body_scroll.size.y<200:
					failures.append("compact ticket height %s %s %s"%[book,language,active_desk._body_scroll.size])
			main.navigate("career",true)
			main._show_start_overlay()
			main.open_start_setup()
			for i in 6: await get_tree().process_frame
			for panel in [main._start_overlay,main._screens.career]:
				for key in ["OriginTrait","RunRules"]:
					var badge := panel.find_child(key,true,false) as Label
					if not badge or badge.text.is_empty() or badge.get_global_rect().end.x>main.size.x+1 or badge.global_position.x< -1:
						failures.append("run badge %s %s %s %s"%[panel.name,key,language,res])
			main._start_overlay.hide()
	get_window().size = original
	I18n.set_locale(locale)


func _check_v23_eras_cgs_and_floor(main: SmaMain, failures: Array[String]) -> void:
	const Era := preload("res://tests/era_fixture.gd")
	const Floor := preload("res://tests/living_floor_fixture.gd")
	Game.save_path = _test_dir.path_join("v23.json")
	Game.legacy_path = _test_dir.path_join("legacy23.json")
	Game.legacy = SmaEndgame.create_legacy()
	var original := get_window().size
	var locale := I18n.locale
	var reduced: bool = Game.settings.reducedMotion
	var original_mode := get_window().content_scale_mode
	var original_scale := get_window().content_scale_factor
	Game.settings.reducedMotion = true
	Game.new_game("v23")
	await _walk_opening_dialogue(main)
	for story in ["lin_lan_partner_talk","wang_tea_and_ledger"]:
		if not Era.visit(story):
			failures.append("missing CG node "+story)
			return
		for res in [Vector2i(1440,900),Vector2i(1280,720),Vector2i(390,720)]:
			get_window().size = res
			main._sync_compact_layout()
			# Measure native PNG dimensions even when the root uses desktop stretch.
			get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
			get_window().content_scale_factor = 1.0
			for lang in ["zh_CN","en"]:
				I18n.set_locale(lang)
				main._sync_compact_layout()
				for frame in 7: await get_tree().process_frame
				if main.size!=Vector2(res): failures.append("CG viewport "+str(main.size))
				var dlg := main._dialogue
				var limits := Rect2(Vector2.ZERO,main.size)
				for item: Control in [dlg._cg,dlg._text,dlg._continue]:
					if not item.is_visible_in_tree() or not limits.encloses(item.get_global_rect()):
						failures.append("CG layout %s %s %s %s %s"%[story,res,lang,item.name,item.get_global_rect()])
				if not dlg._cg.texture or dlg._cg.size.x*9!=dlg._cg.size.y*16 or dlg._cg.get_global_rect().intersects(dlg._text.get_global_rect()):
					failures.append("CG aspect or overlap "+story)
		await _walk_opening_dialogue(main)
	Game.load_legacy()
	for id in ["lin_lan","wang"]:
		if id not in Game.legacy.unlockedCharacterCgs: failures.append("lost CG "+id)
	var old := SmaSaveCodec.build_payload(Game,Game.SAVE_VERSION).duplicate(true)
	old.career.bonds.completedStories.append("gu_comeback")
	if old.version!=1 or Game._decode_save(old).is_empty(): failures.append("legacy v1 load")
	else:
		Game._apply_loaded_save(Game._decode_save(old))
		Game.load_legacy()
		if "gu_yan" not in Game.legacy.unlockedCharacterCgs: failures.append("old bond unlock")
	main.navigate("story",true)
	var page: SmaStoryScreen = main._screens.story
	page.select_tab("gallery")
	for frame in 4: await get_tree().process_frame
	if page._gallery.get_child_count()!=8 or page._album.get_child_count()!=8:
		failures.append("eight films plus album title and seven plates")
	var open := page._album.find_child("Character_wang",true,false)
	if open and open.find_child("ViewCG",true,false):
		open.find_child("ViewCG",true,false).pressed.emit()
		for frame in 4: await get_tree().process_frame
		if not page._viewer or not page._viewer.find_child("Plate",true,false).texture: failures.append("CG viewer")
		page._close_cg()
	else: failures.append("CG gallery button")
	page.select_tab("endings")
	if page._compass.find_child("EraMedals",true,false).get_child_count()!=6: failures.append("era strip")
	get_window().size = Vector2i(1440,900)
	Game.settings.reducedMotion = false
	Floor.configure(main)
	for frame in 6: await get_tree().process_frame
	var banner := main._office_banner
	for i in 4:
		for offset in [0.4,2.2,5.0,9.2]:
			Era.floor_at(banner,i*12+offset)
			var walker: String = banner._walk.get("id","")
			if walker.is_empty(): failures.append("no walking actor "+str(i))
			for hit in banner._actor_hits:
				if banner._hit_test(hit.rect.get_center()).get("id","")!=hit.id:
					failures.append("moving hit target "+hit.id)
			var seen := []
			for rect: Rect2 in banner._tag_rects.values():
				if rect.position.y<26 or not Rect2(Vector2.ZERO,banner.size).encloses(rect): failures.append("overhead bounds")
				for prev in seen:
					if rect.intersects(prev): failures.append("overlapping tags")
				seen.append(rect)
			if seen.size()!=3: failures.append("missing tags "+str(seen.size()))
	Game.settings.reducedMotion = true
	Era.floor_at(banner,4.5)
	if not banner._walk.is_empty(): failures.append("reduced motion")
	get_window().size = Vector2i(390,720)
	main._sync_compact_layout()
	for frame in 6: await get_tree().process_frame
	Game.settings.reducedMotion = false
	Era.floor_at(banner,2.8)
	if not banner._walk.is_empty() or banner._actor_positions.size()!=8:
		failures.append("mobile trading floor must keep eight home seats")
	for id in banner._actor_positions:
		var p: Vector2i = banner._actor_positions[id]
		if p.y not in [48,83] or banner._hit_test(Vector2(p.x*2+19,p.y*2-30)).get("id","")!=id:
			failures.append("mobile seat displaced "+id)
	Game.settings.reducedMotion = reduced
	get_window().size = original
	main._sync_compact_layout()
	get_window().content_scale_mode = original_mode
	get_window().content_scale_factor = original_scale
	I18n.set_locale(locale)
	print("V23 CGs, medals, floor and legacy checked")


func _check_v24_dialogue(main: SmaMain, failures: Array[String]) -> void:
	const Craft := preload("res://tests/narrative_fixture_v24.gd")
	var window := get_window()
	var size_before := window.size
	var scale_mode := window.content_scale_mode
	var factor := window.content_scale_factor
	var locale := I18n.locale
	var theme: String = Game.settings.theme
	var reduced: bool = Game.settings.reducedMotion
	Game.save_path = _test_dir.path_join("v24.json")
	Game.settings.reducedMotion = true
	Game.new_game("v24")
	await _walk_opening_dialogue(main)
	Craft.prepare()
	var count := 0
	for res in [Vector2i(1440,900), Vector2i(1280,720), Vector2i(390,720)]:
		window.size = res
		main._sync_compact_layout()
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		window.content_scale_factor = 1.0
		for lang in ["zh_CN", "en"]:
			I18n.set_locale(lang)
			for mode in ["dark", "light"]:
				Game.set_theme(mode)
				main._sync_compact_layout()
				for id in Craft.STOPS:
					for stop in Craft.STOPS[id]:
						var where := "%s %s %s %s %s" % [res, lang, mode, id, stop]
						if not Craft.visit(id, stop):
							failures.append("Unreachable " + where)
							continue
						for frame in 5:
							await get_tree().process_frame
						var dlg := main._dialogue
						var limits := Rect2(Vector2.ZERO, Vector2(res))
						var view := Game.narrative.current_view()
						if main.size != limits.size or dlg._text.text != view.text or view.text.is_empty():
							failures.append("Dialogue mismatch " + where)
						if id == "client_trust" and view.text != Game.localize(Game.narrative.current_node().text_by_flag[0].text):
							failures.append("Missing returning client " + where)
						if id in ["black_friday","epilogue"] and view.text == Game.localize(Game.narrative.current_node().text):
							failures.append("Missing callback " + where)
						var controls := [dlg._title, dlg._speaker, dlg._text]
						if view.type == "choice":
							controls.append_array(dlg._choices.get_children())
						else:
							controls.append(dlg._continue)
						if view.cg != "":
							controls.append(dlg._cg)
							if not dlg._cg.texture or dlg._cg.texture.resource_path != view.cg:
								failures.append("Plate mismatch " + where)
						var occupied: Array[Rect2] = []
						for item: Control in controls:
							var rect := item.get_global_rect()
							if not item.is_visible_in_tree() or not limits.encloses(rect) or not rect.has_area():
								failures.append("Clipped %s %s %s" % [where, item.name, rect])
							for prior in occupied:
								if prior.intersects(rect):
									failures.append("Overlap %s %s %s" % [where, prior, rect])
							occupied.append(rect)
						if dlg._text.get_visible_line_count() < dlg._text.get_line_count():
							failures.append("Truncated body " + where)
						count += 1
				Craft._seek("")
	Game.settings.reducedMotion = reduced
	window.size = size_before
	main._sync_compact_layout()
	window.content_scale_mode = scale_mode
	window.content_scale_factor = factor
	I18n.set_locale(locale)
	Game.set_theme(theme)
	print("V24 dialogue layouts checked ", count)


func _check_v25_staging_and_title(main: SmaMain, failures: Array[String]) -> void:
	await _check_staging_matrix(main,failures,"v25",preload("res://tests/staging_fixture_v25.gd"))


func _check_v26_ceremony_modifiers_and_polish(main: SmaMain, failures: Array[String]) -> void:
	await _check_staging_matrix(main,failures,"v26",preload("res://tests/staging_fixture_v26.gd"))


func _check_staging_matrix(main: SmaMain, failures: Array[String], version: String, fixture_script: GDScript) -> void:
	var window := get_window()
	var original := window.size
	var mode := window.content_scale_mode
	var scale := window.content_scale_factor
	var locale := I18n.locale
	var theme: String = Game.settings.theme
	var reduced: bool = Game.settings.reducedMotion
	Game.settings.reducedMotion = true
	Game.legacy_path = _test_dir.path_join(version+"-legacy.json")
	for res in [Vector2i(1440,900),Vector2i(1280,720),Vector2i(390,720)]:
		window.size = res
		main._sync_compact_layout()
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		window.content_scale_factor = 1.0
		for lang in ["zh_CN","en"]:
			I18n.set_locale(lang)
			for palette in ["dark","light"]:
				var tag := "%d_%s_%s_" % [res.x,lang,palette]
				Game.save_path = _test_dir.path_join(tag+version+".json")
				Game.legacy = SmaEndgame.create_legacy()
				Game.set_theme(palette)
				main._sync_compact_layout()
				var fixture: RefCounted = fixture_script.new()
				await fixture.run(main,tag)
				failures.append_array(fixture.failures)
				print(version.to_upper()," ",tag,fixture.failures)
	Game.load_legacy()
	if version == "v25" and Game.legacy.unlockedMainCgs.size()!=4: failures.append("main still persistence")
	window.size = original
	main._sync_compact_layout()
	window.content_scale_mode = mode
	window.content_scale_factor = scale
	Game.settings.reducedMotion = reduced
	I18n.set_locale(locale)
	Game.set_theme(theme)


func _check_v27_season_two_and_core_rpg(main: SmaMain, failures: Array[String]) -> void:
	var window := get_window()
	var orig_size := window.size
	var orig_locale: String = I18n.locale
	var orig_theme: String = Game.settings.theme
	Game.new_game(Game.DEFAULT_SEED, Game.START_CASH)
	Game.set_paused(true)
	await _walk_opening_dialogue(main)
	for res in [Vector2i(1440, 900), Vector2i(390, 720)]:
		window.size = res
		main._sync_compact_layout()
		for lang in ["zh_CN", "en"]:
			I18n.set_locale(lang)
			var tag := "v27_%d_%s_" % [res.x, lang]
			main.navigate("market", true)
			await get_tree().process_frame
			await get_tree().process_frame
			if not main._screens.market.find_child("MarketBriefStrip", true, false):
				failures.append(tag + "missing MarketBriefStrip")
			main.navigate("portfolio", true)
			await get_tree().process_frame
			await get_tree().process_frame
			if not main._screens.portfolio.find_child("PortfolioRiskStrip", true, false) \
					or not main._screens.portfolio.find_child("PortfolioRiskBar", true, false):
				failures.append(tag + "missing PortfolioRiskStrip/Bar")
			main.navigate("career", true)
			await get_tree().process_frame
			await get_tree().process_frame
			if not main._screens.career.find_child("CareerDossierCard", true, false) \
					or not main._screens.career.find_child("CareerCoachStrip", true, false) \
					or not main._screens.career.find_child("CareerRankBar", true, false):
				failures.append(tag + "missing Career RPG dossier")
			main.navigate("academy", true)
			await get_tree().process_frame
			await get_tree().process_frame
			if not main._screens.academy.find_child("AcademyMentorStrip", true, false):
				failures.append(tag + "missing AcademyMentorStrip")
			main.navigate("trade", true)
			await get_tree().process_frame
			await get_tree().process_frame
			var ruler := main._screens.trade.find_child("TradeRiskRuler", true, false) as Label
			if not main._screens.trade.find_child("TradeRiskBar", true, false) or ruler == null or ruler.text.is_empty():
				failures.append(tag + "missing TradeRiskBar/Ruler")
	# Verify Season 2 playable flow on Fund screen + Season 2 Gallery stills
	window.size = Vector2i(1440, 900)
	main._sync_compact_layout()
	I18n.set_locale("zh_CN")
	Game.career["rank"] = 5
	Game.exchange.state["day"] = 72
	Game.narrative.seen["epilogue"] = true
	SmaSeasonTwo.advance_day(Game.career, 72, Game.get_equity(), Game.exchange.state, Game.wallet, true)
	main.navigate("fund", true)
	await get_tree().process_frame
	await get_tree().process_frame
	if not main._screens.fund.find_child("FundPartnerBrief", true, false) \
			or not main._screens.fund.find_child("Season2CommandCard", true, false):
		failures.append("v27 missing FundPartnerBrief/Season2CommandCard")
	var accept_btn: Button = main._screens.fund.find_child("S2AcceptRivalDuel", true, false) as Button
	if accept_btn == null:
		failures.append("v27 missing S2AcceptRivalDuel")
	else:
		accept_btn.pressed.emit()
		await get_tree().process_frame
		if not main._screens.fund.find_child("S2RivalLeadBar", true, false):
			failures.append("v27 missing S2RivalLeadBar after accepting duel")
	for cid in ["cash_tier", "high_water", "index_hedge"]:
		var pbtn: Button = main._screens.fund.find_child("S2PitchChoice_" + cid, true, false) as Button
		if pbtn == null:
			failures.append("v27 missing pitch button " + cid)
			break
		pbtn.pressed.emit()
		await get_tree().process_frame
	var atk_btn: Button = main._screens.fund.find_child("S2AttackChoice_publish_audit", true, false) as Button
	if atk_btn == null:
		failures.append("v27 missing S2AttackChoice_publish_audit")
	else:
		atk_btn.pressed.emit()
		await get_tree().process_frame
		await _walk_opening_dialogue(main)
		main.navigate("fund", true)
		await get_tree().process_frame
		if not main._screens.fund.find_child("S2ApexSeal", true, false):
			failures.append("v27 missing S2ApexSeal after resolving attack")
	SmaEndgame.restore_season2_cgs(Game.legacy, ["s2_rival_fund_launch", "s2_apex_summit"])
	main.navigate("story", true)
	main._screens.story.select_tab("gallery")
	await get_tree().process_frame
	var s2_album: Node = main._screens.story.find_child("Season2Album", true, false)
	if s2_album == null or s2_album.find_children("Thumbnail", "TextureRect", true, false).size() != 2:
		failures.append("v27 Season2Album missing 2 CG thumbnails")
	print("V27 Season 2 & 5-screen RPG checks complete")
	window.size = orig_size
	main._sync_compact_layout()
	I18n.set_locale(orig_locale)
	Game.set_theme(orig_theme)
	Game.new_game(Game.DEFAULT_SEED, Game.START_CASH)


func _check_v28_final_polish(main: SmaMain, failures: Array[String]) -> void:
	Game.new_game(Game.DEFAULT_SEED, Game.START_CASH)
	Game.set_paused(true)
	await _walk_opening_dialogue(main)
	for pair in [
		["earnings", "EarningsCoachStrip"],
		["macro", "MacroCoachStrip"],
		["options", "OptionsCoachStrip"],
		["futures", "FuturesCoachStrip"],
		["news", "NewsCoachStrip"],
		["history", "HistoryCoachStrip"],
		["replay", "ReplayCoachStrip"],
	]:
		var sid: String = pair[0]
		var cname: String = pair[1]
		main.navigate(sid, true)
		await get_tree().process_frame
		if not main._screens[sid].find_child(cname, true, false):
			failures.append("v28 missing %s on %s" % [cname, sid])
	# Verify TradeChartRulerBtn drives candle_chart.rr_plan live
	main.navigate("trade", true)
	await get_tree().process_frame
	var ruler_btn: Button = main._screens.trade.find_child("TradeChartRulerBtn", true, false) as Button
	if ruler_btn == null:
		failures.append("v28 missing TradeChartRulerBtn")
	else:
		ruler_btn.button_pressed = true
		await get_tree().process_frame
		var chart_node: SmaCandleChart = main._screens.trade._chart
		if chart_node == null or chart_node.rr_plan.is_empty():
			failures.append("v28 TradeChartRulerBtn did not populate chart rr_plan")
		ruler_btn.button_pressed = false
		await get_tree().process_frame
	# Verify Tier 4 Apex Penthouse floor & upgraded graduation poster
	SmaSeasonTwo.ensure_state(Game.career)["apexCompleted"] = true
	if main._office_banner == null or main._office_banner._tier() != 4:
		failures.append("v28 floor banner did not upgrade to Tier 4 on apexCompleted")
	var rep: Dictionary = Game.graduation_report()
	if not bool(rep.get("seasonTwoApex", false)) or String(rep.get("originId", "")).is_empty():
		failures.append("v28 graduation_report missing originId/seasonTwoApex")
	var poster := SmaReportPoster.new()
	main.add_child(poster)
	poster.setup(Game)
	await get_tree().process_frame
	if not poster.find_child("PosterLegacyHonors", true, false):
		failures.append("v28 report poster missing PosterLegacyHonors")
	poster.queue_free()
	await get_tree().process_frame
	print("V28 all-screen RPG, Tier 4 floor, chart band & poster checks complete")
	Game.new_game(Game.DEFAULT_SEED, Game.START_CASH)
