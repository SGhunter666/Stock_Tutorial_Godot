## Pure logic for Live Quant Strategy Auto-Trading Bots (bridges Quant Lab ->
## real trading account). Bots read real SmaExchange daily bar history and
## submit real market orders with strict per-bot budget & stop-loss guardrails.
## Zero UI dependencies.
class_name SmaQuantBots
extends RefCounted

const STRATEGIES := [
	{"id": "ma_cross", "labelKey": "bots.strategy.ma_cross", "descKey": "bots.strategyDesc.ma_cross"},
	{"id": "rsi_rebound", "labelKey": "bots.strategy.rsi_rebound", "descKey": "bots.strategyDesc.rsi_rebound"},
	{"id": "boll_revert", "labelKey": "bots.strategy.boll_revert", "descKey": "bots.strategyDesc.boll_revert"},
	{"id": "momentum_break", "labelKey": "bots.strategy.momentum_break", "descKey": "bots.strategyDesc.momentum_break"},
	{"id": "pairs_spread", "labelKey": "bots.strategy.pairs_spread", "descKey": "bots.strategyDesc.pairs_spread"},
]

const CHIP_META := {
	"ma_cross":{"chipColor":"#38bdf8","bestRegime":"trending","weakRegime":"choppy","backtest":"smaCross"},
	"rsi_rebound":{"chipColor":"#4ade80","bestRegime":"oscillating","weakRegime":"downtrend","backtest":"rsiReversion"},
	"boll_revert":{"chipColor":"#fbbf24","bestRegime":"range","weakRegime":"breakout","backtest":"bollinger"},
	"momentum_break":{"chipColor":"#f97316","bestRegime":"bull_wave","weakRegime":"whipsaw","backtest":"momentum"},
	"pairs_spread":{"chipColor":"#a855f7","bestRegime":"sector_diverge","weakRegime":"correlation_break","backtest":"pairs"},
}
const BUDGET_PRESETS := [5000.0, 10000.0, 20000.0, 30000.0]
const STOP_LOSS_PRESETS := [4.0, 6.0, 8.0, 12.0]
const MAX_LOGS_PER_BOT := 12
const BACKTEST_STRATEGIES := {
	"smaCross": "ma_cross",
	"rsiReversion": "rsi_rebound",
	"momentum": "momentum_break",
	"breakout": "momentum_break",
}


static func strategy_ids() -> Array[String]:
	var out: Array[String] = []
	for spec in STRATEGIES:
		out.append(String(spec["id"]))
	return out


static func strategy_def(strategy_id: String) -> Dictionary:
	for spec in STRATEGIES:
		if String(spec["id"]) == strategy_id:
			return spec
	return STRATEGIES[0]


static func from_quant_config(config: Dictionary) -> Dictionary:
	var source := String(config.get("strategy", ""))
	if not BACKTEST_STRATEGIES.has(source):
		return {"ok": false, "error": "bots.unsupportedStrategy"}
	var strategy_id: String = BACKTEST_STRATEGIES[source]
	var raw: Variant = config.get("params", {})
	var params: Dictionary = raw.duplicate() if raw is Dictionary else {}
	params["sourceStrategy"] = source
	return {
		"ok": true, "ticker": String(config.get("ticker", "")).strip_edges().to_upper(),
		"strategy": strategy_id, "params": _normalize_params(strategy_id, params),
	}


static func _normalize_params(strategy_id: String, saved: Variant) -> Dictionary:
	if not saved is Dictionary or saved.is_empty():
		return {}
	var default_source := ""
	match strategy_id:
		"ma_cross":
			default_source = "smaCross"
		"rsi_rebound":
			default_source = "rsiReversion"
		"momentum_break":
			default_source = "momentum"
	var source: Variant = saved.get("sourceStrategy", default_source)
	if not source is String or BACKTEST_STRATEGIES.get(source) != strategy_id:
		return {}
	var numeric := {}
	for param in SmaQuant.strategy(source)["params"]:
		var key: String = param["id"]
		var value: Variant = saved.get(key)
		if value is float or value is int:
			numeric[key] = value
	var normalized := SmaQuant.normalize_params(source, numeric)
	normalized["sourceStrategy"] = source
	return normalized


static func level_for(xp:int) -> int:
	return 3 if xp>=250 else (2 if xp>=100 else 1)


static func qualified(bot: Dictionary) -> bool:
	return bot.get("grade","") in ["S","A"] or bot.get("level",1)>=2


static func normalize_store(saved: Variant) -> Dictionary:
	var store := {"nextId": 1, "bots": [], "ownershipVersion": 1}
	if typeof(saved) != TYPE_DICTIONARY:
		return store
	store["nextId"] = maxi(1, int(saved.get("nextId", 1)))
	var raw_bots: Variant = saved.get("bots", [])
	var legacy: bool = saved.get("ownershipVersion", 0) != 1
	var clean: Array = []
	var linked := 0
	if typeof(raw_bots) == TYPE_ARRAY:
		for entry in raw_bots:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var tid := String(entry.get("ticker", "")).strip_edges().to_upper()
			if tid == "":
				continue
			var strat := String(entry.get("strategy", "ma_cross"))
			if not strategy_ids().has(strat):
				strat = "ma_cross"
			var logs_raw: Variant = entry.get("logs", [])
			var logs: Array = logs_raw.duplicate(true) if typeof(logs_raw) == TYPE_ARRAY else []
			if logs.size() > MAX_LOGS_PER_BOT:
				logs = logs.slice(logs.size() - MAX_LOGS_PER_BOT, logs.size())
			var id := maxi(1, int(entry.get("id", clean.size() + 1)))
			store["nextId"] = maxi(int(store["nextId"]), id + 1)
			var held := maxi(0, int(entry.get("holdingQty", 0)))
			# Legacy saves tracked estimates against the whole account. Leave
			# those shares in the manual position rather than assuming ownership.
			var migrated := legacy and held > 0
			var xp:=maxi(0,int(entry.get("xp",0)))
			var grade:String=entry.get("grade","") if entry.get("grade") in ["S","A","B","C"] else ""
			var link:bool=entry.get("fundLinked",false)==true and linked<2 and (grade in ["S","A"] or xp>=100)
			if link: linked+=1
			clean.append(SmaQuantBotLegs.normalize({
				"xp":xp,"level":level_for(xp),"grade":grade,"fundLinked":link,
				"roundPnl":float(entry.get("roundPnl",0)),"maxBudget":60000 if xp>=250 else 30000,
				"id": id,
				"ticker": tid,
				"strategy": strat,
				"params": _normalize_params(strat, entry.get("params", {})),
				"intradayStop": bool(entry.get("intradayStop", false)),
				"stopOrderId": String(entry.get("stopOrderId", "")),
				"budget": clampf(float(entry.get("budget", 10000.0)), 1000.0, 250000.0),
				"stopLossPct": clampf(float(entry.get("stopLossPct", 6.0)), 1.0, 35.0),
				"paused": migrated or bool(entry.get("paused", false)),
				"createdDay": maxi(0, int(entry.get("createdDay", 0))),
				"holdingQty": 0 if legacy else held,
				"entryPrice": 0.0 if legacy else maxf(0.0, float(entry.get("entryPrice", 0.0))),
				"entryFees": 0.0 if legacy else maxf(0.0, float(entry.get("entryFees", 0.0))),
				"splitFactor": maxf(0.0001, float(entry.get("splitFactor", 1.0))),
				"migratedHolding": migrated or bool(entry.get("migratedHolding", false)),
				"trades": maxi(0, int(entry.get("trades", 0))),
				"wins": maxi(0, int(entry.get("wins", 0))),
				"realizedPnl": float(entry.get("realizedPnl", 0.0)),
				"lastSignalDay": int(entry.get("lastSignalDay", -1)),
				"lastAction": String(entry.get("lastAction", "idle")),
				"lastError": String(entry.get("lastError", "")),
				"logs": logs,
			}, entry, legacy))
	store["bots"] = clean
	return store


static func deploy(store: Dictionary, ticker: String, strategy: String, budget: float,
		stop_loss_pct: float, max_slots: int, day: int, params: Dictionary = {},
		intraday_stop: bool = false, direction: String = "long", pair_ticker: String = "") -> Dictionary:
	var norm := normalize_store(store)
	var bots: Array = norm["bots"]
	if bots.size() >= maxi(1, max_slots):
		return {"ok": false, "error": "bots.errorSlots", "store": norm}
	var tk := ticker.strip_edges().to_upper()
	if tk == "":
		return {"ok": false, "error": "bots.errorTicker", "store": norm}
	var strat := strategy if strategy_ids().has(strategy) else "ma_cross"
	var pair := pair_ticker.strip_edges().to_upper()
	if strat == "pairs_spread" and (pair.is_empty() or pair == tk):
		return {"ok": false, "error": "bots.errorPair", "store": norm}
	var bot_id := int(norm["nextId"])
	norm["nextId"] = bot_id + 1
	var bot := {
		"xp":0,"level":1,"grade":"","fundLinked":false,"maxBudget":30000,"roundPnl":0.0,
		"id": bot_id,
		"ticker": tk,
		"strategy": strat,
		"params": _normalize_params(strat, params),
		"intradayStop": intraday_stop and direction != "short",
		"stopOrderId": "",
		"budget": clampf(budget, 1000.0, 30000.0),
		"stopLossPct": clampf(stop_loss_pct, 1.0, 35.0),
		"paused": false,
		"createdDay": maxi(0, day),
		"holdingQty": 0,
		"entryPrice": 0.0,
		"entryFees": 0.0,
		"splitFactor": 1.0,
		"migratedHolding": false,
		"trades": 0,
		"wins": 0,
		"realizedPnl": 0.0,
		"lastSignalDay": -1,
		"lastAction": "deployed",
		"lastError": "",
		"logs": [{"day": day, "action": "deployed", "price": 0.0, "qty": 0, "pnl": 0.0}],
	}
	SmaQuantBotLegs.normalize(bot, {"direction": direction, "pairTicker": pair if strat == "pairs_spread" else ""})
	bots.append(bot)
	norm["bots"] = bots
	return {"ok": true, "bot": bot, "store": norm}


## Pure signal engine evaluated on daily closing history + latest spot price.
## Returns {"signal": "buy" | "sell" | "stop_loss" | "hold", "reason": String, "metric": float}.
static func evaluate_signal(strategy: String, closes: Array[float], last_price: float,
		holding_qty: int, entry_price: float, stop_loss_pct: float,
		params: Dictionary = {}, candles: Array = []) -> Dictionary:
	if last_price <= 0.0:
		return {"signal": "hold", "reason": "no_price", "metric": 0.0}
	if holding_qty > 0 and entry_price > 0.0:
		var dd_pct := (last_price - entry_price) / entry_price * 100.0
		if dd_pct <= -absf(stop_loss_pct):
			return {"signal": "stop_loss", "reason": "stop_loss", "metric": SmaFormat.round_to(dd_pct, 2)}

	var calibrated := _normalize_params(strategy, params)
	if not calibrated.is_empty():
		var history: Array = []
		if candles.is_empty():
			for price in closes:
				history.append({"c": price, "h": price, "l": price})
		else:
			history = candles.duplicate()
		if history.is_empty() or not is_equal_approx(float(history.back().get("c", 0.0)), last_price):
			history.append({"c": last_price, "h": last_price, "l": last_price})
		var signal_id := SmaQuant.signal_at(String(calibrated["sourceStrategy"]), calibrated,
			history, history.size() - 1)
		if (signal_id == "buy" and holding_qty == 0) or (signal_id == "sell" and holding_qty > 0):
			return {"signal": signal_id, "reason": calibrated["sourceStrategy"], "metric": 0.0}
		return {"signal": "hold", "reason": calibrated["sourceStrategy"], "metric": 0.0}

	var series: Array[float] = closes.duplicate()
	if series.is_empty() or not is_equal_approx(series[series.size() - 1], last_price):
		series.append(last_price)
	var n := series.size()
	if n < 22:
		return {"signal": "hold", "reason": "warmup", "metric": 0.0}

	match strategy:
		"rsi_rebound":
			var r := SmaIndicators.rsi(series, 14)
			if is_nan(r):
				return {"signal": "hold", "reason": "warmup", "metric": 50.0}
			if holding_qty <= 0 and r <= 35.0:
				return {"signal": "buy", "reason": "rsi_oversold", "metric": SmaFormat.round_to(r, 1)}
			if holding_qty > 0 and r >= 65.0:
				return {"signal": "sell", "reason": "rsi_takeprofit", "metric": SmaFormat.round_to(r, 1)}
			return {"signal": "hold", "reason": "rsi_neutral", "metric": SmaFormat.round_to(r, 1)}

		"boll_revert":
			var mean := SmaIndicators.sma(series, 20)
			if is_nan(mean):
				return {"signal": "hold", "reason": "warmup", "metric": 0.0}
			var sq := 0.0
			for idx in range(n - 20, n):
				var diff := series[idx] - mean
				sq += diff * diff
			var std := sqrt(sq / 20.0)
			var lower := mean - 1.8 * std
			if holding_qty <= 0 and last_price <= lower * 1.005:
				return {"signal": "buy", "reason": "boll_lower", "metric": SmaFormat.round_to(lower, 2)}
			if holding_qty > 0 and last_price >= mean:
				return {"signal": "sell", "reason": "boll_mean", "metric": SmaFormat.round_to(mean, 2)}
			return {"signal": "hold", "reason": "boll_inside", "metric": SmaFormat.round_to(mean, 2)}

		"momentum_break":
			var s20 := SmaIndicators.sma(series, 20)
			var s10 := SmaIndicators.sma(series, 10)
			var prev10 := series[maxi(0, n - 11)]
			if is_nan(s20) or is_nan(s10) or prev10 <= 0.0:
				return {"signal": "hold", "reason": "warmup", "metric": 0.0}
			var mom10 := (last_price - prev10) / prev10 * 100.0
			if holding_qty <= 0 and mom10 >= 3.0 and last_price > s20:
				return {"signal": "buy", "reason": "mom_breakout", "metric": SmaFormat.round_to(mom10, 2)}
			if holding_qty > 0 and last_price < s10:
				return {"signal": "sell", "reason": "mom_fade", "metric": SmaFormat.round_to(mom10, 2)}
			return {"signal": "hold", "reason": "mom_wait", "metric": SmaFormat.round_to(mom10, 2)}

		_:
			# ma_cross: EMA(5) vs EMA(15)
			var fast := SmaIndicators.ema_series(series, 5)
			var slow := SmaIndicators.ema_series(series, 15)
			var f_now := float(fast[n - 1])
			var s_now := float(slow[n - 1])
			if is_nan(f_now) or is_nan(s_now):
				return {"signal": "hold", "reason": "warmup", "metric": 0.0}
			var spread := (f_now - s_now) / maxf(0.01, s_now) * 100.0
			if holding_qty <= 0 and f_now > s_now * 1.002:
				return {"signal": "buy", "reason": "ema_golden", "metric": SmaFormat.round_to(spread, 2)}
			if holding_qty > 0 and f_now < s_now * 0.998:
				return {"signal": "sell", "reason": "ema_death", "metric": SmaFormat.round_to(spread, 2)}
			return {"signal": "hold", "reason": "ema_hold", "metric": SmaFormat.round_to(spread, 2)}


static func _append_log(bot: Dictionary, entry: Dictionary) -> void:
	entry["strategy"]=bot.strategy
	entry["fundLinked"]=bot.get("fundLinked",false)
	entry["stopTriggered"]=entry.reason=="stop_loss"
	if entry.action not in ["buy","short"]:
		bot.roundPnl=bot.get("roundPnl",0.0)+entry.pnl
		if SmaQuantBotLegs.units(bot)==0:
			bot.xp=bot.get("xp",0)+25+40*int(bot.roundPnl>0)+10*int(entry.stopTriggered)
			bot.level=level_for(bot.xp)
			bot.maxBudget=60000 if bot.level==3 else 30000
			bot.roundPnl=0.0
	var logs: Array = bot.get("logs", [])
	logs.append(entry)
	if logs.size() > MAX_LOGS_PER_BOT:
		logs = logs.slice(logs.size() - MAX_LOGS_PER_BOT, logs.size())
	bot["logs"] = logs


## The account is the source of truth after splits, assignments and forced sales.
static func reconcile_positions(store: Dictionary, exchange: SmaExchange,
		stop_submit: Callable = Callable()) -> Array:
	var events:=[]
	var longs := {}
	var shorts := {}
	for bot: Dictionary in store["bots"]:
		var ticker := String(bot["ticker"])
		var stop_id := String(bot.get("stopOrderId", ""))
		var stop := exchange._find_order(stop_id) if not stop_id.is_empty() else {}
		var trigger: Dictionary = {}
		if not stop_id.is_empty() and not exchange.is_live_order(stop):
			if int(stop.get("botId", 0)) == int(bot["id"]) and String(stop.get("ticker", "")) == ticker:
				if int(stop.get("filledQty", 0)) > 0 and int(bot["holdingQty"]) > 0:
					var fill:=_record_execution(bot, {"order": stop}, int(exchange.state["dayIndex"]),
						"stop_loss", "stop_loss")
					if not fill.is_empty(): events.append(fill)
					trigger = stop.get("triggeredAt", {})
			bot["stopOrderId"] = ""
		var adjusted := false
		for leg in SmaQuantBotLegs.ALL:
			if SmaQuantBotLegs.reconcile(bot, exchange, leg, shorts if leg["short"] else longs):
				adjusted = true
		if adjusted:
			bot["lastError"] = "bots.positionAdjusted"
			if bot["strategy"] == "pairs_spread":
				bot["pairClosing"] = true
		var remaining := int(bot["holdingQty"])
		if exchange.is_live_order(stop) and (remaining == 0 or int(stop["remaining"]) != remaining):
			cancel_stop(bot, exchange)
		if stop_submit.is_valid():
			_arm_stop(bot, exchange, stop_submit, trigger)
	return events


static func cancel_stop(bot: Dictionary, exchange: SmaExchange) -> void:
	var stop_id := String(bot.get("stopOrderId", ""))
	if not stop_id.is_empty():
		var stop := exchange._find_order(stop_id)
		if exchange.is_live_order(stop) and int(stop.get("botId", 0)) == int(bot["id"]):
			exchange.cancel_order(stop_id)
	bot["stopOrderId"] = ""


static func _arm_stop(bot: Dictionary, exchange: SmaExchange, submit: Callable,
		trigger: Dictionary = {}) -> void:
	if not bool(bot.get("intradayStop", false)) or not String(bot.get("stopOrderId", "")).is_empty():
		return
	var ticker := String(bot["ticker"])
	var qty := int(bot["holdingQty"])
	var entry := float(bot["entryPrice"])
	if qty <= 0 or entry <= 0.0 or exchange.is_trading_halted(ticker):
		return
	var stop_price := maxf(0.01, SmaFormat.round_to(entry * (1.0 - float(bot["stopLossPct"]) / 100.0), 2))
	var result: Dictionary = submit.call({
		"ticker": ticker, "side": "sell", "type": "stop", "qty": qty, "stopPrice": stop_price,
		"botId": bot["id"], "botLevel":bot.get("level",1), "excludeSelf": true,
	})
	if result.get("ok", false):
		var order: Dictionary = result["order"]
		bot["stopOrderId"] = order["id"]
		if not trigger.is_empty():
			order["triggeredAt"] = trigger.duplicate()
	else:
		bot["lastError"] = "error.%s" % String(result.get("error", "order.invalid"))


static func assigned_shares(store: Dictionary, ticker: String, short: bool = false) -> int:
	var total := 0
	for bot: Dictionary in store.get("bots", []):
		total += SmaQuantBotLegs.assigned(bot, ticker, short)
	return total


## A close can fill in pieces. Keep the residual lot with its remaining entry fees.
static func close_holding(bot: Dictionary, exchange: SmaExchange, submit: Callable,
		day: int, signal_id: String, reason: String, protect_remaining: bool = false) -> Dictionary:
	var ticker := String(bot["ticker"])
	cancel_stop(bot, exchange)
	var qty := mini(int(bot["holdingQty"]), exchange.available_shares(ticker))
	if qty <= 0:
		bot["lastError"] = "error.order.insufficientShares"
		return {}
	var event := _record_execution(bot, submit.call({
		"ticker": ticker, "side": "sell", "type": "market", "qty": qty, "botId": bot["id"], "botLevel":bot.get("level",1),
	}), day, signal_id, reason)
	if protect_remaining:
		_arm_stop(bot, exchange, submit)
	return event


static func _record_execution(bot: Dictionary, result: Dictionary, day: int,
		action: String, reason: String) -> Dictionary:
	var event := SmaQuantBotLegs.record(bot, SmaQuantBotLegs.LONG, result, day, action, reason, action == "buy")
	if not event.is_empty():
		_append_log(bot, event)
	return event


static func pair_z_score(primary: Array, peer: Array, primary_spot: float, peer_spot: float) -> float:
	if primary_spot <= 0.0 or peer_spot <= 0.0:
		return NAN
	var peer_closes := {}
	for candle: Dictionary in peer:
		peer_closes[candle.get("d", "")] = float(candle.get("c", 0.0))
	var ratios: Array[float] = []
	for index in range(primary.size() - 1, -1, -1):
		var close := float(primary[index].get("c", 0.0))
		var other := float(peer_closes.get(primary[index].get("d", ""), 0.0))
		if close > 0.0 and other > 0.0:
			ratios.append(close / other)
			if ratios.size() == 20:
				break
	if ratios.size() < 20:
		return NAN
	var mean := 0.0
	for ratio in ratios:
		mean += ratio / ratios.size()
	var variance := 0.0
	for ratio in ratios:
		variance += pow(ratio - mean, 2.0) / ratios.size()
	if variance < 1e-12:
		return NAN
	return (primary_spot / peer_spot - mean) / sqrt(variance)


static func close_all(bot: Dictionary, exchange: SmaExchange, submit: Callable, day: int,
		reason: String, keep_long_stop: bool = false) -> Array:
	var events: Array = []
	if int(bot["holdingQty"]) > 0:
		var signal_id := "stop_loss" if reason == "stop_loss" else "sell"
		var closed := close_holding(bot, exchange, submit, day, signal_id, reason, keep_long_stop)
		if not closed.is_empty():
			events.append(closed)
	else:
		cancel_stop(bot, exchange)
	for leg in [SmaQuantBotLegs.SHORT, SmaQuantBotLegs.PAIR_LONG, SmaQuantBotLegs.PAIR_SHORT]:
		var closed := _close_leg(bot, exchange, submit, day, leg, reason)
		if not closed.is_empty():
			events.append(closed)
	return events


static func _close_leg(bot: Dictionary, exchange: SmaExchange, submit: Callable,
		day: int, leg: Dictionary, reason: String) -> Dictionary:
	var owned := int(bot[leg["qty"]])
	if owned <= 0:
		return {}
	var ticker := String(bot[leg["symbol"]])
	var short: bool = leg["short"]
	var available := exchange.available_short_shares(ticker) if short else exchange.available_shares(ticker)
	if available <= 0:
		bot["lastError"] = "error.order.insufficientShortShares" if short else "error.order.insufficientShares"
		return {}
	var side := "cover" if short else "sell"
	return _execute_leg(bot, submit, day, leg, mini(owned, available), side, reason, false)


static func _execute_leg(bot: Dictionary, submit: Callable, day: int, leg: Dictionary,
		qty: int, side: String, reason: String, opening: bool) -> Dictionary:
	var result: Dictionary = submit.call({"ticker": bot[leg["symbol"]], "side": side,
		"type": "market", "qty": qty, "botId": bot["id"], "botLevel":bot.get("level",1)})
	var event := SmaQuantBotLegs.record(bot, leg, result, day, side, reason, opening)
	if not event.is_empty():
		_append_log(bot, event)
	return event


static func _pair_step(bot: Dictionary, exchange: SmaExchange, submit: Callable, day: int) -> Array:
	var companies: Dictionary = exchange.state["companies"]
	var a: Dictionary = companies.get(bot["ticker"], {})
	var b: Dictionary = companies.get(bot["pairTicker"], {})
	var owned := SmaQuantBotLegs.units(bot)
	var z := NAN
	if not a.is_empty() and not b.is_empty():
		z = pair_z_score(a["series"]["daily"], b["series"]["daily"], float(a["last"]), float(b["last"]))
	if owned > 0:
		var stop := SmaQuantBotLegs.unrealized(bot, companies) <= -float(bot["budget"]) * float(bot["stopLossPct"]) / 100.0
		if bool(bot["pairClosing"]) or stop or (is_finite(z) and absf(z) <= 0.3):
			var closed := close_all(bot, exchange, submit, day, "stop_loss" if stop else "pair_exit")
			bot["pairClosing"] = SmaQuantBotLegs.units(bot) > 0
			if bot["pairClosing"]:
				bot["lastError"] = "bots.pairClosing"
			return closed
		return []
	bot["pairClosing"] = false
	if not is_finite(z) or absf(z) < 2.0:
		bot["lastAction"] = "hold"
		bot["lastError"] = ""
		return []
	var long_leg := SmaQuantBotLegs.PAIR_LONG if z >= 2.0 else SmaQuantBotLegs.LONG
	var short_leg := SmaQuantBotLegs.SHORT if z >= 2.0 else SmaQuantBotLegs.PAIR_SHORT
	var budget := maxf(0.0, minf(float(bot["budget"]), exchange.available_cash())) * 0.5
	var buy_qty := SmaQuantBotLegs.quantity_for_budget(exchange, bot[long_leg["symbol"]], false, budget)
	var short_qty := SmaQuantBotLegs.quantity_for_budget(exchange, bot[short_leg["symbol"]], true, budget)
	if buy_qty <= 0 or short_qty <= 0:
		bot["lastError"] = "bots.pairUnavailable"
		return []
	var catalog := SmaCompanyCatalog.load_companies()
	var before_nav := exchange.equity()
	var before := SmaHedgeOps.personal_dollar_beta(exchange.state, catalog) / before_nav if before_nav > 0.0 else NAN
	var buy := _execute_leg(bot, submit, day, long_leg, buy_qty, "buy", "pair_entry", true)
	var events: Array = []
	if not buy.is_empty():
		events.append(buy)
	var sell := {}
	if int(buy.get("qty", 0)) == buy_qty:
		sell = _execute_leg(bot, submit, day, short_leg, short_qty, "short", "pair_entry", true)
		if not sell.is_empty():
			events.append(sell)
	# A rejected or partial leg leaves directional exposure. Unwind what actually
	# filled and retain any remainder for the next evaluation.
	if int(buy.get("qty", 0)) != buy_qty or int(sell.get("qty", 0)) != short_qty:
		events.append_array(close_all(bot, exchange, submit, day, "pair_unwind"))
		bot["pairClosing"] = SmaQuantBotLegs.units(bot) > 0
		bot["lastError"] = "bots.pairClosing" if bot["pairClosing"] else "bots.pairUnavailable"
	elif is_finite(before):
		var after_nav := exchange.equity()
		if after_nav > 0.0:
			var after := SmaHedgeOps.personal_dollar_beta(exchange.state, catalog) / after_nav
			sell["betaReduction"] = absf(before) - absf(after)
	return events


## Run the daily signals through the game's normal order checks. Only the
## actual execution returned by the exchange changes bot positions.
static func run_step(store: Dictionary, exchange: SmaExchange, day: int,
		target_bot_id: int = -1, force_same_day: bool = false, submit: Callable = Callable(),
		allow_intraday_stop: bool = true) -> Dictionary:
	var normalized := normalize_store(store)
	var events: Array = []
	if exchange == null:
		return {"store": normalized, "events": events}
	var execute := submit
	if not execute.is_valid():
		execute = func(params: Dictionary) -> Dictionary:
			params["excludeSelf"] = true
			return exchange.submit_order(params)
	events.append_array(reconcile_positions(normalized, exchange, execute if allow_intraday_stop else Callable()))
	var companies: Dictionary = exchange.state["companies"]
	for bot: Dictionary in normalized["bots"]:
		if target_bot_id > 0 and int(bot["id"]) != target_bot_id:
			continue
		if bool(bot["paused"]) or (not force_same_day and int(bot["lastSignalDay"]) == day):
			continue
		if exchange.is_trading_halted(String(bot["ticker"])) or (
				bot["strategy"] == "pairs_spread" and exchange.is_trading_halted(String(bot["pairTicker"]))):
			bot["lastError"] = "order.halted"
			continue
		bot["lastSignalDay"] = day
		if bot["strategy"] == "pairs_spread":
			events.append_array(_pair_step(bot, exchange, execute, day))
			continue
		var ticker := String(bot["ticker"])
		var company: Dictionary = companies.get(ticker, {})
		if company.is_empty():
			continue
		var closes: Array[float] = []
		for bar in company["series"]["daily"]:
			closes.append(float(bar.get("c", 0.0)))
		var direction := String(bot["direction"])
		var price := float(company["last"])
		var held_short := int(bot["shortQty"])
		if held_short > 0 or (int(bot["holdingQty"]) <= 0 and direction != "long"):
			var short_signal := evaluate_signal(String(bot["strategy"]), closes, price,
				0 if held_short > 0 else 1, 0.0, float(bot["stopLossPct"]), bot["params"], company["series"]["daily"])
			var reason := String(short_signal["reason"])
			var short_event: Dictionary = {}
			if held_short > 0:
				var stopped := price >= float(bot["shortEntryPrice"]) * (1.0 + float(bot["stopLossPct"]) / 100.0)
				if stopped or short_signal["signal"] == "buy":
					short_event = _close_leg(bot, exchange, execute, day, SmaQuantBotLegs.SHORT,
						"stop_loss" if stopped else reason)
				else:
					bot["lastAction"] = "hold"
					bot["lastError"] = ""
			elif short_signal["signal"] == "sell":
				var budget := minf(float(bot["budget"]), exchange.available_cash())
				var qty := SmaQuantBotLegs.quantity_for_budget(exchange, ticker, true, budget)
				if qty > 0:
					short_event = _execute_leg(bot, execute, day, SmaQuantBotLegs.SHORT, qty, "short", reason, true)
				else:
					bot["lastError"] = "bots.noAffordableLiquidity"
			elif direction == "short":
				bot["lastAction"] = "hold"
				bot["lastError"] = ""
			if not short_event.is_empty():
				events.append(short_event)
			if held_short > 0 or direction == "short" or short_signal["signal"] == "sell":
				continue
		var eval := evaluate_signal(String(bot["strategy"]), closes, float(company["last"]),
			int(bot["holdingQty"]), float(bot["entryPrice"]), float(bot["stopLossPct"]),
			bot["params"], company["series"]["daily"])
		var signal_id := String(eval["signal"])
		var reason := String(eval["reason"])
		var event: Dictionary = {}
		if signal_id == "buy":
			var budget := minf(float(bot["budget"]), exchange.available_cash())
			var qty: int = company["book"].buy_quantity_for_budget(budget, exchange.fee_bps, "player")
			if qty > 0:
				event = _record_execution(bot, execute.call({
					"ticker": ticker, "side": "buy", "type": "market", "qty": qty, "botId": bot["id"], "botLevel":bot.get("level",1),
				}), day, signal_id, reason)
			else:
				bot["lastError"] = "bots.noAffordableLiquidity"
			if allow_intraday_stop and not event.is_empty():
				_arm_stop(bot, exchange, execute)
		elif signal_id in ["sell", "stop_loss"]:
			event = close_holding(bot, exchange, execute, day, signal_id, reason, allow_intraday_stop)
		else:
			bot["lastAction"] = "hold"
			bot["lastError"] = ""
		if not event.is_empty():
			events.append(event)
	return {"store": normalized, "events": events}


static func summary(store: Dictionary, companies: Dictionary) -> Dictionary:
	var norm := normalize_store(store)
	var bots: Array = norm["bots"]
	var active_count := 0
	var total_pnl := 0.0
	var total_trades := 0
	var total_wins := 0
	var enriched: Array = []
	for bot in bots:
		var tk := String(bot["ticker"])
		var last := float(companies.get(tk, {}).get("last", 0.0))
		var unreal := SmaQuantBotLegs.unrealized(bot, companies)
		var real_pnl := float(bot["realizedPnl"])
		var net := SmaFormat.round_to(real_pnl + unreal, 2)
		if not bool(bot["paused"]):
			active_count += 1
		total_pnl += net
		total_trades += int(bot["trades"])
		total_wins += int(bot["wins"])
		var row: Dictionary = bot.duplicate(true)
		row["lastPrice"] = last
		row["unrealizedPnl"] = unreal
		row["totalPnl"] = net
		row["winRatePct"] = SmaFormat.round_to(float(bot["wins"]) / float(bot["trades"]) * 100.0, 1) if int(bot["trades"]) > 0 else 0.0
		enriched.append(row)
	return {
		"bots": enriched,
		"count": bots.size(),
		"activeCount": active_count,
		"totalPnl": SmaFormat.round_to(total_pnl, 2),
		"totalTrades": total_trades,
		"winRatePct": SmaFormat.round_to(float(total_wins) / float(total_trades) * 100.0, 1) if total_trades > 0 else 0.0,
	}
