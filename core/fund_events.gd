## Pure logic for post-fund executive boardroom events (Days 25–100+).
## Activates only once a formal fund is live, offering periodic 3-way strategic
## decisions (LP roadshows, rival poaching, anchor co-invests, distressed blocks,
## media profiles, compliance audits) with prestige office synergies.
## Zero UI dependencies; 100% optional/backward-compatible under SAVE_VERSION = 1.
class_name SmaFundEvents
extends RefCounted

const FIRST_EVENT_OFFSET := 4
const COOLDOWN_DAYS := 9
const WINDOW_DAYS := 4
const MAX_CANDIDATES := 6
const MAX_HISTORY := 24

const EVENTS := [
	{
		"id": "lp_roadshow",
		"tone": "milestone",
		"synergyItem": "skyline_penthouse",
		"choices": [
			{"id": "host_gala", "companyCost": 2400.0},
			{"id": "data_letter", "companyCost": 0.0},
			{"id": "stay_quiet", "companyCost": 0.0},
		],
	},
	{
		"id": "rival_poach",
		"tone": "crisis",
		"synergyItem": "skyline_penthouse",
		"choices": [
			{"id": "retention_bonus", "companyCost": 1800.0},
			{"id": "equity_pitch", "companyCost": 600.0},
			{"id": "let_walk", "companyCost": 0.0},
		],
	},
	{
		"id": "anchor_coinvest",
		"tone": "bull",
		"synergyItem": "skyline_penthouse",
		"choices": [
			{"id": "accept_full", "companyCost": 0.0},
			{"id": "cap_capacity", "companyCost": 0.0},
			{"id": "decline_pure", "companyCost": 0.0},
		],
	},
	{
		"id": "distressed_window",
		"tone": "wave",
		"synergyItem": "macro_globe",
		"choices": [
			{"id": "commit_block", "companyCost": 2500.0},
			{"id": "syndicate_safe", "companyCost": 1000.0},
			{"id": "hold_dry_powder", "companyCost": 0.0},
		],
	},
	{
		"id": "media_profile",
		"tone": "milestone",
		"synergyItem": "private_vault",
		"choices": [
			{"id": "bold_call", "companyCost": 0.0},
			{"id": "risk_first", "companyCost": 0.0},
			{"id": "off_record", "companyCost": 0.0},
		],
	},
	{
		"id": "compliance_audit",
		"tone": "wave",
		"synergyItem": "private_vault",
		"choices": [
			{"id": "external_audit", "companyCost": 1500.0},
			{"id": "internal_review", "companyCost": 0.0},
			{"id": "minimal_pack", "companyCost": 0.0},
		],
	},
]


static func create_state() -> Dictionary:
	return {
		"active": {},
		"resolvedCount": 0,
		"spawnCount": 0,
		"lastEventDay": -999,
		"history": [],
	}


static func by_id(event_id: String) -> Dictionary:
	for ev in EVENTS:
		if String(ev["id"]) == event_id:
			return ev
	return {}


static func event_ids() -> Array[String]:
	var ids: Array[String] = []
	for ev in EVENTS:
		ids.append(String(ev["id"]))
	return ids


static func normalize_state(raw: Variant) -> Dictionary:
	var state := create_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return state
	var data: Dictionary = raw
	state["resolvedCount"] = maxi(0, int(data.get("resolvedCount", 0)))
	state["spawnCount"] = maxi(0, int(data.get("spawnCount", 0)))
	var last_day: Variant = data.get("lastEventDay", -999)
	if typeof(last_day) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(last_day)):
		state["lastEventDay"] = int(last_day)
	var raw_active: Variant = data.get("active", {})
	if typeof(raw_active) == TYPE_DICTIONARY and not (raw_active as Dictionary).is_empty():
		var act: Dictionary = raw_active
		var eid := String(act.get("id", ""))
		if not by_id(eid).is_empty():
			var spawn_day := maxi(0, int(act.get("spawnDay", 0)))
			var expires_day := maxi(spawn_day, int(act.get("expiresDay", spawn_day + WINDOW_DAYS)))
			state["active"] = {
				"id": eid,
				"spawnDay": spawn_day,
				"expiresDay": expires_day,
			}
	var raw_hist: Variant = data.get("history", [])
	if typeof(raw_hist) == TYPE_ARRAY:
		var clean: Array = []
		for entry in raw_hist:
			if typeof(entry) == TYPE_DICTIONARY and not by_id(String(entry.get("id", ""))).is_empty():
				clean.append({
					"id": String(entry["id"]),
					"choice": String(entry.get("choice", "")),
					"day": maxi(0, int(entry.get("day", 0))),
				})
		if clean.size() > MAX_HISTORY:
			clean = clean.slice(clean.size() - MAX_HISTORY)
		state["history"] = clean
	return state


static func is_valid(raw: Variant) -> bool:
	if raw == null:
		return true
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = raw
	if data.is_empty():
		return true
	var act: Variant = data.get("active", {})
	if typeof(act) != TYPE_DICTIONARY:
		return false
	if not (act as Dictionary).is_empty() and by_id(String((act as Dictionary).get("id", ""))).is_empty():
		return false
	for num_key in ["resolvedCount", "spawnCount"]:
		if data.has(num_key):
			var v: Variant = data[num_key]
			if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(v)) or float(v) < 0.0:
				return false
	if data.has("history") and typeof(data["history"]) != TYPE_ARRAY:
		return false
	return true


static func ensure_boardroom(fund: Dictionary) -> Dictionary:
	if typeof(fund.get("boardroom")) != TYPE_DICTIONARY or not (fund["boardroom"] as Dictionary).has("active"):
		fund["boardroom"] = normalize_state(fund.get("boardroom"))
	return fund["boardroom"]


static func active_event(fund: Dictionary) -> Dictionary:
	if String(fund.get("status", "none")) != "active":
		return {}
	var br: Variant = fund.get("boardroom", {})
	if typeof(br) != TYPE_DICTIONARY:
		return {}
	var act: Variant = (br as Dictionary).get("active", {})
	if typeof(act) != TYPE_DICTIONARY or (act as Dictionary).is_empty():
		return {}
	var eid := String((act as Dictionary).get("id", ""))
	var spec := by_id(eid)
	if spec.is_empty():
		return {}
	return {
		"id": eid,
		"tone": String(spec["tone"]),
		"synergyItem": String(spec["synergyItem"]),
		"choices": (spec["choices"] as Array).duplicate(true),
		"spawnDay": int((act as Dictionary).get("spawnDay", 0)),
		"expiresDay": int((act as Dictionary).get("expiresDay", 0)),
	}


static func _pick_event_for_index(spawn_index: int, seed_str: String) -> Dictionary:
	var n := EVENTS.size()
	var deck_num := int(maxi(0, spawn_index) / n)
	var offset := maxi(0, spawn_index) % n
	var indices: Array = []
	for i in n:
		indices.append(i)
	var shuffled := SmaRng.new("%s|fund-boardroom|%d" % [seed_str, deck_num]).shuffled(indices)
	if deck_num > 0:
		var prev_deck := SmaRng.new("%s|fund-boardroom|%d" % [seed_str, deck_num - 1]).shuffled(indices)
		if int(shuffled[0]) == int(prev_deck[n - 1]):
			var tmp: int = int(shuffled[0])
			shuffled[0] = shuffled[1]
			shuffled[1] = tmp
	return EVENTS[int(shuffled[offset])]


static func spawn_specific(fund: Dictionary, event_id: String, day: int) -> Dictionary:
	if String(fund.get("status", "none")) != "active":
		return {}
	var spec := by_id(event_id)
	if spec.is_empty():
		return {}
	var br := ensure_boardroom(fund)
	br["active"] = {
		"id": event_id,
		"spawnDay": day,
		"expiresDay": day + WINDOW_DAYS,
	}
	br["lastEventDay"] = day
	br["spawnCount"] = int(br.get("spawnCount", 0)) + 1
	return active_event(fund)


static func advance_day(fund: Dictionary, day: int, seed_str: String,
		allow_spawn: bool = true) -> Dictionary:
	var out := {"spawned": {}, "expired": ""}
	if String(fund.get("status", "none")) != "active":
		return out
	var br := ensure_boardroom(fund)
	var act: Dictionary = br.get("active", {})
	if not act.is_empty():
		if day > int(act.get("expiresDay", day)):
			out["expired"] = String(act.get("id", ""))
			br["active"] = {}
		return out
	var created_day := int(fund.get("createdDay", day)) if fund.get("createdDay") != null else day
	var last_day := int(br.get("lastEventDay", -999))
	var spawn_count := int(br.get("spawnCount", 0))
	var due_day := (created_day + FIRST_EVENT_OFFSET) if spawn_count == 0 else (last_day + COOLDOWN_DAYS)
	if not allow_spawn or day < due_day:
		return out
	var picked := _pick_event_for_index(spawn_count, seed_str)
	out["spawned"] = spawn_specific(fund, String(picked["id"]), day)
	return out


static func effective_cost(event_id: String, choice_id: String, perks: Dictionary) -> float:
	var spec := by_id(event_id)
	if spec.is_empty():
		return 0.0
	for c in spec["choices"]:
		if String(c["id"]) == choice_id:
			var base := float(c.get("companyCost", 0.0))
			if event_id == "rival_poach" and choice_id == "equity_pitch" and bool(perks.get("hasPenthouse", false)):
				return 0.0
			return base
	return 0.0


static func resolve(fund: Dictionary, wallet: Dictionary, choice_id: String,
		perks: Dictionary, metrics: Dictionary, day: int, market_return_pct: float = 0.0) -> Dictionary:
	var act := active_event(fund)
	if act.is_empty():
		return {"ok": false, "error": "fund.boardroom.errorNoEvent"}
	var event_id := String(act["id"])
	var matched := false
	for c in act["choices"]:
		if String(c["id"]) == choice_id:
			matched = true
			break
	if not matched:
		return {"ok": false, "error": "fund.boardroom.errorChoice"}
	var cost := effective_cost(event_id, choice_id, perks)
	var company_cash := float(fund.get("companyCash", 0.0))
	if cost > 0.0 and company_cash + 0.001 < cost:
		return {"ok": false, "error": "fund.boardroom.errorCash"}

	var nav := maxf(100000.0, float(metrics.get("nav", fund.get("initialAum", 250000.0))))
	var nav_per_unit := maxf(0.0001, float(metrics.get("navPerUnit", 1.0)))
	var total_ret := float(metrics.get("totalReturn", 0.0))
	var has_penthouse := bool(perks.get("hasPenthouse", false))
	var has_globe := bool(perks.get("hasMacroGlobe", false))
	var has_vault := bool(perks.get("hasPrivateVault", false))
	var alloc_bonus_pct := float(perks.get("privateAllocationBonusPct", 0.0))
	var employees: Array = fund.get("employees", [])
	var has_compliance := SmaFund.has_staff(employees, "compliance")

	var company_delta := -cost
	var wallet_delta := 0.0
	var trust_delta := 0.0
	var aum_added := 0.0
	var xp := 80
	var candidate_added := ""
	var synergy_triggered := false
	var tone := "wave"
	var sound := "story"

	match event_id:
		"lp_roadshow":
			match choice_id:
				"host_gala":
					trust_delta = 10.0 if has_penthouse else 7.0
					synergy_triggered = has_penthouse
					xp = 180
					var principal := SmaFormat.round_to(clampf(nav * 0.24, 220000.0, 600000.0), 2)
					candidate_added = _append_candidate(fund, "roadshow_gala_%d" % day,
						"Sovereign Crest Capital", "fund.clientType.familyOffice", "medium", principal)
					tone = "bull"
					sound = "fund_event_win"
				"data_letter":
					trust_delta = 4.0
					xp = 110
					var principal := SmaFormat.round_to(clampf(nav * 0.12, 120000.0, 280000.0), 2)
					candidate_added = _append_candidate(fund, "roadshow_letter_%d" % day,
						"Harborview Endowment", "fund.clientType.endowment", "low", principal)
					tone = "milestone"
					sound = "fund_event_win"
				"stay_quiet":
					wallet_delta = 650.0
					trust_delta = -2.0
					xp = 60
					tone = "wave"
		"rival_poach":
			match choice_id:
				"retention_bonus":
					trust_delta = 4.0
					xp = 140
					tone = "milestone"
					sound = "fund_event_win"
				"equity_pitch":
					synergy_triggered = has_penthouse
					trust_delta = 3.0 if has_penthouse else 2.0
					xp = 160
					tone = "milestone"
					sound = "fund_event_win"
				"let_walk":
					company_delta += 900.0
					trust_delta = -4.0
					xp = 50
					if not employees.is_empty():
						var target: Dictionary = employees[0]
						target["skill"] = maxi(60, int(target.get("skill", 76)) - 2)
					tone = "crisis"
					sound = "crisis_alarm"
		"anchor_coinvest":
			match choice_id:
				"accept_full":
					var base_ticket := clampf(nav * 0.18, 160000.0, 500000.0)
					synergy_triggered = alloc_bonus_pct > 0.0
					aum_added = SmaFormat.round_to(base_ticket * (1.0 + alloc_bonus_pct / 100.0), 2)
					_subscribe_anchor_lp(fund, "anchor_%d" % day, "Pacific Sovereign Co-Invest",
						aum_added, nav_per_unit, day, float(perks.get("clientTrustBonus", 0.0)))
					wallet_delta = 1600.0
					trust_delta = -2.0
					xp = 220
					tone = "bull"
					sound = "mandate_payout"
				"cap_capacity":
					var base_half := clampf(nav * 0.09, 90000.0, 260000.0)
					synergy_triggered = alloc_bonus_pct > 0.0
					aum_added = SmaFormat.round_to(base_half * (1.0 + alloc_bonus_pct / 100.0), 2)
					_subscribe_anchor_lp(fund, "anchor_cap_%d" % day, "Pacific Sovereign Co-Invest",
						aum_added, nav_per_unit, day, float(perks.get("clientTrustBonus", 0.0)))
					wallet_delta = 850.0
					trust_delta = 3.0
					xp = 150
					tone = "bull"
					sound = "fund_event_win"
				"decline_pure":
					trust_delta = 5.0
					xp = 90
					tone = "milestone"
		"distressed_window":
			match choice_id:
				"commit_block":
					synergy_triggered = has_globe
					var favorable := market_return_pct >= -0.8 or has_globe
					var payout := 4400.0 if favorable else 1900.0
					if has_globe and market_return_pct >= 0.0:
						payout = 4900.0
					company_delta += payout
					trust_delta = 3.0 if favorable else -2.0
					xp = 200
					tone = "bull" if favorable else "crisis"
					sound = "mandate_payout" if favorable else "crisis_alarm"
				"syndicate_safe":
					company_delta += 1550.0
					trust_delta = 3.0
					xp = 120
					tone = "milestone"
					sound = "fund_event_win"
				"hold_dry_powder":
					synergy_triggered = has_vault
					trust_delta = 6.0 if has_vault else 4.0
					xp = 80
					tone = "wave"
		"media_profile":
			match choice_id:
				"bold_call":
					wallet_delta = 900.0
					trust_delta = 3.0 if total_ret >= 0.0 else -4.0
					xp = 180
					var principal := SmaFormat.round_to(clampf(nav * 0.20, 180000.0, 420000.0), 2)
					candidate_added = _append_candidate(fund, "media_fo_%d" % day,
						"Apex Horizon Family Office", "fund.clientType.familyOffice", "high", principal)
					tone = "bull" if total_ret >= 0.0 else "wave"
					sound = "fund_event_win"
				"risk_first":
					trust_delta = 6.0
					xp = 140
					var principal := SmaFormat.round_to(clampf(nav * 0.13, 140000.0, 300000.0), 2)
					candidate_added = _append_candidate(fund, "media_endow_%d" % day,
						"Granite Trust Foundation", "fund.clientType.foundation", "low", principal)
					tone = "milestone"
					sound = "fund_event_win"
				"off_record":
					synergy_triggered = has_vault
					trust_delta = 4.0 if has_vault else 2.0
					xp = 70
					tone = "wave"
		"compliance_audit":
			match choice_id:
				"external_audit":
					trust_delta = 8.0
					xp = 190
					var principal := SmaFormat.round_to(clampf(nav * 0.22, 240000.0, 500000.0), 2)
					candidate_added = _append_candidate(fund, "audit_pension_%d" % day,
						"Summit Municipal Pension", "fund.clientType.pension", "low", principal)
					tone = "milestone"
					sound = "fund_event_win"
				"internal_review":
					synergy_triggered = has_vault or has_compliance
					trust_delta = 5.0 if synergy_triggered else 2.0
					xp = 120
					tone = "milestone"
					sound = "fund_event_win"
				"minimal_pack":
					var clean_risk := int(fund.get("riskBreachDays", 0)) == 0
					trust_delta = 0.0 if clean_risk else -3.0
					xp = 40
					tone = "wave" if clean_risk else "crisis"
					sound = "story" if clean_risk else "crisis_alarm"

	fund["companyCash"] = SmaFormat.round_to(maxf(0.0, company_cash + company_delta), 2)
	if wallet_delta > 0.0 and wallet is Dictionary:
		SmaWallet.credit(wallet, wallet_delta, "fund_event", day)
	trust_delta = SmaChallengeModifiers.trust_delta(fund, trust_delta)
	if trust_delta != 0.0:
		for client in fund.get("clients", []):
			if typeof(client) == TYPE_DICTIONARY:
				client["trust"] = SmaFormat.round_to(clampf(float(client.get("trust", 65.0)) + trust_delta, 0.0, 100.0), 1)

	var br := ensure_boardroom(fund)
	br["active"] = {}
	br["resolvedCount"] = int(br.get("resolvedCount", 0)) + 1
	var hist: Array = br.get("history", [])
	hist.append({"id": event_id, "choice": choice_id, "day": day})
	if hist.size() > MAX_HISTORY:
		hist = hist.slice(hist.size() - MAX_HISTORY)
	br["history"] = hist

	var log_events: Array = fund.get("events", [])
	log_events.insert(0, {
		"day": day,
		"type": "boardroom",
		"eventId": event_id,
		"choiceId": choice_id,
		"amount": aum_added if aum_added > 0.0 else (wallet_delta if wallet_delta > 0.0 else absf(company_delta)),
	})
	if log_events.size() > 40:
		log_events.resize(40)
	fund["events"] = log_events

	return {
		"ok": true,
		"eventId": event_id,
		"choiceId": choice_id,
		"outcomeKey": "fund.boardroom.%s.%s.outcome" % [event_id, choice_id],
		"tone": tone,
		"sound": sound,
		"xp": xp,
		"walletDelta": SmaFormat.round_to(wallet_delta, 2),
		"companyCashDelta": SmaFormat.round_to(company_delta, 2),
		"trustDelta": SmaFormat.round_to(trust_delta, 1),
		"aumAdded": aum_added,
		"candidateAdded": candidate_added,
		"synergyTriggered": synergy_triggered,
	}


static func _append_candidate(fund: Dictionary, cid: String, cname: String, type_key: String,
		risk: String, principal: float) -> String:
	var cands: Array = fund.get("candidates", [])
	if cands.size() >= MAX_CANDIDATES:
		cands.pop_back()
	cands.insert(0, {
		"id": cid,
		"name": cname,
		"typeKey": type_key,
		"risk": risk,
		"horizon": "long",
		"liquidity": "low",
		"principal": principal,
	})
	fund["candidates"] = cands
	return cname


static func _subscribe_anchor_lp(fund: Dictionary, cid: String, cname: String,
		principal: float, nav_per_unit: float, day: int, trust_bonus: float) -> void:
	if principal <= 0.0 or typeof(fund.get("account")) != TYPE_DICTIONARY:
		return
	var units := SmaFormat.round_to(principal / maxf(0.0001, nav_per_unit), 2)
	fund["account"]["cash"] = SmaFormat.round_to(float(fund["account"].get("cash", 0.0)) + principal, 2)
	fund["units"] = SmaFormat.round_to(float(fund.get("units", 0.0)) + units, 2)
	var clients: Array = fund.get("clients", [])
	clients.append({
		"id": "%s-%d" % [cid, int(roundf(units))],
		"name": cname,
		"typeKey": "fund.clientType.familyOffice",
		"risk": "medium",
		"expectedReturn": 10.0,
		"horizon": "veryLong",
		"liquidity": "low",
		"principal": principal,
		"units": units,
		"trust": minf(100.0, 72.0 + trust_bonus),
		"joinedDay": day,
		"request": null,
	})
	fund["clients"] = clients
