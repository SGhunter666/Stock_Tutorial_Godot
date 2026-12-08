extends "res://tests/test_base.gd"


static func exam_answers(exam: Dictionary, limit: int = 20) -> Dictionary:
	var answers := {}
	for question: Dictionary in exam["questions"].slice(0, limit):
		var correct: Variant = question.get("answer")
		if question["type"] == "single":
			correct = question["correctIds"][0]
		elif question["type"] == "multi":
			correct = question["correctIds"]
		answers[question["id"]] = correct
	return answers


func run() -> void:
	describe("six license exams")
	var academy := SmaAcademy.create_state()
	for id: String in SmaAcademy.LICENSES:
		var quiz := SmaAcademy.build_license_exam(id)
		eq(quiz["questions"].size(), 20, id + " question count")
		eq(SmaAcademy.submit_license_exam(academy, id, exam_answers(quiz, 16))["passed"],
			false, id + " 80% does not pass")
		eq(SmaAcademy.submit_license_exam(academy, id, exam_answers(quiz, 17))["passed"],
			true, id + " exactly 85% passes")
		check(SmaAcademy.has_license(SmaAcademy.normalize_state(academy), id), id + " persistence")
	for tool: String in ["order.limit", "trade.short", "trade.margin", "market.depth", "options.trade", "trade.futures"]:
		check(SmaAcademy.is_tool_unlocked(academy, tool, 0), tool + " unlocked in advance")
	eq(SmaAcademy.market_lock_info(academy, "HLTH", "healthcare")["locked"], false, "healthcare early access")
	var legacy := SmaAcademy.create_state()
	legacy.erase("licenses")
	for id: String in ["u1", "u2", "u3", "u4", "b2", "b4"]:
		legacy["units"][id]["completed"] = true
	check(SmaAcademy.has_license(SmaAcademy.normalize_state(legacy), "seat"), "retroactive seat")
	check(SmaAcademy.has_license(SmaAcademy.normalize_state(legacy), "steward"), "retroactive two branches")
	var exchange := SmaExchange.new("license-regression")
	approx(exchange._execution_fee(10000.0, "stock"), 1.0, 0.001, "stock base fee")
	exchange.state["licensedStocks"] = true
	exchange.state["licensedOptions"] = true
	exchange.state["licensedBorrow"] = true
	approx(exchange._execution_fee(10000.0, "stock"), 0.9, 0.001, "stock discount")
	approx(exchange._execution_fee(10000.0, "option"), 0.85, 0.001, "option discount")
	approx(exchange._execution_fee(0.01, "stock"), 0.01, 0.001, "positive fee floor")
	approx(SmaMargin.current_borrow_fee(exchange.state, "APLA"),
		SmaMargin.borrow_fee_rate(SmaCompanyCatalog.get_company("APLA")) * 0.85, 0.00001, "borrow discount")

	describe("studio payroll and fund transfer")
	var wallet := SmaWallet.create_state()
	var fund := SmaFund.create_state()
	check(not SmaFund.hire_studio(fund, wallet, "risk", 2, 0)["ok"], "rank gate")
	check(SmaFund.hire_studio(fund, wallet, "trader", 3, 0)["ok"], "trader hired")
	check(SmaFund.hire_studio(fund, wallet, "quant", 3, 0)["ok"], "quant hired")
	eq(wallet["cash"], 0.0, "payroll paid out of wallet")
	check(not SmaFund.hire_studio(fund, wallet, "risk", 3, 0)["ok"], "two seat cap")
	fund = SmaFund.normalize_state(fund, 21)
	eq(fund["studioTeam"].size(), 2, "studio save normalization")
	SmaFund.advance_studio_payroll(fund["studioTeam"], wallet, 21)
	SmaFund.advance_studio_payroll(fund["studioTeam"], wallet, 21)
	eq(wallet["debt"], 1500.0, "one payroll renewal")
	var founded := SmaFund.setup("Studio Fund", "longOnly", "balanced", SmaFund.AUM_OPTIONS[1],
		0.025, 0.2, "index", 0.0, false, "none", 25, "studio-test", 100.0, true)["fund"] as Dictionary
	SmaFund.transfer_studio_team(fund, founded)
	eq(founded["employees"].size(), 2, "staff transfer to fund")
	eq(founded["managementRate"], 0.025, "steward negotiation rate")
	check(float(founded["clients"][0]["trust"]) >= 58.0 * 1.15, "steward initial trust")
	eq(wallet["debt"], 1500.0, "transfer does not repeat payroll")

	describe("advanced mandate")
	var mandate := SmaMandate.create_state()
	check(SmaMandate.start(mandate, 15, 0.0, SmaMandate.ADVANCED_ID)["ok"], "advanced signing")
	eq(mandate["capital"], 120000.0, "advanced capital")
	var quotes := {"APLA": {"last": 100.0, "ask": 100.0, "bid": 100.0}}
	check(not SmaMandate.buy(mandate, quotes, "APLA", 430, 15)["ok"], "35% position cap")
	check(SmaMandate.buy(mandate, quotes, "APLA", 120, 15)["ok"], "buy diversified weight")
	check(SmaMandate.is_valid(mandate), "advanced save valid")
	var result := SmaMandate.apply_close(mandate, quotes, 25)
	eq(result["event"], "completed", "advanced completion")
	eq(result["payout"], 720.0, "advanced fee")
	check(not SmaMandate.apply_close(mandate, quotes, 26)["changed"], "no second payout")
