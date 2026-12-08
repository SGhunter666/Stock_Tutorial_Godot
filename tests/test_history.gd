extends "res://tests/test_base.gd"


func run() -> void:
	describe("history-catalog")
	var service := SmaHistoryService.new()
	eq(service.scenarios().size(), 8, "eight historical scenarios")
	eq(service.scenario("2008-crisis").get("events", []).size(), 12, "2008 has curated events")
	for new_id in ["1987-crash", "1997-asia", "2000-dotcom", "2023-banks"]:
		eq(service.scenario(new_id).get("events", []).size(), 10, "%s has 10 curated crisis events" % new_id)

	describe("history-dataset")
	var endpoints := {
		"2008-crisis": [12, 504, 25.82, 16.29],
		"2015-long": [75, 2975, 19.76, 272.68],
		"2020-covid": [115, 253, 23.76, 31.85],
		"2022-hikes": [115, 251, 20.14, 11.93],
		"1987-crash": [24, 252, 30.26, 27.71],
		"1997-asia": [30, 378, 23.74, 23.31],
		"2000-dotcom": [36, 500, 21.43, 8.16],
		"2023-banks": [40, 250, 28.9, 67.74],
	}
	for entry in service.scenarios():
		var id: String = entry["id"]
		var expected: Array = endpoints[id]
		var dataset_for_test := service.load_dataset(id)
		var tickers: Array = dataset_for_test.get("tickers", [])
		eq(tickers.size(), expected[0] + 1, "%s contains the issuer universe plus its benchmark" % id)
		eq(SmaHistoryService.bar_count(dataset_for_test), expected[1], "%s retains its bar count" % id)
		eq(entry["benchmark"], "SMA-MKT", "%s catalog uses the fictional benchmark" % id)
		eq(dataset_for_test.get("benchmark"), entry["benchmark"], "%s benchmark matches the catalog" % id)
		eq(dataset_for_test.get("source"), entry["source"], "%s dataset provenance matches the catalog" % id)
		check(String(entry["source"]).begins_with("Synthetic"), "%s source is synthetic" % id)
		check(not SmaHistoryService.bars_for(dataset_for_test, "SMA-MKT").is_empty(), "%s benchmark is present" % id)
		var scenario_bars := SmaHistoryService.bars_for(dataset_for_test, "F001")
		check(not scenario_bars.is_empty(), "%s has the reference issuer" % id)
		if not scenario_bars.is_empty():
			approx(float(scenario_bars.front()[1]), expected[2], 0.0, "%s deterministic first open" % id)
			approx(float(scenario_bars.back()[4]), expected[3], 0.0, "%s deterministic last close" % id)
		var symbols := {}
		for row: Dictionary in tickers:
			var ticker := String(row["symbol"])
			check(not symbols.has(ticker) and (ticker == "SMA-MKT" or
				(ticker.begins_with("F") and ticker.length() == 4 and ticker.substr(1).is_valid_int())),
				"%s only contains unique synthetic symbols: %s" % [id, ticker])
			symbols[ticker] = true
			var valid: bool = row["bars"].size() == expected[1]
			var previous_date := ""
			for candle: Array in row["bars"]:
				valid = valid and candle[0] > previous_date and candle[3] > 0 and candle[5] > 0 \
					and candle[3] <= minf(candle[1], candle[4]) and candle[2] >= maxf(candle[1], candle[4])
				previous_date = candle[0]
			check(valid, "%s %s has ordered, positive and valid OHLCV bars" % [id, ticker])
	var dataset := service.load_dataset("2008-crisis")
	check(not dataset.is_empty(), "2008 dataset loads")
	var symbol := String(dataset["tickers"][0]["symbol"])
	var bars := SmaHistoryService.bars_for(dataset, symbol)
	var bar: Array = bars[0]
	eq(String(bar[0]), "2007-07-02", "first trading date")

	describe("history-intraday")
	var path := SmaHistoryService.intraday_path(bar, symbol)
	eq(path.size(), 8, "eight ticks per day")
	approx(float(path[0]), float(bar[1]), 0.0001, "tick 0 is the open")
	approx(float(path[7]), float(bar[4]), 0.0001, "last tick is the close")
	check(float(path[2]) >= float(bar[3]) and float(path[2]) <= float(bar[2]), "tick 2 stays in range")
	check(float(path[5]) >= float(bar[3]) and float(path[5]) <= float(bar[2]), "tick 5 stays in range")
	for price in path:
		check(float(price) >= float(bar[3]) and float(price) <= float(bar[2]), "path respects daily range")
	var path_again := SmaHistoryService.intraday_path(bar, symbol)
	for index in 8:
		approx(float(path[index]), float(path_again[index]), 0.0, "intraday path is deterministic")

	describe("history-quotes")
	var first_quote := SmaHistoryService.quote_at_tick(dataset, symbol, 0, 0)
	approx(float(first_quote["last"]), float(bar[1]), 0.0001, "tick quote starts at the open")
	var last_quote := SmaHistoryService.quote_at_tick(dataset, symbol, 0, 7)
	approx(float(last_quote["last"]), float(bar[4]), 0.0001, "tick quote ends at the close")
	check(float(last_quote["volume"]) <= float(bar[5]), "intraday volume never exceeds daily volume")

	describe("history-run")
	var run := service.create_run("2008-crisis")
	eq(int(run["dayIndex"]), 20, "run starts after warm-up")
	eq(int(run["startIndex"]), 20, "benchmark starts at the warm-up index")
	approx(float(run["account"]["cash"]), 10000.0, 0.001, "history account starts at 10k")
	var buy := service.trade("2008-crisis", dataset, {"symbol": symbol, "side": "buy", "qty": 10, "tick": 0})
	check(bool(buy.get("ok", false)), "history buy accepted")
	var account: Dictionary = service.run("2008-crisis")["account"]
	eq(int(account["positions"][symbol]["qty"]), 10, "history position recorded")
	check(float(account["cash"]) < 10000.0, "history cash reduced")
	var sell := service.trade("2008-crisis", dataset, {"symbol": symbol, "side": "sell", "qty": 4, "tick": 0})
	check(bool(sell.get("ok", false)), "history sell accepted")
	eq(int(service.run("2008-crisis")["account"]["positions"][symbol]["qty"]), 6, "history position reduced")

	describe("history-advance")
	var before_day := int(service.run("2008-crisis")["dayIndex"])
	var day_closed := false
	for tick in 8:
		var result := service.advance_tick("2008-crisis", dataset)
		day_closed = bool(result["dayClosed"])
	eq(day_closed, true, "eighth tick closes the day")
	eq(int(service.run("2008-crisis")["dayIndex"]), before_day + 1, "day advances")
	eq(int(service.run("2008-crisis")["tick"]), 0, "tick resets")

	describe("history-candles")
	var quotes := SmaHistoryService.quote_at_tick(dataset, symbol,
		int(service.run("2008-crisis")["dayIndex"]), 0)
	var daily := SmaHistoryService.history_candles(dataset, symbol,
		int(service.run("2008-crisis")["dayIndex"]), 0, "1d", float(quotes["last"]))
	check(daily["candles"].size() >= 20, "daily candles include warm-up history")
	var last_daily: Dictionary = daily["candles"][-1]
	eq(String(last_daily["d"]), String(quotes["date"]), "last candle is the current day")
	var unsupported := SmaHistoryService.history_candles(dataset, symbol,
		int(service.run("2008-crisis")["dayIndex"]), 0, "5m", float(quotes["last"]))
	eq(unsupported["candles"].size(), 0, "simulated intraday timeframes are not exposed")
	var weekly := SmaHistoryService.history_candles(dataset, symbol,
		int(service.run("2008-crisis")["dayIndex"]), 0, "1w", float(quotes["last"]))
	check(weekly["candles"].size() >= 1, "weekly candles aggregate from synthetic daily bars")

	describe("history-daily-mode")
	var daily_service := SmaHistoryService.new()
	var daily_dataset := daily_service.load_dataset("2008-crisis")
	var daily_symbol := String(daily_dataset["tickers"][0]["symbol"])
	daily_service.create_run("2008-crisis")
	daily_service.advance_day("2008-crisis", daily_dataset, true)
	var daily_run := daily_service.run("2008-crisis")
	eq(int(daily_run["tick"]), 7, "daily mode uses the synthetic daily close")
	var daily_quote := SmaHistoryService.quote_at_tick(daily_dataset, daily_symbol,
		int(daily_run["dayIndex"]), 7)
	var daily_bar: Array = SmaHistoryService.bars_for(daily_dataset, daily_symbol)[
		int(daily_run["dayIndex"])]
	approx(float(daily_quote["last"]), float(daily_bar[4]), 0.0001,
		"daily mode quote equals the synthetic daily close")
	daily_service.set_daily_mode("2008-crisis", false)
	eq(int(daily_run["tick"]), 7, "switching to intraday keeps today's closing tick")
	var stale_order := daily_service.trade("2008-crisis", daily_dataset,
		{"symbol": daily_symbol, "side": "buy", "qty": 1, "tick": 0})
	check(not bool(stale_order["ok"]), "orders cannot execute at a previous tick")
	daily_service.advance_tick("2008-crisis", daily_dataset)
	eq(int(daily_run["tick"]), 0, "advancing from close opens the next day")
	var benchmark := String(daily_dataset["benchmark"])
	var start_quote := SmaHistoryService.quote_at_tick(daily_dataset, benchmark,
		int(daily_run["startIndex"]), int(daily_run["startTick"]))
	var current_quote := SmaHistoryService.quote_at_tick(daily_dataset, benchmark,
		int(daily_run["dayIndex"]), 0)
	approx(float(daily_service.summary("2008-crisis", daily_dataset)["benchmarkPct"]),
		(float(current_quote["last"]) / float(start_quote["last"]) - 1.0) * 100.0, 0.0001,
		"benchmark uses the same opening tick as the account")
	daily_service.set_daily_mode("2008-crisis", true)
	eq(int(daily_run["tick"]), 0, "switching to daily does not reveal today's close")

	describe("history-events")
	var event_result := service.advance_to_event("2008-crisis", dataset)
	check(bool(event_result.get("reachedEnd", true)) == false, "next event exists")
	var date := SmaHistoryService.current_date(dataset, int(service.run("2008-crisis")["dayIndex"]))
	check(date >= "2007-08-09", "advanced to the next event date")

	describe("history-summary")
	var summary := service.summary("2008-crisis", dataset)
	check(is_finite(float(summary["returnPct"])), "return is finite")
	check(is_finite(float(summary["benchmarkPct"])), "benchmark return is finite")
	ge(float(summary["maxDrawdown"]), 0.0, "drawdown is non-negative")
	ge(float(summary["trades"]), 2.0, "summary counts trades")

	describe("history-benchmark-curve")
	var curve_service := SmaHistoryService.new()
	var curve_dataset := curve_service.load_dataset("2008-crisis")
	curve_service.advance_day("2008-crisis", curve_dataset, false)
	var one_day := curve_service.benchmark_curve("2008-crisis", curve_dataset)
	eq(one_day["portfolio"].size(), 2, "advance_day does not duplicate the starting observation")
	eq(one_day["reference"].size(), 2, "benchmark curve matches portfolio length without a start-day step")
	approx(float(one_day["portfolio"][0]), 0.0, 0.0001, "portfolio curve starts at zero")
	approx(float(one_day["reference"][0]), 0.0, 0.0001, "benchmark curve starts at zero")
	# Legacy save without tick on the start-day point should also skip the duplicate.
	var legacy_run := curve_service.run("2008-crisis")
	legacy_run["equityHistory"][0].erase("tick")
	var legacy_curve := curve_service.benchmark_curve("2008-crisis", curve_dataset)
	eq(legacy_curve["portfolio"].size(), 2, "legacy start-day entry without tick is not duplicated")
	# Stepping intraday through the first day preserves the closing observation.
	var intraday_service := SmaHistoryService.new()
	for _t in 8:
		intraday_service.advance_tick("2008-crisis", curve_dataset)
	var intraday_curve := intraday_service.benchmark_curve("2008-crisis", curve_dataset)
	eq(intraday_curve["portfolio"].size(), 3, "intraday close on start day is retained before day two")
	eq(intraday_curve["reference"].size(), 3, "intraday benchmark aligns with each portfolio point")

	describe("history-persistence")
	var saved := service.to_dict()
	var restored := SmaHistoryService.new()
	restored.from_dict(JSON.parse_string(JSON.stringify(saved)))
	check(restored.run("2008-crisis") != null, "history run survives JSON")
	eq(int(restored.run("2008-crisis")["dayIndex"]),
		int(service.run("2008-crisis")["dayIndex"]), "history day survives JSON")
	eq(int(restored.run("2008-crisis")["account"]["positions"][symbol]["qty"]), 6,
		"history position survives JSON")

	_short_and_dca()


func _short_and_dca() -> void:
	describe("history-short-and-dca")
	var service := SmaHistoryService.new()
	var id := "2008-crisis"
	var dataset := service.load_dataset(id)
	var run_data := service.ensure_run(id, dataset)
	var symbol := String(dataset["tickers"][0]["symbol"])
	var opened := service.trade(id, dataset, {"symbol": symbol, "side": "short", "qty": 10})
	check(bool(opened["ok"]), "short opens in historical sandbox")
	approx(service.equity(id, dataset), 9999.0, 0.01, "short cash is offset by its marked liability")
	check(not service.trade(id, dataset, {"symbol": symbol, "side": "buy", "qty": 1})["ok"],
		"cannot go long while short the same ticker")
	eq(service.trade(id, dataset, {"symbol": symbol, "side": "short", "qty": 1000000})["error"],
		"history.shortMargin", "short initial margin is checked")
	service.advance_day(id, dataset, true)
	var covered := service.trade(id, dataset, {"symbol": symbol, "side": "cover", "qty": 10})
	check(covered["ok"], "short can be covered")
	var snapshot := service.summary(id, dataset)
	approx(float(snapshot["realizedPnl"]), (float(opened["price"]) - float(covered["price"])) * 10.0 - 2.0,
		0.01, "short realized P&L includes both fees")
	eq(snapshot["closedTrades"], 1, "cover counts as a closed trade")
	run_data["account"].erase("shorts")
	var restored := SmaHistoryService.new()
	restored.from_dict(service.to_dict())
	eq(restored.run(id)["account"]["shorts"], {}, "old history account loads with an empty short book")

	var synthetic := {"benchmark": "SMA-MKT", "tickers": [{"symbol": "SMA-MKT", "bars": [
		["2020-01-01", 100.0, 100.0, 100.0, 100.0, 1],
		["2020-01-02", 50.0, 50.0, 50.0, 50.0, 1],
		["2020-01-03", 80.0, 80.0, 80.0, 80.0, 1],
	]}]}
	run_data["startIndex"] = 0
	run_data["startTick"] = 0
	run_data["dayIndex"] = 2
	run_data["tick"] = 7
	run_data["equityHistory"] = [{"day": 1, "tick": 7, "equity": 10000.0}]
	var curve := service.benchmark_curve(id, synthetic)
	var dca := service.dca_benchmark_curve(id, synthetic)
	eq(dca["dcaPct"].size(), curve["reference"].size(), "DCA and lump sum share chart observations")
	approx(float(dca["dcaReturnPct"]), (0.8 + 1.6 + 1.0) / 3.0 * 100.0 - 100.0, 0.0001,
		"equal cash installments buy more shares at the dip")
	check(float(dca["dcaReturnPct"]) > float(curve["reference"].back()), "DCA wins in dip and recovery fixture")

	# Short proceeds and 50% short collateral stay locked and cannot fund new longs.
	var lock_service := SmaHistoryService.new()
	var lock_run := lock_service.ensure_run(id, dataset)
	var s0 := String(dataset["tickers"][0]["symbol"])
	var s1 := String(dataset["tickers"][1]["symbol"])
	var p0 := float(SmaHistoryService.quote_at_tick(dataset, s0, int(lock_run["dayIndex"]), int(lock_run["tick"]))["last"])
	var p1 := float(SmaHistoryService.quote_at_tick(dataset, s1, int(lock_run["dayIndex"]), int(lock_run["tick"]))["last"])
	var short_qty := int(floor(15000.0 / p0))
	check(lock_service.trade(id, dataset, {"symbol": s0, "side": "short", "qty": short_qty})["ok"],
		"large short within 50% margin opens")
	check(lock_service.available_cash(id, dataset) < 3000.0,
		"short proceeds and 50% collateral are locked out of available cash")
	var overbuy_qty := int(ceil(5000.0 / p1))
	eq(lock_service.trade(id, dataset, {"symbol": s1, "side": "buy", "qty": overbuy_qty})["error"],
		"history.insufficientCash", "locked short proceeds cannot be spent to buy another ticker")
	var small_buy := maxi(1, int(floor(1000.0 / p1)))
	check(lock_service.trade(id, dataset, {"symbol": s1, "side": "buy", "qty": small_buy})["ok"],
		"remaining free cash can still buy another ticker")

	# Long exposure also consumes 50% margin when opening a short on another ticker.
	var pair_service := SmaHistoryService.new()
	pair_service.ensure_run(id, dataset)
	var buy_qty := int(floor(9500.0 / p0))
	check(pair_service.trade(id, dataset, {"symbol": s0, "side": "buy", "qty": buy_qty})["ok"],
		"near-full cash long opens")
	var oversize_short := int(ceil(15000.0 / p1))
	eq(pair_service.trade(id, dataset, {"symbol": s1, "side": "short", "qty": oversize_short})["error"],
		"history.shortMargin", "long margin requirement caps additional shorting")


	describe("history-legacy-revision")
	var old_run := {"dayIndex": 87, "selectedTicker": "OLD1",
		"account": {"cash": 42.0, "positions": {"OLD1": {"qty": 2}}}}
	var migrated := SmaHistoryService.new()
	migrated.from_dict({"runs": {"2008-crisis": old_run}})
	eq(migrated.to_dict()["legacyRuns"]["2008-crisis"], old_run, "legacy records remain intact")
	var fresh := migrated.ensure_run("2008-crisis", dataset)
	eq(fresh["selectedTicker"], "", "legacy position is not repriced using synthetic prices")
	eq(fresh["account"]["positions"], {}, "new scenario starts with its own account")
	var benchmark_trade := migrated.trade("2008-crisis", dataset,
		{"symbol": "SMA-MKT", "side": "buy", "qty": 1})
	eq(benchmark_trade["error"], "error.benchmarkNotTradable", "benchmark cannot be traded")

	describe("history-crisis-expansion-and-records")
	var ds87 := service.load_dataset("1987-crash")
	var r87 := service.ensure_run("1987-crash", ds87, true)
	var d_start := SmaHistoryService.current_date(ds87, int(r87["dayIndex"]))
	var ninfo := service.next_event_info("1987-crash", ds87, int(r87["dayIndex"]))
	eq(int(ninfo["totalCount"]), 10, "1987-crash exposes 10 total events")
	check(int(ninfo["sessionsLeft"]) > 0, "1987-crash reports positive sessionsLeft to first shock")
	var crossed := service.events_between("1987-crash", d_start, "1987-10-19")
	eq(crossed.size(), 5, "events_between catches all 5 events through Black Monday")
	eq(String(crossed[-1]["date"]), "1987-10-19", "latest crossed event is Black Monday")
	var v_s := SmaHistoryService.survival_verdict("S")
	var v_a := SmaHistoryService.survival_verdict("A")
	var v_c := SmaHistoryService.survival_verdict("C")
	check(bool(v_s["goldSeal"]) and bool(v_a["goldSeal"]) and not bool(v_c["goldSeal"]),
		"gold wax seal unlocked strictly for S and A survival grades")
	approx(SmaHistoryService.survival_score(12.0, 4.0), 106.0, 0.01, "survival_score matches formula")
	r87["dayIndex"] = SmaHistoryService.bar_count(ds87) - 1
	var rec := service.record_best("1987-crash", ds87, true)
	check(bool(rec.get("completed", false)) and String(rec.get("grade", "")) in ["S", "A", "B", "C", "D"],
		"record_best archives completed crisis survival grade")
	eq(service.completed_count(), 1, "completed_count increments to 1")
	var roundtrip := SmaHistoryService.new()
	roundtrip.from_dict(service.to_dict())
	eq(String(roundtrip.best_record("1987-crash").get("grade", "")), String(rec["grade"]),
		"bestRecords survives to_dict/from_dict round-trip")
	check(not migrated.to_dict().has("bestRecords"),
		"empty bestRecords omitted from legacy save dict")
