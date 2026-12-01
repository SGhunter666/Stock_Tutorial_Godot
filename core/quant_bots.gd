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
]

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


static func normalize_store(saved: Variant) -> Dictionary:
	var store := {"nextId": 1, "bots": [], "ownershipVersion": 1}
	if typeof(saved) != TYPE_DICTIONARY:
		return store
	store["nextId"] = maxi(1, int(saved.get("nextId", 1)))
	var raw_bots: Variant = saved.get("bots", [])
	var legacy: bool = saved.get("ownershipVersion", 0) != 1
	var clean: Array = []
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
			clean.append({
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
			})
	store["bots"] = clean
	return store


static func deploy(store: Dictionary, ticker: String, strategy: String, budget: float,
		stop_loss_pct: float, max_slots: int, day: int, params: Dictionary = {},
		intraday_stop: bool = false) -> Dictionary:
	var norm := normalize_store(store)
	var bots: Array = norm["bots"]
	if bots.size() >= maxi(1, max_slots):
		return {"ok": false, "error": "bots.errorSlots", "store": norm}
	var tk := ticker.strip_edges().to_upper()
	if tk == "":
		return {"ok": false, "error": "bots.errorTicker", "store": norm}
	var strat := strategy if strategy_ids().has(strategy) else "ma_cross"
	var bot_id := int(norm["nextId"])
	norm["nextId"] = bot_id + 1
	var bot := {
		"id": bot_id,
		"ticker": tk,
		"strategy": strat,
		"params": _normalize_params(strat, params),
		"intradayStop": intraday_stop,
		"stopOrderId": "",
		"budget": clampf(budget, 1000.0, 250000.0),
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
	var logs: Array = bot.get("logs", [])
	logs.append(entry)
	if logs.size() > MAX_LOGS_PER_BOT:
		logs = logs.slice(logs.size() - MAX_LOGS_PER_BOT, logs.size())
	bot["logs"] = logs


## The account is the source of truth after splits, assignments and forced sales.
static func reconcile_positions(store: Dictionary, exchange: SmaExchange,
		stop_submit: Callable = Callable()) -> void:
	var positions: Dictionary = exchange.state["account"]["positions"]
	var companies: Dictionary = exchange.state["companies"]
	var assigned := {}
	for bot: Dictionary in store["bots"]:
		var ticker := String(bot["ticker"])
		var stop_id := String(bot.get("stopOrderId", ""))
		var stop := exchange._find_order(stop_id) if not stop_id.is_empty() else {}
		var trigger: Dictionary = {}
		if not stop_id.is_empty() and not exchange.is_live_order(stop):
			if int(stop.get("botId", 0)) == int(bot["id"]) and String(stop.get("ticker", "")) == ticker:
				if int(stop.get("filledQty", 0)) > 0 and int(bot["holdingQty"]) > 0:
					_record_execution(bot, {"order": stop}, int(exchange.state["dayIndex"]),
						"stop_loss", "stop_loss")
					trigger = stop.get("triggeredAt", {})
			bot["stopOrderId"] = ""
		var factor := float(companies.get(ticker, {}).get("splitFactor", 1.0))
		var ratio := factor / float(bot["splitFactor"])
		bot["splitFactor"] = factor
		var held := int(roundf(float(bot["holdingQty"]) * ratio))
		var available := maxi(0, int(positions.get(ticker, {}).get("qty", 0))
			- int(assigned.get(ticker, 0)))
		var remaining := mini(held, available)
		bot["holdingQty"] = remaining
		bot["entryPrice"] = float(bot["entryPrice"]) / ratio if remaining > 0 else 0.0
		bot["entryFees"] = SmaFormat.round_to(float(bot["entryFees"]) * remaining / held, 2) \
			if held > 0 else 0.0
		if remaining != held:
			bot["lastError"] = "bots.positionAdjusted"
		assigned[ticker] = int(assigned.get(ticker, 0)) + remaining

		if exchange.is_live_order(stop) and (remaining == 0 or int(stop["remaining"]) != remaining):
			cancel_stop(bot, exchange)
		if stop_submit.is_valid():
			_arm_stop(bot, exchange, stop_submit, trigger)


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
		"botId": bot["id"], "excludeSelf": true,
	})
	if result.get("ok", false):
		var order: Dictionary = result["order"]
		bot["stopOrderId"] = order["id"]
		if not trigger.is_empty():
			order["triggeredAt"] = trigger.duplicate()
	else:
		bot["lastError"] = "error.%s" % String(result.get("error", "order.invalid"))


static func assigned_shares(store: Dictionary, ticker: String) -> int:
	var total := 0
	for bot: Dictionary in store.get("bots", []):
		if bot["ticker"] == ticker:
			total += int(bot["holdingQty"])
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
		"ticker": ticker, "side": "sell", "type": "market", "qty": qty, "botId": bot["id"],
	}), day, signal_id, reason)
	if protect_remaining:
		_arm_stop(bot, exchange, submit)
	return event


static func _record_execution(bot: Dictionary, result: Dictionary, day: int,
		action: String, reason: String) -> Dictionary:
	var order: Dictionary = result.get("order", {})
	var qty := int(order.get("filledQty", 0))
	if action != "buy":
		qty = mini(qty, int(bot["holdingQty"]))
	if qty <= 0:
		bot["lastError"] = "error.%s" % String(result.get("error", "order.noLiquidity"))
		return {}
	var price := float(order["avgPrice"])
	var fee := float(order.get("fees", 0.0))
	var pnl := 0.0
	if action == "buy":
		bot["holdingQty"] = qty
		bot["entryPrice"] = price
		bot["entryFees"] = fee
		bot["migratedHolding"] = false
	else:
		var held := int(bot["holdingQty"])
		var entry_fees := SmaFormat.round_to(float(bot["entryFees"]) * qty / held, 2)
		pnl = SmaFormat.round_to((price - float(bot["entryPrice"])) * qty - entry_fees - fee, 2)
		bot["holdingQty"] = held - qty
		bot["entryFees"] = SmaFormat.round_to(float(bot["entryFees"]) - entry_fees, 2)
		if int(bot["holdingQty"]) == 0:
			bot["entryPrice"] = 0.0
		bot["trades"] = int(bot["trades"]) + 1
		bot["wins"] = int(bot["wins"]) + (1 if pnl > 0.0 else 0)
		bot["realizedPnl"] = SmaFormat.round_to(float(bot["realizedPnl"]) + pnl, 2)
	bot["lastError"] = ""
	bot["lastAction"] = action
	var event := {"botId": int(bot["id"]), "ticker": String(bot["ticker"]), "day": day,
		"action": action, "reason": reason, "price": price, "qty": qty, "fee": fee, "pnl": pnl}
	_append_log(bot, event)
	return event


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
	reconcile_positions(normalized, exchange, execute if allow_intraday_stop else Callable())
	var companies: Dictionary = exchange.state["companies"]
	for bot: Dictionary in normalized["bots"]:
		if target_bot_id > 0 and int(bot["id"]) != target_bot_id:
			continue
		if bool(bot["paused"]) or (not force_same_day and int(bot["lastSignalDay"]) == day):
			continue
		var ticker := String(bot["ticker"])
		var company: Dictionary = companies.get(ticker, {})
		if company.is_empty():
			continue
		var closes: Array[float] = []
		for bar in company["series"]["daily"]:
			closes.append(float(bar.get("c", 0.0)))
		var eval := evaluate_signal(String(bot["strategy"]), closes, float(company["last"]),
			int(bot["holdingQty"]), float(bot["entryPrice"]), float(bot["stopLossPct"]),
			bot["params"], company["series"]["daily"])
		bot["lastSignalDay"] = day
		var signal_id := String(eval["signal"])
		var reason := String(eval["reason"])
		var event: Dictionary = {}
		if signal_id == "buy":
			var budget := minf(float(bot["budget"]), exchange.available_cash())
			var qty: int = company["book"].buy_quantity_for_budget(budget, exchange.fee_bps, "player")
			if qty > 0:
				event = _record_execution(bot, execute.call({
					"ticker": ticker, "side": "buy", "type": "market", "qty": qty, "botId": bot["id"],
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
		var hold := int(bot["holdingQty"])
		var entry_px := float(bot["entryPrice"])
		var unreal := 0.0
		if hold > 0 and last > 0.0 and entry_px > 0.0:
			unreal = SmaFormat.round_to((last - entry_px) * hold - float(bot["entryFees"]), 2)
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
