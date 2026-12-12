extends "res://tests/test_base.gd"


func _play(id: String, choice: String, attempt: int = 1) -> Dictionary:
	var run := SmaScenarioDrills.create(id, attempt)
	check(SmaScenarioDrills.choose(run, choice), "scenario choice can start")
	for step in range(6):
		check(SmaScenarioDrills.advance(run), "the six revealed phases advance")
	check(bool(run["done"]) and not SmaScenarioDrills.advance(run), "finished scenario cannot advance again")
	return run


func run() -> void:
	describe("replayable trading drills")
	for id in SmaScenarioDrills.DRILLS:
		var choice: String = SmaScenarioDrills.DRILLS[id]["choices"][0]
		var first := _play(id, choice)
		var second := _play(id, choice, 2)
		eq(first["equityHistory"], second["equityHistory"], "the same choice uses the same deterministic path")
		eq(first["fills"], second["fills"], "same-path fill prices are deterministic")
	var heavy := _play("iv_crush", "heavy_call")
	var light := _play("iv_crush", "light_stock", 2)
	check(heavy["cash"] < SmaScenarioDrills.INITIAL_EQUITY and light["cash"] > heavy["cash"],
		"despite the price rise, the short-dated call underperforms a light stock position")
	var hard_hold := _play("squeeze_night", "hold_short")
	var hedge := _play("squeeze_night", "hedge_call", 2)
	check(hard_hold["forced"] and not hedge["forced"] and hedge["cash"] > hard_hold["cash"],
		"the protective call prevents the drill's margin liquidation")
	var market := _play("flash_liquidity", "market_exit")
	var limit := _play("flash_liquidity", "staged_limit", 2)
	check(market["cost"] > limit["cost"], "a large market exit incurs more execution costs in a thin book")
	var legacy := SmaAcademy.normalize_state({})
	check(SmaScenarioDrills.attempts(legacy, "iv_crush").is_empty(), "old careers have no synthesized drill attempts")
	check(SmaScenarioDrills.record_attempt(legacy, heavy) and SmaScenarioDrills.record_attempt(legacy, light),
		"both completed attempts can be saved")
	var loaded := SmaAcademy.normalize_state(JSON.parse_string(JSON.stringify(legacy)))
	var attempts := SmaScenarioDrills.attempts(loaded, "iv_crush")
	eq(attempts.size(), 2, "two attempts survive a save round trip")
	eq(attempts[0]["choice"], "heavy_call", "opening strategy survives a reload")
	eq(SmaScenarioDrills.drill_for_unit("u4"), "flash_liquidity", "u4 maps to flash liquidity drill")
	eq(SmaScenarioDrills.drill_for_unit("u17"), "squeeze_night", "u17 maps to squeeze night drill")
	eq(SmaScenarioDrills.drill_for_unit("u21"), "iv_crush", "u21 maps to IV crush drill")
	eq(SmaScenarioDrills.drill_for_unit("u1"), "", "unmapped unit returns empty drill id")
	eq(SmaScenarioDrills.completed_count(loaded), 1, "completed count tracks unique drills completed")
	SmaScenarioDrills.record_attempt(loaded, hedge)
	eq(SmaScenarioDrills.completed_count(loaded), 2, "completed count increments for a second distinct drill")

	describe("twelve drills, isolated risk controls, academy XP and attempt history")
	eq(SmaScenarioDrills.DRILLS.size(), 12, "twelve independent drills")
	var leveraged := _play("margin_cascade", "hold_margin")
	var deleveraged := _play("margin_cascade", "deleverage_half", 2)
	check(leveraged["forced"] and not deleveraged["forced"], "only the uncut leveraged position is forced out")
	var heavy_merger := _play("merger_break", "heavy_arb")
	var protected_merger := _play("merger_break", "sized_arb_put", 2)
	check(float(protected_merger["maxDrawdown"]) < float(heavy_merger["maxDrawdown"]) * 0.65,
		"small protected deal position has substantially lower drawdown")
	var value_trap := _play("value_trap", "all_in_yield")
	var value_caution := _play("value_trap", "check_fcf_skip", 2)
	check(value_caution["cash"] > value_trap["cash"], "lighter exposure survives the dividend cut")
	var stop_honored := _play("stop_discipline", "honor_stop")
	var stop_avg_down := _play("stop_discipline", "average_down", 2)
	check(float(stop_honored["equityHistory"][-1]) > float(stop_avg_down["equityHistory"][-1])
		and float(stop_honored["maxDrawdown"]) < float(stop_avg_down["maxDrawdown"]),
		"honoring the stop beats averaging down into a breakdown")
	var chase_earnings := _play("earnings_trap", "chase_beat")
	var wait_earnings := _play("earnings_trap", "wait_confirmation", 2)
	var fade_earnings := _play("earnings_trap", "fade_exhaustion", 2)
	check(float(wait_earnings["equityHistory"][-1]) > float(chase_earnings["equityHistory"][-1])
		and float(fade_earnings["equityHistory"][-1]) > float(wait_earnings["equityHistory"][-1]),
		"chasing an exhausted earnings gap underperforms waiting or fading")
	var unhedged_put := _play("protective_put", "unhedged_hold")
	var shielded_put := _play("protective_put", "buy_put_shield", 2)
	check(float(shielded_put["maxDrawdown"]) < float(unhedged_put["maxDrawdown"]) * 0.65,
		"protective put substantially caps downside drawdown")
	check("margin_cascade" in SmaScenarioDrills.drills_for_unit("u18"), "shared lesson links both drills")
	check("earnings_trap" in SmaScenarioDrills.drills_for_unit("u11"), "u11 links both value trap and earnings trap")
	for pair in [["u3", "stop_discipline"], ["u9", "earnings_trap"], ["u10", "earnings_trap"],
			["u11", "value_trap"], ["u12", "value_trap"], ["u20", "margin_cascade"],
			["u15", "merger_break"], ["u23", "protective_put"], ["u25", "merger_break"],
			["u30", "protective_put"]]:
		eq(SmaScenarioDrills.drill_for_unit(pair[0]), pair[1], "new drill links to assigned unit")
	var reward_academy := SmaAcademy.create_state()
	for uid in ["u1", "u2"]:
		var up := SmaAcademy.ensure_unit(reward_academy, uid)
		up["completed"] = true
	SmaAcademy.ensure_unit(reward_academy, "u3")
	var xp0 := int(reward_academy["xp"])
	var r1 := SmaScenarioDrills.award_completion(reward_academy, stop_honored, 5)
	var expected_first_xp := SmaScenarioDrills.XP_FIRST_COMPLETE + SmaAcademy.XP_PRACTICE
	eq(int(r1["xpGained"]), expected_first_xp, "first drill clear grants first-clear XP plus linked unit practice XP")
	eq(int(reward_academy["xp"]), xp0 + expected_first_xp, "academy XP increments")
	check(bool(reward_academy["units"]["u3"].get("practiceDone", false)), "drill marks unlocked linked unit practice done")
	var r1_dup := SmaScenarioDrills.award_completion(reward_academy, _play("stop_discipline", "honor_stop", 2), 5)
	eq(int(r1_dup["xpGained"]), 0, "replaying the same choice does not farm compare XP")
	var r2 := SmaScenarioDrills.award_completion(reward_academy, stop_avg_down, 5)
	eq(int(r2["xpGained"]), SmaScenarioDrills.XP_COMPARE_COMPLETE, "replaying a different choice grants compare XP once")
	var r3 := SmaScenarioDrills.award_completion(reward_academy, _play("stop_discipline", "trim_and_trail", 2), 5)
	eq(int(r3["xpGained"]), 0, "third replay awards no extra XP")
	var nine := SmaAcademy.create_state()
	for id: String in SmaScenarioDrills.DRILLS.keys().slice(0, 9):
		var chosen: String = SmaScenarioDrills.DRILLS[id]["choices"][0]
		var completed := _play(id, chosen)
		SmaScenarioDrills.record_attempt(nine, completed)
	var nine_restored := SmaAcademy.normalize_state(JSON.parse_string(JSON.stringify(nine)))
	eq(SmaScenarioDrills.completed_count(nine_restored), 9, "all completed drills survive a save round trip")
	var reinstated: Dictionary = SmaScenarioDrills.attempts(nine_restored, "margin_cascade")[0]
	eq(reinstated["equityHistory"], leveraged["equityHistory"], "attempt path survives a save round trip")
	reinstated.erase("equityHistory")
	eq(SmaScenarioDrills.attempt_curve("margin_cascade", reinstated),
		leveraged["equityHistory"], "legacy attempts without a saved curve are replayed deterministically")


	eq(SmaScenarioDrills.drills_for_unit("u24"), ["iv_crush", "short_vol_tail"], "preserve u24 precedence")
	eq(SmaScenarioDrills.drill_for_unit("u25"), "merger_break", "preserve u25 precedence")
	var specs := {
		"short_vol_tail": [["u24", "u25"], [100.0, 100.5, 99.8, 100.2, 84.0, 79.0, 81.5]],
		"rate_shock_duration": [["u13", "u14"], [100.0, 96.0, 91.5, 86.0, 82.0, 79.0, 78.5]],
		"overfit_backtest": [["u27", "u28", "u29"], [100.0, 102.0, 98.5, 101.8, 97.8, 101.2, 99.0]],
	}
	for id in specs:
		var spec: Dictionary = SmaScenarioDrills.DRILLS[id]
		eq(spec["units"], specs[id][0], "linked academy units")
		eq(spec["path"], specs[id][1], "six-phase reference path")
		var risky := _play(id, spec["choices"][0])
		var alternate := _play(id, spec["choices"][1], 2)
		var small := _play(id, spec["choices"][2], 2)
		check(risky["cash"] < minf(alternate["cash"], small["cash"]), "risk control protects capital: " + id)
		if id == "short_vol_tail":
			eq(spec["iv"], [0.24, 0.23, 0.24, 0.25, 0.68, 0.72, 0.62], "volatility shock")
			check(risky["forced"] and not alternate["forced"] and not small["forced"], "only naked puts liquidated")
			check(alternate["cash"] > small["cash"], "defined loss beats the unhedged single put here")
			check(alternate["equityHistory"].min() >= 9498.0, "spread loss capped by strike width plus fees")
		elif id == "rate_shock_duration":
			check(alternate["cash"] > small["cash"] and small["cash"] > 9700, "defensive and cash buffer compression")
		else:
			check(risky["cost"] > alternate["cost"] and risky["fills"].size() >= 6 and small["cash"] > alternate["cash"],
				"whipsaw costs exceed filtered rule and half size limits loss")
		SmaScenarioDrills.award_completion(nine_restored, risky)
		SmaScenarioDrills.award_completion(nine_restored, alternate)
		eq(SmaScenarioDrills.award_completion(nine_restored, alternate)["xpGained"], 0, "repeat is idempotent")
	var restored := SmaAcademy.normalize_state(JSON.parse_string(JSON.stringify(nine_restored)))
	eq(SmaScenarioDrills.completed_count(restored), 12, "twelve drills survive save round trip")
	for id in specs:
		eq(SmaScenarioDrills.attempts(restored, id).size(), 2, "both attempts persisted")
