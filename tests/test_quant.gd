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


func run() -> void:
	_check_backtest_bot_params()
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
