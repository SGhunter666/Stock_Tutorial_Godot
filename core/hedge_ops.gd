## Pure logic for Long/Short Hedge Fund Operations:
##   1. Portfolio exposure & Beta calculator (gross/net/long/short/dollar-beta)
##   2. One-click Beta-neutral hedge using broad market ETF ("MKT"), safely
##      capped inside the fund's leverage limit to avoid silent breaches
##   3. Atomic two-leg Pair Trade builder + wave-aware suggested pair ideas
##   4. 4 high-drama special situations (rival short-squeeze raid, cross-sector
##      M&A arbitrage, crowded factor unwind, activist proxy battle)
## Zero UI dependencies; 100% optional/backward-compatible under SAVE_VERSION = 1.
class_name SmaHedgeOps
extends RefCounted

const HEDGE_TICKER := "MKT"
const MIN_PAIR_NOTIONAL := 5000.0
const FIRST_SPECIAL_OFFSET := 6
const SPECIAL_COOLDOWN_DAYS := 11
const SPECIAL_WINDOW_DAYS := 4
const MAX_RECENT_PAIRS := 10
const MAX_HISTORY := 20
const BETA_DEADBAND := 0.04

const CURATED_PAIRS := [
	{"long": "NVDO", "short": "INTL", "key": "hedge.pair.semi"},
	{"long": "APLA", "short": "GOGL", "key": "hedge.pair.tech"},
	{"long": "LLLY", "short": "PFZR", "key": "hedge.pair.pharma"},
	{"long": "JGCH", "short": "GSAC", "key": "hedge.pair.bank"},
	{"long": "XOMN", "short": "CVXN", "key": "hedge.pair.energy"},
]

const SPECIAL_EVENTS := [
	{
		"id": "short_raid",
		"tone": "crisis",
		"synergyItem": "quant_cluster",
		"choices": [
			{"id": "squeeze_counter", "companyCost": 2000.0},
			{"id": "hedge_neutral", "companyCost": 0.0},
			{"id": "trim_risk", "companyCost": 0.0},
		],
	},
	{
		"id": "ma_arbitrage",
		"tone": "bull",
		"synergyItem": "macro_globe",
		"choices": [
			{"id": "deploy_spread", "companyCost": 2200.0},
			{"id": "collared_arb", "companyCost": 800.0},
			{"id": "pass_antitrust", "companyCost": 0.0},
		],
	},
	{
		"id": "factor_unwind",
		"tone": "wave",
		"synergyItem": "quant_cluster",
		"choices": [
			{"id": "liquidity_provide", "companyCost": 1800.0},
			{"id": "beta_lock", "companyCost": 0.0},
			{"id": "raise_cash", "companyCost": 0.0},
		],
	},
	{
		"id": "activist_battle",
		"tone": "milestone",
		"synergyItem": "private_vault",
		"choices": [
			{"id": "back_reform", "companyCost": 1500.0},
			{"id": "mediate_board", "companyCost": 0.0},
			{"id": "stay_passive", "companyCost": 0.0},
		],
	},
]


static func create_state() -> Dictionary:
	return {
		"pairsExecuted": 0,
		"hedgesExecuted": 0,
		"activeSpecial": {},
		"lastSpecialDay": -999,
		"resolvedSpecialCount": 0,
		"spawnSpecialCount": 0,
		"recentPairs": [],
		"history": [],
	}


static func ensure_state(fund: Dictionary) -> Dictionary:
	if not fund.has("hedgeOps") or typeof(fund.get("hedgeOps")) != TYPE_DICTIONARY:
		fund["hedgeOps"] = create_state()
	return fund["hedgeOps"]


static func special_by_id(event_id: String) -> Dictionary:
	for ev in SPECIAL_EVENTS:
		if String(ev["id"]) == event_id:
			return ev
	return {}


static func _valid_num(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v))


static func is_valid(raw: Variant) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = raw
	for k in ["pairsExecuted", "hedgesExecuted", "resolvedSpecialCount", "spawnSpecialCount"]:
		if d.has(k) and (not _valid_num(d[k]) or int(d[k]) < 0):
			return false
	if d.has("lastSpecialDay") and not _valid_num(d["lastSpecialDay"]):
		return false
	if d.has("activeSpecial"):
		if typeof(d["activeSpecial"]) != TYPE_DICTIONARY:
			return false
		var act: Dictionary = d["activeSpecial"]
		if not act.is_empty():
			if special_by_id(String(act.get("id", ""))).is_empty():
				return false
			if not _valid_num(act.get("spawnDay", 0)) or not _valid_num(act.get("expiresDay", 0)):
				return false
	if d.has("recentPairs") and typeof(d["recentPairs"]) != TYPE_ARRAY:
		return false
	if d.has("history") and typeof(d["history"]) != TYPE_ARRAY:
		return false
	return true


static func normalize_state(raw: Variant) -> Dictionary:
	var st := create_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return st
	var d: Dictionary = raw
	st["pairsExecuted"] = maxi(0, int(d.get("pairsExecuted", 0)))
	st["hedgesExecuted"] = maxi(0, int(d.get("hedgesExecuted", 0)))
	st["resolvedSpecialCount"] = maxi(0, int(d.get("resolvedSpecialCount", 0)))
	st["spawnSpecialCount"] = maxi(0, int(d.get("spawnSpecialCount", 0)))
	if _valid_num(d.get("lastSpecialDay")):
		st["lastSpecialDay"] = int(d["lastSpecialDay"])
	if typeof(d.get("activeSpecial")) == TYPE_DICTIONARY and not (d["activeSpecial"] as Dictionary).is_empty():
		var act: Dictionary = d["activeSpecial"]
		var eid := String(act.get("id", ""))
		if not special_by_id(eid).is_empty():
			var sd := maxi(0, int(act.get("spawnDay", 0)))
			var ed := maxi(sd, int(act.get("expiresDay", sd + SPECIAL_WINDOW_DAYS)))
			st["activeSpecial"] = {
				"id": eid,
				"ticker": String(act.get("ticker", "APLA")),
				"spawnDay": sd,
				"expiresDay": ed,
			}
	var pairs: Array = []
	if typeof(d.get("recentPairs")) == TYPE_ARRAY:
		for p in d["recentPairs"]:
			if typeof(p) == TYPE_DICTIONARY:
				pairs.append({
					"day": maxi(0, int(p.get("day", 0))),
					"longTicker": String(p.get("longTicker", "")),
					"shortTicker": String(p.get("shortTicker", "")),
					"longQty": maxi(0, int(p.get("longQty", 0))),
					"shortQty": maxi(0, int(p.get("shortQty", 0))),
					"longEntry": float(p.get("longEntry", 0.0)),
					"shortEntry": float(p.get("shortEntry", 0.0)),
					"notional": float(p.get("notional", 0.0)),
				})
	if pairs.size() > MAX_RECENT_PAIRS:
		pairs = pairs.slice(pairs.size() - MAX_RECENT_PAIRS)
	st["recentPairs"] = pairs
	var hist: Array = []
	if typeof(d.get("history")) == TYPE_ARRAY:
		for h in d["history"]:
			if typeof(h) == TYPE_DICTIONARY:
				hist.append({
					"day": maxi(0, int(h.get("day", 0))),
					"id": String(h.get("id", "")),
					"choice": String(h.get("choice", "")),
					"ticker": String(h.get("ticker", "")),
				})
	if hist.size() > MAX_HISTORY:
		hist = hist.slice(hist.size() - MAX_HISTORY)
	st["history"] = hist
	return st


static func ticker_beta(ticker: String, catalog: Dictionary) -> float:
	if ticker == HEDGE_TICKER:
		return 1.0
	var co: Variant = catalog.get(ticker, {})
	if typeof(co) == TYPE_DICTIONARY and (co as Dictionary).has("beta"):
		return clampf(float(co["beta"]), 0.2, 2.8)
	return 1.0


static func exposure_summary(fund: Dictionary, quotes: Dictionary, catalog: Dictionary) -> Dictionary:
	if fund.is_empty() or String(fund.get("status", "")) != "active" or typeof(fund.get("account")) != TYPE_DICTIONARY:
		return {}
	var account: Dictionary = fund["account"]
	var fee_payable := float(fund.get("feePayable", 0.0))
	var nav := maxf(0.0, SmaFund.equity(account, quotes) - fee_payable)
	var long_val := 0.0
	var short_val := 0.0
	var dollar_beta := 0.0
	var mkt_qty := 0
	var short_count := 0
	var long_count := 0
	for tk_raw in account.get("positions", {}).keys():
		var tk := String(tk_raw)
		var pos: Dictionary = account["positions"][tk]
		var qty := int(pos.get("qty", 0))
		if qty == 0:
			continue
		var q: Dictionary = quotes.get(tk, {})
		var price := float(q.get("last", pos.get("last", pos.get("avgCost", 0.0))))
		var val := float(qty) * price
		if val > 0.0:
			long_val += val
			long_count += 1
		else:
			short_val += absf(val)
			short_count += 1
		dollar_beta += val * ticker_beta(tk, catalog)
		if tk == HEDGE_TICKER:
			mkt_qty = qty
	for asset_id: String in account.get("macroHedges", {}):
		var value := SmaFund.macro_hedge_position_value(account, asset_id)
		long_val += value
		long_count += 1
		dollar_beta += value * float(SmaFund.MACRO_HEDGE_ASSETS[asset_id]["beta"])

	var gross_val := long_val + short_val
	var net_val := long_val - short_val
	var gross_pct := (gross_val / nav * 100.0) if nav > 0.0 else 0.0
	var net_pct := (net_val / nav * 100.0) if nav > 0.0 else 0.0
	var port_beta := (dollar_beta / nav) if nav > 0.0 else 0.0

	var mkt_q: Dictionary = quotes.get(HEDGE_TICKER, {})
	var mkt_price := float(mkt_q.get("last", 100.0))
	var lev_limit := maxf(1.0, float(fund.get("leverageLimit", 1.0)))
	var max_gross := nav * lev_limit
	var gross_headroom := maxf(0.0, max_gross - gross_val)
	var mkt_short_cap := maxf(float(fund.get("maxPosition", 0.25)), 0.85) * nav

	var hedge_action := "neutral"
	var hedge_qty := 0
	var raw_ideal_qty := 0
	var capped := false
	var projected_beta := port_beta

	if nav > 0.0 and mkt_price > 0.01 and absf(port_beta) > BETA_DEADBAND:
		if dollar_beta > 0.0 and mkt_qty <= 0:
			raw_ideal_qty = int(roundf(dollar_beta / mkt_price))
			var cap_by_pos := int(floorf(maxf(0.0, mkt_short_cap - float(absi(mkt_qty)) * mkt_price) / mkt_price))
			var cap_by_gross := int(floorf(gross_headroom / mkt_price))
			hedge_qty = mini(raw_ideal_qty, mini(cap_by_pos, cap_by_gross))
			if hedge_qty > 0:
				hedge_action = "short"
				capped = hedge_qty < raw_ideal_qty
				projected_beta = (dollar_beta - float(hedge_qty) * mkt_price) / nav
			elif raw_ideal_qty > 0:
				capped = true
		elif dollar_beta < 0.0 and mkt_qty < 0:
			raw_ideal_qty = int(roundf(absf(dollar_beta) / mkt_price))
			hedge_qty = mini(raw_ideal_qty, absi(mkt_qty))
			if hedge_qty > 0:
				hedge_action = "cover"
				projected_beta = (dollar_beta + float(hedge_qty) * mkt_price) / nav

	return {
		"nav": SmaFormat.round_to(nav, 2),
		"longValue": SmaFormat.round_to(long_val, 2),
		"shortValue": SmaFormat.round_to(short_val, 2),
		"grossValue": SmaFormat.round_to(gross_val, 2),
		"netValue": SmaFormat.round_to(net_val, 2),
		"grossPct": SmaFormat.round_to(gross_pct, 1),
		"netPct": SmaFormat.round_to(net_pct, 1),
		"longCount": long_count,
		"shortCount": short_count,
		"portfolioBeta": SmaFormat.round_to(port_beta, 2),
		"netBeta": port_beta,
		"dollarBeta": SmaFormat.round_to(dollar_beta, 2),
		"mktPrice": mkt_price,
		"mktQty": mkt_qty,
		"mktShortQty": maxi(0, -mkt_qty),
		"leverageLimitPct": SmaFormat.round_to(lev_limit * 100.0, 0),
		"grossHeadroom": SmaFormat.round_to(gross_headroom, 2),
		"hedgeAction": hedge_action,
		"hedgeQty": hedge_qty,
		"rawIdealQty": raw_ideal_qty,
		"cappedByLeverage": capped,
		"projectedBeta": SmaFormat.round_to(projected_beta, 2),
	}


static func personal_dollar_beta(exchange_state: Dictionary, catalog: Dictionary) -> float:
	var account: Dictionary = exchange_state["account"]
	var companies: Dictionary = exchange_state["companies"]
	var beta := 0.0
	for side: String in ["positions", "shorts"]:
		var direction := 1.0 if side == "positions" else -1.0
		for ticker: String in account.get(side, {}):
			var qty := int(account[side][ticker].get("qty", 0))
			var price := float(companies.get(ticker, {}).get("last", 0.0))
			beta += direction * qty * price * ticker_beta(ticker, catalog)
	return beta


static func suggested_pairs(quotes: Dictionary, catalog: Dictionary,
		wave: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	# 1. Dynamic Market Theme Wave pair (Hot sector leader vs Cold sector laggard)
	var hot_secs: Array = wave.get("hot", [])
	var cold_secs: Array = wave.get("cold", [])
	if not hot_secs.is_empty() and not cold_secs.is_empty():
		var best_long := ""
		var best_long_mc := -1.0
		var best_short := ""
		var best_short_mc := -1.0
		var tickers := catalog.keys()
		tickers.sort()
		for tk_raw in tickers:
			var tk := String(tk_raw)
			if not quotes.has(tk):
				continue
			var co: Dictionary = catalog[tk]
			var sec := String(co.get("sector", ""))
			var mc := float(co.get("marketCap", 0.0))
			if hot_secs.has(sec) and mc > best_long_mc:
				best_long_mc = mc
				best_long = tk
			if cold_secs.has(sec) and mc > best_short_mc:
				best_short_mc = mc
				best_short = tk
		if best_long != "" and best_short != "" and best_long != best_short:
			var lb := ticker_beta(best_long, catalog)
			var sb := ticker_beta(best_short, catalog)
			seen[best_long + "|" + best_short] = true
			out.append({
				"longTicker": best_long,
				"shortTicker": best_short,
				"longBeta": lb,
				"shortBeta": sb,
				"betaSpread": SmaFormat.round_to(lb - sb, 2),
				"rationaleKey": "hedge.pair.wave",
				"isWave": true,
			})
	# 2. Curated same-sector relative-value pairs
	for spec in CURATED_PAIRS:
		if out.size() >= 4:
			break
		var lt := String(spec["long"])
		var st_tk := String(spec["short"])
		var k := lt + "|" + st_tk
		if seen.has(k) or not quotes.has(lt) or not quotes.has(st_tk):
			continue
		seen[k] = true
		var lb := ticker_beta(lt, catalog)
		var sb := ticker_beta(st_tk, catalog)
		out.append({
			"longTicker": lt,
			"shortTicker": st_tk,
			"longBeta": lb,
			"shortBeta": sb,
			"betaSpread": SmaFormat.round_to(lb - sb, 2),
			"rationaleKey": String(spec["key"]),
			"isWave": false,
		})
	return out


static func execute_pair(fund: Dictionary, quotes: Dictionary, long_ticker: String,
		short_ticker: String, leg_notional: float, day: int) -> Dictionary:
	if fund.is_empty() or String(fund.get("status", "")) != "active":
		return {"ok": false, "error": "fund.errorNotActive"}
	var lt := long_ticker.to_upper()
	var st_tk := short_ticker.to_upper()
	if lt == "" or st_tk == "" or lt == st_tk:
		return {"ok": false, "error": "hedge.errorSameTicker"}
	if leg_notional < MIN_PAIR_NOTIONAL:
		return {"ok": false, "error": "hedge.errorNotional"}
	var lq: Dictionary = quotes.get(lt, {})
	var sq: Dictionary = quotes.get(st_tk, {})
	if bool(lq.get("halted", false)) or bool(sq.get("halted", false)):
		return {"ok": false, "error": "order.halted"}
	if lq.is_empty() or sq.is_empty():
		return {"ok": false, "error": "error.unknownTicker"}
	var imp := float(fund.get("executionImprovementPct", 0.0))
	var lp := SmaOffice.execution_price(lq, true, imp)
	var sp := SmaOffice.execution_price(sq, false, imp)
	if lp <= 0.01 or sp <= 0.01:
		return {"ok": false, "error": "error.priceInvalid"}
	var l_qty := int(floorf(leg_notional / lp))
	var s_qty := int(floorf(leg_notional / sp))
	if l_qty <= 0 or s_qty <= 0:
		return {"ok": false, "error": "error.qtyInvalid"}

	# Snapshot account for atomic two-leg execution.
	var snap: Dictionary = (fund["account"] as Dictionary).duplicate(true)
	var b_res := SmaFund.buy(fund, quotes, lt, l_qty, day)
	if not bool(b_res.get("ok", false)):
		fund["account"] = snap
		return {"ok": false, "error": String(b_res.get("error", "hedge.errorPairFailed")), "leg": "long"}
	var s_res := SmaFund.short_sell(fund, quotes, st_tk, s_qty, day)
	if not bool(s_res.get("ok", false)):
		fund["account"] = snap
		return {"ok": false, "error": String(s_res.get("error", "hedge.errorPairFailed")), "leg": "short"}

	var hop := ensure_state(fund)
	hop["pairsExecuted"] = int(hop.get("pairsExecuted", 0)) + 1
	var entry := {
		"day": day,
		"longTicker": lt,
		"shortTicker": st_tk,
		"longQty": l_qty,
		"shortQty": s_qty,
		"longEntry": float(b_res["price"]),
		"shortEntry": float(s_res["price"]),
		"notional": SmaFormat.round_to(leg_notional, 2),
	}
	var rec: Array = hop.get("recentPairs", [])
	rec.append(entry)
	if rec.size() > MAX_RECENT_PAIRS:
		rec = rec.slice(rec.size() - MAX_RECENT_PAIRS)
	hop["recentPairs"] = rec
	var evs: Array = fund.get("events", [])
	evs.append({
		"type": "pairTrade", "long": lt, "short": st_tk,
		"longQty": l_qty, "shortQty": s_qty, "day": day,
	})
	return {
		"ok": true,
		"longTicker": lt,
		"shortTicker": st_tk,
		"longQty": l_qty,
		"shortQty": s_qty,
		"longPrice": float(b_res["price"]),
		"shortPrice": float(s_res["price"]),
		"notional": entry["notional"],
	}


static func execute_beta_hedge(fund: Dictionary, quotes: Dictionary,
		catalog: Dictionary, day: int) -> Dictionary:
	var exp := exposure_summary(fund, quotes, catalog)
	if exp.is_empty():
		return {"ok": false, "error": "fund.errorNotActive"}
	var action := String(exp.get("hedgeAction", "neutral"))
	var qty := int(exp.get("hedgeQty", 0))
	if action == "neutral" or qty <= 0:
		if bool(exp.get("cappedByLeverage", false)):
			return {"ok": false, "error": "fund.errorLeverage"}
		return {"ok": false, "error": "hedge.errorAlreadyNeutral"}
	var beta_before := float(exp["portfolioBeta"])
	var res: Dictionary
	if action == "short":
		res = SmaFund.short_sell(fund, quotes, HEDGE_TICKER, qty, day)
	else:
		res = SmaFund.cover(fund, quotes, HEDGE_TICKER, qty, day)
	if not bool(res.get("ok", false)):
		return res
	var hop := ensure_state(fund)
	hop["hedgesExecuted"] = int(hop.get("hedgesExecuted", 0)) + 1
	var after := exposure_summary(fund, quotes, catalog)
	return {
		"ok": true,
		"action": action,
		"ticker": HEDGE_TICKER,
		"qty": qty,
		"price": float(res.get("price", 0.0)),
		"betaBefore": beta_before,
		"betaAfter": float(after.get("portfolioBeta", 0.0)),
		"betaReduction": absf(float(exp["netBeta"])) - absf(float(after["netBeta"])),
		"capped": bool(exp.get("cappedByLeverage", false)),
	}


static func advance_day(fund: Dictionary, day: int, seed_str: String,
		catalog_tickers: Array = [], allow_spawn: bool = true) -> Dictionary:
	if fund.is_empty() or String(fund.get("status", "")) != "active":
		return {}
	var hop := ensure_state(fund)
	var expired_id := ""
	var act: Dictionary = hop.get("activeSpecial", {})
	if not act.is_empty() and day > int(act.get("expiresDay", 0)):
		expired_id = String(act.get("id", ""))
		hop["activeSpecial"] = {}

	var created_day := int(fund.get("createdDay", day)) if fund.get("createdDay") != null else day
	if not allow_spawn or not (hop["activeSpecial"] as Dictionary).is_empty():
		return {"expired": expired_id, "spawned": {}}
	if day < created_day + FIRST_SPECIAL_OFFSET:
		return {"expired": expired_id, "spawned": {}}
	if day - int(hop.get("lastSpecialDay", -999)) < SPECIAL_COOLDOWN_DAYS:
		return {"expired": expired_id, "spawned": {}}

	var rng := SmaRng.new("%s|hedge-special|%d|%d" % [seed_str, day, int(hop.get("spawnSpecialCount", 0))])
	if rng.next() > 0.38 and day - int(hop.get("lastSpecialDay", -999)) < SPECIAL_COOLDOWN_DAYS + 4:
		return {"expired": expired_id, "spawned": {}}

	var count := int(hop.get("spawnSpecialCount", 0))
	var ev: Dictionary = SPECIAL_EVENTS[count % SPECIAL_EVENTS.size()]
	# Pick a relevant holding ticker if available, else deterministic catalog leader.
	var tk := "APLA"
	var pos_keys: Array = (fund.get("account", {}).get("positions", {}) as Dictionary).keys()
	var filtered_pos: Array = []
	for pk in pos_keys:
		if String(pk) != HEDGE_TICKER:
			filtered_pos.append(String(pk))
	filtered_pos.sort()
	if not filtered_pos.is_empty():
		tk = String(filtered_pos[int(floorf(rng.next() * float(filtered_pos.size()))) % filtered_pos.size()])
	elif not catalog_tickers.is_empty():
		tk = String(catalog_tickers[int(floorf(rng.next() * float(catalog_tickers.size()))) % catalog_tickers.size()])

	var spawned := {
		"id": String(ev["id"]),
		"ticker": tk,
		"spawnDay": day,
		"expiresDay": day + SPECIAL_WINDOW_DAYS,
	}
	hop["activeSpecial"] = spawned
	hop["lastSpecialDay"] = day
	hop["spawnSpecialCount"] = count + 1
	return {
		"expired": expired_id,
		"spawned": spawned.duplicate(),
		"tone": String(ev.get("tone", "wave")),
	}


static func active_special_view(fund: Dictionary, day: int, office_state: Dictionary) -> Dictionary:
	if fund.is_empty() or String(fund.get("status", "")) != "active":
		return {}
	var hop: Variant = fund.get("hedgeOps", {})
	if typeof(hop) != TYPE_DICTIONARY:
		return {}
	var act: Dictionary = (hop as Dictionary).get("activeSpecial", {})
	if act.is_empty():
		return {}
	var eid := String(act.get("id", ""))
	var def := special_by_id(eid)
	if def.is_empty():
		return {}
	var syn := String(def.get("synergyItem", ""))
	return {
		"id": eid,
		"ticker": String(act.get("ticker", "APLA")),
		"tone": String(def.get("tone", "wave")),
		"spawnDay": int(act.get("spawnDay", day)),
		"expiresDay": int(act.get("expiresDay", day)),
		"daysLeft": maxi(0, int(act.get("expiresDay", day)) - day + 1),
		"synergyItem": syn,
		"hasSynergy": syn != "" and SmaOffice.is_owned(office_state, syn),
		"choices": def["choices"],
	}


static func special_cost(event_id: String, choice_id: String, has_synergy: bool = false) -> float:
	var def := special_by_id(event_id)
	for c in def.get("choices", []):
		if String(c["id"]) == choice_id:
			var base := float(c.get("companyCost", 0.0))
			return SmaFormat.round_to(base * (0.75 if has_synergy and base > 0.0 else 1.0), 2)
	return 0.0


static func _adjust_client_trust(fund: Dictionary, delta: float) -> void:
	for client in fund.get("clients", []):
		if typeof(client) == TYPE_DICTIONARY:
			client["trust"] = clampf(float(client.get("trust", 60.0)) + delta, 0.0, 100.0)


static func resolve_special(fund: Dictionary, wallet: Dictionary, choice_id: String,
		office_state: Dictionary, day: int) -> Dictionary:
	if fund.is_empty() or String(fund.get("status", "")) != "active":
		return {"ok": false, "error": "fund.errorNotActive"}
	var hop := ensure_state(fund)
	var act: Dictionary = hop.get("activeSpecial", {})
	if act.is_empty():
		return {"ok": false, "error": "hedge.errorNoSpecial"}
	var eid := String(act.get("id", ""))
	var ticker := String(act.get("ticker", "APLA"))
	var def := special_by_id(eid)
	if def.is_empty():
		return {"ok": false, "error": "hedge.errorNoSpecial"}
	var valid_choice := false
	for c in def.get("choices", []):
		if String(c["id"]) == choice_id:
			valid_choice = true
			break
	if not valid_choice:
		return {"ok": false, "error": "fund.boardroom.errorChoice"}

	var syn := String(def.get("synergyItem", ""))
	var has_syn := syn != "" and SmaOffice.is_owned(office_state, syn)
	var cost := special_cost(eid, choice_id, has_syn)
	var co_cash := float(fund.get("companyCash", 0.0))
	if cost > 0.0 and co_cash + 0.001 < cost:
		return {"ok": false, "error": "fund.boardroom.errorCash"}
	if cost > 0.0:
		fund["companyCash"] = SmaFormat.round_to(maxf(0.0, co_cash - cost), 2)

	var wallet_delta := 0.0
	var trust_delta := 0.0
	var rep_delta := 0
	var xp := 35
	var composure_delta := 0.0
	var company_reward := 0.0
	var syn_mult := 1.30 if has_syn else 1.0

	match eid + ":" + choice_id:
		"short_raid:squeeze_counter":
			company_reward = SmaFormat.round_to(3400.0 * syn_mult, 2)
			wallet_delta = SmaFormat.round_to(650.0 * syn_mult, 2)
			trust_delta = 5.0 if has_syn else 3.0
			rep_delta = 10
			xp = 85
		"short_raid:hedge_neutral":
			trust_delta = 6.0
			rep_delta = 6
			composure_delta = 10.0
			xp = 65
		"short_raid:trim_risk":
			trust_delta = 3.0
			rep_delta = 3
			composure_delta = 6.0
			xp = 45
		"ma_arbitrage:deploy_spread":
			company_reward = SmaFormat.round_to(3900.0 * syn_mult, 2)
			wallet_delta = SmaFormat.round_to(820.0 * syn_mult, 2)
			trust_delta = 4.0
			rep_delta = 9
			xp = 90
		"ma_arbitrage:collared_arb":
			company_reward = SmaFormat.round_to(1450.0 * syn_mult, 2)
			wallet_delta = SmaFormat.round_to(340.0 * syn_mult, 2)
			trust_delta = 4.0
			rep_delta = 5
			xp = 60
		"ma_arbitrage:pass_antitrust":
			trust_delta = 2.0
			rep_delta = 3
			composure_delta = 6.0
			xp = 40
		"factor_unwind:liquidity_provide":
			company_reward = SmaFormat.round_to(3200.0 * syn_mult, 2)
			wallet_delta = SmaFormat.round_to(700.0 * syn_mult, 2)
			trust_delta = 5.0
			rep_delta = 8
			xp = 80
		"factor_unwind:beta_lock":
			trust_delta = 6.0
			rep_delta = 5
			composure_delta = 12.0
			xp = 60
		"factor_unwind:raise_cash":
			trust_delta = 3.0
			composure_delta = 8.0
			xp = 42
		"activist_battle:back_reform":
			company_reward = SmaFormat.round_to(2800.0 * syn_mult, 2)
			wallet_delta = SmaFormat.round_to(600.0 * syn_mult, 2)
			trust_delta = 7.0 if has_syn else 5.0
			rep_delta = 12
			xp = 88
		"activist_battle:mediate_board":
			wallet_delta = SmaFormat.round_to(320.0 * syn_mult, 2)
			trust_delta = 5.0
			rep_delta = 6
			xp = 58
		_:
			trust_delta = 2.0
			composure_delta = 8.0
			xp = 40

	if company_reward > 0.0:
		fund["companyCash"] = SmaFormat.round_to(float(fund.get("companyCash", 0.0)) + company_reward, 2)
	if wallet_delta > 0.0:
		SmaWallet.credit(wallet, wallet_delta, "hedge_event", day)
	if trust_delta != 0.0:
		_adjust_client_trust(fund, trust_delta)

	hop["activeSpecial"] = {}
	hop["resolvedSpecialCount"] = int(hop.get("resolvedSpecialCount", 0)) + 1
	var hist: Array = hop.get("history", [])
	hist.append({"day": day, "id": eid, "choice": choice_id, "ticker": ticker})
	if hist.size() > MAX_HISTORY:
		hist = hist.slice(hist.size() - MAX_HISTORY)
	hop["history"] = hist

	return {
		"ok": true,
		"eventId": eid,
		"choiceId": choice_id,
		"ticker": ticker,
		"cost": cost,
		"companyReward": company_reward,
		"walletDelta": wallet_delta,
		"trustDelta": trust_delta,
		"repDelta": rep_delta,
		"composureDelta": composure_delta,
		"xp": xp,
		"hasSynergy": has_syn,
	}


## Linear beta stress on today's NAV. Ratio is a fraction of net long exposure.
static func simulate_fund_shock(fund: Dictionary, quotes: Dictionary, shock_pct: float,
		added_mkt_short_weight: float) -> Dictionary:
	var catalog := SmaCompanyCatalog.load_companies().duplicate()
	for spec in SmaEtfs.DEFS: catalog[spec.ticker] = spec
	var exposure := exposure_summary(fund,quotes,catalog)
	var nav := maxf(0.01,exposure.get("nav",0))
	var beta := float(exposure.get("netBeta",0))
	var ratio := clampf(added_mkt_short_weight / (100.0 if added_mkt_short_weight > 1 else 1.0),0,1)
	var price := maxf(0.01,exposure.get("mktPrice",0))
	var shares := 0
	var cost := 0.0
	if exposure.get("hedgeAction") == "short" and quotes.has(HEDGE_TICKER):
		shares = mini(exposure.hedgeQty,roundi(beta * nav * ratio / price))
		var trial := fund.duplicate(true)
		if shares > 0 and SmaFund.short_sell(trial,quotes,HEDGE_TICKER,shares,0).ok:
			cost = maxf(0,shares*price-(trial.account.cash-fund.account.cash))
		else:
			shares = 0
	var after := beta-shares*price/nav
	var before_drop := -absf(shock_pct)*maxf(beta,0)
	var after_drop := -absf(shock_pct)*maxf(after,0)
	return {"unhedgedDropPct":before_drop,"hedgedDropPct":after_drop,
		"savedDollars":(after_drop-before_drop)*nav/100.0,"suggestedMktShortShares":shares,
		"suggestedCost":cost,"netExposureBeforePct":beta*100,"netExposureAfterPct":after*100}
