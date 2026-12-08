extends "res://tests/test_base.gd"


func run() -> void:
	describe("rival events follow real session results")
	var rival := {"returnPct": 8.0, "marginCalled": false, "marginCallDay": -1}
	check(SmaRivals.next_activity(rival, 4.0, 2, {}).is_empty(), "lead does not fire before the third full session")
	check(SmaRivals.next_activity(rival, 4.01, 3, {}).is_empty(), "lead requires four percentage points")
	eq(SmaRivals.next_activity(rival, 4.0, 3, {}).get("kind"), "lead", "a qualifying lead is visible")
	check(SmaRivals.next_activity(rival, 0.0, 4, {SmaRivals.LEAD_DAY: 3}).is_empty(), "lead is announced once")
	rival["marginCalled"] = true
	rival["marginCallDay"] = 4
	eq(SmaRivals.next_activity(rival, 0.0, 5, {}).get("kind"), "margin", "a real closing call triggers the notice")
	check(SmaRivals.next_activity(rival, 0.0, 5, {SmaRivals.MARGIN_DAY: 5}).is_empty(), "saved marker prevents reannouncing a call")
	check(SmaRivals.next_activity(rival, 0.0, 6, {}).is_empty(), "old margin calls are not reported as new")

	describe("desk intelligence has stable priority and destinations")
	var context := {"rivalLead": true, "mandateWarning": true, "promotion": true,
		"marketEvent": true, "marketKind": "fomc", "fundRedemption": true}
	var cards := SmaOffice.intelligence(context)
	var routes := cards.map(func(card: Dictionary): return card["page"])
	eq(routes, ["news", "fund", "fund", "career", "dashboard", "news", "news"], "context order cannot reorder cards")
	eq(cards[5]["char"], "chen_xi", "data commentary uses Chen Xi")
	eq(cards[6]["char"], "lao_chen", "value commentary uses Lao Chen")
	check(SmaOffice.intelligence({}).is_empty(), "quiet floor presents no urgent card")
