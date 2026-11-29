extends Node

var failures: Array[String] = []


func check(condition: bool, description: String) -> void:
	if not condition:
		failures.append(description)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var web := OS.has_feature("web")
	Game.save_path = "user://saves/beta24-acceptance.json" if web or args.is_empty() else args[0]
	var main := (load("res://ui/main.tscn") as PackedScene).instantiate() as SmaMain
	add_child(main)
	await get_tree().process_frame
	if Game.has_save():
		check(Game.load_game(), "persisted save loads on fresh process")
		check(Game.get_position_qty("APLA") == 9, "position survived restart")
		check(Game.exchange.open_order_rows().is_empty(), "canceled order stayed canceled")
		finish("REOPEN")
		return

	Game.new_game("beta-24-acceptance")
	for line in 30:
		if not Game.narrative.is_active():
			break
		if Game.narrative.current_view().get("type") == "choice":
			Game.narrative.choose(0)
		else:
			Game.narrative.advance()
	main._screens["dashboard"]._open_intro_trade()
	var chart: SmaCandleChart = main._screens["trade"]._chart
	check(not Game.narrative.is_active(), "opening story finished")
	check(chart.is_visible_in_tree() and chart.timeframe == "1m", "visible 1m chart")
	Game.set_speed(1)
	Game.set_paused(false)
	var opening := int(Game.exchange.state["second"])
	var start := Time.get_ticks_msec()
	var previous_second := opening
	var previous_price := float(chart.candles.back()["c"])
	var changed := 0
	var samples := 0
	var closed_bar: Dictionary = {}
	while previous_second < opening + 62 and Time.get_ticks_msec() - start < 80000:
		await get_tree().process_frame
		var second := int(Game.exchange.state["second"])
		if second == previous_second:
			continue
		check(second == previous_second + 1, "clock skipped a second")
		check(main._clock_label.text == SmaCalendar.session_clock(second), "visible clock disagrees with live time")
		check(chart.candles.size() == 1 + SmaMinuteSeries.minute_index_for_second(second), "wrong candle rollover")
		var price := float(chart.candles.back()["c"])
		if price != previous_price:
			changed += 1
		if second % 60 == 59:
			closed_bar = chart.candles[0].duplicate(true)
			closed_bar["partial"] = false
		if not closed_bar.is_empty() and second % 60 <= 2:
			check(chart.candles[0] == closed_bar, "closed candle changed")
		samples += 1
		previous_second = second
		previous_price = price
	var elapsed := (Time.get_ticks_msec() - start) / 1000.0
	check(samples == 62 and changed == 62 and elapsed >= 59.0 and elapsed < 75.0, "1x live clock or candle did not update 62 times")
	print("CLOCK platform=%s samples=%d candle_changes=%d start=%s end=%s elapsed=%.2fs driver=%s" % [
		OS.get_name(), samples, changed, SmaCalendar.session_clock(opening),
		main._clock_label.text, elapsed, DisplayServer.get_name()])
	Game.set_paused(true)

	var fixture := "res://qa_legacy.json" if web or args.size() < 2 else args[1]
	if not Game.import_save(fixture):
		check(false, "beta-23 save imports")
		finish("ACCEPTANCE")
		return
	Game.set_paused(true)
	main.navigate("trade")
	var ticket: SmaTradeScreen = main._screens["trade"]
	var order := Game.exchange._find_order("O2")
	check(Game.get_position_qty("APLA") == 5 and order.get("remaining") == 12, "legacy position and pending order restored")
	var book: SmaOrderBook = Game.exchange.state["companies"]["APLA"]["book"]
	check(book.resting.size() == 1 and book.resting[0]["id"] == "O2", "restored order is on the matching book")
	book.set_market_maker(9.0, 9.5, 4.0, 1)
	Game.exchange._resting_dirty["APLA"] = true
	Game.exchange._execute_resting()
	check(order.get("filledQty") == 4 and order.get("remaining") == 8, "restored order filled exactly four shares")
	check(Game.get_position_qty("APLA") == 9, "partial fill credited position")
	ticket._cancel("O2")
	check(Game.exchange.open_order_rows().is_empty() and book.resting.is_empty(), "ticket canceled remaining eight shares")
	check(Game.save_game(false), "post-trade save succeeded")
	print("TRADE legacy=beta-23 position=5->9 limit=12->8->canceled saved=", Game.has_save())
	if web:
		await get_tree().create_timer(1.5).timeout
	finish("ACCEPTANCE")


func finish(stage: String) -> void:
	var result := stage + (" PASS" if failures.is_empty() else " FAIL: " + ", ".join(failures))
	print(result)
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("window").smaAcceptance = result
	else:
		get_tree().quit(0 if failures.is_empty() else 1)
