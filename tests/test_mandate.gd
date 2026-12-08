extends "res://tests/test_base.gd"


func run() -> void:
	describe("mandate-lifecycle-and-limits")
	var m := SmaMandate.create_state()
	eq(String(m["status"]), "none", "mandate begins unsigned")
	check(SmaMandate.is_valid({}), "empty mandate dict is valid for legacy saves")
	check(SmaMandate.is_valid(m), "fresh mandate passes validation")
	check(not SmaMandate.is_valid({"status": "bogus"}), "invalid status rejected")
	check(not SmaMandate.is_valid({"status": "active", "cash": -5.0}), "negative cash rejected")
	check(not SmaMandate.is_valid({"status": "active", "positions": {"APLA": {"qty": 0, "avgCost": 100.0}}}),
		"zero-qty position rejected")

	var started := SmaMandate.start(m, 4)
	check(bool(started.get("ok", false)), "mandate signs on Day 05 (index 4)")
	eq(String(m["status"]), "active", "status flips to active")
	approx(float(m["cash"]), 50000.0, 0.01, "mandate starts with $50,000 cash")
	eq(int(m["endDay"]), 14, "10-session maturity on day index 14")
	check(not bool(SmaMandate.start(m, 4).get("ok", false)), "cannot double-sign active mandate")

	var quotes := {
		"APLA": {"last": 100.0, "bid": 99.9, "ask": 100.0},
		"MSFY": {"last": 100.0, "bid": 99.9, "ask": 100.0},
		"JNJX": {"last": 100.0, "bid": 99.9, "ask": 100.0},
	}
	var cap_fail := SmaMandate.buy(m, quotes, "APLA", 201, 4)
	check(not bool(cap_fail.get("ok", false)), "single-stock order above 40% cap rejected")
	eq(String(cap_fail.get("error", "")), "mandate.errorPositionCap", "position cap error key returned")

	var b1 := SmaMandate.buy(m, quotes, "APLA", 200, 4)
	check(bool(b1.get("ok", false)), "40% order fills cleanly")
	approx(float(m["cash"]), 29999.0, 0.01, "cash reflects purchase + $1 fee")
	var b2 := SmaMandate.buy(m, quotes, "MSFY", 199, 4)
	check(bool(b2.get("ok", false)), "second order within 40% cap (post-$1 fee NAV) fills cleanly")
	var floor_fail := SmaMandate.buy(m, quotes, "JNJX", 60, 4)
	check(not bool(floor_fail.get("ok", false)), "order breaching 10% cash floor rejected")
	eq(String(floor_fail.get("error", "")), "mandate.errorCashFloor", "cash floor error key returned")

	var s1 := SmaMandate.sell(m, quotes, "APLA", 50, 4)
	check(bool(s1.get("ok", false)), "partial sell fills")
	eq(int(m["positions"]["APLA"]["qty"]), 150, "remaining shares updated")

	var snap := SmaMandate.metrics(m, quotes, 6)
	eq(int(snap["daysLeft"]), 8, "days remaining tracks maturity")
	eq(int(snap["positionsCount"]), 2, "two open positions reported")

	describe("mandate-completion-and-payout")
	quotes["APLA"]["last"] = 108.0
	quotes["MSFY"]["last"] = 105.0
	var mid := SmaMandate.apply_close(m, quotes, 6)
	eq(String(mid.get("event", "")), "marked", "mid-term close marks to market")
	check(not bool(SmaMandate.apply_close(m, quotes, 6).get("changed", false)), "duplicate same-day close ignored")
	var done := SmaMandate.apply_close(m, quotes, 14)
	eq(String(done.get("event", "")), "completed", "maturity close settles mandate")
	eq(String(m["status"]), "completed", "completed status stored")
	check(bool(m["metTarget"]), "positive return above +1% meets target")
	var profit := float(done["equity"]) - 50000.0
	approx(float(done["payout"]), SmaFormat.round_to(SmaMandate.BASE_FEE + profit * SmaMandate.PERF_FEE_RATE, 2),
		0.01, "base fee plus 15% performance fee computed")
	eq(int(done["xp"]), SmaMandate.PASS_XP + 60, "target bonus XP granted")
	eq(m["positions"].size(), 0, "positions liquidated on completion")

	describe("mandate-drawdown-breach-and-retry")
	var bm := SmaMandate.create_state()
	SmaMandate.start(bm, 4)
	var bq := {
		"APLA": {"last": 100.0, "bid": 100.0, "ask": 100.0},
		"MSFY": {"last": 100.0, "bid": 100.0, "ask": 100.0},
	}
	SmaMandate.buy(bm, bq, "APLA", 200, 4)
	SmaMandate.buy(bm, bq, "MSFY", 199, 4)
	bq["APLA"]["last"] = 88.0
	bq["MSFY"]["last"] = 88.0
	var breach := SmaMandate.apply_close(bm, bq, 5)
	eq(String(breach.get("event", "")), "breached", "drop beyond 8% triggers early redemption")
	eq(String(bm["status"]), "breached", "status set to breached")
	approx(float(breach["payout"]), 0.0, 0.01, "no fee paid on breach")
	check(not bool(SmaMandate.start(bm, 5).get("ok", false)), "cannot retry on same day as breach")
	check(bool(SmaMandate.start(bm, 6).get("ok", false)), "probation retry allowed next day")
	eq(int(bm["attempts"]), 2, "attempt count increments on retry")
	eq(int(bm["trust"]), 65, "probation starts with reduced trust")

	describe("mandate-fund-graduation")
	bq["APLA"]["last"] = 100.0
	bq["APLA"]["ask"] = 100.0
	SmaMandate.buy(bm, bq, "APLA", 100, 6)
	bq["APLA"]["last"] = 110.0
	var grad := SmaMandate.close_for_fund(bm, bq, 7)
	check(bool(grad.get("graduated", false)), "active mandate graduates into formal fund")
	eq(String(bm["status"]), "graduated", "status updated to graduated")
	check(float(grad["payout"]) > 0.0, "earned performance fee settled on graduation")

	var restored := SmaMandate.normalize_state(bm, 7)
	eq(String(restored["status"]), "graduated", "normalized state preserves graduated status")

	describe("rivals-opening-preview-apla-consistency")
	var legacy_ex := SmaExchange.new("rival-apla-check", 100000.0, 1.0)
	var legacy_gu := SmaRivals.gu_yan_snapshot(legacy_ex.state, 100000.0)
	check(not legacy_gu["holdings"].has("APLA"), "legacy careers keep Gu Yan's original basket")
	legacy_ex.state["openingPreview"] = true
	var desk_gu_before := SmaRivals.gu_yan_snapshot(legacy_ex.state, 100000.0)
	check(desk_gu_before["holdings"].has("APLA"), "opening desk puts APLA in Gu Yan's visible holdings")
	var apla: Dictionary = legacy_ex.state["companies"]["APLA"]
	apla["last"] = float(apla["last"]) * 1.10
	var desk_gu_after := SmaRivals.gu_yan_snapshot(legacy_ex.state, 100000.0)
	check(float(desk_gu_after["equity"]) > float(desk_gu_before["equity"]),
		"Gu Yan's leveraged equity reacts to APLA's price move")
