class_name SmaMarketCatalysts
extends RefCounted

const TEMPLATES := [
	{"code": "short_report", "kind": "short_report", "ticker": "CONB"},
	{"code": "ma_arb", "kind": "ma_arb", "ticker": "VCFD"},
	{"code": "short_squeeze", "kind": "short_squeeze", "ticker": "TSLO"},
	{"code": "supply_shock", "kind": "supply_shock", "ticker": "TSMX"},
]


static func is_live_kind(kind: String) -> bool:
	return TEMPLATES.any(func(template): return template["kind"] == kind)


static func effect_for(state: Dictionary, ticker: String) -> Dictionary:
	var effect: Dictionary = state.get("catalystEffects", {}).get(ticker, {})
	return effect if int(effect.get("untilDay", -1)) >= int(state.get("dayIndex", 0)) else {}


static func phase_updates(state: Dictionary, active: Dictionary, template: Dictionary,
		slot: int, start_day: int) -> Array:
	var day := int(state["dayIndex"])
	var updates: Array = []
	for id in active.keys():
		var catalyst: Dictionary = active[id]
		if int(catalyst.get("nextDay", 0)) > day:
			continue
		updates.append(_next_phase(catalyst, day))
		if bool(catalyst.get("complete", false)):
			active.erase(id)
	if template.is_empty() or not is_live_kind(String(template["kind"])):
		return updates
	var id := "%d:%s" % [slot, template["code"]]
	if day != start_day or active.has(id):
		return updates
	var ticker := String(template["ticker"])
	var stock: Dictionary = state["companies"].get(ticker, {})
	if stock.is_empty() or bool(stock.get("delisted", false)):
		return updates
	var seed := "%s|%s" % [state.get("seed", "sim"), id]
	var opened := _begin(template, stock, day, SmaRng.new(seed))
	active[id] = opened["state"]
	updates.append(opened["update"])
	return updates


static func _begin(template: Dictionary, stock: Dictionary, day: int, rng: SmaRng) -> Dictionary:
	var ticker := String(template["ticker"])
	var kind := String(template["kind"])
	var start := float(stock["last"])
	var active := {"ticker": ticker, "kind": kind, "nextDay": day + 2, "basePrice": start,
		"splitFactor": float(stock.get("splitFactor", 1.0))}
	var moves: Array = []
	var offer := 0.0
	match kind:
		"short_report":
			var valuation := SmaFundamentals.live_valuation(ticker, start, day, float(stock.get("splitFactor", 1.0)))
			var revenue := maxf(1.0, float(valuation.get("revenue", 0.0)))
			var fcf_margin := float(valuation.get("freeCashFlow", 0.0)) / revenue
			active["weak"] = fcf_margin < rng.range_float(0.0, 0.07)
			moves.append(_move(ticker, rng.range_float(-14.0, -8.0), day + 1, 1.65, 0.68))
		"ma_arb":
			var premium := rng.range_float(20.0, 28.0)
			offer = SmaFormat.round_to(start * (1.0 + premium / 100.0), 2)
			active["offer"] = offer
			active["clears"] = rng.next() >= 0.30
			active["nextDay"] = day + 3
			moves.append(_move(ticker, premium - rng.range_float(4.0, 7.0), day + 2, 1.25, 0.9))
		"short_squeeze":
			active["nextDay"] = day + 1
			active["remainingPulses"] = 2
			active["pulsePct"] = rng.range_float(4.0, 9.0)
			moves.append(_move(ticker, rng.range_float(10.0, 15.0), day + 2, 1.5, 0.8, 0.38, 0.18))
		"supply_shock":
			var negative := rng.range_float(-10.0, -6.0)
			moves.append(_move(ticker, negative, day + 1, 1.45, 0.76))
			moves.append(_move("INTL", -negative * 0.64, day + 1, 1.22, 0.9))
			moves.append(_move("ASMX", -negative * 0.48, day + 1, 1.22, 0.9))
			moves.append(_move("NVDO", negative * 0.64, day + 1, 1.3, 0.82))
			moves.append(_move("APLA", negative * 0.42, day + 1, 1.25, 0.84))
	return {"state": active, "update": {"kind": kind, "ticker": ticker,
		"headline": "%s_open" % kind, "moves": moves, "offer": offer, "settled": false}}


static func _next_phase(catalyst: Dictionary, day: int) -> Dictionary:
	var kind := String(catalyst["kind"])
	var ticker := String(catalyst["ticker"])
	var moves: Array = []
	var outcome := ""
	var done := true
	match kind:
		"short_report":
			var supported := bool(catalyst["weak"])
			outcome = "confirmed" if supported else "rebutted"
			moves.append(_move(ticker, -10.0 if supported else 13.0, day, 1.2, 0.85))
		"ma_arb":
			var clears := bool(catalyst["clears"])
			outcome = "approved" if clears else "blocked"
			var move := _move(ticker, 0.0, day, 1.12, 0.92)
			move["target"] = float(catalyst["offer"]) if clears else float(catalyst["basePrice"]) * 0.98
			move["splitFactor"] = catalyst["splitFactor"]
			moves.append(move)
		"short_squeeze":
			var left := int(catalyst["remainingPulses"]) - 1
			catalyst["remainingPulses"] = left
			catalyst["nextDay"] = day + 1
			done = left == 0
			outcome = "peak" if done else "pulse"
			moves.append(_move(ticker, float(catalyst["pulsePct"]), day, 1.5, 0.8, 0.38, 0.18))
		"supply_shock":
			outcome = "restart"
			moves.append(_move(ticker, 4.0, day))
			moves.append(_move("APLA", 2.8, day))
			moves.append(_move("NVDO", 3.2, day))
			moves.append(_move("ASMX", -2.0, day))
			moves.append(_move("INTL", -2.5, day))
	catalyst["complete"] = done
	return {"kind": kind, "ticker": ticker, "headline": "%s_%s" % [kind, outcome],
		"moves": moves, "offer": float(catalyst.get("offer", 0.0)), "settled": done}


static func _move(ticker: String, pct: float, until: int, spread: float = 1.0, depth: float = 1.0,
		ask_depth: float = 1.0, borrow_add: float = 0.0) -> Dictionary:
	return {"ticker": ticker, "pct": pct, "untilDay": until, "spreadMult": spread, "depthMult": depth,
		"askDepthMult": ask_depth, "borrowAdd": borrow_add}
