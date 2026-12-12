extends "res://tests/test_base.gd"

func _check_long_career_save() -> void:
	describe("120-session career save")
	var exchange := SmaExchange.new("long-career-save", 100000.0)
	var career := SmaCareer.create_state()
	career["rank"] = SmaFund.RANK_REQUIREMENT
	var academy := SmaAcademy.create_state()
	SmaAcademy.ensure_unit(academy, "u1")["completed"] = true
	var fund: Dictionary = SmaFund.setup("Long Career Fund", "macro", "balanced", 1000000.0,
		0.02, 0.2, "index", 0.0, false, "none", 0,
		"long-career-save", exchange.market_index())["fund"]
	check(exchange.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 20})["ok"],
		"initial equity position filled")
	check(SmaFund.buy_macro_hedge(fund, exchange.state, "gold", 3, 0)["ok"],
		"initial fund hedge filled")
	check(SmaFund.buy(fund, {"APLA": exchange.quote("APLA")}, "APLA", 100, 0)["ok"],
		"initial fund stock position filled")

	var companies: Dictionary = exchange.state["companies"]
	for session in 120:
		# Use real exchange and fund settlement with a closing print for each
		# instrument instead of simulating every matching tick in a unit test.
		var close_second := SmaExchange.SESSION_SECONDS - 1
		var date := SmaCalendar.iso_date(session)
		for company: Dictionary in companies.values():
			SmaMinuteSeries.apply_auction_price(company["series"], date, close_second, float(company["last"]))
		exchange.state["second"] = close_second
		exchange.advance_second(false)
		SmaFund.advance_day(fund, exchange, session + 1)

	var account: Dictionary = exchange.state["account"]
	eq(int(exchange.state["dayIndex"]), 120, "120 sessions have settled")
	eq(account["replayHistory"].size(), 120, "all 120 replay snapshots are retained")
	check(exchange.state["news"].size() <= 160, "historical news remains bounded")
	check(exchange.state["trades"].size() <= SmaExchange.MARKET_TRADE_LIMIT + 200
		and account["trades"].size() <= SmaExchange.ACCOUNT_TRADE_LIMIT, "trade ledgers remain bounded")
	check(fund["events"].size() <= 24, "fund event history remains bounded")
	check(companies["APLA"]["series"]["intraday"].is_empty()
		and not companies["APLA"]["series"].has("quotes"), "intraday streams reset after the close")

	# Save late in the next session with market-wide quote and trade candles.
	var date := SmaCalendar.iso_date(120)
	var tape := SmaRng.new("long-career-intraday")
	for minute in SmaMinuteSeries.SESSION_MINUTES:
		var second := minute * 60 + 12
		for ticker: String in companies:
			var company: Dictionary = companies[ticker]
			var mark := float(company["last"])
			var price := maxf(0.01, SmaFormat.round_to(mark * tape.range_float(0.985, 1.015), 2))
			SmaMinuteSeries.apply_trade(company["series"],
				{"date": date, "second": second, "price": price, "qty": tape.rand_int(10, 2000)})
			var quote := maxf(0.01, price + tape.rand_int(-7, 7) * 0.01)
			SmaMinuteSeries.apply_quote(company["series"], date, second, quote, price)
	exchange.state["second"] = SmaExchange.SESSION_SECONDS - 1
	var file_path := ProjectSettings.globalize_path("res://.godot/sma-career-120-%d.json" % OS.get_process_id())
	var payload := {"version": 1, "exchange": exchange.to_dict(true),
		"career": career, "academy": academy, "fund": fund}
	check(SmaSaveService.write(payload, file_path), "120-session career writes to disk")
	var save_bytes := FileAccess.get_size(file_path)
	print("120-SESSION CAREER SAVE ", save_bytes, " bytes")
	check(save_bytes > 0 and save_bytes < SmaExchange.CAREER_SAVE_TARGET_BYTES,
		"120-session career stays below 2.5 MB: %d bytes" % save_bytes)
	var saved := SmaSaveService.read(file_path)
	var host := Node.new()
	var decoded := SmaSaveCodec.decode(host, saved, 1, "APLA")
	SmaSaveService.clear(file_path)
	check(not decoded.is_empty(), "120-session career and its chart history load from disk")
	if not decoded.is_empty():
		var restored: SmaExchange = decoded["exchange"]
		var restored_companies: Dictionary = restored.state["companies"]
		var same_series := func(ticker): return restored_companies[ticker]["series"] == companies[ticker]["series"]
		check(companies.keys().all(same_series),
			"every daily and intraday candle survives the round trip exactly")
		eq(int(restored.state["dayIndex"]), 120, "stored date survives")
		eq(int(restored.state["second"]), SmaExchange.SESSION_SECONDS - 1, "stored time survives")
		approx(restored.equity(), exchange.equity(), 0.0001, "personal equity survives")
		var original_replay := SmaReplay.snapshot(exchange.state, 60)
		var restored_replay := SmaReplay.snapshot(restored.state, 60)
		approx(float(restored_replay["equity"]), float(original_replay["equity"]), 0.0001,
			"historical replay equity survives")
		approx(float(SmaFund.attribution(decoded["fund"], restored)["totalReturn"]),
			float(SmaFund.attribution(fund, exchange)["totalReturn"]), 0.0001,
			"fund performance attribution survives")
		eq(int(decoded["fund"]["account"]["macroHedges"]["gold"]["qty"]), 3, "fund hedge survives")
		eq(int(decoded["career"]["rank"]), SmaFund.RANK_REQUIREMENT, "career rank survives")
		check(decoded["academy"]["units"]["u1"]["completed"], "academy completion survives")
	var legacy := payload.duplicate()
	legacy["exchange"] = exchange.to_dict()
	check(not SmaSaveCodec.decode(host, legacy, 1, "APLA").is_empty(),
		"uncompressed version 1 career still loads")
	saved["exchange"]["packedSeries"]["bytes"] = SmaExchange.MAX_PACKED_SERIES_BYTES + 1
	check(SmaSaveCodec.decode(host, saved, 1, "APLA").is_empty(), "oversized packed chart data is rejected")
	host.free()



func run() -> void:
	_check_market_prints()
	_check_order_repricing()
	_check_intraday_structure()
	_check_long_career_save()
	describe("exchange-init")
	var exchange := SmaExchange.new("test-seed", 100000.0)
	eq(exchange.state["companies"].size(), 108, "universe has 100 companies and 8 ETFs")
	eq(exchange.state["quotes"].size(), 108, "every instrument has a quote")
	approx(exchange.equity(), 100000.0, 0.001, "initial equity equals cash")

	describe("exchange-buy")
	var buy := exchange.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 10})
	check(bool(buy["ok"]), "market buy accepted")
	eq(buy["order"]["status"], "filled", "market buy filled")
	eq(int(exchange.state["account"]["positions"]["APLA"]["qty"]), 10, "long position updated")
	check(float(exchange.state["account"]["cash"]) < 100000.0, "cash decreased")
	check(float(exchange.state["account"]["fees"]) > 0.0, "fee charged")
	var avg_cost := float(exchange.state["account"]["positions"]["APLA"]["avgCost"])
	check(avg_cost > 0.0, "average cost recorded")

	describe("exchange-sell")
	var cash_before := float(exchange.state["account"]["cash"])
	var sell := exchange.submit_order({"ticker": "APLA", "side": "sell", "type": "market", "qty": 5})
	check(bool(sell["ok"]), "market sell accepted")
	eq(int(exchange.state["account"]["positions"]["APLA"]["qty"]), 5, "position reduced")
	check(float(exchange.state["account"]["cash"]) > cash_before, "sell proceeds credited")
	eq(int(exchange.state["account"]["trades"].size()), 2, "two fills recorded")

	describe("exchange-short")
	var short_result := exchange.submit_order({"ticker": "MSFY", "side": "short", "type": "market", "qty": 10})
	check(bool(short_result["ok"]), "short accepted")
	eq(int(exchange.state["account"]["shorts"]["MSFY"]["qty"]), 10, "short position recorded")
	var cover := exchange.submit_order({"ticker": "MSFY", "side": "cover", "type": "market", "qty": 5})
	check(bool(cover["ok"]), "cover accepted")
	eq(int(exchange.state["account"]["shorts"]["MSFY"]["qty"]), 5, "short position reduced")
	var oversell := exchange.submit_order({"ticker": "APLA", "side": "sell", "type": "market", "qty": 1000000})
	eq(oversell["error"], "order.insufficientShares", "oversell rejected")

	describe("exchange-resting-order")
	var last := float(exchange.quote("NVDO")["last"])
	var limit := exchange.submit_order({
		"ticker": "NVDO", "side": "buy", "type": "limit",
		"qty": 20, "limitPrice": last * 0.5,
	})
	check(bool(limit["ok"]), "limit order accepted")
	eq(exchange.open_order_rows("player").size(), 1, "limit order is working")
	var cancel := exchange.cancel_order(String(limit["order"]["id"]))
	check(bool(cancel["ok"]), "cancel accepted")
	eq(exchange.open_order_rows("player").size(), 0, "cancelled order is no longer working")

	describe("exchange-liquidity")
	var huge_player := exchange.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 1000000})
	eq(huge_player["error"], "order.insufficientMargin", "player order beyond margin is rejected")
	var huge := exchange.submit_order({
		"ticker": "APLA", "side": "buy", "type": "market", "qty": 1000000,
		"owner": "sim:test",
	})
	check(bool(huge["ok"]), "simulated order is accepted but not fully filled")
	check(int(huge["order"]["filledQty"]) > 0, "simulated order partially fills")
	check(int(huge["order"]["remaining"]) > 0, "simulated order leaves a remainder")
	check(String(huge["order"]["reason"]) == "insufficientLiquidity", "remainder reason recorded")

	describe("exchange-rejected-fill-preserves-depth")
	var underfunded := SmaExchange.new("liquidity-rejection-test", 100000.0)
	var waiting := underfunded.submit_order({"ticker": "APLA", "side": "buy", "type": "limit",
		"limitPrice": 100.0, "qty": 10})
	underfunded.apply_cash_adjustment(-99900.0, "Regression fixture")
	var underfunded_book: SmaOrderBook = underfunded.state["companies"]["APLA"]["book"]
	underfunded_book.set_market_maker(89.0, 90.0, 20.0, 1)
	underfunded._resting_dirty["APLA"] = true
	underfunded._execute_resting()
	eq(waiting["order"]["reason"], "insufficientMargin", "underfunded resting order is rejected")
	eq(waiting["order"]["filledQty"], 0, "rejected resting order records no fill")
	eq(underfunded_book.mm_asks[0]["size"], 20, "rejected fill does not consume the maker's ask")
	eq(underfunded_book.resting.size(), 0, "underfunded order is removed from the book")
	eq(underfunded.state["account"]["trades"].size(), 0, "rejected settlement does not reach the ledger")

	describe("exchange-rejected-counterparty")
	var passive := SmaExchange.new("passive-liquidity", 100000.0)
	var passive_buy := passive.submit_order({"ticker": "APLA", "side": "buy", "type": "limit",
		"limitPrice": 100.0, "qty": 10})
	passive.apply_cash_adjustment(-99900.0, "Regression fixture")
	var passive_book: SmaOrderBook = passive.state["companies"]["APLA"]["book"]
	passive_book.set_market_maker(95.0, 120.0, 20.0, 1)
	var active_sell := passive.submit_order({"ticker": "APLA", "side": "sell", "type": "market",
		"qty": 10, "owner": "sim:test"})
	eq(passive_buy["order"]["reason"], "insufficientMargin", "passive buy is revalidated at execution")
	eq(passive_buy["order"]["filledQty"], 0, "underfunded counterparty gets no fill")
	approx(active_sell["order"]["avgPrice"], 95.0, 0.001, "sell continues at the valid maker bid")
	eq(passive_book.mm_bids[0]["size"], 10, "only the valid quote is consumed")
	eq(passive.state["account"]["trades"].size(), 0, "passive rejection has no player ledger entry")

	describe("exchange-partial-rejection-preserves-second-level")
	var partial := SmaExchange.new("partial-liquidity", 100.0)
	var partial_book: SmaOrderBook = partial.state["companies"]["APLA"]["book"]
	partial_book.mm_asks = [{"price": 90.0, "size": 1}, {"price": 150.0, "size": 5}]
	var partial_buy := partial.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 2})
	eq(partial_buy["order"]["filledQty"], 1, "the affordable first level settles")
	eq(partial_buy["order"]["reason"], "insufficientMargin", "the more expensive level is rejected")
	eq(partial_book.mm_asks[0]["size"], 0, "the first ask is depleted by its actual fill")
	eq(partial_book.mm_asks[1]["size"], 5, "the rejected ask remains available")

	describe("exchange-fill-events")
	var event_exchange := SmaExchange.new("fill-events", 100000.0)
	event_exchange.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 10})
	event_exchange.clear_player_fills()
	var stop_price := float(event_exchange.quote("APLA")["last"]) + 1.0
	var stop := event_exchange.submit_order({
		"ticker": "APLA", "side": "sell", "action": "closeLong",
		"type": "stop", "qty": 10, "stopPrice": stop_price,
	})
	check(bool(stop["ok"]), "stop order accepted")
	event_exchange.advance_second()
	check(event_exchange.last_player_fills.size() >= 1,
		"player fills survive simulated-trader activity")
	var stop_filled := false
	for fill in event_exchange.last_player_fills:
		if String(fill.get("ticker", "")) == "APLA" and String(fill.get("action", "")) == "closeLong":
			stop_filled = true
			eq(fill.get("exitTrigger"), "stop", "triggered order carries the stop reason into the player ledger")
	check(stop_filled, "stop order filled during the simulated second")

	describe("exchange-oco")
	var oco_exchange := SmaExchange.new("oco", 100000.0)
	oco_exchange.submit_order({"ticker": "VISO", "side": "buy", "type": "market", "qty": 10})
	var oco_reference := float(oco_exchange.quote("VISO")["last"])
	var oco := oco_exchange.submit_oco({
		"ticker": "VISO", "action": "closeLong", "qty": 10,
		"takeProfitPrice": oco_reference * 1.2, "stopPrice": oco_reference * 0.8,
	})
	check(bool(oco["ok"]), "OCO pair accepted")
	eq(oco["orders"].size(), 2, "OCO creates two legs")
	eq(oco_exchange.open_order_rows("player").size(), 2, "both OCO legs are working")
	var first_id := String(oco["orders"][0]["id"])
	oco_exchange.cancel_order(first_id)
	eq(oco_exchange.open_order_rows("player").size(), 0, "cancelling one leg cancels the sibling")
	var test_book: SmaOrderBook = oco_exchange.state["companies"]["VISO"]["book"]
	var take_profit := oco_reference * 1.2
	test_book.mm_bids = [{"price": take_profit + 1.0, "size": 2}]
	var partial_oco := oco_exchange.submit_oco({"ticker": "VISO", "qty": 10,
		"takeProfitPrice": take_profit, "stopPrice": oco_reference * 1.1})
	check(partial_oco.get("ok", false), "OCO can start with a partial take-profit fill")
	var partial_orders: Array = partial_oco.get("orders", [])
	if partial_orders.size() == 2:
		eq(partial_orders[0]["remaining"], 8, "remaining take-profit covers eight shares")
		eq(partial_orders[1]["qty"], 8, "stop excludes shares already closed by take-profit")
		oco_exchange.state["companies"]["VISO"]["last"] = oco_reference
		test_book.mm_bids = [{"price": oco_reference * 0.98, "size": 3}]
		oco_exchange._process_conditional_orders()
		eq(partial_orders[1]["filledQty"], 3, "triggered stop executes part of the order")
		check(oco_exchange.is_live_order(partial_orders[1]), "rest of triggered OCO stop stays active")
		eq(partial_orders[0]["status"], "cancelled", "trigger cancels the take-profit")
		oco_exchange.state["companies"]["VISO"]["last"] = take_profit + 1.0
		test_book.mm_bids = [{"price": oco_reference * 0.99, "size": 5}]
		oco_exchange._process_conditional_orders()
		eq(partial_orders[1]["filledQty"], 8, "stop retries residual once liquidity returns")
		eq(oco_exchange.open_order_rows("player").size(), 0, "OCO leaves no live order after all shares exit")
	else:
		check(false, "partially executed OCO assigns two legs")

	describe("exchange-queued-opposite-sides")
	var queued := SmaExchange.new("queued-opposite", 100000.0)
	var queued_book: SmaOrderBook = queued.state["companies"]["APLA"]["book"]
	var long_entry := queued.submit_order({"ticker": "APLA", "side": "buy", "type": "limit",
		"limitPrice": 100.0, "qty": 10})
	var short_entry := queued.submit_order({"ticker": "APLA", "side": "short", "type": "limit",
		"limitPrice": 200.0, "qty": 10})
	check(long_entry.get("ok", false) and short_entry.get("ok", false), "both entry orders can wait while flat")
	queued_book.set_market_maker(98.0, 99.0, 20, 1)
	queued._resting_dirty["APLA"] = true
	queued._execute_resting()
	eq(long_entry["order"]["filledQty"], 10, "crossing long entry fills")
	eq(short_entry["order"]["status"], "cancelled", "long fill cancels the opposite short entry")
	queued_book.set_market_maker(201.0, 202.0, 20, 1)
	queued._resting_dirty["APLA"] = true
	queued._execute_resting()
	check(not queued.state["account"]["shorts"].has("APLA"), "later price move cannot open an opposite position")

	describe("exchange-self-match")
	var own := SmaExchange.new("self-match", 100000.0)
	own.submit_order({"ticker": "APLA", "side": "buy", "qty": 5})
	own.submit_oco({"ticker": "APLA", "qty": 5, "takeProfitPrice": 300.0, "stopPrice": 50.0})
	var own_book: SmaOrderBook = own.state["companies"]["APLA"]["book"]
	own_book.mm_asks = []
	var own_order := own.submit_order({"ticker": "APLA", "side": "buy", "qty": 5})
	eq(own_order.get("error"), "order.noLiquidity", "resting player order is not executable liquidity")
	eq(own.open_order_rows("player").size(), 2, "self-match rejection leaves protection intact")
	eq(own.state["account"]["trades"].size(), 1, "self-match rejection records no execution")

	describe("exchange-pending-order-reload")
	var pending := SmaExchange.new("pending-reload", 100000.0)
	pending.submit_order({"ticker": "APLA", "side": "buy", "qty": 5})
	var pending_last := float(pending.quote("APLA")["last"])
	pending.submit_order({"ticker": "APLA", "side": "buy", "type": "limit",
		"limitPrice": pending_last * 0.6, "qty": 3, "pending": true})
	pending.submit_order({"ticker": "APLA", "side": "sell", "type": "stop",
		"stopPrice": pending_last * 1.1, "qty": 5, "pending": true})
	var reloaded := SmaExchange.from_dict(JSON.parse_string(JSON.stringify(pending.to_dict())))
	check(reloaded != null, "pending orders are compatible with save version 1")
	if reloaded != null:
		var pending_book: SmaOrderBook = reloaded.state["companies"]["APLA"]["book"]
		eq(pending_book.resting.size(), 0, "pending limit is not live before activation")
		reloaded._activate_pending()
		eq(pending_book.resting.size(), 1, "activation inserts the limit once")
		reloaded._process_conditional_orders()
		check(not reloaded.state["account"]["positions"].has("APLA"), "activated pending stop executes")

	describe("exchange-determinism")
	var left := SmaExchange.new("repeatable", 100000.0)
	var right := SmaExchange.new("repeatable", 100000.0)
	left.advance_seconds(30)
	right.advance_seconds(30)
	for ticker in left.state["companies"].keys():
		approx(float(left.quote(ticker)["last"]), float(right.quote(ticker)["last"]), 0.0,
			"same seed quote %s" % ticker)
	approx(left.equity(), right.equity(), 0.0, "same seed equity")

	describe("exchange-fast-forward-parity")
	var ff_full := SmaExchange.new("ff-parity", 100000.0)
	var ff_fast := SmaExchange.new("ff-parity", 100000.0)
	for _i in 120:
		ff_full.advance_second(true)
		ff_fast.advance_second(false)
	for ticker in ff_full.state["companies"].keys():
		approx(float(ff_full.quote(ticker)["last"]), float(ff_fast.quote(ticker)["last"]), 0.0,
			"fast-forward price parity %s" % ticker)
	approx(ff_full.equity(), ff_fast.equity(), 0.0, "fast-forward equity parity")
	eq(str(ff_full.state["rngState"]), str(ff_fast.state["rngState"]),
		"fast-forward RNG state parity")

	describe("exchange-save-roundtrip")
	var restored := SmaExchange.from_dict(exchange.to_dict())
	check(restored != null, "save payload restores")
	approx(restored.equity(), exchange.equity(), 0.001, "equity survives restore")
	eq(int(restored.state["account"]["positions"]["APLA"]["qty"]), 5, "position survives restore")
	eq(str(restored.state["rngState"]), str(exchange.state["rngState"]), "rng state survives restore")
	restored.advance_seconds(10)
	exchange.advance_seconds(10)
	approx(float(restored.quote("APLA")["last"]), float(exchange.quote("APLA")["last"]), 0.0,
		"restored market continues identically")

	describe("exchange-session-rollover")
	var clock_exchange := SmaExchange.new("rollover", 100000.0)
	clock_exchange.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 5})
	clock_exchange.advance_seconds(60)
	check(clock_exchange.get_candles("APLA", "1m").size() > 0, "intraday candle recorded")
	clock_exchange.state["second"] = SmaExchange.SESSION_SECONDS - 1
	clock_exchange.advance_second()
	eq(int(clock_exchange.state["dayIndex"]), 1, "session close advances the day")
	eq(int(clock_exchange.state["second"]), 0, "clock resets to the open")
	var daily := clock_exchange.get_candles("APLA", "1D")
	ge(float(daily.size()), 1.0, "daily candle finalised")
	approx(float(clock_exchange.state["companies"]["APLA"]["prevClose"]),
		float(clock_exchange.state["companies"]["APLA"]["last"]), 0.0001,
		"previous close resets to the last price")
	var next_session := clock_exchange.get_candles("APLA", "1m")
	eq(next_session.size(), 1, "new session starts with one candle")
	eq(next_session[0]["time"], "09:30", "next session restarts the minute chart")
	_check_live_minutes()
	_check_opening_daily_preview()
	_check_intraday_quotes()

	describe("exchange-margin")
	var snapshot := SmaMargin.margin_snapshot(clock_exchange.state)
	check(is_finite(float(snapshot["equity"])), "margin equity finite")
	check(is_finite(float(snapshot["maintenanceExcess"])), "maintenance excess finite")
	ge(float(snapshot["buyingPower"]), 0.0, "buying power non-negative")
	eq(snapshot["status"], "ok", "healthy account is not in a margin call")
	var easy_fee := SmaMargin.borrow_fee_rate(SmaCompanyCatalog.get_company("APLA"))
	var hard_fee := SmaMargin.borrow_fee_rate(SmaCompanyCatalog.get_company("CONB"))
	le(easy_fee, 0.01, "mega-cap blue chip has easy-to-borrow short fee")
	ge(hard_fee, 0.25, "volatile speculative stock has hard-to-borrow short fee")
	check(hard_fee > easy_fee * 20.0, "hard-to-borrow rate is vastly higher than blue-chip rate")

	describe("exchange-liquidity-stress")
	var stress_ex := SmaExchange.new("stress-spread-test", 100000.0)
	var calm_q := stress_ex.quote("NVDO")
	var calm_spread := float(calm_q["ask"]) - float(calm_q["bid"])
	var nvdo_cs: Dictionary = stress_ex.state["companies"]["NVDO"]
	nvdo_cs["last"] = float(nvdo_cs["prevClose"]) * 0.91
	nvdo_cs["fairValue"] = nvdo_cs["last"]
	stress_ex.refresh_liquidity("NVDO")
	stress_ex.state["quotes"].erase("NVDO")
	var panic_q := stress_ex.quote("NVDO")
	var panic_spread := float(panic_q["ask"]) - float(panic_q["bid"])
	check(panic_spread > calm_spread * 2.0,
		"9% crash widens market-maker bid-ask spread significantly")
	ge(float(panic_q["spreadMult"]), 2.2, "quote exposes liquidity stress multiplier")

	describe("exchange-dividends")
	var dividend_exchange := SmaExchange.new("dividend-test", 100000.0)
	dividend_exchange.state["account"]["positions"]["APLA"] = {
		"qty": 100, "avgCost": 100.0,
	}
	dividend_exchange.state["dayIndex"] = SmaCalendar.QUARTER_DAYS - 1
	dividend_exchange.state["second"] = SmaExchange.SESSION_SECONDS - 1
	dividend_exchange.advance_second()
	var dividend_rows: Array = dividend_exchange.state["account"].get("dividends", [])
	eq(dividend_rows.size(), 1, "quarterly dividend paid")
	if not dividend_rows.is_empty():
		check(float(dividend_rows[0]["amount"]) > 0.0, "dividend amount is positive")
		eq(String(dividend_rows[0]["ticker"]), "APLA", "dividend attributed to the holding")


func _check_order_repricing() -> void:
	describe("exchange-order-repricing")
	var exchange := SmaExchange.new("modify-order", 100000.0)
	var company: Dictionary = exchange.state["companies"]["APLA"]
	var book: SmaOrderBook = company["book"]
	book.set_market_maker(98.0, 99.0, 2, 1)
	var placed := exchange.submit_order({
		"ticker": "APLA", "side": "buy", "type": "limit", "qty": 5, "limitPrice": 95.0,
	})
	var order: Dictionary = placed["order"]
	var order_id: String = order["id"]
	check(exchange.modify_order_price(order_id, 97.0).get("ok", false), "passive order can be amended")
	eq(book.resting[0]["price"], 97.0, "amended price is reflected in exchange depth")
	eq(exchange.modify_order_price(order_id, 1000000.0).get("error"),
		"order.insufficientMargin", "unaffordable amendment is rejected")
	eq(order["limitPrice"], 97.0, "rejection leaves the original limit in place")
	company["haltedUntilDay"] = 0
	check(not exchange.modify_order_price(order_id, 100.0).get("ok", false),
		"a halted instrument cannot be repriced")
	company["haltedUntilDay"] = null
	check(exchange.modify_order_price(order_id, 100.0).get("ok", false), "crossing amendment is accepted")
	eq(order["filledQty"], 2, "crossing amendment immediately fills available depth")
	eq(order["avgPrice"], 99.0, "amended order still trades at the executable price")
	eq(book.resting.size(), 1, "amendment retains exactly one working remainder")
	eq(book.resting[0]["remaining"], 3, "only the unfilled quantity remains")
	exchange.cancel_order(order_id)
	var exits := exchange.submit_oco({"ticker": "APLA", "qty": 2,
		"takeProfitPrice": 110.0, "stopPrice": 90.0})
	var stop: Dictionary = exits["orders"][1]
	eq(exchange.modify_order_price(stop["id"], 112.0).get("error"), "order.oco",
		"amendments cannot invert OCO legs")
	check(exchange.modify_order_price(stop["id"], 92.0).get("ok", false), "OCO stop can be moved")
	eq(stop["stopPrice"], 92.0, "amended stop is persisted in the order")
	stop["triggeredAt"] = {"day": 0, "second": 1, "price": 91.0}
	check(not exchange.modify_order_price(stop["id"], 93.0).get("ok", false),
		"a stop that has already triggered cannot be moved")


func _check_live_minutes() -> void:
	describe("live-one-minute-chart")
	var series := SmaMinuteSeries.create()
	var date := SmaCalendar.iso_date(0)
	var bars := SmaMinuteSeries.candles(series, "1m", date, 0, 100.0)
	eq(bars.size(), 1, "opening price is available before the first trade")
	check(bars[0]["partial"] and bars[0]["c"] == 100.0 and bars[0]["v"] == 0,
		"first candle starts flat with zero volume")
	SmaMinuteSeries.apply_trade(series, {"date": date, "second": 4, "price": 104.0, "qty": 5})
	SmaMinuteSeries.apply_trade(series, {"date": date, "second": 59, "price": 98.0, "qty": 2})
	bars = SmaMinuteSeries.candles(series, "1m", date, 59, 100.0)
	eq(bars.size(), 1, "elapsed seconds update the same candle")
	check(bars[0]["o"] == 104.0 and bars[0]["h"] == 104.0 and bars[0]["l"] == 98.0
		and bars[0]["c"] == 98.0 and bars[0]["v"] == 7, "minute OHLCV derives from real simulated fills")
	bars = SmaMinuteSeries.candles(series, "1m", date, 60, 100.0)
	eq(bars.size(), 2, "minute boundary creates exactly one new candle without a fill")
	check(not bars[0]["partial"] and bars[1]["partial"] and bars[1]["time"] == "09:31"
		and bars[1]["c"] == 98.0 and bars[1]["v"] == 0, "only the newest candle remains open")
	var previous: Dictionary = bars[0]
	SmaMinuteSeries.apply_trade(series, {"date": date, "second": 65, "price": 101.0, "qty": 3})
	bars = SmaMinuteSeries.candles(series, "1m", date, 65, 100.0)
	eq(bars[0], previous, "a new-minute trade leaves the previous candle intact")
	check(bars[1]["c"] == 101.0 and bars[1]["v"] == 3, "trade updates only its own minute")
	bars = SmaMinuteSeries.candles(series, "1m", date, 180, 100.0)
	check(bars.size() == 4 and bars[2]["time"] == "09:32" and bars[2]["v"] == 0
		and not bars[2]["partial"] and bars[3]["partial"], "quiet minutes follow the clock without fake volume")


func _check_opening_daily_preview() -> void:
	describe("opening-price-preview")
	var market := SmaExchange.new("opening-daily-preview")
	var ticker := "APLA"
	var company: Dictionary = market.state["companies"][ticker]
	var series: Dictionary = company["series"]
	var yesterday: Array = series["daily"].duplicate(true)
	market.apply_market_catalyst({
		"ticker": ticker, "headline": "test", "moves": [{"ticker": ticker, "pct": 3.0}],
	})
	check(company["last"] != company["prevClose"], "catalyst gaps the opening quote")
	var date := SmaCalendar.iso_date(0)
	var snapshot := market.quote(ticker)
	var quote := float(snapshot["last"])
	approx(float(snapshot["changePct"]), 3.0, 0.001, "opening quote uses the last historical close")
	for timeframe in ["1D", "1W", "1M"]:
		var bar: Dictionary = market.get_candles(ticker, timeframe).back()
		eq(bar["end"], date, "%s includes the new session at 09:30" % timeframe)
		check(bar["partial"], "%s marks the current period partial" % timeframe)
		approx(SmaFormat.round_to(float(bar["c"]), 2), quote, 0.001, "%s close matches the opening quote" % timeframe)
	var preview: Dictionary = market.get_candles(ticker, "1D").back()
	check(preview["v"] == 0 and preview["trades"] == 0 and preview["o"] == preview["c"]
		and preview["h"] == preview["l"], "preview is flat and carries no simulated fills")
	eq(series["daily"], yesterday, "reading a preview leaves the completed history untouched")
	var legacy_save := market.to_dict()
	legacy_save["companies"][ticker]["prevClose"] = yesterday[-2]["c"]
	var restored := SmaExchange.from_dict(legacy_save)
	check(restored != null, "legacy opening save restores")
	if restored != null:
		approx(float(restored.quote(ticker)["changePct"]), 3.0, 0.001,
			"legacy opening save uses the last historical close")
	SmaMinuteSeries.apply_trade(series, {"date": date, "second": 1, "price": quote + 1.0, "qty": 7})
	var live: Array = market.get_candles(ticker, "1D")
	eq(live.size(), yesterday.size() + 1, "first trade replaces the preview in the same session")
	check(live.back()["v"] == 7 and live.back()["c"] == quote + 1.0,
		"live daily candle uses the actual trade price and volume")


func _check_intraday_quotes() -> void:
	describe("per-second-reference-price")
	var market := SmaExchange.new("live-quote-regression")
	var previous := float(market.get_candles("APLA").back()["c"])
	var first_closed: Dictionary = {}
	for second in range(1, 62):
		market.advance_second()
		var bars := market.get_candles("APLA")
		var live: Dictionary = bars.back()
		check(live["partial"] and float(live["c"]) != previous,
			"the active candle changes on simulated second %d" % second)
		previous = float(live["c"])
		if second == 60:
			first_closed = bars[0].duplicate()
			check(not first_closed["partial"] and live["o"] == live["c"]
				and live["h"] == live["l"], "the new minute starts with a single price")
		if second == 61:
			eq(bars[0], first_closed, "closed candle is frozen while the new candle moves")
			check(live["o"] != live["c"], "the new candle grows from its first price")
	var displayed_volume := 0
	for bar in market.get_candles("APLA"):
		displayed_volume += int(bar["v"])
	eq(displayed_volume, market.quote("APLA")["volume"], "reference ticks do not create volume")
	var restored := SmaExchange.from_dict(JSON.parse_string(JSON.stringify(market.to_dict())))
	check(restored != null, "a save with an active reference candle restores")
	if restored != null:
		market.advance_second()
		restored.advance_second()
		eq(restored.get_candles("APLA"), market.get_candles("APLA"),
			"the price and wick continue identically after save and load")
	var legacy := SmaMinuteSeries.create()
	var date := SmaCalendar.iso_date(0)
	SmaMinuteSeries.apply_trade(legacy, {"date": date, "second": 60, "price": 98.0, "qty": 2})
	SmaMinuteSeries.apply_trade(legacy, {"date": date, "second": 60, "price": 102.0, "qty": 3})
	SmaMinuteSeries.apply_quote(legacy, date, 60, 101.0, 100.0)
	var next: Dictionary = SmaMinuteSeries.candles(legacy, "1m", date, 60, 100.0).back()
	check(next["o"] == next["c"] and next["h"] == next["l"] and next["v"] == 5,
		"the first quote at a minute boundary starts flat even if trades arrived first")

	describe("empty-book-null-quote-safety")
	var empty_ex := SmaExchange.new("null-quote-check", 100000.0, 1.0)
	var apla_cs: Dictionary = empty_ex.state["companies"]["APLA"]
	var ref_last := float(apla_cs["last"])
	empty_ex.state["quotes"]["APLA"] = {"last": ref_last, "bid": null, "ask": null}
	var null_rng := SmaRng.new("force-limit-branch")
	for side_flag in [1.05, 0.95]:
		apla_cs["ema"] = ref_last * side_flag
		for _i in 30:
			var sim_order: Variant = empty_ex._choose_simulated_order("APLA", null_rng)
			if sim_order is Dictionary and sim_order.get("type") == "limit":
				check(is_finite(float(sim_order["limitPrice"])) and float(sim_order["limitPrice"]) > 0.0,
					"simulated limit order survives null bid/ask quotes")
				break
	approx(SmaOffice.execution_price({"last": 125.0, "bid": null, "ask": null}, true, 10.0),
		125.0, 0.001, "execution_price buy falls back to last when ask is null")


func _check_intraday_structure() -> void:
	describe("opening preview intraday activity")
	var exchange := SmaExchange.new("wp5-intraday")
	for phase in [[0, 1.45, 1.30], [1799, 1.45, 1.30], [1800, 1.0, 1.0],
			[7199, 1.0, 1.0], [7200, 0.75, 0.75], [16199, 0.75, 0.75],
			[16200, 1.0, 1.0], [21599, 1.0, 1.0], [21600, 1.30, 1.25], [23399, 1.30, 1.25]]:
		exchange.state["second"] = phase[0]
		eq(exchange.intraday_activity(), Vector2.ONE, "legacy second %d remains flat" % phase[0])
		exchange.state["openingPreview"] = true
		eq(exchange.intraday_activity(), Vector2(phase[1], phase[2]), "activity at second %d" % phase[0])
		exchange.state["openingPreview"] = false
	exchange.state["openingPreview"] = true
	var noise := SmaRng.new("wp5-factor").normal() * 0.0009
	for phase in [[90, 1.45, 1.30], [12000, 0.75, 0.75], [22500, 1.30, 1.25]]:
		exchange.state["second"] = phase[0]
		exchange.state["marketFactor"] = 0.0
		exchange._update_factors(SmaRng.new("wp5-factor"))
		approx(float(exchange.state["marketFactor"]) / noise, phase[1], 0.000001,
			"factor simulation uses the phase's volatility")
		var rng := SmaRng.new("wp5-participants")
		var participants := 0
		for index in 2048:
			participants += exchange._simulated_participant_count(rng)
		approx(float(participants) / 2048.0, 3.5 * float(phase[2]), 0.07,
			"participant simulation uses the phase's expected trading activity")

	describe("opening preview hot-sector breakout")
	var hot: Array = SmaMarketThemes.active(0, "wp5-intraday")["hot"]
	var hot_ticker := ""
	var other_ticker := ""
	for ticker: String in exchange.state["companies"]:
		var stock: Dictionary = exchange.state["companies"][ticker]
		if stock["isEtf"]:
			continue
		if stock["company"]["sector"] in hot:
			hot_ticker = ticker
		else:
			other_ticker = ticker
		if not hot_ticker.is_empty() and not other_ticker.is_empty():
			break
	var hot_stock: Dictionary = exchange.state["companies"][hot_ticker]
	var other_stock: Dictionary = exchange.state["companies"][other_ticker]
	var price := float(hot_stock["last"])
	exchange.state["second"] = 360
	exchange._record_trade(hot_ticker, price, 500)
	exchange.state["second"] = 590
	exchange._record_trade(hot_ticker, price * 1.005, 600)
	exchange.state["second"] = 600
	eq(hot_stock["breakoutSecond"], 590, "a traded new high marks the breakout")
	check(exchange._has_hot_breakout(hot_stock), "new high with relative volume confirms a hot breakout")
	var restored := SmaExchange.from_dict(exchange.to_dict().duplicate(true))
	check(restored._has_hot_breakout(restored.state["companies"][hot_ticker]),
		"an intraday reload retains the recent high and trade bars")
	for key in ["last", "ema", "high", "breakoutSecond", "volume", "series"]:
		other_stock[key] = hot_stock[key]
	check(not exchange._has_hot_breakout(other_stock), "the same breakout outside a hot sector is ignored")
	hot_stock["series"]["current"]["v"] = 140
	hot_stock["volume"] = 640
	check(not exchange._has_hot_breakout(hot_stock), "an unconfirmed high with light volume is ignored")
	hot_stock["series"]["current"]["v"] = 600
	hot_stock["volume"] = 1100
	hot_stock["breakoutSecond"] = 480
	check(not exchange._has_hot_breakout(hot_stock), "a stale high below the EMA trigger is ignored")
	hot_stock["ema"] = price / 1.02
	check(exchange._has_hot_breakout(hot_stock), "strong relative volume can confirm an EMA breakout")
	hot_stock["fairValue"] = hot_stock["last"]
	var hot_limits := 0
	var legacy_limits := 0
	for index in 256:
		var seed := "wp5-order-%d" % index
		exchange.state["openingPreview"] = true
		var hot_order: Variant = exchange._choose_simulated_order(hot_ticker, SmaRng.new(seed))
		if hot_order is Dictionary and hot_order.get("trader") == "momentum":
			check(hot_order["side"] == "buy" and hot_order["type"] == "limit", "momentum follows with a buy limit")
			hot_limits += 1
		exchange.state["openingPreview"] = false
		var old_order: Variant = exchange._choose_simulated_order(hot_ticker, SmaRng.new(seed))
		if old_order is Dictionary and old_order["side"] == "buy" and old_order["type"] == "limit":
			legacy_limits += 1
	check(hot_limits > legacy_limits and hot_limits < 128, "hot breakout adds a bounded share of trend orders")
	check(not exchange._has_hot_breakout(hot_stock), "legacy mode never enables breakout feedback")
	approx(SmaOffice.execution_price({"last": 125.0, "bid": null, "ask": null}, false, 10.0),
		125.0, 0.001, "execution_price sell falls back to last when bid is null")


func _check_market_prints() -> void:
	describe("exchange time and sales")
	var exchange := SmaExchange.new("time-and-sales", 100000.0)
	var book: SmaOrderBook = exchange.state["companies"]["APLA"]["book"]
	book.set_market_maker(98.0, 100.0, 1000.0, 5)
	var buy := exchange.submit_order({"ticker": "APLA", "side": "buy", "type": "market", "qty": 2})
	check(buy.get("ok", false), "small active player buy fills")
	exchange.submit_order({"ticker": "MSFY", "side": "buy", "type": "market", "qty": 1, "owner": "sim:test"})
	book.set_market_maker(98.0, 100.0, 1000.0, 5)
	var resting := exchange.submit_order({"ticker": "APLA", "side": "buy", "type": "limit",
		"qty": 520, "limitPrice": 99.0})
	check(resting.get("ok", false), "player limit is available for a passive fill")
	var sell := exchange.submit_order({"ticker": "APLA", "side": "sell", "type": "market",
		"qty": 520, "owner": "sim:test"})
	check(sell.get("ok", false), "simulated seller fills the passive player order")
	var prints := exchange.recent_prints("apla")
	eq(prints.size(), 2, "tape only includes the selected ticker")
	eq(prints[0]["aggressor"], "sell", "passive bid does not invert aggressor direction")
	eq(prints[1]["aggressor"], "buy", "market buy is tagged active buy")
	check(prints[0]["isPlayer"] and prints[1]["isPlayer"], "both passive and active player fills are credited")
	check(prints[0]["isBlock"] and not prints[1]["isBlock"], "block threshold detects large fills only")
	eq(prints[0]["qty"], 520, "latest fill is first")
	eq(exchange.recent_prints("APLA", 1).size(), 1, "explicit tape limit")
	eq(exchange.recent_prints("APLA", 0).size(), 0, "zero limit")
	var imbalance := exchange.order_book_imbalance("APLA")
	var snapshot := exchange.get_book("APLA", 5)
	var bid_sum := 0
	for level in snapshot["bids"]:
		bid_sum += int(level["size"])
	var ask_sum := 0
	for level in snapshot["asks"]:
		ask_sum += int(level["size"])
	eq(imbalance["bidVol"], bid_sum, "OBI adds first five bid levels")
	eq(imbalance["askVol"], ask_sum, "OBI adds first five ask levels")
	approx(imbalance["ratio"], float(bid_sum) / (bid_sum + ask_sum), 0.000001, "OBI ratio")
	eq(exchange.order_book_imbalance("UNKNOWN")["ratio"], 0.0, "an empty ladder has zero imbalance")
	var packed := exchange.to_dict(true)
	var legacy_rows: Array = exchange.state["trades"].duplicate(true)
	for trade: Dictionary in legacy_rows:
		for field in ["aggressor", "isBlock", "passivePlayer"]:
			trade.erase(field)
	check(JSON.stringify(packed["trades"]).length() <= JSON.stringify(legacy_rows).length(),
		"exchange tape flags fit within the old serialized tape size")
	var restored := SmaExchange.from_dict(JSON.parse_string(JSON.stringify(packed)))
	check(restored != null, "packed version-one tape reloads")
	if restored == null:
		return
	var restored_prints := restored.recent_prints("APLA")
	eq(restored_prints.size(), prints.size(), "packed tape retains the number of fills")
	if restored_prints.size() != prints.size():
		return
	for index in prints.size():
		for field in ["time", "date", "aggressor", "isBlock", "isPlayer"]:
			eq(restored_prints[index].get(field), prints[index][field], "compact tape restores " + field)
		eq(int(restored_prints[index].get("qty", -1)), int(prints[index]["qty"]), "compact tape restores quantity")
	packed["trades"] = legacy_rows
	var legacy := SmaExchange.from_dict(packed)
	check(legacy != null and legacy.recent_prints("APLA")[0]["aggressor"] == "",
		"version-one saves without direction retain the print without guessing")
