extends "res://tests/test_base.gd"


func run() -> void:
	describe("macro-visualization")
	var normal := SmaMacro.yield_curve_points({"policyRate": 2.0, "yield2": 2.4, "yield10": 3.1})
	eq(normal["yields"].size(), 6, "yield curve has six standard maturities")
	check(not normal["inverted"], "normal 2-to-10 curve")
	for i in range(1, 6):
		ge(float(normal["yields"][i]), float(normal["yields"][i - 1]), "normal curve slopes up")
	var inverted := SmaMacro.yield_curve_points({"policyRate": 5.0, "yield2": 5.1, "yield10": 3.8})
	check(inverted["inverted"], "2-year yield above the 10-year yield is inverted")
	approx(float(inverted["spread2s10s"]), -1.3, 0.0001, "spread is 10-year less 2-year")
	var history := SmaMacro.macro_history_series(145, "cycle")
	eq(history, SmaMacro.macro_history_series(145, "cycle"), "cycle is deterministic")
	for key in ["policyRates", "inflations", "yield10s"]:
		eq(history[key].size(), 121, "inclusive day bounds")
	eq(SmaMacro.macro_history_series(3, "cycle")["policyRates"].size(), 4, "early career clamps to day zero")
	var day0 := SmaMacro.macro_history_series(0, "cycle")
	eq(day0["policyRates"].size(), 1, "day zero history returns the opening macro point")
	eq(day0["startDate"], day0["endDate"], "day zero start and end dates match")
	var rows := SmaMacro.regime_sector_tilt({"policyRate": 6.0})
	eq(rows.size(), 11, "all sectors appear once")
	eq(rows.front()["sector"], "financials", "financials benefit from the high rate fixture")
	eq(rows.back()["sector"], "realestate", "rate-sensitive real estate trails in the high rate fixture")
	var inversions := 0
	for day in 240:
		if SmaMacro.yield_curve_points(SmaMacro.world(day, "sim-exchange-v1"))["inverted"]:
			inversions += 1
	check(inversions > 0 and inversions < 240, "the standard career seed exhibits both curve regimes")
