extends "res://tests/test_base.gd"


func run() -> void:
	describe("event jump priority and limits")
	var events := {}
	var priority := SmaFastForward.PRIORITY.duplicate()
	priority.reverse()
	for reason: String in priority:
		events[reason] = {"value": reason}
		var stop := SmaFastForward.result(events, 2, -12.3456, 10)
		eq(stop["stopReasonKey"], "jump.reason." + reason, "select highest-priority reason")
		eq(stop["stopParams"], {"value": reason}, "keep the selected reason's parameters")
		eq(stop["daysAdvanced"], 2, "report sessions advanced")
		approx(float(stop["equityDelta"]), -12.35, 0.001, "round marked equity change")
		check(SmaFastForward.is_valid_result(stop), "a produced result can be loaded")
	eq(SmaFastForward.day_limit(42), 10, "cap jumps at ten sessions")
	eq(SmaFastForward.day_limit(0), 1, "allow at least one session")
	check(SmaFastForward.result({}, 9, 0.0, 99).is_empty(), "a quiet ninth day continues")
	eq(SmaFastForward.result({}, 10, 0.0, 99)["stopReasonKey"], "jump.reason.quiet", "stop at the cap")
	eq(SmaFastForward.result(events, 0, 0.0, 10, true)["stopReasonKey"], "jump.reason.cancelled", "explicit cancellation wins")
	check(SmaFastForward.meets_daily_move(-3.0, 3.0), "loss at threshold stops")
	check(SmaFastForward.meets_daily_move(3.0, 3.0), "gain at threshold stops")
	check(not SmaFastForward.meets_daily_move(2.99, 3.0), "less than threshold continues")
	check(not SmaFastForward.meets_daily_move(50.0, 0.0), "disabled threshold continues")
	check(SmaFastForward.is_move_setting(3), "legacy JSON numeric threshold is valid")
	check(not SmaFastForward.is_move_setting("3"), "reject a nonnumeric threshold")
	check(not SmaFastForward.is_move_setting(INF), "reject an infinite threshold")
	check(not SmaFastForward.is_valid_result({"stopReasonKey": "jump.reason.quiet", "stopParams": []}), "reject corrupt result")
