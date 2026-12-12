class_name SmaRiskLab
extends RefCounted

const PRESETS := {
	"crash_15": {"marketPct": -15.0},
	"tech_25": {"techExtraPct": -25.0},
	"rate_100": {"rateBps": 100.0},
	"vol_spike": {"ivPct": 50.0},
}


static func benchmark_series(equity_history: Array) -> Dictionary:
	var equities: Array[float] = []
	var benchmark: Array[float] = []
	var days: Array[int] = []
	for point: Dictionary in equity_history:
		var value := float(point.get("equity", 0.0))
		if not is_finite(value):
			continue
		equities.append(value)
		benchmark.append(float(point.get("benchmark", 0.0)))
		days.append(int(point.get("day", 0)))
	var drawdowns: Array[float] = []
	var peak := 0.0
	var worst := 0.0
	var returns: Array[float] = []
	for index in equities.size():
		var value := equities[index]
		peak = maxf(peak, value)
		var drawdown := minf(0.0, (value / peak - 1.0) * 100.0) if peak > 0.0 else 0.0
		drawdowns.append(drawdown)
		worst = minf(worst, drawdown)
		if index > 0 and equities[index - 1] > 0.0 and days[index] > days[index - 1]:
			returns.append(value / equities[index - 1] - 1.0)
	var start := benchmark.size() - 1
	while start >= 0 and benchmark[start] > 0.0 and is_finite(benchmark[start]):
		start -= 1
	start += 1
	while start < equities.size() and equities[start] <= 0.0:
		start += 1
	var equity_pct: Array[float] = []
	var benchmark_pct: Array[float] = []
	if start + 1 < equities.size():
		for index in range(start, equities.size()):
			equity_pct.append((equities[index] / equities[start] - 1.0) * 100.0)
			benchmark_pct.append((benchmark[index] / benchmark[start] - 1.0) * 100.0)
	return {
		"equityPct": equity_pct, "benchmarkPct": benchmark_pct, "compareStart": start,
		"drawdownPct": drawdowns, "currentDrawdownPct": drawdowns.back() if not drawdowns.is_empty() else 0.0,
		"maxDrawdownPct": worst, "sharpe": _sharpe(returns),
		"alphaPct": float(equity_pct.back()) - float(benchmark_pct.back()) if not equity_pct.is_empty() else null,
	}


static func _sharpe(returns: Array[float]) -> Variant:
	if returns.size() < 2:
		return null
	var total := 0.0
	for value in returns:
		total += value
	var average := total / returns.size()
	var squared := 0.0
	for value in returns:
		squared += pow(value - average, 2.0)
	var volatility := sqrt(squared / (returns.size() - 1))
	return average / volatility * sqrt(252.0) if volatility > 0.0000001 else null


static func portfolio_exposure(state: Dictionary) -> Dictionary:
	var account: Dictionary = state["account"]
	var companies: Dictionary = state["companies"]
	var equity := SmaExchange.marked_equity(state)
	var summary := {"stockLong": 0.0, "stockShort": 0.0, "etfValue": 0.0,
		"futuresNotional": 0.0, "optionValue": 0.0, "delta": 0.0,
		"gamma": 0.0, "theta": 0.0, "vega": 0.0, "netExposure": 0.0,
		"grossExposure": 0.0, "beta": 0.0, "leverage": 0.0}
	var sectors := {}
	var day := int(state["dayIndex"])
	var rate := SmaOptions.rate_from_macro(SmaMacro.snapshot(day, String(state["seed"])))
	for book in ["positions", "shorts"]:
		var direction := 1 if book == "positions" else -1
		for ticker: String in account[book]:
			var stock: Dictionary = companies.get(ticker, {})
			var value := direction * int(account[book][ticker]["qty"]) * float(stock.get("last", 0.0))
			var bucket := "etfValue" if bool(stock.get("isEtf", false)) \
				else ("stockLong" if direction == 1 else "stockShort")
			summary[bucket] += value if bucket == "etfValue" else absf(value)
			_add_exposure(summary, sectors, companies, ticker, value)
	for position: Dictionary in account.get("futures", []):
		var ticker := String(position["ticker"])
		var spot := float(companies.get(ticker, {}).get("last", 0.0))
		var units := int(position["qty"]) * int(position.get("signed", 1)) * SmaFutures.MULTIPLIER
		var notional := units * SmaFutures.current_price(position, spot, day, rate)
		summary["futuresNotional"] += absf(notional)
		_add_exposure(summary, sectors, companies, ticker, notional)
	for position: Dictionary in account.get("options", []):
		var ticker := String(position["ticker"])
		var spot := float(companies.get(ticker, {}).get("last", 0.0))
		var mark := SmaOptions.option_quote_value(position, spot, day, rate)
		var units := int(position["qty"]) * SmaOptions.CONTRACT_SIZE
		summary["optionValue"] += float(mark["price"]) * units
		for greek in ["delta", "gamma", "theta", "vega"]:
			summary[greek] += float(mark[greek]) * units
		_add_exposure(summary, sectors, companies, ticker, float(mark["delta"]) * units * spot)
	var gross := float(summary["grossExposure"])
	var weights: Array = []
	for sector: String in SmaCompanyCatalog.sectors():
		weights.append({"sector": sector, "weight": float(sectors.get(sector, 0.0)) / gross if gross > 0 else 0.0})
	summary["sectorWeights"] = weights
	summary["beta"] = float(summary["beta"]) / equity if equity > 0 else 0.0
	summary["leverage"] = gross / equity if equity > 0 else 0.0
	return summary


static func _add_exposure(summary: Dictionary, sectors: Dictionary, companies: Dictionary,
		ticker: String, value: float) -> void:
	var stock: Dictionary = companies.get(ticker, {})
	var company: Dictionary = stock.get("company", {})
	summary["netExposure"] += value
	summary["grossExposure"] += absf(value)
	summary["beta"] += value * float(company.get("beta", 1.0))
	_add_by_sector(sectors, companies, ticker, absf(value))


static func _add_by_sector(totals: Dictionary, companies: Dictionary, ticker: String, value: float) -> void:
	if value == 0.0:
		return
	if bool(companies.get(ticker, {}).get("isEtf", false)):
		for holding: Dictionary in SmaEtfs.holdings_rows(companies, ticker):
			var sector := String(companies.get(holding["ticker"], {}).get("company", {}).get("sector", ""))
			totals[sector] = float(totals.get(sector, 0.0)) + value * float(holding["weight"])
	else:
		var sector := String(companies.get(ticker, {}).get("company", {}).get("sector", ""))
		totals[sector] = float(totals.get(sector, 0.0)) + value


static func stress_test(state: Dictionary, shock: Dictionary) -> Dictionary:
	var account: Dictionary = state["account"]
	var companies: Dictionary = state["companies"]
	var day := int(state["dayIndex"])
	var rate := SmaOptions.rate_from_macro(SmaMacro.snapshot(day, String(state["seed"])))
	var rate_shift := float(shock.get("rateBps", 0.0)) / 10000.0
	var iv_multiplier := maxf(0.01, 1.0 + float(shock.get("ivPct", 0.0)) / 100.0)
	var shocked_companies := {}
	var assets := {"stocks": 0.0, "etfs": 0.0, "options": 0.0, "futures": 0.0, "bonds": 0.0}
	var sectors := {}
	for book in ["positions", "shorts"]:
		var direction := 1 if book == "positions" else -1
		for ticker: String in account[book]:
			var stock: Dictionary = companies.get(ticker, {})
			var spot := float(stock.get("last", 0.0))
			var next := _shocked_spot(companies, ticker, shock)
			shocked_companies[ticker] = {"last": next}
			var pnl := direction * int(account[book][ticker]["qty"]) * (next - spot)
			assets["etfs" if bool(stock.get("isEtf", false)) else "stocks"] += pnl
			_add_by_sector(sectors, companies, ticker, pnl)
	for position: Dictionary in account.get("options", []):
		var ticker := String(position["ticker"])
		var spot := float(companies.get(ticker, {}).get("last", 0.0))
		var before := SmaOptions.option_quote_value(position, spot, day, rate)
		var after := SmaOptions.black_scholes({
			"type": position["type"], "strike": position["strike"],
			"spot": _shocked_spot(companies, ticker, shock),
			"years": maxf(0.0, float(int(position["expiryDay"]) - day) / SmaOptions.TRADING_DAYS),
			"rate": SmaOptions.pricing_rate(rate + rate_shift), "vol": float(before["iv"]) * iv_multiplier,
		})
		var pnl := (float(after["price"]) - float(before["price"])) * int(position["qty"]) * SmaOptions.CONTRACT_SIZE
		assets["options"] += pnl
		_add_by_sector(sectors, companies, ticker, pnl)
	for position: Dictionary in account.get("futures", []):
		var ticker := String(position["ticker"])
		var spot := float(companies.get(ticker, {}).get("last", 0.0))
		var next := _shocked_spot(companies, ticker, shock)
		var days := maxi(0, int(position["expiryDay"]) - day)
		var mark := SmaFutures.futures_price(next, days, rate + rate_shift)
		var pnl := (mark - SmaFutures.current_price(position, spot, day, rate)) * int(position["qty"]) \
			* int(position.get("signed", 1)) * SmaFutures.MULTIPLIER
		assets["futures"] += pnl
		_add_by_sector(sectors, companies, ticker, pnl)
	if rate_shift != 0.0 and not account.get("bonds", []).is_empty():
		var macro := SmaMacro.world(day, String(state["seed"]))
		var higher := macro.duplicate()
		for key in ["policyRate", "yield2", "yield10"]:
			higher[key] = float(higher[key]) + rate_shift * 100.0
		for position: Dictionary in account["bonds"]:
			var bond := SmaBonds.bond_def(String(position["id"]))
			assets["bonds"] += int(position["qty"]) * (SmaBonds.bond_price(bond, higher) - SmaBonds.bond_price(bond, macro))
	var pnl := 0.0
	for bucket in assets:
		assets[bucket] = SmaFormat.round_to(float(assets[bucket]), 2)
		pnl += float(assets[bucket])
	var equity := SmaExchange.marked_equity(state)
	var shocked_account := account.duplicate()
	shocked_account["cash"] = float(account.get("cash", 0.0)) + float(assets["futures"])
	var snapshot := SmaMargin.margin_snapshot({"account": shocked_account, "companies": shocked_companies,
		"dayIndex": day, "seed": state["seed"]})
	var projected := SmaFormat.round_to(equity + pnl, 2)
	var cushion := float(snapshot["maintenanceExcess"])
	var triggers := String(snapshot["status"]) != "ok" or projected <= 0.0
	var guidance := "portfolio.stressMatched"
	if triggers:
		guidance = "portfolio.stressReduce"
	elif pnl < -maxf(0.0, equity) * 0.05 and float(assets["stocks"]) + float(assets["etfs"]) < -maxf(0.0, equity) * 0.05:
		guidance = "portfolio.stressHedge"
	return {"projectedEquity": projected, "pnl": SmaFormat.round_to(pnl, 2),
		"assetPnl": assets, "sectorPnl": sectors, "maintenanceExcess": cushion,
		"triggersMarginCall": triggers, "guidanceKey": guidance}


static func _shocked_spot(companies: Dictionary, ticker: String, shock: Dictionary) -> float:
	var current: Dictionary = companies.get(ticker, {})
	var spot := float(current.get("last", 0.0))
	if spot <= 0.0:
		return spot
	var company: Dictionary = current.get("company", {})
	var move := float(shock.get("marketPct", 0.0)) * float(company.get("beta", 1.0))
	var tech_pct := float(shock.get("techExtraPct", 0.0))
	if tech_pct != 0.0 and bool(current.get("isEtf", false)):
		for row: Dictionary in SmaEtfs.holdings_rows(companies, ticker):
			if companies.get(row["ticker"], {}).get("company", {}).get("sector", "") == "technology":
				move += tech_pct * float(row["weight"])
	elif company.get("sector", "") == "technology":
		move += tech_pct
	return maxf(0.01, spot * (1.0 + move / 100.0))
