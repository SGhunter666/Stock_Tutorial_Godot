## Challenge lifecycle and metric rules.
extends "res://tests/test_base.gd"


func _academy_with(unit_ids: Array) -> Dictionary:
	var state := SmaAcademy.create_state()
	for unit_id in unit_ids:
		SmaAcademy.ensure_unit(state, String(unit_id))["completed"] = true
	return state


func run() -> void:
	describe("challenge-catalog")
	eq(SmaChallenges.DEFS.size(), 14, "fourteen challenge definitions")
	eq(SmaChallenges.by_id("hedger").get("unlockUnit", ""), "u30", "hedger unlocks at u30")
	eq(SmaChallenges.by_id("missing").is_empty(), true, "unknown challenge returns empty")

	describe("challenge-locking")
	var blocked := SmaChallenges.create_state()
	var academy := _academy_with(["u3"])
	eq(bool(SmaChallenges.start(blocked, academy, "riskManager", 0, 100000.0).get("ok", false)),
		false, "locked challenge cannot start")
	var started := SmaChallenges.start(blocked, academy, "firstProfit", 2, 100000.0)
	eq(bool(started.get("ok", false)), true, "unlocked challenge starts")
	eq(int(blocked["active"]["startDay"]), 2, "start day recorded")
	approx(float(blocked["active"]["startEquity"]), 100000.0, 0.001, "start equity recorded")
	eq(bool(SmaChallenges.start(blocked, academy, "firstProfit", 3, 100000.0).get("ok", false)),
		false, "only one active challenge at a time")

	describe("challenge-metrics")
	var exchange := SmaExchange.new("challenge-test")
	var state := SmaChallenges.create_state()
	SmaChallenges.start(state, academy, "firstProfit", int(exchange.state["dayIndex"]),
		exchange.equity())
	var buy := exchange.submit_order({"ticker": "APLA", "side": "buy", "type": "market",
		"qty": 10})
	eq(bool(buy.get("ok", false)), true, "challenge trade accepted")
	var sell := exchange.submit_order({"ticker": "APLA", "side": "sell", "type": "market",
		"qty": 10})
	eq(bool(sell.get("ok", false)), true, "closing trade accepted")
	var metrics := SmaChallenges.metrics(state, exchange)
	eq(int(metrics["trades"]), 2, "both stock fills counted")
	eq(int(metrics["allRound"]), 0, "stock-only run is not all-round")

	describe("challenge-completion")
	state["active"]["startEquity"] = SmaFormat.round_to(exchange.equity() * 0.9, 2)
	var done := SmaChallenges.check(state, academy, exchange)
	eq(String(done.get("status", "")), "completed", "target and trade count complete the run")
	eq(state["active"].is_empty(), true, "active run cleared after completion")
	eq(state["completed"].has("firstProfit"), true, "completed challenge recorded")
	check(int(academy["xp"]) > 0, "completion awards XP")

	describe("challenge-timeout")
	var timeout_state := SmaChallenges.create_state()
	SmaChallenges.start(timeout_state, academy, "firstProfit", 0, 100000.0)
	exchange.state["dayIndex"] = 30
	var timeout := SmaChallenges.check(timeout_state, academy, exchange)
	eq(String(timeout.get("status", "")), "failed", "deadline fails the run")
	eq(timeout_state["failed"].has("firstProfit"), true, "failed challenge recorded")

	describe("challenge-new-metrics")
	var extra := SmaExchange.new("challenge-extra")
	var extra_state := SmaChallenges.create_state()
	SmaChallenges.start(extra_state, exchange_academy(), "dividendCollector", 0,
		extra.equity())
	extra.state["account"]["trades"] = [
		{"ticker": "MKT", "action": "openLong", "side": "buy", "day": 1,
			"qty": 5, "price": 100.0},
		{"ticker": "APLA", "action": "openShort", "side": "short", "day": 1,
			"qty": 2, "price": 100.0},
	]
	extra.state["account"]["dividends"] = [{"day": 1, "amount": 10.0}]
	extra.state["account"]["bonds"] = [{"id": "gov2"}]
	extra.state["account"]["positions"] = {"APLA": {"qty": 10, "avgCost": 100.0}}
	var extra_metrics := SmaChallenges.metrics(extra_state, extra)
	eq(int(extra_metrics["etfTrades"]), 1, "ETF fills counted")
	eq(int(extra_metrics["shortTrades"]), 1, "short fills counted")
	eq(int(extra_metrics["dividends"]), 1, "dividend rows counted")
	eq(int(extra_metrics["openPositions"]), 1, "open positions counted")
	eq(int(extra_metrics["multiAsset"]), 1, "non-equity position detected")
	check(float(extra_metrics["cashRatio"]) > 0.0, "cash ratio is reported")

	describe("challenge-structure")
	var hedge_state := SmaChallenges.create_state()
	var hedge_academy := _academy_with(["u30"])
	SmaChallenges.start(hedge_state, hedge_academy, "hedger", 0, 100000.0)
	exchange.state["account"]["positions"]["APLA"] = {"qty": 100, "avgCost": 100.0}
	exchange.state["account"]["futures"] = [{"ticker": "APLA", "side": "short", "qty": 1}]
	eq(int(SmaChallenges.metrics(hedge_state, exchange)["hedge"]), 1,
		"long stock plus short future is a hedge")

	var income_state := SmaChallenges.create_state()
	SmaChallenges.start(income_state, exchange_academy(), "incomeDesk", 0, 100000.0)
	exchange.state["account"]["options"] = [{
		"type": "call", "ticker": "APLA", "qty": -1, "strike": 200.0, "expiryDay": 9,
	}]
	eq(int(SmaChallenges.metrics(income_state, exchange)["income"]), 1,
		"covered call counts as income")
	exchange.state["account"]["options"] = [
		{"type": "call", "ticker": "APLA", "qty": 1, "strike": 200.0, "expiryDay": 9},
		{"type": "put", "ticker": "APLA", "qty": 1, "strike": 150.0, "expiryDay": 9},
	]
	eq(int(SmaChallenges.metrics(income_state, exchange)["volatility"]), 1,
		"same-expiry call and put count as a volatility position")


	describe("daily sprint invite")
	eq(SmaDailyChallenge.shared_date("2028-02-29"), "2028-02-29", "leap days can be shared")
	for bad in ["", "2026-02-29", "1900-02-29", "2026-12-32", "2026-00-12", "2026-1-01", "today", "2026-12-02/x"]:
		eq(SmaDailyChallenge.shared_date(bad), "", "invalid URL code is ignored")
	eq(SmaDailyChallenge.seed_for_code("  My+Code_25 "), "daily-mycode_25", "manual seed codes retain existing sanitization")
	var code := SmaWebIo.query_value("?locale=en&daily=2026%2D12%2D02&ignored=1", "daily")
	eq(code, "2026-12-02", "date query is decoded without reading adjacent parameters")
	eq(SmaWebIo.query_value("?notdaily=2026-12-02", "daily"), "", "only exact query names match")
	eq(SmaWebIo.share_url_for("https://game.example/sma/?locale=en#main", "daily", code),
		"https://game.example/sma/?daily=2026-12-02", "invite uses just the page path and encoded date")
	eq(SmaWebIo.share_url_for("https://game.example/sma", "custom key", "one&two"),
		"https://game.example/sma?custom%20key=one%26two", "query names and values are encoded")


func exchange_academy() -> Dictionary:
	return _academy_with(["u3", "u5", "u7", "u13", "u15", "u17", "u21", "u26",
		"u28", "u29", "u30", "u32"])
