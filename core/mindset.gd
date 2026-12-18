## Pure logic for Trading Psychology ("盘感 / 心态" system).
## Tracks real-time composure (0..100) and arousal/intensity (0..100) across four
## states (calm / focused / euphoric / tilted) driven by win/loss streaks,
## single-position concentration, heavy drawdowns, and rapid intraday churn.
## Offers desk recovery actions without blocking valid trades or altering fill
## prices. Zero UI dependencies; backward-compatible under SAVE_VERSION = 1.
class_name SmaMindset
extends RefCounted

const STATES := ["calm", "focused", "euphoric", "tilted"]
const DEFAULT_COMPOSURE := 72.0
const DEFAULT_INTENSITY := 28.0
const CHURN_THRESHOLD := 6
const HEAVY_WEIGHT_RATIO := 0.35
const FOCUSED_XP_BONUS_PCT := 12
const MAX_HISTORY := 16
const TILT_CONFIRM_WEIGHT := 15.0

const STATE_META := {
	"calm": {
		"id": "calm",
		"colorHex": "#60a5fa",
		"badge": "●",
		"titleKey": "mindset.state.calm.title",
		"descKey": "mindset.state.calm.desc",
		"effectKey": "mindset.state.calm.effect",
	},
	"focused": {
		"id": "focused",
		"colorHex": "#5eead4",
		"badge": "◆",
		"titleKey": "mindset.state.focused.title",
		"descKey": "mindset.state.focused.desc",
		"effectKey": "mindset.state.focused.effect",
	},
	"euphoric": {
		"id": "euphoric",
		"colorHex": "#fbbf24",
		"badge": "★",
		"titleKey": "mindset.state.euphoric.title",
		"descKey": "mindset.state.euphoric.desc",
		"effectKey": "mindset.state.euphoric.effect",
	},
	"tilted": {
		"id": "tilted",
		"colorHex": "#f87171",
		"badge": "⚡",
		"titleKey": "mindset.state.tilted.title",
		"descKey": "mindset.state.tilted.desc",
		"effectKey": "mindset.state.tilted.effect",
	},
}

const ACTIONS := [
	{
		"id": "breath",
		"cooldown": 1,
		"composure": 14.0,
		"espressoBonus": 4.0,
		"intensityDelta": -16.0,
		"targetIntensity": -1.0,
		"xp": 8,
		"clearLossStreak": false,
		"titleKey": "mindset.action.breath.title",
		"hintKey": "mindset.action.breath.hint",
	},
	{
		"id": "journal",
		"cooldown": 2,
		"composure": 22.0,
		"espressoBonus": 0.0,
		"intensityDelta": 0.0,
		"targetIntensity": 48.0,
		"xp": 18,
		"clearLossStreak": false,
		"titleKey": "mindset.action.journal.title",
		"hintKey": "mindset.action.journal.hint",
	},
	{
		"id": "walk",
		"cooldown": 3,
		"composure": 30.0,
		"espressoBonus": 0.0,
		"intensityDelta": 0.0,
		"targetIntensity": 32.0,
		"xp": 24,
		"clearLossStreak": true,
		"titleKey": "mindset.action.walk.title",
		"hintKey": "mindset.action.walk.hint",
	},
]


static func create_state() -> Dictionary:
	return {
		"composure": DEFAULT_COMPOSURE,
		"intensity": DEFAULT_INTENSITY,
		"state": "calm",
		"winStreak": 0,
		"lossStreak": 0,
		"dayTrades": 0,
		"dayIndex": 0,
		"lastActionDay": {},
		"peakFocusedDays": 0,
		"calmActionsUsed": 0,
		"tiltRecoveries": 0,
		"disciplineDays": [],
		"disciplineBonus": {},
		"lastTriggerKey": "mindset.trigger.steady",
		"history": [],
	}


static func ensure_state(career: Dictionary) -> Dictionary:
	if not career.has("mindset") or typeof(career.get("mindset")) != TYPE_DICTIONARY:
		career["mindset"] = create_state()
	return career["mindset"]


static func action_def(action_id: String) -> Dictionary:
	for entry in ACTIONS:
		if String(entry["id"]) == action_id:
			return entry
	return {}


static func state_meta(state_id: String) -> Dictionary:
	return STATE_META.get(state_id, STATE_META["calm"])


static func classify(composure: float, intensity: float) -> String:
	if composure < 36.0:
		return "tilted"
	if intensity > 72.0:
		return "euphoric"
	if composure >= 68.0 and intensity >= 38.0 and intensity <= 72.0:
		return "focused"
	return "calm"


static func _round1(v: float) -> float:
	return roundf(v * 10.0) / 10.0


static func _valid_num(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v))


static func is_valid(raw: Variant) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = raw
	if d.has("composure") and (not _valid_num(d["composure"]) or float(d["composure"]) < 0.0 or float(d["composure"]) > 100.0):
		return false
	if d.has("intensity") and (not _valid_num(d["intensity"]) or float(d["intensity"]) < 0.0 or float(d["intensity"]) > 100.0):
		return false
	if d.has("state") and not STATES.has(String(d["state"])):
		return false
	for ikey in ["winStreak", "lossStreak", "dayTrades", "dayIndex", "peakFocusedDays", "calmActionsUsed", "tiltRecoveries"]:
		if d.has(ikey) and (not _valid_num(d[ikey]) or int(d[ikey]) < 0):
			return false
	if d.has("lastActionDay"):
		if typeof(d["lastActionDay"]) != TYPE_DICTIONARY:
			return false
		for ak in (d["lastActionDay"] as Dictionary).keys():
			if not _valid_num(d["lastActionDay"][ak]):
				return false
	if d.has("history") and typeof(d["history"]) != TYPE_ARRAY:
		return false
	return true


static func normalize_state(raw: Variant) -> Dictionary:
	var st := create_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return st
	var d: Dictionary = raw
	if _valid_num(d.get("composure")):
		st["composure"] = _round1(clampf(float(d["composure"]), 0.0, 100.0))
	if _valid_num(d.get("intensity")):
		st["intensity"] = _round1(clampf(float(d["intensity"]), 0.0, 100.0))
	st["state"] = classify(float(st["composure"]), float(st["intensity"]))
	st["winStreak"] = maxi(0, int(d.get("winStreak", 0)))
	st["lossStreak"] = maxi(0, int(d.get("lossStreak", 0)))
	st["dayTrades"] = maxi(0, int(d.get("dayTrades", 0)))
	st["dayIndex"] = maxi(0, int(d.get("dayIndex", 0)))
	st["peakFocusedDays"] = maxi(0, int(d.get("peakFocusedDays", 0)))
	st["calmActionsUsed"] = maxi(0, int(d.get("calmActionsUsed", 0)))
	st["tiltRecoveries"] = maxi(0, int(d.get("tiltRecoveries", 0)))
	var days: Variant = d.get("disciplineDays", [])
	if days is Array:
		for date: Variant in days:
			if _valid_num(date) and int(date) >= 0 and int(date) not in st["disciplineDays"]:
				st["disciplineDays"].append(int(date))
		st["disciplineDays"].sort()
		st["disciplineDays"] = st["disciplineDays"].slice(-42)
	var bonuses: Variant = d.get("disciplineBonus")
	if bonuses is Dictionary:
		var dates := []
		for key: Variant in bonuses:
			if key is String and key.is_valid_int() and int(key) >= 0 and _valid_num(bonuses[key]):
				dates.append(int(key))
		dates.sort()
		for date: int in dates.slice(-42):
			var key := str(date)
			st["disciplineBonus"][key] = clampi(int(bonuses.get(key, 0)), 0, 3)
	var trig := String(d.get("lastTriggerKey", "mindset.trigger.steady"))
	st["lastTriggerKey"] = trig if not trig.is_empty() else "mindset.trigger.steady"
	var clean_cd := {}
	if typeof(d.get("lastActionDay")) == TYPE_DICTIONARY:
		for ak in (d["lastActionDay"] as Dictionary).keys():
			var aid := String(ak)
			if not action_def(aid).is_empty() and _valid_num(d["lastActionDay"][ak]):
				clean_cd[aid] = int(d["lastActionDay"][ak])
	st["lastActionDay"] = clean_cd
	var hist: Array = []
	if typeof(d.get("history")) == TYPE_ARRAY:
		for item in d["history"]:
			if typeof(item) == TYPE_DICTIONARY:
				var sid := String(item.get("state", "calm"))
				if not STATES.has(sid):
					sid = "calm"
				hist.append({
					"day": maxi(0, int(item.get("day", 0))),
					"state": sid,
					"composure": _round1(clampf(float(item.get("composure", DEFAULT_COMPOSURE)), 0.0, 100.0)),
					"triggerKey": String(item.get("triggerKey", "mindset.trigger.steady")),
				})
	if hist.size() > MAX_HISTORY:
		hist = hist.slice(hist.size() - MAX_HISTORY)
	st["history"] = hist
	return st


static func _commit(st: Dictionary, day: int, trigger_key: String) -> Dictionary:
	var prev := String(st.get("state", "calm"))
	st["composure"] = _round1(clampf(float(st.get("composure", DEFAULT_COMPOSURE)), 0.0, 100.0))
	st["intensity"] = _round1(clampf(float(st.get("intensity", DEFAULT_INTENSITY)), 0.0, 100.0))
	var next := classify(float(st["composure"]), float(st["intensity"]))
	st["state"] = next
	if trigger_key != "":
		st["lastTriggerKey"] = trigger_key
	var changed := prev != next
	if changed:
		var hist: Array = st.get("history", [])
		hist.append({
			"day": maxi(0, day),
			"state": next,
			"composure": float(st["composure"]),
			"triggerKey": String(st["lastTriggerKey"]),
		})
		if hist.size() > MAX_HISTORY:
			hist = hist.slice(hist.size() - MAX_HISTORY)
		st["history"] = hist
	return {"prev": prev, "state": next, "changed": changed}


static func adjust(st: Dictionary, composure_delta: float, intensity_delta: float,
		day: int, trigger_key: String = "") -> Dictionary:
	var prev := String(st.get("state", "calm"))
	st["composure"] = float(st.get("composure", DEFAULT_COMPOSURE)) + composure_delta
	st["intensity"] = float(st.get("intensity", DEFAULT_INTENSITY)) + intensity_delta
	var res := _commit(st, day, trigger_key)
	if prev in ["tilted", "euphoric"] and String(res["state"]) in ["calm", "focused"] and composure_delta > 0.0:
		st["tiltRecoveries"] = int(st.get("tiltRecoveries", 0)) + 1
	return res


static func record_fill(st: Dictionary, fill: Dictionary, equity: float,
		position_value: float, day: int, loss_intensity_mult := 1.0) -> Dictionary:
	var cur_day := maxi(0, day)
	if int(st.get("dayIndex", 0)) != cur_day:
		st["dayIndex"] = cur_day
		st["dayTrades"] = 0
	var trades_today := int(st.get("dayTrades", 0)) + 1
	st["dayTrades"] = trades_today

	var comp := float(st.get("composure", DEFAULT_COMPOSURE))
	var inten := float(st.get("intensity", DEFAULT_INTENSITY))
	var trigger := "mindset.trigger.fill"

	var side := String(fill.get("side", ""))
	var is_close := side in ["sell", "cover"] or fill.has("realized") or fill.has("realizedPnl")
	var pnl := 0.0
	if fill.has("realized"):
		pnl = float(fill.get("realized", 0.0))
	elif fill.has("realizedPnl"):
		pnl = float(fill.get("realizedPnl", 0.0))
	elif fill.has("pnl"):
		pnl = float(fill.get("pnl", 0.0))

	if is_close and absf(pnl) > 0.5:
		if pnl > 0.0:
			var ws := int(st.get("winStreak", 0)) + 1
			st["winStreak"] = ws
			st["lossStreak"] = 0
			inten += clampf(8.0 + float(ws) * 4.5, 8.0, 22.0)
			if ws <= 3:
				comp += 3.0
				trigger = "mindset.trigger.winFlow"
			else:
				comp -= 4.0
				trigger = "mindset.trigger.winStreak"
		else:
			var ls := int(st.get("lossStreak", 0)) + 1
			st["lossStreak"] = ls
			st["winStreak"] = 0
			comp -= clampf(9.0 + float(ls) * 5.0, 9.0, 24.0)
			inten += 8.0*loss_intensity_mult
			trigger = "mindset.trigger.lossStreak"
	else:
		# Opening / scaling a trade mildly raises active engagement toward focused flow.
		inten += 4.5

	if equity > 1.0 and absf(position_value) / equity >= HEAVY_WEIGHT_RATIO:
		comp -= 4.5
		inten += 7.0
		trigger = "mindset.trigger.heavySize"

	if trades_today >= CHURN_THRESHOLD:
		comp -= 5.5
		inten += 7.5
		trigger = "mindset.trigger.overtrade"
	if st.get("state") == "tilted" and (side in ["sell", "cover"] or fill.get("action") in ["closeLong", "closeShort"]):
		_record_discipline(st, cur_day)
		comp += 4.0
		inten -= 5.0
		trigger = "mindset.trigger.discipline"

	st["composure"] = comp
	st["intensity"] = inten
	return _commit(st, cur_day, trigger)


static func advance_day(st: Dictionary, day: int, daily_return_pct: float = 0.0,
		drawdown_pct: float = 0.0) -> Dictionary:
	var cur_day := maxi(0, day)
	var comp := float(st.get("composure", DEFAULT_COMPOSURE))
	var inten := float(st.get("intensity", DEFAULT_INTENSITY))
	var trigger := ""

	if String(st.get("state", "calm")) == "focused":
		st["peakFocusedDays"] = int(st.get("peakFocusedDays", 0)) + 1

	# Overnight emotional mean-reversion toward calm equilibrium (68 / 30).
	if comp < 68.0:
		comp = minf(68.0, comp + 7.5)
	elif comp > 76.0:
		comp = maxf(76.0, comp - 2.0)

	if inten > 30.0:
		inten = maxf(30.0, inten - 11.0)
	elif inten < 26.0:
		inten = minf(26.0, inten + 3.0)

	if drawdown_pct >= 8.0:
		var pen := minf(16.0, (drawdown_pct - 6.0) * 1.9)
		comp -= pen
		inten += 6.0
		trigger = "mindset.trigger.drawdown"
	elif daily_return_pct <= -3.5:
		comp -= 8.0
		inten += 6.0
		trigger = "mindset.trigger.redDay"
	elif daily_return_pct >= 3.5:
		inten += 11.0
		if comp >= 64.0:
			trigger = "mindset.trigger.greenDay"

	st["dayIndex"] = cur_day
	st["dayTrades"] = 0
	st["composure"] = comp
	st["intensity"] = inten
	return _commit(st, cur_day, trigger)


static func cooldown_remaining(st: Dictionary, action_id: String, day: int) -> int:
	var def := action_def(action_id)
	if def.is_empty():
		return 0
	var cd_map: Dictionary = st.get("lastActionDay", {})
	if not cd_map.has(action_id):
		return 0
	var elapsed := day - int(cd_map[action_id])
	return maxi(0, int(def["cooldown"]) - elapsed)


static func apply_action(st: Dictionary, action_id: String, day: int,
		has_espresso: bool = false, recovery_mult := 1.0) -> Dictionary:
	var def := action_def(action_id)
	if def.is_empty():
		return {"ok": false, "error": "mindset.errorUnknownAction"}
	var rem := cooldown_remaining(st, action_id, day)
	if rem > 0:
		return {"ok": false, "error": "mindset.errorCooldown", "remaining": rem}

	var prev := String(st.get("state", "calm"))
	var earned_xp := 0 if prev == "calm" and float(st["composure"]) >= 70.0 else int(def["xp"])
	if prev == "tilted":
		_record_discipline(st, day)
	var comp_gain := float(def["composure"]) + (float(def["espressoBonus"]) if has_espresso else 0.0)
	if action_id in ["breath","journal","walk"]: comp_gain *= recovery_mult
	var comp := float(st.get("composure", DEFAULT_COMPOSURE)) + comp_gain
	var inten := float(st.get("intensity", DEFAULT_INTENSITY))
	var target := float(def["targetIntensity"])
	if target >= 0.0:
		inten = lerpf(inten, target, 0.72)
	else:
		inten += float(def["intensityDelta"])

	if bool(def["clearLossStreak"]):
		st["lossStreak"] = 0

	var cd_map: Dictionary = st.get("lastActionDay", {})
	cd_map[action_id] = day
	st["lastActionDay"] = cd_map
	st["calmActionsUsed"] = int(st.get("calmActionsUsed", 0)) + 1
	st["composure"] = comp
	st["intensity"] = inten
	var trig := "mindset.trigger.%s" % action_id
	var transition := _commit(st, day, trig)
	var recovered := prev in ["tilted", "euphoric"] and String(transition["state"]) in ["calm", "focused"]
	if recovered:
		st["tiltRecoveries"] = int(st.get("tiltRecoveries", 0)) + 1
	return {
		"ok": true,
		"actionId": action_id,
		"prevState": prev,
		"state": String(transition["state"]),
		"composure": float(st["composure"]),
		"intensity": float(st["intensity"]),
		"xp": earned_xp + (6 if recovered else 0),
		"recovered": recovered,
	}


static func xp_bonus_pct(st: Dictionary) -> int:
	return FOCUSED_XP_BONUS_PCT if String(st.get("state", "calm")) == "focused" else 0


static func _record_discipline(st: Dictionary, day: int) -> void:
	var days: Array = st.get_or_add("disciplineDays", [])
	if day not in days:
		days.append(day)
		if days.size() > 42:
			days.pop_front()


static func award_discipline(st: Dictionary, day: int, points: int) -> void:
	var bonuses: Dictionary = st.get_or_add("disciplineBonus", {})
	var key := str(day)
	bonuses[key] = clampi(int(bonuses.get(key, 0)) + points, 0, 3)


static func discipline_points(st: Dictionary, from_day: int, through_day: int) -> int:
	var points := 0
	for date in st.get("disciplineDays", []):
		if int(date) > from_day and int(date) <= through_day:
			points += 3
	var bonuses: Dictionary = st.get("disciplineBonus", {})
	for date: String in bonuses:
		if int(date) > from_day and int(date) <= through_day:
			points += int(bonuses[date])
	return mini(9, points)


static func needs_confirmation(st: Dictionary, order_weight_pct: float) -> bool:
	return st.get("state") == "tilted" and order_weight_pct >= TILT_CONFIRM_WEIGHT


static func order_advisory(st: Dictionary, order_weight_pct: float) -> Dictionary:
	var sid := String(st.get("state", "calm"))
	if sid == "tilted" and order_weight_pct >= 12.0:
		return {"warn": true, "tone": "danger", "key": "mindset.warn.tiltedSize"}
	if sid == "tilted":
		return {"warn": true, "tone": "warn", "key": "mindset.warn.tiltedGeneral"}
	if sid == "euphoric" and order_weight_pct >= 20.0:
		return {"warn": true, "tone": "warn", "key": "mindset.warn.euphoricSize"}
	if int(st.get("dayTrades", 0)) >= CHURN_THRESHOLD:
		return {"warn": true, "tone": "warn", "key": "mindset.warn.overtrade"}
	if sid == "focused":
		return {"warn": false, "tone": "good", "key": "mindset.warn.focusedFlow"}
	return {"warn": false, "tone": "none", "key": ""}


static func summary(st: Dictionary, day: int, has_espresso: bool = false) -> Dictionary:
	var sid := String(st.get("state", "calm"))
	var meta := state_meta(sid)
	var act_rows: Array[Dictionary] = []
	for def in ACTIONS:
		var aid := String(def["id"])
		var rem := cooldown_remaining(st, aid, day)
		act_rows.append({
			"id": aid,
			"titleKey": String(def["titleKey"]),
			"hintKey": String(def["hintKey"]),
			"cooldownLeft": rem,
			"ready": rem == 0,
			"xp": 0 if sid == "calm" and float(st.get("composure", DEFAULT_COMPOSURE)) >= 70.0 else int(def["xp"]),
			"espressoBoosted": has_espresso and float(def["espressoBonus"]) > 0.0,
		})
	return {
		"state": sid,
		"meta": meta,
		"composure": float(st.get("composure", DEFAULT_COMPOSURE)),
		"intensity": float(st.get("intensity", DEFAULT_INTENSITY)),
		"winStreak": int(st.get("winStreak", 0)),
		"lossStreak": int(st.get("lossStreak", 0)),
		"dayTrades": int(st.get("dayTrades", 0)),
		"xpBonusPct": xp_bonus_pct(st),
		"lastTriggerKey": String(st.get("lastTriggerKey", "mindset.trigger.steady")),
		"peakFocusedDays": int(st.get("peakFocusedDays", 0)),
		"calmActionsUsed": int(st.get("calmActionsUsed", 0)),
		"tiltRecoveries": int(st.get("tiltRecoveries", 0)),
		"actions": act_rows,
	}
