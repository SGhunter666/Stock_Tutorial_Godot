## Fund setup, trading, clients, staff, daily cycle and analytics.
extends "res://tests/test_base.gd"


func run() -> void:
	_check_liquidity_and_quarters()
	describe("fund-setup")
	var exchange := SmaExchange.new("fund-test")
	var result := SmaFund.setup("Atlas Capital", "longOnly", "balanced",
		1000000.0, 0.02, 0.2, "index", 0.0, false, "none", 0,
		"fund-test", exchange.market_index())
	eq(bool(result.get("ok", false)), true, "fund launches")
	var fund: Dictionary = result["fund"]
	eq(String(fund["status"]), "active", "fund is active")
	eq(fund["clients"].size(), 4, "four seed clients")
	var quotes := {}
	for ticker in SmaCompanyCatalog.load_companies().keys():
		quotes[String(ticker)] = exchange.quote(String(ticker))
	var metrics := SmaFund.metrics(fund, quotes, exchange.market_index(),
		float(exchange.quote("MKT").get("last", 0.0)), 0)
	approx(float(metrics["nav"]), 1000000.0, 1.0, "NAV starts at contributed capital")
	approx(float(metrics["navPerUnit"]), 1.0, 0.0001, "NAV per unit starts at one")
	eq(fund["quantPlan"].has("plan"), true, "strategy plan config present")

	describe("fund-trading")
	var buy := SmaFund.buy(fund, quotes, "APLA", 100, 1)
	eq(bool(buy.get("ok", false)), true, "fund can buy a stock")
	eq(int(fund["account"]["positions"].get("APLA", {}).get("qty", 0)), 100,
		"fund position booked")
	var oversize := SmaFund.buy(fund, quotes, "APLA", 100000, 1)
	eq(bool(oversize.get("ok", false)), false, "position cap blocks oversized buys")
	var sell := SmaFund.sell(fund, quotes, "APLA", 40, 1)
	eq(bool(sell.get("ok", false)), true, "fund can sell")
	eq(int(fund["account"]["positions"]["APLA"]["qty"]), 60, "partial sale leaves the rest")

	describe("fund-staff")
	var hire := SmaFund.hire(fund, "trader")
	eq(bool(hire.get("ok", false)), true, "fund hires a trader")
	eq(SmaFund._trade_fee(fund, 1), 0.5, "trader lowers commission")
	var duplicate := SmaFund.hire(fund, "trader")
	eq(bool(duplicate.get("ok", false)), false, "role cannot be filled twice")
	var fire := SmaFund.fire(fund, "trader")
	eq(bool(fire.get("ok", false)), true, "employee can leave")

	describe("fund-clients")
	var candidate_id := String(fund["candidates"][0]["id"])
	var accepted := SmaFund.accept_client(fund, candidate_id, metrics, 2)
	eq(bool(accepted.get("ok", false)), true, "candidate subscription accepted")
	eq(fund["clients"].size(), 5, "client added")
	var client_id := String(fund["clients"][0]["id"])
	fund["clients"][0]["request"] = {"units": 100.0, "requestedDay": 2, "dueDay": 3,
		"reason": "liquidity"}
	var settled := SmaFund.settle_redemption(fund, client_id, metrics, 3)
	eq(bool(settled.get("ok", false)), true, "redemption settled")

	describe("fund-daily")
	var before: int = int(fund["history"].size())
	var day_result := SmaFund.advance_day(fund, exchange, 1)
	eq(String(fund["status"]), "active", "fund survives a normal day")
	eq(fund["history"].size(), before + 1, "daily NAV snapshot appended")
	check(typeof(day_result.get("events")) == TYPE_ARRAY, "events returned")

	describe("fund-plan")
	var plan_result := SmaFund.build_plan(fund, exchange, 1, fund["quantPlan"])
	eq(bool(plan_result.get("ok", false)), true, "plan generated")
	var plan: Dictionary = plan_result["plan"]
	eq(typeof(plan["trades"]) == TYPE_ARRAY, true, "plan exposes trades")
	eq(plan["candidates"].size(), 5, "plan ranks the configured number of names")
	var plan_copy: Dictionary = fund.duplicate(true)
	var applied := SmaFund.apply_plan(plan_copy, exchange, plan, 2)
	eq(bool(applied.get("ok", false)), true, "plan trades can be applied")

	describe("fund-research")
	var research := SmaFund.research_plan(fund, exchange, fund["quantPlan"], 70, "sharpe")
	eq(bool(research.get("ok", false)), true, "plan research runs")
	if bool(research.get("ok", false)):
		eq(int(research["comboCount"]), 27, "research evaluates the full grid")
		check(not research["candidates"].is_empty(), "research ranks candidates")

	describe("fund-analytics")
	var optimized := SmaFund.optimize_portfolio(exchange, "riskParity", 60, 0.25, 0.1)
	eq(bool(optimized.get("ok", false)), true, "risk-parity optimiser runs")
	if bool(optimized.get("ok", false)):
		var invested := 0.0
		for row in optimized["weights"]:
			invested += float(row["weightPct"])
		le(invested, 90.01, "weights respect the cash buffer")
	var risk := SmaFund.factor_risk(fund, exchange, 60)
	eq(bool(risk.get("ok", false)), true, "factor risk model runs")
	var attribution := SmaFund.attribution(fund, exchange)
	eq(attribution.is_empty(), false, "attribution computed")

	describe("fund-fee-cycle")
	for cycle_day in range(2, 22):
		SmaFund.advance_day(fund, exchange, cycle_day)
	check(float(fund["managementFees"]) > 0.0, "management fee charged at the interval")
	check(float(fund["operatingCosts"]) > 0.0, "operating costs accrue")

	describe("fund-persistence")
	var restored := SmaFund.normalize_state(fund, 1, "fund-test")
	eq(String(restored["status"]), "active", "fund restores from save")
	eq(restored["clients"].size(), fund["clients"].size(), "clients restore")
	eq(int(restored["quantPlan"]["topN"]), int(fund["quantPlan"]["topN"]), "strategy config restores")
	_test_live_peers()


func _test_live_peers() -> void:
	describe("style-based peer performance starts at fund inception")
	var created := 10
	var current := created + SmaEndgame.AWARD_INTERVAL
	var fund := SmaFund.create_state()
	fund["status"] = "active"
	fund["createdDay"] = created
	var bars: Array = [{"d": SmaCalendar.iso_date(0), "c": 400.0},
		{"d": SmaCalendar.iso_date(created - 1), "c": 100.0}]
	for day in range(created, current):
		bars.append({"d": SmaCalendar.iso_date(day), "c": 80.0})
	var market := {"dayIndex": current, "seed": "bear", "companies": {
		"NVDO": {"last": 80.0, "company": {"price": 100.0, "sector": "technology"}, "series": {"daily": bars}},
	}}
	var live := SmaFund.leaderboard(fund, current, market)
	check(float(live[3]["totalReturn"]) < -20.0 and float(live[3]["drawdown"]) > 20.0,
		"aggressive equity peer can lose money with real drawdown")
	check(float(live[4]["drawdown"]) < float(live[3]["drawdown"]), "low-beta peer is less volatile")
	var legacy := SmaFund.leaderboard(fund, current)
	check(float(legacy[3]["totalReturn"]) > 0.0, "legacy two-argument comparison keeps its original yield")
	bars[0]["c"] = 30.0
	eq(SmaFund.leaderboard(fund, current, market), live, "prices before the fund window do not affect peer returns")
	bars[1]["c"] = 250.0
	bars[2]["o"] = 100.0
	approx(float(SmaFund.leaderboard(fund, current, market)[3]["totalReturn"]), float(live[3]["totalReturn"]),
		0.001, "late fund uses its own opening mark and excludes earlier overnight losses")
	var award := SmaEndgame.evaluate_season_award(fund, SmaWallet.create_state(),
		{"nav": 1000000.0, "totalReturn": 0.0, "drawdown": 1.0}, live, current)
	eq(int(award["rank"]), 1, "a flat low-drawdown fund can win during the bear market")
	SmaFund.settle_peer_window(fund, current, market)
	var loaded := SmaFund.normalize_state(JSON.parse_string(JSON.stringify(fund)), current, "bear")
	eq(loaded["peerWindow"]["fromDay"], created, "persisted peer window remains anchored to creation day")
	approx(float(SmaFund.leaderboard(loaded, current, market)[3]["totalReturn"]), float(live[3]["totalReturn"]),
		0.001, "settled peer marks survive version 1 save/load")
	_test_strategy_differentiation_and_bear_waves()


func _test_strategy_differentiation_and_bear_waves() -> void:
	describe("distinct fund strategy mechanics and bear-market redemption waves")
	var exchange := SmaExchange.new("strategy-test")
	var quotes := {}
	for ticker in SmaCompanyCatalog.load_companies().keys():
		quotes[String(ticker)] = exchange.quote(String(ticker))
	quotes["MKT"] = exchange.quote("MKT")

	# 1. Quant strategy: 50% fee discount + mandate status + automatic quantFactor insight
	var q_fund: Dictionary = SmaFund.setup("Quant Alpha", "quant", "balanced",
		1000000.0, 0.02, 0.2, "index", 0.0, false, "none", 0,
		"strategy-test", exchange.market_index())["fund"]
	q_fund["quantPlan"]["enabled"] = false
	var q_m := SmaFund.metrics(q_fund, quotes, exchange.market_index(), float(quotes["MKT"]["last"]), 1)
	var q_drift := SmaFund.strategy_status(q_fund, quotes, exchange.state, q_m, 1)
	eq(String(q_drift["status"]), "drift", "quant fund drifts when quant plan is disabled")
	approx(SmaFund._trade_fee(q_fund, 1), 1.0, 0.001, "disabled quant plan pays standard commission")
	q_fund["quantPlan"]["enabled"] = true
	var q_aligned := SmaFund.strategy_status(q_fund, quotes, exchange.state, q_m, 1)
	eq(String(q_aligned["status"]), "aligned", "quant fund aligns when quant plan is active")
	eq(int(q_aligned["feeDiscountPct"]), 50, "quant fund exposes 50% fee discount")
	approx(SmaFund._trade_fee(q_fund, 1), 0.5, 0.001, "active quant plan cuts trade fee by 50%")
	SmaFund.advance_day(q_fund, exchange, SmaFund.FEE_INTERVAL)
	var has_q_factor := false
	for ins in q_fund["insights"]:
		if String(ins.get("kind", "")) == "quantFactor":
			has_q_factor = true
			break
	check(has_q_factor, "quant fund auto-publishes monthly momentum dispersion insight without staff")

	# 2. Macro strategy: automatic macro insight + regime alignment
	var m_fund: Dictionary = SmaFund.setup("Macro Pulse", "macro", "balanced",
		1000000.0, 0.02, 0.2, "index", 0.0, false, "none", 0,
		"strategy-test", exchange.market_index())["fund"]
	SmaFund.advance_day(m_fund, exchange, SmaFund.FEE_INTERVAL)
	var has_macro_ins := false
	for ins in m_fund["insights"]:
		if String(ins.get("kind", "")) == "macro":
			has_macro_ins = true
			break
	check(has_macro_ins, "macro fund auto-publishes monthly macro regime insight without staff")

	# 3. Market Neutral: 50% short borrow discount + beta alignment vs drift
	var lo_short: Dictionary = SmaFund.setup("LO Short", "longOnly", "balanced",
		1000000.0, 0.02, 0.2, "index", 0.0, false, "none", 0,
		"strategy-test", exchange.market_index())["fund"]
	var mn_short: Dictionary = SmaFund.setup("MN Short", "marketNeutral", "balanced",
		1000000.0, 0.02, 0.2, "index", 0.0, false, "none", 0,
		"strategy-test", exchange.market_index())["fund"]
	lo_short["account"]["positions"]["APLA"] = {"qty": -1000, "avgCost": 180.0, "costBasis": 180000.0}
	mn_short["account"]["positions"]["APLA"] = {"qty": -1000, "avgCost": 180.0, "costBasis": 180000.0}
	SmaFund.advance_day(lo_short, exchange, 1)
	SmaFund.advance_day(mn_short, exchange, 1)
	check(float(mn_short["account"]["fees"]) > 0.0 and float(lo_short["account"]["fees"]) > 0.0,
		"short positions accrue daily borrow fees")
	approx(float(mn_short["account"]["fees"]), float(lo_short["account"]["fees"]) * 0.5, 0.05,
		"market neutral cuts short borrow fee in half")

	# Market neutral aligned vs drift check
	var apla_px := float(quotes["APLA"]["last"])
	var mkt_px := float(quotes["MKT"]["last"])
	var mn_book: Dictionary = SmaFund.setup("MN Book", "marketNeutral", "balanced",
		1000000.0, 0.02, 0.2, "index", 0.0, false, "none", 0,
		"strategy-test", exchange.market_index())["fund"]
	var long_qty := int(floor(200000.0 / apla_px))
	var mkt_qty := int(floor(200000.0 * SmaHedgeOps.ticker_beta("APLA", SmaCompanyCatalog.load_companies()) / mkt_px))
	mn_book["account"]["positions"]["APLA"] = {"qty": long_qty, "avgCost": apla_px, "costBasis": long_qty * apla_px}
	mn_book["account"]["positions"]["MKT"] = {"qty": -mkt_qty, "avgCost": mkt_px, "costBasis": mkt_qty * mkt_px}
	var mn_m := SmaFund.metrics(mn_book, quotes, exchange.market_index(), mkt_px, 2)
	var mn_aligned := SmaFund.strategy_status(mn_book, quotes, exchange.state, mn_m, 2)
	eq(String(mn_aligned["status"]), "aligned", "hedged market-neutral book is aligned")
	check(float(mn_aligned["bearShield"]) >= 0.50, "aligned market-neutral book grants full bear-wave shield")
	var mn_unhedged: Dictionary = mn_book.duplicate(true)
	mn_unhedged["account"]["positions"].erase("MKT")
	var unhedged_qty := int(floor(750000.0 / apla_px))
	mn_unhedged["account"]["cash"] = 1000000.0 - float(unhedged_qty) * apla_px
	mn_unhedged["account"]["positions"]["APLA"] = {"qty": unhedged_qty, "avgCost": apla_px, "costBasis": float(unhedged_qty) * apla_px}
	var mn_unhedged_m := SmaFund.metrics(mn_unhedged, quotes, exchange.market_index(), mkt_px, 2)
	var mn_drift := SmaFund.strategy_status(mn_unhedged, quotes, exchange.state, mn_unhedged_m, 2)
	eq(String(mn_drift["status"]), "drift", "unhedged high-beta book triggers market-neutral style drift")
	check(float(mn_drift["trustDelta"]) < 0.0, "style drift penalizes LP trust")

	# 4. Bear-market redemption wave triggers on steep market drop + drawdown, and is shielded by MN
	var bear_ex := SmaExchange.new("bear-wave-test")
	for tk: String in bear_ex.state["companies"]:
		var stock: Dictionary = bear_ex.state["companies"][tk]
		var daily: Array = stock.get("series", {}).get("daily", [])
		if daily.size() >= 2:
			var anchor := float(daily[maxi(0, daily.size() - SmaFund.BEAR_WAVE_LOOKBACK)]["c"])
			stock["last"] = SmaFormat.round_to(anchor * 0.86, 2)
	var drop := SmaFund.market_window_return_pct(bear_ex.state, SmaFund.BEAR_WAVE_LOOKBACK)
	check(drop <= SmaFund.BEAR_WAVE_MARKET_DROP, "simulated bear drop crosses wave threshold")

	var lo_bear: Dictionary = SmaFund.setup("LO Bear", "longOnly", "balanced",
		1000000.0, 0.02, 0.2, "index", 0.0, false, "none", 0,
		"bear-wave-test", bear_ex.market_index())["fund"]
	lo_bear["peakNav"] = 1.12
	var lo_res := SmaFund.advance_day(lo_bear, bear_ex, 5)
	var saw_wave := false
	var wave_count := 0
	for ev in lo_res["events"]:
		if String(ev.get("type", "")) == "bearRedemptionWave":
			saw_wave = true
			wave_count = int(ev.get("count", 0))
	check(saw_wave and wave_count >= 1, "steep bear market + drawdown triggers bear redemption wave")
	eq(int(lo_bear["bearStress"]["wavesTriggered"]), 1, "bear stress tracks waves triggered")
	var bear_req_found := false
	for c in lo_bear["clients"]:
		if c.get("request", null) != null and String(c["request"].get("reason", "")) == "bearMarket":
			bear_req_found = true
	check(bear_req_found, "wave tags client requests with reason bearMarket")
	var lo_next := SmaFund.advance_day(lo_bear, bear_ex, 6)
	var repeat_wave := false
	for ev in lo_next["events"]:
		if String(ev.get("type", "")) == "bearRedemptionWave":
			repeat_wave = true
	check(not repeat_wave, "bear wave cooldown prevents back-to-back wave spam")

	# Shielded MN fund in the exact same crash
	var mn_bear: Dictionary = SmaFund.setup("MN Bear", "marketNeutral", "balanced",
		1000000.0, 0.02, 0.2, "index", 0.0, false, "none", 0,
		"bear-wave-test", bear_ex.market_index())["fund"]
	var bear_apla := float(bear_ex.quote("APLA")["last"])
	var bear_mkt := float(bear_ex.quote("MKT")["last"])
	var blq := int(floor(200000.0 / bear_apla))
	var bmq := int(floor(200000.0 * SmaHedgeOps.ticker_beta("APLA", SmaCompanyCatalog.load_companies()) / bear_mkt))
	mn_bear["account"]["positions"]["APLA"] = {"qty": blq, "avgCost": bear_apla, "costBasis": blq * bear_apla}
	mn_bear["account"]["positions"]["MKT"] = {"qty": -bmq, "avgCost": bear_mkt, "costBasis": bmq * bear_mkt}
	mn_bear["peakNav"] = 1.12
	var mn_res := SmaFund.advance_day(mn_bear, bear_ex, 5)
	var saw_shield := false
	var saw_mn_wave := false
	for ev in mn_res["events"]:
		if String(ev.get("type", "")) == "bearWaveShielded":
			saw_shield = true
		elif String(ev.get("type", "")) == "bearRedemptionWave":
			saw_mn_wave = true
	check(saw_shield and not saw_mn_wave, "compliant market-neutral fund shields LPs during bear crash")

	# Save/load compatibility for bearStress
	var reloaded := SmaFund.normalize_state(JSON.parse_string(JSON.stringify(lo_bear)), 6, "bear-wave-test")
	eq(int(reloaded["bearStress"]["wavesTriggered"]), 1, "bearStress wavesTriggered survives save/load")
	eq(bool(reloaded["bearStress"]["active"]), true, "bearStress active state survives save/load")
	_check_macro_hedge_book()


func _check_macro_hedge_book() -> void:
	describe("fund-macro-hedges")
	var exchange := SmaExchange.new("macro-hedge-test")
	var seed := String(exchange.state["seed"])
	var fund: Dictionary = _new_hedge_fund(exchange, "macro")
	var account: Dictionary = fund["account"]
	var quotes := SmaFund.macro_hedge_quotes(exchange.state, 0)
	var original_nav := SmaFund.equity(account, {})
	var notional := 0.0
	var expected_beta := 0.0
	for asset: String in SmaFund.MACRO_HEDGE_ASSETS:
		var expected := SmaBonds.bond_price(SmaBonds.bond_def(asset), exchange.macro_world()) if asset == "gov10" \
			else SmaCommodities.price(SmaCommodities.definition(asset), 0, seed, exchange.macro_world())
		eq(float(quotes[asset]["price"]), expected, "%s uses the existing price model" % asset)
		var bought := SmaFund.buy_macro_hedge(fund, exchange.state, asset, 45, 0)
		check(bool(bought.get("ok", false)), "%s buy fills" % asset)
		eq(float(bought.get("fee", -1)), 0.0, "%s macro buy has no commission" % asset)
		notional += expected * 45.0
		expected_beta += expected * 45.0 * float(SmaFund.MACRO_HEDGE_ASSETS[asset]["beta"])
	approx(float(account["cash"]), original_nav - notional, 0.01, "fund cash pays for all hedge fills")
	approx(SmaFund.equity(account, {}), original_nav, 0.01, "cached hedges are included in NAV")
	var exposure := SmaHedgeOps.exposure_summary(fund, exchange.state["companies"], SmaCompanyCatalog.load_companies())
	approx(float(exposure["grossValue"]), notional, 0.01, "macro book counts toward gross long exposure")
	approx(float(exposure["dollarBeta"]), expected_beta, 0.01, "hedges use the specified signed betas")
	var next_quotes := SmaFund.macro_hedge_quotes(exchange.state, 17)
	var marked := SmaFund.macro_hedge_value(account, next_quotes)
	var expected_nav := float(account["cash"]) + marked
	SmaFund.advance_day(fund, exchange, 17)
	approx(SmaFund.macro_hedge_value(account), marked, 0.01, "daily settlement refreshes cached marks")
	approx(float(fund["history"][-1]["nav"]), expected_nav, 0.01, "NAV curve reflects the new prices")
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(fund))
	var restored := SmaFund.normalize_state(snapshot, 17, seed)
	for asset: String in SmaFund.MACRO_HEDGE_ASSETS:
		eq(restored["account"]["macroHedges"][asset], account["macroHedges"][asset], "hedge round-trips: " + asset)
		var sold := SmaFund.sell_macro_hedge(fund, exchange.state, asset, 45, 17)
		check(bool(sold.get("ok", false)), "%s sale fills" % asset)
		eq(float(sold.get("fee", -1)), 0.0, "%s macro sale has no commission" % asset)
	approx(float(account["cash"]), expected_nav, 0.01, "full close realizes marked equity in cash")
	check(account["macroHedges"].is_empty(), "full sale removes each sleeve")
	snapshot["account"].erase("macroHedges")
	check(SmaFund.normalize_state(snapshot, 17, seed)["account"]["macroHedges"].is_empty(), "legacy fund gets an empty book")
	var regular: Dictionary = _new_hedge_fund(exchange, "longOnly")
	var buy := SmaFund.buy_macro_hedge(regular, exchange.state, "gold", 10, 0)
	var sell := SmaFund.sell_macro_hedge(regular, exchange.state, "gold", 10, 0)
	eq(float(buy.get("fee", -1)), 1.0, "non-macro buy uses ordinary fund commission")
	eq(float(sell.get("fee", -1)), 1.0, "non-macro sell uses ordinary fund commission")
	approx(float(regular["account"]["cash"]), original_nav - 2.0, 0.01, "commission reduces cash and NAV")
	var gold_price := float(quotes["gold"]["price"])
	eq(SmaFund.buy_macro_hedge(regular, exchange.state, "gold", ceili(310000.0 / gold_price), 0).get("error"),
		"fund.macroHedge.errorCap", "individual hedge above 30% is rejected")
	eq(SmaFund.sell_macro_hedge(regular, exchange.state, "gold", 1, 0).get("error"),
		"fund.macroHedge.errorQuantity", "cannot sell an unowned hedge")
	var constrained: Dictionary = _new_hedge_fund(exchange, "macro")
	for asset: String in ["gov10", "gold"]:
		check(SmaFund.buy_macro_hedge(constrained, exchange.state, asset,
			floori(295000.0 / float(quotes[asset]["price"])), 0).get("ok", false), "first sleeve fits available cash")
	eq(SmaFund.buy_macro_hedge(constrained, exchange.state, "oil", floori(295000.0 / float(quotes["oil"]["price"])), 0).get("error"),
		"fund.errorCashFloor", "macro hedge buys preserve fund cash floor")
	var geared: Dictionary = _new_hedge_fund(exchange, "macro")
	var stock_quotes: Dictionary = exchange.state["companies"]
	var mkt := float(stock_quotes["MKT"]["last"])
	check(SmaFund.short_sell(geared, stock_quotes, "MKT", floori(800000.0 / mkt), 0).get("ok", false), "existing short consumes gross exposure")
	eq(SmaFund.buy_macro_hedge(geared, exchange.state, "gold", floori(250000.0 / gold_price), 0).get("error"),
		"fund.errorLeverage", "long hedges cannot bypass gross limit alongside shorts")
	for scenario in [["inflation", "gold"], ["slowdown", "gov10"]]:
		_check_macro_alignment(exchange, scenario[0], scenario[1])


func _new_hedge_fund(exchange: SmaExchange, strategy: String) -> Dictionary:
	return SmaFund.setup("Macro Test", strategy, "balanced", 1000000.0, 0.02, 0.2, "index",
		0.0, false, "none", 0, String(exchange.state["seed"]), exchange.market_index())["fund"]


func _check_macro_alignment(exchange: SmaExchange, regime: String, asset: String) -> void:
	var day := -1
	for candidate in 400:
		if SmaMacro.world(candidate, String(exchange.state["seed"]))["regime"] == regime:
			day = candidate
			break
	check(day >= 0, "test tape contains " + regime)
	if day < 0:
		return
	var fund := _new_hedge_fund(exchange, "macro")
	var quotes: Dictionary = exchange.state["companies"]
	var sectors: Array = SmaFund.MACRO_REGIME_SECTORS[regime]
	var catalog := SmaCompanyCatalog.load_companies()
	var matching := catalog.keys().filter(func(ticker): return catalog[ticker]["sector"] in sectors)
	var others := catalog.keys().filter(func(ticker): return catalog[ticker]["sector"] not in sectors)
	for target in [[matching[0], 180000.0], [others[0], 170000.0], [others[1], 170000.0]]:
		var price := float(quotes[target[0]]["last"])
		check(SmaFund.buy(fund, quotes, target[0], floori(target[1] / price), day).get("ok", false), "stock fixture fills")
	var before := SmaFund.metrics(fund, quotes, exchange.market_index(), float(quotes["MKT"]["last"]), day)
	check(SmaFund.strategy_status(fund, quotes, exchange.state, before, day)["status"] != "aligned", regime + " starts below alignment threshold")
	var price := float(SmaFund.macro_hedge_quotes(exchange.state, day)[asset]["price"])
	check(SmaFund.buy_macro_hedge(fund, exchange.state, asset, floori(110000.0 / price), day).get("ok", false), "cycle-fit hedge fills")
	var after := SmaFund.metrics(fund, quotes, exchange.market_index(), float(quotes["MKT"]["last"]), day)
	var status := SmaFund.strategy_status(fund, quotes, exchange.state, after, day)
	eq(status["status"], "aligned", "%s alignment improves when buying %s" % [regime, asset])
	check(float(status["bearShield"]) >= 0.35 and float(status["trustDelta"]) > 0.0, "aligned macro gets LP and bear protection")


func _check_liquidity_and_quarters() -> void:
	describe("fund liquidity and quarterly archive")
	var very_small := SmaFund.liquidity_impact("APLA", 100, 180.0)
	eq(float(very_small["impactPct"]), 0.0, "blue-chip retail-sized order has no impact")
	var shelf := ""
	var volume := INF
	for ticker: String in SmaCompanyCatalog.load_companies():
		var company := SmaCompanyCatalog.get_company(ticker)
		if float(company["avgVolume"]) < volume:
			volume = float(company["avgVolume"])
			shelf = ticker
	var large_qty := int(ceilf(volume * 0.02))
	var costly := SmaFund.liquidity_impact(shelf, large_qty, 5.0)
	var improved := SmaFund.liquidity_impact(shelf, large_qty, 5.0, 25.0)
	check(costly["tier"] in ["moderate", "high"] and costly["impactCost"] > 0.0, "material participation costs money")
	approx(float(improved["impactPct"]), float(costly["impactPct"]) * 0.75, 0.000001, "execution perk reduces impact")
	var capped := SmaFund.liquidity_impact(shelf, int(volume * 100.0), 5.0, 100.0)
	approx(float(capped["impactPct"]), 0.9, 0.000001, "cap is 1.5 percent and waiver is capped at 40 percent")
	var exchange := SmaExchange.new("fund-quarter")
	var seeded := SmaFund.setup("Quarterly Test Fund", "longOnly", "balanced",
		1000000.0, 0.02, 0.2, "cash", 0.0, false, "none", 0, "fund-quarter", exchange.market_index())
	var fund: Dictionary = seeded["fund"]
	var quotes := {shelf: {"last": 5.0, "bid": 4.99, "ask": 5.01}}
	var quantity := mini(large_qty, 25000)
	var purchase := SmaFund.buy(fund, quotes, shelf, quantity, 0)
	check(purchase.get("ok", false) and float(purchase.get("price", 0.0)) > 5.01,
		"liquidity impact increases the executed buy price")
	if purchase.get("ok", false):
		var sell_result := SmaFund.sell(fund, quotes, shelf, quantity, 0)
		check(sell_result.get("ok", false) and float(sell_result.get("price", INF)) < 4.99,
			"liquidity impact lowers the executed sale price")
		check(float(fund["account"]["trades"][-1].get("impactCost", 0.0)) > 0.0,
			"the fill stores actual impact cost")
	var short_result := SmaFund.short_sell(fund, quotes, shelf, quantity, 0)
	check(short_result.get("ok", false) and float(short_result.get("price", INF)) < 4.99,
		"liquidity impact lowers short sale proceeds")
	if short_result.get("ok", false):
		var cover_result := SmaFund.cover(fund, quotes, shelf, quantity, 0)
		check(cover_result.get("ok", false) and float(cover_result.get("price", 0.0)) > 5.01,
			"liquidity impact raises the cover price")
	exchange.state["dayIndex"] = 59
	SmaFund.advance_day(fund, exchange, 59)
	eq(fund["quarterlyReports"].size(), 0, "no report on day 59")
	exchange.state["dayIndex"] = 60
	SmaFund.advance_day(fund, exchange, 60)
	eq(fund["quarterlyReports"].size(), 1, "first report on trading day 60")
	if fund["quarterlyReports"].is_empty():
		return
	var first: Dictionary = fund["quarterlyReports"][0].duplicate(true)
	approx(float(first["periodReturnPct"]), (float(first["navPerUnit"]) - 1.0) * 100.0,
		0.000001, "first-quarter return uses fund inception NAV per unit")
	var contributions := 0.0
	for value in first["contributions"].values():
		contributions += float(value)
	approx(contributions, float(first["periodReturnPct"]), 0.000001, "quarterly attribution reconciles")
	SmaFund.advance_day(fund, exchange, 60)
	eq(fund["quarterlyReports"].size(), 1, "same-day processing does not duplicate a report")
	exchange.state["dayIndex"] = 120
	SmaFund.advance_day(fund, exchange, 120)
	eq(fund["quarterlyReports"].size(), 2, "second report on trading day 120")
	if fund["quarterlyReports"].size() != 2:
		return
	var second: Dictionary = fund["quarterlyReports"][1]
	approx(float(second["periodReturnPct"]), (second["navPerUnit"] / first["navPerUnit"] - 1.0) * 100.0,
		0.000001, "second-quarter return uses the previous reported NAV")
	var payload: Dictionary = JSON.parse_string(JSON.stringify({"version": 1, "fund": fund}))
	var restored := SmaFund.normalize_state(payload["fund"], 120, "fund-quarter")
	eq(restored["quarterlyReports"].size(), 2, "version-one JSON round trip preserves reports")
	var legacy: Dictionary = payload["fund"].duplicate(true)
	legacy.erase("quarterlyReports")
	eq(SmaFund.normalize_state(legacy, 120, "fund-quarter")["quarterlyReports"].size(), 0,
		"version-one save with no archive loads without loss")
	for season in range(3, 20):
		var row := first.duplicate(true)
		row["season"] = season
		row["day"] = season * 60
		fund["quarterlyReports"].append(row)
	var limited: Array = SmaFund.normalize_state(fund, 19 * 60, "fund-quarter")["quarterlyReports"]
	eq(limited.size(), 16, "quarterly archive is bounded")
	eq(int(limited.front()["season"]), 4, "prunes oldest reports first")
