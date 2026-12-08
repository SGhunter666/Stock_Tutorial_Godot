## Pure logic for active specialist desk skills (all 7 hired roles).
## Works both in Rank 3–4 Mini Studio and Rank 5+ Formal Fund.
## Zero UI dependencies; 100% backward-compatible under SAVE_VERSION = 1.
class_name SmaStaffSkills
extends RefCounted

const SKILLS := {
	"research": {
		"id": "alpha_memo", "cooldown": 5, "xp": 90,
		"bubble": "A", "colorHex": "#38bdf8",
	},
	"quant": {
		"id": "factor_scan", "cooldown": 5, "xp": 110,
		"bubble": "Q", "colorHex": "#a855f7",
	},
	"risk": {
		"id": "hedge_audit", "cooldown": 6, "xp": 95,
		"bubble": "R", "colorHex": "#f59e0b",
	},
	"trader": {
		"id": "twap_window", "cooldown": 6, "xp": 80,
		"bubble": "T", "colorHex": "#22c55e",
	},
	"macro": {
		"id": "wave_forecast", "cooldown": 7, "xp": 100,
		"bubble": "M", "colorHex": "#ec4899",
	},
	"operations": {
		"id": "fee_sweep", "cooldown": 7, "xp": 70,
		"bubble": "$", "colorHex": "#e2e8f0",
	},
	"compliance": {
		"id": "lp_briefing", "cooldown": 7, "xp": 95,
		"bubble": "C", "colorHex": "#14b8a6",
	},
}


static func role_ids() -> Array[String]:
	var ids: Array[String] = []
	for k in SKILLS.keys():
		ids.append(String(k))
	return ids


static func skill_def(role_id: String) -> Dictionary:
	return SKILLS.get(role_id, {})


static func create_state() -> Dictionary:
	return {
		"cooldowns": {},
		"lastIntel": {},
		"twapUntilDay": -1,
		"totalUsed": 0,
	}


static func normalize_state(raw: Variant) -> Dictionary:
	var out := create_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	out["totalUsed"] = maxi(0, int(d.get("totalUsed", 0)))
	var twap: Variant = d.get("twapUntilDay", -1)
	if typeof(twap) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(twap)):
		out["twapUntilDay"] = int(twap)
	var raw_cd: Variant = d.get("cooldowns", {})
	if typeof(raw_cd) == TYPE_DICTIONARY:
		var cd := {}
		for k in (raw_cd as Dictionary).keys():
			var rk := String(k)
			if SKILLS.has(rk):
				var v: Variant = (raw_cd as Dictionary)[k]
				if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)):
					cd[rk] = int(v)
		out["cooldowns"] = cd
	var raw_intel: Variant = d.get("lastIntel", {})
	if typeof(raw_intel) == TYPE_DICTIONARY:
		var intel := {}
		for k in (raw_intel as Dictionary).keys():
			var rk := String(k)
			if SKILLS.has(rk) and typeof((raw_intel as Dictionary)[k]) == TYPE_DICTIONARY:
				intel[rk] = ((raw_intel as Dictionary)[k] as Dictionary).duplicate(true)
		out["lastIntel"] = intel
	return out


static func is_valid(raw: Variant) -> bool:
	if raw == null:
		return true
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = raw
	if d.is_empty():
		return true
	if d.has("cooldowns") and typeof(d["cooldowns"]) != TYPE_DICTIONARY:
		return false
	if d.has("lastIntel") and typeof(d["lastIntel"]) != TYPE_DICTIONARY:
		return false
	if d.has("totalUsed"):
		var v: Variant = d["totalUsed"]
		if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(v)) or float(v) < 0.0:
			return false
	return true


static func ensure_state(fund: Dictionary) -> Dictionary:
	if typeof(fund.get("staffSkills")) != TYPE_DICTIONARY \
			or not (fund["staffSkills"] as Dictionary).has("cooldowns"):
		fund["staffSkills"] = normalize_state(fund.get("staffSkills"))
	return fund["staffSkills"]


static func cooldown_remaining(fund: Dictionary, role_id: String, day: int) -> int:
	var spec := skill_def(role_id)
	if spec.is_empty():
		return 999
	var st: Variant = fund.get("staffSkills", {})
	if typeof(st) != TYPE_DICTIONARY:
		return 0
	var cds: Variant = (st as Dictionary).get("cooldowns", {})
	if typeof(cds) != TYPE_DICTIONARY or not (cds as Dictionary).has(role_id):
		return 0
	var last_day := int((cds as Dictionary)[role_id])
	return maxi(0, last_day + int(spec["cooldown"]) - day)


static func is_ready(fund: Dictionary, role_id: String, day: int) -> bool:
	return not skill_def(role_id).is_empty() and cooldown_remaining(fund, role_id, day) == 0


static func twap_active(fund: Dictionary, day: int) -> bool:
	var st: Variant = fund.get("staffSkills", {})
	if typeof(st) != TYPE_DICTIONARY:
		return false
	return day <= int((st as Dictionary).get("twapUntilDay", -1))


static func ready_roles(fund: Dictionary, team: Array, day: int) -> Array[String]:
	var out: Array[String] = []
	for member in team:
		if typeof(member) != TYPE_DICTIONARY:
			continue
		var rid := String((member as Dictionary).get("role", (member as Dictionary).get("id", "")))
		if SKILLS.has(rid) and not out.has(rid) and is_ready(fund, rid, day):
			out.append(rid)
	return out


static func activate(fund: Dictionary, wallet: Dictionary, mandate: Dictionary,
		team: Array, companies: Dictionary, role_id: String, day: int,
		seed_str: String, locked_tickers: Array = []) -> Dictionary:
	var spec := skill_def(role_id)
	if spec.is_empty():
		return {"ok": false, "error": "staff.skill.errorUnknown"}
	if not SmaFund.has_staff(team, role_id):
		return {"ok": false, "error": "staff.skill.errorNotHired"}
	var rem := cooldown_remaining(fund, role_id, day)
	if rem > 0:
		return {"ok": false, "error": "staff.skill.errorCooldown", "remaining": rem}

	var st := ensure_state(fund)
	var fund_active := String(fund.get("status", "none")) == "active"
	var mandate_active := typeof(mandate) == TYPE_DICTIONARY \
		and String(mandate.get("status", "none")) == "active"
	var wave := SmaMarketThemes.active(day, seed_str)
	var hot_sectors: Array = wave.get("hot", [])
	var intel := {"role": role_id, "skillId": String(spec["id"]), "day": day}
	var wallet_delta := 0.0
	var company_delta := 0.0
	var trust_delta := 0.0
	var xp := int(spec["xp"])

	match role_id:
		"research":
			var pick := _pick_alpha_stock(companies, hot_sectors, locked_tickers, day, seed_str)
			intel.merge(pick, true)
			intel["summaryKey"] = "staff.skill.research.result"
		"quant":
			var scan := _pick_factor_pair(companies, locked_tickers)
			intel.merge(scan, true)
			wallet_delta = 320.0
			intel["rebate"] = wallet_delta
			intel["summaryKey"] = "staff.skill.quant.result"
		"risk":
			var conc := _largest_position(fund, mandate, companies)
			intel.merge(conc, true)
			var breached_trimmed := 0
			if fund_active:
				trust_delta = 3.0
				_boost_fund_trust(fund, trust_delta)
				if int(fund.get("riskBreachDays", 0)) > 0:
					fund["riskBreachDays"] = int(fund["riskBreachDays"]) - 1
					breached_trimmed = 1
			elif mandate_active:
				trust_delta = 4.0
				mandate["trust"] = SmaFormat.round_to(clampf(float(mandate.get("trust", 80.0)) + trust_delta, 0.0, 100.0), 1)
			intel["trustDelta"] = trust_delta
			intel["trimmed"] = breached_trimmed
			intel["summaryKey"] = "staff.skill.risk.result"
		"trader":
			st["twapUntilDay"] = day + 2
			if fund_active:
				company_delta = 260.0
				fund["companyCash"] = SmaFormat.round_to(float(fund.get("companyCash", 0.0)) + company_delta, 2)
			else:
				wallet_delta = 180.0
			intel["untilDay"] = day + 2
			intel["rebate"] = company_delta if fund_active else wallet_delta
			intel["summaryKey"] = "staff.skill.trader.result"
		"macro":
			var next_start := (int(wave.get("cycle", 0)) + 1) * SmaMarketThemes.DURATION
			var next_wave := SmaMarketThemes.active(next_start, seed_str)
			intel["nextWaveId"] = String(next_wave["id"])
			intel["nextTitleKey"] = String(next_wave["titleKey"])
			intel["nextHot"] = (next_wave["hot"] as Array).duplicate()
			intel["nextCold"] = (next_wave["cold"] as Array).duplicate()
			intel["daysUntil"] = int(wave.get("daysLeft", 1))
			intel["summaryKey"] = "staff.skill.macro.result"
		"operations":
			if fund_active:
				company_delta = 480.0
				fund["companyCash"] = SmaFormat.round_to(float(fund.get("companyCash", 0.0)) + company_delta, 2)
			else:
				wallet_delta = 320.0
			intel["rebate"] = company_delta if fund_active else wallet_delta
			intel["summaryKey"] = "staff.skill.operations.result"
		"compliance":
			var cand_name := ""
			if fund_active:
				trust_delta = 4.0
				_boost_fund_trust(fund, trust_delta)
				var cands: Array = fund.get("candidates", [])
				if cands.size() < SmaFundEvents.MAX_CANDIDATES:
					cand_name = "Guardian Reserve Trust"
					cands.insert(0, {
						"id": "comp_brief_%d" % day,
						"name": cand_name,
						"typeKey": "fund.clientType.trust",
						"risk": "low", "horizon": "long", "liquidity": "low",
						"principal": 180000.0,
					})
					fund["candidates"] = cands
			elif mandate_active:
				trust_delta = 5.0
				mandate["trust"] = SmaFormat.round_to(clampf(float(mandate.get("trust", 80.0)) + trust_delta, 0.0, 100.0), 1)
			intel["trustDelta"] = trust_delta
			intel["candidate"] = cand_name
			intel["summaryKey"] = "staff.skill.compliance.result"

	if wallet_delta > 0.0 and wallet is Dictionary:
		SmaWallet.credit(wallet, wallet_delta, "staff_skill", day)

	st["cooldowns"][role_id] = day
	st["lastIntel"][role_id] = intel
	st["totalUsed"] = int(st.get("totalUsed", 0)) + 1

	return {
		"ok": true,
		"role": role_id,
		"skillId": String(spec["id"]),
		"intel": intel,
		"xp": xp,
		"walletDelta": wallet_delta,
		"companyCashDelta": company_delta,
		"trustDelta": trust_delta,
	}


static func _boost_fund_trust(fund: Dictionary, delta: float) -> void:
	for c in fund.get("clients", []):
		if typeof(c) == TYPE_DICTIONARY:
			c["trust"] = SmaFormat.round_to(clampf(float(c.get("trust", 65.0)) + delta, 0.0, 100.0), 1)


static func _pick_alpha_stock(companies: Dictionary, hot_sectors: Array,
		locked: Array, day: int, seed_str: String) -> Dictionary:
	var best_tk := "APLA"
	var best_score := -1e9
	var best_sector := "technology"
	var best_last := 100.0
	var best_chg := 0.0
	var keys := companies.keys()
	keys.sort()
	var tie_rng := SmaRng.new("%s|alpha-memo|%d" % [seed_str, day])
	for raw_tk in keys:
		var tk := String(raw_tk)
		if locked.has(tk):
			continue
		var cs: Dictionary = companies[tk]
		if bool(cs.get("delisted", false)) or bool(cs.get("isEtf", false)):
			continue
		var meta: Dictionary = cs.get("company", {})
		var sec := String(meta.get("sector", ""))
		var last := float(cs.get("last", 0.0))
		var open_p := maxf(0.01, float(cs.get("open", cs.get("prevClose", last))))
		if last <= 0.0:
			continue
		var chg := (last - open_p) / open_p * 100.0
		var score: float = chg * 1.4 + (3.5 if hot_sectors.has(sec) else 0.0) + tie_rng.next() * 0.4
		if score > best_score:
			best_score = score
			best_tk = tk
			best_sector = sec
			best_last = last
			best_chg = chg
	return {
		"ticker": best_tk,
		"sector": best_sector,
		"last": SmaFormat.round_to(best_last, 2),
		"changePct": SmaFormat.round_to(best_chg, 2),
		"inWave": hot_sectors.has(best_sector),
	}


static func _pick_factor_pair(companies: Dictionary, locked: Array) -> Dictionary:
	var high_tk := "APLA"
	var high_chg := -1e9
	var low_tk := "MSFY"
	var low_chg := 1e9
	var keys := companies.keys()
	keys.sort()
	for raw_tk in keys:
		var tk := String(raw_tk)
		if locked.has(tk):
			continue
		var cs: Dictionary = companies[tk]
		if bool(cs.get("delisted", false)) or bool(cs.get("isEtf", false)):
			continue
		var last := float(cs.get("last", 0.0))
		var base := maxf(0.01, float(cs.get("prevClose", cs.get("open", last))))
		if last <= 0.0:
			continue
		var chg := (last - base) / base * 100.0
		if chg > high_chg:
			high_chg = chg
			high_tk = tk
		if chg < low_chg:
			low_chg = chg
			low_tk = tk
	if high_chg < -1e8:
		high_chg = 0.0
	if low_chg > 1e8:
		low_chg = 0.0
	return {
		"momentumTicker": high_tk,
		"momentumPct": SmaFormat.round_to(high_chg, 2),
		"reversionTicker": low_tk,
		"reversionPct": SmaFormat.round_to(low_chg, 2),
	}


static func _largest_position(fund: Dictionary, mandate: Dictionary, companies: Dictionary) -> Dictionary:
	var pos_map: Dictionary = {}
	var cash := 0.0
	if String(fund.get("status", "none")) == "active" and fund.get("account") is Dictionary:
		pos_map = fund["account"].get("positions", {})
		cash = float(fund["account"].get("cash", 0.0))
	elif typeof(mandate) == TYPE_DICTIONARY and String(mandate.get("status", "none")) == "active":
		pos_map = mandate.get("positions", {})
		cash = float(mandate.get("cash", 0.0))
	var total := maxf(0.0, cash)
	var top_tk := ""
	var top_val := 0.0
	for tk in pos_map.keys():
		var e: Dictionary = pos_map[tk]
		var qty := absf(float(e.get("qty", 0)))
		var p := float(companies.get(tk, {}).get("last", e.get("avgCost", 0.0)))
		var mv := qty * p
		total += mv
		if mv > top_val:
			top_val = mv
			top_tk = String(tk)
	var weight := (top_val / total * 100.0) if total > 0.0 and top_val > 0.0 else 0.0
	return {
		"topTicker": top_tk if top_tk != "" else "--",
		"topWeightPct": SmaFormat.round_to(weight, 1),
	}
