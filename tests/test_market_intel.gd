extends "res://tests/test_base.gd"


func _check_market_catalysts() -> void:
	describe("live market catalysts")
	var specs := [[10, 2, "short_report"], [16, 3, "ma_arb"], [22, 2, "short_squeeze"], [28, 2, "supply_shock"]]
	var exchange := SmaExchange.new("catalyst-tests")
	var twin := SmaExchange.new("catalyst-tests")
	var academy := SmaAcademy.create_state()
	var twin_academy := SmaAcademy.create_state()
	var original := exchange.to_dict()
	original.erase("catalystEffects")
	var legacy := SmaExchange.from_dict(original)
	check(legacy != null and legacy.state["catalystEffects"].is_empty(), "old save defaults to no catalyst effects")
	for spec in specs:
		var start: int = spec[0]
		var duration: int = spec[1]
		var kind: String = spec[2]
		exchange.state["dayIndex"] = start
		twin.state["dayIndex"] = start
		var updates := SmaMarketEvents.tick_active_catalysts(exchange.state, academy)
		var repeated := SmaMarketEvents.tick_active_catalysts(twin.state, twin_academy)
		eq(updates, repeated, "%s is reproducible for the same seed and slot" % kind)
		if updates.size() != 1:
			check(false, "%s issues exactly one opening catalyst" % kind)
			continue
		var update: Dictionary = updates[0]
		eq(update["kind"], kind, "catalyst is scheduled in the active market slot")
		var ticker: String = update["ticker"]
		var stock: Dictionary = exchange.state["companies"][ticker]
		var initial := float(stock["last"])
		var spread := float(exchange.liquidity_stress(stock)["spreadMult"])
		var borrow := SmaMargin.current_borrow_fee(exchange.state, ticker)
		var downstream := float(exchange.state["companies"]["APLA"]["last"])
		var substitutes := float(exchange.state["companies"]["INTL"]["last"])
		var story := exchange.apply_market_catalyst(update)
		twin.apply_market_catalyst(repeated[0])
		var positive := kind in ["ma_arb", "short_squeeze"]
		check(float(stock["last"]) > initial if positive else float(stock["last"]) < initial,
			"%s affects the exchange immediately" % kind)
		check(float(exchange.liquidity_stress(stock)["spreadMult"]) > spread, "%s widens the book" % kind)
		var book: SmaOrderBook = stock["book"]
		check(book.mm_bids[0]["price"] > 0 and book.mm_asks[0]["size"] > 0, "ladder remains executable")
		check(exchange.news_items().back() == story, "the catalyst creates a market news report")
		eq(SmaMarketEvents.active_event(exchange.state, academy)["kind"], kind, "research card follows the catalyst")
		check(SmaMarketEvents.tick_active_catalysts(exchange.state, academy).is_empty(), "duplicate dispatch is idempotent")
		if kind == "short_squeeze":
			check(SmaMargin.current_borrow_fee(exchange.state, ticker) > borrow
				and book.mm_asks[0]["size"] < book.mm_bids[0]["size"], "squeeze raises borrow rates and shrinks asks")
			var saved := SmaExchange.from_dict(exchange.to_dict())
			approx(SmaMargin.current_borrow_fee(saved.state, ticker), borrow + 0.18, 0.0001, "mid-catalyst loan rates survive a save")
		elif kind == "supply_shock":
			check(float(exchange.state["companies"]["APLA"]["last"]) < downstream
				and float(exchange.state["companies"]["INTL"]["last"]) > substitutes,
				"supply chain shock moves downstream and substitutes in opposite directions")
			check(SmaAttribution.explain_today(exchange.state, "APLA")["kind"] == "catalyst",
				"downstream marks have catalyst attribution")
		for day in range(start + 1, start + duration + 1):
			exchange.state["dayIndex"] = day
			twin.state["dayIndex"] = day
			updates = SmaMarketEvents.tick_active_catalysts(exchange.state, academy)
			repeated = SmaMarketEvents.tick_active_catalysts(twin.state, twin_academy)
			eq(updates, repeated, "%s has reproducible follow-through" % kind)
			for phase: Dictionary in updates:
				exchange.apply_market_catalyst(phase)
			for phase: Dictionary in repeated:
				twin.apply_market_catalyst(phase)
		check(updates.size() == 1 and updates[0]["settled"], "%s settles after its stated interval" % kind)
		approx(exchange.quote(ticker)["last"], twin.quote(ticker)["last"], 0.0001, "resulting market prices are deterministic")
		if kind == "short_squeeze":
			exchange.state["dayIndex"] = start + duration + 1
			approx(SmaMargin.current_borrow_fee(exchange.state, ticker), borrow, 0.0001, "temporary borrow increase expires")


func _news_state() -> Dictionary:
	var companies := {}
	for ticker in ["APLA", "NVDO", "ZENX"]:
		var company := SmaCompanyCatalog.get_company(ticker)
		companies[ticker] = {
			"last": float(company.get("price", 100.0)),
			"prevClose": float(company.get("price", 100.0)),
			"open": float(company.get("price", 100.0)),
			"high": float(company.get("price", 100.0)),
			"low": float(company.get("price", 100.0)),
			"company": company,
		}
	return {"dayIndex": 7, "companies": companies, "news": [], "newsSeq": 1}


func run() -> void:
	_check_market_catalysts()
	describe("macro-calendar")
	var calendar := SmaMacro.calendar(100, "intel-seed")
	check(calendar.size() >= 6, "calendar returns recent and upcoming events")
	var released := 0
	var upcoming := 0
	for event in calendar:
		if bool(event["released"]):
			released += 1
		else:
			upcoming += 1
		check(String(event["type"]) != "", "calendar event has a type")
		check(is_finite(float(event["forecast"])), "calendar event has a forecast")
	check(released > 0, "calendar includes released events")
	check(upcoming > 0, "calendar includes upcoming events")
	var same_calendar := SmaMacro.calendar(100, "intel-seed")
	eq(calendar.size(), same_calendar.size(), "calendar is deterministic")

	describe("macro-global-markets")
	var markets := SmaMacro.global_markets(1020.0, 1.5, 20, "intel-seed")
	eq(markets.size(), 4, "four global regions are returned")
	eq(String(markets[0]["id"]), "us", "the US row comes first")
	approx(float(markets[0]["coupling"]), 1.0, 0.001, "US coupling is one")
	check(float(markets[1]["coupling"]) < 1.0, "non-US coupling is below one")
	check(float(markets[1]["level"]) > 0.0, "global market levels are positive")

	describe("news-engine")
	var emitted: Array = []
	var used_seed := ""
	for index in 50:
		var candidate := _news_state()
		var rng := SmaRng.new("news-test-%d" % index)
		var result := SmaNews.maybe_emit(candidate, rng)
		if not result.is_empty():
			emitted = result
			used_seed = "news-test-%d" % index
			break
	check(not emitted.is_empty(), "news engine emits events within fifty seeds")
	for event in emitted:
		check(String(event["template"]) != "", "news event has a template")
		check(String(event["kind"]) in ["macro", "company"], "news kind is valid")
	var state_a := _news_state()
	var state_b := _news_state()
	var result_a := SmaNews.maybe_emit(state_a, SmaRng.new(used_seed))
	var result_b := SmaNews.maybe_emit(state_b, SmaRng.new(used_seed))
	eq(result_a.size(), result_b.size(), "news output is deterministic")
	for index in result_a.size():
		eq(String(result_a[index]["template"]), String(result_b[index]["template"]),
			"news template is deterministic")
	eq(state_a["news"].size(), result_a.size(), "news feed stores emitted events")

	describe("market-index")
	var exchange := SmaExchange.new("intel-test", 100000.0)
	approx(exchange.market_index(), 1000.0, 1.0, "market index starts at 1000")
	approx(exchange.market_index_change(), 0.0, 5.0,
		"market index change is small on day zero")

	describe("news-sector-authenticity-and-macro-rotation")
	var gs_pool := SmaNews.pool_for_company(SmaCompanyCatalog.get_company("GSAC"))
	for item in gs_pool:
		check(String(item["template"]) != "recall",
			"investment bank GSAC never receives a product recall event")
	var llly_pool := SmaNews.pool_for_company(SmaCompanyCatalog.get_company("LLLY"))
	var has_fda := false
	for item in llly_pool:
		if String(item["template"]) == "fdaApproval":
			has_fda = true
	check(has_fda, "pharma LLLY pool includes FDA clinical approval events")
	var bank_hike := SmaNews.macro_sector_multiplier("rateHike", SmaCompanyCatalog.get_company("JGCH"))
	var tech_hike := SmaNews.macro_sector_multiplier("rateHike", SmaCompanyCatalog.get_company("NVDO"))
	check(bank_hike < 0.0 and tech_hike > 1.0,
		"surprise rate hike benefits bank NIMs while hurting high-beta tech")
	var oil_infl := SmaNews.macro_sector_multiplier("inflationHot", SmaCompanyCatalog.get_company("XOMN"))
	var cons_infl := SmaNews.macro_sector_multiplier("inflationHot", SmaCompanyCatalog.get_company("WMRT"))
	check(oil_infl < 0.0 and cons_infl > 0.5,
		"hot inflation lifts oil producers while pressuring consumer margins")

	describe("full-spectrum-move-attribution")
	var attr_ex := SmaExchange.new("attr-test", 100000.0)
	for ticker in attr_ex.state["companies"].keys():
		var info := SmaAttribution.explain_today(attr_ex.state, String(ticker))
		check(String(info.get("key", "")).begins_with("attr."),
			"every instrument has a causal move attribution: %s" % ticker)

	# 1. ETF component drag attribution
	attr_ex.state["companies"]["SEMI"]["prevClose"] = float(attr_ex.state["companies"]["SEMI"]["last"])
	attr_ex.state["companies"]["NVDO"]["prevClose"] = float(attr_ex.state["companies"]["NVDO"]["last"])
	attr_ex.state["companies"]["NVDO"]["last"] = float(attr_ex.state["companies"]["NVDO"]["prevClose"]) * 0.85
	SmaEtfs.update_intraday(attr_ex.state["companies"], 0.0)
	attr_ex.state["companies"]["SEMI"]["last"] = float(attr_ex.state["companies"]["SEMI"]["fairValue"])
	var etf_attr := SmaAttribution.explain_today(attr_ex.state, "SEMI")
	eq(String(etf_attr["key"]), "attr.etfDrag", "ETF drop cites component drag")
	eq(String(etf_attr["params"].get("topTicker", "")), "NVDO", "SEMI drop cites NVDO as top drag")

	# 2. Corporate offering dilution attribution
	var day_now := int(attr_ex.state["dayIndex"])
	attr_ex.state["companies"]["BOEN"]["last"] = float(attr_ex.state["companies"]["BOEN"]["prevClose"]) * 0.94
	attr_ex.state["corporateActions"].push_front({
		"type": "offering", "ticker": "BOEN", "day": day_now, "ratio": 0.09, "impact": -0.06,
	})
	var corp_attr := SmaAttribution.explain_today(attr_ex.state, "BOEN")
	eq(String(corp_attr["key"]), "attr.corp.offering", "secondary offering drop cites dilution")

	# 3. Sector rotation pullback attribution
	attr_ex.state["companies"]["ADBA"]["last"] = float(attr_ex.state["companies"]["ADBA"]["prevClose"]) * 0.97
	attr_ex.state["sectorFactors"]["technology"] = -0.002
	var sec_attr := SmaAttribution.explain_today(attr_ex.state, "ADBA")
	eq(String(sec_attr["key"]), "attr.sectorPullback", "sector selloff cites sector rotation pullback")

	# 4. Historical candle catalyst map covers past earnings dates
	var cat_map := SmaAttribution.candle_catalyst_map(attr_ex.state, "AMDO")
	check(not cat_map.is_empty(), "historical K-line catalyst map contains past earnings dates")
