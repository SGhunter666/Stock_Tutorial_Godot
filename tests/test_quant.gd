## Backtests, optimisation, factor research, regression and ML selection.
extends "res://tests/test_base.gd"


func _candles(count: int = 120, drift: float = 0.002) -> Array:
	var result: Array = []
	var price := 100.0
	for index in count:
		var open_price := price
		price = price * (1.0 + drift + sin(float(index) * 0.4) * 0.004)
		result.append({
			"d": SmaCalendar.iso_date(index),
			"o": SmaFormat.round_to(open_price, 2),
			"h": SmaFormat.round_to(maxf(open_price, price) * 1.004, 2),
			"l": SmaFormat.round_to(minf(open_price, price) * 0.996, 2),
			"c": SmaFormat.round_to(price, 2),
			"v": 100000 + index * 100,
		})
	return result


func _check_backtest_bot_params() -> void:
	describe("quant-bot-parameters")
	for strategy in SmaQuantBots.BACKTEST_STRATEGIES:
		var config := {"ticker": "apla", "strategy": strategy, "params": {"lookback": 12}}
		var mapped := SmaQuantBots.from_quant_config(config)
		check(mapped.get("ok", false), "backtest strategy can deploy: %s" % strategy)
		eq(mapped["ticker"], "APLA", "deployment keeps the backtested ticker")
		eq(mapped["strategy"], SmaQuantBots.BACKTEST_STRATEGIES[strategy],
			"deployment uses the mapped bot strategy")
		eq(mapped["params"]["sourceStrategy"], strategy, "bot keeps the source signal family")
	eq(SmaQuantBots.from_quant_config({"strategy": "buyHold"}).get("error"),
		"bots.unsupportedStrategy", "buy and hold has no deployable bot")
	var closes: Array[float] = []
	for index in 12:
		closes.append(100.0)
	var low := SmaQuantBots.evaluate_signal("momentum_break", closes, 104.0,
		0, 0.0, 6.0, {"lookback": 10, "threshold": 3.0})
	var high := SmaQuantBots.evaluate_signal("momentum_break", closes, 104.0,
		0, 0.0, 6.0, {"lookback": 10, "threshold": 5.0})
	eq(low["signal"], "buy", "custom momentum threshold permits a four percent move")
	eq(high["signal"], "hold", "higher custom threshold changes the deployment signal")
	var daily_bars: Array = []
	for index in 22:
		daily_bars.append({"o": 100.0, "h": 101.0, "l": 99.0, "c": 100.0})
	var live_mom := SmaQuantBots.evaluate_signal("momentum_break", closes, 104.0,
		0, 0.0, 6.0, {"sourceStrategy": "momentum", "lookback": 10, "threshold": 3.0}, daily_bars)
	var live_brk := SmaQuantBots.evaluate_signal("momentum_break", closes, 104.0,
		0, 0.0, 6.0, {"sourceStrategy": "breakout", "lookback": 20}, daily_bars)
	eq(live_mom["signal"], "buy", "calibrated momentum bot evaluates intraday live price with daily candles")
	eq(live_brk["signal"], "buy", "calibrated breakout bot evaluates intraday live price above prior highs")
	eq(daily_bars.size(), 22, "evaluate_signal does not mutate caller daily candles")
	var old: Dictionary = SmaQuantBots.normalize_store({
		"ownershipVersion": 1, "bots": [{"id": 1, "ticker": "APLA", "holdingQty": 3}],
	})["bots"][0]
	eq(old["holdingQty"], 3, "old bot retains ownership")
	eq(old["params"], {}, "old bot retains default signal parameters")
	eq(old["intradayStop"], false, "old bot has no intraday stop by default")
	eq(old["stopOrderId"], "", "old bot has no stop order reference by default")
	eq(old["direction"], "long", "legacy bot remains long-only")
	eq(old["shortQty"], 0, "legacy bot owns no short shares")
	eq(old["pairTicker"], "", "legacy bot has no paired ticker")


func _set_bot_quote(exchange: SmaExchange, ticker: String, price: float) -> void:
	var company: Dictionary = exchange.state["companies"][ticker]
	company["last"] = price
	company["fairValue"] = price
	company["prevClose"] = price
	exchange.refresh_liquidity(ticker)


func _check_directional_bots() -> void:
	describe("quant-bot short ownership and actual fills")
	var exchange := SmaExchange.new("directional-bot")
	var symbol := "APLA"
	var company: Dictionary = exchange.state["companies"][symbol]
	var bars: Array = company["series"]["daily"]
	_set_bot_quote(exchange, symbol, 100.0)
	for index in range(30):
		bars[-30 + index]["c"] = 160.0 - 2.0 * index
	var deployed := SmaQuantBots.deploy({}, symbol, "ma_cross", 5000.0, 6.0, 1, 0, {}, false, "short")
	var opened := SmaQuantBots.run_step(deployed["store"], exchange, 0)
	var bot: Dictionary = opened["store"]["bots"][0]
	var qty := int(bot["shortQty"])
	check(qty > 0 and int(bot["holdingQty"]) == 0, "short-only bot takes the bearish signal")
	if qty <= 0:
		return
	eq(SmaQuantBots.assigned_shares(opened["store"], symbol, true), qty, "bot owns the short lot")
	_set_bot_quote(exchange, symbol, 80.0)
	for index in range(30):
		bars[-30 + index]["c"] = 50.0 + index
	var closed := SmaQuantBots.run_step(opened["store"], exchange, 1)
	check(closed["events"].size() == 1, "the bullish signal covers the position")
	if closed["events"].is_empty():
		return
	var exit_fill: Dictionary = closed["events"][0]
	var opening: Dictionary = opened["events"][0]
	eq(exit_fill["action"], "cover", "the short closes with a cover")
	approx(exit_fill["pnl"], (float(opening["price"]) - float(exit_fill["price"])) * qty \
		- float(opening["fee"]) - float(exit_fill["fee"]), 0.01, "covered P&L uses real fills and both fees")
	eq(closed["store"]["bots"][0]["shortQty"], 0, "cover releases assigned shares")


func _check_pair_bots() -> void:
	describe("quant-bot paired entries, exits and rollback")
	var exchange := SmaExchange.new("pair-bot")
	var primary: Dictionary = exchange.state["companies"]["APLA"]
	var peer: Dictionary = exchange.state["companies"]["MSFY"]
	var primary_bars: Array = primary["series"]["daily"]
	var peer_bars: Array = peer["series"]["daily"]
	for index in range(20):
		primary_bars[-20 + index]["c"] = 99.0 if index % 2 == 0 else 101.0
		peer_bars[-20 + index]["c"] = 100.0
	approx(SmaQuantBots.pair_z_score(primary_bars, peer_bars, 103.0, 100.0), 3.0,
		0.00001, "pair compares the live ratio with the last 20 aligned closes")
	check(is_nan(SmaQuantBots.pair_z_score(primary_bars.slice(-19), peer_bars, 100.0, 100.0)),
		"warmup requires 20 matching dates")
	var same_ticker := SmaQuantBots.deploy({}, "APLA", "pairs_spread", 10000.0, 15.0, 1, 0, {}, false, "both", "APLA")
	eq(same_ticker["error"], "bots.errorPair", "pairing a stock with itself is rejected")
	var deployed := SmaQuantBots.deploy({}, "APLA", "pairs_spread", 10000.0, 15.0, 1, 0, {}, false, "both", "MSFY")
	_set_bot_quote(exchange, "APLA", 103.0)
	_set_bot_quote(exchange, "MSFY", 100.0)
	var opened := SmaQuantBots.run_step(deployed["store"], exchange, 0)
	var bot: Dictionary = opened["store"]["bots"][0]
	check(opened["events"].size() == 2 and int(bot["shortQty"]) > 0 and int(bot["pairHoldingQty"]) > 0,
		"the high ratio shorts the primary and buys the peer in one evaluation")
	_set_bot_quote(exchange, "APLA", 100.0)
	var closed := SmaQuantBots.run_step(opened["store"], exchange, 1)
	var flat: Dictionary = closed["store"]["bots"][0]
	check(closed["events"].size() == 2 and SmaQuantBotLegs.units(flat) == 0,
		"mean reversion closes both legs in the same evaluation")

	_set_bot_quote(exchange, "APLA", 97.0)
	var inverse := SmaQuantBots.run_step(closed["store"], exchange, 2)
	var opposite: Dictionary = inverse["store"]["bots"][0]
	check(inverse["events"].size() == 2 and int(opposite["holdingQty"]) > 0 and int(opposite["pairShortQty"]) > 0,
		"the low ratio buys the primary and shorts the peer")
	_set_bot_quote(exchange, "APLA", 100.0)
	var finished := SmaQuantBots.run_step(inverse["store"], exchange, 3)
	_set_bot_quote(exchange, "APLA", 103.0)
	var reject_short := func(order: Dictionary) -> Dictionary:
		if order["side"] in ["short", "sell"]:
			return {"ok": false, "error": "order.noLiquidity"}
		order["excludeSelf"] = true
		return exchange.submit_order(order)
	var partial := SmaQuantBots.run_step(finished["store"], exchange, 4, -1, false, reject_short)
	var exposed: Dictionary = partial["store"]["bots"][0]
	check(bool(exposed["pairClosing"]) and int(exposed["pairHoldingQty"]) > 0,
		"a rejected second leg retains any exposure the rollback could not close")
	var retried := SmaQuantBots.run_step(partial["store"], exchange, 5)
	check(SmaQuantBotLegs.units(retried["store"]["bots"][0]) == 0, "the next evaluation retries the unwind before opening again")


func run() -> void:
	_check_backtest_bot_params()
	_check_directional_bots()
	_check_pair_bots()
	describe("quant-backtest")
	var candles := _candles()
	var buy_hold := SmaQuant.run_backtest(candles, "buyHold", {}, 100000.0, 1.0)
	eq(bool(buy_hold.get("ok", false)), true, "buy-and-hold backtest runs")
	if bool(buy_hold.get("ok", false)):
		check(float(buy_hold["metrics"]["totalReturnPct"]) > 0.0,
			"rising market produces a positive return")
		eq(int(buy_hold["metrics"]["trades"]), 1, "one open trade recorded")
		eq(bool(buy_hold["metrics"]["openPosition"]), true, "position left open")
	var short_history := SmaQuant.run_backtest(candles.slice(0, 10), "smaCross", {},
		100000.0, 1.0)
	eq(bool(short_history.get("ok", false)), false, "short history rejected")
	var cross := SmaQuant.run_backtest(candles, "smaCross", {"fast": 5, "slow": 20},
		100000.0, 1.0)
	eq(bool(cross.get("ok", false)), true, "SMA cross backtest runs")
	eq(int(cross["params"]["fast"]), 5, "parameters normalised")

	describe("quant-optimize")
	var optimized := SmaQuant.optimize(candles, "smaCross", {}, 100000.0, 1.0, 70, "sharpe")
	eq(bool(optimized.get("ok", false)), true, "optimiser runs")
	if bool(optimized.get("ok", false)):
		check(int(optimized["comboCount"]) > 1, "grid evaluated several combinations")
		check(not optimized["best"]["params"].is_empty(), "best parameters returned")
		check(bool(optimized["outSample"].has("metrics")), "out-of-sample metrics returned")
	var split_fixture: Array = []
	for index in 200:
		var price := 100.0 + float(mini(index, 139)) * 2.0
		split_fixture.append({"d": str(index), "o": price, "h": price, "l": price, "c": price})
	var holdout := SmaQuant.optimize(split_fixture, "momentum", {}, 100000.0, 0.0, 70, "totalReturn")
	eq(holdout["outSample"]["metrics"]["bars"], 60, "warm-up bars excluded from scoring")
	approx(float(holdout["outSample"]["metrics"]["totalReturnPct"]), 0.0, 0.001,
		"training gains do not enter the flat held-out window")
	eq(holdout["windows"][2]["from"], "140", "held-out window starts at the split")
	var fixed := SmaQuant.optimize(split_fixture, "buyHold", {}, 100000.0, 0.0, 70, "sharpe")
	check(fixed.get("ok", false), "buy and hold has a single fixed parameter set")
	eq(fixed.get("comboCount"), 1, "fixed strategy evaluates exactly once")
	var held_out_trades := SmaQuant.run_backtest(split_fixture, "buyHold", {}, 100000.0, 0.0, 140)
	eq(held_out_trades["trades"][0]["entryIndex"], 140, "held-out fills begin at the split")

	var partial := SmaQuant.run_backtest(candles, "buyHold", {}, 10000.0, 0.0, 10)
	for run_result in [cross, partial]:
		var baseline: Array = run_result["benchmarkCurve"]
		var strategy_curve: Array = run_result["equityCurve"]
		var cash := float(strategy_curve[0]["equity"])
		eq(baseline.size(), strategy_curve.size(), "matching benchmark length")
		eq(baseline[0]["equity"], cash, "benchmark begins at initial cash")
		for i in baseline.size():
			eq(baseline[i]["index"], strategy_curve[i]["index"], "matching benchmark bar")
			eq(baseline[i]["day"], strategy_curve[i]["day"], "matching benchmark date")
		approx((baseline[-1]["equity"] / cash - 1.0) * 100.0,
			run_result["metrics"]["benchmarkReturnPct"], 1e-10, "benchmark retains full precision")

	describe("quant-normalise")
	var config := SmaQuant.normalize_config({
		"strategy": "unknown", "mode": "bad", "initialCash": 123.0,
		"params": {"fast": 500, "slow": 10}, "mlModel": "bad",
	})
	eq(String(config["strategy"]), "smaCross", "unknown strategy falls back")
	eq(String(config["mode"]), "backtest", "unknown mode falls back")
	eq(float(config["initialCash"]), 100000.0, "cash options are enforced")
	check(float(config["params"]["fast"]) < float(config["params"]["slow"]),
		"fast SMA kept below slow SMA")

	describe("quant-factor")
	var exchange := SmaExchange.new("quant-test")
	var factor := SmaQuant.factor_research(exchange, "momentum", 60)
	eq(int(factor["count"]), SmaCompanyCatalog.EXPECTED_COUNT, "factor ranks every stock")
	eq(int(factor["rows"][0]["rank"]), 1, "rank starts at one")
	var low_vol := SmaQuant.factor_research(exchange, "lowVol", 20)
	eq(int(low_vol["count"]), SmaCompanyCatalog.EXPECTED_COUNT, "low-volatility factor works")

	describe("quant-regression")
	var regression := SmaQuant.factor_regression(exchange, 20, 10)
	eq(bool(regression.get("ok", false)), true, "factor regression runs")
	if bool(regression.get("ok", false)):
		eq(regression["factors"].size(), 8, "eight factor coefficients")
		check(float(regression["r2"]) <= 1.0, "R squared is bounded")

	describe("quant-ml")
	var ml := SmaQuant.ml_stock_selection(exchange, 20, 10, 5, 30, "logistic", false)
	eq(bool(ml.get("ok", false)), true, "logistic stock selection runs")
	if bool(ml.get("ok", false)):
		check(int(ml["trainSamples"]) >= SmaQuant.ML_MIN_SAMPLES, "enough training samples")
		check(ml["picks"].size() > 0, "test rebalances produce picks")
		check(float(ml["model"]["accuracy"]) >= 0.0
			and float(ml["model"]["accuracy"]) <= 1.0, "accuracy bounded")
	var mlp := SmaQuant.ml_stock_selection(exchange, 20, 10, 5, 30, "mlp", false)
	eq(bool(mlp.get("ok", false)), true, "MLP stock selection runs")
	if bool(mlp.get("ok", false)):
		check(int(mlp["model"]["hidden1"]) > 0, "MLP hidden layer configured")
		check(float(mlp["model"]["testAccuracy"]) >= 0.0, "MLP test accuracy computed")
