extends Node

## Renders each screen to PNG for visual review. Run with a real renderer:
##   godot --path godot res://tests/screenshot.tscn

const DEFAULT_OUT_DIR := "/tmp/sma_shots"
const RivalFixture := preload("res://tests/rival_fixture.gd")

var out_dir := DEFAULT_OUT_DIR
var main: Node


func _ready() -> void:
	var override := OS.get_environment("SMA_SHOT_DIR")
	var verification := OS.get_environment("SMA_VERIFY_WP")
	if verification.is_empty(): verification = OS.get_environment("SMA_VERIFY")
	if verification.is_empty() and FileAccess.file_exists("res://.godot/sma-shot-job.json"):
		var job: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://.godot/sma-shot-job.json"))
		if job is Dictionary:
			verification = String(job.get("workPackage", ""))
			override = String(job.get("outDir", override))
	if override != "":
		out_dir = override
	DirAccess.make_dir_recursive_absolute(out_dir)
	if verification == "v29":
		var ok := await _verify_v29()
		get_tree().quit(0 if ok else 1)
		return
	if verification in ["v21","v22","v23","v24","v25","v26"]:
		await _verify_v20(0, verification)
		print(verification.to_upper()+" MATRIX OK")
		get_tree().quit()
		return
	if verification in ["v20p", "v20p-art", "v20p-gallery"]:
		await _verify_v20(0, verification)
		print("V20P OK ", verification)
		get_tree().quit()
		return
	if verification == "v20-all":
		var base := out_dir
		for wp in [5,6,1,2,3,4]:
			out_dir = base.path_join("v20-"+str(wp))
			DirAccess.make_dir_recursive_absolute(out_dir)
			await _verify_v20(wp)
			await get_tree().process_frame
		print("V20 ALL OK")
		get_tree().quit()
		return
	if verification.begins_with("v20-"):
		await _verify_v20(int(verification.right(1)))
		get_tree().quit()
		return
	if verification.begins_with("v15-"):
		var ok := await _verify_matrix(15, int(verification.trim_prefix("v15-")))
		get_tree().quit(0 if ok else 1)
		return
	if verification.begins_with("v14-"):
		var polish_ok := await _verify_v14(int(verification.trim_prefix("v14-")))
		get_tree().quit(0 if polish_ok else 1)
		return
	if verification.begins_with("v13-"):
		var terminal_ok := await _verify_v13(int(verification.trim_prefix("v13-")))
		get_tree().quit(0 if terminal_ok else 1)
		return
	if verification == "v12-1":
		var chart_ok := await _verify_v12_line_charts()
		get_tree().quit(0 if chart_ok else 1)
		return
	if verification == "v12-2":
		var instruments_ok := await _verify_v12_instruments()
		get_tree().quit(0 if instruments_ok else 1)
		return
	if verification == "v12-3":
		var rates_ok := await _verify_v12_derivatives()
		get_tree().quit(0 if rates_ok else 1)
		return
	if verification == "v12-4":
		var tape_ok := await _verify_v12_market_tape()
		get_tree().quit(0 if tape_ok else 1)
		return
	if verification == "v12-5":
		var fund_ok := await _verify_v12_fund()
		get_tree().quit(0 if fund_ok else 1)
		return
	if verification == "v12-6":
		var workflow_ok := await _verify_v12_trade_workflow()
		get_tree().quit(0 if workflow_ok else 1)
		return
	if verification == "v11-3":
		var office_ok := await _verify_v11_live_office()
		get_tree().quit(0 if office_ok else 1)
		return
	if verification == "v11-4":
		var topbar_ok := await _verify_v11_topbar()
		get_tree().quit(0 if topbar_ok else 1)
		return
	if verification == "v11-5":
		await _verify_release(false, true)
		print("V11-5 GALLERY RENDERED")
		get_tree().quit(0)
		return
	if verification == "v11-2":
		var practical_ok := await _verify_v11_practical_desks()
		get_tree().quit(0 if practical_ok else 1)
		return
	if verification == "v11-1":
		var recap_ok := await _verify_v11_close_recap()
		get_tree().quit(0 if recap_ok else 1)
		return
	if verification == "core-quality-1":
		await _verify_core_quality()
		get_tree().quit()
		return
	if verification == "core-quality-2":
		await _verify_core_layout()
		get_tree().quit()
		return
	if verification == "core-quality-5":
		await _verify_market_treemap()
		var audio_ok := await _verify_procedural_audio()
		get_tree().quit(0 if audio_ok else 1)
		return
	if verification == "core-quality-6":
		await _verify_core_quality_6()
		get_tree().quit(0)
		return
	if verification in ["1", "2", "3", "4", "4-phone", "5-phone", "6"]:
		if verification == "1":
			await _verify_opening_brand()
		elif verification == "2":
			await _verify_event_jump()
		elif verification == "3":
			await _verify_rival_floor()
		elif verification.begins_with("4"):
			await _verify_operating_wallet(verification == "4-phone")
		else:
			await _verify_release(verification == "5-phone")
		get_tree().quit()
		return
	Game.save_path = "user://saves/screenshot.json"
	SmaSaveService.clear(Game.save_path)
	var scene: PackedScene = load("res://ui/main.tscn")
	main = scene.instantiate()
	add_child(main)
	await _settle(8)
	if OS.get_environment("SMA_BETA22_ONLY") == "1":
		Game.new_game("beta22-flagship")
		await _settle(4)
		_dismiss_story()
		Game.office["owned"] = ["espresso_bar", "research_board", "bloomberg_rig", "server_rack"]
		Game.submit_order({"ticker": "NVDO", "side": "buy", "type": "market", "qty": 120})
		_dismiss_story()
		Game.submit_order({"ticker": "MSFY", "side": "buy", "type": "market", "qty": 40})
		for d in 10:
			Game._advance_steps(SmaExchange.SESSION_SECONDS, false)
			_dismiss_story()
		Game.submit_order({"ticker": "MSFY", "side": "sell", "type": "market", "qty": 40})
		Game.intro["complete"] = true
		var tr_list: Array = Game.exchange.state["account"]["trades"]
		if tr_list.size() >= 2:
			Game.set_journal_entry(SmaJournal.fill_key(tr_list[0], 0), "dip_buy", "EMA20 bounce")
			Game.set_journal_entry(SmaJournal.fill_key(tr_list[1], 1), "trend", "Cloud momentum")
		Game.deploy_quant_bot("NVDO", "ma_cross", 15000.0, 6.0)
		Game.deploy_quant_bot("APLA", "rsi_rebound", 10000.0, 8.0)
		Game.run_quant_bots_step(-1, true)
		if main._pixel_fx != null:
			main._pixel_fx._popups.clear()
			main._pixel_fx._sparks.clear()
			main._pixel_fx.queue_redraw()
		main._refresh_nav()
		main.navigate("quant")
		main._screens["quant"].refresh("shot")
		await _settle(5)
		await _shot("beta22_quant_bots")
		Game.select_ticker("NVDO")
		main.navigate("trade")
		var ts22: SmaTradeScreen = main._screens["trade"]
		ts22._on_timeframe("1D")
		ts22.set_risk_sizer_open(true)
		ts22.refresh()
		await _settle(5)
		await _shot("beta22_risk_sizer")
		var pal: SmaCommandPalette = main.open_command_palette()
		if pal != null:
			pal._search.text = ""
			pal._refresh_results("")
		await _settle(4)
		await _shot("beta22_cmd_palette")
		if pal != null and is_instance_valid(pal):
			pal._close()
		main.navigate("flash_trainer")
		var fl22: SmaFlashTrainerScreen = main._screens["flash_trainer"]
		fl22.refresh("shot")
		await _settle(5)
		await _shot("beta22_flash_trainer")
		main.navigate("portfolio")
		var pf22: SmaPortfolioScreen = main._screens["portfolio"]
		pf22.refresh("shot")
		await _settle(4)
		var pf_scroll := pf22.get_child(0).get_child(0) as ScrollContainer
		if pf_scroll != null:
			pf_scroll.scroll_vertical = 1200
		await _settle(4)
		await _shot("beta22_journal")
		main._on_office_hotspot("shop", {})
		await _settle(5)
		await _shot("beta22_office_perks")
		SmaSaveService.clear(Game.save_path)
		Game.save_path = SmaSaveService.SAVE_PATH
		get_tree().quit(0)
		return
	if OS.get_environment("SMA_BETA21_ONLY") == "1":
		Game.new_game("beta21-pro")
		await _settle(4)
		_dismiss_story()
		Game.submit_order({"ticker": "NVDO", "side": "buy", "type": "market", "qty": 320})
		_dismiss_story()
		Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 40})
		Game._advance_steps(SmaExchange.SESSION_SECONDS, false)
		_dismiss_story()
		Game.submit_order({"ticker": "APLA", "side": "sell", "type": "market", "qty": 40})
		Game.submit_order({"ticker": "MSFY", "side": "buy", "type": "market", "qty": 25})
		for d in 3:
			Game._advance_steps(SmaExchange.SESSION_SECONDS, false)
			_dismiss_story()
		Game.intro["complete"] = true
		if main._pixel_fx != null:
			main._pixel_fx._popups.clear()
			main._pixel_fx._sparks.clear()
			main._pixel_fx.queue_redraw()
		main._refresh_nav()
		main.navigate("dashboard")
		main._screens["dashboard"].refresh()
		await _settle(5)
		await _shot("beta21_event_desk")
		main.navigate("portfolio")
		main._screens["portfolio"].refresh("shot")
		await _settle(5)
		await _shot("beta21_behavioral_lab")
		Game.select_ticker("NVDO")
		main.navigate("trade")
		var ts21: SmaTradeScreen = main._screens["trade"]
		ts21._on_timeframe("1D")
		ts21._on_subpane("macd")
		ts21._subpane_buttons["macd"].set_pressed_no_signal(true)
		var c21: SmaCandleChart = ts21._chart
		var last_p := float(Game.exchange.quote("NVDO").get("last", 120.0))
		c21.add_user_hline(last_p * 1.07)
		c21.add_user_hline(last_p * 0.93)
		if c21.candles.size() > 30:
			c21._ruler_active = true
			c21._ruler_start_abs = c21.candles.size() - 24
			c21._ruler_end_abs = c21.candles.size() - 4
			c21._ruler_start_price = float(c21.candles[c21._ruler_start_abs]["l"])
			c21._ruler_end_price = float(c21.candles[c21._ruler_end_abs]["h"])
		c21.queue_redraw()
		ts21.refresh()
		await _settle(5)
		await _shot("beta21_chart_macd_draw")
		SmaSaveService.clear(Game.save_path)
		Game.save_path = SmaSaveService.SAVE_PATH
		get_tree().quit(0)
		return
	if OS.get_environment("SMA_BETA20_ONLY") == "1":
		Game.new_game("beta20-smooth")
		await _settle(4)
		_dismiss_story()
		Game.submit_order({"ticker": "NVDO", "side": "buy", "type": "market", "qty": 80})
		_dismiss_story()
		Game.submit_order({"ticker": "MSFY", "side": "buy", "type": "market", "qty": 30})
		Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 20})
		for d in 4:
			Game._advance_steps(SmaExchange.SESSION_SECONDS, false)
			_dismiss_story()
		Game.exchange.state["account"]["cash"] = float(Game.exchange.state["account"]["cash"]) + 2500.0
		Game.intro["complete"] = true
		if main._pixel_fx != null:
			main._pixel_fx._popups.clear()
			main._pixel_fx._sparks.clear()
			main._pixel_fx.queue_redraw()
		main._refresh_nav()
		main.navigate("dashboard")
		main._screens["dashboard"].refresh()
		await _settle(5)
		await _shot("beta20_dashboard_recap")
		main.navigate("career")
		main._screens["career"].refresh()
		await _settle(5)
		await _shot("beta20_career_live_track")
		var soon_tk := "NVDO"
		for tk in SmaCompanyCatalog.load_companies().keys():
			var ner := SmaEarnings.next_for_ticker(String(tk), Game.get_day())
			if not ner.is_empty() and int(ner.get("daysUntil", 99)) <= 12:
				soon_tk = String(tk)
				break
		Game.select_ticker(soon_tk)
		main.navigate("trade")
		var ts20: SmaTradeScreen = main._screens["trade"]
		ts20._on_timeframe("1D")
		ts20.refresh()
		await _settle(5)
		await _shot("beta20_trade_earnings_feed")
		SmaSaveService.clear(Game.save_path)
		Game.save_path = SmaSaveService.SAVE_PATH
		get_tree().quit(0)
		return
	if OS.get_environment("SMA_BETA19_ONLY") == "1":
		Game.new_game("beta19-rivals")
		await _settle(4)
		_dismiss_story()
		Game.submit_order({"ticker": "NVDO", "side": "buy", "type": "market", "qty": 60})
		_dismiss_story()
		Game.submit_order({"ticker": "MSFY", "side": "buy", "type": "market", "qty": 30})
		for d in 5:
			Game._advance_steps(SmaExchange.SESSION_SECONDS, false)
			_dismiss_story()
		Game._advance_steps(900, true)
		Game.intro["complete"] = true
		if main._pixel_fx != null:
			main._pixel_fx._popups.clear()
			main._pixel_fx._sparks.clear()
			main._pixel_fx.queue_redraw()
		main.navigate("dashboard")
		main._screens["dashboard"].refresh()
		await _settle(5)
		await _shot("beta19_rivals_dashboard")
		Game.narrative.start_story("earnings_paradox")
		Game.narrative.advance()
		await _settle(5)
		await _shot("beta19_earnings_story")
		SmaSaveService.clear(Game.save_path)
		Game.save_path = SmaSaveService.SAVE_PATH
		get_tree().quit(0)
		return
	if OS.get_environment("SMA_BETA18_ONLY") == "1":
		Game.new_game("beta18-attribution")
		await _settle(4)
		_dismiss_story()
		for uid in Game.academy["units"].keys():
			Game.academy["units"][uid]["completed"] = true
			Game.academy_mark_section_read(String(uid), "s1")
		var day_now: int = Game.get_day()
		Game.exchange.state["companies"]["BOEN"]["last"] = float(Game.exchange.state["companies"]["BOEN"]["prevClose"]) * 0.935
		Game.exchange.state["companies"]["BOEN"]["fairValue"] = Game.exchange.state["companies"]["BOEN"]["last"]
		Game.exchange.state["corporateActions"].push_front({
			"type": "offering", "ticker": "BOEN", "day": day_now, "ratio": 0.09, "impact": -0.065,
		})
		Game.exchange.refresh_liquidity("BOEN")
		Game.exchange.state["quotes"].erase("BOEN")
		Game.select_ticker("BOEN")
		main.navigate("trade")
		var ts18: SmaTradeScreen = main._screens["trade"]
		ts18._on_timeframe("1D")
		ts18.refresh()
		await _settle(4)
		var chart18: SmaCandleChart = ts18._chart
		if chart18._visible.size() > 15:
			var target_idx := chart18._visible.size() - 12
			for idx in range(chart18._visible.size() - 1, 5, -1):
				var d_key := String(chart18._visible[idx].get("d", ""))
				if chart18.candle_notes.has(d_key):
					target_idx = idx
					break
			chart18._hover_index = target_idx
			chart18._hover_pos = Vector2(
				chart18._left + chart18._slot * (float(target_idx) + 0.5),
				(chart18._top + chart18._price_bottom) * 0.45)
			chart18.queue_redraw()
		await _settle(4)
		await _shot("beta18_attribution_trade")
		SmaSaveService.clear(Game.save_path)
		Game.save_path = SmaSaveService.SAVE_PATH
		get_tree().quit(0)
		return
	if OS.get_environment("SMA_BETA17_ONLY") == "1":
		Game.new_game("beta17-realism")
		await _settle(4)
		_dismiss_story()
		for uid in Game.academy["units"].keys():
			Game.academy["units"][uid]["completed"] = true
			Game.academy_mark_section_read(String(uid), "s1")
		Game.exchange.state["dayIndex"] = 12
		var pre_ticker := "NVDO"
		var cur_day: int = Game.get_day()
		for tk in SmaCompanyCatalog.load_companies().keys():
			var ivs := SmaOptions.earnings_iv_state(String(tk), cur_day)
			if String(ivs.get("status", "")) == "preEarnings":
				pre_ticker = String(tk)
				break
		Game.select_ticker(pre_ticker)
		main.navigate("options")
		var os17: SmaOptionsScreen = main._screens["options"]
		os17._ticker = pre_ticker
		os17.refresh()
		await _settle(5)
		await _shot("beta17_options_iv")
		main.navigate("etf")
		var etfs17: SmaEtfScreen = main._screens["etf"]
		etfs17._selected = "SEMI"
		etfs17.refresh()
		await _settle(5)
		await _shot("beta17_etf_8funds")
		var conb_cs: Dictionary = Game.exchange.state["companies"]["CONB"]
		conb_cs["last"] = float(conb_cs["prevClose"]) * 0.91
		conb_cs["fairValue"] = conb_cs["last"]
		Game.exchange.refresh_liquidity("CONB")
		Game.exchange.state["quotes"].erase("CONB")
		Game.select_ticker("CONB")
		main.navigate("trade")
		var ts17: SmaTradeScreen = main._screens["trade"]
		ts17._on_timeframe("1D")
		ts17._on_side("short")
		ts17.refresh()
		await _settle(5)
		await _shot("beta17_trade_htb_stress")
		SmaSaveService.clear(Game.save_path)
		Game.save_path = SmaSaveService.SAVE_PATH
		get_tree().quit(0)
		return
	if OS.get_environment("SMA_BETA16_ONLY") == "1":
		Game.new_game("beta16-earnings")
		await _settle(4)
		_dismiss_story()
		for uid in ["u1", "u2", "u3", "u4", "u5", "u6", "u7", "u8", "u9", "u10", "u11", "u12"]:
			if Game.academy["units"].has(uid):
				Game.academy["units"][uid]["completed"] = true
		Game.set_chart_timeframe("1D")
		var pick_ticker := "NVDO"
		var recent_hist := SmaEarnings.recent_historical(Game.get_day(),
			String(Game.exchange.state.get("seed", "beta16-earnings")), 40)
		for ev in recent_hist:
			if String(ev.get("template", "")) == "earningsBeat" and float(ev.get("pct", 0.0)) < 0.0:
				pick_ticker = String(ev["ticker"])
				break
		Game.select_ticker(pick_ticker)
		main.navigate("earnings")
		await _settle(5)
		await _shot("beta16_earnings_center")
		main.navigate("statements")
		await _settle(5)
		await _shot("beta16_statements_400")
		SmaSaveService.clear(Game.save_path)
		Game.save_path = SmaSaveService.SAVE_PATH
		get_tree().quit(0)
		return
	if OS.get_environment("SMA_BETA15_ONLY") == "1":
		Game.new_game("beta15-stocks")
		await _settle(4)
		_dismiss_story()
		for uid in ["u1", "u2", "u3", "u4", "u5", "u6", "u7", "u8"]:
			if Game.academy["units"].has(uid):
				Game.academy["units"][uid]["completed"] = true
		main.navigate("market")
		await _settle(5)
		await _shot("beta15_market_100")
		Game.select_ticker("TSMX")
		main.navigate("trade")
		var ts15: SmaTradeScreen = main._screens["trade"]
		ts15._on_timeframe("1D")
		ts15._boll_toggle.button_pressed = true
		ts15._sync_chart_overlays()
		ts15.refresh()
		await _settle(5)
		await _shot("beta15_tsmx_kline")
		ts15._open_financials()
		await _settle(5)
		await _shot("beta15_tsmx_financials")
		SmaSaveService.clear(Game.save_path)
		Game.save_path = SmaSaveService.SAVE_PATH
		get_tree().quit(0)
		return
	if OS.get_environment("SMA_FONT_CHECK") == "1":
		Game.new_game("font-check")
		await _settle(4)
		_dismiss_story()
		Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 30})
		_dismiss_story()
		for i in 6:
			Game.step_minute()
		main.navigate("settings")
		await _settle(5)
		await _shot("beta14_settings_comfortable")
		Game.set_font_scale("large")
		main.navigate("trade")
		await _settle(5)
		await _shot("beta14_trade_large")
		Game.set_font_scale("xlarge")
		main.navigate("settings")
		await _settle(5)
		await _shot("beta14_settings_xlarge")
		Game.set_font_scale("comfortable")
		SmaSaveService.clear(Game.save_path)
		Game.save_path = SmaSaveService.SAVE_PATH
		get_tree().quit(0)
		return
	if OS.get_environment("SMA_BETA12_ONLY") == "1":
		await _capture_beta12_showcase()
		SmaSaveService.clear(Game.save_path)
		Game.save_path = SmaSaveService.SAVE_PATH
		get_tree().quit(0)
		return
	if OS.get_environment("SMA_BETA10_ONLY") == "1":
		Game.new_game("screenshot-seed")
		await _settle(4)
		_dismiss_story()
		Game.academy_mark_section_read("u4", "s1")
		Game.academy_mark_section_read("u4", "s3")
		Game.academy_mark_section_read("u19", "s1")
		Game.academy_mark_section_read("u20", "s1")
		Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 60})
		_dismiss_story()
		for i in 12:
			Game.step_minute()
		Game.submit_order({"ticker": "APLA", "side": "sell", "type": "market", "qty": 20})
		_dismiss_story()
		Game.career["rank"] = 3
		Game.career["certificates"] = [
			{"id": "core_foundations", "day": 0},
			{"id": "risk_execution", "day": 0},
		]
		if not Game.academy["achievements"].has("first_trade"):
			Game.academy["achievements"].append("first_trade")
		Game.academy["xp"] = 260
		await _capture_beta10_showcase()
		SmaSaveService.clear(Game.save_path)
		Game.save_path = SmaSaveService.SAVE_PATH
		get_tree().quit(0)
		return
	await _shot("start")

	Game.new_game("screenshot-seed")
	await _settle(8)
	await _shot("dialogue")

	for i in 20:
		if not Game.narrative.is_active():
			break
		var view: Dictionary = Game.narrative.current_view()
		if String(view.get("type", "")) == "choice":
			Game.narrative.choose(0)
		else:
			Game.narrative.advance()
	await _settle(4)

	main.navigate("market")
	await _settle(6)
	await _shot("market")

	Game.toggle_watch("APLA")
	var alert_last := float(Game.exchange.quote("APLA").get("last", 0.0))
	Game.add_price_alert("APLA", "above", alert_last * 1.05)
	main.navigate("watchlist")
	await _settle(6)
	await _shot("watchlist")
	main.navigate("screener")
	await _settle(6)
	await _shot("screener")
	main.navigate("earnings")
	await _settle(6)
	await _shot("earnings")
	main.navigate("market")
	await _settle(2)

	main.navigate("trade")
	await _settle(6)
	await _shot("trade")
	Game.academy_mark_section_read("u19", "s1")
	main._screens["trade"].refresh()
	main._screens["trade"]._on_type("stop")
	await _settle(4)
	await _shot("trade_stop")
	main._screens["trade"]._on_type("trailing")
	await _settle(4)
	await _shot("trade_trailing")
	main._screens["trade"]._on_type("market")
	await _settle(2)

	Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 40})
	for i in 10:
		if not Game.narrative.is_active():
			break
		var story_view: Dictionary = Game.narrative.current_view()
		if String(story_view.get("type", "")) == "choice":
			Game.narrative.choose(0)
		else:
			Game.narrative.advance()
	for i in 8:
		Game.step_minute()
	await _settle(6)
	var trade_screen = main._screens["trade"]
	trade_screen._right_scroll.scroll_vertical = 100000
	await _settle(4)
	await _shot("trade_filled")
	Game.academy_mark_section_read("u4", "s3")
	trade_screen.refresh()
	trade_screen._right_scroll.scroll_vertical = 0
	await _settle(4)
	if trade_screen._oco_card.visible:
		var oco_last := float(Game.exchange.quote(Game.selected_ticker).get("last", 0.0))
		trade_screen._oco_tp.value = SmaFormat.round_to(oco_last * 1.1, 2)
		trade_screen._oco_stop.value = SmaFormat.round_to(oco_last * 0.9, 2)
		await _settle(4)
		await _shot("trade_oco")
	Game.set_layout("advanced")
	await _settle(6)
	main.navigate("trade")
	await _settle(6)
	await _shot("trade_advanced")
	Game.set_layout("beginner")
	await _settle(6)
	main.navigate("trade")
	await _settle(4)

	main.navigate("portfolio")
	await _settle(6)
	await _shot("portfolio")

	main.navigate("dashboard")
	await _settle(6)
	await _shot("dashboard")

	main.navigate("academy")
	await _settle(8)
	await _shot("academy")
	var academy_screen = main._screens["academy"]
	academy_screen._open_glossary("stock")
	await _settle(6)
	await _shot("glossary")
	for child in main.get_children():
		if child is SmaGlossaryDialog:
			child._close()
	await _settle(3)
	academy_screen._open_quiz("u1")
	await _settle(6)
	await _shot("quiz")
	for child in main.get_children():
		if child is SmaQuizDialog:
			child._close()
	await _settle(3)
	for unit_id in ["u1", "u2", "u3", "u4"]:
		Game.academy["units"][unit_id]["completed"] = true
	academy_screen._select_unit("u5")
	await _settle(6)
	await _shot("academy_stage2")
	for unit_id in ["u5", "u6", "u7", "u8"]:
		Game.academy["units"][unit_id]["completed"] = true
	academy_screen._select_unit("u9")
	await _settle(6)
	await _shot("academy_stage3")
	academy_screen._open_demo("candle")
	await _settle(6)
	await _shot("demo_candle")
	for child in main.get_children():
		if child is SmaDemoDialog:
			child._close()
	await _settle(3)
	academy_screen._open_demo("indicators")
	await _settle(6)
	for child in main.get_children():
		if child is SmaDemoDialog:
			child._view_period(5)
			child._view_period(10)
			child._answer_indicator(10)
	await _settle(4)
	await _shot("demo_indicators")
	for child in main.get_children():
		if child is SmaDemoDialog:
			child._close()
	await _settle(3)
	academy_screen._open_demo("dcf")
	await _settle(6)
	for child in main.get_children():
		if child is SmaDemoDialog:
			child._calculate_dcf()
	await _settle(4)
	await _shot("demo_dcf")
	for child in main.get_children():
		if child is SmaDemoDialog:
			child._close()
	await _settle(3)
	main.navigate("trade")
	await _settle(6)
	main._screens["trade"]._open_financials()
	await _settle(6)
	await _shot("financials")
	for child in main.get_children():
		if child is SmaFinancialsDialog:
			child._close()
	await _settle(3)
	main.navigate("academy")
	await _settle(4)
	for unit_id in ["u9", "u10", "u11"]:
		Game.academy["units"][unit_id]["completed"] = true
	for unit_id in ["u10", "u11", "u12"]:
		academy_screen._select_unit(unit_id)
		await _settle(4)
		await _shot("academy_%s" % unit_id)
	for unit_id in ["u12", "u13", "u14", "u15"]:
		Game.academy["units"][unit_id]["completed"] = true
	for unit_id in ["u13", "u14", "u15", "u16"]:
		academy_screen._select_unit(unit_id)
		await _settle(4)
		await _shot("academy_%s" % unit_id)
	for demo_id in ["macro", "allocation", "risk", "strategies"]:
		academy_screen._open_demo(demo_id)
		await _settle(6)
		await _shot("demo_%s" % demo_id)
		for child in main.get_children():
			if child is SmaDemoDialog:
				child._close()
		await _settle(3)
	for unit_id in ["u16", "u17", "u18", "u19"]:
		Game.academy["units"][unit_id]["completed"] = true
	for unit_id in ["u17", "u18", "u19", "u20"]:
		academy_screen._select_unit(unit_id)
		await _settle(4)
		await _shot("academy_%s" % unit_id)
	for demo_id in ["shortPnl", "margin", "stopOrder", "orderBook"]:
		academy_screen._open_demo(demo_id)
		await _settle(6)
		await _shot("demo_%s" % demo_id)
		for child in main.get_children():
			if child is SmaDemoDialog:
				child._close()
		await _settle(3)
	for unit_id in ["u20", "u21", "u22", "u23"]:
		Game.academy["units"][unit_id]["completed"] = true
	for unit_id in ["u21", "u22", "u23", "u24"]:
		academy_screen._select_unit(unit_id)
		await _settle(4)
		await _shot("academy_%s" % unit_id)
	for unit_id in ["u24", "u25", "u26", "u27"]:
		Game.academy["units"][unit_id]["completed"] = true
	for unit_id in ["u25", "u26", "u27", "u28"]:
		academy_screen._select_unit(unit_id)
		await _settle(4)
		await _shot("academy_%s" % unit_id)
	for unit_id in ["u28", "u29", "u30", "u31"]:
		Game.academy["units"][unit_id]["completed"] = true
	for unit_id in ["u29", "u30", "u31", "u32"]:
		academy_screen._select_unit(unit_id)
		await _settle(4)
		await _shot("academy_%s" % unit_id)
	for demo_id in ["optionPayoff", "greeks", "strategyPayoff",
			"futuresPnl", "hedge", "stressTest"]:
		academy_screen._open_demo(demo_id)
		await _settle(6)
		await _shot("demo_%s" % demo_id)
		for child in main.get_children():
			if child is SmaDemoDialog:
				child._close()
		await _settle(3)

	Game.academy["units"]["u32"]["completed"] = true
	for unit_id in ["b1", "b2", "b3", "b4", "b5", "b6"]:
		academy_screen._select_unit(unit_id)
		await _settle(4)
		await _shot("academy_%s" % unit_id)
	var academy_left_scroll: ScrollContainer = academy_screen.get_child(0) \
		.get_child(1).get_child(0).get_child(0)
	academy_left_scroll.scroll_vertical = 100000
	await _settle(4)
	await _shot("academy_branches")
	academy_left_scroll.scroll_vertical = 0

	main.navigate("macro")
	await _settle(6)
	await _shot("macro")

	Game.academy_mark_section_read("u21", "s1")
	main.navigate("options")
	await _settle(6)
	await _shot("options")
	Game.set_option_style("american")
	main.navigate("options")
	await _settle(6)
	await _shot("options_american")
	Game.set_option_style("european")
	main.navigate("options")
	await _settle(4)
	var chain := Game.option_chain("APLA")
	if not chain.is_empty():
		var contract := SmaOptions.find_contract(chain, "call", float(chain["strikes"][3]),
			int(chain["expiries"][0]["expiryDay"]))
		Game.buy_option("APLA", "call", float(contract["strike"]),
			int(contract["expiryDay"]), 1)
		_dismiss_story()
		main._screens["options"].refresh()
		await _settle(4)
		await _shot("options_position")

	Game.academy_mark_section_read("u25", "s1")
	main.navigate("options")
	await _settle(6)
	var options_screen = main._screens["options"]
	if not options_screen._chain.is_empty():
		options_screen._select_contract("put",
			float(options_screen._chain["strikes"][1]))
		options_screen._set_mode("sell")
		await _settle(4)
		await _shot("options_sell")
		options_screen._submit()
		await _settle(4)
		await _shot("options_short")
		var strategy_result: Dictionary = Game.open_option_strategy(
			"bullCallSpread", "APLA", 30, 1)
		if bool(strategy_result.get("ok", false)):
			main._screens["options"].refresh()
			await _settle(4)
			await _shot("options_strategy")
		var options_scroll: ScrollContainer = options_screen.get_child(0).get_child(0)
		options_scroll.scroll_vertical = 100000
		await _settle(6)
		await _shot("options_positions")
		options_scroll.scroll_vertical = 0

	Game.academy_mark_section_read("u29", "s1")
	main.navigate("futures")
	await _settle(6)
	await _shot("futures")
	var futures_screen = main._screens["futures"]
	if not futures_screen._chain.is_empty():
		futures_screen._submit()
		await _settle(4)
		futures_screen._set_side("short")
		await _settle(4)
		futures_screen._submit()
		await _settle(4)
		await _shot("futures_positions")

	main.navigate("multiasset")
	await _settle(6)
	await _shot("multiasset")
	Game.buy_bond("gov2", 2)
	Game.buy_fx("EURUSD", 1000)
	Game.buy_commodity("gold", 2)
	Game.buy_crypto("BTC", 0.01)
	main._screens["multiasset"].refresh()
	await _settle(4)
	await _shot("multiasset_positions")
	main._screens["multiasset"]._active_tab = "crypto"
	main._screens["multiasset"].refresh("tab")
	await _settle(4)
	await _shot("multiasset_bottom")
	main._screens["multiasset"]._active_tab = "bonds"
	main._screens["multiasset"].refresh("tab")

	main.navigate("history")
	await _settle(6)
	await _shot("history_scenarios")
	var history_screen = main._screens["history"]
	await history_screen._start_scenario("2008-crisis")
	await _settle(8)
	await _shot("history_lab")
	history_screen._advance_day()
	await _settle(6)
	await _shot("history_lab_day")

	main.navigate("story")
	await _settle(6)
	await _shot("story")

	Game.narrative.start_story("opening")
	await _settle(6)
	await _shot("dialogue_replay")
	for i in 12:
		if not Game.narrative.is_active():
			break
		var replay_view: Dictionary = Game.narrative.current_view()
		if String(replay_view.get("type", "")) == "choice":
			Game.narrative.choose(0)
		else:
			Game.narrative.advance()
	await _settle(3)

	Game.step_day()
	await _settle(3)
	await _shot("fast_forward")
	for i in 1200:
		if not Game.is_fast_forwarding():
			break
		await get_tree().process_frame
	for i in 12:
		if not Game.narrative.is_active():
			break
		var view: Dictionary = Game.narrative.current_view()
		if String(view.get("type", "")) == "choice":
			Game.narrative.choose(0)
		else:
			Game.narrative.advance()
	main.navigate("market")
	await _settle(6)
	await _shot("market_day1")

	main.navigate("replay")
	await _settle(8)
	await _shot("replay")
	main._screens["replay"]._previous()
	await _settle(6)
	await _shot("replay_scrub")

	main.navigate("news")
	await _settle(6)
	await _shot("news")

	main.navigate("etf")
	await _settle(6)
	await _shot("etf")
	Game.academy["units"]["u7"]["completed"] = true
	Game.submit_order({"ticker": "MKT", "side": "buy", "type": "market", "qty": 10})
	main._screens["etf"].refresh()
	await _settle(4)
	await _shot("etf_position")

	main.navigate("challenges")
	await _settle(6)
	await _shot("challenges")
	Game.start_challenge("firstProfit")
	main._screens["challenges"].refresh()
	await _settle(4)
	await _shot("challenges_active")
	Game.abandon_challenge()

	Game.career["rank"] = 5
	main.navigate("career")
	await _settle(6)
	await _shot("career")
	main._screens["career"]._active_tab = "certs"
	main._screens["career"].refresh("tab")
	await _settle(4)
	await _shot("career_ladder")
	main._screens["career"]._active_tab = "promotion"
	main._screens["career"].refresh("tab")

	Game.create_fund({
		"name": I18n.t("fund.defaultName"), "strategy": "longOnly", "riskProfile": "balanced",
		"initialAum": 1000000.0, "managementRate": 0.02, "performanceRate": 0.2,
		"benchmarkId": "index", "hurdleRate": 0.0, "leverageEnabled": false,
		"taxProfileId": "none",
	})
	_dismiss_story()
	Game.fund_buy("APLA", 200)
	Game.fund_buy("MSFY", 150)
	main.navigate("fund")
	await _settle(8)
	await _shot("fund")
	main._screens["fund"]._active_tab = "risk"
	main._screens["fund"].refresh("tab")
	await _settle(4)
	await _shot("fund_bottom")
	main._screens["fund"]._active_tab = "quant"
	Game.fund_generate_plan()
	main._screens["fund"].refresh("tab")
	await _settle(6)
	await _shot("fund_plan")
	main._screens["fund"]._run_optimizer()
	await _settle(8)
	var fund_scroll: ScrollContainer = main._screens["fund"]._scroll
	var fund_body: Control = main._screens["fund"]._body
	if fund_body.get_child_count() > 0:
		fund_scroll.ensure_control_visible(fund_body.get_child(fund_body.get_child_count() - 1))
	await _settle(6)
	await _shot("fund_optimizer")
	fund_scroll.scroll_vertical = 0
	main._screens["fund"]._active_tab = "overview"
	main._screens["fund"]._scroll.scroll_vertical = 0
	main._screens["fund"].refresh("tab")

	main.navigate("quant")
	await _settle(10)
	await _shot("quant")
	var quant_scroll: ScrollContainer = main._screens["quant"].get_child(0).get_child(0)
	quant_scroll.scroll_vertical = 600
	await _settle(4)
	await _shot("quant_results")
	quant_scroll.scroll_vertical = 0
	main.navigate("tax")
	await _settle(6)
	await _shot("tax")
	var tax_scroll: ScrollContainer = main._screens["tax"].get_child(0).get_child(0)
	tax_scroll.scroll_vertical = 100000
	await _settle(4)
	await _shot("tax_bottom")
	tax_scroll.scroll_vertical = 0
	main.navigate("statements")
	await _settle(6)
	await _shot("statements")
	main.navigate("glossary")
	await _settle(6)
	await _shot("glossary_page")
	main.navigate("sandbox")
	await _settle(6)
	await _shot("sandbox")
	main.navigate("roadmap")
	await _settle(6)
	await _shot("roadmap")
	main.navigate("boundaries")
	await _settle(6)
	await _shot("boundaries")
	main.navigate("settings")
	await _settle(6)
	await _shot("settings")
	var settings_scroll: ScrollContainer = main._screens["settings"].get_child(0).get_child(0)
	settings_scroll.scroll_vertical = 100000
	await _settle(4)
	await _shot("settings_bottom")

	Game.set_layout("advanced")
	await _settle(6)
	main.navigate("dashboard")
	await _settle(6)
	await _shot("dashboard_advanced")
	Game.set_layout("beginner")
	await _settle(4)

	Game.set_theme("light")
	await _settle(8)
	main.navigate("dashboard")
	await _settle(8)
	await _shot("dashboard_light")
	main.navigate("market")
	await _settle(6)
	await _shot("market_light")
	main.navigate("replay")
	await _settle(8)
	await _shot("replay_light")
	main.navigate("settings")
	await _settle(6)
	await _shot("settings_light")
	main.navigate("trade")
	await _settle(8)
	main._screens["trade"]._on_timeframe("1D")
	await _settle(6)
	await _shot("trade_light")
	main.navigate("quant")
	await _settle(8)
	await _shot("quant_light")
	main.navigate("fund")
	await _settle(8)
	await _shot("fund_light")
	main.navigate("academy")
	await _settle(8)
	main._screens["academy"]._open_demo("optionPayoff")
	await _settle(8)
	await _shot("demo_optionPayoff_light")
	for child in main.get_children():
		if child is SmaDemoDialog:
			child._close()
	await _settle(4)

	Game.set_theme("pixel")
	await _settle(6)

	I18n.set_locale("en")
	Game.settings["locale"] = "en"
	await _settle(10)
	main.navigate("dashboard")
	await _settle(8)
	await _shot("dashboard_en")
	main.navigate("market")
	await _settle(6)
	await _shot("market_en")
	main.navigate("trade")
	await _settle(8)
	main._screens["trade"]._on_timeframe("1D")
	await _settle(6)
	await _shot("trade_en")
	main.navigate("replay")
	await _settle(8)
	await _shot("replay_en")
	main.navigate("fund")
	main._screens["fund"]._active_tab = "quant"
	main._screens["fund"].refresh("tab")
	await _settle(8)
	main._screens["fund"]._run_optimizer()
	await _settle(8)
	var fund_scroll_en: ScrollContainer = main._screens["fund"]._scroll
	var fund_body_en: Control = main._screens["fund"]._body
	if fund_body_en.get_child_count() > 0:
		fund_scroll_en.ensure_control_visible(fund_body_en.get_child(fund_body_en.get_child_count() - 1))
	await _settle(6)
	await _shot("fund_optimizer_en")
	I18n.set_locale("zh_CN")
	Game.settings["locale"] = "zh_CN"
	await _settle(10)
	await _capture_beta10_showcase()

	SmaSaveService.clear(Game.save_path)
	Game.save_path = SmaSaveService.SAVE_PATH
	get_tree().quit(0)


func _capture_beta10_showcase() -> void:
	_dismiss_story()
	main.navigate("trade")
	var ts: SmaTradeScreen = main._screens["trade"]
	ts._on_timeframe("1D")
	ts._boll_toggle.button_pressed = true
	ts._px_step_toggle.button_pressed = true
	ts._sync_chart_overlays()
	ts.refresh()
	await _settle(6)
	if main._pixel_fx != null:
		main._pixel_fx._popups.clear()
		main._pixel_fx._sparks.clear()
		main._pixel_fx.spawn_trade_fill({
			"ticker": "APLA", "qty": 40, "price": 182.40,
			"action": "openLong", "side": "buy", "realized": 148.60,
		})
		main._pixel_fx.spawn_xp_gain(45)
	await get_tree().process_frame
	await _shot("beta10_trade_stepped")
	if main._pixel_fx != null:
		main._pixel_fx._popups.clear()
		main._pixel_fx._sparks.clear()
		main._pixel_fx.queue_redraw()

	main._on_office_hotspot("mentor", {"mentor": "lin_lan"})
	await _settle(4)
	await _shot("beta10_mentor_diag")
	for child in main.get_children():
		if child is SmaOfficePopupDialog:
			child._close()
	await _settle(3)

	main._on_office_hotspot("honors", {})
	await _settle(4)
	await _shot("beta10_honors_case")
	for child in main.get_children():
		if child is SmaOfficePopupDialog:
			child._close()
	await _settle(3)

	main.navigate("market")
	await _settle(4)
	if main._office_banner != null:
		var q_txt := I18n.t("pixelOffice.quip.1")
		main._office_banner._quip_text = q_txt
		main._office_banner._quip_timer = 5.0
		main._office_banner.queue_redraw()
		main._on_office_hotspot("coffee", {"pos": Vector2(440, 130), "quip": q_txt})
	await get_tree().process_frame
	await _shot("beta10_coffee_easter")

	main.navigate("dashboard")
	await _settle(5)
	await _shot("beta11_dashboard_desk")

	Game.toggle_watch("APLA")
	Game.toggle_watch("NVDO")
	var alert_px := float(Game.exchange.quote("APLA").get("last", 180.0))
	Game.add_price_alert("APLA", "above", SmaFormat.round_to(alert_px * 1.03, 2))
	main.navigate("watchlist")
	await _settle(5)
	await _shot("beta11_watchlist_desk")
	main.navigate("screener")
	await _settle(5)
	await _shot("beta11_screener_desk")
	main.navigate("earnings")
	await _settle(5)
	await _shot("beta11_earnings_desk")

	Game.exchange.state["account"]["equityHistory"] = [
		{"day": 0, "equity": 100000.0},
		{"day": 1, "equity": 100640.0},
		{"day": 2, "equity": 100280.0},
		{"day": 3, "equity": 101420.0},
		{"day": 4, "equity": 101950.0},
		{"day": 5, "equity": 103180.0},
		{"day": 6, "equity": 102890.0},
		{"day": 7, "equity": 104560.0},
	]
	main.navigate("portfolio")
	main._screens["portfolio"]._last_rebuild = 0
	main._screens["portfolio"].refresh("force")
	await _settle(5)
	await _shot("beta11_portfolio_crt")

	main.navigate("academy")
	await _settle(4)
	main._screens["academy"]._open_demo("optionPayoff")
	await _settle(5)
	await _shot("beta11_demo_payoff")
	for child in main.get_children():
		if child is SmaDemoDialog:
			child._close()
	await _settle(3)

	Game.set_theme("light")
	await _settle(6)
	_dismiss_story()
	main.navigate("trade")
	var ts_light: SmaTradeScreen = main._screens["trade"]
	ts_light._on_timeframe("1D")
	ts_light._boll_toggle.button_pressed = true
	ts_light._sync_chart_overlays()
	ts_light.refresh()
	await _settle(5)
	await _shot("beta11_kairosoft_light")
	main.navigate("market")
	await _settle(5)
	await _shot("beta11_kairosoft_market")
	Game.set_theme("pixel")
	await _settle(5)


func _capture_beta12_showcase() -> void:
	var had_daily := SmaSaveService.exists(Game.DAILY_RECORDS_PATH)
	var orig_daily := Game.daily_records.duplicate(true)

	Game.new_game("beta12-showcase")
	await _settle(4)
	_dismiss_story()
	Game.set_player_name("林小望")
	Game.career["rank"] = 4
	Game.career["certificates"] = [
		{"id": "core_foundations", "day": 0},
		{"id": "risk_execution", "day": 2},
		{"id": "quant_derivatives", "day": 5},
	]
	Game.academy["xp"] = 2400
	Game.academy["achievements"] = ["first_trade", "profit_1k", "diversified", "unit_master"]
	for uid in ["u1", "u2", "u3", "u4", "u17", "u19", "u20", "u32"]:
		if Game.academy["units"].has(uid):
			Game.academy["units"][uid]["completed"] = true
	Game.fund["status"] = "active"
	Game.fund["name"] = "远望阿尔法一号"
	Game.fund["employees"] = [
		{"role": "research", "hiredDay": 1},
		{"role": "trader", "hiredDay": 2},
		{"role": "risk", "hiredDay": 3},
		{"role": "quant", "hiredDay": 4},
	]
	Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 60})
	_dismiss_story()
	for i in 10:
		Game.step_minute()
	Game.exchange.state["account"]["equityHistory"] = [
		{"day": 0, "equity": 100000.0},
		{"day": 1, "equity": 101280.0},
		{"day": 2, "equity": 100850.0},
		{"day": 3, "equity": 103420.0},
		{"day": 4, "equity": 105190.0},
		{"day": 5, "equity": 104760.0},
		{"day": 6, "equity": 108640.0},
		{"day": 7, "equity": 112480.0},
	]
	Game.exchange.state["account"]["cash"] = 101800.0

	# Purchase 5 items and leave 1 affordable in the shop so both states show!
	for iid in ["espresso_bar", "lucky_cat", "bloomberg_rig", "world_clocks", "bull_statue"]:
		Game.purchase_office_item(iid)

	# 1. Upgraded Kairosoft Office Banner + Trade Terminal
	main.navigate("trade")
	if main._office_banner != null:
		main._office_banner.refresh_state()
	await _settle(6)
	await _shot("beta12_office_upgraded")

	# 2. Kairosoft Renovation Workshop Modal
	main._on_office_hotspot("shop", {})
	await _settle(5)
	await _shot("beta12_renovation_shop")
	for child in main.get_children():
		if child is SmaOfficePopupDialog:
			child._close()
	await _settle(3)

	# 3. PC-98 Portrait Micro-Animation & Crisis Emote Badge
	if Game.narrative != null:
		var target_st := "black_friday" if Game.narrative.stories.has("black_friday") else "opening"
		Game.narrative.seen.erase(target_st)
		Game.narrative.start_story(target_st)
		for step_i in 4:
			if not Game.narrative.is_active():
				break
			var cv: Dictionary = Game.narrative.current_view()
			if String(cv.get("portrait", "")) != "" and String(cv.get("characterId", "")) != "":
				break
			Game.narrative.advance()
	await _settle(3)
	if main._dialogue != null and main._dialogue._portrait_anim != null:
		main._dialogue._portrait_anim.mood = "crisis"
		main._dialogue._portrait_anim.force_mouth_open = true
		main._dialogue._portrait_anim.queue_redraw()
	await _settle(3)
	await _shot("beta12_portrait_anim")
	if main._dialogue != null and main._dialogue._portrait_anim != null:
		main._dialogue._portrait_anim.force_mouth_open = false
	_dismiss_story()
	await _settle(3)

	# 4. Gold-Rimmed 16-bit Pixel Diploma / Battle Poster Modal
	var poster: SmaReportPoster = main.open_poster()
	await _settle(6)
	await _shot("beta12_diploma_poster")
	if poster != null and is_instance_valid(poster):
		if poster._saved_user_path != "":
			DirAccess.remove_absolute(ProjectSettings.globalize_path(poster._saved_user_path))
		poster._close()
	await _settle(3)

	# 5. Daily Same-Seed 10-Day Sprint HUD + Leaderboard
	Game.save_game(false)
	Game.daily_records = SmaDailyChallenge.normalize_records([
		{"code": "2026-11-25", "grade": "S", "score": 1542, "returnPct": 7.45, "maxDrawdownPct": 1.12, "trades": 6},
		{"code": "2026-11-24", "grade": "A", "score": 1318, "returnPct": 4.20, "maxDrawdownPct": 0.95, "trades": 5},
	])
	Game.start_daily_sprint("2026-11-26")
	Game.submit_order({"ticker": "NVDO", "side": "buy", "type": "market", "qty": 45})
	for d in 4:
		Game.exchange.state["dayIndex"] = d + 1
		Game.exchange.state["account"]["equityHistory"].append({"day": d, "equity": 100000.0 + float(d + 1) * 980.0})
	Game.exchange.state["account"]["cash"] += 3850.0
	Game.record_daily_sprint()
	main.navigate("challenges")
	await _settle(6)
	await _shot("beta12_daily_sprint")

	Game.exit_sandbox()
	Game.daily_records = orig_daily
	if had_daily:
		SmaSaveService.export_to(Game.DAILY_RECORDS_PATH, {"records": orig_daily})
	else:
		SmaSaveService.clear(Game.DAILY_RECORDS_PATH)


func _verify_core_quality() -> void:
	var scene := _verification_scene()
	I18n.set_locale("zh_CN")
	Game.settings["showPixelOffice"] = true
	Game.settings["reducedMotion"] = true
	Game.set_theme("pixel")
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.new_game("core-quality-1")
	_dismiss_story()
	Game.set_paused(true)
	main.navigate("dashboard", true)
	for key in ["toast.saved", "wallet.insufficient", "toast.importOk"]:
		Game.toast(I18n.t(key))
	for index in 3:
		await _settle(3)
		await _shot("core_quality_1_toast_%d" % (index + 1), window)
		if index < 2:
			await get_tree().create_timer(1.72).timeout

	Game.exchange.apply_market_catalyst({
		"ticker": "APLA", "headline": "short_squeeze_open",
		"moves": [{"ticker": "APLA", "pct": 2.0}],
	})
	Game.select_ticker("APLA")
	Game.set_chart_timeframe("1D")
	main.navigate("earnings", true)
	await _settle(4)
	await _shot("core_quality_1_opening_quote", window)

	Game.set_theme("light")
	main.navigate("dashboard", true)
	await _settle(4)
	await _shot("core_quality_1_light", window)
	main.navigate("trade", true)
	await _settle(4)
	await _shot("core_quality_1_light_trade", window)
	main.navigate("dashboard", true)
	window.size = Vector2i(1280, 720)
	await _settle(4)
	await _shot("core_quality_1_compact", window)
	window.size = Vector2i(390, 720)
	await _settle(4)
	await _shot("core_quality_1_phone", window)
	main._open_toast_history()
	await _settle(4)
	await _shot("core_quality_1_phone_history", main._toast_history)


func _verify_core_layout() -> void:
	var scene := _verification_scene()
	I18n.set_locale("zh_CN")
	Game.set_pixel_office_mode("auto")
	Game.settings["reducedMotion"] = true
	Game.set_theme("pixel")
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.new_game("core-quality-2")
	_dismiss_story()
	Game.set_paused(true)
	Game.set_chart_timeframe("1D")
	SmaIpoDesk.spawn_offering(Game.career, 0, "core-quality-2", 3.25, {"hot": ["technology"]}, "CLDA")
	SmaMicroEvents.spawn_halt(Game.career, 0, "core-quality-2", {"LLLY": 195.0}, "halt_fda")
	SmaVisitors.ensure_state(Game.office)["active"] = {
		"id": "barista", "spawnDay": 0, "expiresDay": 1, "ticker": "NVDO",
	}
	for layout in [[Vector2i(1440, 900), "desktop"], [Vector2i(1280, 720), "compact"],
			[Vector2i(390, 720), "phone"]]:
		window.size = layout[0]
		await _settle(4)
		for screen in ["dashboard", "market", "trade"]:
			main.navigate(screen, true)
			if screen == "trade" and layout[1] == "phone":
				main._screens["trade"]._select_mobile_tab("order")
			await _settle(4)
			await _shot("core_quality_2_%s_%s" % [layout[1], screen], window)


func _verify_market_treemap() -> void:
	var scene := _verification_scene()
	Game.settings["reducedMotion"] = true
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.new_game("core-quality-5")
	_dismiss_story()
	Game.set_paused(true)
	var rng := SmaRng.new("core-quality-5-market-returns")
	var returns := {"APLA": -5.2, "NVDO": 5.0, "MSFY": -2.4, "GOGO": 2.9, "AMZO": 0.8}
	for ticker: String in Game.exchange.state["companies"]:
		var stock: Dictionary = Game.exchange.state["companies"][ticker]
		var change := float(returns.get(ticker, rng.range_float(-5.5, 5.5)))
		stock["prevClose"] = float(stock["last"]) / (1.0 + change / 100.0)

	for theme in ["dark", "light"]:
		Game.set_theme(theme)
		I18n.set_locale("zh_CN" if theme == "dark" else "en")
		for scheme in ["intl", "cn", "colorblind"]:
			Game.set_color_scheme(scheme)
			main.navigate("market", true)
			main._screens["market"]._choose_heatmap_view(true)
			await _settle(6)
			var filename := "market" if theme == "dark" and scheme == "intl" else "market_%s_%s" % [theme, scheme]
			await _shot(filename, window)
	for layout in [[Vector2i(1280, 720), "compact"], [Vector2i(390, 720), "phone"]]:
		window.size = layout[0]
		await _settle(6)
		var market: SmaMarketScreen = main._screens["market"]
		market._set_heatmap_visible(false)
		await _settle(6)
		await _shot("market_%s" % layout[1], window)
		market._choose_heatmap_view(true)
		await _settle(6)
		if layout[1] == "phone":
			market._outer_scroll.scroll_vertical = roundi(
				market._heatmap_card.global_position.y - market._outer_scroll.global_position.y)
		await _settle(6)
		await _shot("market_%s_heatmap" % layout[1], window)


# The headless suites only inspect the audio plans. This run also exercises
# the real audio service with quiet output and checks its generated streams.
func _verify_procedural_audio(all_scores := false) -> bool:
	var audio := get_node("/root/Sfx")
	audio.apply_settings({"masterVolume": 0.01, "musicVolume": 0.22})
	for cue in ["market_open_bell", "day_close"]:
		var stream: AudioStreamWAV = audio._streams.get(cue)
		if stream == null or stream.get_length() < 0.4:
			push_error("Missing synthesized market cue: " + cue)
			return false
	var moods: Array = audio.SCORES.keys() if all_scores else ["pixel_calm", "pixel_session", "pixel_crisis"]
	for mood in moods:
		audio.set_music_mood(mood)
		var deadline := Time.get_ticks_msec() + 30000
		while not audio._bgm_cache.has(mood) and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		var stream: AudioStreamWAV = audio._bgm_cache.get(mood)
		if stream == null or stream.loop_mode != AudioStreamWAV.LOOP_FORWARD \
				or not is_equal_approx(stream.get_length(), audio.music_duration(mood)):
			push_error("Missing or invalid synthesized music loop: " + mood)
			return false
		print("AUDIO OK ", mood, " ", stream.get_length(), "s")
	return true


func _verify_opening_brand() -> void:
	var scene := _verification_scene()
	main = scene.instantiate()
	add_child(main)
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		await _settle(4)
		await _shot("wp1_start_" + locale)
	Game.new_game()
	_dismiss_story()
	Game.set_paused(true)
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		main.navigate("options")
		await _settle(4)
		await _shot("wp1_office_" + locale)
	main.queue_free()
	await get_tree().process_frame
	var phone := _verification_phone(scene)
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		for screen: String in ["options", "futures"]:
			main.navigate(screen)
			await _settle(4)
			await _shot("wp1_%s_%s" % [screen, locale], phone)


func _verification_scene() -> PackedScene:
	Game.save_path = out_dir.path_join("screenshot-career.json")
	Game.settings_path = out_dir.path_join("screenshot-settings.json")
	Game.daily_records_path = out_dir.path_join("screenshot-daily.json")
	Game.settings["displayMode"] = "windowed"
	return load("res://ui/main.tscn")


func _verification_phone(scene: PackedScene) -> Window:
	var phone := Window.new()
	phone.size = Vector2i(390, 720)
	phone.unresizable = true
	add_child(phone)
	main = scene.instantiate()
	phone.add_child(main)
	return phone


func _verify_event_jump() -> void:
	var scene := _verification_scene()
	Game.new_game()
	_dismiss_story()
	Game.set_paused(true)
	Game.set_process(false)
	var phone := _verification_phone(scene)
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		main.navigate("dashboard")
		var company: Dictionary = Game.exchange.state["companies"]["APLA"]
		var price := float(company["last"])
		Game.add_price_alert("APLA", "above", price * 1.02)
		company["last"] = price * 1.15
		var jump := main._topbar.find_child("JumpToEvent", true, false) as Button
		jump.pressed.emit()
		await _settle(4)
		await _shot("wp2_cancel_" + locale, phone)
		Game._process_fast_forward()
		await _settle(4)
		await _shot("wp2_stop_" + locale, phone)
		var dashboard: SmaDashboardScreen = main._screens["dashboard"]
		var recap := dashboard.find_child("JumpResult", true, false) as Control
		if recap != null:
			main._toast_panel.hide()
			dashboard._scroll.ensure_control_visible(recap)
			await _settle(4)
			await _shot("wp2_recap_" + locale, phone)
		company["last"] = price
		Game.exchange.state["quotes"].erase("APLA")
		main.navigate("settings")
		await _settle(4)
		var settings: SmaSettingsScreen = main._screens["settings"]
		var threshold := settings.find_child("JumpMoveThreshold", true, false) as Control
		settings._scroll.ensure_control_visible(threshold)
		await _settle(4)
		await _shot("wp2_settings_" + locale, phone)


func _verify_rival_floor() -> void:
	var scene := _verification_scene()
	main = scene.instantiate()
	add_child(main)
	Game.new_game()
	_dismiss_story()
	Game.set_paused(true)
	Game.set_show_pixel_office(true)
	Game.set_theme("pixel")
	RivalFixture.close_with_selloff(Game)
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		await _settle(4)
		main._dialogue._finish_typewriter()
		await _shot("wp3_dialogue_" + locale)
	_dismiss_story()
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		main.navigate("dashboard")
		var banner: SmaPixelOfficeBanner = main._office_banner
		var index := banner._intel.find_custom(func(card: Dictionary): return card["tipKey"] == "desk.intel.rivalMargin")
		banner._intel_elapsed = maxi(0, index) * banner.INTEL_SECONDS
		main._toast_panel.hide()
		await _settle(4)
		await _shot("wp3_intel_" + locale)
		main.navigate("news")
		var news: SmaNewsScreen = main._screens["news"]
		news._filter = "desk"
		news.refresh("shot")
		await _settle(4)
		await _shot("wp3_news_" + locale)


func _verify_operating_wallet(phone_only: bool) -> void:
	var scene := _verification_scene()
	Game.new_game("wp4-operating-wallet")
	_dismiss_story()
	Game.set_paused(true)
	Game.set_process(false)
	Game.set_theme("pixel")
	Game.set_show_pixel_office(true)
	Game.career["rank"] = 3
	Game.wallet["monthlyRent"] = SmaWallet.rent_for_rank(3)
	Game.purchase_office_item("espresso_bar")
	SmaWallet.credit(Game.wallet, 440.0, "mandate", 14)
	Game.exchange.state["dayIndex"] = 42
	Game.career["lastEvalDay"] = 21
	Game.career["salaryPaidDay"] = 21
	Game.career["riskReview"]["consecutive"] = 1
	Game.exchange.state["account"]["equityHistory"] = [
		{"day": 21, "equity": 100000.0}, {"day": 41, "equity": 82000.0},
	]
	Game._advance_career()
	if phone_only:
		var phone := _verification_phone(scene)
		await _wallet_shots("phone", phone)
		return
	main = scene.instantiate()
	add_child(main)
	await _wallet_shots("desktop", get_viewport())


func _wallet_shots(layout: String, viewport: Viewport) -> void:
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		var suffix := "_%s_%s" % [layout, locale]
		main.navigate("dashboard")
		await _settle(6)
		main._toast_panel.hide()
		await _shot("wp4_home" + suffix, viewport)
		main._on_office_hotspot("shop", {})
		await _settle(6)
		await _shot("wp4_shop" + suffix, viewport)
		for child in main.get_children():
			if child is SmaOfficePopupDialog:
				child._close()
		main.navigate("career")
		await _settle(6)
		await _shot("wp4_review" + suffix, viewport)
		if layout == "phone":
			Game.office["owned"].append("bull_statue")
			var poster: SmaReportPoster = main.open_poster()
			await _settle(6)
			await _shot("wp4_poster" + suffix, viewport)
			poster._close()
			Game.office["owned"].erase("bull_statue")


func _verify_release(phone_only: bool, docs_gallery: bool = false) -> void:
	var scene := _verification_scene()
	Game.settings_path = ""
	var viewport: Viewport = get_viewport()
	if docs_gallery:
		SmaSaveService.clear(Game.save_path)
		Game.settings["playerName"] = ""
		Game.settings["fontScale"] = "comfortable"
		Game.legacy_path = out_dir.path_join("legacy.json")
		Game.legacy = SmaEndgame.create_legacy()
		Game.daily_records = []
		Game.set_process(false)
		var window := Window.new()
		window.size = Vector2i(1440, 900)
		window.unresizable = true
		add_child(window)
		main = scene.instantiate()
		window.add_child(main)
		viewport = window
	elif phone_only:
		viewport = _verification_phone(scene)
	else:
		main = scene.instantiate()
		add_child(main)
	Game.set_theme("pixel")
	I18n.set_locale("zh_CN")
	await _settle(4)
	if not phone_only:
		await _shot("title_screen", viewport)
	if not phone_only:
		Game.new_game_preset("standard")
		Game.set_paused(true)
		await _settle(6)
		main._dialogue._finish_typewriter()
		await _settle(3)
		await _shot("portrait_anim", viewport)
	else:
		Game.new_game_preset("standard")
	Game.set_paused(true)
	_dismiss_story()
	if not phone_only:
		Game.submit_order({"ticker": "APLA", "type": "market", "side": "buy", "qty": 24})
		_dismiss_story()
		main._pixel_fx.hide()
		Game.toggle_watch("APLA")
		Game.toggle_watch("MSFY")
		Game.add_price_alert("APLA", "above", float(Game.exchange.quote("APLA")["last"]) * 1.05)
		main.navigate("trade")
		await _settle(6)
		main._toast_panel.hide()
		await _shot("trade", viewport)
		while Game.get_day() < Game.FIRST_MANDATE_DAY:
			Game._advance_steps(SmaExchange.SESSION_SECONDS, false)
			_dismiss_story()
		if not docs_gallery:
			Game.last_close_recap = {}
		main.navigate("dashboard")
		var capture_window := viewport as Window
		var scale_before := capture_window.content_scale_factor
		if not docs_gallery:
			capture_window.content_scale_factor = 0.78
		await _settle(6)
		main._toast_panel.hide()
		if main._headline_banner != null:
			main._headline_banner.dismiss()
		await _shot("dashboard", viewport)
		capture_window.content_scale_factor = scale_before
		Game.accept_opening_mandate()
		Game.mandate_buy("APLA", 12)
		Game.mandate_buy("MSFY", 10)
		Game.purchase_office_item("espresso_bar")
		main._on_office_hotspot("shop", {})
		await _settle(5)
		main._toast_panel.hide()
		await _shot("renovation_shop", viewport)
		for child in main.get_children():
			if child is SmaOfficePopupDialog:
				child._close()
	Game.career["rank"] = 3
	Game.fund_hire("research")
	var suffix := "_phone" if phone_only else ""
	for locale: String in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		main._pixel_fx.hide()
		var language := "_en" if locale == "en" else ""
		main.navigate("academy")
		await _settle(5)
		main._toast_panel.hide()
		await _shot("license_center" + suffix + language, viewport)
		if phone_only:
			var academy_screen: SmaAcademyScreen = main._screens["academy"]
			academy_screen._open_license_exam("seat")
			await _settle(5)
			await _shot("license_exam" + suffix + language, viewport)
			for child in main.get_children():
				if child is SmaQuizDialog:
					child._close()
		main.navigate("fund")
		await _settle(5)
		main._toast_panel.hide()
		await _shot("mini_studio" + suffix + language, viewport)
	if phone_only:
		return
	I18n.set_locale("zh_CN")
	main._pixel_fx.hide()
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	Game.create_fund({"name": "远望多元策略基金"})
	_dismiss_story()
	for screen_id: String in ["fund", "market", "portfolio", "watchlist", "screener", "earnings"]:
		main.navigate(screen_id)
		if docs_gallery and screen_id == "market":
			main._screens["market"]._choose_heatmap_view(true)
		await _settle(5)
		main._toast_panel.hide()
		if main._headline_banner != null:
			main._headline_banner.dismiss()
		await _shot("fund_hall" if screen_id == "fund" else screen_id, viewport)
	main.navigate("dashboard")
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	var poster: SmaReportPoster = main.open_poster()
	await _settle(7)
	await poster.capture_to_png(out_dir.path_join("diploma_poster.png"))
	poster._close()
	if docs_gallery:
		await _shot_release_themes(viewport, "2026-12-11")
		return
	# Extra Option A visual showcase shots (not overwriting unrelated shots)
	Game.legacy_path = out_dir.path_join("legacy.json")
	Game.legacy = SmaEndgame.create_legacy()
	Game.office["owned"] = ["espresso_bar", "lucky_cat", "research_board", "bloomberg_rig",
		"world_clocks", "server_rack", "vip_lounge", "bull_statue",
		"macro_globe", "private_vault", "quant_cluster", "skyline_penthouse"]
	Game._sync_office_financial_perks()
	Game.fund["companyCash"] = 25000.0
	for rid_shot: String in ["research", "quant", "macro", "risk"]:
		Game.fund_hire(rid_shot)
	Game.activate_staff_skill("macro")
	SmaEndgame.evaluate_season_award(Game.fund, Game.wallet,
		{"nav": 1240000.0, "totalReturn": 16.5, "drawdown": 3.2}, Game.fund_leaderboard(),
		int(Game.fund.get("createdDay", 0)) + SmaEndgame.AWARD_INTERVAL)
	SmaFundEvents.spawn_specific(Game.fund, "lp_roadshow", Game.get_day())
	main.navigate("fund")
	await _settle(5)
	main._toast_panel.hide()
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	await _shot("fund_boardroom", viewport)
	Game.fund["boardroom"] = SmaFundEvents.create_state()
	main._screens["fund"]._active_tab = "clients"
	main._screens["fund"].refresh("tab")
	await _settle(5)
	var sd: Control = main._screens["fund"].find_child("StaffSkillDeck", true, false) as Control
	if sd != null:
		main._screens["fund"]._scroll.ensure_control_visible(sd)
		await _settle(3)
	await _shot("fund_skills", viewport)
	# Hedge Desk screenshot: Pair trade + Beta-neutral MKT hedge + short_raid special situation
	Game.fund["leverageEnabled"] = true
	Game.fund["leverageLimit"] = 1.25
	Game.fund["companyCash"] = 18000.0
	Game.fund_buy("APLA", 800)
	Game.execute_fund_pair("NVDO", "INTL", 25000.0)
	Game.execute_fund_beta_hedge()
	Game.fund["hedgeOps"]["activeSpecial"] = {
		"id": "short_raid", "ticker": "NVDO",
		"spawnDay": Game.get_day(), "expiresDay": Game.get_day() + 4,
	}
	main._screens["fund"]._active_tab = "hedge"
	main._screens["fund"].refresh("tab")
	await _settle(4)
	var exp_node := main._screens["fund"].find_child("HedgeExposureCard", true, false) as Control
	if exp_node != null:
		main._screens["fund"]._scroll.ensure_control_visible(exp_node)
		await _settle(3)
	main._toast_panel.hide()
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	await _shot("hedge_desk", viewport)
	main._screens["fund"]._scroll.scroll_vertical = 0
	await _settle(2)
	await _shot("hedge_special", viewport)
	Game.fund["hedgeOps"]["activeSpecial"] = {}
	# Mindset + Floor Visitor + Desk Cat screenshot on Dashboard + Office Banner
	var ms_st := SmaMindset.ensure_state(Game.career)
	ms_st["composure"] = 78.0
	ms_st["intensity"] = 56.0
	ms_st["state"] = "focused"
	ms_st["winStreak"] = 3
	ms_st["dayTrades"] = 4
	SmaVisitors.ensure_state(Game.office)["active"] = {
		"id": "legend_pm", "spawnDay": Game.get_day(),
		"expiresDay": Game.get_day() + 1, "ticker": "NVDO",
	}
	Game.office["visitors"]["petMood"] = 88
	main.navigate("dashboard")
	await _settle(5)
	main._toast_panel.hide()
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	await _shot("mindset_visitor", viewport)
	var ms_node := main._screens["dashboard"].find_child("DashboardMindsetCard", true, false) as Control
	if ms_node != null:
		main._screens["dashboard"]._scroll.ensure_control_visible(ms_node)
		await _settle(3)
	await _shot("mindset_card", viewport)
	main._screens["dashboard"]._scroll.scroll_vertical = 0
	var vdlg := SmaOfficePopupDialog.new()
	main.add_child(vdlg)
	vdlg.setup(Game, "visitor")
	await _settle(4)
	await _shot("visitor_popup", viewport)
	vdlg.queue_free()
	await _settle(2)
	Game.office.erase("visitors")
	# Historical Crisis Expansion screenshots (8-scenario gallery, 1987 Black Monday headline, survival poster)
	main.navigate("history")
	var hs_shot: SmaHistoryScreen = main._screens["history"]
	await hs_shot._start_scenario("1987-crash")
	for _ev_i in 5:
		hs_shot._next_event()
		await _settle(2)
	main._toast_panel.hide()
	await _settle(3)
	await _shot("history_1987_headline", viewport)
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	hs_shot._open_history_poster()
	await _settle(4)
	await _shot("history_survival_poster", viewport)
	for mch in main.get_children():
		if mch is SmaReportPoster:
			mch.queue_free()
	await _settle(2)
	var ds_shot := Game.history.load_dataset("1987-crash")
	var r87_s := Game.history.run("1987-crash")
	r87_s["dayIndex"] = SmaHistoryService.bar_count(ds_shot) - 1
	Game.history.record_best("1987-crash", ds_shot, true)
	hs_shot._back_to_list()
	await _settle(4)
	await _shot("history_gallery_8", viewport)
	hs_shot._list_scroll.scroll_vertical = 9999
	await _settle(3)
	await _shot("history_gallery_new4", viewport)
	Game.history.best_records.clear()
	# Content Packs 1 + 2 + 3 showcase shots (IPO Bookbuild + Halt Auction, Duel Arena, Live Earnings Q&A)
	var saved_ipo: Dictionary = Game.career.get("ipo", SmaIpoDesk.create_state()).duplicate(true)
	var saved_duels: Dictionary = Game.career.get("duels", SmaDuels.create_state()).duplicate(true)
	var saved_micro: Dictionary = Game.career.get("microEvents", SmaMicroEvents.create_state()).duplicate(true)
	var saved_wcash := float(Game.wallet.get("cash", 0.0))
	var shot_day := Game.get_day()
	var shot_seed := String(Game.exchange.state.get("seed", "showcase"))
	Game.wallet["cash"] = maxf(saved_wcash, 6000.0)
	Game.career["rank"] = maxi(int(Game.career.get("rank", 1)), 4)
	SmaIpoDesk.spawn_offering(Game.career, shot_day, shot_seed, 3.0, {"hot": ["technology"], "cold": []}, "CLDA")
	SmaIpoDesk.inspect_roadshow(Game.career)
	SmaMicroEvents.spawn_halt(Game.career, shot_day, shot_seed, {"LLLY": 198.5}, "halt_fda")
	main.navigate("news")
	main._screens["news"].refresh("showcase")
	await _settle(5)
	main._toast_panel.hide()
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	await _shot("ipo_halt_news", viewport)
	Game.career["duels"] = SmaDuels.create_state()
	main.navigate("challenges")
	main._screens["challenges"].refresh("showcase")
	await _settle(5)
	main._toast_panel.hide()
	await _shot("duel_arena", viewport)
	SmaMicroEvents.spawn_qa(Game.career, shot_day, shot_seed, "qa_nvdo")
	SmaMicroEvents.ask_qa_question(Game.career, "q_capex")
	main.navigate("earnings")
	main._screens["earnings"].refresh("showcase")
	await _settle(5)
	main._toast_panel.hide()
	await _shot("earnings_qa", viewport)
	Game.career["ipo"] = saved_ipo
	Game.career["duels"] = saved_duels
	Game.career["microEvents"] = saved_micro
	Game.wallet["cash"] = saved_wcash
	main._screens["fund"]._active_tab = "overview"
	main._screens["fund"]._scroll.scroll_vertical = 0
	SmaDeskBonds.add_affinity(Game.career["bonds"], "lin_lan", 62)
	SmaDeskBonds.add_affinity(Game.career["bonds"], "gu_yan", 34)
	SmaDeskBonds.add_affinity(Game.career["bonds"], "chen_xi", 58)
	SmaDeskBonds.mark_story_completed(Game.career["bonds"], "chen_factor_lab")
	SmaDeskBonds.add_affinity(Game.career["bonds"], "lao_chen", 24)
	SmaDeskBonds.add_affinity(Game.career["bonds"], "su_he", 48)
	main.navigate("story")
	await _settle(5)
	main._toast_panel.hide()
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	await _shot("desk_bonds", viewport)
	Game.career["rank"] = 6
	SmaEndgame.record_run(Game.legacy, {
		"playerName": Game.display_player_name(), "careerRank": 5, "fundActive": true,
		"blackFridayDone": true, "maxDrawdownPct": 4.6, "mandatesDone": 3,
		"netReturnPct": 14.8, "equity": 114800.0, "fundAum": 1350000.0,
		"trophies": 2, "day": 84, "date": "2026-05-04", "presetId": "standard",
	})
	main.navigate("career")
	main._screens["career"]._active_tab = "legacy"
	main._screens["career"].refresh("tab")
	await _settle(5)
	main._toast_panel.hide()
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	await _shot("career_legacy", viewport)
	Game.legacy = SmaEndgame.create_legacy()
	Game.fund["boardroom"] = SmaFundEvents.create_state()
	Game.fund["awards"] = []
	main.navigate("dashboard")
	await _settle(3)
	Game.celebrate_day = Game.get_day()
	Game.push_headline("headline.kicker.flash", "headline.rivalMargin.title",
		"headline.rivalMargin.body", "crisis", "-24.5%", "dashboard", {"ret": "-24.5%"})
	await _settle(5)
	main._toast_panel.hide()
	await _shot("headline_extra", viewport)
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	Game.fund = SmaFund.create_state()
	Game.career["rank"] = 4
	Game.mandate = SmaMandate.create_state()
	Game.mandate["status"] = "completed"
	Game.mandate["completedClients"] = ["wang"]
	main.navigate("fund")
	await _settle(5)
	main._toast_panel.hide()
	await _shot("mandate_roster", viewport)
	await _shot_release_themes(viewport, "2026-12-08")


func _shot_release_themes(viewport: Viewport, sprint_date: String) -> void:
	Game.set_theme("light")
	main.navigate("dashboard")
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	Game.create_fund({"name": "远望多元策略基金"})
	_dismiss_story()
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	await _settle(5)
	main._toast_panel.hide()
	await _shot("kairosoft_light", viewport)
	Game.set_theme("pixel")
	Game.start_daily_sprint(sprint_date)
	_dismiss_story()
	main.navigate("challenges")
	await _settle(6)
	main._clear_toasts()
	await _shot("daily_sprint", viewport)


func _verify_core_quality_6() -> void:
	var scene := _verification_scene()
	Game.settings["reducedMotion"] = true
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.new_game("core-quality-6")
	_dismiss_story()
	Game.set_paused(true)
	Game.set_theme("pixel")
	Game.set_pixel_office_mode("auto")

	# 1. Single-row topbar check at 1440x900 in zh_CN and en
	I18n.set_locale("zh_CN")
	main.navigate("market", true)
	await _settle(6)
	await _shot("market_1440_zh", window)
	I18n.set_locale("en")
	main.navigate("market", true)
	await _settle(6)
	await _shot("market_1440_en", window)

	# 2. Academy playable micro-drill prominence on u3 (zh_CN)
	I18n.set_locale("zh_CN")
	for uid in ["u1", "u2"]:
		SmaAcademy.ensure_unit(Game.academy, uid)["completed"] = true
	main.navigate("academy", true)
	main._screens["academy"]._select_unit("u3")
	await _settle(6)
	await _shot("academy_drill_1440", window)

	# 3. Fund setup strategy mandate preview
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	main.navigate("fund", true)
	await _settle(6)
	await _shot("fund_setup_1440", window)

	# 4. Active fund strategy mandate + bear-market redemption stress banner
	Game.create_fund({"name": "远望中性对冲一号", "strategy": "marketNeutral", "riskProfile": "balanced",
		"initialAum": 1000000.0, "managementRate": 0.02, "performanceRate": 0.2,
		"benchmarkId": "index", "hurdleRate": 0.0, "leverageEnabled": false, "taxProfileId": "none"})
	_dismiss_story()
	if main._headline_banner != null:
		main._headline_banner.dismiss()
	Game.fund["bearStress"] = {"active": true, "marketDropPct": -9.8, "lastWaveDay": 0, "wavesTriggered": 1}
	main.navigate("fund", true)
	main._screens["fund"]._active_tab = "overview"
	main._screens["fund"].refresh("shot")
	await _settle(6)
	main._toast_panel.hide()
	await _shot("fund_mandate_1440", window)

	# 5. Light theme contrast check on Academy + Fund
	Game.set_theme("light")
	main.navigate("fund", true)
	await _settle(6)
	main._toast_panel.hide()
	await _shot("fund_light_1440", window)

	# 6. Compact 1280x720 trade desk submit visibility
	Game.set_theme("pixel")
	window.size = Vector2i(1280, 720)
	main.navigate("trade", true)
	await _settle(6)
	main._toast_panel.hide()
	await _shot("trade_1280", window)

	# 7. Mobile 390x720 check on Academy & Fund
	window.size = Vector2i(390, 720)
	main.navigate("academy", true)
	main._screens["academy"]._select_unit("u3")
	await _settle(6)
	await _shot("academy_phone_390", window)
	main.navigate("fund", true)
	await _settle(6)
	await _shot("fund_phone_390", window)


func _verify_v11_close_recap() -> bool:
	var scene := _verification_scene()
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.new_game("v11-close-recap")
	_dismiss_story()
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	for ticker in ["APLA", "MSFY"]:
		Game.submit_order({"ticker": ticker, "side": "buy", "type": "market", "qty": 12})
		_dismiss_story()
	Game.create_fund({"name": "Farview Fund", "strategy": "quant"})
	_dismiss_story()
	Game.set_paused(true)
	Game.exchange.state["dayIndex"] = 20
	Game._last_day = 20
	Game.settings["reducedMotion"] = true
	Game.narrative.seen["wang_letter"] = true
	SmaMindset.ensure_state(Game.career)["disciplineDays"] = [20]
	Game.exchange.state["second"] = SmaExchange.SESSION_SECONDS - 1
	Game._advance_steps(1, false)
	for index in 4:
		await get_tree().process_frame
		_dismiss_story()
	Game.set_paused(true)
	# Exercise the longest layout when strategy drift and bear pressure coexist.
	Game.last_close_recap["fundSummary"]["bearActive"] = true
	var recap_data: Dictionary = Game.last_close_recap.duplicate(true)
	var layouts := [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]
	var ok := true
	for theme in ["pixel", "light"]:
		Game.set_theme(theme)
		for dimensions: Vector2i in layouts:
			window.size = dimensions
			for locale in ["zh_CN", "en"]:
				I18n.set_locale(locale)
				Game.fund["name"] = "远望一号" if locale == "zh_CN" else "Farview Fund"
				main.navigate("dashboard", true)
				main._clear_toasts()
				main._headline_banner.dismiss()
				var dashboard: SmaDashboardScreen = main._screens["dashboard"]
				if dimensions == Vector2i(1440, 900):
					var legacy_recap := recap_data.duplicate(true)
					for key in ["walletDelta", "mindsetState", "mindsetScore", "disciplineDelta", "fundSummary"]:
						legacy_recap.erase(key)
					Game.last_close_recap = legacy_recap
					dashboard.refresh("shot")
					await _settle(4)
					var before: Control = dashboard.find_child("CloseRecap", true, false)
					var height := before.size.y
					Game.last_close_recap = recap_data
					dashboard.refresh("shot")
					await _settle(4)
					var after: Control = dashboard.find_child("CloseRecap", true, false)
					var added := after.size.y - height
					print("RECAP HEIGHT ", theme, "/", locale, " +", added, " px")
					ok = ok and added > 0.0 and added < 32.0
				else:
					await _settle(4)
				var card := dashboard.find_child("CloseRecap", true, false) as Control
				var badges := card.find_child("CloseRecapBadges", true, false) as HFlowContainer
				dashboard._scroll.ensure_control_visible(card)
				await _settle(4)
				var card_rect := card.get_global_rect()
				var view_rect := dashboard._scroll.get_global_rect()
				var fits := badges.get_child_count() == 5 \
					and view_rect.grow(1.0).encloses(card_rect) and view_rect.end.x <= dimensions.x + 1.0
				for badge: Control in badges.get_children():
					var badge_rect := badge.get_global_rect()
					var label: Label = badge.get_child(0)
					fits = fits and card_rect.encloses(badge_rect) \
						and label.size.x >= label.get_combined_minimum_size().x
				if not fits:
					printerr("RECAP OVERFLOW ", theme, "/", locale, "/", dimensions, " ", card_rect, " within ", view_rect)
					for child: Control in dashboard._body.get_children():
						if child.get_combined_minimum_size().x > dimensions.x - 34:
							print("WIDE DASHBOARD CHILD ", child.name, " ", child.get_combined_minimum_size().x)
				ok = ok and fits
				await _shot("recap_%s_%s_%s" % [theme, dimensions.x, locale], window)
	if ok:
		print("RECAP CHECK OK (12 combinations)")
	return ok


func _verify_v11_practical_desks() -> bool:
	var scene := _verification_scene()
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.settings["reducedMotion"] = true
	Game.new_game("v11-practical")
	_dismiss_story()
	Game.set_paused(true)
	Game.intro["complete"] = true
	var day := maxi(SmaAcademy.tool_unlock_day("options.trade"), SmaAcademy.MULTIASSET_UNLOCK_DAY)
	while SmaMacro.world(day, "v11-practical")["regime"] != "inflation" and day < 400:
		day += 1
	Game.exchange.state["dayIndex"] = day
	Game._last_day = day
	Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 110})
	_dismiss_story()
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	Game.create_fund({"name": "Farview Fund", "strategy": "macro"})
	for _frame in 3:
		_dismiss_story()
		await get_tree().process_frame
	Game.set_paused(true)
	Game.fund_buy_macro_hedge("gov10", 8)
	Game.fund_buy_macro_hedge("gold", 110)
	Game.fund_buy_macro_hedge("oil", 160)
	main._clear_toasts()
	main._headline_banner.dismiss()
	var ok := true
	var layouts := [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]
	for theme in ["pixel", "light"]:
		Game.set_theme(theme)
		for dimensions: Vector2i in layouts:
			window.size = dimensions
			for locale in ["zh_CN", "en"]:
				I18n.set_locale(locale)
				Game.fund["name"] = "远望一号" if locale == "zh_CN" else "Farview Fund"
				var tag := "%s_%d_%s" % [theme, dimensions.x, locale]
				var fund: SmaFundScreen = main._screens["fund"]
				fund._active_tab = "hedge"
				main.navigate("fund", true)
				await _settle(4)
				var fund_card := fund.find_child("FundMacroHedgeCard", true, false) as Control
				if fund_card == null or not await _verify_practical_card(fund._scroll, fund_card, dimensions):
					printerr("MACRO CARD OVERFLOW ", tag)
					ok = false
				await _shot("macro_fund_" + tag, window)
				var career: SmaCareerScreen = main._screens["career"]
				career._active_tab = "tasks"
				main.navigate("career", true)
				await _settle(4)
				var task_card := career.find_child("CareerPracticalTasks", true, false) as Control
				if task_card == null:
					printerr("MISSING PRACTICAL TASK CARD ", tag)
					ok = false
					continue
				if dimensions.x == 390 and task_card.size.y > career._scroll.size.y:
					for id: String in SmaCareer.PRACTICAL_TASKS:
						var row := task_card.find_child("CareerPractical_" + id, true, false) as Control
						if row == null or not await _verify_practical_card(career._scroll, row, dimensions):
							printerr("TASK ROW OVERFLOW ", tag, " ", id)
							ok = false
						await _shot("career_" + id + "_" + tag, window)
				else:
					if not await _verify_practical_card(career._scroll, task_card, dimensions):
						printerr("TASK CARD OVERFLOW ", tag)
						ok = false
					await _shot("career_tasks_" + tag, window)
	if ok:
		print("V11-2 VISUAL CHECK OK")
	return ok


func _verify_practical_card(scroll: ScrollContainer, card: Control, dimensions: Vector2i) -> bool:
	scroll.ensure_control_visible(card)
	await _settle(3)
	var bounds := card.get_global_rect()
	return scroll.get_global_rect().grow(1.0).encloses(bounds) and bounds.end.x <= dimensions.x + 1


func _dismiss_story() -> void:
	for i in 24:
		if Game.narrative == null or not Game.narrative.is_active():
			break
		var v: Dictionary = Game.narrative.current_view()
		if String(v.get("type", "")) == "choice" and not v.choices.is_empty():
			Game.narrative.choose(v.choices[0].index)
		else:
			Game.narrative.advance()


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
	await get_tree().create_timer(0.12).timeout


func _shot(name: String, viewport: Viewport = null) -> void:
	await RenderingServer.frame_post_draw
	var target := get_viewport() if viewport == null else viewport
	var image := target.get_texture().get_image()
	if viewport is Window and viewport != get_viewport() and image.get_size() != viewport.size:
		image.resize(viewport.size.x, viewport.size.y, Image.INTERPOLATE_NEAREST)
	var path := "%s/%s.png" % [out_dir, name]
	image.save_png(path)
	print("SHOT ", path, " ", image.get_width(), "x", image.get_height())


func _verify_v11_live_office() -> bool:
	var scene := _verification_scene()
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.set_process(false)
	Game.new_game("v11-live-office-visuals")
	_dismiss_story()
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	Game.exchange.state["dayIndex"] = 48
	Game._last_day = 48
	Game.create_fund({"name": "Farview Fund", "strategy": "macro"})
	_dismiss_story()
	main._clear_toasts()
	main._headline_banner.dismiss()
	Game.set_reduced_motion(true)
	var day := Game.get_day()
	var base_story := Game.narrative.to_dict().duplicate(true)
	var ok := true
	var layouts := [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]
	for theme in ["pixel", "light"]:
		Game.set_theme(theme)
		for dimensions: Vector2i in layouts:
			window.size = dimensions
			Game.set_pixel_office_mode("auto" if dimensions.x == 390 else "expanded")
			for locale in ["zh_CN", "en"]:
				I18n.set_locale(locale)
				var tag := "%s_%s_%s" % [theme, dimensions.x, locale]
				Game.fund["name"] = "远望一号" if locale == "zh_CN" else "Farview Fund"
				main.navigate("dashboard", true)
				await _settle(4)
				for reaction: String in ["bear", "trophy", "rival", "discipline", "drill"]:
					Game.fund["bearStress"]["active"] = reaction == "bear"
					var awards: Array = [{"day": day, "rank": 2, "trophyCount": 1,
						"badges": ["silver_podium"], "season": 1}] if reaction == "trophy" else []
					Game.fund["awards"] = awards
					Game.celebrate_day = day if reaction == "trophy" else -1
					Game.narrative.set_flag("rival_margin_call", day - 3 if reaction == "rival" else -1)
					Game._office_drill_day = day if reaction == "drill" else -1
					var mindset := SmaMindset.ensure_state(Game.career)
					mindset["state"] = "calm"
					mindset["disciplineBonus"] = {str(day): 1} if reaction == "discipline" else {}
					var banner: SmaPixelOfficeBanner = main._office_banner
					banner.refresh_state()
					var info := banner._mentor_tip_info(banner._is_alert_state())
					var expected: String = "desk.intel.rivalMargin" if reaction == "rival" else \
						("pixelOffice.reaction.bear.macro" if reaction == "bear" else "pixelOffice.reaction." + reaction)
					if info.get("tipKey") != expected or not _live_office_tip_fits(banner, String(info["tip"])):
						printerr("V11-3 OFFICE OVERFLOW OR MISSING TIP ", reaction, "/", tag)
						ok = false
					await _settle(2)
					await _shot("office_%s_%s" % [reaction, tag], window)
				Game._office_drill_day = -1
				main._office_banner.refresh_state()
				for id: String in SmaStoryService.MILESTONE_ARCS:
					Game.narrative.from_dict(base_story.duplicate(true))
					match id:
						SmaStoryService.BEAR_ARC:
							Game.narrative.observe_bear_wave(day, Game.fund, false, [{"type": "bearWaveShielded"}])
						SmaStoryService.MACRO_ARC:
							Game.narrative.observe_macro_shift(day, "neutral",
								{"regime": "inflation", "policyRate": 4.2, "inflation": 3.8})
						SmaStoryService.TROPHY_ARC:
							Game.narrative.observe_season_award(day, false, {"rank": 2, "trophyCount": 1})
					if not Game._offer_milestone_story():
						printerr("V11-3 STORY FAILED TO START ", id, "/", tag)
						ok = false
						continue
					if id == SmaStoryService.MACRO_ARC:
						await _settle(3)
						if not _live_office_dialogue_fits(main._dialogue):
							printerr("V11-3 MACRO SNAPSHOT OVERFLOW ", tag)
							ok = false
						await _shot("macro_readings_" + tag, window)
					for step in 4:
						Game.narrative.advance()
					await _settle(4)
					if not _live_office_dialogue_fits(main._dialogue) or main._dialogue._choices.get_child_count() != 2:
						printerr("V11-3 STORY OVERFLOW ", id, "/", tag)
						ok = false
					await _shot(id + "_" + tag, window)
					_dismiss_story()
	print("V11-3 VISUAL CHECK OK" if ok else "V11-3 VISUAL CHECK FAIL")
	return ok


func _live_office_tip_fits(banner: SmaPixelOfficeBanner, text: String) -> bool:
	var font_size := 10 if banner.compact_mode else 12
	var rect := banner._compact_mentor_rect() if banner.compact_mode else banner._mentor_bubble_rect()
	var font := SmaUiTheme.pixel_font_10() if banner.compact_mode else SmaUiTheme.pixel_font_12()
	var lines := TextParagraph.new()
	lines.width = rect.size.x - (33.0 if banner.compact_mode else 14.0)
	lines.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	lines.add_string(text, font, font_size)
	return banner.is_visible_in_tree() and not text.is_empty() and lines.get_line_count() <= 2 \
		and Rect2(Vector2.ZERO, banner.size).encloses(rect)


func _live_office_dialogue_fits(dialogue: SmaDialoguePanel) -> bool:
	if not dialogue.visible or not Rect2(Vector2.ZERO, main.size).encloses(dialogue._panel.get_global_rect()):
		return false
	for button: Button in dialogue._choices.get_children():
		var font := button.get_theme_font("font")
		var font_size := button.get_theme_font_size("font_size")
		var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var margins := button.get_theme_stylebox("normal").get_minimum_size().x
		if text_width + margins > button.size.x + 1.0:
			return false
	return true


func _verify_v11_topbar() -> bool:
	var scene := _verification_scene()
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.set_process(false)
	Game.new_game("v11-compact-desktop")
	_dismiss_story()
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.set_reduced_motion(true)
	Game.set_pixel_office_mode("auto")
	Game.set_font_scale("comfortable")
	Game.set_nav_mode("full")
	Game.select_ticker("APLA")
	var ok := true
	for theme in ["pixel", "light"]:
		Game.set_theme(theme)
		for dimensions: Vector2i in [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]:
			window.size = dimensions
			for locale in ["zh_CN", "en"]:
				I18n.set_locale(locale)
				main.navigate("trade", true)
				var trade: SmaTradeScreen = main._screens["trade"]
				trade._on_timeframe("1D")
				main._clear_toasts()
				main._headline_banner.dismiss()
				await _settle(4)
				var tag := "%s_%s_%s" % [theme, dimensions.x, locale]
				var bar: Control = main._topbar
				var valid := bar.get_global_rect().end.x <= dimensions.x + 1
				if dimensions.x != 390:
					valid = valid and bar.size.y <= 68.0 \
						and trade._submit_button.get_global_rect().end.y <= main.size.y + 1.0
					for flow: HFlowContainer in bar.find_children("*", "HFlowContainer", true, false):
						valid = valid and flow.get_line_count() == 1
				if not valid:
					printerr("V11-4 TRADE LAYOUT OVERFLOW ", tag, " topbar height=", bar.size.y)
					ok = false
				print("V11-4 TOPBAR ", tag, " height=", bar.size.y)
				await _shot("trade_" + tag, window)
	print("V11-4 VISUAL CHECK OK" if ok else "V11-4 VISUAL CHECK FAIL")
	return ok


func _verify_v12_line_charts() -> bool:
	var scene := _verification_scene()
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.set_process(false)
	Game.new_game("v12-chart-readout")
	_dismiss_story()
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.set_reduced_motion(true)
	Game.set_pixel_office_mode("auto")
	Game.set_font_scale("comfortable")
	Game.set_nav_mode("full")
	Game.exchange.state["dayIndex"] = 24
	Game._last_day = 24
	var series: Array = []
	for day in 24:
		series.append({"day": day, "equity": 100000.0 + 300.0 * day + sin(day * 0.65) * 1400.0,
			"benchmark": 97.0 + day * 0.24})
	Game.exchange.state["account"]["equityHistory"] = series
	var ok := true
	for theme in ["pixel", "light"]:
		Game.set_theme(theme)
		for dimensions: Vector2i in [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]:
			window.size = dimensions
			for locale in ["zh_CN", "en"]:
				I18n.set_locale(locale)
				var tag := "%s_%s_%s" % [theme, dimensions.x, locale]
				main.navigate("portfolio", true)
				var portfolio: SmaPortfolioScreen = main._screens["portfolio"]
				var benchmark_button: Button = portfolio._equity_tabs["benchmark"]
				benchmark_button.button_pressed = true
				benchmark_button.pressed.emit()
				main._clear_toasts()
				await _settle(4)
				ok = await _shot_v12_chart(portfolio._equity_chart, window, "portfolio_readout_" + tag) and ok
				main.navigate("macro", true)
				await _settle(4)
				var macro: SmaMacroScreen = main._screens["macro"]
				var treasuries := _find_yield_chart(macro)
				ok = await _shot_v12_chart(treasuries, window, "yield_readout_" + tag) and ok
				var trend := macro.find_child("MacroTrendChart", true, false) as SmaLineChart
				ok = await _shot_v12_chart(trend, window, "macro_readout_" + tag) and ok
	print("V12-1 VISUAL CHECK OK" if ok else "V12-1 VISUAL CHECK FAIL")
	return ok


func _find_yield_chart(root: Node) -> SmaYieldCurveChart:
	for chart in root.find_children("*", "Control", true, false):
		if chart is SmaYieldCurveChart:
			return chart
	return null


func _shot_v12_chart(chart: SmaLineChart, window: Window, caption: String) -> bool:
	if chart == null or chart.values.size() < 2:
		printerr("V12 MISSING CHART ", caption)
		return false
	await _reveal_v12_control(chart)
	var plot := chart._plot_rect()
	var position := Vector2(plot.end.x - 1.0, plot.get_center().y)
	if window.size.x == 390:
		var tap := InputEventScreenTouch.new()
		tap.position = position
		tap.pressed = true
		chart._gui_input(tap)
		tap.pressed = false
		chart._gui_input(tap)
	else:
		var motion := InputEventMouseMotion.new()
		motion.position = position
		chart._gui_input(motion)
	await _shot(caption, window)
	var bounds := chart.get_global_rect()
	var pending := chart._hover_index >= 0 and not chart._readout_rows(chart._hover_index)[0].begins_with("#")
	var ok := pending and bounds.position.x >= -1.0 and bounds.end.x <= window.size.x + 1.0
	if not ok:
		printerr("V12 BAD CHART READOUT ", caption, " bounds=", bounds, " cursor=", chart._hover_index)
	chart._clear_hover()
	return ok


func _reveal_v12_control(control: Control) -> void:
	var scroll := control.get_parent()
	while scroll != null and (not scroll is ScrollContainer \
			or scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED):
		scroll = scroll.get_parent()
	if scroll is ScrollContainer:
		scroll.ensure_control_visible(control)
	await _settle(3)


func _verify_v12_instruments() -> bool:
	var scene := _verification_scene()
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.set_process(false)
	Game.new_game("v12-instrument-visuals")
	_dismiss_story()
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.set_reduced_motion(true)
	Game.set_pixel_office_mode("auto")
	Game.set_font_scale("comfortable")
	Game.set_nav_mode("full")
	Game.exchange.state["dayIndex"] = 75
	Game._last_day = 75
	var position := Game.open_future("APLA", 30, "long", 8)
	if not position.get("ok", false):
		printerr("V12-2 FUTURES VISUAL FIXTURE COULD NOT TRADE")
		return false
	_dismiss_story()
	var ok := true
	for theme in ["pixel", "light"]:
		Game.set_theme(theme)
		for dimensions: Vector2i in [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]:
			window.size = dimensions
			for locale in ["zh_CN", "en"]:
				I18n.set_locale(locale)
				var tag := "%s_%s_%s" % [theme, dimensions.x, locale]
				main.navigate("multiasset", true)
				var desk: SmaMultiAssetScreen = main._screens["multiasset"]
				main._clear_toasts()
				for instrument: Array in [["bonds", "gov10"], ["fx", "EURUSD"], ["commodities", "gold"], ["crypto", "BTC"]]:
					desk._active_tab = instrument[0]
					desk.refresh("visual")
					desk._select_chart_asset(instrument[1])
					await _settle(3)
					ok = await _shot_v12_chart(desk._history_chart, window, instrument[1] + "_" + tag) and ok
				main.navigate("futures", true)
				var futures: SmaFuturesScreen = main._screens["futures"]
				futures.select_ticker("APLA")
				await _settle(3)
				ok = await _shot_v12_chart(futures._spot_chart, window, "futures_spot_" + tag) and ok
				await _reveal_v12_control(futures._margin_gauge)
				var gauge := futures._margin_gauge.get_global_rect()
				if futures._margin_gauge.value <= 0.0 or gauge.end.x > dimensions.x + 1.0:
					printerr("V12-2 FUTURES MARGIN GAUGE OUTSIDE VIEW ", tag)
					ok = false
				await _shot("futures_margin_" + tag, window)
	print("V12-2 VISUAL CHECK OK" if ok else "V12-2 VISUAL CHECK FAIL")
	return ok


func _verify_v12_derivatives() -> bool:
	var scene := _verification_scene()
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.set_process(false)
	Game.new_game("v12-option-visuals")
	_dismiss_story()
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.set_reduced_motion(true)
	Game.set_pixel_office_mode("auto")
	Game.set_font_scale("comfortable")
	Game.set_nav_mode("full")
	Game.exchange.state["dayIndex"] = 75
	Game._last_day = 75
	var chain := Game.option_chain("APLA")
	var expiry := Game.get_day() + 90
	var call := SmaOptions.find_contract(chain, "call", float(chain["strikes"][3]), expiry)
	if not Game.buy_option("APLA", "call", float(call["strike"]), expiry, 3).get("ok", false):
		printerr("V12-3 COULD NOT BUY VISUAL FIXTURE")
		return false
	_dismiss_story()
	main._clear_toasts()
	var ok := true
	for theme in ["pixel", "light"]:
		Game.set_theme(theme)
		for dimensions: Vector2i in [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]:
			window.size = dimensions
			for locale in ["zh_CN", "en"]:
				I18n.set_locale(locale)
				var tag := "%s_%s_%s" % [theme, dimensions.x, locale]
				main.navigate("options", true)
				var options: SmaOptionsScreen = main._screens["options"]
				await _settle(4)
				var card := options.find_child("OptionPortfolioGreeksCard", true, false) as Control
				if card == null:
					printerr("V12-3 MISSING GREEKS CARD ", tag)
					return false
				await _reveal_v12_control(card)
				var bounds := card.get_global_rect()
				if bounds.end.x > dimensions.x + 1.0 or bounds.end.y > dimensions.y + 1.0 \
						or options._greek_values["dailyTheta"].text.is_empty():
					printerr("V12-3 GREEKS OUTSIDE VIEW ", tag, " ", bounds)
					ok = false
				await _shot("portfolio_greeks_" + tag, window)
				main.navigate("futures", true)
				var futures: SmaFuturesScreen = main._screens["futures"]
				futures.select_ticker("APLA")
				await _settle(3)
				ok = await _shot_v12_chart(futures._spot_chart, window, "carry_rate_" + tag) and ok
	print("V12-3 VISUAL CHECK OK" if ok else "V12-3 VISUAL CHECK FAIL")
	return ok


func _verify_v12_market_tape() -> bool:
	var scene := _verification_scene()
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.set_process(false)
	Game.new_game("v12-market-tape")
	_dismiss_story()
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.set_reduced_motion(true)
	Game.set_pixel_office_mode("auto")
	Game.set_font_scale("comfortable")
	Game.set_nav_mode("full")
	Game.exchange.state["dayIndex"] = 75
	Game._last_day = 75
	Game.select_ticker("APLA")
	var ladder: SmaOrderBook = Game.exchange.state["companies"]["APLA"]["book"]
	for i in range(9):
		Game.exchange.state["second"] = 120 + 7 * i
		ladder.set_market_maker(181.15 + 0.05 * i, 181.25 + 0.05 * i, 500.0, 5)
		var side := "buy" if i % 2 == 0 else "sell"
		var quantity := 320 if i in [3, 7] else 20 + i * 3
		Game.exchange.submit_order({"ticker": "APLA", "side": side, "type": "market",
			"owner": "sim:visual", "qty": quantity})
	if not Game.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 6}).get("ok", false):
		printerr("V12-4 COULD NOT FILL VISUAL FIXTURE")
		return false
	_dismiss_story()
	main._clear_toasts()
	var ok := true
	for theme in ["pixel", "light"]:
		Game.set_theme(theme)
		for dimensions: Vector2i in [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]:
			window.size = dimensions
			for locale in ["zh_CN", "en"]:
				I18n.set_locale(locale)
				var tag := "%s_%s_%s" % [theme, dimensions.x, locale]
				main.navigate("trade", true)
				var trade: SmaTradeScreen = main._screens["trade"]
				await _settle(4)
				if dimensions.x == 390:
					trade._select_mobile_tab("positions")
				else:
					trade._left_scroll.scroll_vertical = 0
					var submit := trade._submit_button.get_global_rect()
					if not trade._submit_button.is_visible_in_tree() or submit.end.y > dimensions.y + 1.0:
						ok = false
						printerr("V12-4 SUBMIT OUTSIDE FIRST SCREEN ", tag, " ", submit)
					await _shot("order_first_screen_" + tag, window)
				await _reveal_v12_control(trade._imbalance_bar if dimensions.x == 390 else trade._book_card)
				var bar := trade._imbalance_bar.get_global_rect()
				var tape := trade._tape_panel.get_global_rect()
				if not trade._imbalance_bar.visible or bar.end.x > dimensions.x + 1.0 \
						or tape.end.x > dimensions.x + 1.0 or not trade._tape_rows[0]["own"].visible:
					printerr("V12-4 BOOK OR PRINTS MISSING ", tag, " ", bar, " ", tape)
					ok = false
				await _shot("order_book_" + tag, window)
				if dimensions.x == 390:
					await _reveal_v12_control(trade._tape_panel)
					await _shot("order_tape_" + tag, window)
				var prints := trade._tape_panel.get_global_rect()
				var book_scroll := trade._body_scroll if dimensions.x == 390 else trade._left_scroll
				if not book_scroll.get_global_rect().grow(1.0).encloses(prints):
					printerr("V12-4 PRINTS CROPPED IN FIXTURE ", tag, " ", prints)
					ok = false
	print("V12-4 VISUAL CHECK OK" if ok else "V12-4 VISUAL CHECK FAIL")
	return ok


func _verify_v12_fund() -> bool:
	var scene := _verification_scene()
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.set_process(false)
	Game.new_game("v12-fund-visual")
	_dismiss_story()
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.career["rank"] = SmaFund.RANK_REQUIREMENT
	if not Game.create_fund({"name": "Northstar Capital", "strategy": "longOnly",
			"initialAum": 5000000.0}).get("ok", false):
		printerr("V12-5 COULD NOT LAUNCH FUND")
		return false
	_dismiss_story()
	Game.set_reduced_motion(true)
	Game.set_pixel_office_mode("auto")
	Game.set_font_scale("comfortable")
	Game.set_nav_mode("full")
	for day in [60, 120]:
		Game.exchange.state["dayIndex"] = day
		Game._last_day = day
		SmaFund.advance_day(Game.fund, Game.exchange, day)
	main._clear_toasts()
	var ok := true
	for theme in ["pixel", "light"]:
		Game.set_theme(theme)
		for dimensions: Vector2i in [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]:
			window.size = dimensions
			for locale in ["zh_CN", "en"]:
				I18n.set_locale(locale)
				var tag := "%s_%s_%s" % [theme, dimensions.x, locale]
				main.navigate("fund", true)
				var screen: SmaFundScreen = main._screens["fund"]
				screen._active_tab = "overview"
				screen._selected_ticker = "LMRT"
				screen._trade_qty = 15000
				screen.refresh("visual")
				await _settle(4)
				var warning := screen._liquidity_warning
				if warning == null or not warning.visible:
					printerr("V12-5 MISSING LIQUIDITY WARNING ", tag)
					return false
				await _reveal_v12_control(warning)
				ok = warning.get_global_rect().end.x <= dimensions.x + 1.0 and ok
				await _shot("fund_impact_" + tag, window)
				screen._active_tab = "risk"
				screen.refresh("visual")
				await _settle(4)
				var archive := screen.find_child("FundQuarterlyReportsCard", true, false) as Control
				if archive == null or archive.get_child(0).get_child_count() < 5:
					printerr("V12-5 QUARTERLY REPORT MISSING ", tag)
					return false
				await _reveal_v12_control(archive)
				if archive.get_global_rect().end.x > dimensions.x + 1.0:
					printerr("V12-5 QUARTERLY REPORT OVERFLOW ", tag, " ", archive.get_global_rect())
					ok = false
				await _shot("fund_quarter_" + tag, window)
	print("V12-5 VISUAL CHECK OK" if ok else "V12-5 VISUAL CHECK FAIL")
	return ok


func _verify_v12_trade_workflow() -> bool:
	var scene := _verification_scene()
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.set_process(false)
	Game.new_game("v12-trade-visual")
	_dismiss_story()
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.set_reduced_motion(true)
	Game.set_pixel_office_mode("auto")
	Game.set_font_scale("comfortable")
	Game.set_nav_mode("full")
	Game.exchange.state["dayIndex"] = 75
	Game._last_day = 75
	main.open_ticker("APLA")
	var ladder: SmaOrderBook = Game.exchange.state["companies"]["APLA"]["book"]
	ladder.set_market_maker(179.0, 180.0, 300.0, 5)
	if not Game.submit_order({"ticker": "APLA", "side": "buy", "qty": 120, "type": "market"}).get("ok", false):
		printerr("V12-6 VISUAL ENTRY FAILED")
		return false
	_dismiss_story()
	ladder.set_market_maker(214.0, 215.0, 300.0, 5)
	if not Game.submit_order({"ticker": "APLA", "side": "sell", "qty": 120, "type": "market"}).get("ok", false):
		printerr("V12-6 VISUAL EXIT FAILED")
		return false
	_dismiss_story()
	main._clear_toasts()
	var fill: Dictionary = Game.exchange.state["account"]["trades"][-1]
	var ok := true
	for theme in ["pixel", "light"]:
		Game.set_theme(theme)
		for dimensions: Vector2i in [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]:
			window.size = dimensions
			for locale in ["zh_CN", "en"]:
				I18n.set_locale(locale)
				var tag := "%s_%s_%s" % [theme, dimensions.x, locale]
				Game.set_reduced_motion(true)
				main.navigate("trade", true)
				var desk: SmaTradeScreen = main._screens["trade"]
				await _settle(4)
				if dimensions.x == 390:
					desk._select_mobile_tab("order")
					await _settle(2)
				main._on_stock_fill(fill)
				main._pixel_fx.spawn_risk_pulse()
				if not desk._close_review_card.is_visible_in_tree() \
						or desk._close_review_card.get_global_rect().end.x > dimensions.x + 1.0 \
						or desk._submit_button.get_global_rect().end.y > dimensions.y + 1.0 \
						or not main._pixel_fx._popups.is_empty() or main._pixel_fx._risk_pulse != 0.0:
					printerr("V12-6 REVIEW, SUBMIT, OR MOTION CHECK FAILED ", tag)
					ok = false
				await _shot("close_review_" + tag, window)
				Game.set_reduced_motion(false)
				main._last_peak_order = ""
				main._on_stock_fill(fill)
				await _settle(3)
				if main._pixel_fx._popups.is_empty() or main._pixel_fx._popups[-1].get("fontSize") != 19:
					printerr("V12-6 MISSING PROFIT EFFECT ", tag)
					ok = false
				await _shot("profit_peak_" + tag, window)
	Game.set_reduced_motion(true)
	# Trigger an actual protective order, then replay its receipt across palettes.
	if not Game.submit_order({"ticker": "APLA", "side": "buy", "qty": 25, "type": "market"}).get("ok", false) \
			or not Game.submit_order({"ticker": "APLA", "side": "sell", "qty": 25, "type": "stop",
				"stopPrice": 210.0}).get("ok", false):
		printerr("V12-6 VISUAL STOP SETUP FAILED")
		return false
	ladder.set_market_maker(208.0, 209.0, 300.0, 5)
	Game.exchange._record_trade("APLA", 209.0, 10)
	Game.exchange._process_conditional_orders()
	Game._finish_stock_orders(0)
	_dismiss_story()
	main._clear_toasts()
	var stopped: Dictionary = Game.exchange.state["account"]["trades"][-1]
	if stopped.get("exitTrigger") != "stop" or Game.last_stock_close_review.get("tagKey") != "postmortem.tag.stopHonored":
		printerr("V12-6 VISUAL STOP DID NOT CLOSE")
		return false
	for theme in ["pixel", "light"]:
		Game.set_theme(theme)
		for locale in ["zh_CN", "en"]:
			I18n.set_locale(locale)
			main.navigate("trade", true)
			await _settle(4)
			var desk: SmaTradeScreen = main._screens["trade"]
			desk._select_mobile_tab("order")
			await _settle(2)
			Game.set_reduced_motion(false)
			main._last_peak_order = ""
			main._on_stock_fill(stopped)
			Game.margin_call_triggered.emit()
			await _settle(3)
			if main._pixel_fx._popups.is_empty() or main._pixel_fx._popups[-1].get("fontSize") != 15 \
					or main._pixel_fx._risk_pulse <= 0.0:
				printerr("V12-6 MISSING STOP OR RISK EFFECT ", theme, locale)
				ok = false
			await _shot("stop_and_risk_%s_390_%s" % [theme, locale], window)
			Game.set_reduced_motion(true)
	print("V12-6 VISUAL CHECK OK" if ok else "V12-6 VISUAL CHECK FAIL")
	return ok


func _verify_v13(wp: int) -> bool:
	var scene := _verification_scene()
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.set_process(false)
	Game.new_game("v13-terminal")
	_dismiss_story()
	Game.set_paused(true)
	Game.intro["complete"] = true
	Game.set_reduced_motion(true)
	Game.set_pixel_office_mode("auto")
	Game.set_font_scale("comfortable")
	Game.set_nav_mode("full")
	Game.exchange.state["dayIndex"] = 75
	Game._last_day = 75
	Game.select_ticker("APLA")
	var ok := true
	for theme in ["pixel", "light"]:
		Game.set_theme(theme)
		for dimensions: Vector2i in [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]:
			window.size = dimensions
			for locale in ["zh_CN", "en"]:
				I18n.set_locale(locale)
				var tag := "%s_%s_%s" % [theme, dimensions.x, locale]
				main.navigate("trade", true)
				main._clear_toasts()
				await _settle(3)
				if dimensions.x >= 1280:
					var desk: SmaTradeScreen = main._screens["trade"]
					var submit := desk._submit_button
					if not submit.is_visible_in_tree() or submit.get_global_rect().end.y > dimensions.y + 1.0:
						printerr("ORDER ACTION OFF SCREEN ", tag)
						ok = false
					for flow: HFlowContainer in main._topbar.find_children("*", "HFlowContainer", true, false):
						if flow.get_line_count() != 1:
							printerr("WRAPPED TOPBAR ", tag)
							ok = false
				match wp:
					1: ok = await _v13_1(window, tag) and ok
					5: ok = await _v13_5(window, tag) and ok
					4: ok = await _v13_4(window, tag) and ok
					3: ok = await _v13_3(window, tag) and ok
					2: ok = await _v13_2(window, tag) and ok
					_: return false
	print("V13-%d VISUAL CHECK %s" % [wp, "OK" if ok else "FAIL"])
	return ok


func _v13_capture(node: Control, window: Window, caption: String) -> bool:
	await _shot(caption, window)
	var rect := node.get_global_rect()
	if not node.is_visible_in_tree() or rect.position.x < -1 or rect.end.x > window.size.x + 1 \
			or rect.position.y < -1 or rect.end.y > window.size.y + 1:
		printerr("BAD VISUAL BOUNDS ", caption, " ", rect)
		return false
	return true


func _v13_1(window: Window, tag: String) -> bool:
	main.navigate("statements", true)
	await _settle(4)
	var statements: SmaStatementsScreen = main._screens["statements"]
	var chart := statements._financial_chart
	await _reveal_v12_control(chart)
	var motion := InputEventMouseMotion.new()
	motion.position = chart._plot_rect().end - Vector2(8, 10)
	chart._gui_input(motion)
	var ok := await _v13_capture(chart, window, "financial_" + tag)
	ok = ok and chart._hover_index == 7
	chart.mouse_exited.emit()
	ok = ok and chart._hover_index == -1
	main.navigate("portfolio", true)
	await _settle(4)
	var radar: SmaRadarChart = main._screens["portfolio"]._diag_radar
	await _reveal_v12_control(radar)
	motion.position = radar._center() + Vector2.UP.rotated(TAU / 5.0) * radar._radius()
	radar._gui_input(motion)
	ok = await _v13_capture(radar, window, "radar_" + tag) and ok
	return ok and radar._hover_axis == 1


func _v13_2(window: Window, tag: String) -> bool:
	if Game.watchlist().is_empty():
		Game.add_to_watchlist(["APLA", "MSFY", "TECH"])
		Game.add_price_alert("APLA", "above", Game.exchange.quote("APLA")["last"] * 1.024)
		Game.add_price_alert("TECH", "below", Game.exchange.quote("TECH")["last"] * 0.982)
	main.navigate("etf", true)
	var etf: SmaEtfScreen = main._screens["etf"]
	etf._selected = "TECH"
	etf.refresh()
	await _settle(3)
	var chart := etf.find_child("EtfComparisonChartCard", true, false) as SmaLineChart
	await _reveal_v12_control(etf._holding_rows["NVDO"])
	chart._set_hover(48)
	var ok := await _v13_capture(chart, window, "etf_" + tag)
	main.navigate("watchlist", true)
	await _settle(4)
	var watch: SmaWatchlistScreen = main._screens["watchlist"]
	var alert := watch.find_child("WatchAlertAPLA", true, false) as Button
	await _reveal_v12_control(watch._watch_rows["TECH"]["gap"])
	ok = await _v13_capture(alert, window, "watchlist_" + tag) and ok
	alert.pressed.emit()
	await _settle(3)
	for child in main.get_children():
		if child is SmaPriceAlertDialog:
			ok = await _v13_capture(child._price_spin, window, "alert_" + tag) and ok
			child._close()
	main.navigate("screener", true)
	await _settle(4)
	var screener: SmaScreenerScreen = main._screens["screener"]
	await _reveal_v12_control(screener._results_box.get_child(3))
	return await _v13_capture(screener._watch_top, window, "screener_" + tag) and ok


func _v13_3(window: Window, tag: String) -> bool:
	main.navigate("quant", true)
	var lab: SmaQuantScreen = main._screens["quant"]
	lab._draft = SmaQuant.normalize_config({"ticker": "APLA", "strategy": "smaCross"})
	lab.refresh()
	lab._run()
	await _settle(3)
	var curve := lab.find_child("QuantEquityChart", true, false) as SmaLineChart
	await _reveal_v12_control(curve)
	curve._set_hover(curve.values.size() * 3 / 4)
	var ok := await _v13_capture(curve, window, "benchmark_" + tag)
	var toggle := lab.find_child("QuantSignalToggle", true, false) as Button
	toggle.button_pressed = true
	await _settle(3)
	var chart := lab.find_child("QuantSignalChart", true, false) as SmaCandleChart
	await _reveal_v12_control(chart)
	return await _v13_capture(chart, window, "signals_" + tag) and ok and not chart.trade_markers.is_empty()


func _v13_4(window: Window, tag: String) -> bool:
	for number in range(1, 31):
		SmaAcademy.ensure_unit(Game.academy, "u" + str(number))["completed"] = true
	main.navigate("academy", true)
	var academy: SmaAcademyScreen = main._screens["academy"]
	academy._switch_library(false)
	academy._select_unit("u27")
	await _settle(3)
	var button := academy._content.find_child("AcademyDrillBtn_overfit_backtest", true, false) as Button
	await _reveal_v12_control(button)
	var ok := await _v13_capture(button, window, "academy_" + tag)
	main.navigate("drill", true)
	var screen: SmaDrillScreen = main._screens["drill"]
	for id in ["short_vol_tail", "rate_shock_duration", "overfit_backtest"]:
		screen._start(id, 1)
		await _settle(3)
		var actions := screen._body.get_child(-1).get_child(0).get_child(-1) as Control
		await _reveal_v12_control(actions)
		ok = await _v13_capture(actions, window, id + "_" + tag) and ok
		if id == "short_vol_tail":
			for choice in ["naked_short_put", "defined_put_spread"]:
				if choice == "defined_put_spread":
					screen._start(id, 2)
				screen._choose(choice)
				for phase in 6:
					screen._next()
			main._clear_toasts()
			await _settle(3)
			var chart := screen._body.get_child(-1).get_child(0).get_child(-3) as SmaLineChart
			await _reveal_v12_control(chart)
			ok = await _v13_capture(chart, window, "compare_" + tag) and ok
	return ok


func _v13_5(window: Window, tag: String) -> bool:
	window.gui_embed_subwindows = true
	if Game.get_day() == 75:
		Game.exchange.state["dayIndex"] = SmaCorporate.QUARTER_DAYS * 6 - 1
		Game.exchange.state["second"] = SmaExchange.SESSION_SECONDS - 1
		Game.submit_order({"ticker": "APLA", "side": "buy", "qty": 4, "type": "market"})
		Game.exchange.advance_second()
		Game._last_day = Game.get_day()
		_dismiss_story()
		Game.set_paused(true)
	Game.set_chart_timeframe("1D")
	main.open_ticker("APLA")
	main._clear_toasts()
	var desk: SmaTradeScreen = main._screens["trade"]
	desk._select_mobile_tab("chart")
	var chart := desk._chart
	await _settle(4)
	await _reveal_v12_control(chart)
	var hover := Vector2(chart._right - chart._slot * 0.5, chart._top + 22)
	chart._update_hover(hover)
	var ok := await _v13_capture(chart, window, "events_" + tag)
	var events: Array = chart._events_by_date.get(chart._visible[-1]["d"], [])
	var last := chart._visible.size() - 1
	ok = ok and events.size() >= 2 and chart._hover_index == last
	chart._on_mouse_exited()
	chart._update_hover(Vector2(chart._right - 21, chart._top - 12))
	ok = ok and chart._hover_index == last
	chart._on_mouse_exited()
	var point := Vector2(chart._left + 12, chart._top + 15)
	chart._open_context_menu(point, chart._price_from_y(point.y), "", {})
	await _settle(3)
	await _shot("menu_" + tag, window)
	ok = ok and chart._ctx_menu.get_item_index(SmaCandleChart.CONTEXT_ALERT) >= 0
	chart._ctx_menu.hide()
	desk._select_mobile_tab("positions")
	await _settle(3)
	var button := desk._position_box.find_child("FlattenPositionBtn", true, false) as Button
	if button == null:
		printerr("MISSING FLATTEN BUTTON ", tag)
		return false
	await _reveal_v12_control(button)
	button.pressed.emit()
	await _settle(2)
	ok = await _v13_capture(button, window, "flatten_" + tag) and ok
	desk._right_scroll.scroll_vertical = 0
	desk._body_scroll.scroll_vertical = 0
	return ok and button.text == I18n.t("trade.flattenConfirm")


func _verify_v14(wp: int) -> bool:
	return await _verify_matrix(14, wp)


func _verify_matrix(version: int, wp: int) -> bool:
	var scene := _verification_scene()
	var window := Window.new()
	window.size = Vector2i(1440, 900)
	window.unresizable = true
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	Game.set_process(false)
	Game.new_game("v14-polish")
	_dismiss_story()
	Game.intro["complete"] = true
	if version == 14 and wp == 2 and not Game.start_daily_sprint("2026-12-12").get("ok", false):
		return false
	Game.set_paused(true)
	Game.set_reduced_motion(true)
	Game.set_pixel_office_mode("auto")
	Game.set_font_scale("comfortable")
	Game.set_nav_mode("full")
	if version == 15 or wp != 2:
		Game.exchange.state["dayIndex"] = 75
		Game._last_day = 75
	if version == 15:
		if not Game.start_sandbox(100000, "v15", "normal").ok:
			return false
		Game.set_paused(true)
		for order in [["APLA", "buy"], ["NVDO", "short"]]:
			if not Game.submit_order({"ticker": order[0], "type": "market", "side": order[1], "qty": 8}).ok:
				return false
		if wp >= 2:
			Game.submit_order({"ticker": "APLA", "type": "market", "side": "buy", "qty": 4})
			Game.submit_order({"ticker": "APLA", "type": "market", "side": "sell", "qty": 10})
			Game.add_price_alert("APLA", "above", 250)
		Game.exchange.state.companies.APLA.last *= 0.93
		_dismiss_story()
		Game.set_paused(true)
		if wp == 3 and not await _v15_talk_audio():
			printerr("V15 dialogue audio verification failed")
			return false
	elif wp == 3:
		for ticker in ["APLA", "MSFY"]:
			if not Game.submit_order({"ticker": ticker, "type": "market", "side": "buy", "qty": 8}).get("ok", false):
				return false
			Game.exchange.state["companies"][ticker]["last"] *= 0.93
		_dismiss_story()
		Game.set_paused(true)
	Game.select_ticker("APLA")
	var ok := true
	for theme in ["pixel", "light"]:
		Game.set_theme(theme)
		for dimensions: Vector2i in [Vector2i(1440, 900), Vector2i(1280, 720), Vector2i(390, 720)]:
			window.size = dimensions
			for locale in ["zh_CN", "en"]:
				I18n.set_locale(locale)
				for scheme in ["intl", "cn", "colorblind"]:
					Game.set_color_scheme(scheme)
					var tag := "%s_%s_%s_%s" % [theme, dimensions.x, locale, scheme]
					main.navigate("trade", true)
					main._clear_toasts()
					await _settle(3)
					if dimensions.x >= 1280:
						var desk: SmaTradeScreen = main._screens["trade"]
						var submit := desk._submit_button
						if not submit.is_visible_in_tree() or submit.get_global_rect().end.y > dimensions.y + 1.0:
							printerr("ORDER ACTION OFF SCREEN ", tag)
							ok = false
						for flow: HFlowContainer in main._topbar.find_children("*", "HFlowContainer", true, false):
							if flow.get_line_count() != 1:
								printerr("WRAPPED TOPBAR ", tag)
								ok = false
					if version == 15:
						ok = await _v15_capture(wp, window, tag) and ok
						continue
					match wp:
						1: ok = await _v14_dialogs(window, tag) and ok
						2: ok = await _v14_colors(window, tag) and ok
						3: ok = await _v14_learning(window, tag) and ok
						_: return false
	print("V%d-%d VISUAL CHECK %s" % [version, wp, "OK" if ok else "FAIL"])
	var report := FileAccess.open(out_dir.path_join("result.txt"), FileAccess.WRITE)
	report.store_line("OK" if ok else "FAIL")
	return ok


func _v14_dialogs(window: Window, tag: String) -> bool:
	var ok := true
	for id in ["optionPayoff", "strategyPayoff", "orderBook", "glossary", "financials", "palette"]:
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
		if id in ["optionPayoff", "strategyPayoff"]:
			var chart: SmaPayoffChart = dialog._payoff_chart if id == "optionPayoff" else dialog._payoff_strategy_chart
			chart.get_parent().get_parent().ensure_control_visible(chart)
			var motion := InputEventMouseMotion.new()
			motion.position = Vector2(chart.size.x * 0.8, 50)
			chart._gui_input(motion)
			await get_tree().process_frame
		var panel: Control = dialog.find_child("DialogPanel", true, false)
		for child: Control in panel.find_children("*", "Control", true, false):
			if child.is_visible_in_tree() and child.get_global_rect().end.x > panel.get_global_rect().end.x + 1:
				printerr("OVERFLOW ", tag, id, panel.get_path_to(child))
				ok = false
		ok = await _v13_capture(panel, window, id + "_" + tag) and ok
		dialog.queue_free()
		await get_tree().process_frame
	return ok


func _v14_colors(window: Window, tag: String) -> bool:
	var ok := true
	for tone: String in ["bull", "crisis"]:
		var rise := tone == "bull"
		var key := "headline.aplaPreview" if rise else "headline.rivalMargin"
		main.show_headline({"tone": tone, "titleKey": key + ".title", "bodyKey": key + ".body",
			"params": {"pct": "+6%", "before": "$100", "after": "$106", "ret": "-18%"},
			"date": "2026-12-12", "badge": "APLA +6%" if rise else "−18%", "target": "trade"})
		await _settle(3)
		ok = await _v13_capture(main._headline_banner, window, tone + "_" + tag) and ok
		main._headline_banner.dismiss()
	for page in ["challenges", "portfolio"]:
		main.navigate(page, true)
		await _settle(3)
		var expected := I18n.t("daily.activeBadge", {"code": Game.daily_sprint_code}) if page == "challenges" else I18n.t("diag.noBiases")
		var found := false
		for label: Label in main._screens[page].find_children("*", "Label", true, false):
			if label.text != expected or not label.is_visible_in_tree():
				continue
			if page == "portfolio":
				await _reveal_v12_control(main._screens[page]._diag_root)
			var box := label.get_parent().get_theme_stylebox("panel") as StyleBoxTexture
			var bg := box.texture.get_image().get_pixel(10, 10)
			found = bg.is_equal_approx(SmaUiTheme.BG_DEEP) and label.get_theme_color("font_color").is_equal_approx(SmaUiTheme.POSITIVE)
			ok = await _v13_capture(label, window, page + "_" + tag) and ok
			break
		if not found:
			printerr("BAD STATUS BADGE ", page, " ", tag)
			ok = false
	return ok


func _v14_learning(window: Window, tag: String) -> bool:
	if main._dialogue.is_visible_in_tree():
		printerr("V14-3 unexpected story overlay ", tag)
		return false
	main.navigate("flash_trainer", true)
	var flash: SmaFlashTrainerScreen = main._screens["flash_trainer"]
	flash._start_new_round()
	flash._choose("long")
	flash._finish_reveal_now()
	await _settle(4)
	var ok := await _v13_capture(flash._setup_signals, window, "flash_" + tag)
	main.navigate("tax", true)
	var tax: SmaTaxScreen = main._screens["tax"]
	await _settle(4)
	await _reveal_v12_control(tax._harvest_card)
	ok = await _v13_capture(tax._harvest_card, window, "tax_" + tag) and ok
	var pal: SmaCommandPalette = main.open_command_palette()
	var query := "iv" if I18n.locale == "zh_CN" else "止损"
	pal._search.text = query
	pal._search.text_changed.emit(query)
	await _settle(4)
	ok = await _v13_capture(pal.find_child("DialogPanel", true, false), window, "search_" + tag) and ok
	pal._refresh_results("Beta")
	pal._activate_selected()
	await _settle(5)
	for child in main.get_children():
		if child is SmaGlossaryDialog:
			ok = await _v13_capture(child._detail.get_parent(), window, "beta_" + tag) and ok
			child._close()
			await get_tree().process_frame
			return ok
	return false


func _v15_capture(wp: int, window: Window, tag: String) -> bool:
	if main._dialogue.is_visible_in_tree():
		return false
	if wp == 2:
		return await _v15_dialogs(window, tag)
	var ok := true
	if wp == 3:
		ok = await _v15_versions(window, tag)
		if tag.ends_with("_intl"):
			ok = await _v15_dialogs(window, tag) and ok
	elif wp != 1:
		return false
	main.navigate("portfolio", true)
	var book: SmaPortfolioScreen = main._screens.portfolio
	await _settle(4)
	book._page_scroll.ensure_control_visible(book._short_box.get_parent().get_parent().get_parent())
	await _settle(3)
	ok = await _v13_capture(book._short_box, window, "portfolio_" + tag) and ok
	main.navigate("tax", true)
	var tax: SmaTaxScreen = main._screens.tax
	await _settle(4)
	await _reveal_v12_control(tax._harvest_card)
	return await _v13_capture(tax._harvest_card, window, "tax_" + tag) and ok


func _v15_dialogs(window: Window, tag: String) -> bool:
	var ok := true
	main.navigate("portfolio", true)
	var book: SmaPortfolioScreen = main._screens.portfolio
	await _settle(3)
	for id in ["postmortem", "mentor", "shop", "honors", "visitor", "price_alert"]:
		var dialog: Control
		match id:
			"postmortem":
				var review := book.find_child("TradePostmortem", true, false) as Button
				if review == null:
					return false
				review.pressed.emit()
				dialog = book.get_node("TradePostmortemDialog")
			"price_alert":
				dialog = SmaPriceAlertDialog.new()
				main.add_child(dialog)
				dialog.setup(Game, "APLA")
			_:
				dialog = SmaOfficePopupDialog.new()
				main.add_child(dialog)
				dialog.setup(Game, id)
		await _settle(4)
		var panel: Control = dialog.find_child("DialogPanel", true, false)
		ok = await _v13_capture(panel, window, id + "_" + tag) and ok
		dialog._close()
		await get_tree().process_frame
	for story in ["wang_letter", "lao_chen_crash_tea"]:
		Game.narrative.seen[story] = true
		if not Game.narrative.start_replay(story):
			return false
		if story == "wang_letter":
			Game.narrative.advance()
		await _settle(4)
		var dialogue: SmaDialoguePanel = main._dialogue
		if Game.narrative.current_view().character != ("wang" if story == "wang_letter" else "lao_chen"):
			ok = false
		ok = await _v13_capture(dialogue._panel, window, story + "_" + tag) and ok
		_dismiss_story()
		await get_tree().process_frame
	return ok


func _v15_versions(window: Window, tag: String) -> bool:
	main._show_start_overlay()
	await _settle(3)
	var expected := I18n.t("app.version", {"version": "v2.2.0"})
	var title_version: Label
	for label: Label in main._start_overlay.find_children("*", "Label", true, false):
		if label.text == expected:
			title_version = label
			break
	if title_version == null:
		printerr("Missing title version ", tag)
		main._start_overlay.hide()
		return false
	await _reveal_v12_control(title_version)
	var ok := await _v13_capture(title_version, window, "title_" + tag)
	main._start_overlay.hide()
	main.navigate("settings", true)
	await _settle(4)
	var settings: SmaSettingsScreen = main._screens.settings
	var version := settings.find_child("SettingsVersion", true, false) as Label
	if version == null or version.text != expected:
		printerr("Missing settings version ", tag)
		return false
	await _reveal_v12_control(version)
	return await _v13_capture(version, window, "settings_" + tag) and ok


func _v15_talk_audio() -> bool:
	var audio := get_node("/root/Sfx")
	var registered: Array = audio.SFX_KEYS.duplicate()
	var streams: Array = audio._streams.keys()
	registered.sort()
	streams.sort()
	if registered != streams or not audio._built:
		printerr("V15 audio check failed at SFX catalog")
		return false
	var dialogue: SmaDialoguePanel = main._dialogue
	Game.set_reduced_motion(false)
	Game.narrative.seen["wang_letter"] = true
	if not Game.narrative.start_replay("wang_letter"):
		printerr("V15 audio check failed at Wang replay")
		return false
	dialogue._finish_typewriter()
	dialogue._advance()
	if not dialogue._is_typing() or dialogue._current_char_id != "wang":
		printerr("V15 audio check failed at typewriter start")
		return false
	var initial: int = audio._talk_step
	dialogue._text.text = "A ，。 王！"
	dialogue._update_typewriter(5)
	if audio._talk_step != initial or dialogue._spoken_count != 1:
		printerr("V15 audio check failed at character count")
		return false
	dialogue._update_typewriter(6)
	var player: AudioStreamPlayer = audio._talk_player
	if not player.playing or player.stream != audio._streams.talk_wang:
		printerr("V15 audio check failed at Wang clip")
		return false
	audio.play_talk_blip("unknown")
	if player.stream != audio._streams.talk_wang:
		printerr("V15 audio check failed at throttle")
		return false
	dialogue._advance()
	if dialogue._is_typing() or player.playing:
		printerr("V15 audio check failed at stop on skip")
		return false
	await get_tree().create_timer(0.10).timeout
	audio.play_talk_blip("unknown")
	if player.stream != audio._streams.talk_default or not player.playing:
		printerr("V15 audio check failed at fallback")
		return false
	dialogue.hide()
	if player.playing:
		printerr("V15 audio check failed at stop on hide")
		return false
	Game.set_reduced_motion(true)
	_dismiss_story()
	Game.set_paused(true)
	print("V15 AUDIO OK ", streams.size(), " streams, Unicode cadence, cooldown, skip, fallback and hide")
	return true


func _verify_v20(wp:int, cinema_mode := "") -> void:
	var scene := _verification_scene()
	Game.legacy_path = ""
	Game.legacy = SmaEndgame.create_legacy()
	Game.set_process(false)
	Game.set_reduced_motion(true)
	var window := Window.new()
	window.unresizable = true
	window.size = Vector2i(1440,900)
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	for res in [Vector2i(1440,900),Vector2i(1280,720),Vector2i(390,720)]:
		window.size = res
		for lang in ["zh_CN","en"]:
			I18n.set_locale(lang)
			for mode in ["dark","light"]:
				Game.set_theme(mode)
				await _settle(4)
				var prefix := "%d_%s_%s_"%[res.x,lang,mode]
				if cinema_mode == "v26":
					Game.save_path = out_dir.path_join(prefix+str(Time.get_ticks_usec())+"-career.json")
					var fixture := preload("res://tests/staging_fixture_v26.gd").new()
					await fixture.run(main,prefix,func(id: String): await _shot(prefix+id,window))
					for issue in fixture.failures: push_error(issue)
					continue
				if cinema_mode == "v25":
					await _v25_frames(window,prefix)
					continue
				if cinema_mode == "v24":
					await _v24_frames(window,prefix)
					continue
				if cinema_mode == "v23":
					await _v23_frames(window,prefix)
					continue
				if cinema_mode == "v22":
					await _v22_frames(window,prefix)
					continue
				if cinema_mode == "v21":
					await _v21_frames(window,prefix)
					continue
				if not cinema_mode.is_empty():
					await _cinema_frames(window, prefix, cinema_mode)
					continue
				if wp == 6:
					Game.new_game("v20-gallery")
					_dismiss_story()
					Game.set_paused(true)
					Game.legacy.unlockedCutscenes=["black_friday_storm"]
					Game.career.protagonist.cutscenesSeen=["opening_prologue"]
					main.navigate("story",true)
					main._screens.story.select_tab("gallery")
					await _settle(5)
					await _shot(prefix+"gallery",window)
					Game.play_cutscene("ending_iron_guardian","replay")
					await _settle(5)
					await _shot(prefix+"replay",window)
					Game.skip_cutscene()
				if wp == 5:
					Game.new_game("v20-cinema")
					_dismiss_story()
					Game.set_paused(true)
					# Exercise the longest title and its optional extra seal in both languages.
					Game.exchange.state.dayIndex = 42
					Game.career.rank = 5
					Game.narrative.seen.graduation = true
					Game.narrative.flags.client_trust = "high"
					Game.narrative.flags.lin_lan_truth_unlocked = true
					Game.black_friday = SmaBlackFriday.start("high")
					var actions := ["advance","confirm_open","advance","confirm_crunch","advance","review"]
					for i in actions.size():
						Game.black_friday = SmaBlackFriday.transition(Game.black_friday,0,i,actions[i],"protect")
					var cinema:Variant = main.get_node("CutscenePlayer")
					for id in SmaProtagonist.FILMS.slice(1):
						Game.play_cutscene(id,"replay")
						await _settle(5)
						await _shot(prefix+id,window)
						if id=="ending_iron_guardian":
							Game.fund.awards = [{"badges":["iron_shield"]}]
							cinema.show_credits()
							await _settle(5)
							await _shot(prefix+"credits",window)
						Game.skip_cutscene()
				if wp == 4:
					Game.new_game("v20-office")
					_dismiss_story()
					Game.set_paused(true)
					Game.set_show_pixel_office(true)
					Game.set_nav_mode("full")
					Game.set_pixel_office_mode("expanded")
					Game.career.quests.currentChapter=4
					Game.career.quests.sideQuests.sq_wang.status="completed"
					Game.legacy.unlockedEndings=SmaEndgame.ending_ids()
					main.navigate("dashboard",true)
					await _settle(6)
					await _shot(prefix+"storm",window)
					main.navigate("story",true)
					main._screens.story.select_tab("bonds")
					await _settle(5)
					await _shot(prefix+"bonds",window)
				if wp == 3:
					Game.new_game("v20-stories")
					Game.set_paused(true)
					_dismiss_story()
					for id in ["ch1_wang_enters","ch3_protagonist_past","black_friday"]:
						Game.narrative.start_story(id)
						if id=="black_friday":
							Game.skip_cutscene()
						else:
							Game.narrative.advance()
						await _settle(4)
						await _shot(prefix+id,window)
						_dismiss_story()
				if wp == 2:
					Game.new_game("v20-quests")
					_dismiss_story()
					Game.set_paused(true)
					main.navigate("dashboard",true)
					await _settle(4)
					await _shot(prefix+"dashboard",window)
					main.navigate("story",true)
					for tab in ["quests","chapters","bonds","endings"]:
						main._screens.story.select_tab(tab)
						await _settle(4)
						await _shot(prefix+tab,window)
				if wp == 1:
					main._show_start_overlay()
					await _settle(4)
					await _shot(prefix+"start",window)
					Game.new_game_preset("standard")
					var player: Variant = main.get_node("CutscenePlayer")
					for i in 4:
						player.show_shot(i)
						await _settle(5)
						await _shot(prefix+player.shots[i].scene,window)
					Game.dismiss_cutscene()
					for n in range(1,6):
						player.show_film("chapter_"+str(n))
						await _settle(4)
						await _shot(prefix+"card"+str(n),window)
					Game.skip_cutscene()
					_dismiss_story()
	window.queue_free()
	print("V20 MATRIX OK ",wp)


func _cinema_frames(window: Window, prefix: String, mode: String) -> void:
	Game.new_game("v20p-cinema")
	_dismiss_story()
	Game.set_paused(true)
	Game.exchange.state.dayIndex = 42
	Game.career.rank = 5
	Game.narrative.seen.graduation = true
	Game.narrative.flags.client_trust = "high"
	Game.narrative.flags.lin_lan_truth_unlocked = true
	Game.black_friday = SmaBlackFriday.start("high")
	var actions := ["advance","confirm_open","advance","confirm_crunch","advance","review"]
	for i in actions.size():
		Game.black_friday = SmaBlackFriday.transition(Game.black_friday, 0, i, actions[i], "protect")
	Game.fund.awards = [{"badges":["iron_shield"]}]
	var account: Dictionary = Game.exchange.state.account
	account.equityHistory = [{"day": 0, "equity": account.initialCash * 0.946}]
	var player := main.get_node("CutscenePlayer") as SmaCutscenePlayer
	if mode != "v20p-gallery":
		for id in SmaProtagonist.FILMS:
			Game.play_cutscene(id, "replay")
			for i in player.shots.size():
				if i > 0:
					player.show_shot(i)
				await _settle(4)
				var tag: String = prefix + id + "_" + str(i + 1)
				await _shot(tag, window)
				if mode == "v20p":
					await _cinema_samples(player, window, tag)
			Game.skip_cutscene()
		for n in range(1, 6):
			Game.play_cutscene("chapter_" + str(n), "replay")
			await _settle(4)
			await _shot(prefix + "card" + str(n), window)
			Game.skip_cutscene()
		Game.play_cutscene("ending_iron_guardian", "credits")
		player.skip()
		await _settle(5)
		await _shot(prefix + "credits", window)
		Game.skip_cutscene()
	if mode != "v20p-art":
		Game.legacy.unlockedCutscenes = ["black_friday_storm", "ending_iron_guardian"]
		Game.career.protagonist.cutscenesSeen = ["opening_prologue"]
		main.navigate("story", true)
		for tab in ["quests", "chapters", "bonds", "endings", "gallery"]:
			main._screens.story.select_tab(tab)
			await _settle(4)
			await _shot(prefix + tab, window)


func _cinema_samples(player: SmaCutscenePlayer, window: Window, tag: String) -> void:
	# Fix the time for renders of transient effects so GPU speed cannot change the frame.
	var stage := player.stage
	var times := {}
	if stage.shot.get("examOverlay", false):
		times = {"progress": 0.7, "stamp": 1.34}
	elif stage.shot.get("elevator", false):
		times = {"doors": 0.83}
	elif stage.shot.get("lightning", false):
		times = {"flash": 0.89}
	if not times.is_empty():
		stage.set_process(false)
		stage.frozen = false
		for key in times:
			stage.elapsed = times[key]
			stage.canvas.queue_redraw()
			await _settle(2)
			await _shot(tag + "_" + key, window)
		stage.present(stage.shot)
		stage.set_process(true)
	# Include every speaker change at the tightest text width.
	if window.size.x == 390:
		for j in range(1, player.shots[player.index].lines.size()):
			player.line_index = j
			player.show_line()
			await _settle(3)
			await _shot(tag + "_line" + str(j + 1), window)


func _v21_frames(window: Window, prefix: String) -> void:
	const FloorFixture := preload("res://tests/living_floor_fixture.gd")
	Game.new_game("living-floor")
	_dismiss_story()
	FloorFixture.configure(main)
	await _settle(6)
	await _shot(prefix+"dashboard_v21",window)
	for id in ["protagonist","gu_yan"]:
		main.open_floor_actor(id)
		await _settle(6)
		await _shot(prefix+"floor_actor_"+id,window)
		main.get_node("FloorActorDialog").dismiss()
		await _settle(2)
	Game.set_pixel_office_mode("auto")
	main.navigate("trade",true)
	await _settle(6)
	main._office_banner._on_fill({"action":"sell","ticker":"APLA","realized":612.73})
	await _settle(3)
	await _shot(prefix+"trade_compact_reaction",window)
	main.navigate("quant",true)
	var lab := main._screens.quant as SmaQuantScreen
	lab.select_rack(true)
	FloorFixture.inspect(lab)
	await _settle(5)
	lab.find_child("QuantLaunch",true,false).pressed.emit()
	await _settle(6)
	# Capture the settled rack once the transient deployment notification expires.
	main._process(4.0)
	await _settle(3)
	await _shot(prefix+"quant_rack_v21",window)
	var scroll := lab._body.get_parent() as ScrollContainer
	scroll.scroll_vertical = int(lab.find_child("StrategyChips",true,false).position.y)
	await _settle(4)
	await _shot(prefix+"quant_chips",window)
	if window.size.x < 700:
		scroll.scroll_vertical += 230
		await _settle(3)
		await _shot(prefix+"quant_chips_lower",window)
	FloorFixture.inspect(lab)
	await _settle(6)
	await _settle(3)
	await _shot(prefix+"quant_inspection",window)
	main.navigate("dashboard",true)
	main.open_close_recap()
	await _settle(6)
	await _shot(prefix+"close_recap_v21",window)
	main.get_node("CloseRecapDialog").dismiss()
	await _settle(2)


func _v22_frames(window: Window,prefix: String) -> void:
	const Fixture := preload("res://tests/institutional_fixture.gd")
	Game.new_game("v22")
	_dismiss_story()
	Game.set_paused(true)
	var index := int(prefix.begins_with("390"))+2*int(prefix.begins_with("1280"))
	if prefix.contains("_en_"): index += 3
	Game.selected_origin = SmaProtagonist.ORIGINS[index%3]
	main._career_preset = Game.CAREER_PRESETS.keys()[index]
	Game.career.protagonist = SmaProtagonist.create_state(Game.selected_origin)
	Game.career.presetId = main._career_preset
	Game._apply_run_rules()
	Fixture.client(Game)
	Game.state_changed.emit("day")
	main.navigate("career",true)
	await _settle(6)
	main._clear_toasts()
	await _shot(prefix+"career_v22",window)
	if is_instance_valid(main._start_overlay):
		main._start_overlay.queue_free()
		main._start_overlay = null
	main._show_start_overlay()
	main.open_start_setup()
	main._start_overlay.find_child("CareerPresetToggle",true,false).button_pressed = true
	await _settle(6)
	await _shot(prefix+"new_game_origins_presets_v22",window)
	main._start_overlay.hide()
	Game.open_trade_for("APLA","mandate")
	await _settle(6)
	var desk: SmaTradeScreen = main._screens.trade
	var ticket := desk._institution
	ticket.size_order(20)
	main._clear_toasts()
	await _settle(4)
	await _shot(prefix+"trade_mandate_book_v22",window)
	Fixture.launch(Game)
	Game.fund_buy("TECH",1800)
	Game.open_trade_for("TECH","fund")
	await _settle(5)
	ticket.prefill(Game.exchange.quote("TECH").last*0.88,"stop_sell")
	ticket.qty.value = 500
	ticket.submit.pressed.emit()
	ticket._choose("buy")
	ticket._choose("market")
	ticket.size_order(5)
	main._clear_toasts()
	await _settle(6)
	await _shot(prefix+"trade_fund_book_v22",window)
	var scroll := desk._body_scroll if desk._mobile_layout else desk._right_scroll
	scroll.ensure_control_visible(ticket.exits)
	await _settle(4)
	await _shot(prefix+"trade_fund_orders_v22",window)
	if desk._mobile_layout:
		desk._select_mobile_tab("chart")
		await _settle(5)
		await _shot(prefix+"trade_fund_chart_v22",window)
	desk._switch_book("personal")
	await _settle(6)
	await _shot(prefix+"trade_personal_v22",window)
	Game.fund_buy("APLA",900)
	Game.fund_buy("MSFY",380)
	var page: SmaFundScreen = main._screens.fund
	page._active_tab = "hedge"
	main.navigate("fund",true)
	await _settle(6)
	var sim := page.find_child("CrisisSimulator",true,false) as Control
	page._scroll.scroll_vertical = maxi(0,int(sim.position.y)-10)
	main._clear_toasts()
	await _settle(4)
	await _shot(prefix+"fund_hedge_sim_v22",window)


func _v23_frames(window: Window,prefix: String) -> void:
	const Era := preload("res://tests/era_fixture.gd")
	const Floor := preload("res://tests/living_floor_fixture.gd")
	Game.legacy = SmaEndgame.create_legacy()
	Game.new_game("v23",60000.0,false,"iron_fiduciary")
	_dismiss_story()
	Floor.configure(main)
	await _settle(6)
	var banner: SmaPixelOfficeBanner = main._office_banner
	banner.set_process(false)
	Game.settings.reducedMotion = false
	Era.floor_at(banner,2.8)
	banner._skit = SmaFloorDirector.select_micro_skit(banner._floor,[],"lead")
	banner._beat = 1
	main._clear_toasts()
	await _settle(5)
	await _shot(prefix+"floor_walking_bubbles_v23",window)
	if window.size.x>=840:
		Era.floor_at(banner,16.8)
		await _settle(4)
		await _shot(prefix+"floor_gu_visit_v23",window)
	Era.floor_at(banner,29,true)
	banner._skit = SmaFloorDirector.select_micro_skit(banner._floor,[],"margin")
	await _settle(4)
	await _shot(prefix+"floor_margin_v23",window)
	Game.settings.reducedMotion = true
	banner.set_process(true)
	Game.set_pixel_office_mode("auto")
	for id in ["lin_lan","wang"]:
		if not Era.visit(SmaDeskBonds.character_def(id).storyId): push_error("CG missing "+id)
		main._clear_toasts()
		await _settle(6)
		await _shot(prefix+"dialogue_char_cg_"+id+"_v23",window)
		_dismiss_story()
	main._clear_toasts()
	Game.legacy.unlockedCutscenes = SmaProtagonist.FILMS.duplicate()
	Game.legacy.unlockedCharacterCgs = SmaStoryScreen.CHARACTER_ORDER.slice(0,6)
	for id in ["standard","iron_fiduciary","high_rates"]: SmaEndgame.award_era(Game.legacy,id)
	main.navigate("story",true)
	var page: SmaStoryScreen = main._screens.story
	page.select_tab("gallery")
	await _settle(6)
	var scroll := page.get_child(0) as ScrollContainer
	await _shot(prefix+"gallery_films_v23",window)
	scroll.scroll_vertical = maxi(0,int(page._album.position.y)-120)
	await _settle(5)
	await _shot(prefix+"gallery_char_cgs_v23",window)
	scroll.scroll_vertical = 99999
	await _settle(5)
	await _shot(prefix+"gallery_tail_v23",window)
	page._open_cg("chen_xi")
	await _settle(5)
	await _shot(prefix+"viewer_v23",window)
	page._close_cg()
	page.select_tab("endings")
	await _settle(6)
	await _shot(prefix+"endings_era_medals_v23",window)
	main.navigate("quant",true)
	await _settle(5)
	var lab := main._screens.quant as SmaQuantScreen
	Floor.inspect(lab)
	await _settle(7)
	await _shot(prefix+"inspection_seal_v23",window)
	main.navigate("dashboard",true)
	main.open_close_recap()
	await _settle(6)
	await _shot(prefix+"close_seal_v23",window)
	main.get_node("CloseRecapDialog").dismiss()
	Game.play_cutscene("ending_iron_guardian","credits")
	await _settle(4)
	main.get_node("CutscenePlayer").skip()
	await _settle(6)
	await _shot(prefix+"era_credits_v23",window)
	Game.skip_cutscene()
	await _settle(3)


func _v24_frames(window: Window, prefix: String) -> void:
	const Craft := preload("res://tests/narrative_fixture_v24.gd")
	Game.new_game("v24")
	_dismiss_story()
	Craft.prepare()
	for id in Craft.STOPS:
		for stop in Craft.STOPS[id]:
			if not Craft.visit(id, stop):
				push_error("Missing dialogue %s/%s" % [id,stop])
				continue
			main._clear_toasts()
			await _settle(5)
			await _shot(prefix + id + "_" + stop + "_v24", window)
	_dismiss_story()


func _v25_frames(window: Window,prefix: String) -> void:
	const StageTest := preload("res://tests/staging_fixture_v25.gd")
	Game.save_path = out_dir.path_join(prefix+str(Time.get_ticks_usec())+"-career.json")
	Game.legacy = SmaEndgame.create_legacy()
	var fixture := StageTest.new()
	await fixture.run(main,prefix,func(id: String): await _shot(prefix+id,window))
	for issue in fixture.failures:
		push_error(issue)


func _verify_soundscape() -> bool:
	var audio := get_node("/root/Sfx")
	if AudioServer.get_bus_index("Ambient") < 0 or not await _verify_procedural_audio(true):
		return false
	var settings := {"masterVolume":0.01, "musicVolume":0.0, "ambientVolume":0.35}
	audio.apply_settings(settings)
	for mood in audio.AMBIENT_MOODS:
		audio.set_ambient_mood(mood)
		var deadline := Time.get_ticks_msec() + 8000
		while audio._ambient_mood != mood and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		if audio._ambient_mood != mood or not audio._ambient.playing or audio._ambient.bus != &"Ambient":
			return false
		await audio._ambient_fade.finished
		if audio._ambient_tail.playing or audio._ambient.volume_linear < 0.99:
			return false
		print("AMBIENT OK ", mood, " ", audio._ambient.stream.get_length(), "s")
	for key in ["ambientVolume","masterVolume","muted"]:
		audio.apply_settings(settings.merged({key:true if key == "muted" else 0.0},true))
		if audio._ambient.playing or audio._ambient_tail.playing: return false
		audio.apply_settings(settings)
		if not audio._ambient.playing: return false
	audio.set_ambient_mood("")
	await audio._ambient_fade.finished
	return not audio._ambient.playing and not audio._ambient_tail.playing


func _verify_v29() -> bool:
	var scene := _verification_scene()
	Game.legacy_path = ""
	Game.set_process(false)
	Game.set_reduced_motion(true)
	if not await _verify_soundscape():
		push_error("V29 audio playback failed")
		return false
	Game.set_muted(true)
	var window := Window.new()
	window.unresizable = true
	window.size = Vector2i(1440,900)
	add_child(window)
	main = scene.instantiate()
	window.add_child(main)
	var failures: Array[String] = []
	for res in [Vector2i(1440,900),Vector2i(1280,720),Vector2i(390,720)]:
		window.size = res
		for lang in ["zh_CN","en"]:
			I18n.set_locale(lang)
			for mode in ["dark","light"]:
				Game.set_theme(mode)
				await _settle(4)
				var prefix := "%d_%s_%s_" % [res.x,lang,mode]
				Game.save_path = out_dir.path_join(prefix+"career.json")
				Game.legacy = SmaEndgame.create_legacy()
				var fixture := preload("res://tests/staging_fixture_v29.gd").new()
				var frames: Array[String] = []
				await fixture.run(main,prefix,func(id: String):
					await _shot(prefix+id,window)
					var path := out_dir.path_join(prefix+id+".png")
					if FileAccess.get_size(path) <= 0 or id in frames:
						failures.append("Invalid capture " + path)
					frames.append(id))
				if frames.size() != (20 if res.x == 390 else 17):
					failures.append(prefix+"incorrect frame count")
				failures.append_array(fixture.failures)
				print("V29 ",prefix,fixture.failures)
	for issue in failures: push_error(issue)
	if failures.is_empty(): print("V29 MATRIX OK")
	return failures.is_empty()
