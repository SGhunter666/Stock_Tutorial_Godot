## Pure post-graduation Season 2 ("远望合伙人篇 · Farview Partner Arc", Days 50+)
## institutional endgame state machine:
##   Act I  (Day 50+): Gu Yan's Red Tide Macro Fund 15-day institutional duel
##   Act II (Day 60+): 3-round Sovereign Endowment Committee Pitch ($1.5M anchor)
##   Act III(Day 70+): Short-Seller Raid Defense & Season 2 Apex Summit
## Zero UI dependencies; 100% optional/backward-compatible under SAVE_VERSION = 1.
## Strictly inactive before Day 50 so standard Day 1-45 career baseline is untouched.
class_name SmaSeasonTwo
extends RefCounted

const RIVAL_START_DAY := 50
const PITCH_START_DAY := 60
const ATTACK_START_DAY := 70
const APEX_START_DAY := 76
const RIVAL_DUEL_DAYS := 15
const RIVAL_BASKET := ["NVDO", "CONB", "TSLO", "MKT"]
const RIVAL_WIN_PRIZE := 8000.0
const RIVAL_CONSOLATION := 2500.0
const SOVEREIGN_ALLOCATION := 1500000.0
const SOVEREIGN_BONUS := 10000.0

const PITCH_QUESTIONS := [
	{
		"id": "liquidity",
		"best": "cash_tier",
		"choices": ["cash_tier", "gate_first", "borrow_margin"],
	},
	{
		"id": "alignment",
		"best": "high_water",
		"choices": ["high_water", "flat_high", "promise_return"],
	},
	{
		"id": "tail_risk",
		"best": "index_hedge",
		"choices": ["index_hedge", "diversify_only", "sit_cash"],
	},
]

const ATTACK_RESPONSES := ["publish_audit", "stabilize_cash", "counter_squeeze"]


static func create_state() -> Dictionary:
	return {
		"unlocked": false,
		"rival": {
			"status": "locked", # locked | available | active | won | lost | draw
			"startDay": -1,
			"daysElapsed": 0,
			"playerStart": 1.0,
			"playerPeak": 1.0,
			"playerReturnPct": 0.0,
			"playerDrawdownPct": 0.0,
			"rivalStart": 100.0,
			"rivalPeak": 100.0,
			"rivalReturnPct": 0.0,
			"rivalDrawdownPct": 0.0,
			"rivalScore": 0.0,
			"playerScore": 0.0,
		},
		"pitch": {
			"status": "locked", # locked | available | active | won | failed
			"round": 0,
			"score": 0,
			"answers": [],
			"mandateGranted": false,
		},
		"attack": {
			"status": "locked", # locked | available | resolved
			"choice": "",
			"outcome": "",
		},
		"apexCompleted": false,
	}


static func ensure_state(career: Dictionary) -> Dictionary:
	if not career.has("seasonTwo") or typeof(career.get("seasonTwo")) != TYPE_DICTIONARY:
		career["seasonTwo"] = create_state()
	return career["seasonTwo"]


static func is_valid(raw: Variant) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = raw
	if d.has("unlocked") and not (d["unlocked"] is bool):
		return false
	if d.has("apexCompleted") and not (d["apexCompleted"] is bool):
		return false
	if d.has("rival") and typeof(d["rival"]) != TYPE_DICTIONARY:
		return false
	if d.has("pitch") and typeof(d["pitch"]) != TYPE_DICTIONARY:
		return false
	if d.has("attack") and typeof(d["attack"]) != TYPE_DICTIONARY:
		return false
	return true


static func normalize_state(raw: Variant) -> Dictionary:
	var state := create_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return state
	var d: Dictionary = raw
	state["unlocked"] = bool(d.get("unlocked", false))
	state["apexCompleted"] = bool(d.get("apexCompleted", false))
	if typeof(d.get("rival")) == TYPE_DICTIONARY:
		var r: Dictionary = d["rival"]
		var rs := String(r.get("status", "locked"))
		if rs in ["locked", "available", "active", "won", "lost", "draw"]:
			state["rival"]["status"] = rs
		state["rival"]["startDay"] = int(r.get("startDay", -1))
		state["rival"]["daysElapsed"] = maxi(0, int(r.get("daysElapsed", 0)))
		state["rival"]["playerStart"] = maxf(0.01, float(r.get("playerStart", 1.0)))
		state["rival"]["playerPeak"] = maxf(0.01, float(r.get("playerPeak", 1.0)))
		state["rival"]["playerReturnPct"] = float(r.get("playerReturnPct", 0.0))
		state["rival"]["playerDrawdownPct"] = maxf(0.0, float(r.get("playerDrawdownPct", 0.0)))
		state["rival"]["rivalStart"] = maxf(0.01, float(r.get("rivalStart", 100.0)))
		state["rival"]["rivalPeak"] = maxf(0.01, float(r.get("rivalPeak", 100.0)))
		state["rival"]["rivalReturnPct"] = float(r.get("rivalReturnPct", 0.0))
		state["rival"]["rivalDrawdownPct"] = maxf(0.0, float(r.get("rivalDrawdownPct", 0.0)))
		state["rival"]["playerScore"] = float(r.get("playerScore", 0.0))
		state["rival"]["rivalScore"] = float(r.get("rivalScore", 0.0))
	if typeof(d.get("pitch")) == TYPE_DICTIONARY:
		var p: Dictionary = d["pitch"]
		var ps := String(p.get("status", "locked"))
		if ps in ["locked", "available", "active", "won", "failed"]:
			state["pitch"]["status"] = ps
		state["pitch"]["round"] = clampi(int(p.get("round", 0)), 0, PITCH_QUESTIONS.size())
		state["pitch"]["score"] = clampi(int(p.get("score", 0)), 0, PITCH_QUESTIONS.size())
		var ans: Array = []
		if p.get("answers") is Array:
			for a in p["answers"]:
				ans.append(String(a))
		state["pitch"]["answers"] = ans
		state["pitch"]["mandateGranted"] = bool(p.get("mandateGranted", false))
	if typeof(d.get("attack")) == TYPE_DICTIONARY:
		var a: Dictionary = d["attack"]
		var ast := String(a.get("status", "locked"))
		if ast in ["locked", "available", "resolved"]:
			state["attack"]["status"] = ast
		var ch := String(a.get("choice", ""))
		state["attack"]["choice"] = ch if ch in ATTACK_RESPONSES else ""
		state["attack"]["outcome"] = String(a.get("outcome", ""))
	return state


static func _rival_basket_index(exchange_state: Dictionary) -> float:
	if exchange_state.is_empty():
		return 100.0
	var companies: Dictionary = exchange_state.get("companies", {})
	var total := 0.0
	var count := 0
	for tk in RIVAL_BASKET:
		if companies.has(tk):
			var c: Dictionary = companies[tk]
			var px := float(c.get("last", c.get("price", 0.0)))
			if px > 0.0:
				total += px
				count += 1
	if count == 0:
		var idx := float(exchange_state.get("indexValue", 100.0))
		return maxf(1.0, idx)
	return total / float(count)


static func start_rival_duel(career: Dictionary, day: int, player_metric: float,
		exchange_state: Dictionary) -> Dictionary:
	var st := ensure_state(career)
	var rival: Dictionary = st["rival"]
	if String(rival.get("status", "locked")) == "active":
		return {"ok": false, "error": "s2.err.duelActive"}
	if String(rival.get("status", "locked")) in ["won", "lost", "draw"]:
		return {"ok": false, "error": "s2.err.duelDone"}
	st["unlocked"] = true
	var p_base := maxf(1.0, player_metric)
	var r_base := _rival_basket_index(exchange_state)
	rival["status"] = "active"
	rival["startDay"] = day
	rival["daysElapsed"] = 0
	rival["playerStart"] = p_base
	rival["playerPeak"] = p_base
	rival["playerReturnPct"] = 0.0
	rival["playerDrawdownPct"] = 0.0
	rival["rivalStart"] = r_base
	rival["rivalPeak"] = r_base
	rival["rivalReturnPct"] = 0.0
	rival["rivalDrawdownPct"] = 0.0
	rival["playerScore"] = 0.0
	rival["rivalScore"] = 0.0
	return {"ok": true, "rival": rival}


static func advance_day(career: Dictionary, day: int, player_metric: float,
		exchange_state: Dictionary, wallet: Dictionary, epilogue_seen: bool) -> Dictionary:
	var result := {
		"unlockedNow": false,
		"rivalSettled": false,
		"rivalOutcome": "",
		"pitchUnlocked": false,
		"attackUnlocked": false,
	}
	if day < RIVAL_START_DAY or not epilogue_seen:
		return result
	var st := ensure_state(career)
	if not bool(st.get("unlocked", false)):
		st["unlocked"] = true
		result["unlockedNow"] = true
	var rival: Dictionary = st["rival"]
	if String(rival.get("status", "locked")) == "locked":
		rival["status"] = "available"
	if String(rival.get("status", "locked")) == "active":
		var p_now := maxf(0.01, player_metric)
		var p_start := maxf(0.01, float(rival.get("playerStart", p_now)))
		var p_peak := maxf(float(rival.get("playerPeak", p_start)), p_now)
		rival["playerPeak"] = p_peak
		var p_ret := ((p_now / p_start) - 1.0) * 100.0
		var p_dd := maxf(float(rival.get("playerDrawdownPct", 0.0)), ((p_peak - p_now) / p_peak) * 100.0)
		rival["playerReturnPct"] = SmaFormat.round_to(p_ret, 2)
		rival["playerDrawdownPct"] = SmaFormat.round_to(p_dd, 2)
		rival["playerScore"] = SmaFormat.round_to(p_ret - 1.2 * p_dd, 2)

		var r_raw := _rival_basket_index(exchange_state)
		var r_start := maxf(0.01, float(rival.get("rivalStart", r_raw)))
		# Gu Yan's Red Tide Macro runs a 1.35x aggressive levered tilt on the basket.
		var r_ret := ((r_raw / r_start) - 1.0) * 135.0
		var r_virtual := maxf(10.0, 100.0 * (1.0 + r_ret / 100.0))
		var r_peak := maxf(float(rival.get("rivalPeak", 100.0)), r_virtual)
		rival["rivalPeak"] = r_peak
		var r_dd := maxf(float(rival.get("rivalDrawdownPct", 0.0)), ((r_peak - r_virtual) / r_peak) * 100.0)
		rival["rivalReturnPct"] = SmaFormat.round_to(r_ret, 2)
		rival["rivalDrawdownPct"] = SmaFormat.round_to(r_dd, 2)
		rival["rivalScore"] = SmaFormat.round_to(r_ret - 1.2 * r_dd, 2)
		rival["daysElapsed"] = int(rival.get("daysElapsed", 0)) + 1

		if int(rival["daysElapsed"]) >= RIVAL_DUEL_DAYS:
			var ps := float(rival["playerScore"])
			var rs := float(rival["rivalScore"])
			var outcome := "draw"
			if ps > rs + 0.05:
				outcome = "won"
			elif rs > ps + 0.05:
				outcome = "lost"
			rival["status"] = outcome
			result["rivalSettled"] = true
			result["rivalOutcome"] = outcome
			var prize := RIVAL_WIN_PRIZE if outcome == "won" else RIVAL_CONSOLATION
			if wallet is Dictionary:
				SmaWallet.credit(wallet, prize, "season2_duel", day)
			career["reputation"] = int(career.get("reputation", 0)) + (40 if outcome == "won" else 15)

	var pitch: Dictionary = st["pitch"]
	if day >= PITCH_START_DAY and String(pitch.get("status", "locked")) == "locked":
		pitch["status"] = "available"
		result["pitchUnlocked"] = true

	var attack: Dictionary = st["attack"]
	if day >= ATTACK_START_DAY and String(attack.get("status", "locked")) == "locked":
		attack["status"] = "available"
		result["attackUnlocked"] = true

	return result


static func start_pitch(career: Dictionary) -> Dictionary:
	var st := ensure_state(career)
	var pitch: Dictionary = st["pitch"]
	var status := String(pitch.get("status", "locked"))
	if status == "locked":
		return {"ok": false, "error": "s2.err.pitchLocked"}
	if status in ["won", "failed"]:
		return {"ok": false, "error": "s2.err.pitchDone"}
	pitch["status"] = "active"
	pitch["round"] = 0
	pitch["score"] = 0
	pitch["answers"] = []
	return {"ok": true, "pitch": pitch}


static func answer_pitch(career: Dictionary, choice_id: String, fund: Dictionary,
		wallet: Dictionary, day: int) -> Dictionary:
	var st := ensure_state(career)
	var pitch: Dictionary = st["pitch"]
	if String(pitch.get("status", "")) == "available":
		pitch["status"] = "active"
	if String(pitch.get("status", "")) != "active":
		return {"ok": false, "error": "s2.err.pitchInactive"}
	var idx := int(pitch.get("round", 0))
	if idx < 0 or idx >= PITCH_QUESTIONS.size():
		return {"ok": false, "error": "s2.err.pitchDone"}
	var q: Dictionary = PITCH_QUESTIONS[idx]
	var choices: Array = q["choices"]
	if choice_id not in choices:
		return {"ok": false, "error": "s2.err.invalidChoice"}
	var correct := choice_id == String(q["best"])
	var answers: Array = pitch.get("answers", [])
	answers.append(choice_id)
	pitch["answers"] = answers
	if correct:
		pitch["score"] = int(pitch.get("score", 0)) + 1
	pitch["round"] = idx + 1
	var done := int(pitch["round"]) >= PITCH_QUESTIONS.size()
	var won := false
	if done:
		won = int(pitch["score"]) >= 2
		pitch["status"] = "won" if won else "failed"
		if won:
			pitch["mandateGranted"] = true
			if wallet is Dictionary:
				SmaWallet.credit(wallet, SOVEREIGN_BONUS, "sovereign_pitch", day)
			career["reputation"] = int(career.get("reputation", 0)) + 50
			_inject_sovereign_client(fund, day)
	return {"ok": true, "correct": correct, "done": done, "won": won, "score": int(pitch["score"])}


static func _inject_sovereign_client(fund: Dictionary, day: int) -> void:
	if not (fund is Dictionary) or String(fund.get("status", "none")) != "active":
		return
	var clients: Array = fund.get("clients", [])
	for c in clients:
		if typeof(c) == TYPE_DICTIONARY and String(c.get("id", "")) == "sovereign_endowment_s2":
			return
	var hist: Array = fund.get("history", [])
	var nav_per_unit := 1.0
	if not hist.is_empty() and typeof(hist.back()) == TYPE_DICTIONARY:
		nav_per_unit = maxf(0.1, float((hist.back() as Dictionary).get("nav", 1.0)))
	var units := SmaFormat.round_to(SOVEREIGN_ALLOCATION / nav_per_unit, 4)
	clients.append({
		"id": "sovereign_endowment_s2",
		"name": "Harbor Sovereign Endowment",
		"nameKey": "",
		"typeKey": "fund.clientType.endowment",
		"risk": "low",
		"expectedReturn": 8.0,
		"horizon": "veryLong",
		"liquidity": "low",
		"principal": SOVEREIGN_ALLOCATION,
		"units": units,
		"trust": 88.0,
		"joinedDay": day,
		"request": null,
	})
	fund["clients"] = clients
	if typeof(fund.get("account")) == TYPE_DICTIONARY:
		fund["account"]["cash"] = SmaFormat.round_to(float(fund["account"].get("cash", 0.0)) + SOVEREIGN_ALLOCATION, 2)
	fund["units"] = SmaFormat.round_to(float(fund.get("units", 0.0)) + units, 4)
	fund["initialAum"] = SmaFormat.round_to(float(fund.get("initialAum", 0.0)) + SOVEREIGN_ALLOCATION, 2)
	fund["peakAum"] = maxf(float(fund.get("peakAum", 0.0)), float(fund["initialAum"]))


static func resolve_attack(career: Dictionary, response_id: String, fund: Dictionary,
		wallet: Dictionary, day: int, positive_perf: bool) -> Dictionary:
	var st := ensure_state(career)
	var attack: Dictionary = st["attack"]
	if String(attack.get("status", "locked")) != "available":
		return {"ok": false, "error": "s2.err.attackUnavailable"}
	if response_id not in ATTACK_RESPONSES:
		return {"ok": false, "error": "s2.err.invalidChoice"}
	attack["status"] = "resolved"
	attack["choice"] = response_id
	var trust_delta := 0.0
	var rep_delta := 0
	var wallet_delta := 0.0
	var outcome := "steady"
	match response_id:
		"publish_audit":
			trust_delta = 6.0
			rep_delta = 30
			if wallet is Dictionary and float(wallet.get("cash", 0.0)) >= 4000.0:
				SmaWallet.charge(wallet, 4000.0, "s2_audit", day, false)
				wallet_delta = -4000.0
			outcome = "audit_cleared"
		"stabilize_cash":
			trust_delta = 4.0
			rep_delta = 20
			outcome = "liquidity_held"
		"counter_squeeze":
			if positive_perf:
				trust_delta = 5.0
				rep_delta = 45
				if wallet is Dictionary:
					SmaWallet.credit(wallet, 7500.0, "s2_counter", day)
				wallet_delta = 7500.0
				outcome = "squeeze_won"
			else:
				trust_delta = -3.0
				rep_delta = 15
				outcome = "squeeze_bruised"
	attack["outcome"] = outcome
	career["reputation"] = int(career.get("reputation", 0)) + rep_delta
	if fund is Dictionary and String(fund.get("status", "none")) == "active":
		for c in fund.get("clients", []):
			if typeof(c) == TYPE_DICTIONARY:
				c["trust"] = SmaFormat.round_to(clampf(float(c.get("trust", 70.0)) + trust_delta, 0.0, 100.0), 1)
	return {
		"ok": true,
		"outcome": outcome,
		"trustDelta": trust_delta,
		"repDelta": rep_delta,
		"walletDelta": wallet_delta,
	}


static func live_view(career: Dictionary, day: int) -> Dictionary:
	var st := ensure_state(career)
	var rival: Dictionary = st["rival"]
	var pitch: Dictionary = st["pitch"]
	var attack: Dictionary = st["attack"]
	var active_act := 0
	if bool(st.get("unlocked", false)) or day >= RIVAL_START_DAY:
		active_act = 1
		if String(pitch.get("status", "locked")) != "locked":
			active_act = 2
		if String(attack.get("status", "locked")) != "locked":
			active_act = 3
	return {
		"unlocked": bool(st.get("unlocked", false)),
		"act": active_act,
		"rival": rival.duplicate(true),
		"pitch": pitch.duplicate(true),
		"attack": attack.duplicate(true),
		"apexCompleted": bool(st.get("apexCompleted", false)),
		"hasAction": String(rival.get("status", "")) in ["available", "active"]
			or String(pitch.get("status", "")) in ["available", "active"]
			or String(attack.get("status", "")) == "available",
	}
