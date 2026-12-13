## Pure logic for the "Flash Chart Trainer" (K-Line Blind Arcade Drill).
## Slices a random 55-bar window (40 visible history + 15 hidden future bars)
## from real simulated company histories, masks ticker/date, scores Long / Short
## / Pass decisions with Combo streaks, and awards Academy XP + RP without
## touching the player's real trading cash. Zero UI dependencies.
class_name SmaFlashTrainer
extends RefCounted

const VISIBLE_BARS := 40
const FUTURE_BARS := 15
const MIN_TOTAL_BARS := VISIBLE_BARS + FUTURE_BARS + 2
const PASS_WIN_THRESHOLD_PCT := 1.8


static func normalize_stats(saved: Variant) -> Dictionary:
	var out := {
		"played": 0,
		"wins": 0,
		"streak": 0,
		"bestStreak": 0,
		"score": 0,
		"bestScore": 0,
		"roundIndex": 0,
	}
	if typeof(saved) != TYPE_DICTIONARY:
		return out
	for k in out.keys():
		out[k] = maxi(0, int(saved.get(k, out[k])))
	return out


## Generates one deterministic blind K-line puzzle from exchange companies.
static func generate_round(companies: Dictionary, seed_text: String, round_index: int) -> Dictionary:
	var candidates: Array[String] = []
	for tk in companies.keys():
		var comp: Dictionary = companies[tk]
		var bars: Array = comp.get("series", {}).get("daily", comp.get("dailyBars", []))
		if bars.size() >= MIN_TOTAL_BARS:
			candidates.append(String(tk))
	candidates.sort()
	if candidates.is_empty():
		return {"ok": false}

	var rng := SmaRng.new("%s|flash|%d" % [seed_text, round_index])
	var pick_idx := int(floor(rng.next() * float(candidates.size()))) % candidates.size()
	var tk := candidates[pick_idx]
	var comp: Dictionary = companies[tk]
	var bars: Array = comp.get("series", {}).get("daily", comp.get("dailyBars", []))
	var max_start := bars.size() - (VISIBLE_BARS + FUTURE_BARS)
	var start_idx := int(floor(rng.next() * float(maxi(1, max_start + 1)))) % maxi(1, max_start + 1)

	var visible: Array = []
	var future: Array = []
	for i in VISIBLE_BARS:
		var raw: Dictionary = bars[start_idx + i]
		visible.append({
			"o": float(raw.get("o", 0.0)),
			"h": float(raw.get("h", 0.0)),
			"l": float(raw.get("l", 0.0)),
			"c": float(raw.get("c", 0.0)),
			"v": int(raw.get("v", 100000)),
			"d": "T-%02d" % (VISIBLE_BARS - 1 - i),
			"realDate": String(raw.get("d", "")),
		})
	for j in FUTURE_BARS:
		var raw: Dictionary = bars[start_idx + VISIBLE_BARS + j]
		future.append({
			"o": float(raw.get("o", 0.0)),
			"h": float(raw.get("h", 0.0)),
			"l": float(raw.get("l", 0.0)),
			"c": float(raw.get("c", 0.0)),
			"v": int(raw.get("v", 100000)),
			"d": "T+%02d" % (j + 1),
			"realDate": String(raw.get("d", "")),
		})

	var meta: Dictionary = comp.get("company", {})
	if meta.is_empty():
		meta = SmaCompanyCatalog.get_company(tk)
	if meta.is_empty():
		meta = comp
	return _round_payload(visible, future, tk, meta, round_index, pick_idx)


static func generate_history_round(dataset: Dictionary, scenario_id: String, seed_text: String,
		round_index: int) -> Dictionary:
	var candidates: Array = []
	for ticker: Dictionary in dataset.get("tickers", []):
		if ticker.get("bars", []).size() >= VISIBLE_BARS + FUTURE_BARS:
			candidates.append(ticker)
	if candidates.is_empty():
		return {"ok": false}
	candidates.sort_custom(func(a: Dictionary, b: Dictionary): return String(a["symbol"]) < String(b["symbol"]))
	var rng := SmaRng.new("%s|flash-history|%s|%d" % [seed_text, scenario_id, round_index])
	var pick_idx := int(rng.next() * candidates.size()) % candidates.size()
	var selected: Dictionary = candidates[pick_idx]
	var bars: Array = selected["bars"]
	var start := int(rng.next() * (bars.size() - VISIBLE_BARS - FUTURE_BARS + 1))
	var visible: Array = []
	var future: Array = []
	for index in VISIBLE_BARS + FUTURE_BARS:
		var raw: Array = bars[start + index]
		var label := "T-%02d" % (VISIBLE_BARS - 1 - index) if index < VISIBLE_BARS else "T+%02d" % (index - VISIBLE_BARS + 1)
		var bar := {"d": label, "realDate": String(raw[0]), "o": float(raw[1]), "h": float(raw[2]),
			"l": float(raw[3]), "c": float(raw[4]), "v": int(raw[5])}
		if index < VISIBLE_BARS:
			visible.append(bar)
		else:
			future.append(bar)
	var result := _round_payload(visible, future, selected["symbol"], selected, round_index, pick_idx)
	result.merge({"source": "history", "scenarioId": scenario_id, "periodStart": result["startDate"],
		"periodEnd": result["endDate"]})
	return result


static func _round_payload(visible: Array, future: Array, tk: String, meta: Dictionary,
		round_index: int, pick_idx: int) -> Dictionary:
	var entry_px := float(visible[visible.size() - 1]["c"])
	var exit_px := float(future[future.size() - 1]["c"])
	var raw_ret := ((exit_px - entry_px) / maxf(0.01, entry_px)) * 100.0
	var max_up := 0.0
	var max_dn := 0.0
	for fb in future:
		var hi_pct := (float(fb["h"]) - entry_px) / maxf(0.01, entry_px) * 100.0
		var lo_pct := (float(fb["l"]) - entry_px) / maxf(0.01, entry_px) * 100.0
		max_up = maxf(max_up, hi_pct)
		max_dn = minf(max_dn, lo_pct)

	var mystery_code := "MYSTERY #%04d" % ((round_index * 7919 + pick_idx * 131 + 1042) % 9000 + 1000)
	return {
		"ok": true,
		"roundIndex": round_index,
		"mysteryCode": mystery_code,
		"ticker": tk,
		"companyName": String(meta.get("name", tk)),
		"sector": String(meta.get("sector", "")),
		"startDate": String(visible[0]["realDate"]),
		"decisionDate": String(visible[visible.size() - 1]["realDate"]),
		"endDate": String(future[future.size() - 1]["realDate"]),
		"entryPrice": SmaFormat.round_to(entry_px, 2),
		"exitPrice": SmaFormat.round_to(exit_px, 2),
		"rawReturnPct": SmaFormat.round_to(raw_ret, 2),
		"maxUpPct": SmaFormat.round_to(max_up, 2),
		"maxDownPct": SmaFormat.round_to(max_dn, 2),
		"visibleBars": visible,
		"futureBars": future,
	}


## Only the decision window is available here. Rank unusual volume and band
## touches before routine readings, keeping at most three observations.
static func analyze_setup(visible_bars: Array) -> Dictionary:
	var signals: Array[Dictionary] = []
	if visible_bars.size() < 20:
		return {"signals": signals}
	var closes: Array = []
	var volumes: Array = []
	for bar in visible_bars.slice(-20):
		closes.append(float(bar["c"]))
		volumes.append(float(bar.get("v", 0)))
	var close := float(closes.back())
	var ma20 := SmaIndicators.sma(closes, 20)
	var ma5 := SmaIndicators.sma(closes, 5)
	var rsi := SmaIndicators.rsi(closes, 14)
	var mean_volume := SmaIndicators.sma(volumes, 10)
	if mean_volume > 0:
		var ratio := float(volumes.back()) / mean_volume
		if ratio >= 1.5 or ratio <= 0.65:
			signals.append({"key": "flash.setup.highVolume" if ratio >= 1.5 else "flash.setup.lowVolume",
				"params": {"ratio": SmaFormat.num(ratio, 2)}})
	var variance := 0.0
	for value in closes:
		var diff := float(value) - ma20
		variance += diff * diff
	var span := 2.0 * sqrt(variance / 20.0)
	if span > 0.0 and absf(close - ma20) >= span:
		signals.append({"key": "flash.setup.upperBand" if close > ma20 else "flash.setup.lowerBand",
			"params": {}})
	var momentum := "neutral"
	if rsi >= 70.0:
		momentum = "overbought"
	elif rsi <= 30.0:
		momentum = "oversold"
	var rsi_signal := {"key": "flash.setup." + momentum, "params": {"rsi": SmaFormat.num(rsi, 1)}}
	if momentum != "neutral":
		signals.append(rsi_signal)
	if signals.size() < 3:
		var position := "atMa20" if is_equal_approx(close, ma20) else ("aboveMa20" if close > ma20 else "belowMa20")
		var relation := "=" if is_equal_approx(ma5, ma20) else (">" if ma5 > ma20 else "<")
		signals.append({"key": "flash.setup." + position, "params": {"relation": relation}})
	if momentum == "neutral" and signals.size() < 3:
		signals.append(rsi_signal)
	return {"signals": signals}


## Scores a player's Long / Short / Pass decision and updates lifetime stats.
static func settle(round_data: Dictionary, choice: String, stats_in: Dictionary) -> Dictionary:
	var stats := normalize_stats(stats_in)
	var c := choice if choice in ["long", "short", "pass"] else "pass"
	var raw_ret := float(round_data.get("rawReturnPct", 0.0))
	var player_ret := 0.0
	var won := false
	var verdict_key := "flash.verdict.passChop"
	var tone := "neutral"

	if c == "long":
		player_ret = raw_ret
		won = raw_ret > 0.35
		verdict_key = "flash.verdict.longHit" if won else "flash.verdict.longMiss"
		tone = "win" if won else "loss"
	elif c == "short":
		player_ret = -raw_ret
		won = raw_ret < -0.35
		verdict_key = "flash.verdict.shortHit" if won else "flash.verdict.shortMiss"
		tone = "win" if won else "loss"
	else:
		player_ret = 0.0
		if absf(raw_ret) <= PASS_WIN_THRESHOLD_PCT:
			won = true
			verdict_key = "flash.verdict.passChop"
			tone = "win"
		elif raw_ret <= -3.5:
			won = true
			verdict_key = "flash.verdict.passDodge"
			tone = "win"
		else:
			won = false
			verdict_key = "flash.verdict.passMissed"
			tone = "neutral"

	stats["played"] = int(stats["played"]) + 1
	stats["roundIndex"] = maxi(int(stats["roundIndex"]) + 1, int(round_data.get("roundIndex", 0)) + 1)
	var delta_score := 0
	var xp := 8
	if won:
		stats["wins"] = int(stats["wins"]) + 1
		stats["streak"] = int(stats["streak"]) + 1
		stats["bestStreak"] = maxi(int(stats["bestStreak"]), int(stats["streak"]))
		var bonus := mini(int(stats["streak"]), 6) * 25
		delta_score = 100 + int(round(absf(player_ret) * 12.0)) + bonus
		xp = 15 + mini(int(stats["streak"]) * 5, 25)
	else:
		stats["streak"] = 0
		delta_score = -40 if c != "pass" else 0
		xp = 8
	stats["score"] = maxi(0, int(stats["score"]) + delta_score)
	stats["bestScore"] = maxi(int(stats["bestScore"]), int(stats["score"]))

	return {
		"ok": true,
		"choice": c,
		"won": won,
		"tone": tone,
		"verdictKey": verdict_key,
		"setupSignals": analyze_setup(round_data.get("visibleBars", []))["signals"],
		"playerReturnPct": SmaFormat.round_to(player_ret, 2),
		"rawReturnPct": SmaFormat.round_to(raw_ret, 2),
		"scoreDelta": delta_score,
		"xp": xp,
		"stats": stats,
	}
