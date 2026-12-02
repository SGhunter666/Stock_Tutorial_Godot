extends "res://tests/test_base.gd"


func run() -> void:
	describe("risk-lab benchmark and saved marks")
	var dated := [{"day": 0, "equity": 100.0}, {"day": 1, "equity": 110.0, "benchmark": 40.0},
		{"day": 2, "equity": 88.0, "benchmark": 36.0}]
	var series := SmaRiskLab.benchmark_series(dated)
	eq(series["compareStart"], 1, "legacy observations are skipped only for the benchmark")
	approx(series["equityPct"][0], 0.0, 0.00001, "portfolio and benchmark share a base")
	approx(series["alphaPct"], -10.0, 0.00001, "excess return is a percentage-point difference")
	approx(series["maxDrawdownPct"], -20.0, 0.00001, "worst loss is measured from a prior peak")
	check(series["sharpe"] != null, "daily returns produce Sharpe when variance is available")
	var legacy := SmaRiskLab.benchmark_series([{"equity": 120.0}, {"equity": 90.0}])
	check(legacy["benchmarkPct"].is_empty() and legacy["alphaPct"] == null, "old saves have no fabricated index line")
	approx(legacy["currentDrawdownPct"], -25.0, 0.00001, "drawdown is available from old saves")
	var exchange := SmaExchange.new("risk-lab")
	var state := exchange.state
	var account: Dictionary = state["account"]
	var restored := SmaExchange.from_dict(exchange.to_dict())
	check(restored != null and restored.state["account"]["equityHistory"][0]["benchmark"] > 0,
		"a benchmark snapshot survives save and load")

	describe("risk-lab repricing")
	var stock: Dictionary = state["companies"]["APLA"]
	stock["last"] = 100.0
	stock["company"] = stock["company"].duplicate()
	stock["company"]["beta"] = 1.5
	account["positions"]["APLA"] = {"qty": 100, "avgCost": 100.0}
	var no_shock := SmaRiskLab.stress_test(state, {})
	approx(no_shock["projectedEquity"], exchange.equity(), 0.001, "zero shock matches live equity")
	var crash := SmaRiskLab.PRESETS["crash_15"]
	var naked := SmaRiskLab.stress_test(state, crash)
	approx(naked["pnl"], -2250.0, 0.001, "beta scales the market shock on stock P&L")
	account["options"].append({"ticker": "APLA", "type": "put", "strike": 100.0, "qty": 1,
		"expiryDay": 30, "vol": 0.3})
	var protected := SmaRiskLab.stress_test(state, crash)
	check(float(protected["pnl"]) > float(naked["pnl"]) + 1000.0, "a protective put reprices nonlinearly in a crash")
	var vega := SmaRiskLab.stress_test(state, SmaRiskLab.PRESETS["vol_spike"])
	check(vega["assetPnl"]["options"] > 0.0, "a long put benefits when implied volatility rises")
	var exposure := SmaRiskLab.portfolio_exposure(state)
	check(exposure["delta"] < 0.0 and exposure["gamma"] > 0.0 and exposure["vega"] > 0.0,
		"signed Greeks use contract-size adjustment")
	eq(exposure["sectorWeights"].size(), 11, "all equity sectors are represented")
	account["cash"] = -7000.0
	var stressed := SmaRiskLab.stress_test(state, crash)
	check(stressed["triggersMarginCall"] and stressed["maintenanceExcess"] < 0.0,
		"a crash crosses the exchange maintenance threshold on a leveraged account")
	approx(stock["last"], 100.0, 0.0, "stress testing never changes the live market")
	check(account["options"].size() == 1 and account["cash"] == -7000.0, "stress testing preserves holdings and cash")

	describe("risk-lab futures variation margin and wipeout triggers")
	var mkt_spot := float(state["companies"]["MKT"]["last"])
	var fut_price := SmaFutures.futures_price(mkt_spot, 30)
	account["futures"].append({"ticker": "MKT", "side": "short", "signed": -1, "qty": 2,
		"expiryDay": 30, "entryPrice": fut_price, "settlementPrice": fut_price,
		"marginPerContract": 1500.0})
	var futures_hedged := SmaRiskLab.stress_test(state, crash)
	check(float(futures_hedged["assetPnl"]["futures"]) > 0.0, "short index futures profit in a crash")
	check(float(futures_hedged["maintenanceExcess"]) > float(stressed["maintenanceExcess"]) + 1000.0,
		"futures cash variation margin improves projected stock margin cushion")
	check(not bool(futures_hedged["triggersMarginCall"]),
		"sufficient short futures variation margin prevents the projected margin call")
	eq(String(futures_hedged["guidanceKey"]), "portfolio.stressMatched",
		"a hedged portfolio with neutral stress P&L does not get unhedged warning")
	account["futures"].clear()
	account["positions"].clear()
	account["options"].clear()
	account["cash"] = 1000.0
	account["options"].append({"ticker": "APLA", "type": "put", "strike": 100.0, "qty": -2,
		"expiryDay": 30, "vol": 0.3})
	var short_put_wipeout := SmaRiskLab.stress_test(state, crash)
	check(float(short_put_wipeout["projectedEquity"]) <= 0.0 and bool(short_put_wipeout["triggersMarginCall"]),
		"derivative wipeout pushing projected equity non-positive triggers margin warning")
