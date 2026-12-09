## Pure logic for Trading Floor 1v1 Classmate Duels & Seasonal 4-Trader Championship Cup.
## Competes against real live simulated equity of Gu Yan, Chen Xi, and Lao Chen
## over timed multi-session windows (no fake coin flips). Zero UI dependencies.
## Stored optionally inside career["duels"] under SAVE_VERSION = 1.
class_name SmaDuels
extends RefCounted

const COOLDOWN_DAYS := 2
const MAX_HISTORY := 20

const FORMATS := [
	{
		"id": "gu_yan",
		"kind": "duel",
		"opponent": "gu_yan",
		"colorHex": "#d98c5f",
		"portrait": "res://assets/portraits/pixel/gu_yan.png",
		"days": 5,
		"minRank": 1,
		"ddPenalty": 0.0,
		"ddCap": 99.0,
		"prize": 650.0,
		"xp": 140,
		"rep": 10,
		"bondGain": 8,
	},
	{
		"id": "chen_xi",
		"kind": "duel",
		"opponent": "chen_xi",
		"colorHex": "#6fa8dc",
		"portrait": "res://assets/portraits/pixel/chen_xi.png",
		"days": 5,
		"minRank": 1,
		"ddPenalty": 1.4,
		"ddCap": 99.0,
		"prize": 800.0,
		"xp": 160,
		"rep": 12,
		"bondGain": 8,
	},
	{
		"id": "lao_chen",
		"kind": "duel",
		"opponent": "lao_chen",
		"colorHex": "#4ade80",
		"portrait": "res://assets/portraits/pixel/lao_chen.png",
		"days": 5,
		"minRank": 1,
		"ddPenalty": 2.0,
		"ddCap": 4.0,
		"prize": 750.0,
		"xp": 150,
		"rep": 11,
		"bondGain": 8,
	},
	{
		"id": "tournament_cup",
		"kind": "cup",
		"opponent": "all",
		"colorHex": "#fbbf24",
		"portrait": "res://assets/portraits/pixel/lin_lan.png",
		"days": 8,
		"minRank": 2,
		"ddPenalty": 1.2,
		"ddCap": 99.0,
		"prize": 1500.0,
		"xp": 260,
		"rep": 18,
		"bondGain": 6,
	},
]


static func create_state() -> Dictionary:
	return {
		"active": {},
		"lastEndDay": -999,
		"wins": 0,
		"losses": 0,
		"draws": 0,
		"cupTitles": 0,
		"totalPrize": 0.0,
		"history": [],
	}


static func ensure_state(career: Dictionary) -> Dictionary:
	if not career.has("duels") or typeof(career.get("duels")) != TYPE_DICTIONARY:
		career["duels"] = create_state()
	return career["duels"]


static func format_def(format_id: String) -> Dictionary:
	for f in FORMATS:
		if String(f["id"]) == format_id:
			return f
	return {}


static func _vnum(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v))


static func is_valid(raw: Variant) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = raw
	for k in ["wins", "losses", "draws", "cupTitles"]:
		if d.has(k) and (not _vnum(d[k]) or int(d[k]) < 0):
			return false
	if d.has("lastEndDay") and not _vnum(d["lastEndDay"]):
		return false
	if d.has("totalPrize") and (not _vnum(d["totalPrize"]) or float(d["totalPrize"]) < 0.0):
		return false
	if d.has("active"):
		if typeof(d["active"]) != TYPE_DICTIONARY:
			return false
		var act: Dictionary = d["active"]
		if not act.is_empty():
			if format_def(String(act.get("formatId", ""))).is_empty():
				return false
			if not _vnum(act.get("playerStart", 0.0)) or float(act.get("playerStart", 0.0)) <= 0.0:
				return false
	if d.has("history") and typeof(d["history"]) != TYPE_ARRAY:
		return false
	return true


static func normalize_state(raw: Variant) -> Dictionary:
	var st := create_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return st
	var d: Dictionary = raw
	st["wins"] = maxi(0, int(d.get("wins", 0)))
	st["losses"] = maxi(0, int(d.get("losses", 0)))
	st["draws"] = maxi(0, int(d.get("draws", 0)))
	st["cupTitles"] = maxi(0, int(d.get("cupTitles", 0)))
	if _vnum(d.get("lastEndDay")):
		st["lastEndDay"] = int(d["lastEndDay"])
	if _vnum(d.get("totalPrize")):
		st["totalPrize"] = maxf(0.0, SmaFormat.round_to(float(d["totalPrize"]), 2))
	if typeof(d.get("active")) == TYPE_DICTIONARY and not (d["active"] as Dictionary).is_empty():
		var act: Dictionary = d["active"]
		var fid := String(act.get("formatId", ""))
		if not format_def(fid).is_empty():
			var pstart := maxf(1.0, float(act.get("playerStart", 100000.0)))
			var rstarts := {}
			var rpeaks := {}
			var rmdd := {}
			for rid in ["gu_yan", "chen_xi", "lao_chen"]:
				var rs := maxf(1.0, float((act.get("rivalStarts", {}) as Dictionary).get(rid, 100000.0)))
				rstarts[rid] = rs
				rpeaks[rid] = maxf(rs, float((act.get("rivalPeaks", {}) as Dictionary).get(rid, rs)))
				rmdd[rid] = maxf(0.0, float((act.get("rivalMaxDd", {}) as Dictionary).get(rid, 0.0)))
			st["active"] = {
				"formatId": fid,
				"startDay": maxi(0, int(act.get("startDay", 0))),
				"endDay": maxi(0, int(act.get("endDay", 5))),
				"playerStart": pstart,
				"playerPeak": maxf(pstart, float(act.get("playerPeak", pstart))),
				"playerMaxDd": maxf(0.0, float(act.get("playerMaxDd", 0.0))),
				"rivalStarts": rstarts,
				"rivalPeaks": rpeaks,
				"rivalMaxDd": rmdd,
			}
	var hist: Array = []
	if typeof(d.get("history")) == TYPE_ARRAY:
		for h in d["history"]:
			if typeof(h) == TYPE_DICTIONARY:
				hist.append({
					"formatId": String(h.get("formatId", "")),
					"day": maxi(0, int(h.get("day", 0))),
					"outcome": String(h.get("outcome", "draw")),
					"playerScore": float(h.get("playerScore", 0.0)),
					"bestRivalScore": float(h.get("bestRivalScore", 0.0)),
					"prize": float(h.get("prize", 0.0)),
				})
	if hist.size() > MAX_HISTORY:
		hist = hist.slice(hist.size() - MAX_HISTORY)
	st["history"] = hist
	return st


static func _rival_equities(exchange_state: Dictionary, start_cash: float) -> Dictionary:
	var out := {}
	for rdef in SmaRivals.RIVALS:
		var sim := SmaRivals.simulate_rival(exchange_state, rdef, start_cash)
		out[String(rdef["id"])] = maxf(1.0, float(sim.get("equity", start_cash)))
	return out


static func cooldown_remaining(career: Dictionary, day: int) -> int:
	var raw: Variant = career.get("duels", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return 0
	var last_d := int((raw as Dictionary).get("lastEndDay", -999))
	return maxi(0, COOLDOWN_DAYS - (day - last_d))


static func start_match(career: Dictionary, format_id: String, exchange_state: Dictionary,
		player_equity: float, start_cash: float, day: int, rank: int) -> Dictionary:
	var st := ensure_state(career)
	if not (st.get("active", {}) as Dictionary).is_empty():
		return {"ok": false, "error": "duel.errorActive"}
	var fdef := format_def(format_id)
	if fdef.is_empty():
		return {"ok": false, "error": "duel.errorFormat"}
	if rank < int(fdef["minRank"]):
		return {"ok": false, "error": "duel.errorRank"}
	var rem := cooldown_remaining(career, day)
	if rem > 0:
		return {"ok": false, "error": "duel.errorCooldown", "remaining": rem}
	var p_eq := maxf(1.0, player_equity)
	var reqs := _rival_equities(exchange_state, start_cash)
	var act := {
		"formatId": format_id,
		"startDay": day,
		"endDay": day + int(fdef["days"]),
		"playerStart": SmaFormat.round_to(p_eq, 2),
		"playerPeak": SmaFormat.round_to(p_eq, 2),
		"playerMaxDd": 0.0,
		"rivalStarts": reqs.duplicate(),
		"rivalPeaks": reqs.duplicate(),
		"rivalMaxDd": {"gu_yan": 0.0, "chen_xi": 0.0, "lao_chen": 0.0},
	}
	st["active"] = act
	return {"ok": true, "formatId": format_id, "endDay": int(act["endDay"]), "days": int(fdef["days"])}


static func _sample_drawdowns(act: Dictionary, player_equity: float, reqs: Dictionary) -> void:
	var peq := maxf(1.0, player_equity)
	var ppeak := maxf(float(act.get("playerPeak", peq)), peq)
	act["playerPeak"] = ppeak
	var pdd := (ppeak - peq) / ppeak * 100.0 if ppeak > 0.0 else 0.0
	act["playerMaxDd"] = maxf(float(act.get("playerMaxDd", 0.0)), pdd)
	var rpeaks: Dictionary = act.get("rivalPeaks", {})
	var rmdd: Dictionary = act.get("rivalMaxDd", {})
	for rid in ["gu_yan", "chen_xi", "lao_chen"]:
		var re := maxf(1.0, float(reqs.get(rid, 100000.0)))
		var rp := maxf(float(rpeaks.get(rid, re)), re)
		rpeaks[rid] = rp
		var rdd := (rp - re) / rp * 100.0 if rp > 0.0 else 0.0
		rmdd[rid] = maxf(float(rmdd.get(rid, 0.0)), rdd)
	act["rivalPeaks"] = rpeaks
	act["rivalMaxDd"] = rmdd


static func _score_for(ret_pct: float, dd_pct: float, fdef: Dictionary) -> float:
	var s := ret_pct - dd_pct * float(fdef["ddPenalty"])
	if dd_pct > float(fdef["ddCap"]):
		s -= (dd_pct - float(fdef["ddCap"])) * 5.0
	return SmaFormat.round_to(s, 2)


static func live_view(career: Dictionary, exchange_state: Dictionary,
		player_equity: float, start_cash: float, day: int) -> Dictionary:
	var raw: Variant = career.get("duels", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var act: Dictionary = (raw as Dictionary).get("active", {})
	if act.is_empty():
		return {}
	var fid := String(act.get("formatId", ""))
	var fdef := format_def(fid)
	if fdef.is_empty():
		return {}
	var reqs := _rival_equities(exchange_state, start_cash)
	var pstart := maxf(1.0, float(act.get("playerStart", player_equity)))
	var pret := SmaFormat.round_to((player_equity - pstart) / pstart * 100.0, 2)
	var ppeak := maxf(float(act.get("playerPeak", pstart)), player_equity)
	var pdd := SmaFormat.round_to(maxf(float(act.get("playerMaxDd", 0.0)),
		(ppeak - player_equity) / maxf(1.0, ppeak) * 100.0), 2)
	var pscore := _score_for(pret, pdd, fdef)

	var opp_ids: Array[String] = []
	if String(fdef["kind"]) == "cup":
		opp_ids = ["gu_yan", "chen_xi", "lao_chen"]
	else:
		opp_ids = [String(fdef["opponent"])]
	var standings: Array[Dictionary] = [{
		"id": "player", "isPlayer": true, "returnPct": pret, "maxDd": pdd, "score": pscore,
	}]
	var best_rival_score := -99999.0
	for rid in opp_ids:
		var rstart := maxf(1.0, float((act.get("rivalStarts", {}) as Dictionary).get(rid, start_cash)))
		var rnow := float(reqs.get(rid, rstart))
		var rret := SmaFormat.round_to((rnow - rstart) / rstart * 100.0, 2)
		var rpeak := maxf(float((act.get("rivalPeaks", {}) as Dictionary).get(rid, rstart)), rnow)
		var rdd := SmaFormat.round_to(maxf(float((act.get("rivalMaxDd", {}) as Dictionary).get(rid, 0.0)),
			(rpeak - rnow) / maxf(1.0, rpeak) * 100.0), 2)
		var rscore := _score_for(rret, rdd, fdef)
		best_rival_score = maxf(best_rival_score, rscore)
		standings.append({
			"id": rid, "isPlayer": false, "returnPct": rret, "maxDd": rdd, "score": rscore,
		})
	standings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := float(a["score"])
		var sb := float(b["score"])
		if not is_equal_approx(sa, sb):
			return sa > sb
		return bool(a["isPlayer"]) and not bool(b["isPlayer"]))
	var prank := 1
	for i in standings.size():
		standings[i]["rank"] = i + 1
		if bool(standings[i]["isPlayer"]):
			prank = i + 1
	return {
		"formatId": fid,
		"kind": String(fdef["kind"]),
		"opponent": String(fdef["opponent"]),
		"colorHex": String(fdef["colorHex"]),
		"startDay": int(act["startDay"]),
		"endDay": int(act["endDay"]),
		"daysLeft": maxi(0, int(act["endDay"]) - day),
		"totalDays": int(fdef["days"]),
		"prize": float(fdef["prize"]),
		"ddCap": float(fdef["ddCap"]),
		"ddBreached": pdd > float(fdef["ddCap"]),
		"playerReturnPct": pret,
		"playerMaxDd": pdd,
		"playerScore": pscore,
		"bestRivalScore": best_rival_score,
		"leadSpread": SmaFormat.round_to(pscore - best_rival_score, 2),
		"playerRank": prank,
		"standings": standings,
	}


static func advance_day(career: Dictionary, wallet: Dictionary, exchange_state: Dictionary,
		player_equity: float, start_cash: float, day: int) -> Dictionary:
	var st := ensure_state(career)
	var act: Dictionary = st.get("active", {})
	if act.is_empty():
		return {}
	var reqs := _rival_equities(exchange_state, start_cash)
	_sample_drawdowns(act, player_equity, reqs)
	if day < int(act.get("endDay", day + 1)):
		return {}

	var view := live_view(career, exchange_state, player_equity, start_cash, day)
	var fid := String(view["formatId"])
	var fdef := format_def(fid)
	var pscore := float(view["playerScore"])
	var rscore := float(view["bestRivalScore"])
	var diff := pscore - rscore
	var outcome := "loss"
	if bool(view.get("ddBreached", false)):
		outcome = "loss"
	elif diff > 0.05:
		outcome = "win"
	elif absf(diff) <= 0.05:
		outcome = "draw"

	var prize := 0.0
	var xp := 45
	var rep := 0
	var bond_targets: Array[String] = []
	var bond_gain := 0
	if outcome == "win":
		prize = float(fdef["prize"])
		xp = int(fdef["xp"])
		rep = int(fdef["rep"])
		bond_gain = int(fdef["bondGain"])
		st["wins"] = int(st.get("wins", 0)) + 1
		if String(fdef["kind"]) == "cup":
			st["cupTitles"] = int(st.get("cupTitles", 0)) + 1
			bond_targets = ["gu_yan", "chen_xi", "lao_chen"]
		else:
			bond_targets = [String(fdef["opponent"])]
	elif outcome == "draw":
		prize = SmaFormat.round_to(float(fdef["prize"]) * 0.35, 2)
		xp = int(roundf(float(fdef["xp"]) * 0.5))
		rep = int(roundf(float(fdef["rep"]) * 0.4))
		bond_gain = 4
		st["draws"] = int(st.get("draws", 0)) + 1
		if String(fdef["kind"]) == "cup":
			bond_targets = ["gu_yan", "chen_xi", "lao_chen"]
		else:
			bond_targets = [String(fdef["opponent"])]
	else:
		st["losses"] = int(st.get("losses", 0)) + 1
		bond_gain = 2
		if String(fdef["kind"]) == "duel":
			bond_targets = [String(fdef["opponent"])]
		else:
			bond_targets = ["lin_lan"]

	if prize > 0.0:
		SmaWallet.credit(wallet, prize, "duel_prize", day)
		st["totalPrize"] = SmaFormat.round_to(float(st.get("totalPrize", 0.0)) + prize, 2)

	st["active"] = {}
	st["lastEndDay"] = day
	var hist: Array = st.get("history", [])
	hist.append({
		"formatId": fid, "day": day, "outcome": outcome,
		"playerScore": pscore, "bestRivalScore": rscore, "prize": prize,
	})
	if hist.size() > MAX_HISTORY:
		hist = hist.slice(hist.size() - MAX_HISTORY)
	st["history"] = hist

	return {
		"settled": true,
		"formatId": fid,
		"kind": String(fdef["kind"]),
		"outcome": outcome,
		"playerScore": pscore,
		"bestRivalScore": rscore,
		"playerReturnPct": float(view["playerReturnPct"]),
		"playerMaxDd": float(view["playerMaxDd"]),
		"prize": prize,
		"xp": xp,
		"rep": rep,
		"bondTargets": bond_targets,
		"bondGain": bond_gain,
		"ddBreached": bool(view.get("ddBreached", false)),
	}


static func record_summary(career: Dictionary, day: int) -> Dictionary:
	var raw: Variant = career.get("duels", {})
	var st: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else create_state()
	return {
		"wins": int(st.get("wins", 0)),
		"losses": int(st.get("losses", 0)),
		"draws": int(st.get("draws", 0)),
		"cupTitles": int(st.get("cupTitles", 0)),
		"totalPrize": float(st.get("totalPrize", 0.0)),
		"cooldownLeft": cooldown_remaining(career, day),
		"history": st.get("history", []),
	}
