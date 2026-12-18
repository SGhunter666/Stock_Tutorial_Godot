## Pure logic for Mr. Wang's early-career seed client mandate ($50,000 separate
## account unlocked on Day 05). Keeps client assets 100% separate from the
## player's personal trading ledger and enforces real drawdown and allocation rules.
## Zero UI dependencies.
class_name SmaMandate
extends RefCounted

const CLIENT_ID := "wang"
const ADVANCED_ID := "aurora"
const ADVANCED_CAPITAL := 120000.0
const CAPITAL := 50000.0
const MAX_DRAWDOWN_PCT := 8.0
const DURATION_DAYS := 10
const TARGET_RETURN_PCT := 1.0
const MAX_POSITION_WEIGHT := 0.40
const MIN_CASH_WEIGHT := 0.10
const BASE_FEE := 350.0
const PERF_FEE_RATE := 0.15
const PASS_XP := 180
const TRADE_FEE := 1.0
const MAX_TRADES := 60
const START_TRUST := 80
const VALID_STATUSES := ["none", "active", "completed", "breached", "graduated"]

const CLIENTS := [
	{
		"id": CLIENT_ID, "minRank": 1,
		"capital": CAPITAL, "drawdown": MAX_DRAWDOWN_PCT, "position": MAX_POSITION_WEIGHT,
		"cash": MIN_CASH_WEIGHT, "fee": BASE_FEE, "perfRate": PERF_FEE_RATE,
		"target": TARGET_RETURN_PCT, "days": DURATION_DAYS, "xp": PASS_XP,
		"titleKey": "mandate.activeTitle", "nameKey": "mandate.client.wang.name",
		"pitchKey": "desk.inviteBrief", "styleKey": "mandate.client.wang.style",
	},
	{
		"id": "sun_clinic", "minRank": 2,
		"capital": 90000.0, "drawdown": 9.0, "position": 0.35,
		"cash": 0.12, "fee": 620.0, "perfRate": 0.16,
		"target": 2.0, "days": 10, "xp": 230,
		"titleKey": "mandate.client.sun_clinic.title", "nameKey": "mandate.client.sun_clinic.name",
		"pitchKey": "mandate.client.sun_clinic.pitch", "styleKey": "mandate.client.sun_clinic.style",
	},
	{
		"id": ADVANCED_ID, "minRank": 2,
		"capital": ADVANCED_CAPITAL, "drawdown": 7.0, "position": 0.35,
		"cash": 0.15, "fee": 720.0, "perfRate": PERF_FEE_RATE,
		"target": 1.5, "days": DURATION_DAYS, "xp": 260,
		"titleKey": "mandate.auroraTitle", "nameKey": "mandate.client.aurora.name",
		"pitchKey": "mandate.auroraOffer", "styleKey": "mandate.client.aurora.style",
	},
	{
		"id": "zhao_tech", "minRank": 3,
		"capital": 160000.0, "drawdown": 12.0, "position": 0.45,
		"cash": 0.10, "fee": 950.0, "perfRate": 0.20,
		"target": 3.5, "days": 12, "xp": 320,
		"titleKey": "mandate.client.zhao_tech.title", "nameKey": "mandate.client.zhao_tech.name",
		"pitchKey": "mandate.client.zhao_tech.pitch", "styleKey": "mandate.client.zhao_tech.style",
	},
	{
		"id": "he_family", "minRank": 3,
		"capital": 220000.0, "drawdown": 6.0, "position": 0.30,
		"cash": 0.18, "fee": 1400.0, "perfRate": 0.15,
		"target": 1.8, "days": 14, "xp": 360,
		"titleKey": "mandate.client.he_family.title", "nameKey": "mandate.client.he_family.name",
		"pitchKey": "mandate.client.he_family.pitch", "styleKey": "mandate.client.he_family.style",
	},
	{
		"id": "fang_endow", "minRank": 4,
		"capital": 300000.0, "drawdown": 7.0, "position": 0.30,
		"cash": 0.15, "fee": 2000.0, "perfRate": 0.18,
		"target": 2.2, "days": 16, "xp": 420,
		"titleKey": "mandate.client.fang_endow.title", "nameKey": "mandate.client.fang_endow.name",
		"pitchKey": "mandate.client.fang_endow.pitch", "styleKey": "mandate.client.fang_endow.style",
	},
]


const RARE_TENDERS := [
	{
		"id": "tender_tech_wave", "minRank": 2, "rare": true,
		"capital": 140000.0, "drawdown": 10.0, "position": 0.40,
		"cash": 0.10, "fee": 1150.0, "perfRate": 0.22,
		"target": 3.0, "days": 10, "xp": 340,
		"ruleType": "sector_only", "ruleSectors": ["technology", "communication"],
		"ruleKey": "mandate.rule.tender_tech_wave",
		"titleKey": "mandate.tender.tender_tech_wave.title",
		"nameKey": "mandate.tender.tender_tech_wave.name",
		"pitchKey": "mandate.tender.tender_tech_wave.pitch",
		"styleKey": "mandate.tender.tender_tech_wave.style",
	},
	{
		"id": "tender_dividend_shield", "minRank": 2, "rare": true,
		"capital": 180000.0, "drawdown": 5.0, "position": 0.30,
		"cash": 0.15, "fee": 1450.0, "perfRate": 0.18,
		"target": 1.5, "days": 12, "xp": 380,
		"ruleType": "min_div", "ruleMinDiv": 0.015,
		"ruleKey": "mandate.rule.tender_dividend_shield",
		"titleKey": "mandate.tender.tender_dividend_shield.title",
		"nameKey": "mandate.tender.tender_dividend_shield.name",
		"pitchKey": "mandate.tender.tender_dividend_shield.pitch",
		"styleKey": "mandate.tender.tender_dividend_shield.style",
	},
	{
		"id": "tender_defensive_ex_tech", "minRank": 3, "rare": true,
		"capital": 240000.0, "drawdown": 6.0, "position": 0.30,
		"cash": 0.18, "fee": 1850.0, "perfRate": 0.20,
		"target": 1.8, "days": 14, "xp": 430,
		"ruleType": "sector_exclude", "ruleSectors": ["technology"],
		"ruleKey": "mandate.rule.tender_defensive_ex_tech",
		"titleKey": "mandate.tender.tender_defensive_ex_tech.title",
		"nameKey": "mandate.tender.tender_defensive_ex_tech.name",
		"pitchKey": "mandate.tender.tender_defensive_ex_tech.pitch",
		"styleKey": "mandate.tender.tender_defensive_ex_tech.style",
	},
	{
		"id": "tender_healthcare_alpha", "minRank": 3, "rare": true,
		"capital": 200000.0, "drawdown": 9.0, "position": 0.35,
		"cash": 0.12, "fee": 1600.0, "perfRate": 0.24,
		"target": 2.5, "days": 12, "xp": 410,
		"ruleType": "sector_only", "ruleSectors": ["healthcare", "consumer"],
		"ruleKey": "mandate.rule.tender_healthcare_alpha",
		"titleKey": "mandate.tender.tender_healthcare_alpha.title",
		"nameKey": "mandate.tender.tender_healthcare_alpha.name",
		"pitchKey": "mandate.tender.tender_healthcare_alpha.pitch",
		"styleKey": "mandate.tender.tender_healthcare_alpha.style",
	},
]


static func client_ids() -> Array[String]:
	var ids: Array[String] = []
	for c: Dictionary in CLIENTS:
		ids.append(String(c["id"]))
	for t: Dictionary in RARE_TENDERS:
		ids.append(String(t["id"]))
	return ids


static func client_def(client_id: String) -> Dictionary:
	for c: Dictionary in CLIENTS:
		if String(c["id"]) == client_id:
			return c
	for t: Dictionary in RARE_TENDERS:
		if String(t["id"]) == client_id:
			return t
	return CLIENTS[0]


static func is_rare_tender(client_id: String) -> bool:
	for t: Dictionary in RARE_TENDERS:
		if String(t["id"]) == client_id:
			return true
	return false


static func active_tenders(day: int, seed_str: String, rank: int,
		completed_clients: Array = []) -> Array[Dictionary]:
	var cycle := SmaMarketThemes.cycle_index(day)
	var pool: Array = []
	for t: Dictionary in RARE_TENDERS:
		if rank >= int(t["minRank"]) and not completed_clients.has(String(t["id"])):
			pool.append(t)
	if pool.size() <= 2:
		var small: Array[Dictionary] = []
		for p in pool:
			small.append(p)
		return small
	var indices: Array = []
	for i in pool.size():
		indices.append(i)
	var shuffled := SmaRng.new("%s|rare-tenders|%d" % [seed_str, cycle]).shuffled(indices)
	var picked: Array[Dictionary] = []
	for k in mini(2, shuffled.size()):
		picked.append(pool[int(shuffled[k])])
	return picked


static func rule_check(client_id: String, company_meta: Dictionary) -> Dictionary:
	if company_meta.is_empty():
		return {"ok": true}
	var spec := client_def(client_id)
	var rtype := String(spec.get("ruleType", ""))
	if rtype == "":
		return {"ok": true}
	var sector := String(company_meta.get("sector", ""))
	match rtype:
		"sector_only":
			var allowed: Array = spec.get("ruleSectors", [])
			if not allowed.has(sector):
				return {"ok": false, "error": "mandate.errorRuleSectorOnly"}
		"sector_exclude":
			var banned: Array = spec.get("ruleSectors", [])
			if banned.has(sector):
				return {"ok": false, "error": "mandate.errorRuleSectorExclude"}
		"min_div":
			var min_div := float(spec.get("ruleMinDiv", 0.015))
			var div_val := float(company_meta.get("div", 0.0))
			if div_val + 0.00001 < min_div:
				return {"ok": false, "error": "mandate.errorRuleMinDiv"}
	return {"ok": true}


static func roster_for_rank(rank: int, completed_clients: Array = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in CLIENTS:
		var cid := String(c["id"])
		if cid == CLIENT_ID:
			continue
		if rank >= int(c["minRank"]) and not completed_clients.has(cid):
			out.append(c)
	return out


static func terms(client_id: String) -> Dictionary:
	var c := client_def(client_id)
	return {
		"capital": float(c["capital"]), "drawdown": float(c["drawdown"]),
		"position": float(c["position"]), "cash": float(c["cash"]),
		"fee": float(c["fee"]), "perfRate": float(c.get("perfRate", PERF_FEE_RATE)),
		"target": float(c["target"]), "days": int(c["days"]), "xp": int(c["xp"]),
		"minRank": int(c["minRank"]),
	}


static func create_state() -> Dictionary:
	return {
		"pendingOrders": [], "nextOrderId": 1,
		"status": "none",
		"clientId": CLIENT_ID,
		"capital": CAPITAL,
		"cash": 0.0,
		"positions": {},
		"trades": [],
		"startDay": -1,
		"endDay": -1,
		"endedDay": -1,
		"lastCloseDay": -1,
		"peakEquity": CAPITAL,
		"maxDrawdownPct": 0.0,
		"trust": START_TRUST,
		"feesPaid": 0.0,
		"realizedPnl": 0.0,
		"finalEquity": CAPITAL,
		"returnPct": 0.0,
		"payout": 0.0,
		"xpAwarded": 0,
		"metTarget": false,
		"attempts": 0,
		"completedCount": 0,
		"completedClients": [],
	}


static func is_valid(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	var data: Dictionary = raw
	if data.is_empty():
		return true
	var status: Variant = data.get("status", "none")
	if not status is String or not status in VALID_STATUSES:
		return false
	if String(data.get("clientId", CLIENT_ID)) not in client_ids():
		return false
	if data.has("completedClients"):
		var cc: Variant = data["completedClients"]
		if not cc is Array:
			return false
		for entry: Variant in cc:
			if not entry is String or not String(entry) in client_ids():
				return false
	for key in ["capital", "cash", "peakEquity", "maxDrawdownPct", "feesPaid",
			"realizedPnl", "finalEquity", "returnPct", "payout"]:
		if data.has(key):
			var v: Variant = data[key]
			if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(v)):
				return false
	for key in ["capital", "cash", "peakEquity", "maxDrawdownPct", "feesPaid",
			"finalEquity", "payout"]:
		if data.has(key) and float(data[key]) < 0.0:
			return false
	for key in ["startDay", "endDay", "endedDay", "lastCloseDay", "trust",
			"xpAwarded", "attempts", "completedCount"]:
		if data.has(key):
			var v: Variant = data[key]
			if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(v)) \
					or float(v) != floorf(float(v)):
				return false
	if data.has("positions"):
		var pos: Variant = data["positions"]
		if not pos is Dictionary:
			return false
		for tk: Variant in pos:
			if not tk is String or not pos[tk] is Dictionary:
				return false
			var entry: Dictionary = pos[tk]
			var qty: Variant = entry.get("qty", 0)
			var avg: Variant = entry.get("avgCost", 0.0)
			if typeof(qty) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(qty)) \
					or float(qty) != floorf(float(qty)) or int(qty) <= 0:
				return false
			if typeof(avg) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(avg)) \
					or float(avg) <= 0.0:
				return false
	if data.has("trades") and not data["trades"] is Array:
		return false
	return true


static func normalize_state(raw: Variant, current_day: int = 0) -> Dictionary:
	var out := create_state()
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return out
	var data: Dictionary = raw
	var status := String(data.get("status", "none"))
	if not status in VALID_STATUSES:
		return out
	out["status"] = status
	SmaInstitutionalOrders.restore(out,data,true)
	out["clientId"] = String(data.get("clientId", CLIENT_ID))
	var capital := maxf(1000.0, float(data.get("capital", CAPITAL)))
	out["capital"] = SmaFormat.round_to(capital, 2)
	out["cash"] = SmaFormat.round_to(maxf(0.0, float(data.get("cash", 0.0))), 2)
	out["startDay"] = int(data.get("startDay", -1))
	out["endDay"] = int(data.get("endDay", out["startDay"] + DURATION_DAYS if out["startDay"] >= 0 else -1))
	out["endedDay"] = int(data.get("endedDay", -1))
	out["lastCloseDay"] = int(data.get("lastCloseDay", mini(current_day, out["startDay"])))
	out["peakEquity"] = SmaFormat.round_to(maxf(capital, float(data.get("peakEquity", capital))), 2)
	out["maxDrawdownPct"] = SmaFormat.round_to(clampf(float(data.get("maxDrawdownPct", 0.0)), 0.0, 100.0), 2)
	out["trust"] = clampi(int(data.get("trust", START_TRUST)), 0, 100)
	out["feesPaid"] = SmaFormat.round_to(maxf(0.0, float(data.get("feesPaid", 0.0))), 2)
	out["realizedPnl"] = SmaFormat.round_to(float(data.get("realizedPnl", 0.0)), 2)
	out["finalEquity"] = SmaFormat.round_to(maxf(0.0, float(data.get("finalEquity", capital))), 2)
	out["returnPct"] = SmaFormat.round_to(float(data.get("returnPct", 0.0)), 2)
	out["payout"] = SmaFormat.round_to(maxf(0.0, float(data.get("payout", 0.0))), 2)
	out["xpAwarded"] = maxi(0, int(data.get("xpAwarded", 0)))
	out["metTarget"] = bool(data.get("metTarget", false))
	out["attempts"] = maxi(0, int(data.get("attempts", 0)))
	out["completedCount"] = maxi(0, int(data.get("completedCount", 0)))
	var clean_positions := {}
	var raw_pos: Variant = data.get("positions", {})
	if raw_pos is Dictionary:
		for tk: Variant in raw_pos:
			if not tk is String or not raw_pos[tk] is Dictionary:
				continue
			var entry: Dictionary = raw_pos[tk]
			var qty := int(entry.get("qty", 0))
			var avg := float(entry.get("avgCost", 0.0))
			if qty > 0 and avg > 0.0:
				clean_positions[String(tk).to_upper()] = {
					"qty": qty,
					"avgCost": SmaFormat.round_to(avg, 4),
				}
	out["positions"] = clean_positions
	var clean_trades: Array = []
	var raw_trades: Variant = data.get("trades", [])
	if raw_trades is Array:
		for item in raw_trades.slice(maxi(0, raw_trades.size() - MAX_TRADES)):
			if item is Dictionary:
				clean_trades.append(item.duplicate())
	out["trades"] = clean_trades
	var clean_completed: Array = []
	var raw_cc: Variant = data.get("completedClients", [])
	if raw_cc is Array:
		for entry: Variant in raw_cc:
			var cid := String(entry)
			if cid in client_ids() and not clean_completed.has(cid):
				clean_completed.append(cid)
	if status == "completed" and not clean_completed.has(out["clientId"]):
		clean_completed.append(out["clientId"])
	out["completedClients"] = clean_completed
	return out


static func can_start(mandate: Dictionary, day: int) -> bool:
	var status := String(mandate.get("status", "none"))
	if status == "none":
		return true
	if status == "breached":
		return day > int(mandate.get("endedDay", -1))
	return false


static func start(mandate: Dictionary, day: int, trust_bonus: float = 0.0,
		client_id: String = CLIENT_ID) -> Dictionary:
	var contract := terms(client_id)
	var capital := float(contract["capital"])
	var status := String(mandate.get("status", "none"))
	if status == "active":
		return {"ok": false, "error": "mandate.errorAlreadyActive"}
	if status == "completed" or status == "graduated":
		return {"ok": false, "error": "mandate.errorAlreadyDone"}
	if status == "breached" and day <= int(mandate.get("endedDay", -1)):
		return {"ok": false, "error": "mandate.errorRetryTomorrow"}
	var attempts := int(mandate.get("attempts", 0)) + 1
	var completed := int(mandate.get("completedCount", 0))
	mandate["pendingOrders"] = []
	mandate["status"] = "active"
	mandate["clientId"] = client_id
	mandate["capital"] = capital
	mandate["cash"] = capital
	mandate["positions"] = {}
	mandate["trades"] = []
	mandate["startDay"] = day
	mandate["endDay"] = day + int(contract["days"])
	mandate["endedDay"] = -1
	mandate["lastCloseDay"] = day
	mandate["peakEquity"] = capital
	mandate["maxDrawdownPct"] = 0.0
	mandate["trust"] = minf(100.0, (START_TRUST if attempts == 1 else 65) + trust_bonus)
	mandate["feesPaid"] = 0.0
	mandate["realizedPnl"] = 0.0
	mandate["finalEquity"] = capital
	mandate["returnPct"] = 0.0
	mandate["payout"] = 0.0
	mandate["xpAwarded"] = 0
	mandate["metTarget"] = false
	mandate["attempts"] = attempts
	mandate["completedCount"] = completed
	return {"ok": true, "mandate": mandate}


static func position_rows(mandate: Dictionary, quotes: Dictionary) -> Array:
	var rows: Array = []
	var positions: Dictionary = mandate.get("positions", {})
	var keys := positions.keys()
	keys.sort()
	for raw_tk in keys:
		var tk := String(raw_tk)
		var entry: Dictionary = positions[tk]
		var qty := int(entry.get("qty", 0))
		if qty <= 0:
			continue
		var avg := float(entry.get("avgCost", 0.0))
		var quote: Dictionary = quotes.get(tk, {})
		var last := float(quote.get("last", avg))
		if last <= 0.0:
			last = avg
		var value := SmaFormat.round_to(float(qty) * last, 2)
		var cost := float(qty) * avg
		var pnl := SmaFormat.round_to(value - cost, 2)
		var pnl_pct := SmaFormat.round_to((last / avg - 1.0) * 100.0, 2) if avg > 0.0 else 0.0
		rows.append({
			"ticker": tk,
			"qty": qty,
			"avgCost": SmaFormat.round_to(avg, 2),
			"last": SmaFormat.round_to(last, 2),
			"value": value,
			"pnl": pnl,
			"pnlPct": pnl_pct,
		})
	return rows


static func equity(mandate: Dictionary, quotes: Dictionary) -> float:
	if String(mandate.get("status", "none")) != "active":
		return SmaFormat.round_to(float(mandate.get("finalEquity", mandate.get("capital", CAPITAL))), 2)
	var total := float(mandate.get("cash", 0.0))
	for row in position_rows(mandate, quotes):
		total += float(row["value"])
	return SmaFormat.round_to(maxf(0.0, total), 2)


static func metrics(mandate: Dictionary, quotes: Dictionary, day: int) -> Dictionary:
	var status := String(mandate.get("status", "none"))
	var contract := terms(String(mandate.get("clientId", CLIENT_ID)))
	var capital := maxf(1.0, float(mandate.get("capital", CAPITAL)))
	var nav := equity(mandate, quotes)
	var cash := SmaFormat.round_to(float(mandate.get("cash", 0.0)), 2) if status == "active" else nav
	var invested := SmaFormat.round_to(maxf(0.0, nav - cash), 2) if status == "active" else 0.0
	var pnl := SmaFormat.round_to(nav - capital, 2)
	var ret_pct := SmaFormat.round_to((nav / capital - 1.0) * 100.0, 2)
	var peak := maxf(capital, float(mandate.get("peakEquity", capital)))
	if status == "active":
		peak = maxf(peak, nav)
	var cur_dd := SmaFormat.round_to(maxf(0.0, (peak - nav) / peak * 100.0), 2) if status == "active" else float(mandate.get("maxDrawdownPct", 0.0))
	var max_dd := SmaFormat.round_to(maxf(float(mandate.get("maxDrawdownPct", 0.0)), cur_dd), 2)
	var headroom := SmaFormat.round_to(maxf(0.0, SmaPresets.drawdown_limit(mandate,contract["drawdown"]) - cur_dd), 2)
	var start_day := int(mandate.get("startDay", -1))
	var end_day := int(mandate.get("endDay", -1))
	var elapsed := clampi(day - start_day, 0, DURATION_DAYS) if start_day >= 0 else 0
	var days_left := maxi(0, end_day - day) if status == "active" and end_day >= 0 else 0
	var cash_pct := SmaFormat.round_to(cash / maxf(1.0, nav) * 100.0, 1)
	return {
		"status": status,
		"capital": capital,
		"equity": nav,
		"cash": cash,
		"invested": invested,
		"cashPct": cash_pct,
		"pnl": pnl,
		"returnPct": ret_pct,
		"peakEquity": SmaFormat.round_to(peak, 2),
		"drawdownPct": cur_dd,
		"maxDrawdownPct": max_dd,
		"headroomPct": headroom,
		"daysElapsed": elapsed,
		"daysLeft": days_left,
		"durationDays": int(contract["days"]),
		"maxDrawdownLimitPct": SmaPresets.drawdown_limit(mandate,contract["drawdown"]),
		"maxPositionWeight": float(contract["position"]),
		"minCashWeight": float(contract["cash"]),
		"trust": clampi(int(mandate.get("trust", START_TRUST)), 0, 100),
		"positionsCount": mandate.get("positions", {}).size(),
		"payout": float(mandate.get("payout", 0.0)),
		"xpAwarded": int(mandate.get("xpAwarded", 0)),
		"metTarget": bool(mandate.get("metTarget", false)),
		"attempts": int(mandate.get("attempts", 0)),
		"canRetry": can_start(mandate, day) and status == "breached",
	}


static func buy(mandate: Dictionary, quotes: Dictionary, ticker: String, qty: int,
		day: int, execution_improvement_pct: float = 0.0,
		company_meta: Dictionary = {}, fee_discount: float = 0.0) -> Dictionary:
	if String(mandate.get("status", "none")) != "active":
		return {"ok": false, "error": "mandate.errorNotActive"}
	var symbol := ticker.to_upper()
	var rule_res := ticker_rule(String(mandate.get("clientId", CLIENT_ID)),symbol,company_meta)
	if not bool(rule_res.get("ok", true)):
		return rule_res
	var quote: Dictionary = quotes.get(symbol, {})
	if quote.is_empty():
		return {"ok": false, "error": "error.unknownTicker"}
	if bool(quote.get("halted", false)):
		return {"ok": false, "error": "order.halted"}
	if qty <= 0:
		return {"ok": false, "error": "error.qtyInvalid"}
	var fee := SmaFormat.round_to(TRADE_FEE * (1.0 - clampf(fee_discount, 0.0, 1.0)), 2)
	var price := SmaFormat.round_to(SmaOffice.execution_price(quote, true, execution_improvement_pct), 2)
	if price <= 0.0:
		return {"ok": false, "error": "error.priceInvalid"}
	var nav := equity(mandate, quotes)
	if nav <= 0.0:
		return {"ok": false, "error": "mandate.errorInsufficientCash"}
	var positions: Dictionary = mandate["positions"]
	var existing: Dictionary = positions.get(symbol, {})
	var cur_qty := int(existing.get("qty", 0))
	var next_qty := cur_qty + qty
	if float(next_qty) * price > nav * float(terms(String(mandate["clientId"]))["position"]) + 0.0001:
		return {"ok": false, "error": "mandate.errorPositionCap"}
	var gross := float(qty) * price
	var total_cost := gross + fee
	var next_cash := float(mandate["cash"]) - total_cost
	if next_cash < -0.0001:
		return {"ok": false, "error": "mandate.errorInsufficientCash"}
	if next_cash < nav * float(terms(String(mandate["clientId"]))["cash"]) - 0.0001:
		return {"ok": false, "error": "mandate.errorCashFloor"}
	var prev_basis := float(cur_qty) * float(existing.get("avgCost", 0.0))
	positions[symbol] = {
		"qty": next_qty,
		"avgCost": SmaFormat.round_to((prev_basis + gross) / float(next_qty), 4),
	}
	mandate["cash"] = SmaFormat.round_to(maxf(0.0, next_cash), 2)
	mandate["feesPaid"] = SmaFormat.round_to(float(mandate.get("feesPaid", 0.0)) + fee, 2)
	var fill := {
		"day": day, "side": "buy", "ticker": symbol, "qty": qty,
		"price": price, "fee": fee, "realized": 0.0,
	}
	_record_trade(mandate, fill)
	return {"ok": true, "trade": fill}


static func sell(mandate: Dictionary, quotes: Dictionary, ticker: String, qty: int,
		day: int, execution_improvement_pct: float = 0.0, fee_discount: float = 0.0) -> Dictionary:
	if String(mandate.get("status", "none")) != "active":
		return {"ok": false, "error": "mandate.errorNotActive"}
	var symbol := ticker.to_upper()
	var positions: Dictionary = mandate["positions"]
	if not positions.has(symbol):
		return {"ok": false, "error": "mandate.errorNoPosition"}
	var entry: Dictionary = positions[symbol]
	var held := int(entry.get("qty", 0))
	if qty <= 0 or qty > held:
		return {"ok": false, "error": "error.qtyInvalid"}
	var quote: Dictionary = quotes.get(symbol, {})
	if quote.is_empty():
		return {"ok": false, "error": "error.unknownTicker"}
	if bool(quote.get("halted", false)):
		return {"ok": false, "error": "order.halted"}
	var fee := SmaFormat.round_to(TRADE_FEE * (1.0 - clampf(fee_discount, 0.0, 1.0)), 2)
	var price := SmaFormat.round_to(SmaOffice.execution_price(quote, false, execution_improvement_pct), 2)
	if price <= 0.0:
		return {"ok": false, "error": "error.priceInvalid"}
	var avg := float(entry.get("avgCost", price))
	var proceeds := float(qty) * price - fee
	var realized := SmaFormat.round_to((price - avg) * float(qty) - fee, 2)
	mandate["cash"] = SmaFormat.round_to(maxf(0.0, float(mandate["cash"]) + proceeds), 2)
	mandate["feesPaid"] = SmaFormat.round_to(float(mandate.get("feesPaid", 0.0)) + fee, 2)
	mandate["realizedPnl"] = SmaFormat.round_to(float(mandate.get("realizedPnl", 0.0)) + realized, 2)
	if qty == held:
		positions.erase(symbol)
	else:
		entry["qty"] = held - qty
	var fill := {
		"day": day, "side": "sell", "ticker": symbol, "qty": qty,
		"price": price, "fee": fee, "realized": realized,
	}
	_record_trade(mandate, fill)
	return {"ok": true, "trade": fill}


static func apply_close(mandate: Dictionary, quotes: Dictionary, day: int) -> Dictionary:
	if String(mandate.get("status", "none")) != "active":
		return {"changed": false}
	if day <= int(mandate.get("lastCloseDay", -1)):
		return {"changed": false}
	mandate["lastCloseDay"] = day
	var capital := maxf(1.0, float(mandate.get("capital", CAPITAL)))
	var nav := equity(mandate, quotes)
	var peak := maxf(float(mandate.get("peakEquity", capital)), nav)
	var dd := SmaFormat.round_to(maxf(0.0, (peak - nav) / peak * 100.0), 2)
	var max_dd := SmaFormat.round_to(maxf(float(mandate.get("maxDrawdownPct", 0.0)), dd), 2)
	mandate["peakEquity"] = SmaFormat.round_to(peak, 2)
	mandate["maxDrawdownPct"] = max_dd
	var ret_pct := SmaFormat.round_to((nav / capital - 1.0) * 100.0, 2)
	var trust := int(mandate.get("trust", START_TRUST))
	if dd >= 5.5:
		trust -= 10
	elif dd >= 3.0:
		trust -= 4
	elif nav >= capital:
		trust += roundi(3*SmaPresets.modifier(mandate,"trustGainMult"))
	else:
		trust -= 1
	var previous := int(mandate.get("trust", START_TRUST))
	trust = previous + roundi(SmaChallengeModifiers.trust_delta(mandate, trust-previous))
	mandate["trust"] = clampi(trust, 10, 100)

	var contract := terms(String(mandate["clientId"]))
	if dd >= SmaPresets.drawdown_limit(mandate,contract["drawdown"]):
		mandate.pendingOrders = []
		_liquidate_to_cash(mandate, quotes)
		mandate["status"] = "breached"
		mandate["endedDay"] = day
		mandate["finalEquity"] = nav
		mandate["returnPct"] = ret_pct
		mandate["payout"] = 0.0
		mandate["xpAwarded"] = 0
		mandate["metTarget"] = false
		mandate["trust"] = 20
		return {
			"changed": true, "event": "breached", "equity": nav,
			"returnPct": ret_pct, "maxDrawdownPct": max_dd, "payout": 0.0, "xp": 0,
		}

	if day >= int(mandate.get("endDay", day)):
		mandate.pendingOrders = []
		_liquidate_to_cash(mandate, quotes)
		var profit := maxf(0.0, nav - capital)
		var perf_rate := float(contract.get("perfRate", PERF_FEE_RATE))
		var perf_fee := SmaFormat.round_to(profit * perf_rate, 2)
		var payout := SmaFormat.round_to((float(contract["fee"]) + perf_fee)*SmaPresets.modifier(mandate,"feeIncomeMult"), 2)
		var met_target := ret_pct >= float(contract["target"])
		var xp := int(contract["xp"]) + (60 if met_target else 0)
		mandate["status"] = "completed"
		mandate["endedDay"] = day
		mandate["finalEquity"] = nav
		mandate["returnPct"] = ret_pct
		mandate["payout"] = payout
		mandate["xpAwarded"] = xp
		mandate["metTarget"] = met_target
		mandate["trust"] = clampi(trust + roundi((12 if met_target else 6)*SmaPresets.modifier(mandate,"trustGainMult")), 50, 100)
		mandate["completedCount"] = int(mandate.get("completedCount", 0)) + 1
		var done_clients: Array = mandate.get("completedClients", [])
		var cid := String(mandate.get("clientId", CLIENT_ID))
		if not done_clients.has(cid):
			done_clients.append(cid)
		mandate["completedClients"] = done_clients
		return {
			"changed": true, "event": "completed", "equity": nav,
			"returnPct": ret_pct, "maxDrawdownPct": max_dd,
			"payout": payout, "xp": xp, "metTarget": met_target,
		}

	return {
		"changed": true, "event": "marked", "equity": nav,
		"returnPct": ret_pct, "drawdownPct": dd, "maxDrawdownPct": max_dd,
		"payout": 0.0, "xp": 0,
	}


static func close_for_fund(mandate: Dictionary, quotes: Dictionary, day: int) -> Dictionary:
	if String(mandate.get("status", "none")) != "active":
		return {"graduated": false, "payout": 0.0}
	var capital := maxf(1.0, float(mandate.get("capital", CAPITAL)))
	var nav := equity(mandate, quotes)
	var ret_pct := SmaFormat.round_to((nav / capital - 1.0) * 100.0, 2)
	var profit := maxf(0.0, nav - capital)
	var contract := terms(String(mandate["clientId"]))
	var payout := SmaFormat.round_to(profit * float(contract.get("perfRate", PERF_FEE_RATE))*SmaPresets.modifier(mandate,"feeIncomeMult"), 2)
	_liquidate_to_cash(mandate, quotes)
	mandate.pendingOrders = []
	mandate["status"] = "graduated"
	mandate["endedDay"] = day
	mandate["finalEquity"] = nav
	mandate["returnPct"] = ret_pct
	mandate["payout"] = payout
	mandate["metTarget"] = ret_pct >= float(terms(String(mandate["clientId"]))["target"])
	return {"graduated": true, "equity": nav, "returnPct": ret_pct, "payout": payout}


static func max_buyable_qty(mandate: Dictionary, quotes: Dictionary, ticker: String) -> int:
	if String(mandate.get("status", "none")) != "active":
		return 0
	var symbol := ticker.to_upper()
	var quote: Dictionary = quotes.get(symbol, {})
	if not ticker_rule(mandate.clientId,symbol,quote.get("company",{})).ok or quote.get("halted",false):
		return 0
	var price := SmaFormat.round_to(SmaOffice.execution_price(quote, true, quote.get("executionImprovementPct",0)), 2)
	if price <= 0.0:
		return 0
	var nav := equity(mandate, quotes)
	var cash := float(mandate.get("cash", 0.0))
	var spendable := cash - nav * float(terms(String(mandate["clientId"]))["cash"]) - SmaFormat.round_to(TRADE_FEE*(1.0-quote.get("feeDiscount",0)),2)
	if spendable <= 0.0:
		return 0
	var held := int(mandate.get("positions", {}).get(symbol, {}).get("qty", 0))
	var cap_value := nav * float(terms(String(mandate["clientId"]))["position"]) - float(held) * price
	if cap_value <= 0.0:
		return 0
	return maxi(0, int(floor(minf(spendable, cap_value) / price)))


static func _liquidate_to_cash(mandate: Dictionary, quotes: Dictionary) -> void:
	mandate.pendingOrders = []
	mandate["cash"] = equity(mandate, quotes)
	mandate["positions"] = {}


static func _record_trade(mandate: Dictionary, fill: Dictionary) -> void:
	var trades: Array = mandate.get("trades", [])
	trades.append(fill)
	if trades.size() > MAX_TRADES:
		trades = trades.slice(trades.size() - MAX_TRADES)
	mandate["trades"] = trades


static func submit_pending_order(mandate: Dictionary, quotes: Dictionary, params: Dictionary, day: int) -> Dictionary:
	return SmaInstitutionalOrders.submit(mandate,quotes,params,day,true)


static func cancel_pending_order(mandate: Dictionary, order_id: Variant) -> bool:
	return SmaInstitutionalOrders.cancel(mandate,order_id)


static func process_pending_orders(mandate: Dictionary, quotes: Dictionary, day: int) -> Array:
	return SmaInstitutionalOrders.process(mandate,quotes,day,true)


static func ticker_rule(client_id: String, ticker: String, meta: Dictionary = {}) -> Dictionary:
	var rule: String = client_def(client_id).get("ruleType","")
	if rule.is_empty():
		return {"ok":true}
	if not SmaEtfs.is_etf(ticker):
		var company := SmaCompanyCatalog.get_company(ticker) if meta.is_empty() else meta
		return rule_check(client_id,company) if not company.is_empty() else {"ok":false,"error":"error.unknownTicker"}
	# Look through the ETF. Sector limits bind every holding, income is weighted.
	var dividend := 0.0
	for member in SmaEtfs.definition(ticker).components:
		var company := SmaCompanyCatalog.get_company(member.ticker)
		if company.is_empty():
			return {"ok":false,"error":"error.unknownTicker"}
		if rule == "min_div":
			dividend += float(company.get("div",0))*member.weight
		else:
			var result := rule_check(client_id,company)
			if not result.ok:
				return result
	return rule_check(client_id,{"div":dividend}) if rule=="min_div" else {"ok":true}
