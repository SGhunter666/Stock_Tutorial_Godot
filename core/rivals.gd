## Deterministic live rival trader arena ("远望同期四人实盘风云榜").
## Pure core logic with zero UI dependencies: evaluates Gu Yan, Chen Xi, and
## Lao Chen against the actual prices and daily bars in `exchange.state` so
## players compete head-to-head with living classmates every trading day.
class_name SmaRivals
extends RefCounted

const RIVALS := [
	{
		"id": "gu_yan",
		"nameKey": "story.char.gu_yan.name",
		"styleKey": "rivals.style.gu_yan",
		"basket": ["NVDO", "CONB", "TSLO", "RDDX"],
		"baseLeverage": 2.20,



		"canMarginCall": true,
		"portrait": "res://assets/portraits/gu_yan.jpg",
		"pixelPortrait": "res://assets/portraits/pixel/gu_yan.png",
		"color": "#d98c5f",
	},
	{
		"id": "chen_xi",
		"nameKey": "story.char.chen_xi.name",
		"styleKey": "rivals.style.chen_xi",
		"basket": ["MSFY", "TSMX", "AVGM", "LLLY"],
		"baseLeverage": 0.85,



		"canMarginCall": false,
		"portrait": "res://assets/portraits/chen_xi.jpg",
		"pixelPortrait": "res://assets/portraits/pixel/chen_xi.png",
		"color": "#6fa8dc",
	},
	{
		"id": "lao_chen",
		"nameKey": "story.char.lao_chen.name",
		"styleKey": "rivals.style.lao_chen",
		"basket": ["BRKB", "XOMN", "CSTK", "JNJX"],
		"baseLeverage": 0.72,



		"canMarginCall": false,
		"portrait": "res://assets/portraits/lao_chen.jpg",
		"pixelPortrait": "res://assets/portraits/pixel/lao_chen.png",
		"color": "#a0a0a0",
	},
]
const REBALANCE_DAYS := 12
const LEAD_SPREAD_PCT := 4.0
const LEAD_FIRST_DAY := 3
const LEAD_DAY := "gu_live_lead_day"
const MARGIN_DAY := "gu_live_margin_day"


static func next_activity(gu: Dictionary, player_return: float, day: int, flags: Dictionary) -> Dictionary:
	if bool(gu.get("marginCalled", false)):
		if not flags.has(MARGIN_DAY) and int(gu.get("marginCallDay", -1)) == day - 1:
			return {"kind": "margin", "flag": MARGIN_DAY, "day": day}
		return {}
	var lead := float(gu.get("returnPct", 0.0)) - player_return
	if day >= LEAD_FIRST_DAY and lead >= LEAD_SPREAD_PCT and not flags.has(LEAD_DAY):
		return {"kind": "lead", "flag": LEAD_DAY, "day": day, "leadPct": lead}
	return {}


static func leaderboard(state: Dictionary, player_equity: float,
		start_cash: float = 100000.0) -> Array:
	var safe_start := maxf(1.0, start_cash)
	var companies: Dictionary = state.get("companies", {})
	var day := int(state.get("dayIndex", 0))
	var account: Dictionary = state.get("account", {})
	var player_prev := safe_start
	var eq_hist: Array = account.get("equityHistory", [])
	if not eq_hist.is_empty():
		var last_snap: Dictionary = eq_hist.back()
		player_prev = maxf(1.0, float(last_snap.get("equity", safe_start)))
	var player_dd := _compute_history_drawdown(eq_hist, player_equity, safe_start)
	var player_holdings := _top_player_tickers(account, companies)
	var entries: Array = [{
		"id": "player",
		"isPlayer": true,
		"nameKey": "rivals.you",
		"styleKey": "rivals.style.player",
		"equity": SmaFormat.round_to(player_equity, 2),
		"returnPct": SmaFormat.round_to((player_equity - safe_start) / safe_start * 100.0, 2),
		"todayPct": SmaFormat.round_to((player_equity - player_prev) / player_prev * 100.0, 2),
		"maxDrawdownPct": SmaFormat.round_to(player_dd, 2),
		"holdings": player_holdings,
		"leverage": 1.0,
		"marginCalled": false,
		"marginCallDay": -1,
		"statusKey": "rivals.status.player",
		"quoteKey": "rivals.quote.player",
		"portrait": "",
		"pixelPortrait": "",
		"color": "#f2c14e",
	}]
	for rival_def in RIVALS:
		entries.append(simulate_rival(state, rival_def, safe_start))
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ea := float(a.get("equity", 0.0))
		var eb := float(b.get("equity", 0.0))
		if not is_equal_approx(ea, eb):
			return ea > eb
		return bool(a.get("isPlayer", false)) and not bool(b.get("isPlayer", false)))
	var player_rank := 1
	for idx in entries.size():
		entries[idx]["rank"] = idx + 1
		if bool(entries[idx].get("isPlayer", false)):
			player_rank = idx + 1
	for entry in entries:
		if bool(entry.get("isPlayer", false)):
			if int(entry["rank"]) == 1 and day >= 1:
				entry["statusKey"] = "rivals.status.playerLead"
			continue
		_assign_rival_dialogue(entry, player_equity, player_rank, day)
	return entries


## Store the latest completed session per rival in each exchange. Intraday
## quotes never enter the cached frame, so repeat reads and restored saves agree.
static func mark_close(state: Dictionary) -> void:
	for spec: Dictionary in RIVALS:
		_closed_frame(state, spec)


static func normalize_cache(raw: Variant, day: int, seed: String) -> Dictionary:
	if not raw is Dictionary or raw.get("seed") != seed or not raw.get("frames") is Dictionary:
		return {}
	var frames := {}
	for spec: Dictionary in RIVALS:
		var id: String = spec["id"]
		var row: Variant = raw["frames"].get(id, {})
		if not row is Dictionary or not row.get("weights") is Dictionary:
			continue
		if not _finite_number(row.get("day")) or int(row["day"]) < 0 or int(row["day"]) > day:
			continue
		if not ["equity", "peak", "drawdown", "leverage", "marginDay"].all(
				func(key): return _finite_number(row.get(key))):
			continue
		if float(row["peak"]) < 1.0 or float(row["equity"]) < 0.0:
			continue
		var weights := {}
		for ticker: String in row["weights"]:
			var weight: Variant = row["weights"][ticker]
			if _finite_number(weight) and float(weight) > 0.0 and float(weight) <= 1.0:
				weights[ticker] = float(weight)
		var frame: Dictionary = row.duplicate()
		frame["weights"] = weights
		frames[id] = frame
	return {"seed": seed, "preview": bool(raw.get("preview", false)), "frames": frames}


static func _finite_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


static func _initial_weights(companies: Dictionary, spec: Dictionary, preview: bool) -> Dictionary:
	var basket: Array = spec["basket"].duplicate()
	if spec["id"] == "gu_yan" and preview:
		basket.push_front(SmaEarnings.OPENING_PREVIEW_TICKER)
	var weights := {}
	for ticker: String in basket:
		if companies.has(ticker):
			weights[ticker] = 1.0
	for ticker: String in weights:
		weights[ticker] = 1.0 / weights.size()
	return weights


static func _rotation_weights(state: Dictionary, spec: Dictionary, day: int) -> Dictionary:
	var companies: Dictionary = state["companies"]
	var wave := SmaMarketThemes.active(day, String(state.get("seed", "")))
	var anchor := SmaCalendar.iso_date(day - 1)
	var candidates: Array[Dictionary] = []
	for ticker: String in companies:
		var stock: Dictionary = companies[ticker]
		if stock.get("isEtf", false):
			continue
		var company: Dictionary = stock["company"]
		var daily: Array = stock["series"]["daily"]
		var end := SmaMinuteSeries.last_close_index(daily, anchor)
		if end < 5:
			continue
		var close := float(daily[end]["c"])
		var momentum := close / maxf(0.01, float(daily[maxi(0, end - 15)]["c"])) - 1.0
		var vol_sum := 0.0
		for index in range(maxi(1, end - 14), end + 1):
			var step := float(daily[index]["c"]) / maxf(0.01, float(daily[index - 1]["c"])) - 1.0
			vol_sum += step * step
		var vol := maxf(0.005, sqrt(vol_sum / float(mini(15, end))))
		var sector: String = company["sector"]
		var hot: bool = sector in wave.get("hot", [])
		var dividend := float(company.get("financials", {}).get("dividendPerShare", 0.0))
		var yield_rate := dividend / maxf(0.01, close * float(stock.get("splitFactor", 1.0)))
		var score := 0.0
		var weight := 1.0
		match spec["id"]:
			"gu_yan":
				var growth := sector in ["technology", "communication", "consumer"]
				score = momentum * 2.0 + vol * 7.0 + (0.14 if hot else 0.0) + (0.11 if growth else 0.0)
			"chen_xi":
				var pe: Variant = company.get("financials", {}).get("pe")
				score = momentum * 0.5 - vol * 4.0 + (0.10 if hot else 0.0) + (0.05 if pe != null and float(pe) > 0.0 else 0.0)
				weight = 1.0 / vol
			"lao_chen":
				var defensive := sector in ["utilities", "healthcare", "consumerStaples"]
				var pe: Variant = company.get("financials", {}).get("pe")
				var value := 0.8 / maxf(5.0, float(pe)) if pe != null and float(pe) > 0.0 else 0.0
				score = yield_rate * 5.0 + value + (0.10 if defensive else 0.0) - vol * 2.0
		candidates.append({"ticker": ticker, "score": score, "weight": weight})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary):
		return a["ticker"] < b["ticker"] if is_equal_approx(a["score"], b["score"]) else a["score"] > b["score"])
	var weights := {}
	var total := 0.0
	for pick: Dictionary in candidates.slice(0, 4):
		weights[pick["ticker"]] = pick["weight"]
		total += float(pick["weight"])
	for ticker: String in weights:
		weights[ticker] = float(weights[ticker]) / total
	return weights


static func _basket_return(companies: Dictionary, weights: Dictionary, day: int, live: bool) -> float:
	var date := SmaCalendar.iso_date(day)
	var previous_date := SmaCalendar.iso_date(day - 1)
	var result := 0.0
	for ticker: String in weights:
		var stock: Dictionary = companies.get(ticker, {})
		if stock.is_empty():
			continue
		var initial := float(stock["company"].get("price", 0.0)) / maxf(0.0001, float(stock.get("splitFactor", 1.0)))
		var daily: Array = stock["series"]["daily"]
		var open := initial if day == 0 else SmaMinuteSeries.close_at(daily, previous_date)
		var close := float(stock["last"]) if live else SmaMinuteSeries.close_at(daily, date)
		if open > 0.0 and close > 0.0:
			result += float(weights[ticker]) * (close / open - 1.0)
	return result


static func _closed_frame(state: Dictionary, spec: Dictionary) -> Dictionary:
	var day := int(state.get("dayIndex", 0))
	var seed := String(state.get("seed", ""))
	var preview := bool(state.get("openingPreview", false))
	var cache: Dictionary = state.get("rivalCloseCache", {})
	if cache.get("seed") != seed or cache.get("preview") != preview:
		cache = {"seed": seed, "preview": preview, "frames": {}}
		state["rivalCloseCache"] = cache
	var frames: Dictionary = cache["frames"]
	var id: String = spec["id"]
	var frame: Dictionary = frames.get(id, {})
	if frame.is_empty() or int(frame["day"]) > day:
		frame = {"day": 0, "equity": 1.0, "peak": 1.0, "drawdown": 0.0,
			"leverage": spec["baseLeverage"], "marginDay": -1,
			"weights": _initial_weights(state["companies"], spec, preview)}
	for session in range(int(frame["day"]), day):
		var move := _basket_return(state["companies"], frame["weights"], session, false)
		var leverage := float(frame["leverage"])
		var financing := maxf(0.0, leverage - 1.0) * float(SmaMacro.world(session, seed)["policyRate"]) / 25200.0
		frame["equity"] = maxf(0.0, float(frame["equity"]) * (1.0 + move * leverage - financing))
		frame["peak"] = maxf(float(frame["peak"]), float(frame["equity"]))
		var drawdown := 1.0 - float(frame["equity"]) / float(frame["peak"])
		frame["drawdown"] = maxf(float(frame["drawdown"]), drawdown)
		if bool(spec["canMarginCall"]) and int(frame["marginDay"]) < 0 and (drawdown >= 0.21 or move <= -0.058):
			frame["marginDay"] = session
			frame["leverage"] = 0.85
		var next_day := session + 1
		if next_day % REBALANCE_DAYS == 0:
			var weights := _rotation_weights(state, spec, next_day)
			if not weights.is_empty():
				frame["weights"] = weights
		frame["day"] = next_day
	frames[id] = frame
	return frame


static func simulate_rival(state: Dictionary, rival_def: Dictionary,
		start_cash: float = 100000.0) -> Dictionary:
	var frame := _closed_frame(state, rival_def)
	var day := int(state.get("dayIndex", 0))
	var leverage := float(frame["leverage"])
	var multiplier := maxf(0.0, 1.0 + _basket_return(state["companies"], frame["weights"], day, true) * leverage)
	var capital := float(frame["equity"]) * multiplier
	var drawdown := maxf(float(frame["drawdown"]), 1.0 - capital / float(frame["peak"]))
	var basket: Array = frame["weights"].keys()
	var id: String = rival_def["id"]
	return {
		"id": id, "isPlayer": false, "nameKey": rival_def["nameKey"], "styleKey": rival_def["styleKey"],
		"equity": SmaFormat.round_to(capital * start_cash, 2),
		"returnPct": SmaFormat.round_to((capital - 1.0) * 100.0, 2),
		"todayPct": SmaFormat.round_to((multiplier - 1.0) * 100.0, 2),
		"maxDrawdownPct": SmaFormat.round_to(drawdown * 100.0, 2),
		"holdings": basket.slice(0, 3), "basket": basket, "leverage": leverage,
		"marginCalled": int(frame["marginDay"]) >= 0, "marginCallDay": int(frame["marginDay"]),
		"statusKey": "rivals.status.%s.normal" % id, "quoteKey": "rivals.quote.%s.normal" % id,
		"portrait": rival_def["portrait"], "pixelPortrait": rival_def["pixelPortrait"], "color": rival_def["color"],
	}


static func gu_yan_snapshot(state: Dictionary, start_cash: float = 100000.0) -> Dictionary:
	return simulate_rival(state, RIVALS[0], start_cash)


static func _assign_rival_dialogue(entry: Dictionary, player_equity: float,
		player_rank: int, day: int) -> void:
	var rid := String(entry.get("id", ""))
	var rank := int(entry.get("rank", 4))
	var ret := float(entry.get("returnPct", 0.0))
	var today := float(entry.get("todayPct", 0.0))
	if rid == "gu_yan":
		if bool(entry.get("marginCalled", false)):
			entry["statusKey"] = "rivals.status.gu_yan.marginCall"
			entry["quoteKey"] = "rivals.quote.gu_yan.marginCall"
		elif rank == 1 and float(entry.get("equity", 0.0)) > player_equity * 1.015:
			entry["statusKey"] = "rivals.status.gu_yan.hot"
			entry["quoteKey"] = "rivals.quote.gu_yan.lead"
		elif today <= -2.5:
			entry["statusKey"] = "rivals.status.gu_yan.drawdown"
			entry["quoteKey"] = "rivals.quote.gu_yan.shake"
		else:
			entry["statusKey"] = "rivals.status.gu_yan.normal"
			entry["quoteKey"] = "rivals.quote.gu_yan.normal"
	elif rid == "chen_xi":
		if rank == 1:
			entry["statusKey"] = "rivals.status.chen_xi.lead"
			entry["quoteKey"] = "rivals.quote.chen_xi.lead"
		elif player_rank == 1 and day >= 3:
			entry["statusKey"] = "rivals.status.chen_xi.normal"
			entry["quoteKey"] = "rivals.quote.chen_xi.praise"
		else:
			entry["statusKey"] = "rivals.status.chen_xi.normal"
			entry["quoteKey"] = "rivals.quote.chen_xi.normal"
	elif rid == "lao_chen":
		if today >= 0.0 and ret > 2.0:
			entry["statusKey"] = "rivals.status.lao_chen.steady"
			entry["quoteKey"] = "rivals.quote.lao_chen.steady"
		elif rank == 4 and day >= 2:
			entry["statusKey"] = "rivals.status.lao_chen.normal"
			entry["quoteKey"] = "rivals.quote.lao_chen.lag"
		else:
			entry["statusKey"] = "rivals.status.lao_chen.normal"
			entry["quoteKey"] = "rivals.quote.lao_chen.normal"


static func _compute_history_drawdown(eq_hist: Array, current_eq: float,
		start_cash: float) -> float:
	var peak := start_cash
	var max_dd := 0.0
	for point in eq_hist:
		var val := float(point.get("equity", start_cash))
		peak = maxf(peak, val)
		if peak > 0.0:
			max_dd = maxf(max_dd, (peak - val) / peak * 100.0)
	peak = maxf(peak, current_eq)
	if peak > 0.0:
		max_dd = maxf(max_dd, (peak - current_eq) / peak * 100.0)
	return max_dd


static func _top_player_tickers(account: Dictionary, companies: Dictionary) -> Array:
	var scored: Array = []
	var positions: Dictionary = account.get("positions", {})
	for t in positions.keys():
		var qty := int(positions[t].get("qty", 0))
		if qty <= 0:
			continue
		var price := float(companies.get(t, {}).get("last", positions[t].get("avgCost", 0.0)))
		scored.append({"ticker": String(t), "val": float(qty) * price})
	var shorts: Dictionary = account.get("shorts", {})
	for t in shorts.keys():
		var sqty := int(shorts[t].get("qty", 0))
		if sqty <= 0:
			continue
		var sprice := float(companies.get(t, {}).get("last", shorts[t].get("avgPrice", 0.0)))
		scored.append({"ticker": "-%s" % String(t), "val": float(sqty) * sprice})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["val"]) > float(b["val"]))
	var out: Array = []
	for idx in mini(3, scored.size()):
		out.append(String(scored[idx]["ticker"]))
	return out
