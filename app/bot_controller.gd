## Coordinates career bot execution, persistence and order notifications.
class_name SmaBotController
extends RefCounted


static func stored(host: Node) -> Dictionary:
	var stored: Variant = host.academy.get("milestones", {}).get("quantBots", {})
	return stored if stored is Dictionary else {}


static func store_for(host: Node) -> Dictionary:
	return SmaQuantBots.normalize_store(stored(host))


static func save_store(host: Node, store: Dictionary) -> void:
	var milestones: Dictionary = host.academy.get("milestones", {})
	milestones["quantBots"] = store
	host.academy["milestones"] = milestones


static func reconcile(host: Node) -> void:
	var exchange: SmaExchange = host.exchange
	if exchange != null and not stored(host).is_empty():
		var store := store_for(host)
		var submit: Callable = host._execute_stock_order.bind(true) if host.academy_is_tool_unlocked("order.stop") else Callable()
		SmaQuantBots.reconcile_positions(store, exchange, submit)
		save_store(host, store)


static func manual_available_shares(host: Node, ticker: String) -> int:
	var exchange: SmaExchange = host.exchange
	if exchange == null:
		return 0
	var symbol := ticker.to_upper()
	return maxi(0, exchange.available_shares(symbol, true)
		- SmaQuantBots.assigned_shares(stored(host), symbol))


static func manual_available_short_shares(host: Node, ticker: String) -> int:
	var exchange: SmaExchange = host.exchange
	if exchange == null:
		return 0
	var symbol := ticker.to_upper()
	return maxi(0, exchange.available_short_shares(symbol, true)
		- SmaQuantBots.assigned_shares(stored(host), symbol, true))


static func summary(host: Node) -> Dictionary:
	var exchange: SmaExchange = host.exchange
	var store := store_for(host)
	var companies: Dictionary = exchange.state.get("companies", {}) if exchange != null else {}
	var summary := SmaQuantBots.summary(store, companies)
	summary["maxSlots"] = int(host.office_perks().get("botSlots", 1))
	return summary


static func deploy(host: Node, ticker: String, strategy: String, budget: float,
		stop_loss_pct: float, params: Dictionary = {}, intraday_stop: bool = false,
		direction: String = "long", pair_ticker: String = "") -> Dictionary:
	var exchange: SmaExchange = host.exchange
	if not host.started or exchange == null:
		return {"ok": false, "error": "game.notStarted"}
	var symbol := ticker.strip_edges().to_upper()
	var companies: Dictionary = exchange.state["companies"]
	if not companies.has(symbol):
		host.toast_requested.emit(I18n.t("bots.errorTicker"))
		return {"ok": false, "error": "bots.errorTicker"}
	var pair := pair_ticker.strip_edges().to_upper()
	var is_pair := strategy == "pairs_spread"
	if is_pair and (pair == symbol or not companies.has(pair) or bool(companies[pair].get("isEtf", false))
			or bool(companies[symbol].get("isEtf", false))):
		host.toast_requested.emit(I18n.t("bots.errorPair"))
		return {"ok": false, "error": "bots.errorPair"}
	if (is_pair or direction in ["short", "both"]) and not host.academy_is_tool_unlocked("trade.short"):
		return host._tool_lock_error("order.shortLocked")
	intraday_stop = intraday_stop and not is_pair and direction != "short"
	var store := store_for(host)
	var max_slots := int(host.office_perks().get("botSlots", 1))
	if intraday_stop and not host.academy_is_tool_unlocked("order.stop"):
		return host._tool_lock_error("order.stopLocked")
	var res := SmaQuantBots.deploy(store, ticker, strategy, budget, stop_loss_pct,
		max_slots, int(exchange.state["dayIndex"]), params, intraday_stop, direction, pair)
	if not bool(res.get("ok", false)):
		host.last_error = String(res.get("error", "bots.errorSlots"))
		host.order_rejected.emit(host.last_error)
		return res
	save_store(host, res["store"])
	host.save_game(false)
	var applied: Dictionary = res["bot"]["params"]
	var strategy_key := String(SmaQuant.strategy(String(applied["sourceStrategy"]))["nameKey"]) \
		if not applied.is_empty() else "bots.strategy.%s" % String(res["bot"]["strategy"])
	host.toast_requested.emit(I18n.t("bots.deployedToast", {
		"ticker": String(res["bot"]["ticker"]),
		"strategy": I18n.t(strategy_key),
	}))
	host.state_changed.emit("quant_bots")
	return res


static func toggle(host: Node, bot_id: int) -> bool:
	if not host.started:
		return false
	var store := store_for(host)
	var bots: Array = store["bots"]
	for i in bots.size():
		if int(bots[i]["id"]) == bot_id:
			bots[i]["paused"] = not bool(bots[i]["paused"])
			store["bots"] = bots
			save_store(host, store)
			host.save_game(false)
			host.state_changed.emit("quant_bots")
			return true
	return false


static func remove(host: Node, bot_id: int, liquidate: bool = true) -> bool:
	var exchange: SmaExchange = host.exchange
	if not host.started or exchange == null:
		return false
	var store := store_for(host)
	SmaQuantBots.reconcile_positions(store, exchange)
	var bots: Array = store["bots"]
	for index in bots.size():
		var bot: Dictionary = bots[index]
		if int(bot["id"]) != bot_id:
			continue
		var fill_start := exchange.last_player_fills.size()
		if liquidate and SmaQuantBotLegs.units(bot) > 0:
			bot["paused"] = true
			SmaQuantBots.close_all(bot, exchange, host._execute_stock_order.bind(true),
				int(exchange.state["dayIndex"]), "retired", host.academy_is_tool_unlocked("order.stop"))
		else:
			SmaQuantBots.cancel_stop(bot, exchange)
		var remaining := SmaQuantBotLegs.units(bot)
		var removed := not liquidate or remaining == 0
		if removed:
			bots.remove_at(index)
		else:
			host.toast_requested.emit(I18n.t("bots.closePending", {"qty": remaining}))
		save_store(host, store)
		host._finish_stock_orders(fill_start, "quant_bots", true)
		return removed
	return false


static func step(host: Node, target_bot_id: int = -1, force_same_day: bool = false) -> Array:
	var exchange: SmaExchange = host.exchange
	if not host.started or exchange == null:
		return []
	var store := store_for(host)
	if (store["bots"] as Array).is_empty():
		return []
	var fill_start := exchange.last_player_fills.size()
	var result := SmaQuantBots.run_step(store, exchange, int(exchange.state["dayIndex"]),
		target_bot_id, force_same_day, host._execute_stock_order.bind(true), host.academy_is_tool_unlocked("order.stop"))
	save_store(host, result["store"])
	var evts: Array = result["events"]
	for ev in evts:
		if ev.has("betaReduction"):
			host._record_practical_trade("beta_control_drill", ev)
		var act := String(ev.get("action", "buy"))
		if act in ["buy", "short"]:
			host.toast_requested.emit(I18n.t("bots.shortToast" if act == "short" else "bots.buyToast", {
				"ticker": String(ev["ticker"]),
				"qty": int(ev["qty"]),
				"price": SmaFormat.money(float(ev["price"])),
			}))
		else:
			host.toast_requested.emit(I18n.t("bots.coverToast" if act == "cover" else "bots.sellToast", {
				"ticker": String(ev["ticker"]),
				"qty": int(ev["qty"]),
				"pnl": SmaFormat.signed_money(float(ev["pnl"])),
			}))
	if not evts.is_empty() or target_bot_id > 0:
		host._finish_stock_orders(fill_start, "quant_bots", true)
	return evts


static func disable_cancelled_stop(host: Node, order_id: String) -> void:
	var store := store_for(host)
	for bot: Dictionary in store["bots"]:
		if String(bot["stopOrderId"]) == order_id:
			bot["intradayStop"] = false
			bot["stopOrderId"] = ""
			break
	save_store(host, store)
