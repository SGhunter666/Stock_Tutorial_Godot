## Pure logic for the multi-stage IPO Bookbuilding, Roadshow & Cornerstone Lockup Desk.
## Uses the player's operating wallet so simulated stock account equity stays 100% pure.
## Lifecycle per offering: bookbuild (2d) -> debut/lockup (up to 5d, cornerstone locked 3d) -> settled.
## Zero UI dependencies; optional career["ipo"] under SAVE_VERSION = 1.
class_name SmaIpoDesk
extends RefCounted

const CYCLE_INTERVAL := 10
const BOOKBUILD_DAYS := 2
const CORNERSTONE_LOCKUP := 3
const MAX_HOLD_DAYS := 5
const MAX_HISTORY := 20

const TIERS := [
	{"id": "retail", "deposit": 400.0, "minRank": 1, "lockup": 0, "discount": 0.0, "guaranteed": false},
	{"id": "syndicate", "deposit": 1200.0, "minRank": 2, "lockup": 0, "discount": 0.0, "guaranteed": false},
	{"id": "cornerstone", "deposit": 2500.0, "minRank": 4, "lockup": CORNERSTONE_LOCKUP, "discount": 0.05, "guaranteed": true},
]

const OFFERINGS := [
	{
		"symbol": "CLDA",
		"sector": "technology",
		"offerPrice": 24.0,
		"revGrowth": 88.0,
		"netMargin": -14.0,
		"psMultiple": 22.0,
		"baseOversub": 8.4,
		"basePop": 0.26,
		"vol": 0.06,
		"rateSensitive": true,
	},
	{
		"symbol": "BIOR",
		"sector": "healthcare",
		"offerPrice": 18.0,
		"revGrowth": 12.0,
		"netMargin": -68.0,
		"psMultiple": 36.0,
		"baseOversub": 1.9,
		"basePop": -0.14,
		"vol": 0.08,
		"rateSensitive": true,
	},
	{
		"symbol": "FINL",
		"sector": "financials",
		"offerPrice": 32.0,
		"revGrowth": 29.0,
		"netMargin": 24.0,
		"psMultiple": 5.8,
		"baseOversub": 5.6,
		"basePop": 0.18,
		"vol": 0.04,
		"rateSensitive": false,
	},
	{
		"symbol": "VOLT",
		"sector": "energy",
		"offerPrice": 21.0,
		"revGrowth": 54.0,
		"netMargin": 6.0,
		"psMultiple": 9.5,
		"baseOversub": 6.2,
		"basePop": 0.22,
		"vol": 0.055,
		"rateSensitive": false,
	},
	{
		"symbol": "LUXC",
		"sector": "consumer",
		"offerPrice": 28.0,
		"revGrowth": 19.0,
		"netMargin": 17.0,
		"psMultiple": 4.2,
		"baseOversub": 3.4,
		"basePop": 0.09,
		"vol": 0.035,
		"rateSensitive": false,
	},
	{
		"symbol": "ORBT",
		"sector": "communication",
		"offerPrice": 15.0,
		"revGrowth": 112.0,
		"netMargin": -39.0,
		"psMultiple": 29.0,
		"baseOversub": 4.1,
		"basePop": -0.06,
		"vol": 0.075,
		"rateSensitive": true,
	},
]


static func create_state() -> Dictionary:
	return {
		"active": {},
		"lastSpawnDay": -999,
		"spawnCount": 0,
		"totalCompleted": 0,
		"cornerstoneCount": 0,
		"totalNetPnl": 0.0,
		"history": [],
	}


static func ensure_state(career: Dictionary) -> Dictionary:
	if not career.has("ipo") or typeof(career.get("ipo")) != TYPE_DICTIONARY:
		career["ipo"] = create_state()
	return career["ipo"]


static func offering_by_symbol(sym: String) -> Dictionary:
	for o in OFFERINGS:
		if String(o["symbol"]) == sym:
			return o
	return {}


static func tier_def(tier_id: String) -> Dictionary:
	for t in TIERS:
		if String(t["id"]) == tier_id:
			return t
	return {}


static func _vnum(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v))


static func is_valid(raw: Variant) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = raw
	for k in ["spawnCount", "totalCompleted", "cornerstoneCount"]:
		if d.has(k) and (not _vnum(d[k]) or int(d[k]) < 0):
			return false
	if d.has("lastSpawnDay") and not _vnum(d["lastSpawnDay"]):
		return false
	if d.has("totalNetPnl") and not _vnum(d["totalNetPnl"]):
		return false
	if d.has("active"):
		if typeof(d["active"]) != TYPE_DICTIONARY:
			return false
		var act: Dictionary = d["active"]
		if not act.is_empty():
			if offering_by_symbol(String(act.get("symbol", ""))).is_empty():
				return false
			if String(act.get("phase", "")) not in ["bookbuild", "listed"]:
				return false
	if d.has("history") and typeof(d["history"]) != TYPE_ARRAY:
		return false
	return true


static func normalize_state(raw: Variant) -> Dictionary:
	var st := create_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return st
	var d: Dictionary = raw
	st["spawnCount"] = maxi(0, int(d.get("spawnCount", 0)))
	st["totalCompleted"] = maxi(0, int(d.get("totalCompleted", 0)))
	st["cornerstoneCount"] = maxi(0, int(d.get("cornerstoneCount", 0)))
	if _vnum(d.get("lastSpawnDay")):
		st["lastSpawnDay"] = int(d["lastSpawnDay"])
	if _vnum(d.get("totalNetPnl")):
		st["totalNetPnl"] = SmaFormat.round_to(float(d["totalNetPnl"]), 2)
	if typeof(d.get("active")) == TYPE_DICTIONARY and not (d["active"] as Dictionary).is_empty():
		var act: Dictionary = d["active"]
		var sym := String(act.get("symbol", ""))
		var phase := String(act.get("phase", ""))
		if not offering_by_symbol(sym).is_empty() and phase in ["bookbuild", "listed"]:
			var off := offering_by_symbol(sym)
			st["active"] = {
				"symbol": sym,
				"phase": phase,
				"openDay": maxi(0, int(act.get("openDay", 0))),
				"debutDay": maxi(0, int(act.get("debutDay", 2))),
				"autoExitDay": maxi(0, int(act.get("autoExitDay", 7))),
				"offerPrice": maxf(1.0, float(act.get("offerPrice", off["offerPrice"]))),
				"entryPrice": maxf(1.0, float(act.get("entryPrice", off["offerPrice"]))),
				"currentPrice": maxf(0.5, float(act.get("currentPrice", off["offerPrice"]))),
				"debutPrice": maxf(0.5, float(act.get("debutPrice", off["offerPrice"]))),
				"oversub": maxf(0.5, float(act.get("oversub", off["baseOversub"]))),
				"roadshowDone": bool(act.get("roadshowDone", false)),
				"demandSignal": String(act.get("demandSignal", "neutral")),
				"tier": String(act.get("tier", "")),
				"deposit": maxf(0.0, float(act.get("deposit", 0.0))),
				"allocatedCost": maxf(0.0, float(act.get("allocatedCost", 0.0))),
				"allocRatio": clampf(float(act.get("allocRatio", 0.0)), 0.0, 1.0),
				"shares": maxi(0, int(act.get("shares", 0))),
				"unlockDay": maxi(0, int(act.get("unlockDay", 0))),
				"debutPopPct": float(act.get("debutPopPct", 0.0)),
				"waveBias": String(act.get("waveBias", "neutral")),
			}
	var hist: Array = []
	if typeof(d.get("history")) == TYPE_ARRAY:
		for h in d["history"]:
			if typeof(h) == TYPE_DICTIONARY:
				hist.append({
					"symbol": String(h.get("symbol", "")),
					"day": maxi(0, int(h.get("day", 0))),
					"tier": String(h.get("tier", "skip")),
					"debutPopPct": float(h.get("debutPopPct", 0.0)),
					"netPnl": float(h.get("netPnl", 0.0)),
					"allocRatio": float(h.get("allocRatio", 0.0)),
				})
	if hist.size() > MAX_HISTORY:
		hist = hist.slice(hist.size() - MAX_HISTORY)
	st["history"] = hist
	return st


static func _wave_bias(sector: String, wave: Dictionary) -> String:
	if (wave.get("hot", []) as Array).has(sector):
		return "hot"
	if (wave.get("cold", []) as Array).has(sector):
		return "cold"
	return "neutral"


static func sector_snapshot(exchange_state: Dictionary, sector: String, include_valuation: bool = true) -> Dictionary:
	var daily_sum := 0.0
	var five_day_sum := 0.0
	var count := 0
	var five_day_count := 0
	var valuations: Array[float] = []
	var companies: Dictionary = exchange_state.get("companies", {})
	for ticker: String in companies:
		var stock: Dictionary = companies[ticker]
		var company: Dictionary = stock.get("company", {})
		if company.get("sector") != sector or stock.get("delisted", false) or stock.get("isEtf", false):
			continue
		var last := float(stock.get("last", 0.0))
		var previous := float(stock.get("prevClose", 0.0))
		var history: Array = stock.get("series", {}).get("daily", [])
		if int(exchange_state.get("second", -1)) == 0 and history.size() >= 2:
			previous = float(history[-2].get("c", previous))
		if last <= 0.0 or previous <= 0.0:
			continue
		daily_sum += (last / previous - 1.0) * 100.0
		count += 1
		if history.size() >= 5:
			var anchor := float(history[-5].get("c", 0.0))
			if anchor > 0.0:
				five_day_sum += (last / anchor - 1.0) * 100.0
				five_day_count += 1
		if include_valuation:
			var valuation := SmaFundamentals.live_valuation(ticker, last,
				int(exchange_state.get("dayIndex", 0)), float(stock.get("splitFactor", 1.0)))
			var pe: Variant = valuation.get("pe")
			if _vnum(pe) and float(pe) > 0.0:
				valuations.append(float(pe))
	if count == 0:
		return {}
	valuations.sort()
	var mid := valuations.size() / 2
	var median: Variant = null
	if not valuations.is_empty():
		median = valuations[mid] if valuations.size() % 2 == 1 else (valuations[mid - 1] + valuations[mid]) / 2.0
	return {"dayPct": daily_sum / count, "fiveDayPct": five_day_sum / five_day_count if five_day_count > 0 else null,
		"medianPe": median}


static func _compute_debut_pop(off: Dictionary, policy_rate: float, wave_bias: String,
		seed_str: String, spawn_idx: int, sector_return: float = 0.0) -> float:
	var pop := float(off["basePop"])
	if bool(off.get("rateSensitive", false)) and policy_rate >= 4.25:
		pop -= 0.12
	elif policy_rate <= 2.75:
		pop += 0.06
	if wave_bias == "hot":
		pop += 0.14
	elif wave_bias == "cold":
		pop -= 0.11
	pop += clampf(sector_return * 0.035, -0.20, 0.20)
	var rng := SmaRng.new("%s|ipo-debut|%s|%d" % [seed_str, String(off["symbol"]), spawn_idx])
	pop += rng.range_float(-0.07, 0.08)
	return clampf(pop, -0.34, 0.58)


static func spawn_offering(career: Dictionary, day: int, seed_str: String,
		policy_rate: float, wave: Dictionary, force_symbol: String = "",
		exchange_state: Dictionary = {}) -> Dictionary:
	var st := ensure_state(career)
	var idx := int(st.get("spawnCount", 0))
	var off: Dictionary = offering_by_symbol(force_symbol) if force_symbol != "" else {}
	if off.is_empty():
		var deck := int(idx / OFFERINGS.size())
		var slot := idx % OFFERINGS.size()
		var order: Array = []
		for i in OFFERINGS.size():
			order.append(i)
		var shuffled := SmaRng.new("%s|ipo-deck|%d" % [seed_str, deck]).shuffled(order)
		off = OFFERINGS[int(shuffled[slot])]
	var sym := String(off["symbol"])
	var sec := String(off["sector"])
	var wbias := _wave_bias(sec, wave)
	var sector := sector_snapshot(exchange_state, sec, false)
	var est_pop := _compute_debut_pop(off, policy_rate, wbias, seed_str, idx,
		float(sector.get("dayPct", 0.0)))
	var oversub := maxf(0.8, SmaFormat.round_to(
		float(off["baseOversub"]) * (1.28 if wbias == "hot" else (0.72 if wbias == "cold" else 1.0)), 1))
	var sig := "strong" if est_pop >= 0.14 else ("weak" if est_pop <= -0.04 else "mixed")
	var debut_day := day + BOOKBUILD_DAYS
	var act := {
		"symbol": sym,
		"phase": "bookbuild",
		"openDay": day,
		"debutDay": debut_day,
		"autoExitDay": debut_day + MAX_HOLD_DAYS,
		"offerPrice": float(off["offerPrice"]),
		"entryPrice": float(off["offerPrice"]),
		"currentPrice": float(off["offerPrice"]),
		"debutPrice": float(off["offerPrice"]),
		"oversub": oversub,
		"roadshowDone": false,
		"demandSignal": sig,
		"tier": "",
		"deposit": 0.0,
		"allocatedCost": 0.0,
		"allocRatio": 0.0,
		"shares": 0,
		"unlockDay": debut_day,
		"debutPopPct": SmaFormat.round_to(est_pop * 100.0, 1),
		"waveBias": wbias,
	}
	st["active"] = act
	st["lastSpawnDay"] = day
	st["spawnCount"] = idx + 1
	return act.duplicate()


static func inspect_roadshow(career: Dictionary) -> Dictionary:
	var st := ensure_state(career)
	var act: Dictionary = st.get("active", {})
	if act.is_empty() or String(act.get("phase", "")) != "bookbuild":
		return {"ok": false, "error": "ipo.errorNoBookbuild"}
	if bool(act.get("roadshowDone", false)):
		return {"ok": false, "error": "ipo.errorRoadshowDone"}
	act["roadshowDone"] = true
	return {
		"ok": true,
		"symbol": String(act["symbol"]),
		"signal": String(act.get("demandSignal", "mixed")),
		"xp": 16,
	}


static func can_cornerstone(rank: int, office_state: Dictionary) -> bool:
	return rank >= 4 or SmaOffice.is_owned(office_state, "bull_statue") \
		or SmaOffice.is_owned(office_state, "skyline_penthouse")


static func subscribe(career: Dictionary, wallet: Dictionary, tier_id: String,
		day: int, rank: int, office_state: Dictionary) -> Dictionary:
	var st := ensure_state(career)
	var act: Dictionary = st.get("active", {})
	if act.is_empty() or String(act.get("phase", "")) != "bookbuild":
		return {"ok": false, "error": "ipo.errorNoBookbuild"}
	if String(act.get("tier", "")) != "":
		return {"ok": false, "error": "ipo.errorAlreadySub"}
	var tdef := tier_def(tier_id)
	if tdef.is_empty():
		return {"ok": false, "error": "ipo.errorTier"}
	if tier_id == "cornerstone":
		if not can_cornerstone(rank, office_state):
			return {"ok": false, "error": "ipo.errorCornerstoneLocked"}
	elif rank < int(tdef["minRank"]):
		return {"ok": false, "error": "ipo.errorRank"}
	var dep := float(tdef["deposit"])
	if not SmaWallet.charge(wallet, dep, "ipo_deposit", day, false):
		return {"ok": false, "error": "wallet.insufficient"}
	act["tier"] = tier_id
	act["deposit"] = dep
	return {
		"ok": true,
		"symbol": String(act["symbol"]),
		"tier": tier_id,
		"deposit": dep,
		"debutDay": int(act["debutDay"]),
	}


static func _record_history(st: Dictionary, entry: Dictionary) -> void:
	var hist: Array = st.get("history", [])
	hist.append(entry)
	if hist.size() > MAX_HISTORY:
		hist = hist.slice(hist.size() - MAX_HISTORY)
	st["history"] = hist


static func exit_position(career: Dictionary, wallet: Dictionary, day: int,
		forced: bool = false) -> Dictionary:
	var st := ensure_state(career)
	var act: Dictionary = st.get("active", {})
	if act.is_empty() or String(act.get("phase", "")) != "listed":
		return {"ok": false, "error": "ipo.errorNotListed"}
	var shares := int(act.get("shares", 0))
	if shares <= 0:
		st["active"] = {}
		return {"ok": false, "error": "ipo.errorNoShares"}
	var unlock_day := int(act.get("unlockDay", day))
	if not forced and day < unlock_day:
		return {"ok": false, "error": "ipo.errorLocked", "daysLeft": unlock_day - day}
	var cur_p := float(act.get("currentPrice", act.get("offerPrice", 20.0)))
	var alloc_cost := float(act.get("allocatedCost", 0.0))
	var proceeds := SmaFormat.round_to(float(shares) * cur_p, 2)
	var net_pnl := SmaFormat.round_to(proceeds - alloc_cost, 2)
	if proceeds > 0.0:
		SmaWallet.credit(wallet, proceeds, "ipo_payout", day)
	var sym := String(act["symbol"])
	var tier := String(act.get("tier", "retail"))
	st["totalCompleted"] = int(st.get("totalCompleted", 0)) + 1
	if tier == "cornerstone":
		st["cornerstoneCount"] = int(st.get("cornerstoneCount", 0)) + 1
	st["totalNetPnl"] = SmaFormat.round_to(float(st.get("totalNetPnl", 0.0)) + net_pnl, 2)
	_record_history(st, {
		"symbol": sym,
		"day": day,
		"tier": tier,
		"debutPopPct": float(act.get("debutPopPct", 0.0)),
		"netPnl": net_pnl,
		"allocRatio": float(act.get("allocRatio", 1.0)),
	})
	st["active"] = {}
	return {
		"ok": true,
		"symbol": sym,
		"tier": tier,
		"shares": shares,
		"exitPrice": cur_p,
		"proceeds": proceeds,
		"allocatedCost": alloc_cost,
		"netPnl": net_pnl,
		"xp": 36 if net_pnl >= 0.0 else 20,
	}


static func advance_day(career: Dictionary, wallet: Dictionary, day: int,
		seed_str: String, policy_rate: float, wave: Dictionary,
		office_state: Dictionary, reputation: int = 0, exchange_state: Dictionary = {},
		allow_spawn: bool = true) -> Dictionary:
	var st := ensure_state(career)
	var result := {"spawned": {}, "listed": {}, "autoSettled": {}, "skippedClosed": ""}
	var act: Dictionary = st.get("active", {})

	if not act.is_empty():
		var phase := String(act.get("phase", ""))
		var sym := String(act["symbol"])
		var off := offering_by_symbol(sym)
		var sector := sector_snapshot(exchange_state, String(off["sector"]), false)
		var wave_bias := _wave_bias(String(off["sector"]), wave) if not sector.is_empty() else String(act["waveBias"])
		var sector_return := float(sector.get("dayPct", 0.0))
		if phase == "bookbuild" and day >= int(act.get("debutDay", day)):
			var offer_p := float(act["offerPrice"])
			var pop_pct := float(act.get("debutPopPct", 0.0))
			if not sector.is_empty():
				var spawn_index := maxi(0, int(st["spawnCount"]) - 1)
				pop_pct = SmaFormat.round_to(_compute_debut_pop(off, policy_rate, wave_bias,
					seed_str, spawn_index, sector_return) * 100.0, 1)
				act["debutPopPct"] = pop_pct
				act["waveBias"] = wave_bias
			var debut_p := maxf(1.0, SmaFormat.round_to(offer_p * (1.0 + pop_pct / 100.0), 2))
			var tier := String(act.get("tier", ""))
			if tier == "":
				# Unsubscribed IPO closes cleanly on listing day; log if broken IPO dodged.
				_record_history(st, {
					"symbol": sym, "day": day, "tier": "skip",
					"debutPopPct": pop_pct, "netPnl": 0.0, "allocRatio": 0.0,
				})
				st["active"] = {}
				result["skippedClosed"] = sym
			else:
				var tdef := tier_def(tier)
				var dep := float(act.get("deposit", 0.0))
				var entry_p := maxf(1.0, SmaFormat.round_to(offer_p * (1.0 - float(tdef.get("discount", 0.0))), 2))
				var ratio := 1.0
				if not bool(tdef.get("guaranteed", false)):
					var ov := maxf(1.0, float(act.get("oversub", 3.0)))
					var bonus := (0.08 if bool(act.get("roadshowDone", false)) else 0.0) \
						+ minf(0.15, float(maxi(0, reputation)) * 0.002) \
						+ (0.10 if SmaOffice.is_owned(office_state, "bull_statue") else 0.0) \
						+ (0.08 if tier == "syndicate" else 0.0)
					ratio = clampf(1.0 / sqrt(ov) + bonus, 0.25, 1.0)
				var raw_alloc := dep * ratio
				var shares := maxi(1, int(floorf(raw_alloc / entry_p)))
				while float(shares) * entry_p > dep + 0.001 and shares > 1:
					shares -= 1
				var alloc_cost := SmaFormat.round_to(float(shares) * entry_p, 2)
				var refund := SmaFormat.round_to(maxf(0.0, dep - alloc_cost), 2)
				if refund >= 0.01:
					SmaWallet.credit(wallet, refund, "ipo_refund", day)
				act["phase"] = "listed"
				act["entryPrice"] = entry_p
				act["debutPrice"] = debut_p
				act["currentPrice"] = debut_p
				act["shares"] = shares
				act["allocatedCost"] = alloc_cost
				act["allocRatio"] = SmaFormat.round_to(alloc_cost / maxf(1.0, dep), 2)
				act["unlockDay"] = day + int(tdef.get("lockup", 0))
				act["autoExitDay"] = day + MAX_HOLD_DAYS
				result["listed"] = {
					"symbol": sym, "tier": tier, "shares": shares,
					"entryPrice": entry_p, "debutPrice": debut_p,
					"debutPopPct": pop_pct, "refund": refund,
					"lockup": int(tdef.get("lockup", 0)),
				}
		elif phase == "listed":
			var vol := float(off.get("vol", 0.05))
			var drift := 0.01 if wave_bias == "hot" else (-0.01 if wave_bias == "cold" else 0.0)
			if not sector.is_empty():
				drift += clampf(sector_return * 0.012, -0.11, 0.11)
				if bool(off.get("rateSensitive", false)):
					drift += clampf((3.5 - policy_rate) * 0.008, -0.03, 0.03)
			var prng := SmaRng.new("%s|ipo-tick|%s|%d" % [seed_str, sym, day])
			var step := clampf(drift + prng.range_float(-vol, vol), -0.14, 0.16)
			var next_p := maxf(1.0, SmaFormat.round_to(float(act.get("currentPrice", 20.0)) * (1.0 + step), 2))
			act["currentPrice"] = next_p
			if day >= int(act.get("autoExitDay", day)):
				result["autoSettled"] = exit_position(career, wallet, day, true)

	if allow_spawn and (st.get("active", {}) as Dictionary).is_empty() and day >= 2:
		var elapsed := day - int(st.get("lastSpawnDay", -999))
		if elapsed >= CYCLE_INTERVAL or (int(st.get("spawnCount", 0)) == 0 and day >= 3):
			result["spawned"] = spawn_offering(career, day, seed_str, policy_rate, wave, "", exchange_state)
	return result


static func active_view(career: Dictionary, day: int, rank: int, office_state: Dictionary,
		exchange_state: Dictionary = {}) -> Dictionary:
	var raw: Variant = career.get("ipo", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var act: Dictionary = (raw as Dictionary).get("active", {})
	if act.is_empty():
		return {}
	var sym := String(act.get("symbol", ""))
	var off := offering_by_symbol(sym)
	if off.is_empty():
		return {}
	var cur_p := float(act.get("currentPrice", off["offerPrice"]))
	var shares := int(act.get("shares", 0))
	var alloc_cost := float(act.get("allocatedCost", 0.0))
	var unreal := SmaFormat.round_to(float(shares) * cur_p - alloc_cost, 2) if shares > 0 else 0.0
	var unlock_left := maxi(0, int(act.get("unlockDay", day)) - day)
	return {
		"symbol": sym,
		"sector": String(off["sector"]),
		"sectorMarket": sector_snapshot(exchange_state, String(off["sector"])),
		"phase": String(act["phase"]),
		"offerPrice": float(act["offerPrice"]),
		"entryPrice": float(act.get("entryPrice", act["offerPrice"])),
		"debutPrice": float(act.get("debutPrice", act["offerPrice"])),
		"currentPrice": cur_p,
		"revGrowth": float(off["revGrowth"]),
		"netMargin": float(off["netMargin"]),
		"psMultiple": float(off["psMultiple"]),
		"oversub": float(act["oversub"]),
		"rateSensitive": bool(off["rateSensitive"]),
		"waveBias": String(act.get("waveBias", "neutral")),
		"roadshowDone": bool(act.get("roadshowDone", false)),
		"demandSignal": String(act.get("demandSignal", "mixed")),
		"tier": String(act.get("tier", "")),
		"deposit": float(act.get("deposit", 0.0)),
		"shares": shares,
		"allocatedCost": alloc_cost,
		"allocRatioPct": int(roundf(float(act.get("allocRatio", 0.0)) * 100.0)),
		"debutPopPct": float(act.get("debutPopPct", 0.0)),
		"unrealizedPnl": unreal,
		"daysToDebut": maxi(0, int(act.get("debutDay", day)) - day),
		"lockupDaysLeft": unlock_left,
		"autoExitDaysLeft": maxi(0, int(act.get("autoExitDay", day)) - day),
		"canExit": String(act["phase"]) == "listed" and shares > 0 and unlock_left == 0,
		"canCornerstone": can_cornerstone(rank, office_state),
		"totalCompleted": int((raw as Dictionary).get("totalCompleted", 0)),
		"totalNetPnl": float((raw as Dictionary).get("totalNetPnl", 0.0)),
	}
