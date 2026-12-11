## Pure logic for Expanded 2-Stage Earnings Call Q&A & Intraday Trading Halt Call-Auctions.
## Kept separate from SmaMarketEvents.TEMPLATES so existing catalyst slots remain untouched.
## Zero UI dependencies; optional career["microEvents"] under SAVE_VERSION = 1.
class_name SmaMicroEvents
extends RefCounted

const QA_INTERVAL := 4
const HALT_INTERVAL := 8
const HALT_WINDOW := 2
const MAX_HISTORY := 20
const LIVE_QUESTIONS := ["q_grossMargin", "q_guidanceCapex", "q_valuationRunup"]
const REPORT_FIELDS := ["surprisePct", "yoyRevenuePct", "preRunupPct", "gmDeltaBps", "capexYoYPct", "impact"]
const REACTION_REASONS := ["guidanceCutOnBeat", "sellTheNews", "marginSlipOnBeat",
	"capexShockOnBeat", "macroHeadwindOnBeat", "beatAndRaise", "solidBeat",
	"badNewsPricedIn", "doubleMiss", "valuationMiss", "inlineDigest"]

const EARNINGS_QA := [
	{
		"id": "qa_apla",
		"ticker": "APLA",
		"epsSurprise": 6.2,
		"revSurprise": 2.4,
		"bestQuestion": "q_margin",
		"questions": ["q_margin", "q_units", "q_buyback"],
		"correctCall": "rally",
	},
	{
		"id": "qa_nvdo",
		"ticker": "NVDO",
		"epsSurprise": 14.8,
		"revSurprise": 11.2,
		"bestQuestion": "q_capex",
		"questions": ["q_capex", "q_backlog", "q_div"],
		"correctCall": "drop",
	},
	{
		"id": "qa_llly",
		"ticker": "LLLY",
		"epsSurprise": 9.1,
		"revSurprise": 7.6,
		"bestQuestion": "q_supply",
		"questions": ["q_supply", "q_pricing", "q_fx"],
		"correctCall": "rally",
	},
	{
		"id": "qa_jgch",
		"ticker": "JGCH",
		"epsSurprise": 4.3,
		"revSurprise": 1.1,
		"bestQuestion": "q_credit",
		"questions": ["q_credit", "q_nim", "q_branches"],
		"correctCall": "drop",
	},
	{
		"id": "qa_amez",
		"ticker": "AMEZ",
		"epsSurprise": 12.5,
		"revSurprise": 4.9,
		"bestQuestion": "q_cloud",
		"questions": ["q_cloud", "q_shipping", "q_headcount"],
		"correctCall": "rally",
	},
	{
		"id": "qa_xomn",
		"ticker": "XOMN",
		"epsSurprise": -3.4,
		"revSurprise": -5.1,
		"bestQuestion": "q_fcf",
		"questions": ["q_fcf", "q_refining", "q_rig"],
		"correctCall": "rally",
	},
]

const HALT_AUCTIONS := [
	{
		"id": "halt_fda",
		"ticker": "LLLY",
		"sector": "healthcare",
		"imbalancePct": 68,
		"bias": "up",
		"baseGap": 0.135,
	},
	{
		"id": "halt_buyout",
		"ticker": "TSMX",
		"sector": "technology",
		"imbalancePct": 42,
		"bias": "fade",
		"baseGap": -0.055,
	},
	{
		"id": "halt_sec",
		"ticker": "NVDO",
		"sector": "technology",
		"imbalancePct": -61,
		"bias": "down",
		"baseGap": -0.115,
	},
	{
		"id": "halt_guidance",
		"ticker": "MSFY",
		"sector": "technology",
		"imbalancePct": 54,
		"bias": "up",
		"baseGap": 0.085,
	},
]

const AUCTION_CHOICES := [
	{"id": "bid_aggressive", "stake": 600.0},
	{"id": "bid_limit", "stake": 350.0},
	{"id": "fade_auction", "stake": 500.0},
	{"id": "stand_aside", "stake": 0.0},
]


static func create_state() -> Dictionary:
	return {
		"activeQa": {},
		"lastQaDay": -999,
		"lastLiveQaDay": -999,
		"qaSolved": [],
		"qaHits": 0,
		"qaTotal": 0,
		"activeHalt": {},
		"lastHaltDay": -999,
		"haltSpawnCount": 0,
		"haltResolved": 0,
		"history": [],
	}


static func ensure_state(career: Dictionary) -> Dictionary:
	if not career.has("microEvents") or typeof(career.get("microEvents")) != TYPE_DICTIONARY:
		career["microEvents"] = create_state()
	return career["microEvents"]


static func qa_by_id(qid: String) -> Dictionary:
	for q in EARNINGS_QA:
		if String(q["id"]) == qid:
			return q
	return {}


static func halt_by_id(hid: String) -> Dictionary:
	for h in HALT_AUCTIONS:
		if String(h["id"]) == hid:
			return h
	return {}


static func _vnum(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v))


static func _report_id(report: Dictionary) -> String:
	return "report_%s_%d" % [report["ticker"], int(report["quarter"])]


static func _valid_report(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	var report: Dictionary = raw
	return report.get("ticker") is String and not SmaCompanyCatalog.get_company(report["ticker"]).is_empty() \
		and _vnum(report.get("quarter")) and float(report["quarter"]) == floorf(float(report["quarter"])) \
		and int(report["quarter"]) >= SmaFundamentals.FIRST_QUARTER \
		and report.get("periodLabel", "") is String and _vnum(report.get("day", 0)) \
		and report.get("guidance") in ["cut", "maintain", "raise"] \
		and report.get("reactionReason") in REACTION_REASONS \
		and REPORT_FIELDS.all(func(field): return _vnum(report.get(field)))


static func _live_question(report: Dictionary) -> String:
	match report["reactionReason"]:
		"marginSlipOnBeat":
			return "q_grossMargin"
		"guidanceCutOnBeat", "capexShockOnBeat", "beatAndRaise", "doubleMiss":
			return "q_guidanceCapex"
		"badNewsPricedIn":
			if report["guidance"] == "raise":
				return "q_guidanceCapex"
	return "q_valuationRunup"


static func _report_snapshot(report: Dictionary, day: int) -> Dictionary:
	var snapshot := {"ticker": report["ticker"], "quarter": int(report["quarter"]),
		"periodLabel": String(report.get("periodLabel", "")), "day": int(report.get("day", day)),
		"guidance": report["guidance"], "reactionReason": report["reactionReason"]}
	for field: String in REPORT_FIELDS:
		snapshot[field] = float(report[field])
	snapshot["gmDeltaBps"] = int(report["gmDeltaBps"])
	return snapshot


static func _qa_definition(active: Dictionary) -> Dictionary:
	if not active.has("report"):
		return qa_by_id(String(active.get("id", "")))
	var report: Dictionary = active["report"]
	var impact := float(report["impact"])
	return {
		"id": active["id"], "ticker": report["ticker"],
		"epsSurprise": report["surprisePct"], "revSurprise": report["yoyRevenuePct"],
		"questions": LIVE_QUESTIONS, "bestQuestion": _live_question(report),
		"correctCall": "hedge" if is_zero_approx(impact) else ("rally" if impact > 0.0 else "drop"),
	}


static func is_valid(raw: Variant) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = raw
	for k in ["qaHits", "qaTotal", "haltSpawnCount", "haltResolved"]:
		if d.has(k) and (not _vnum(d[k]) or int(d[k]) < 0):
			return false
	for dk in ["lastQaDay", "lastLiveQaDay", "lastHaltDay"]:
		if d.has(dk) and not _vnum(d[dk]):
			return false
	if d.has("activeQa"):
		if typeof(d["activeQa"]) != TYPE_DICTIONARY:
			return false
		var aq: Dictionary = d["activeQa"]
		if not aq.is_empty():
			if aq.has("report") and (not _valid_report(aq["report"]) or aq.get("id") != _report_id(aq["report"])):
				return false
			var def := _qa_definition(aq)
			if def.is_empty() or not _vnum(aq.get("spawnDay", 0)) or not aq.get("askedQuestion", "") is String:
				return false
			if aq.has("report") and aq.get("askedQuestion", "") != "" and aq["askedQuestion"] not in def["questions"]:
				return false
	if d.has("activeHalt"):
		if typeof(d["activeHalt"]) != TYPE_DICTIONARY:
			return false
		var ah: Dictionary = d["activeHalt"]
		if not ah.is_empty() and halt_by_id(String(ah.get("id", ""))).is_empty():
			return false
	if d.has("qaSolved") and typeof(d["qaSolved"]) != TYPE_ARRAY:
		return false
	if d.has("history") and typeof(d["history"]) != TYPE_ARRAY:
		return false
	return true


static func normalize_state(raw: Variant) -> Dictionary:
	var st := create_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return st
	var d: Dictionary = raw
	st["qaHits"] = maxi(0, int(d.get("qaHits", 0)))
	st["qaTotal"] = maxi(0, int(d.get("qaTotal", 0)))
	st["haltSpawnCount"] = maxi(0, int(d.get("haltSpawnCount", 0)))
	st["haltResolved"] = maxi(0, int(d.get("haltResolved", 0)))
	if _vnum(d.get("lastQaDay")):
		st["lastQaDay"] = int(d["lastQaDay"])
	if _vnum(d.get("lastLiveQaDay")):
		st["lastLiveQaDay"] = int(d["lastLiveQaDay"])
	if _vnum(d.get("lastHaltDay")):
		st["lastHaltDay"] = int(d["lastHaltDay"])
	if typeof(d.get("qaSolved")) == TYPE_ARRAY:
		var clean_s: Array = []
		for sid in d["qaSolved"]:
			var s := String(sid)
			if not qa_by_id(s).is_empty() and not clean_s.has(s):
				clean_s.append(s)
		st["qaSolved"] = clean_s
	if typeof(d.get("activeQa")) == TYPE_DICTIONARY and not (d["activeQa"] as Dictionary).is_empty():
		var aq: Dictionary = d["activeQa"]
		var qid := String(aq.get("id", ""))
		if is_valid({"activeQa": aq}):
			st["activeQa"] = {
				"id": qid,
				"spawnDay": maxi(0, int(aq.get("spawnDay", 0))),
				"askedQuestion": String(aq.get("askedQuestion", "")),
				"gotSharpClue": bool(aq.get("gotSharpClue", false)),
			}
			if aq.has("report"):
				st["activeQa"]["report"] = _report_snapshot(aq["report"], int(st["activeQa"]["spawnDay"]))
				st["activeQa"]["gotSharpClue"] = aq.get("askedQuestion", "") == _live_question(aq["report"])
	if typeof(d.get("activeHalt")) == TYPE_DICTIONARY and not (d["activeHalt"] as Dictionary).is_empty():
		var ah: Dictionary = d["activeHalt"]
		var hid := String(ah.get("id", ""))
		if not halt_by_id(hid).is_empty():
			var sd := maxi(0, int(ah.get("spawnDay", 0)))
			st["activeHalt"] = {
				"id": hid,
				"ticker": String(ah.get("ticker", halt_by_id(hid)["ticker"])),
				"refPrice": maxf(1.0, float(ah.get("refPrice", 100.0))),
				"spawnDay": sd,
				"expiresDay": maxi(sd, int(ah.get("expiresDay", sd + HALT_WINDOW))),
			}
	var hist: Array = []
	if typeof(d.get("history")) == TYPE_ARRAY:
		for h in d["history"]:
			if typeof(h) == TYPE_DICTIONARY:
				hist.append({
					"kind": String(h.get("kind", "")),
					"id": String(h.get("id", "")),
					"day": maxi(0, int(h.get("day", 0))),
					"pnl": float(h.get("pnl", 0.0)),
					"hit": bool(h.get("hit", false)),
				})
	if hist.size() > MAX_HISTORY:
		hist = hist.slice(hist.size() - MAX_HISTORY)
	st["history"] = hist
	return st


static func spawn_qa(career: Dictionary, day: int, seed_str: String, force_id: String = "",
		report: Dictionary = {}) -> Dictionary:
	var st := ensure_state(career)
	if _valid_report(report):
		var snapshot := _report_snapshot(report, day)
		st["activeQa"] = {"id": _report_id(snapshot), "report": snapshot, "spawnDay": day,
			"askedQuestion": "", "gotSharpClue": false}
		st["lastQaDay"] = day
		st["lastLiveQaDay"] = day
		return st["activeQa"].duplicate(true)
	var def := qa_by_id(force_id) if force_id != "" else {}
	if def.is_empty():
		var total := int(st.get("qaTotal", 0))
		var solved: Array = st.get("qaSolved", [])
		var unseen: Array = []
		for q in EARNINGS_QA:
			if not solved.has(String(q["id"])):
				unseen.append(q)
		var pool: Array = unseen if not unseen.is_empty() else EARNINGS_QA
		var rng := SmaRng.new("%s|qa-pick|%d|%d" % [seed_str, day, total])
		def = pool[int(floorf(rng.next() * float(pool.size()))) % pool.size()]
	st["activeQa"] = {
		"id": String(def["id"]),
		"spawnDay": day,
		"askedQuestion": "",
		"gotSharpClue": false,
	}
	st["lastQaDay"] = day
	return (st["activeQa"] as Dictionary).duplicate()


static func ask_qa_question(career: Dictionary, question_id: String) -> Dictionary:
	var st := ensure_state(career)
	var aq: Dictionary = st.get("activeQa", {})
	if aq.is_empty():
		return {"ok": false, "error": "micro.qa.errorNone"}
	if String(aq.get("askedQuestion", "")) != "":
		return {"ok": false, "error": "micro.qa.errorAlreadyAsked"}
	var def := _qa_definition(aq)
	if not (def.get("questions", []) as Array).has(question_id):
		return {"ok": false, "error": "micro.qa.errorQuestion"}
	var sharp := question_id == String(def["bestQuestion"])
	aq["askedQuestion"] = question_id
	aq["gotSharpClue"] = sharp
	return {
		"ok": true,
		"qaId": String(def["id"]),
		"questionId": question_id,
		"sharp": sharp,
		"xp": 15 if sharp else 6,
	}


static func answer_qa_call(career: Dictionary, wallet: Dictionary, call_id: String, day: int) -> Dictionary:
	if call_id not in ["rally", "drop", "hedge"]:
		return {"ok": false, "error": "micro.qa.errorCall"}
	var st := ensure_state(career)
	var aq: Dictionary = st.get("activeQa", {})
	if aq.is_empty():
		return {"ok": false, "error": "micro.qa.errorNone"}
	var qid := String(aq["id"])
	var def := _qa_definition(aq)
	if aq.has("report") and String(aq.get("askedQuestion", "")).is_empty():
		return {"ok": false, "error": "micro.qa.errorAskFirst"}
	var sharp := bool(aq.get("gotSharpClue", false))
	var correct := String(def["correctCall"])
	var hit := call_id == correct
	var payout := 0.0
	var xp := 20
	var composure_delta := 0.0
	if call_id == "hedge":
		payout = 85.0
		xp = 24
		composure_delta = 5.0
	elif hit:
		payout = 280.0 if sharp else 200.0
		xp = 55 if sharp else 40
		composure_delta = 6.0
	else:
		payout = 0.0
		xp = 18
		composure_delta = -4.0

	if hit:
		st["qaHits"] = int(st.get("qaHits", 0)) + 1
	if payout > 0.0:
		SmaWallet.credit(wallet, payout, "micro_event", day)
	st["qaTotal"] = int(st.get("qaTotal", 0)) + 1
	var solved: Array = st.get("qaSolved", [])
	if hit and not aq.has("report") and not solved.has(qid):
		solved.append(qid)
	st["qaSolved"] = solved
	st["activeQa"] = {}
	st["lastQaDay"] = day
	var hist: Array = st.get("history", [])
	hist.append({"kind": "qa", "id": qid, "day": day, "pnl": payout, "hit": hit})
	if hist.size() > MAX_HISTORY:
		hist = hist.slice(hist.size() - MAX_HISTORY)
	st["history"] = hist
	return {
		"ok": true,
		"qaId": qid,
		"ticker": String(def["ticker"]),
		"callId": call_id,
		"correctCall": correct,
		"hit": hit,
		"sharp": sharp,
		"payout": payout,
		"xp": xp,
		"composureDelta": composure_delta,
	}


static func spawn_halt(career: Dictionary, day: int, seed_str: String,
		ref_prices: Dictionary = {}, force_id: String = "") -> Dictionary:
	var st := ensure_state(career)
	var def := halt_by_id(force_id) if force_id != "" else {}
	var cnt := int(st.get("haltSpawnCount", 0))
	if def.is_empty():
		var rng := SmaRng.new("%s|halt-pick|%d|%d" % [seed_str, day, cnt])
		def = HALT_AUCTIONS[(cnt + int(floorf(rng.next() * 2.0))) % HALT_AUCTIONS.size()]
	var tk := String(def["ticker"])
	var ref_p := maxf(10.0, SmaFormat.round_to(float(ref_prices.get(tk, 120.0)), 2))
	var ah := {
		"id": String(def["id"]),
		"ticker": tk,
		"refPrice": ref_p,
		"spawnDay": day,
		"expiresDay": day + HALT_WINDOW,
	}
	st["activeHalt"] = ah
	st["lastHaltDay"] = day
	st["haltSpawnCount"] = cnt + 1
	return ah.duplicate()


static func resolve_halt(career: Dictionary, wallet: Dictionary, choice_id: String,
		day: int, seed_str: String, wave: Dictionary = {}) -> Dictionary:
	var st := ensure_state(career)
	var ah: Dictionary = st.get("activeHalt", {})
	if ah.is_empty():
		return {"ok": false, "error": "micro.halt.errorNone"}
	var cdef: Dictionary = {}
	for c in AUCTION_CHOICES:
		if String(c["id"]) == choice_id:
			cdef = c
			break
	if cdef.is_empty():
		return {"ok": false, "error": "micro.halt.errorChoice"}
	var stake := float(cdef["stake"])
	if stake > 0.0 and float(wallet.get("cash", 0.0)) + 0.001 < stake:
		return {"ok": false, "error": "wallet.insufficient"}

	var hid := String(ah["id"])
	var gap := halt_gap(hid, day, seed_str, wave)
	var ref_p := float(ah.get("refPrice", 100.0))
	var clear_p := maxf(1.0, SmaFormat.round_to(ref_p * (1.0 + gap), 2))
	var gap_pct := SmaFormat.round_to(gap * 100.0, 1)

	var net_pnl := 0.0
	var xp := 22
	var rep := 0
	var hit := false
	match choice_id:
		"bid_aggressive":
			net_pnl = SmaFormat.round_to(stake * (gap * 2.2), 2)
			hit = gap > 0.0
			xp = 48 if hit else 24
			rep = 5 if hit else 0
		"bid_limit":
			# Patient limit bid captures positive pops cleanly with halved downside.
			net_pnl = SmaFormat.round_to(stake * (gap * 1.4 if gap > 0.0 else gap * 0.6), 2)
			hit = gap > 0.0
			xp = 38 if hit else 24
			rep = 3 if hit else 0
		"fade_auction":
			net_pnl = SmaFormat.round_to(stake * (-gap * 2.1), 2)
			hit = gap < 0.0
			xp = 50 if hit else 24
			rep = 6 if hit else 0
		_:
			net_pnl = 0.0
			hit = absf(gap) < 0.06
			xp = 18

	if net_pnl > 0.0:
		SmaWallet.credit(wallet, net_pnl, "micro_event", day)
	elif net_pnl < 0.0:
		var loss_amt := minf(absf(net_pnl), maxf(0.0, float(wallet.get("cash", 0.0))))
		if loss_amt >= 0.01:
			SmaWallet.charge(wallet, loss_amt, "micro_event", day, false)
		net_pnl = -SmaFormat.round_to(loss_amt, 2)

	st["activeHalt"] = {}
	st["haltResolved"] = int(st.get("haltResolved", 0)) + 1
	var hist: Array = st.get("history", [])
	hist.append({"kind": "halt", "id": hid, "day": day, "pnl": net_pnl, "hit": hit})
	if hist.size() > MAX_HISTORY:
		hist = hist.slice(hist.size() - MAX_HISTORY)
	st["history"] = hist
	return {
		"ok": true,
		"haltId": hid,
		"ticker": String(ah["ticker"]),
		"choiceId": choice_id,
		"refPrice": ref_p,
		"clearPrice": clear_p,
		"gapPct": gap_pct,
		"multiplier": 1.0 + gap,
		"netPnl": net_pnl,
		"hit": hit,
		"xp": xp,
		"rep": rep,
	}


static func halt_gap(id: String, day: int, seed_str: String, wave: Dictionary) -> float:
	var def := halt_by_id(id)
	var sector := String(def["sector"])
	var wave_adj := 0.03 if sector in wave.get("hot", []) else (-0.03 if sector in wave.get("cold", []) else 0.0)
	var rng := SmaRng.new("%s|halt-clear|%s|%d" % [seed_str, id, day])
	return clampf(float(def["baseGap"]) + wave_adj + rng.range_float(-0.025, 0.025), -0.22, 0.24)


static func expire_halt(career: Dictionary, day: int) -> String:
	var st := ensure_state(career)
	var ah: Dictionary = st.get("activeHalt", {})
	if not ah.is_empty() and day > int(ah.get("expiresDay", 0)):
		st["activeHalt"] = {}
		return String(ah["id"])
	return ""


static func advance_day(career: Dictionary, day: int, seed_str: String,
		ref_prices: Dictionary = {}, reports: Array = [], unified: bool = false) -> Dictionary:
	var st := ensure_state(career)
	var out := {"qaSpawned": {}, "haltSpawned": {}, "haltExpired": expire_halt(career, day)}
	var active: Dictionary = st.get("activeQa", {})
	for report: Dictionary in reports:
		if report.get("kind") != "earnings" or not _valid_report(report):
			continue
		st["lastLiveQaDay"] = day
		# Preserve a briefing already in progress, including its asked question.
		if active.get("askedQuestion", "") == "" and active.get("id", "") != _report_id(report):
			out["qaSpawned"] = spawn_qa(career, day, seed_str, "", report)
		break
	if active.is_empty() and out["qaSpawned"].is_empty() and day >= (QA_INTERVAL if unified else 1) \
			and day - maxi(int(st["lastQaDay"]), int(st.get("lastLiveQaDay", -999))) >= QA_INTERVAL:
		out["qaSpawned"] = spawn_qa(career, day, seed_str)
	if (st.get("activeHalt", {}) as Dictionary).is_empty() and day >= 4:
		if day - int(st.get("lastHaltDay", -999)) >= HALT_INTERVAL:
			out["haltSpawned"] = spawn_halt(career, day, seed_str, ref_prices)
	return out


static func qa_view(career: Dictionary) -> Dictionary:
	var raw: Variant = career.get("microEvents", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	var aq: Dictionary = d.get("activeQa", {})
	if aq.is_empty():
		return {}
	var qid := String(aq.get("id", ""))
	var def := _qa_definition(aq)
	if def.is_empty():
		return {}
	return {
		"id": qid,
		"ticker": String(def["ticker"]),
		"epsSurprise": float(def["epsSurprise"]),
		"revSurprise": float(def["revSurprise"]),
		"questions": def["questions"].duplicate(),
		"report": aq.get("report", {}).duplicate(true),
		"askedQuestion": String(aq.get("askedQuestion", "")),
		"gotSharpClue": bool(aq.get("gotSharpClue", false)),
		"solvedCount": (d.get("qaSolved", []) as Array).size(),
		"totalCatalog": EARNINGS_QA.size(),
		"qaHits": int(d.get("qaHits", 0)),
		"qaTotal": int(d.get("qaTotal", 0)),
	}


static func halt_view(career: Dictionary, day: int) -> Dictionary:
	var raw: Variant = career.get("microEvents", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var ah: Dictionary = (raw as Dictionary).get("activeHalt", {})
	if ah.is_empty():
		return {}
	var hid := String(ah.get("id", ""))
	var def := halt_by_id(hid)
	if def.is_empty():
		return {}
	return {
		"id": hid,
		"ticker": String(ah.get("ticker", def["ticker"])),
		"sector": String(def["sector"]),
		"refPrice": float(ah.get("refPrice", 100.0)),
		"imbalancePct": int(def["imbalancePct"]),
		"daysLeft": maxi(0, int(ah.get("expiresDay", day)) - day + 1),
		"choices": AUCTION_CHOICES,
	}
