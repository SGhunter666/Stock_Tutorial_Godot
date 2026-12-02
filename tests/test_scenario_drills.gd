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
