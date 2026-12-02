class_name SmaQuantBotLegs
extends RefCounted

const LONG := {"symbol": "ticker", "qty": "holdingQty", "price": "entryPrice",
	"fees": "entryFees", "factor": "splitFactor", "short": false}
const SHORT := {"symbol": "ticker", "qty": "shortQty", "price": "shortEntryPrice",
	"fees": "shortEntryFees", "factor": "shortSplitFactor", "short": true}
const PAIR_LONG := {"symbol": "pairTicker", "qty": "pairHoldingQty", "price": "pairEntryPrice",
	"fees": "pairEntryFees", "factor": "pairSplitFactor", "short": false}
const PAIR_SHORT := {"symbol": "pairTicker", "qty": "pairShortQty", "price": "pairShortEntryPrice",
	"fees": "pairShortEntryFees", "factor": "pairShortSplitFactor", "short": true}
const ALL := [LONG, SHORT, PAIR_LONG, PAIR_SHORT]


static func normalize(bot: Dictionary, saved: Dictionary, legacy: bool = false) -> Dictionary:
	var direction := String(saved.get("direction", "long"))
	bot["direction"] = direction if direction in ["long", "short", "both"] else "long"
	bot["pairTicker"] = String(saved.get("pairTicker", "")).strip_edges().to_upper()
	bot["pairClosing"] = bool(saved.get("pairClosing", false))
	if bot["strategy"] == "pairs_spread":
		bot["direction"] = "both"
		bot["intradayStop"] = false
	for leg in [SHORT, PAIR_LONG, PAIR_SHORT]:
		bot[leg["qty"]] = 0 if legacy else maxi(0, int(saved.get(leg["qty"], 0)))
		bot[leg["price"]] = 0.0 if legacy else maxf(0.0, float(saved.get(leg["price"], 0.0)))
		bot[leg["fees"]] = 0.0 if legacy else maxf(0.0, float(saved.get(leg["fees"], 0.0)))
		bot[leg["factor"]] = maxf(0.0001, float(saved.get(leg["factor"], 1.0)))
	return bot


static func assigned(bot: Dictionary, ticker: String, short: bool) -> int:
	var total := 0
	for leg in ([SHORT, PAIR_SHORT] if short else [LONG, PAIR_LONG]):
		if bot.get(leg["symbol"], "") == ticker:
			total += int(bot.get(leg["qty"], 0))
	return total


static func units(bot: Dictionary) -> int:
	var total := 0
	for leg in ALL:
		total += int(bot.get(leg["qty"], 0))
	return total


static func reconcile(bot: Dictionary, exchange: SmaExchange, leg: Dictionary, assigned_units: Dictionary) -> bool:
	var ticker := String(bot[leg["symbol"]])
	if ticker.is_empty():
		return false
	var factor := maxf(0.0001, float(exchange.state["companies"].get(ticker, {}).get("splitFactor", 1.0)))
	var ratio := factor / float(bot[leg["factor"]])
	bot[leg["factor"]] = factor
	var held := roundi(float(bot[leg["qty"]]) * ratio)
	var book: Dictionary = exchange.state["account"]["shorts" if leg["short"] else "positions"]
	var available := maxi(0, int(book.get(ticker, {}).get("qty", 0)) - int(assigned_units.get(ticker, 0)))
	var actual := mini(held, available)
	bot[leg["qty"]] = actual
	bot[leg["price"]] = float(bot[leg["price"]]) / ratio if actual > 0 else 0.0
	bot[leg["fees"]] = SmaFormat.round_to(float(bot[leg["fees"]]) * actual / held, 2) if held > 0 else 0.0
	assigned_units[ticker] = int(assigned_units.get(ticker, 0)) + actual
	return actual != held


static func unrealized(bot: Dictionary, companies: Dictionary) -> float:
	var total := 0.0
	for leg in ALL:
		var qty := int(bot[leg["qty"]])
		var entry := float(bot[leg["price"]])
		var last := float(companies.get(bot[leg["symbol"]], {}).get("last", 0.0))
		if qty > 0 and entry > 0.0 and last > 0.0:
			total += (last - entry) * qty * (-1.0 if leg["short"] else 1.0) - float(bot[leg["fees"]])
	return SmaFormat.round_to(total, 2)


static func quantity_for_budget(exchange: SmaExchange, ticker: String, short: bool, budget: float) -> int:
	var stock: Dictionary = exchange.state["companies"].get(ticker, {})
	if stock.is_empty() or exchange.is_trading_halted(ticker) or budget <= 0.0:
		return 0
	var opposing: Dictionary = exchange.state["account"]["positions" if short else "shorts"]
	if int(opposing.get(ticker, {}).get("qty", 0)) > 0:
		return 0
	var book: SmaOrderBook = stock["book"]
	if not short:
		return book.buy_quantity_for_budget(budget, exchange.fee_bps, "player")
	var total := 0
	var remaining := budget
	for level: Dictionary in book._bid_liquidity("", "player"):
		var unit := float(level["price"]) * (1.0 + exchange.fee_bps / 10000.0)
		if unit > 0.0:
			var qty := mini(int(level["size"]), maxi(0, floori(remaining / unit)))
			remaining -= qty * unit
			total += qty
	return total


static func record(bot: Dictionary, leg: Dictionary, result: Dictionary, day: int,
		action: String, reason: String, opening: bool) -> Dictionary:
	var order: Dictionary = result.get("order", {})
	var filled := int(order.get("filledQty", 0))
	var held := int(bot[leg["qty"]])
	var qty := filled if opening else mini(filled, held)
	if qty <= 0:
		bot["lastError"] = "error.%s" % String(result.get("error", "order.noLiquidity"))
		return {}
	var price := float(order["avgPrice"])
	var fee := float(order.get("fees", 0.0))
	var pnl := 0.0
	if opening:
		bot[leg["qty"]] = held + qty
		bot[leg["price"]] = (float(bot[leg["price"]]) * held + price * qty) / (held + qty)
		bot[leg["fees"]] = float(bot[leg["fees"]]) + fee
		bot["migratedHolding"] = false
	else:
		var entry_fee := SmaFormat.round_to(float(bot[leg["fees"]]) * qty / held, 2)
		var gross := (price - float(bot[leg["price"]])) * qty * (-1.0 if leg["short"] else 1.0)
		pnl = SmaFormat.round_to(gross - entry_fee - fee, 2)
		bot[leg["qty"]] = held - qty
		bot[leg["fees"]] = SmaFormat.round_to(float(bot[leg["fees"]]) - entry_fee, 2)
		if int(bot[leg["qty"]]) == 0:
			bot[leg["price"]] = 0.0
		bot["trades"] = int(bot["trades"]) + 1
		bot["wins"] = int(bot["wins"]) + (1 if pnl > 0.0 else 0)
		bot["realizedPnl"] = SmaFormat.round_to(float(bot["realizedPnl"]) + pnl, 2)
	bot["lastError"] = ""
	bot["lastAction"] = action
	return {"botId": int(bot["id"]), "ticker": String(bot[leg["symbol"]]), "day": day,
		"action": action, "reason": reason, "price": price, "qty": qty, "fee": fee, "pnl": pnl}
