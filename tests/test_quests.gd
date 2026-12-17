extends "res://tests/test_base.gd"


func run() -> void:
	var q := SmaQuests.create_state()
	var s := {"tradeCount":3,"day":3,"limitFill":true,"duelsDone":1}
	var first := SmaQuests.evaluate(q,s)
	eq(q.currentChapter,1,"pure evaluation")
	eq(first.chapterAdvancedTo,2,"trade route")
	eq(first.completedSideQuests.size(),2,"patience and duel")
	s.merge({"mandatesDone":1,"studioStaffCount":1,"protected":true,"lowRiskDelivery":true})
	var second := SmaQuests.evaluate(first.state,s)
	eq(second.chapterAdvancedTo,3,"client delivery")
	s.merge({"fundActive":true,"seen":{"client_trust":true,"crisis_eve":true},"reportsCount":5,
		"journal":true,"macroViewed":true,"crossAsset":true,"backtest":true,"liveBots":1})
	s.day = 35
	var third := SmaQuests.evaluate(second.state,s)
	eq(third.chapterAdvancedTo,4,"fund route without courses")
	eq(third.endingCompass.quantDepth,60,"quant compass")
	for row in third.state.sideQuests.values():
		eq(row.status,"completed","side quest")
	var again := SmaQuests.evaluate(third.state,s)
	check(not again.changed and again.completedSideQuests.is_empty() and again.newSteps.is_empty(),"idempotent")
	eq(SmaQuests.evaluate({},{"blackFridayDone":true}).state.currentChapter,4,"restore storm")
	eq(SmaQuests.evaluate({},{"day":55,"careerRank":5,"graduated":true}).state.currentChapter,5,"solo graduation")
	eq(SmaQuests.evaluate({},{"u32":true}).state.currentChapter,4,"academy route")
	check(SmaQuests.is_valid(JSON.parse_string(JSON.stringify(third.state))),"JSON round trip")
