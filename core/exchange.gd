## Deterministic fictional exchange: 50 companies, market-maker ladder, simulated
## traders, player ledger, margin and short selling. The class is UI-free and
## fully serializable; every action is a method that mutates `state`.
##
## Options, futures, bonds, FX, commodities, crypto, news, macro and ETFs live
## in separate modules; this file only wires their state and settlement hooks.
class_name SmaExchange
extends RefCounted

const START_CASH := 100000.0
const FEE_BPS := 1.0
const SESSION_SECONDS := 23400
const TRADER_TYPES := ["noise", "momentum", "value"]
const SAVE_VERSION := 1
const MARKET_TRADE_LIMIT := 800
const ACCOUNT_TRADE_LIMIT := 500
const HISTORY_LIMIT := 400
const HISTORY_DAYS := 120
const CAREER_SAVE_TARGET_BYTES := 2500000
## Enough for the seeded daily history and two full intraday streams per symbol.
const MAX_PACKED_SERIES_BYTES := 48 * 1024 * 1024
const BREAKOUT_SECONDS := 75
const BREAKOUT_EMA_RATIO := 1.012

var state: Dictionary = {}
## Commission in basis points; sandbox difficulty changes it.
var fee_bps := FEE_BPS
## Player fills accumulated since the last clear. Game slices the new entries
## after each player action and clears them; never serialized.
var last_player_fills: Array = []
## Tickers whose market-maker ladder must be refreshed.
var _dirty_liquidity: Dictionary = {}
## Tickers whose resting orders must be re-matched against the ladder.
var _resting_dirty: Dictionary = {}
## Fast-path flags so an empty book of conditional/pending orders costs nothing
## per simulated second.
var _has_conditional := false
var _has_pending := false
var _cached_day := -1
var _cached_date := ""
var _cached_clock_second := -1
var _cached_clock := ""
var _theme_day := -1
var _theme_seed := ""
var _hot_sectors: Array = []


func _init(seed_value: String = "sim-exchange-v1", cash: float = START_CASH,
		fee_bps_value: float = FEE_BPS, mutators: Dictionary = {}) -> void:
	fee_bps = fee_bps_value
	var catalog := SmaCompanyCatalog.load_companies()
	var companies := {}
	for ticker in catalog.keys():
		companies[ticker] = _create_company_state(catalog[ticker], seed_value)
	var etf_instruments := SmaEtfs.instruments()
	for ticker in etf_instruments.keys():
		companies[ticker] = _create_company_state(etf_instruments[ticker], seed_value)
	var sector_factors := {}
	for sector in SmaCompanyCatalog.sectors():
		sector_factors[sector] = 0.0
	var rng := SmaRng.new(seed_value)
	state = {
		"presetMutators":mutators.duplicate(),
		"seed": seed_value,
		"rngState": rng.get_state(),
		"dayIndex": 0,
		"second": 0,
		"nextOrderId": 1,
		"marketFactor": 0.0,
		"sectorFactors": sector_factors,
		"optionStyle": "european",
		"optionSettlements": [],
		"earlyAssignments": [],
		"etfTickers": SmaEtfs.tickers(),
		"companies": companies,
		"quotes": {},
		"orders": [],
		"trades": [],
		"news": [],
		"newsSeq": 1,
		"corporateActions": [],
		"catalystEffects": {},
		"rightsOfferings": [],
		"account": {
			"cash": cash,
			"initialCash": cash,
			"positions": {},
			"shorts": {},
			"realizedPnl": 0.0,
			"fees": 0.0,
			"trades": [],
			"dividends": [],
			"adjustments": [],
			"equityHistory": [{"day": 0, "equity": cash}],
			"replayHistory": [],
			"margin": SmaMargin.create_state(),
			"options": [],
			"optionTrades": [],
			"optionRealized": 0.0,
			"optionSeq": 0,
			"futures": [],
			"futuresTrades": [],
			"futuresSeq": 0,
			"futuresRealized": 0.0,
			"bonds": [],
			"fx": [],
			"commodities": [],
			"crypto": [],
		},
		"stats": {"tradeCount": 0, "volume": 0, "seconds": 0},
	}
	_refresh_session_drifts()
	for ticker in companies.keys():
		quote(ticker)
	record_equity_snapshot()


# ---------------------------------------------------------------------------
# Universe and quotes
# ---------------------------------------------------------------------------

func _create_company_state(company: Dictionary, seed_value: String) -> Dictionary:
	var ticker := String(company["ticker"])
	var price := float(company["price"])
	var mm_size := maxi(40, int(round(float(company["avgVolume"]) / 8000.0)))
	var book := SmaOrderBook.new(ticker)
	var half := maxf(0.01, price * float(company["spread"]) / 20000.0)
	book.set_market_maker(price - half, price + half, mm_size)
	var series := SmaMinuteSeries.create()
	series["daily"] = _seed_daily_history(company, seed_value)
	return {
		"company": company,
		"fairValue": price,
		"last": price,
		"prevClose": price,
		"open": price,
		"high": price,
		"low": price,
		"volume": 0,
		"trades": 0,
		"inventory": 0.0,
		"ema": price,
		"mmSize": mm_size,
		"book": book,
		"series": series,
		"splitFactor": 1.0,
		"capitalFactor": 1.0,
		"haltedUntilDay": null,
		"delisted": false,
		"isEtf": bool(company.get("isEtf", false)),
	}


## Charts and optimisers need history before the first simulated session, so
## every instrument starts with deterministic daily bars ending at its price,
## shaped by its real-world archetype, multi-day pullbacks, volume-price
## correlation, and actual historical quarterly earnings candles.
static func _seed_daily_history(company: Dictionary, seed_value: String) -> Array:
	var ticker := String(company.get("ticker", "SIMX"))
	var price := maxf(0.5, float(company.get("price", 100.0)))
	var base_vol := clampf(float(company.get("vol", 0.016)), 0.008, 0.055)
	var is_etf := bool(company.get("isEtf", false))
	var shape := String(company.get("klineShape", ""))
	if shape == "":
		var stg := String(company.get("stage", "mature"))
		if stg == "highGrowth":
			shape = "bull_trend"
		elif stg == "turnaround":
			shape = "turnaround_dip"
	var hist_earnings := {}
	if not is_etf and not SmaCompanyCatalog.get_company(ticker).is_empty():
		for q in [-3, -2]:
			var r_day := SmaFundamentals.report_day_for(ticker, q)
			if r_day >= -HISTORY_DAYS and r_day < 0:
				var ev := SmaEarnings.historical_event(ticker, q, seed_value)
				if not ev.is_empty():
					hist_earnings[r_day] = ev
	var rng := SmaRng.new("%s|%s|history" % [seed_value, ticker])
	var bars: Array = []
	var cursor_price := price * (0.9 + rng.next() * 0.2)
	var phase := rng.next() * TAU
	for index in HISTORY_DAYS:
		var hist_day := index - HISTORY_DAYS
		var t := float(index) / float(maxi(1, HISTORY_DAYS - 1))
		var pullback := sin(t * TAU * 4.2 + phase * 1.7) * base_vol * 0.28
		var bias := 0.0
		var wick_mult := 0.35
		match shape:
			"bull_parabolic":
				bias = 0.0018 + 0.0044 * t * t + pullback
				wick_mult = 0.44
			"bull_trend":
				bias = 0.0020 + pullback
				wick_mult = 0.38
			"steady_compounder":
				bias = 0.0013 + pullback * 0.65
				wick_mult = 0.30
			"cyclical_wave":
				bias = sin(t * TAU * 1.35 + phase) * base_vol * 0.45 + pullback * 0.5
				wick_mult = 0.40
			"turnaround_dip":
				bias = (-0.0036 if t < 0.68 else 0.0028) + pullback * 0.7
				wick_mult = 0.46
			"high_beta_swing":
				bias = sin(t * TAU * 2.1 + phase) * base_vol * 0.55 + pullback * 0.8
				wick_mult = 0.54
			_:
				bias = pullback * 0.6
		var drift := bias + rng.normal() * base_vol * 0.82
		var open_price := cursor_price * (1.0 + rng.normal() * base_vol * 0.14)
		var close_price := maxf(0.5, cursor_price * (1.0 + drift))
		var vol_base := float(company.get("avgVolume", 500000.0))
		var vol_mult := clampf(0.58 + rng.next() * 0.52
			+ absf(drift) / maxf(0.006, base_vol) * 0.55, 0.42, 3.0)
		if hist_earnings.has(hist_day):
			var ev: Dictionary = hist_earnings[hist_day]
			var impact := float(ev.get("pct", 0.0)) / 100.0
			var tmpl := String(ev.get("template", "earningsInline"))
			close_price = maxf(0.5, cursor_price * (1.0 + impact))
			if tmpl == "earningsBeat" and impact < 0.0:
				open_price = cursor_price * 1.015
			elif tmpl == "earningsMiss" and impact > 0.0:
				open_price = maxf(0.5, cursor_price * 0.985)
			else:
				open_price = maxf(0.5, cursor_price * (1.0 + impact * 0.78))
			vol_mult = clampf(2.15 + rng.next() * 0.75, 2.0, 3.4)
			wick_mult = 0.48
		var high := maxf(open_price, close_price) * (1.0 + absf(rng.normal()) * base_vol * wick_mult)
		var low := minf(open_price, close_price) * maxf(0.2, 1.0 - absf(rng.normal()) * base_vol * wick_mult)
		var bar_vol := maxi(10000, int(round(vol_base * vol_mult)))
		var day := SmaCalendar.iso_date(hist_day)
		bars.append({
			"d": day, "end": day,
			"o": open_price, "h": high, "l": low, "c": close_price,
			"v": bar_vol,
			"trades": 0, "finalized": true,
		})
		cursor_price = close_price
	var factor := price / maxf(0.01, cursor_price)
	for bar in bars:
		for key in ["o", "h", "l", "c"]:
			bar[key] = SmaFormat.round_to(float(bar[key]) * factor, 2)
	var last_bar: Dictionary = bars[bars.size() - 1]
	last_bar["c"] = price
	last_bar["h"] = maxf(float(last_bar["h"]), maxf(float(last_bar["o"]), price))
	last_bar["l"] = minf(float(last_bar["l"]), minf(float(last_bar["o"]), price))
	return bars


## Quotes are derived presentation data. They are computed on demand instead of
## every simulated second, which keeps a full-day fast-forward cheap.
func quote(ticker: String) -> Dictionary:
	var symbol := ticker.to_upper()
	var cs: Dictionary = state["companies"].get(symbol, {})
	if cs.is_empty():
		return {}
	var bid: Variant = cs["book"].best_bid()
	var ask: Variant = cs["book"].best_ask()
	var prev_close := float(cs["prevClose"])
	var change_pct := ((float(cs["last"]) - prev_close) / prev_close) * 100.0 if prev_close > 0.0 else 0.0
	var quote_data: Dictionary = state["quotes"].get(symbol, {})
	quote_data["ticker"] = symbol
	quote_data["last"] = SmaFormat.round_to(float(cs["last"]), 2)
	quote_data["bid"] = null if bid == null else SmaFormat.round_to(float(bid), 2)
	quote_data["ask"] = null if ask == null else SmaFormat.round_to(float(ask), 2)
	quote_data["open"] = SmaFormat.round_to(float(cs["open"]), 2)
	quote_data["high"] = SmaFormat.round_to(float(cs["high"]), 2)
	quote_data["low"] = SmaFormat.round_to(float(cs["low"]), 2)
	quote_data["volume"] = int(cs["volume"])
	quote_data["trades"] = int(cs["trades"])
	quote_data["changePct"] = SmaFormat.round_to(change_pct, 4)
	quote_data["fairValue"] = SmaFormat.round_to(float(cs["fairValue"]), 2)
	quote_data["spreadMult"] = SmaFormat.round_to(float(cs.get("liquidityStress", 1.0)), 2)
	quote_data["source"] = "SIMULATED"
	quote_data["halted"] = is_trading_halted(symbol)
	state["quotes"][symbol] = quote_data
	return quote_data


func liquidity_stress(cs: Dictionary) -> Dictionary:
	return SmaExchangeLiquidity.stress(state, cs)


func refresh_liquidity(ticker: String) -> void:
	SmaExchangeLiquidity.refresh(state, ticker)


func apply_market_catalyst(update: Dictionary) -> Dictionary:
	var day := int(state["dayIndex"])
	var second := int(state["second"])
	var primary := String(update["ticker"])
	var applied: Array = []
	var primary_pct := 0.0
	var effects: Dictionary = state["catalystEffects"]
	var reopening := bool(update.get("reopening", false))
	for move: Dictionary in update["moves"]:
		var ticker := String(move["ticker"])
		var cs: Dictionary = state["companies"].get(ticker, {})
		if cs.is_empty() or is_trading_halted(ticker):
			continue
		var previous := maxf(0.01, float(cs["last"]))
		var next := previous * (1.0 + float(move["pct"]) / 100.0)
		if move.has("target"):
			next = float(move["target"]) * float(move.get("splitFactor", 1.0)) / float(cs["splitFactor"])
		next = maxf(0.01, SmaFormat.round_to(next, 4))
		var change := (next / previous - 1.0) * 100.0
		cs["last"] = next
		cs["fairValue"] = next
		var series: Dictionary = cs["series"]
		var first_auction_print: bool = reopening and series.get("current") == null and series["intraday"].is_empty()
		if second == 0 or first_auction_print:
			cs["open"] = next
			cs["high"] = next
			cs["low"] = next
		else:
			cs["high"] = maxf(float(cs["high"]), next)
			cs["low"] = minf(float(cs["low"]), next)
		if reopening:
			SmaMinuteSeries.apply_auction_price(series, _date_text(), second, next)
		else:
			SmaMinuteSeries.apply_quote(series, _date_text(), second, next, previous)
			effects[ticker] = move
		refresh_liquidity(ticker)
		_resting_dirty[ticker] = true
		applied.append({"ticker": ticker, "pct": SmaFormat.round_to(change, 2)})
		if ticker == primary:
			primary_pct = change
	var story := {"id": int(state["newsSeq"]), "kind": "catalyst", "ticker": primary,
		"day": day, "template": update["headline"], "pct": SmaFormat.round_to(primary_pct, 2),
		"offer": float(update.get("offer", 0.0)), "moves": applied, "settled": bool(update.get("settled", false))}
	state["newsSeq"] += 1
	state["news"].append(story)
	if state["news"].size() > 160:
		state["news"].pop_front()
	state.get_or_add("newsToday", []).append(story)
	return story


static func _is_block_trade(trade: Dictionary, company_data: Dictionary) -> bool:
	var quantity := int(trade.get("qty", 0))
	var limit := maxf(300.0, float(company_data.get("avgVolume", 1000000.0)) * 0.0005)
	return quantity >= limit or quantity * float(trade.get("price", 0.0)) >= 50000.0


func _record_trade(ticker: String, price: float, qty: int, meta: Dictionary = {}) -> void:
	var cs: Dictionary = state["companies"][ticker]
	cs["last"] = SmaFormat.round_to(price, 4)
	if state.get("openingPreview", false) and not cs.get("isEtf", false) and float(cs["last"]) > float(cs["high"]):
		cs["breakoutSecond"] = int(state["second"])
	cs["high"] = maxf(float(cs["high"]), float(cs["last"]))
	cs["low"] = minf(float(cs["low"]), float(cs["last"]))
	cs["volume"] = int(cs["volume"]) + qty
	cs["trades"] = int(cs["trades"]) + 1
	cs["ema"] = float(cs["ema"]) * 0.98 + float(cs["last"]) * 0.02
	var date := _date_text()
	var second := int(state["second"])
	SmaMinuteSeries.apply_trade(cs["series"], {
		"date": date, "second": second, "price": cs["last"], "qty": qty,
	})
	var trade := {
		"ticker": ticker, "price": cs["last"], "qty": qty,
		"day": int(state["dayIndex"]), "second": second,
		"date": date, "time": _clock_text(),
	}
	trade.merge(meta, true)
	trade["isBlock"] = _is_block_trade(trade, cs["company"])
	state["trades"].append(trade)
	if state["trades"].size() > MARKET_TRADE_LIMIT + 200:
		state["trades"] = state["trades"].slice(state["trades"].size() - MARKET_TRADE_LIMIT)
	state["stats"]["tradeCount"] = int(state["stats"]["tradeCount"]) + 1
	state["stats"]["volume"] = float(state["stats"]["volume"]) + qty


# ---------------------------------------------------------------------------
# Order semantics
# ---------------------------------------------------------------------------

static func resolve_order_action(side: String, action: String = "") -> String:
	if ["openLong", "closeLong", "openShort", "closeShort"].has(action):
		return action
	if side == "short":
		return "openShort"
	if side == "cover":
		return "closeShort"
	if side == "sell":
		return "closeLong"
	if side == "buy":
		return "openLong"
	return ""


static func book_side_for_action(action: String) -> String:
	return "buy" if action == "openLong" or action == "closeShort" else "sell"


func action_for_order(order: Dictionary) -> String:
	return resolve_order_action(String(order.get("side", "")), String(order.get("action", "")))


func book_side_for_order(order: Dictionary) -> String:
	var explicit := String(order.get("bookSide", ""))
	if explicit == "buy" or explicit == "sell":
		return explicit
	return book_side_for_action(action_for_order(order))


func is_live_order(order: Dictionary) -> bool:
	if order.is_empty() or order.get("active", true) == false:
		return false
	return ["pending", "open", "partiallyFilled"].has(String(order.get("status", "")))


func is_trading_halted(ticker: String) -> bool:
	return is_company_halted(state["companies"].get(ticker.to_upper(), {}), int(state["dayIndex"]))


static func is_company_halted(cs: Dictionary, day: int) -> bool:
	if cs.is_empty() or bool(cs.get("delisted", false)):
		return true
	var halted_until: Variant = cs.get("haltedUntilDay", null)
	return halted_until != null and (day <= int(halted_until) or cs.has("haltReopenMultiplier"))


func schedule_trading_halt(ticker: String, expires_day: int, reopen_multiplier: float) -> void:
	var cs: Dictionary = state["companies"].get(ticker, {})
	if cs.is_empty() or bool(cs.get("delisted", false)):
		return
	cs["haltedUntilDay"] = expires_day
	cs["haltReopenMultiplier"] = reopen_multiplier


func reopen_trading(ticker: String, multiplier: float) -> Dictionary:
	var cs: Dictionary = state["companies"].get(ticker, {})
	if cs.is_empty():
		return {}
	cs["haltedUntilDay"] = null
	cs.erase("haltReopenMultiplier")
	if bool(cs.get("delisted", false)):
		return {}
	var price := maxf(0.01, SmaFormat.round_to(float(cs["last"]) * multiplier, 2))
	return apply_market_catalyst({
		"ticker": ticker, "headline": "haltReopen", "reopening": true, "settled": true,
		"offer": price, "moves": [{"ticker": ticker, "pct": 0.0, "target": price,
			"splitFactor": float(cs["splitFactor"])}],
	})


func settle_expired_halts() -> bool:
	var changed := false
	for ticker: String in state["companies"]:
		var cs: Dictionary = state["companies"][ticker]
		var until: Variant = cs.get("haltedUntilDay")
		if until == null or int(state["dayIndex"]) <= int(until):
			continue
		changed = true
		if cs.has("haltReopenMultiplier"):
			reopen_trading(ticker, float(cs["haltReopenMultiplier"]))
		else:
			cs["haltedUntilDay"] = null
	return changed


func _reserved_quantity(ticker: String, action: String, exclude_bot_orders: bool = false) -> int:
	var groups := {}
	for order in state["orders"]:
		if String(order.get("owner", "")) != "player" or String(order.get("ticker", "")) != ticker:
			continue
		if exclude_bot_orders and int(order.get("botId", 0)) > 0:
			continue
		if action_for_order(order) != action or not is_live_order(order):
			continue
		var remaining := int(order.get("qty", 0)) - int(order.get("filledQty", 0))
		if remaining <= 0:
			continue
		var key := String(order.get("ocoGroup", ""))
		if key.is_empty():
			key = String(order.get("id", ""))
		groups[key] = maxi(int(groups.get(key, 0)), remaining)
	var total := 0
	for qty in groups.values():
		total += int(qty)
	return total


func available_shares(ticker: String, exclude_bot_orders: bool = false) -> int:
	var held := int(state["account"]["positions"].get(ticker, {}).get("qty", 0))
	return maxi(0, held - _reserved_quantity(ticker, "closeLong", exclude_bot_orders))


func available_short_shares(ticker: String, exclude_bot_orders: bool = false) -> int:
	var held := int(state["account"]["shorts"].get(ticker, {}).get("qty", 0))
	return maxi(0, held - _reserved_quantity(ticker, "closeShort", exclude_bot_orders))


func player_executable_price(ticker: String, book_side: String) -> Variant:
	var cs: Dictionary = state["companies"].get(ticker.to_upper(), {})
	if cs.is_empty():
		return null
	var book: SmaOrderBook = cs["book"]
	return book.best_ask("player") if book_side == "buy" else book.best_bid("player")


func _order_reserve_price(order: Dictionary) -> float:
	var ticker := String(order.get("ticker", ""))
	var quote_data := quote(ticker)
	var order_type := String(order.get("type", "market"))
	if order_type == "limit":
		return float(order.get("limitPrice", 0.0))
	if order_type == "stopLimit" and _cash_only():
		return float(order.stopLimitPrice)
	if order_type == "stop" or order_type == "stopLimit":
		return float(order.get("stopPrice", 0.0))
	if order_type == "trailing":
		return float(quote_data.get("last", 0.0))
	var ask: Variant = player_executable_price(ticker, "buy")
	return float(ask if ask != null else order.get("refPrice", 0.0))


func available_cash(exclude_order_id: String = "") -> float:
	var groups := {}
	for order in state["orders"]:
		if String(order.get("owner", "")) != "player" or action_for_order(order) != "openLong":
			continue
		if exclude_order_id != "" and String(order.get("id", "")) == exclude_order_id:
			continue
		if not is_live_order(order):
			continue
		var remaining := int(order.get("qty", 0)) - int(order.get("filledQty", 0))
		if remaining <= 0:
			continue
		var price := _order_reserve_price(order)
		var value := remaining * price + _execution_fee(remaining * price, "stock")
		var key := String(order.get("ocoGroup", ""))
		if key.is_empty():
			key = String(order.get("id", ""))
		groups[key] = maxf(float(groups.get(key, 0.0)), value)
	var reserved := 0.0
	for value in groups.values():
		reserved += float(value)
	return SmaFormat.round_to(float(state["account"]["cash"]) - reserved, 2)


# ---------------------------------------------------------------------------
# Order entry
# ---------------------------------------------------------------------------

func _cash_only() -> bool:
	return state.get("presetMutators",{}).get("forbidLeverage",false)


func _violates_cash_limit(action: String, gross: float, fee: float, exclude := "") -> bool:
	if not _cash_only(): return false
	if action == "openShort": return true
	return action == "openLong" and gross + fee > available_cash(exclude) - option_collateral() + 0.000001


func submit_order(params: Dictionary) -> Dictionary:
	var symbol := String(params.get("ticker", "")).to_upper()
	var cs: Dictionary = state["companies"].get(symbol, {})
	var quantity := int(floor(float(params.get("qty", 0))))
	var side := String(params.get("side", ""))
	var order_action := resolve_order_action(side, String(params.get("action", "")))
	var order_side := side if side == "short" or side == "cover" else (
		"sell" if side == "sell" else ("buy" if side == "buy" else ""))
	var order_owner := String(params.get("owner", "player"))
	if cs.is_empty() or order_action.is_empty() or order_side.is_empty() or quantity <= 0:
		return {"ok": false, "error": "order.invalid"}
	if bool(cs.get("delisted", false)):
		return {"ok": false, "error": "order.delisted"}
	if is_trading_halted(symbol):
		return {"ok": false, "error": "order.halted"}
	if order_owner == "player" and not _has_valid_position_for_order(symbol, order_action):
		return {"ok": false, "error": "order.invalidPosition"}
	var order_type := String(params.get("type", "market"))
	if not ["limit", "stop", "stopLimit", "trailing"].has(order_type):
		order_type = "market"
	if order_type == "limit" and not _finite(params.get("limitPrice")):
		return {"ok": false, "error": "order.limit"}
	if (order_type == "stop" or order_type == "stopLimit") and not _finite(params.get("stopPrice")):
		return {"ok": false, "error": "order.stop"}
	if order_type == "stopLimit" and not _finite(params.get("stopLimitPrice")):
		return {"ok": false, "error": "order.stopLimit"}
	if order_type == "trailing":
		var trail := float(params.get("trailPct", 0.0))
		if not is_finite(trail) or trail <= 0.0 or trail >= 0.5:
			return {"ok": false, "error": "order.trail"}
	var book_side := book_side_for_action(order_action)
	var market_price: Variant = null
	var player_reference := 0.0
	if order_owner == "player":
		var executable: Variant = player_executable_price(symbol, book_side)
		if executable != null:
			player_reference = float(executable)
		if order_type == "market":
			market_price = executable
	elif order_type == "market":
		market_price = cs["book"].best_ask() if book_side == "buy" else cs["book"].best_bid()
	var reference_price := 0.0
	if order_type == "limit":
		reference_price = SmaFormat.round_to(float(params.get("limitPrice", 0.0)), 2)
	elif order_type == "stop" or order_type == "stopLimit":
		reference_price = SmaFormat.round_to(float(params.get("stopPrice", 0.0)), 2)
	elif order_type == "trailing":
		reference_price = SmaFormat.round_to(float(cs["last"]), 2)
	elif market_price != null:
		reference_price = float(market_price)
	if not is_finite(reference_price) or reference_price <= 0.0:
		return {"ok": false, "error": "order.noLiquidity"}
	if order_owner == "player":
		var fee := _execution_fee(quantity * reference_price, "stock")
		var cap := float(params.stopLimitPrice) if order_type == "stopLimit" else reference_price
		if _violates_cash_limit(order_action, quantity * cap, _execution_fee(quantity * cap, "stock")):
			return {"ok": false, "error": "order.err.zeroLeverage"}
		if order_action == "openLong":
			if int(state["account"]["shorts"].get(symbol, {}).get("qty", 0)) > 0:
				return {"ok": false, "error": "order.shortPosition"}
			if not SmaMargin.can_open_position(state, order_action,
					quantity * reference_price, fee):
				return {"ok": false, "error": "order.insufficientMargin"}
		elif order_action == "openShort":
			if int(state["account"]["positions"].get(symbol, {}).get("qty", 0)) > 0:
				return {"ok": false, "error": "order.longPosition"}
			if not SmaMargin.can_open_position(state, order_action,
					quantity * reference_price, fee):
				return {"ok": false, "error": "order.insufficientMargin"}
		elif order_action == "closeLong":
			if not bool(params.get("skipAvailability", false)):
				if quantity > available_shares(symbol):
					return {"ok": false, "error": "order.insufficientShares"}
		elif order_action == "closeShort":
			if int(state["account"]["shorts"].get(symbol, {}).get("qty", 0)) <= 0:
				return {"ok": false, "error": "order.noShortPosition"}
			if not bool(params.get("skipAvailability", false)):
				if quantity > available_short_shares(symbol):
					return {"ok": false, "error": "order.insufficientShortShares"}
	var order := {
		"id": "O%d" % int(state["nextOrderId"]),
		"ticker": symbol,
		"side": order_side,
		"action": order_action,
		"bookSide": book_side,
		"type": order_type,
		"qty": quantity,
		"limitPrice": reference_price if order_type == "limit" else null,
		"stopPrice": reference_price if order_type == "stop" or order_type == "stopLimit" else null,
		"stopLimitPrice": SmaFormat.round_to(float(params.get("stopLimitPrice", 0.0)), 2)
			if order_type == "stopLimit" else null,
		"trailPct": float(params.get("trailPct", 0.0)) if order_type == "trailing" else null,
		"trailBest": reference_price if order_type == "trailing" else null,
		"refPrice": player_reference,
		"ocoGroup": String(params.get("ocoGroup", "")),
		"filledQty": 0,
		"avgPrice": 0.0,
		"remaining": quantity,
		"status": "open",
		"active": true,
		"owner": order_owner,
		"createdAt": {"day": int(state["dayIndex"]), "second": int(state["second"])},
		"expiresAt": null if order_owner == "player" else int(state["second"]) + 300,
		"fills": [],
		"reason": "",
	}
	if order_type == "trailing":
		order["stopPrice"] = SmaFormat.round_to(
			reference_price * (1.0 - float(order["trailPct"])) if book_side == "sell"
			else reference_price * (1.0 + float(order["trailPct"])), 2)
	if params.get("tiltedEntry", false) == true:
		order["tiltedEntry"] = true
	if int(params.get("botId", 0)) > 0:
		order["botId"] = int(params["botId"])
		order["botLevel"] = clampi(params.get("botLevel",1),1,3)
	state["nextOrderId"] = int(state["nextOrderId"]) + 1
	state["orders"].append(order)
	if bool(params.get("pending", false)):
		order["status"] = "pending"
		_has_pending = true
		return {"ok": true, "order": order}
	if ["stop", "stopLimit", "trailing"].has(order_type):
		_has_conditional = true
		return {"ok": true, "order": order}
	var match_input := {
		"id": String(order["id"]),
		"side": book_side,
		"owner": order_owner,
		"type": order_type,
		"limitPrice": order["limitPrice"],
		"remaining": quantity,
	}
	if bool(params.get("excludeSelf", false)):
		match_input["excludeOwner"] = order_owner
	_match_exchange_order(order, match_input, true)
	return {"ok": true, "order": order}


func order_price_editable(order: Dictionary) -> bool:
	return is_live_order(order) and order.get("owner") == "player" \
		and order.get("status") != "pending" and order.get("type") in ["limit", "stop"] \
		and (order.get("type") != "stop" or not order.has("triggeredAt")) \
		and int(order.get("botId", 0)) == 0 \
		and not is_trading_halted(String(order.get("ticker", "")))


func modify_order_price(order_id: String, new_price: float) -> Dictionary:
	var order := _find_order(order_id)
	if not order_price_editable(order):
		return {"ok": false, "error": "order.notEditable"}
	var limit_order: bool = order["type"] == "limit"
	var price := SmaFormat.round_to(new_price, 2)
	if not is_finite(price) or price <= 0.0:
		return {"ok": false, "error": "order.limit" if limit_order else "order.stop"}
	var action := action_for_order(order)
	var group := String(order.get("ocoGroup", ""))
	if group != "":
		for sibling: Dictionary in state["orders"]:
			if sibling != order and sibling.get("ocoGroup") == group and is_live_order(sibling):
				var target := price if limit_order else float(sibling["limitPrice"])
				var stop := float(sibling["stopPrice"]) if limit_order else price
				if not valid_oco_prices(action, target, stop):
					return {"ok": false, "error": "order.oco"}
	var remaining := int(order["remaining"])
	if action in ["openLong", "openShort"]:
		var gross := remaining * price
		var fee := _execution_fee(gross, "stock")
		if _violates_cash_limit(action,gross,fee,order_id):
			return {"ok":false,"error":"order.err.zeroLeverage"}
		if not SmaMargin.can_open_position(state, action, gross, fee, order_id):
			return {"ok": false, "error": "order.insufficientMargin"}
	if limit_order:
		var ticker: String = order["ticker"]
		var book: SmaOrderBook = state["companies"][ticker]["book"]
		var side := book_side_for_order(order)
		order["limitPrice"] = price
		book.reprice_resting(order_id, price, remaining)
		_resting_dirty[ticker] = true
		var executable: Variant = player_executable_price(ticker, side)
		if executable != null and (price >= float(executable) if side == "buy" else price <= float(executable)):
			book.remove_order(order_id)
			_match_exchange_order(order, {
				"id": order_id, "owner": "player", "side": side, "type": "limit",
				"limitPrice": price, "remaining": remaining,
			}, true)
	else:
		order["stopPrice"] = price
	return {"ok": true, "order": order}


func cancel_order(order_id: String, order_owner: String = "player") -> Dictionary:
	var order: Dictionary = {}
	for candidate in state["orders"]:
		if String(candidate.get("id", "")) == order_id and String(candidate.get("owner", "")) == order_owner:
			order = candidate
			break
	if order.is_empty():
		return {"ok": false, "error": "order.notFound"}
	if not ["pending", "open", "partiallyFilled"].has(String(order["status"])):
		return {"ok": false, "error": "order.notOpen"}
	state["companies"][order["ticker"]]["book"].remove_order(order_id)
	order["status"] = "cancelled"
	order["reason"] = "order.cancelled"
	order["active"] = false
	_cancel_oco_siblings(order)
	return {"ok": true, "order": order}


func _cancel_oco_siblings(order: Dictionary) -> void:
	var group := String(order.get("ocoGroup", ""))
	if group.is_empty():
		return
	for sibling in state["orders"]:
		if sibling == order or String(sibling.get("ocoGroup", "")) != group:
			continue
		if not is_live_order(sibling):
			continue
		var cs: Dictionary = state["companies"].get(String(sibling["ticker"]), {})
		if not cs.is_empty():
			cs["book"].remove_order(String(sibling["id"]))
		sibling["status"] = "cancelled"
		sibling["reason"] = "ocoTriggered"
		sibling["active"] = false


static func valid_oco_prices(action: String, take_profit: float, stop: float) -> bool:
	if not is_finite(take_profit) or not is_finite(stop):
		return false
	var tp := SmaFormat.round_to(take_profit, 2)
	var sl := SmaFormat.round_to(stop, 2)
	return tp > 0.0 and sl > 0.0 and (
		(action == "closeLong" and sl < tp) or (action == "closeShort" and sl > tp))


func submit_oco(params: Dictionary) -> Dictionary:
	var symbol := String(params.get("ticker", "")).to_upper()
	var cs: Dictionary = state["companies"].get(symbol, {})
	var quantity := int(floor(float(params.get("qty", 0))))
	var action := String(params.get("action", "closeLong"))
	if cs.is_empty() or quantity <= 0:
		return {"ok": false, "error": "order.invalid"}
	var take_profit := float(params.get("takeProfitPrice", 0.0))
	var stop := float(params.get("stopPrice", 0.0))
	if not valid_oco_prices(action, take_profit, stop):
		return {"ok": false, "error": "order.oco"}
	var available := available_short_shares(symbol) if action == "closeShort" else available_shares(symbol)
	if quantity > available:
		return {"ok": false, "error": "order.insufficientShortShares"
			if action == "closeShort" else "order.insufficientShares"}
	var group := "OCO%d" % int(state["nextOrderId"])
	var first := submit_order({
		"ticker": symbol, "side": "cover" if action == "closeShort" else "sell",
		"action": action, "type": "limit", "qty": quantity,
		"limitPrice": take_profit, "ocoGroup": group, "excludeSelf": true,
	})
	if not bool(first["ok"]):
		return first
	if String(first["order"]["status"]) == "filled":
		return {"ok": true, "orders": [first["order"]], "ocoGroup": group}
	if not is_live_order(first["order"]):
		return {"ok": false, "error": "order.oco", "closedQty": int(first["order"]["filledQty"])}
	var second := submit_order({
		"ticker": symbol, "side": "cover" if action == "closeShort" else "sell",
		"action": action, "type": "stop", "qty": int(first["order"]["remaining"]),
		"stopPrice": stop, "ocoGroup": group, "skipAvailability": true,
	})
	if not bool(second["ok"]):
		cancel_order(String(first["order"]["id"]))
		second["closedQty"] = int(first["order"]["filledQty"])
		return second
	return {"ok": true, "orders": [first["order"], second["order"]], "ocoGroup": group}


# ---------------------------------------------------------------------------
# Matching and ledger
# ---------------------------------------------------------------------------

func _fill_rejection(order: Dictionary, qty: int, price: float) -> String:
	if order.get("owner") != "player":
		return ""
	var action := action_for_order(order)
	var ticker := String(order["ticker"])
	if not _has_valid_position_for_order(ticker, action):
		return "order.invalidPosition"
	match action:
		"openLong", "openShort":
			var fee := _execution_fee(qty * price, "stock")
			if _violates_cash_limit(action,qty * price,fee,String(order.id)):
				return "order.err.zeroLeverage"
			if not SmaMargin.can_open_position(state, action, qty * price, fee, String(order["id"])):
				return "insufficientMargin"
		"closeLong":
			if qty > int(state["account"]["positions"].get(ticker, {}).get("qty", 0)):
				return "insufficientShares"
		"closeShort":
			if qty > int(state["account"]["shorts"].get(ticker, {}).get("qty", 0)):
				return "insufficientShortShares"
	return ""


## Settle both sides before the book records any consumption of this level.
func _execute_book_fill(fill: Dictionary, order: Dictionary) -> int:
	var qty := int(fill["qty"])
	var price := float(fill["price"])
	var rejection := _fill_rejection(order, qty, price)
	if not rejection.is_empty():
		order["reason"] = rejection
		return SmaOrderBook.FillDecision.STOP
	var ticker := String(order["ticker"])
	var cs: Dictionary = state["companies"][ticker]
	var counterpart_id := String(fill["orderId"])
	var counterpart: Dictionary = {}
	if not counterpart_id.is_empty():
		counterpart = _find_order(counterpart_id)
		if not is_live_order(counterpart):
			cs["book"].remove_order(counterpart_id)
			return SmaOrderBook.FillDecision.SKIP
		rejection = _fill_rejection(counterpart, qty, price)
		if not rejection.is_empty():
			cancel_order(counterpart_id)
			counterpart["reason"] = rejection
			return SmaOrderBook.FillDecision.SKIP
	else:
		var inventory_delta := -qty if book_side_for_order(order) == "buy" else qty
		cs["inventory"] = float(cs["inventory"]) + inventory_delta
		_dirty_liquidity[ticker] = true
		_resting_dirty[ticker] = true
	var meta := {"orderId": order["id"], "owner": String(order.get("owner", "")),
		"aggressor": book_side_for_order(order)}
	if counterpart.get("owner") == "player" and meta["owner"] != "player":
		meta["passivePlayer"] = true
	_record_trade(ticker, price, qty, meta)
	_apply_order_fill(order, fill)
	if not counterpart.is_empty():
		_apply_order_fill(counterpart, fill)
	return SmaOrderBook.FillDecision.EXECUTE


func _match_exchange_order(order: Dictionary, input: Dictionary, rest: bool = false) -> void:
	var book: SmaOrderBook = state["companies"][order["ticker"]]["book"]
	book.match_order(input, _execute_book_fill.bind(order))
	_finish_matching(order, rest)


func _finish_matching(order: Dictionary, rest: bool = false, keep_resting: bool = false) -> void:
	var remaining := int(order.get("qty", 0)) - int(order.get("filledQty", 0))
	var blocked := ["insufficientCash", "insufficientShares", "insufficientMargin",
		"insufficientShortShares", "noShortPosition", "order.invalidPosition"].has(
			String(order.get("reason", "")))
	var can_rest := (rest or keep_resting) and String(order.get("type", "")) == "limit" and not blocked
	if remaining > 0 and can_rest:
		order["status"] = "partiallyFilled" if int(order.get("filledQty", 0)) > 0 else "open"
		order["remaining"] = remaining
		order["active"] = true
		if rest:
			state["companies"][order["ticker"]]["book"].add_resting({
				"id": String(order["id"]),
				"side": book_side_for_order(order),
				"price": float(order["limitPrice"]),
				"remaining": remaining,
				"owner": String(order.get("owner", "")),
				"action": String(order.get("action", "")),
			})
	elif remaining > 0:
		order["status"] = "partiallyFilled" if int(order.get("filledQty", 0)) > 0 else "cancelled"
		if String(order.get("reason", "")).is_empty():
			order["reason"] = "insufficientLiquidity"
		order["remaining"] = remaining
		order["active"] = false
		if keep_resting:
			state["companies"][order["ticker"]]["book"].remove_order(String(order["id"]))
	else:
		order["active"] = false
	if not String(order.get("ocoGroup", "")).is_empty():
		if ["filled", "cancelled", "rejected"].has(String(order.get("status", ""))):
			_cancel_oco_siblings(order)


func _apply_order_fill(order: Dictionary, fill: Dictionary) -> void:
	var qty := int(fill["qty"])
	if qty <= 0:
		return
	var price := float(fill["price"])
	var fee := 0.0
	if String(order.get("owner", "")) == "player":
		fee = _execution_fee(qty * price, "stock")
		if order.get("botLevel",1)>1:
			fee=SmaFormat.round_to(fee*(1.0-0.15*(order.botLevel-1)),2)
		if not _apply_account_fill(order, qty, price, fee):
			return
		order["fees"] = SmaFormat.round_to(float(order.get("fees", 0.0)) + fee, 2)
	var filled_before := int(order.get("filledQty", 0))
	if filled_before == 0 and order.get("owner") == "player":
		_cancel_opposite_openings(order)
	var filled_after := filled_before + qty
	order["filledQty"] = filled_after
	if filled_after > 0:
		order["avgPrice"] = SmaFormat.round_to(
			(float(order.get("avgPrice", 0.0)) * filled_before + qty * price) / filled_after, 4)
	else:
		order["avgPrice"] = 0.0
	order["fills"].append({"price": SmaFormat.round_to(price, 4), "qty": qty,
		"second": int(state["second"])})
	var remaining := int(order["qty"]) - filled_after
	order["remaining"] = remaining
	order["status"] = "filled" if remaining <= 0 else "partiallyFilled"
	if remaining <= 0:
		order["active"] = false
	# A resting take-profit can also fill as the incoming order's counterparty.
	# Its conditional sibling must protect only the shares still open.
	var group := String(order.get("ocoGroup", ""))
	if not group.is_empty() and order["type"] == "limit":
		if remaining <= 0:
			_cancel_oco_siblings(order)
		else:
			for sibling in state["orders"]:
				if sibling != order and sibling.get("ocoGroup", "") == group \
						and sibling["type"] == "stop" and is_live_order(sibling):
					sibling["qty"] = remaining
					sibling["remaining"] = remaining


func _cancel_opposite_openings(filled_order: Dictionary) -> void:
	var action := action_for_order(filled_order)
	if action not in ["openLong", "openShort"]:
		return
	var opposite := "openShort" if action == "openLong" else "openLong"
	var reason := "order.longPosition" if action == "openLong" else "order.shortPosition"
	for order in state["orders"]:
		if order["ticker"] != filled_order["ticker"] or order.get("owner") != "player":
			continue
		if action_for_order(order) == opposite and is_live_order(order):
			cancel_order(String(order["id"]))
			order["reason"] = reason


func _has_valid_position_for_order(ticker: String, action: String) -> bool:
	var is_short := action in ["openShort", "closeShort"]
	var holdings: Dictionary = state["account"]["shorts" if is_short else "positions"]
	return not holdings.has(ticker) or _valid_stock_position(holdings[ticker],
		"avgPrice" if is_short else "avgCost")


func _apply_account_fill(order: Dictionary, qty: int, price: float, fee: float) -> bool:
	var account: Dictionary = state["account"]
	var ticker := String(order["ticker"])
	var action := action_for_order(order)
	if not _has_valid_position_for_order(ticker, action):
		order["status"] = "rejected"
		order["reason"] = "order.invalidPosition"
		return false
	var gross := qty * price
	var realized := 0.0
	if action == "openLong":
		var position: Dictionary = account["positions"].get(ticker, {"qty": 0, "avgCost": 0.0})
		var next_qty := int(position["qty"]) + qty
		if next_qty > 0:
			position["avgCost"] = (float(position["avgCost"]) * int(position["qty"]) + gross) / next_qty
		else:
			position["avgCost"] = 0.0
		position["qty"] = next_qty
		account["positions"][ticker] = position
		account["cash"] = float(account["cash"]) - gross - fee
	elif action == "openShort":
		var short: Dictionary = account["shorts"].get(ticker,
			{"qty": 0, "avgPrice": 0.0, "openedDay": int(state["dayIndex"])})
		var next_qty := int(short["qty"]) + qty
		if next_qty > 0:
			short["avgPrice"] = (float(short["avgPrice"]) * int(short["qty"]) + gross) / next_qty
		else:
			short["avgPrice"] = 0.0
		short["qty"] = next_qty
		if not short.has("openedDay"):
			short["openedDay"] = int(state["dayIndex"])
		account["shorts"][ticker] = short
		account["cash"] = float(account["cash"]) + gross - fee
	elif action == "closeShort":
		var short: Dictionary = account["shorts"].get(ticker, {})
		if short.is_empty() or int(short.get("qty", 0)) < qty:
			order["status"] = "rejected"
			order["reason"] = "insufficientShortShares"
			return false
		realized = (float(short["avgPrice"]) - price) * qty
		account["cash"] = float(account["cash"]) - gross - fee
		account["realizedPnl"] = float(account["realizedPnl"]) + realized
		short["qty"] = int(short["qty"]) - qty
		if int(short["qty"]) <= 0:
			account["shorts"].erase(ticker)
	else:
		var position: Dictionary = account["positions"].get(ticker, {})
		if position.is_empty() or int(position.get("qty", 0)) < qty:
			order["status"] = "rejected"
			order["reason"] = "insufficientShares"
			return false
		realized = (price - float(position["avgCost"])) * qty
		account["cash"] = float(account["cash"]) + gross - fee
		account["realizedPnl"] = float(account["realizedPnl"]) + realized
		position["qty"] = int(position["qty"]) - qty
		if int(position["qty"]) <= 0:
			account["positions"].erase(ticker)
	account["fees"] = SmaFormat.round_to(float(account["fees"]) + fee, 2)
	var trade := {
		"ticker": ticker, "side": String(order.get("side", "")), "action": action,
		"qty": qty, "price": SmaFormat.round_to(price, 4), "fee": fee,
		"realized": SmaFormat.round_to(realized, 2), "orderId": String(order.get("id", "")),
		"day": int(state["dayIndex"]), "second": int(state["second"]),
		"date": _date_text(), "time": _clock_text(),
	}
	if order.has("botId"):
		trade["botId"] = order["botId"]
	if order.get("tiltedEntry", false) == true:
		trade["tiltedEntry"] = true
	var trigger := String(order.get("triggeredFrom", order["type"]))
	var triggered := order.get("triggeredAt") is Dictionary
	if triggered and trigger in ["stop", "stopLimit", "trailing"]:
		trade["exitTrigger"] = trigger
		trade["stopTriggered"] = true
	var reference := float(order.get("refPrice", 0.0))
	if triggered:
		reference = float(order["triggeredAt"].get("price", reference))
	if reference > 0.0 and (triggered or order["type"] == "market"):
		var direction := 1.0 if book_side_for_order(order) == "buy" else -1.0
		var slippage := SmaFormat.round_to(maxf(0.0, direction * (price - reference) * qty), 2)
		if slippage > 0.0:
			trade["slippage"] = slippage
	account["trades"].append(trade)
	if account["trades"].size() > ACCOUNT_TRADE_LIMIT:
		account["trades"] = account["trades"].slice(
			account["trades"].size() - ACCOUNT_TRADE_LIMIT)
	last_player_fills.append(trade.duplicate(true))
	return true


func _find_order(order_id: String) -> Dictionary:
	for order in state["orders"]:
		if String(order.get("id", "")) == order_id:
			return order
	return {}


# ---------------------------------------------------------------------------
# Conditional orders and resting liquidity
# ---------------------------------------------------------------------------

func _process_conditional_orders() -> void:
	if not _has_conditional:
		return
	var still_open := false
	for order in state["orders"]:
		if String(order.get("owner", "")) != "player":
			continue
		if not ["stop", "stopLimit", "trailing"].has(String(order.get("type", ""))):
			continue
		var oco_stop: bool = order["type"] == "stop" and not String(order.get("ocoGroup", "")).is_empty()
		var bot_stop: bool = order["type"] == "stop" and int(order.get("botId", 0)) > 0
		var protected_stop := oco_stop or bot_stop
		if not is_live_order(order) or (order["status"] != "open" and not protected_stop):
			continue
		still_open = true
		if is_trading_halted(String(order["ticker"])):
			continue
		var quote_data := quote(String(order["ticker"]))
		var cs: Dictionary = state["companies"].get(String(order["ticker"]), {})
		if quote_data.is_empty() or cs.is_empty():
			continue
		var last := float(quote_data.get("last", 0.0))
		if not is_finite(last) or last <= 0.0:
			continue
		var side := book_side_for_order(order)
		if String(order["type"]) == "trailing":
			var best := float(order.get("trailBest", last))
			order["trailBest"] = maxf(best, last) if side == "sell" else minf(best, last)
			order["stopPrice"] = SmaFormat.round_to(
				float(order["trailBest"]) * (1.0 - float(order["trailPct"])) if side == "sell"
				else float(order["trailBest"]) * (1.0 + float(order["trailPct"])), 2)
		var triggered := last >= float(order["stopPrice"]) if side == "buy" else last <= float(order["stopPrice"])
		var retry_stop: bool = protected_stop and order.has("triggeredAt")
		if not triggered and not retry_stop:
			continue
		if protected_stop:
			if not retry_stop:
				order["triggeredAt"] = {"day": int(state["dayIndex"]),
					"second": int(state["second"]), "price": SmaFormat.round_to(last, 2)}
				_cancel_oco_siblings(order)
			var market := {"id": order["id"], "side": side, "type": "market", "excludeOwner": "player",
				"remaining": int(order["qty"]) - int(order["filledQty"])}
			order["reason"] = ""
			_match_exchange_order(order, market)
			# A bot settles actual executions before placing protection for the residual lot.
			if int(order["remaining"]) > 0 and String(order["reason"]) == "insufficientLiquidity" \
					and (oco_stop or int(order["filledQty"]) == 0):
				order["active"] = true
				order["status"] = "partiallyFilled" if int(order["filledQty"]) > 0 else "open"
			continue
		order["triggeredAt"] = {"day": int(state["dayIndex"]),
			"second": int(state["second"]), "price": SmaFormat.round_to(last, 2)}
		if String(order["type"]) == "stopLimit":
			order["triggeredFrom"] = "stopLimit"
			order["type"] = "limit"
			order["limitPrice"] = float(order["stopLimitPrice"])
		else:
			order["triggeredFrom"] = String(order["type"])
			order["type"] = "market"
			order["limitPrice"] = null
		var match_input: Dictionary = order.duplicate(true)
		match_input["side"] = side
		match_input["remaining"] = int(order["qty"]) - int(order.get("filledQty", 0))
		_match_exchange_order(order, match_input, true)
	_has_conditional = still_open


func _activate_pending() -> void:
	if not _has_pending:
		return
	var still_pending := false
	for order in state["orders"]:
		if String(order.get("owner", "")) != "player" or String(order.get("status", "")) != "pending":
			continue
		still_pending = true
		var cs: Dictionary = state["companies"].get(String(order["ticker"]), {})
		if cs.is_empty():
			order["status"] = "rejected"
			order["reason"] = "order.invalid"
			order["active"] = false
			continue
		if is_trading_halted(String(order["ticker"])):
			continue
		order["status"] = "open"
		if ["stop", "stopLimit", "trailing"].has(String(order["type"])):
			_has_conditional = true
			continue
		var match_input: Dictionary = order.duplicate(true)
		match_input["side"] = book_side_for_order(order)
		match_input["remaining"] = int(order["qty"]) - int(order.get("filledQty", 0))
		_match_exchange_order(order, match_input, true)
	_has_pending = still_pending


func _execute_resting() -> void:
	var tickers: Array = _resting_dirty.keys()
	_resting_dirty.clear()
	for ticker in tickers:
		var book: SmaOrderBook = state["companies"][ticker]["book"]
		book.match_resting(_execute_resting_fill, _finish_resting_order)
	if int(state["second"]) % 5 == 0:
		for order in state["orders"]:
			if String(order.get("owner", "")) == "player":
				continue
			if not ["open", "partiallyFilled"].has(String(order.get("status", ""))):
				continue
			var expires: Variant = order.get("expiresAt", null)
			if expires != null and int(state["second"]) >= int(expires):
				state["companies"][order["ticker"]]["book"].remove_order(String(order["id"]))
				order["status"] = "cancelled"
				order["reason"] = "order.expired"
				order["active"] = false


func _execute_resting_fill(fill: Dictionary, order_id: String) -> int:
	var order := _find_order(order_id)
	if not is_live_order(order):
		return SmaOrderBook.FillDecision.STOP
	return _execute_book_fill(fill, order)


func _finish_resting_order(order_id: String) -> void:
	var order := _find_order(order_id)
	if not order.is_empty():
		_finish_matching(order, false, true)


func _prune_orders() -> void:
	if state["orders"].size() <= 500:
		return
	var keep_ids := {}
	for order in state["orders"]:
		if is_live_order(order):
			keep_ids[String(order["id"])] = true
	for trade in state["account"]["trades"]:
		keep_ids[String(trade.get("orderId", ""))] = true
	var player_done: Array = []
	var sim_done: Array = []
	for order in state["orders"]:
		if is_live_order(order):
			continue
		if String(order.get("owner", "")) == "player":
			player_done.append(order)
		else:
			sim_done.append(order)
	if player_done.size() > 500:
		player_done = player_done.slice(player_done.size() - 500)
	if sim_done.size() > 120:
		sim_done = sim_done.slice(sim_done.size() - 120)
	for order in player_done:
		keep_ids[String(order["id"])] = true
	for order in sim_done:
		keep_ids[String(order["id"])] = true
	var kept: Array = []
	for order in state["orders"]:
		if keep_ids.has(String(order["id"])):
			kept.append(order)
	state["orders"] = kept


# ---------------------------------------------------------------------------
# Simulated participants
# ---------------------------------------------------------------------------

## Computes once-per-day macro, valuation, and pre-earnings positioning drift
## for each stock as a pure function of `(seed, dayIndex, ticker, company)`.
## Keeping this deterministic and side-effect-free preserves 100% fast-forward
## parity and save/load roundtrip determinism without touching `state.rngState`.
func _refresh_session_drifts() -> void:
	var day := int(state.get("dayIndex", 0))
	var seed_str := String(state.get("seed", "sim-exchange-v1"))
	var macro := SmaMacro.world(day, seed_str,SmaPresets.modifier(state,"rateOffset"))
	var real_rate := float(macro.get("realRate", 0.3))
	var regime := String(macro.get("regime", "neutral"))
	var next_base_q := SmaFundamentals.latest_quarter(day)
	for ticker in state["companies"].keys():
		var cs: Dictionary = state["companies"][ticker]
		if bool(cs.get("isEtf", false)):
			cs["sessionDrift"] = 0.0
			continue
		var company: Dictionary = cs["company"]
		var sector := String(company.get("sector", "technology"))
		var stage := String(company.get("stage", "mature"))
		var raw_pe: Variant = company.get("financials", {}).get("pe", 20.0)
		var pe := float(raw_pe) if raw_pe != null else 20.0
		var qoq := clampf(float(company.get("qoqGrowth", 0.0)), -0.08, 0.12)
		var daily_drift := qoq / 63.0 * 0.65
		# 1. Macro regime & real-interest-rate valuation sensitivity
		var rate_excess := real_rate - 0.8
		if sector in ["technology", "realestate"] or pe >= 35.0:
			daily_drift -= rate_excess * 0.0011
		elif sector == "financials":
			daily_drift += rate_excess * 0.0008
		elif sector == "utilities":
			daily_drift -= rate_excess * 0.0006
		if regime == "expansion":
			if sector in ["technology", "consumer", "industrials", "financials"]:
				daily_drift += 0.0007
		elif regime == "inflation":
			if sector in ["energy", "materials"]:
				daily_drift += 0.0011
			elif sector in ["consumer", "industrials"]:
				daily_drift -= 0.0006
		elif regime == "slowdown":
			if sector in ["healthcare", "utilities", "telecom"]:
				daily_drift += 0.0007
			else:
				daily_drift -= 0.0007
		if bool(state.get("openingPreview", false)):
			daily_drift += SmaMarketThemes.sector_drift(day, seed_str, sector)
		# 2. Pre-earnings positioning ("Buy the rumor" run-up vs cautious hedging)
		for q in [next_base_q, next_base_q + 1]:
			var r_day := SmaFundamentals.report_day_for(String(ticker), q)
			var days_until := r_day - day
			if days_until >= 1 and days_until <= 12:
				var pos_rng := SmaRng.new("%s|pre-earn|%s|%d" % [seed_str, ticker, q])
				var hype_roll := pos_rng.normal()
				if stage == "highGrowth" or pe >= 30.0:
					daily_drift += clampf(0.0022 + hype_roll * 0.0024, -0.0025, 0.0065)
				elif stage == "turnaround":
					daily_drift += clampf(-0.0020 + hype_roll * 0.0022, -0.0055, 0.0030)
				else:
					daily_drift += clampf(hype_roll * 0.0018, -0.0035, 0.0038)
				break
		cs["sessionDrift"] = clampf(daily_drift, -0.012, 0.012) / 780.0


## Volatility and participant counts use independent multipliers.
func intraday_activity() -> Vector2:
	var activity := _base_activity()
	var mult := SmaPresets.modifier(state,"volMult")
	if mult != 1.0: activity.x *= mult
	return activity


func _base_activity() -> Vector2:
	if not bool(state.get("openingPreview", false)):
		return Vector2.ONE
	var second := int(state["second"])
	if second < 1800:
		return Vector2(1.45, 1.30)
	if second >= 7200 and second < 16200:
		return Vector2(0.75, 0.75)
	if second >= 21600:
		return Vector2(1.30, 1.25)
	return Vector2.ONE


func _update_factors(rng: SmaRng) -> void:
	var volatility := intraday_activity().x
	state["marketFactor"] = float(state["marketFactor"]) * 0.92 + rng.normal() * 0.0009 * volatility
	var factors: Dictionary = state["sectorFactors"]
	for sector in factors.keys():
		factors[sector] = float(factors[sector]) * 0.93 + rng.normal() * 0.0007 * volatility
	for ticker in state["companies"].keys():
		var cs: Dictionary = state["companies"][ticker]
		if bool(cs.get("isEtf", false)) or is_trading_halted(ticker):
			continue
		var company: Dictionary = cs["company"]
		var sector_value := float(factors.get(String(company["sector"]), 0.0))
		var idio := rng.normal() * float(company["vol"]) * 0.012 * volatility
		var drift := float(company["beta"]) * float(state["marketFactor"]) * 0.0012
		drift += float(company["sectorCorrelation"]) * sector_value * 0.0009
		drift += float(cs.get("sessionDrift", 0.0)) + idio
		var fair := float(cs["fairValue"]) * exp(drift)
		var base := float(company["price"])
		cs["fairValue"] = clampf(fair, base * 0.15, base * 6.0)
		_dirty_liquidity[ticker] = true
		_resting_dirty[ticker] = true
		if int(state["second"]) >= 3600:
			var prev_c := maxf(0.01, float(cs.get("prevClose", base)))
			var move_pct := (float(cs["last"]) - prev_c) / prev_c * 100.0
			if absf(move_pct) >= 4.2:
				_maybe_emit_intraday_flash(String(ticker), cs, move_pct)
	for etf_sym in SmaEtfs.update_intraday(state["companies"], float(state["marketFactor"])):
		if not is_trading_halted(String(etf_sym)):
			_dirty_liquidity[String(etf_sym)] = true
			_resting_dirty[String(etf_sym)] = true


func _maybe_emit_intraday_flash(ticker: String, cs: Dictionary, move_pct: float) -> void:
	var day := int(state.get("dayIndex", 0))
	if int(cs.get("flashDay", -999)) == day:
		return
	var last_earn: Dictionary = cs.get("lastEarnings", {})
	if not last_earn.is_empty() and int(last_earn.get("day", -999)) == day:
		cs["flashDay"] = day
		return
	for item in state.get("news", []):
		if int(item.get("day", -999)) == day and String(item.get("ticker", "")) == ticker:
			cs["flashDay"] = day
			return
	for action in state.get("corporateActions", []):
		if int(action.get("day", -999)) == day and String(action.get("ticker", "")) == ticker:
			cs["flashDay"] = day
			return
	cs["flashDay"] = day
	var tmpl := "intradaySelloff" if move_pct < 0.0 else "intradaySurge"
	var entry := {
		"id": int(state.get("newsSeq", 1)),
		"day": day,
		"tick": int(state.get("second", 0)),
		"kind": "company",
		"template": tmpl,
		"ticker": ticker,
		"pct": roundf(move_pct * 10.0) / 10.0,
	}
	state["newsSeq"] = int(state.get("newsSeq", 1)) + 1
	var items: Array = state.get("news", [])
	items.append(entry)
	while items.size() > SmaNews.LIMIT:
		items.pop_front()
	state["news"] = items


func _has_hot_breakout(cs: Dictionary) -> bool:
	var second := int(state["second"])
	if not bool(state.get("openingPreview", false)) or bool(cs.get("isEtf", false)) or second < 120:
		return false
	var last := float(cs["last"])
	var breakout_age := second - int(cs.get("breakoutSecond", -1000))
	var new_high := breakout_age >= 0 and breakout_age <= BREAKOUT_SECONDS \
		and last >= float(cs["high"]) * 0.998
	if not new_high and last < float(cs["ema"]) * BREAKOUT_EMA_RATIO:
		return false
	var day := int(state["dayIndex"])
	var seed := String(state["seed"])
	if _theme_day != day or _theme_seed != seed:
		_hot_sectors = SmaMarketThemes.active(day, seed)["hot"]
		_theme_day = day
		_theme_seed = seed
	if cs["company"]["sector"] not in _hot_sectors:
		return false
	# Compare the latest two minute buckets with the stock's own trading pace.
	# Trade bars (unlike quote bars) also exist during fast-forward.
	var series: Dictionary = cs["series"]
	var minute := SmaMinuteSeries.minute_index_for_second(second)
	var oldest := minute - 1
	var recent := 0.0
	var current: Variant = series.get("current")
	if current != null and int(current["minute"]) >= oldest:
		recent += float(current["v"])
	var bars: Array = series["intraday"]
	for index in range(bars.size() - 1, -1, -1):
		if int(bars[index]["minute"]) < oldest:
			break
		recent += float(bars[index]["v"])
	var typical := maxf(0.0, float(cs["volume"]) - recent) * 2.0 / float(minute - 1)
	return recent >= maxf(160.0, typical * 1.35)


func _choose_simulated_order(ticker: String, rng: SmaRng) -> Variant:
	var cs: Dictionary = state["companies"][ticker]
	var roll := rng.next()
	var hot_breakout := roll >= 0.45 and roll < 0.85 and _has_hot_breakout(cs)
	if roll < 0.6 and not hot_breakout:
		return {"side": "buy" if rng.next() < 0.5 else "sell",
			"type": "market", "qty": rng.rand_int(20, 320)}
	if roll < 0.85:
		var quote_data: Dictionary = quote(ticker)
		var side := "buy" if hot_breakout or float(cs["last"]) >= float(cs["ema"]) else "sell"
		var last := float(cs["last"])
		var raw_ask: Variant = quote_data.get("ask")
		var ask := float(raw_ask) if typeof(raw_ask) in [TYPE_INT, TYPE_FLOAT] else last
		var raw_bid: Variant = quote_data.get("bid")
		var bid := float(raw_bid) if typeof(raw_bid) in [TYPE_INT, TYPE_FLOAT] else last
		var limit := maxf(ask, last * 1.0005)
		if side == "sell":
			limit = minf(bid, last * 0.9995)
		var intent := {"side": side, "type": "limit", "qty": rng.rand_int(40, 500),
			"limitPrice": SmaFormat.round_to(limit, 2)}
		if hot_breakout:
			intent["trader"] = "momentum"
		return intent
	if float(cs["last"]) < float(cs["fairValue"]) * 0.985:
		return {"side": "buy", "type": "limit", "qty": rng.rand_int(80, 650),
			"limitPrice": SmaFormat.round_to(float(cs["fairValue"]) * 0.995, 2)}
	if float(cs["last"]) > float(cs["fairValue"]) * 1.015:
		return {"side": "sell", "type": "limit", "qty": rng.rand_int(80, 650),
			"limitPrice": SmaFormat.round_to(float(cs["fairValue"]) * 1.005, 2)}
	return null


func _simulated_participant_count(rng: SmaRng) -> int:
	var count := 2 + rng.rand_int(0, 3)
	var intensity := intraday_activity().y
	if intensity != 1.0:
		var scaled := float(count) * intensity
		count = floori(scaled)
		if rng.next() < scaled - float(count):
			count += 1
	return count


func _run_simulated_traders(rng: SmaRng) -> void:
	var tickers: Array = state["companies"].keys()
	var count := _simulated_participant_count(rng)
	for index in count:
		var ticker := String(tickers[rng.rand_int(0, tickers.size() - 1)])
		if is_trading_halted(ticker):
			continue
		var intent: Variant = _choose_simulated_order(ticker, rng)
		if intent == null:
			continue
		var participant := String(intent["trader"]) if intent.has("trader") \
			else String(TRADER_TYPES[rng.rand_int(0, TRADER_TYPES.size() - 1)])
		submit_order({
			"ticker": ticker,
			"side": String(intent["side"]),
			"type": String(intent["type"]),
			"qty": int(intent["qty"]),
			"limitPrice": float(intent.get("limitPrice", 0.0)),
			"owner": "sim:%s" % participant,
		})


## A separate seeded stream makes the reference price move on quiet seconds
## without changing the random sequence of orders, fills or news.
func _sample_intraday_quotes() -> void:
	var second := int(state["second"])
	var date := _date_text()
	var rng := SmaRng.new("%s|%d|%d|quotes" % [state["seed"], state["dayIndex"], second])
	var volatility := intraday_activity().x
	for ticker in state["companies"]:
		if is_trading_halted(ticker):
			continue
		var cs: Dictionary = state["companies"][ticker]
		var series: Dictionary = cs["series"]
		var current: Variant = series.get("quotes", {}).get("current")
		var anchor := float(cs["last"])
		var initial_price := float(cs["open"]) if second == 1 else anchor
		var previous := float(current["c"]) if current != null else initial_price
		var amplitude := maxf(0.02, anchor * float(cs["company"]["vol"]) * 0.03) * volatility
		var movement := (anchor - previous) * 0.15 + rng.range_float(-amplitude, amplitude)
		var price := maxf(0.01, SmaFormat.round_to(previous + movement, 2))
		if price == SmaFormat.round_to(previous, 2):
			price += 0.01 if movement >= 0.0 or price <= 0.01 else -0.01
		SmaMinuteSeries.apply_quote(series, date, second, SmaFormat.round_to(price, 2), previous)


# ---------------------------------------------------------------------------
# Risk
# ---------------------------------------------------------------------------

func check_margin() -> Dictionary:
	var result := SmaMargin.evaluate_margin_call(state)
	if not bool(result["liquidate"]):
		return result
	for order in state["orders"]:
		if String(order.get("owner", "")) != "player" or not is_live_order(order):
			continue
		var cs: Dictionary = state["companies"].get(String(order["ticker"]), {})
		if not cs.is_empty():
			cs["book"].remove_order(String(order["id"]))
		order["status"] = "cancelled"
		order["reason"] = "marginCall"
		order["active"] = false
	for step in 12:
		var snapshot := SmaMargin.margin_snapshot(state)
		if float(snapshot["maintenanceExcess"]) >= 0.0 and float(snapshot["equity"]) > 0.0:
			break
		var target: Variant = SmaMargin.next_liquidation_target(state)
		if target == null:
			break
		var submitted := submit_order({
			"ticker": String(target["ticker"]),
			"side": "sell" if String(target["action"]) == "closeLong" else "cover",
			"action": String(target["action"]), "type": "market",
			"qty": int(target["qty"]), "owner": "player",
		})
		if not bool(submitted["ok"]) or int(submitted["order"].get("filledQty", 0)) <= 0:
			break
		SmaMargin.record_forced_liquidation(state, {
			"ticker": String(target["ticker"]),
			"action": String(target["action"]),
			"qty": int(submitted["order"].get("filledQty", 0)),
			"price": float(submitted["order"].get("avgPrice", 0.0)),
			"orderId": String(submitted["order"]["id"]),
		})
	var after := SmaMargin.margin_snapshot(state)
	if float(after["equity"]) >= float(after["maintenanceRequirement"]):
		SmaMargin.close_margin_call(state, "liquidated")
	elif state["account"]["margin"].get("call", null) != null:
		state["account"]["margin"]["call"]["dueDay"] = int(state["dayIndex"])
	return result


# ---------------------------------------------------------------------------
# Clock
# ---------------------------------------------------------------------------

func advance_second(sample_quotes: bool = true) -> void:
	last_player_fills = []
	var rng := SmaRng.new(String(state["seed"]))
	rng.set_state(state["rngState"])
	state["second"] = int(state["second"]) + 1
	state["stats"]["seconds"] = int(state["stats"]["seconds"]) + 1
	if int(state["second"]) >= SESSION_SECONDS:
		_close_session(rng)
		return
	if int(state["second"]) % 30 == 0:
		_update_factors(rng)
	_flush_liquidity()
	_process_conditional_orders()
	_activate_pending()
	_execute_resting()
	_run_simulated_traders(rng)
	_flush_liquidity()
	if int(state["second"]) % 10 == 0:
		check_margin()
	if sample_quotes:
		_sample_intraday_quotes()
	_prune_orders()
	state["rngState"] = rng.get_state()


## Applies pending ladder changes. Resting matches for the same tickers stay
## queued for _execute_resting so factors and inventory shifts are respected.
func _flush_liquidity() -> void:
	for ticker in _dirty_liquidity.keys():
		refresh_liquidity(String(ticker))
	_dirty_liquidity.clear()


func _date_text() -> String:
	var day := int(state["dayIndex"])
	if _cached_day != day:
		_cached_day = day
		_cached_date = SmaCalendar.iso_date(day)
	return _cached_date


func _clock_text() -> String:
	var second := int(state["second"])
	if _cached_clock_second != second:
		_cached_clock_second = second
		_cached_clock = SmaCalendar.session_clock(second)
	return _cached_clock


func _close_session(rng: SmaRng) -> void:
	var session_day := int(state["dayIndex"])
	var date := SmaCalendar.iso_date(session_day)
	_record_replay_close(session_day)
	for order in state["orders"]:
		if String(order.get("owner", "")) == "player":
			continue
		if not ["open", "partiallyFilled"].has(String(order.get("status", ""))):
			continue
		var cs: Dictionary = state["companies"].get(String(order["ticker"]), {})
		if not cs.is_empty():
			cs["book"].remove_order(String(order["id"]))
		order["status"] = "cancelled"
		order["reason"] = "sessionEnd"
		order["active"] = false
	for ticker in state["companies"].keys():
		var cs: Dictionary = state["companies"][ticker]
		SmaMinuteSeries.finalize_day(cs["series"], date)
		cs["prevClose"] = cs["last"]
		cs["open"] = cs["last"]
		cs["high"] = cs["last"]
		cs["low"] = cs["last"]
		cs["volume"] = 0
		cs["trades"] = 0
		cs["inventory"] = 0.0
		cs.erase("breakoutSecond")
	state["dayIndex"] = int(state["dayIndex"]) + 1
	state["second"] = 0
	var effects: Dictionary = state["catalystEffects"]
	for ticker in effects.keys():
		if SmaMarketCatalysts.effect_for(state, ticker).is_empty():
			effects.erase(ticker)
	state["corporateEvents"] = SmaCorporate.apply_session_open(state)
	state["newsToday"] = SmaEarnings.opening_preview(state, int(state["dayIndex"])) \
		+ SmaEarnings.maybe_emit(state, int(state["dayIndex"])) \
		+ SmaNews.maybe_emit(state, rng)
	_resting_dirty.clear()
	settle_expired_halts()
	_refresh_session_drifts()
	_pay_dividends()
	SmaEtfs.mark(state["companies"])
	state["optionSettlements"] = []
	state["earlyAssignments"] = []
	if not state["account"].get("options", []).is_empty():
		state["optionSettlements"] = SmaOptions.settle_expired(
			state["account"], _option_spots(), int(state["dayIndex"]))
		if option_style() == "american":
			state["earlyAssignments"] = SmaOptions.assign_early(
				state["account"], _option_spots(), int(state["dayIndex"]), 3, 0.05, _macro_rate())
	var macro_context := SmaMacro.world(session_day, String(state["seed"]),SmaPresets.modifier(state,"rateOffset"))
	if not state["account"].get("futures", []).is_empty():
		state["futuresVariation"] = SmaFutures.apply_variation(
			state["account"], _futures_spots(), session_day, SmaFutures.rate_from_macro(macro_context))
		state["futuresSettlements"] = SmaFutures.settle_expired(
			state["account"], _futures_spots(), int(state["dayIndex"]))
	SmaBonds.mark(state["account"], macro_context)
	var fx_mark := SmaFx.rates(session_day, String(state["seed"]), macro_context)
	SmaFx.mark(state["account"], fx_mark)
	var commodity_marks := {}
	for definition in SmaCommodities.DEFS:
		commodity_marks[String(definition["id"])] = SmaCommodities.price(
			definition, session_day, String(state["seed"]), macro_context)
	SmaCommodities.mark(state["account"], commodity_marks)
	var crypto_marks := {}
	for crypto_definition in SmaCrypto.DEFS:
		crypto_marks[String(crypto_definition["id"])] = SmaCrypto.price(
			crypto_definition, session_day, String(state["seed"]), macro_context)
	SmaCrypto.mark(state["account"], crypto_marks)
	state["bondCoupons"] = SmaBonds.apply_coupons(state["account"], session_day)
	for ticker in state["companies"].keys():
		refresh_liquidity(ticker)
	_dirty_liquidity.clear()
	var last_accrual := int(state["account"]["margin"].get("lastAccrualDay", 0))
	SmaMargin.accrue_margin_charges(state, int(state["dayIndex"]) - last_accrual)
	check_margin()
	record_equity_snapshot()
	state["rngState"] = rng.get_state()


## Quarterly cash dividends on long positions; shorts pay them instead. Prices
## drop by the distribution, so total equity is unchanged at the open.
func _pay_dividends() -> void:
	var day := int(state["dayIndex"])
	if day <= 0 or day % SmaCalendar.QUARTER_DAYS != 0:
		return
	var account: Dictionary = state["account"]
	var dividends: Array = account.get("dividends", [])
	var quarter := int(day / SmaCalendar.QUARTER_DAYS) - 1
	for ticker in state["companies"].keys():
		var cs: Dictionary = state["companies"][ticker]
		if bool(cs.get("isEtf", false)) or bool(cs.get("delisted", false)):
			continue
		var company: Dictionary = cs["company"]
		var annual := float(company.get("financials", {}).get("dividendPerShare", 0.0))
		var split := maxf(0.0001, float(cs["splitFactor"]))
		var dps := annual / 4.0 / split
		if dps <= 0.0:
			continue
		var long_qty := int(account["positions"].get(ticker, {}).get("qty", 0))
		if long_qty > 0:
			var amount := SmaFormat.round_to(float(long_qty) * dps, 2)
			account["cash"] = SmaFormat.round_to(float(account["cash"]) + amount, 2)
			dividends.append({"ticker": ticker, "qty": long_qty,
				"dps": SmaFormat.round_to(dps, 4), "amount": amount,
				"quarter": quarter, "day": day})
		var short_qty := int(account["shorts"].get(ticker, {}).get("qty", 0))
		if short_qty > 0:
			var amount := SmaFormat.round_to(float(short_qty) * dps, 2)
			account["cash"] = SmaFormat.round_to(float(account["cash"]) - amount, 2)
			dividends.append({"ticker": ticker, "qty": short_qty,
				"dps": SmaFormat.round_to(dps, 4), "amount": -amount,
				"type": "short", "side": "short", "quarter": quarter, "day": day})
		var drop := minf(dps, maxf(0.0, float(cs["last"]) - 0.01))
		for field in ["last", "fairValue", "prevClose", "open", "high", "low", "ema"]:
			cs[field] = maxf(0.01, float(cs[field]) - drop)
	if dividends.size() > 300:
		dividends = dividends.slice(dividends.size() - 300)
	account["dividends"] = dividends


func advance_seconds(count: int = 1) -> void:
	for index in maxi(1, count):
		advance_second()


func clear_player_fills() -> void:
	last_player_fills.clear()


func advance_minute() -> void:
	advance_seconds(60)


## Completes the current session and rolls into the next trading day.
func advance_day() -> void:
	var remaining := maxi(1, SESSION_SECONDS - int(state["second"]))
	for index in remaining:
		advance_second()


# ---------------------------------------------------------------------------
# Read models
# ---------------------------------------------------------------------------

func equity() -> float:
	return marked_equity(state)


static func marked_equity(state: Dictionary) -> float:
	var account: Dictionary = state["account"]
	var value := float(account["cash"])
	for ticker in account["positions"].keys():
		var cs: Dictionary = state["companies"].get(ticker, {})
		value += int(account["positions"][ticker]["qty"]) * float(cs.get("last", 0.0))
	for ticker in account["shorts"].keys():
		var cs: Dictionary = state["companies"].get(ticker, {})
		value -= int(account["shorts"][ticker]["qty"]) * float(cs.get("last", 0.0))
	var day := int(state["dayIndex"])
	var macro := SmaMacro.world(day, String(state["seed"]),SmaPresets.modifier(state,"rateOffset"))
	var rate := SmaOptions.rate_from_macro(macro)
	value += SmaOptions.option_value(account, _position_spots(state, "options"), day, rate)
	value += SmaFutures.unrealized_pnl(account, _position_spots(state, "futures"), day, rate)
	for position in account.get("bonds", []):
		var bond := SmaBonds.bond_def(String(position.get("id", "")))
		if not bond.is_empty():
			value += SmaBonds.bond_price(bond, macro) * float(position.get("qty", 0))
	var fx_rates := SmaFx.rates(day, String(state["seed"]), macro)
	for position in account.get("fx", []):
		var pair_id := String(position.get("id", ""))
		value += float(position.get("units", 0)) * float(fx_rates.get(pair_id, 0.0))
	for position in account.get("commodities", []):
		var definition: Dictionary = SmaCommodities.definition(
			String(position.get("id", "")))
		value += float(position.get("qty", 0)) * SmaCommodities.price(
			definition, day, String(state["seed"]), macro)
	for position in account.get("crypto", []):
		var crypto_def: Dictionary = SmaCrypto.definition(String(position.get("id", "")))
		value += float(position.get("units", 0.0)) * SmaCrypto.price(
			crypto_def, day, String(state["seed"]), macro)
	return SmaFormat.round_to(value, 2)


func _option_spots() -> Dictionary:
	return _position_spots(state, "options")


func _futures_spots() -> Dictionary:
	return _position_spots(state, "futures")


static func _position_spots(state: Dictionary, asset: String) -> Dictionary:
	var spots := {}
	for position in state["account"].get(asset, []):
		var ticker := String(position.get("ticker", ""))
		if ticker == "" or spots.has(ticker):
			continue
		spots[ticker] = float(state["companies"].get(ticker, {}).get("last", 0.0))
	return spots


func record_equity_snapshot() -> void:
	var history: Array = state["account"]["equityHistory"]
	var point := {
		"day": int(state["dayIndex"]), "equity": equity(),
		"benchmark": float(state["companies"].get("MKT", {}).get("last", 0.0)),
	}
	if not history.is_empty() and int(history[-1]["day"]) == int(point["day"]):
		history[-1] = point
	else:
		history.append(point)
	if history.size() > HISTORY_LIMIT:
		history = history.slice(history.size() - HISTORY_LIMIT)
		state["account"]["equityHistory"] = history


func _record_replay_close(day: int) -> void:
	var account: Dictionary = state["account"]
	var marks := {}
	for holdings: Dictionary in [account["positions"], account["shorts"]]:
		for ticker in holdings:
			marks[ticker] = float(state["companies"][ticker]["last"])
	var history: Array = account["replayHistory"]
	history.append({"day": day, "equity": equity(),
		"positions": account["positions"].duplicate(true),
		"shorts": account["shorts"].duplicate(true), "marks": marks})
	if history.size() > HISTORY_LIMIT:
		history.pop_front()


func position_rows() -> Array:
	var rows: Array = []
	for ticker in state["account"]["positions"].keys():
		var position: Dictionary = state["account"]["positions"][ticker]
		var last := float(state["companies"].get(ticker, {}).get("last", 0.0))
		var qty := int(position["qty"])
		rows.append({
			"ticker": ticker,
			"name": String(state["companies"][ticker]["company"]["name"]),
			"qty": qty,
			"avgCost": SmaFormat.round_to(float(position["avgCost"]), 4),
			"last": last,
			"marketValue": SmaFormat.round_to(qty * last, 2),
			"unrealized": SmaFormat.round_to((last - float(position["avgCost"])) * qty, 2),
		})
	rows.sort_custom(func(a, b): return float(a["marketValue"]) > float(b["marketValue"]))
	return rows


func short_rows() -> Array:
	var rows: Array = []
	for ticker in state["account"]["shorts"].keys():
		var short: Dictionary = state["account"]["shorts"][ticker]
		var last := float(state["companies"].get(ticker, {}).get("last", 0.0))
		var qty := int(short["qty"])
		rows.append({
			"ticker": ticker,
			"name": String(state["companies"][ticker]["company"]["name"]),
			"qty": qty,
			"avgPrice": SmaFormat.round_to(float(short["avgPrice"]), 4),
			"last": last,
			"marketValue": SmaFormat.round_to(qty * last, 2),
			"unrealized": SmaFormat.round_to((float(short["avgPrice"]) - last) * qty, 2),
			"openedDay": int(short.get("openedDay", 0)),
		})
	rows.sort_custom(func(a, b): return float(a["marketValue"]) > float(b["marketValue"]))
	return rows


func open_order_rows(order_owner: String = "player") -> Array:
	var rows: Array = []
	for order in state["orders"]:
		if String(order.get("owner", "")) == order_owner and is_live_order(order):
			rows.append(order)
	return rows


func get_candles(ticker: String, timeframe: String = "1m") -> Array:
	var cs: Dictionary = state["companies"].get(ticker.to_upper(), {})
	if cs.is_empty():
		return []
	# Opening events can change the latest mark before any trades are recorded.
	var reference := float(cs["last"] if timeframe in ["1D", "1W", "1M"] else cs["open"])
	return SmaMinuteSeries.candles(cs["series"], timeframe, _date_text(),
		int(state["second"]), reference)


func get_book(ticker: String, level_count: int = 6) -> Dictionary:
	var cs: Dictionary = state["companies"].get(ticker.to_upper(), {})
	if cs.is_empty():
		return {"ticker": ticker, "bids": [], "asks": []}
	return cs["book"].snapshot(level_count)


func recent_prints(ticker: String, limit: int = 16) -> Array:
	var rows: Array = []
	if limit <= 0:
		return rows
	var symbol := ticker.to_upper()
	var tape: Array = state["trades"]
	for index in range(tape.size() - 1, -1, -1):
		var trade: Dictionary = tape[index]
		if trade.get("ticker") == symbol:
			var row := trade.duplicate()
			row["aggressor"] = String(trade.get("aggressor", ""))
			row["isBlock"] = bool(trade.get("isBlock", _is_block_trade(trade, company(symbol))))
			row["isPlayer"] = trade.get("owner") == "player" or trade.get("passivePlayer") == true
			rows.append(row)
			if rows.size() == limit:
				break
	return rows


func order_book_imbalance(ticker: String) -> Dictionary:
	var book := get_book(ticker, 5)
	var bid_volume := 0
	for quote: Dictionary in book["bids"]:
		bid_volume += int(quote["size"])
	var ask_volume := 0
	for quote: Dictionary in book["asks"]:
		ask_volume += int(quote["size"])
	return {"bidVol": bid_volume, "askVol": ask_volume,
		"ratio": float(bid_volume) / maxi(1, bid_volume + ask_volume)}


func apply_cash_adjustment(amount: float, memo: String = "") -> void:
	if is_zero_approx(amount):
		return
	state["account"]["cash"] = SmaFormat.round_to(float(state["account"]["cash"]) + amount, 2)
	state["account"]["adjustments"].append({
		"day": int(state["dayIndex"]), "amount": SmaFormat.round_to(amount, 2), "memo": memo,
	})
	if state["account"]["adjustments"].size() > 120:
		state["account"]["adjustments"] = state["account"]["adjustments"].slice(
			state["account"]["adjustments"].size() - 120)
	record_equity_snapshot()


func company(ticker: String) -> Dictionary:
	return state["companies"].get(ticker.to_upper(), {}).get("company", {})


# ---------------------------------------------------------------------------
# Options desk
# ---------------------------------------------------------------------------

func option_chain(ticker: String) -> Dictionary:
	var symbol := ticker.to_upper()
	var company_data := company(symbol)
	if company_data.is_empty():
		return {}
	return SmaOptions.build_chain(company_data, symbol, quote(symbol), int(state["dayIndex"]), _macro_rate())


## European settles only at expiry; American also allows deterministic early
## assignment for deep in-the-money short legs.
func option_style() -> String:
	return String(state.get("optionStyle", "european"))


func set_option_style(style: String) -> Dictionary:
	if not ["european", "american"].has(style):
		return {"ok": false, "error": "exchange.error.option.style"}
	if not state["account"].get("options", []).is_empty():
		return {"ok": false, "error": "exchange.error.option.styleLocked"}
	state["optionStyle"] = style
	return {"ok": true, "style": style}


func _execution_fee(gross: float, asset: String) -> float:
	var discount := 0.15 if state.get("licensedOptions", false) else 0.0
	if asset == "stock":
		discount = 0.10 if state.get("licensedStocks", false) else 0.0
	var fee := SmaFormat.round_to(gross * fee_bps * (1.0 - discount) / 10000.0, 2)
	return maxf(0.01, fee) if discount > 0.0 and gross > 0.0 and fee_bps > 0.0 else fee


func option_fee(contract: Dictionary, qty: int) -> float:
	var gross := float(contract.get("premium", 0.0)) * SmaOptions.CONTRACT_SIZE * maxi(0, qty)
	return _execution_fee(gross, "option")


func option_collateral() -> float:
	return SmaOptions.option_collateral(state["account"], _option_spots())


## Cash left for new option collateral after stock orders and existing shorts.
func available_option_cash() -> float:
	return maxf(0.0, SmaFormat.round_to(available_cash() - option_collateral(), 2))


## Shares not reserved by stock sells or already covering short calls.
func available_covered_shares(ticker: String) -> int:
	var symbol := ticker.to_upper()
	var short_calls := 0
	for position in state["account"].get("options", []):
		if String(position.get("ticker", "")) != symbol:
			continue
		if String(position.get("type", "")) != "call":
			continue
		var qty := int(position.get("qty", 0))
		if qty < 0:
			short_calls += -qty
	return maxi(0, available_shares(symbol) - short_calls * SmaOptions.CONTRACT_SIZE)


func buy_option(ticker: String, option_type: String, strike: float, expiry_day: int,
		qty: int) -> Dictionary:
	var chain := option_chain(ticker)
	var contract := SmaOptions.find_contract(chain, option_type, strike, expiry_day)
	if contract.is_empty():
		return {"ok": false, "error": "error.contractNotFound"}
	var fee := option_fee(contract, qty)
	var gross := float(contract.get("premium", 0.0)) * SmaOptions.CONTRACT_SIZE * maxi(0, qty)
	if _cash_only() and gross + fee > available_option_cash(): return {"ok":false,"error":"order.err.zeroLeverage"}
	if gross + fee > available_cash() + 0.000000001:
		return {"ok": false, "error": "error.insufficientCash"}
	return SmaOptions.buy_option(state["account"], contract, qty, fee,
		int(state["dayIndex"]), int(state["second"]))


func sell_option(ticker: String, option_type: String, strike: float, expiry_day: int,
		qty: int, covered_shares: int = -1) -> Dictionary:
	var chain := option_chain(ticker)
	var contract := SmaOptions.find_contract(chain, option_type, strike, expiry_day)
	if contract.is_empty():
		return {"ok": false, "error": "error.contractNotFound"}
	var quantity := int(floor(float(qty)))
	if quantity <= 0:
		return {"ok": false, "error": "error.qtyInvalid"}
	var cash_room := available_option_cash()
	if option_type == "put":
		if strike * SmaOptions.CONTRACT_SIZE * quantity > cash_room + 0.000000001:
			return {"ok": false, "error": "error.insufficientOptionCollateral"}
	else:
		var covered := available_covered_shares(ticker) if covered_shares < 0 else covered_shares
		var naked := maxi(0, quantity - int(floor(float(covered) / float(SmaOptions.CONTRACT_SIZE))))
		if _cash_only() and naked > 0: return {"ok":false,"error":"order.err.zeroLeverage"}
		var spot := float(quote(ticker).get("last", 0.0))
		if float(naked) * spot * SmaOptions.CONTRACT_SIZE * 0.2 > cash_room + 0.000000001:
			return {"ok": false, "error": "error.insufficientOptionCollateral"}
	var fee := option_fee(contract, quantity)
	return SmaOptions.sell_option(state["account"], contract, quantity, fee,
		int(state["dayIndex"]), int(state["second"]))


## Apply several option legs atomically. Used by strategy presets; the account
## is restored if any leg fails.
func execute_option_legs(legs: Array) -> Dictionary:
	var snapshot: Dictionary = state["account"].duplicate(true)
	var trades: Array = []
	for leg in legs:
		var contract: Dictionary = leg["contract"]
		var quantity := int(leg.get("qty", 1))
		var fee := option_fee(contract, quantity)
		var result: Dictionary
		if _cash_only():
			var trade := sell_option if leg.get("side") == "sell" else buy_option
			result = trade.call(contract.ticker, contract.type, contract.strike, contract.expiryDay, quantity)
		elif String(leg.get("side", "buy")) == "sell":
			result = SmaOptions.sell_option(state["account"], contract, quantity, fee,
				int(state["dayIndex"]), int(state["second"]))
		else:
			result = SmaOptions.buy_option(state["account"], contract, quantity, fee,
				int(state["dayIndex"]), int(state["second"]))
		if not bool(result.get("ok", false)):
			state["account"] = snapshot
			return result
		trades.append(result["trade"])
	return {"ok": true, "trades": trades}


func close_option(key: String, qty: int) -> Dictionary:
	var position: Dictionary = {}
	for entry in state["account"].get("options", []):
		if String(entry.get("key", "")) == key:
			position = entry
			break
	if position.is_empty():
		return {"ok": false, "error": "error.noOptionPosition"}
	var held := int(position.get("qty", 0))
	var actual := mini(maxi(0, qty), absi(held))
	if actual <= 0:
		return {"ok": false, "error": "error.qtyInvalid"}
	var spot := float(state["companies"].get(String(position["ticker"]), {}).get("last", 0.0))
	var mark := SmaOptions.option_quote_value(position, spot, int(state["dayIndex"]), _macro_rate())
	var fee := _execution_fee(float(mark["price"]) * SmaOptions.CONTRACT_SIZE * actual, "option")
	if held < 0:
		var cost := SmaFormat.round_to(float(mark["price"]) * SmaOptions.CONTRACT_SIZE
			* actual + fee, 2)
		if cost > available_cash() + 0.000000001:
			return {"ok": false, "error": "error.insufficientCash"}
	return SmaOptions.close_option(state["account"], key, qty, float(mark["price"]), fee,
		int(state["dayIndex"]), int(state["second"]))


## Physical exercise on expiry day; the contract pays its intrinsic value into
## delivered shares at the strike instead of cash.
func exercise_option(key: String, qty: int) -> Dictionary:
	var position: Dictionary = {}
	for entry in state["account"].get("options", []):
		if String(entry.get("key", "")) == key:
			position = entry
			break
	if position.is_empty():
		return {"ok": false, "error": "exchange.error.option.noPosition"}
	var spot := float(state["companies"].get(String(position["ticker"]), {}).get("last", 0.0))
	return SmaOptions.exercise_option(state["account"], key, qty, spot,
		int(state["dayIndex"]))


func option_rows() -> Array:
	return SmaOptions.option_rows(state["account"], _option_spots(), int(state["dayIndex"]), _macro_rate())


# ---------------------------------------------------------------------------
# Futures desk
# ---------------------------------------------------------------------------

func futures_chain(ticker: String) -> Dictionary:
	var symbol := ticker.to_upper()
	var company_data := company(symbol)
	if company_data.is_empty():
		return {}
	return SmaFutures.build_chain(symbol, quote(symbol), int(state["dayIndex"]), _macro_rate())


func futures_contract(ticker: String, expiry_days: int) -> Dictionary:
	return SmaFutures.find_contract(futures_chain(ticker), expiry_days)


func futures_fee(contract: Dictionary, qty: int) -> float:
	var gross := float(contract.get("price", 0.0)) * SmaFutures.MULTIPLIER * maxi(0, qty)
	return SmaFormat.round_to(gross * fee_bps / 10000.0, 2)


func futures_margin() -> float:
	return SmaFutures.futures_margin(state["account"])


func available_futures_cash() -> float:
	return maxf(0.0, SmaFormat.round_to(available_cash() - futures_margin(), 2))


func open_future(ticker: String, expiry_days: int, side: String, qty: int) -> Dictionary:
	if _cash_only(): return {"ok":false,"error":"order.err.zeroLeverage"}
	var contract := futures_contract(ticker, expiry_days)
	if contract.is_empty():
		return {"ok": false, "error": "error.contractNotFound"}
	var quantity := int(floor(float(qty)))
	if quantity <= 0:
		return {"ok": false, "error": "error.qtyInvalid"}
	var margin := SmaFormat.round_to(float(contract.get("margin", 0.0)) * float(quantity), 2)
	if margin > available_futures_cash() + 0.000000001:
		return {"ok": false, "error": "error.insufficientFuturesMargin"}
	var fee := futures_fee(contract, quantity)
	return SmaFutures.open_future(state["account"], contract, side, quantity, fee,
		int(state["dayIndex"]), int(state["second"]))


func close_future(key: String, qty: int) -> Dictionary:
	var position: Dictionary = {}
	for entry in state["account"].get("futures", []):
		if String(entry.get("key", "")) == key:
			position = entry
			break
	if position.is_empty():
		return {"ok": false, "error": "error.noFuturesPosition"}
	var held := int(position.get("qty", 0))
	var actual := mini(maxi(0, qty), held)
	if actual <= 0:
		return {"ok": false, "error": "error.qtyInvalid"}
	var spot := float(state["companies"].get(String(position["ticker"]), {}).get("last", 0.0))
	var current := SmaFutures.current_price(position, spot, int(state["dayIndex"]), _macro_rate())
	var fee := SmaFormat.round_to(current * SmaFutures.MULTIPLIER * float(actual)
		* fee_bps / 10000.0, 2)
	return SmaFutures.close_future(state["account"], key, qty, current, fee,
		int(state["dayIndex"]), int(state["second"]))


func futures_rows() -> Array:
	return SmaFutures.position_rows(state["account"], _futures_spots(), int(state["dayIndex"]), _macro_rate())


# ---------------------------------------------------------------------------
# Multi-asset desk: bonds, FX, commodities and crypto
# ---------------------------------------------------------------------------

func _macro_rate() -> float:
	return SmaOptions.rate_from_macro(macro_world())


func macro_world() -> Dictionary:
	return SmaMacro.world(int(state["dayIndex"]), String(state["seed"]),SmaPresets.modifier(state,"rateOffset"))


func news_items() -> Array:
	return state.get("news", [])


func news_today() -> Array:
	return state.get("newsToday", [])


func corporate_actions(limit: int = 8) -> Array:
	return SmaCorporate.recent_actions(state, limit)


func rights_offerings() -> Array:
	return SmaCorporate.open_rights(state, int(state["dayIndex"]))


func subscribe_rights(offering_id: String) -> Dictionary:
	return SmaCorporate.subscribe_rights(state, offering_id, int(state["dayIndex"]))


func decline_rights(offering_id: String) -> Dictionary:
	return SmaCorporate.decline_rights(state, offering_id)


func market_index() -> float:
	return _market_index_from("last")


func market_index_change() -> float:
	var current := _market_index_from("last")
	var previous := _market_index_from("prevClose")
	if previous <= 0.0:
		return 0.0
	return SmaFormat.round_to((current / previous - 1.0) * 100.0, 2)


func _market_index_from(field: String) -> float:
	var total := 0.0
	var count := 0
	for ticker in state["companies"].keys():
		var cs: Dictionary = state["companies"][ticker]
		var base := float(cs["company"].get("price", 0.0))
		if base <= 0.0:
			continue
		total += float(cs.get(field, base)) / base
		count += 1
	if count == 0:
		return 0.0
	return SmaFormat.round_to(1000.0 * total / float(count), 2)


func macro_calendar() -> Array:
	return SmaMacro.calendar(int(state["dayIndex"]), String(state["seed"]),3,3,SmaPresets.modifier(state,"rateOffset"))


func global_markets() -> Array:
	return SmaMacro.global_markets(market_index(), market_index_change(),
		int(state["dayIndex"]), String(state["seed"]))


func bond_quotes() -> Array:
	return SmaBonds.quote_rows(macro_world())


func buy_bond(bond_id: String, qty: int) -> Dictionary:
	var bond := SmaBonds.bond_def(bond_id)
	if bond.is_empty():
		return {"ok": false, "error": "bond.errorUnknown"}
	var price := SmaBonds.bond_price(bond, macro_world())
	var fee := SmaFormat.round_to(price * float(maxi(0, qty)) * fee_bps / 10000.0, 2)
	return SmaBonds.buy(state["account"], bond, macro_world(), qty, fee,
		int(state["dayIndex"]))


func sell_bond(bond_id: String, qty: int) -> Dictionary:
	var macro := macro_world()
	var bond := SmaBonds.bond_def(bond_id)
	if bond.is_empty():
		return {"ok": false, "error": "bond.errorUnknown"}
	var price := SmaBonds.bond_price(bond, macro)
	var fee := SmaFormat.round_to(price * float(maxi(0, qty)) * fee_bps / 10000.0, 2)
	return SmaBonds.sell(state["account"], bond_id, macro, qty, fee)


func bond_rows() -> Array:
	var macro := macro_world()
	var rows: Array = []
	for position in state["account"].get("bonds", []):
		var bond := SmaBonds.bond_def(String(position.get("id", "")))
		var price := SmaBonds.bond_price(bond, macro)
		var qty := int(position.get("qty", 0))
		var value := price * float(qty)
		var basis := float(position.get("costBasis", 0.0))
		var row: Dictionary = position.duplicate(true)
		row["currentPrice"] = price
		row["value"] = SmaFormat.round_to(value, 2)
		row["pnl"] = SmaFormat.round_to(value - basis, 2)
		row["pnlPct"] = SmaFormat.round_to((value - basis) / basis * 100.0, 2) \
			if basis > 0.0 else 0.0
		rows.append(row)
	return rows


func fx_quotes() -> Array:
	var macro := macro_world()
	var previous_macro := SmaMacro.world(maxi(0, int(state["dayIndex"]) - 1),
		String(state["seed"]),SmaPresets.modifier(state,"rateOffset"))
	var current := SmaFx.rates(int(state["dayIndex"]), String(state["seed"]), macro)
	var previous := SmaFx.rates(maxi(0, int(state["dayIndex"]) - 1),
		String(state["seed"]), previous_macro)
	var rows: Array = []
	for entry in SmaFx.PAIRS:
		var pair_id := String(entry["id"])
		var rate_value := float(current.get(pair_id, 0.0))
		var previous_value := float(previous.get(pair_id, rate_value))
		var row: Dictionary = entry.duplicate(true)
		row["rate"] = rate_value
		row["changePct"] = SmaFormat.round_to((rate_value / previous_value - 1.0) * 100.0, 2) \
			if previous_value > 0.0 else 0.0
		rows.append(row)
	return rows


func buy_fx(pair_id: String, units: int) -> Dictionary:
	var rates := SmaFx.rates(int(state["dayIndex"]), String(state["seed"]), macro_world())
	var rate_value := float(rates.get(pair_id, 0.0))
	var fee := SmaFormat.round_to(rate_value * float(maxi(0, units)) * fee_bps / 10000.0, 2)
	return SmaFx.buy(state["account"], pair_id, rates, units, fee, int(state["dayIndex"]))


func sell_fx(pair_id: String, units: int) -> Dictionary:
	var rates := SmaFx.rates(int(state["dayIndex"]), String(state["seed"]), macro_world())
	var rate_value := float(rates.get(pair_id, 0.0))
	var fee := SmaFormat.round_to(rate_value * float(maxi(0, units)) * fee_bps / 10000.0, 2)
	return SmaFx.sell(state["account"], pair_id, rates, units, fee)


func fx_rows() -> Array:
	var rates := SmaFx.rates(int(state["dayIndex"]), String(state["seed"]), macro_world())
	var rows: Array = []
	for position in state["account"].get("fx", []):
		var pair_id := String(position.get("id", ""))
		var rate_value := float(rates.get(pair_id, position.get("currentRate", 0.0)))
		var units := float(position.get("units", 0))
		var value := units * rate_value
		var basis := float(position.get("costBasis", 0.0))
		var row: Dictionary = position.duplicate(true)
		row["currentRate"] = rate_value
		row["value"] = SmaFormat.round_to(value, 2)
		row["pnl"] = SmaFormat.round_to(value - basis, 2)
		row["pnlPct"] = SmaFormat.round_to((value - basis) / basis * 100.0, 2) \
			if basis > 0.0 else 0.0
		rows.append(row)
	return rows


func commodity_quotes() -> Array:
	var day := int(state["dayIndex"])
	var macro := macro_world()
	var previous_macro := SmaMacro.world(maxi(0, day - 1), String(state["seed"]),SmaPresets.modifier(state,"rateOffset"))
	return SmaCommodities.quotes(day, String(state["seed"]), macro, previous_macro)


func buy_commodity(commodity_id: String, qty: int) -> Dictionary:
	var definition := SmaCommodities.definition(commodity_id)
	if definition.is_empty():
		return {"ok": false, "error": "commodity.errorUnknown"}
	var current_price := SmaCommodities.price(definition, int(state["dayIndex"]),
		String(state["seed"]), macro_world())
	var fee := SmaFormat.round_to(current_price * float(maxi(0, qty)) * fee_bps / 10000.0, 2)
	return SmaCommodities.buy(state["account"], commodity_id, current_price, qty, fee,
		int(state["dayIndex"]))


func sell_commodity(commodity_id: String, qty: int) -> Dictionary:
	var definition := SmaCommodities.definition(commodity_id)
	if definition.is_empty():
		return {"ok": false, "error": "commodity.errorUnknown"}
	var current_price := SmaCommodities.price(definition, int(state["dayIndex"]),
		String(state["seed"]), macro_world())
	var fee := SmaFormat.round_to(current_price * float(maxi(0, qty)) * fee_bps / 10000.0, 2)
	return SmaCommodities.sell(state["account"], commodity_id, current_price, qty, fee)


func commodity_rows() -> Array:
	var rows: Array = []
	for position in state["account"].get("commodities", []):
		var definition := SmaCommodities.definition(String(position.get("id", "")))
		var current_price := SmaCommodities.price(definition, int(state["dayIndex"]),
			String(state["seed"]), macro_world())
		var qty := int(position.get("qty", 0))
		var value := current_price * float(qty)
		var basis := float(position.get("costBasis", 0.0))
		var row: Dictionary = position.duplicate(true)
		row["currentPrice"] = current_price
		row["value"] = SmaFormat.round_to(value, 2)
		row["pnl"] = SmaFormat.round_to(value - basis, 2)
		row["pnlPct"] = SmaFormat.round_to((value - basis) / basis * 100.0, 2) \
			if basis > 0.0 else 0.0
		rows.append(row)
	return rows


func crypto_quotes() -> Array:
	var day := int(state["dayIndex"])
	var macro := macro_world()
	var previous_macro := SmaMacro.world(maxi(0, day - 1), String(state["seed"]),SmaPresets.modifier(state,"rateOffset"))
	return SmaCrypto.quotes(day, String(state["seed"]), macro, previous_macro)


func buy_crypto(crypto_id: String, units: float) -> Dictionary:
	var definition := SmaCrypto.definition(crypto_id)
	if definition.is_empty():
		return {"ok": false, "error": "crypto.errorUnknown"}
	var current_price := SmaCrypto.price(definition, int(state["dayIndex"]),
		String(state["seed"]), macro_world())
	var fee := SmaFormat.round_to(current_price * maxf(0.0, units) * fee_bps / 10000.0, 2)
	return SmaCrypto.buy(state["account"], crypto_id, current_price, units, fee,
		int(state["dayIndex"]))


func sell_crypto(crypto_id: String, units: float) -> Dictionary:
	var definition := SmaCrypto.definition(crypto_id)
	if definition.is_empty():
		return {"ok": false, "error": "crypto.errorUnknown"}
	var current_price := SmaCrypto.price(definition, int(state["dayIndex"]),
		String(state["seed"]), macro_world())
	var fee := SmaFormat.round_to(current_price * maxf(0.0, units) * fee_bps / 10000.0, 2)
	return SmaCrypto.sell(state["account"], crypto_id, current_price, units, fee)


func crypto_rows() -> Array:
	var rows: Array = []
	for position in state["account"].get("crypto", []):
		var definition := SmaCrypto.definition(String(position.get("id", "")))
		var current_price := SmaCrypto.price(definition, int(state["dayIndex"]),
			String(state["seed"]), macro_world())
		var units := float(position.get("units", 0.0))
		var value := current_price * units
		var basis := float(position.get("costBasis", 0.0))
		var row: Dictionary = position.duplicate(true)
		row["currentPrice"] = current_price
		row["value"] = SmaFormat.round_to(value, 2)
		row["pnl"] = SmaFormat.round_to(value - basis, 2)
		row["pnlPct"] = SmaFormat.round_to((value - basis) / basis * 100.0, 2) \
			if basis > 0.0 else 0.0
		rows.append(row)
	return rows


# ---------------------------------------------------------------------------
# Persistence
# ---------------------------------------------------------------------------

func to_dict(pack_series: bool = false) -> Dictionary:
	var companies := {}
	for ticker in state["companies"].keys():
		var cs: Dictionary = state["companies"][ticker]
		companies[ticker] = {
			"fairValue": cs["fairValue"],
			"last": cs["last"],
			"prevClose": cs["prevClose"],
			"open": cs["open"],
			"high": cs["high"],
			"low": cs["low"],
			"volume": cs["volume"],
			"trades": cs["trades"],
			"inventory": cs["inventory"],
			"ema": cs["ema"],
			"series": cs["series"],
			"splitFactor": cs["splitFactor"],
			"capitalFactor": cs["capitalFactor"],
			"haltedUntilDay": cs["haltedUntilDay"],
			"delisted": cs["delisted"],
			"book": cs["book"].to_dict(),
		}
		if cs.has("haltReopenMultiplier"):
			companies[ticker]["haltReopenMultiplier"] = cs["haltReopenMultiplier"]
		if cs.has("lastEarnings") and cs["lastEarnings"] is Dictionary:
			companies[ticker]["lastEarnings"] = cs["lastEarnings"]
		if cs.has("flashDay"):
			companies[ticker]["flashDay"] = int(cs["flashDay"])
		if cs.has("breakoutSecond"):
			companies[ticker]["breakoutSecond"] = int(cs["breakoutSecond"])
	var saved := {
		"version": SAVE_VERSION,
		"seed": state["seed"],
		"openingPreview": state.get("openingPreview", false),
		"rivalCloseCache": state.get("rivalCloseCache", {}),
		"rngState": state["rngState"],
		"feeBps": fee_bps,
		"dayIndex": state["dayIndex"],
		"second": state["second"],
		"nextOrderId": state["nextOrderId"],
		"marketFactor": state["marketFactor"],
		"sectorFactors": state["sectorFactors"],
		"optionStyle": state.get("optionStyle", "european"),
		"etfTickers": state.get("etfTickers", SmaEtfs.tickers()),
		"companies": companies,
		"orders": state["orders"],
		"trades": _pack_market_trades(state["trades"]) if pack_series else state["trades"],
		"news": state.get("news", []),
		"newsSeq": int(state.get("newsSeq", 1)),
		"corporateActions": state.get("corporateActions", []),
		"catalystEffects": state.get("catalystEffects", {}),
		"rightsOfferings": state.get("rightsOfferings", []),
		"account": state["account"],
		"stats": state["stats"],
	}
	if pack_series:
		var packed := _pack_chart_series(companies)
		if not packed.is_empty():
			saved["packedSeries"] = packed
			for company: Dictionary in companies.values():
				company.erase("series")
	return saved


## Session day and second already encode both display strings. Store the tape's
## trade flags in the existing rows and rebuild the derived clock labels on load.
static func _pack_market_trades(trades: Array) -> Array:
	var packed: Array = []
	for trade: Dictionary in trades:
		if not trade.has("aggressor"):
			packed.append(trade)
			continue
		var row := trade.duplicate()
		var flags := 1 if row["aggressor"] == "buy" else 0
		flags |= 2 if row.get("isBlock", false) else 0
		flags |= 4 if row.get("passivePlayer", false) else 0
		row["flags"] = flags
		for field in ["date", "time", "aggressor", "isBlock", "passivePlayer"]:
			row.erase(field)
		packed.append(row)
	return packed


static func _normalize_market_trades(trades: Array) -> Array:
	var result: Array = []
	for raw: Variant in trades:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw.duplicate(true)
		var encoded: Variant = row.get("flags")
		if typeof(encoded) in [TYPE_INT, TYPE_FLOAT] and float(encoded) >= 0.0 \
				and float(encoded) <= 7.0 and float(encoded) == floorf(float(encoded)):
			var flags := int(encoded)
			row.erase("flags")
			row["aggressor"] = "buy" if flags & 1 else "sell"
			row["isBlock"] = (flags & 2) != 0
			if flags & 4:
				row["passivePlayer"] = true
		if row.get("aggressor") in ["buy", "sell"]:
			if not row.has("date"):
				row["date"] = SmaCalendar.iso_date(int(row.get("day", 0)))
			if not row.has("time"):
				row["time"] = SmaCalendar.session_clock(int(row.get("second", 0)))
			row["isBlock"] = bool(row.get("isBlock", false))
		result.append(row)
	return result


static func _pack_chart_series(companies: Dictionary) -> Dictionary:
	var series := {}
	for ticker in companies:
		series[ticker] = companies[ticker]["series"]
	# Variant encoding preserves candle prices and volumes and avoids converting
	# every OHLC value to decimal text on the autosave path.
	var raw := var_to_bytes(series)
	if raw.is_empty() or raw.size() > MAX_PACKED_SERIES_BYTES:
		return {}
	var compressed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	if compressed.is_empty() or compressed.size() >= raw.size():
		return {}
	return {"bytes": raw.size(), "zstd": Marshalls.raw_to_base64(compressed)}


static func _unpack_chart_series(packed: Variant, companies: Dictionary) -> Dictionary:
	if not packed is Dictionary or typeof(packed.get("bytes")) not in [TYPE_INT, TYPE_FLOAT] \
			or not packed.get("zstd") is String:
		return {}
	var raw_size: float = packed["bytes"]
	var encoded: String = packed["zstd"]
	if raw_size <= 0 or raw_size > MAX_PACKED_SERIES_BYTES or raw_size != floorf(raw_size) \
			or encoded.is_empty() or encoded.length() > 4 * ceili(raw_size / 3.0):
		return {}
	var compressed := Marshalls.base64_to_raw(encoded)
	if compressed.is_empty():
		return {}
	var raw := compressed.decompress(int(raw_size), FileAccess.COMPRESSION_ZSTD)
	if raw.size() != int(raw_size):
		return {}
	var series: Variant = bytes_to_var(raw)
	if not series is Dictionary or series.size() != companies.size():
		return {}
	for ticker in companies:
		if not series.get(ticker) is Dictionary:
			return {}
	return series


static func from_dict(data: Dictionary) -> SmaExchange:
	if data.get("version") != SAVE_VERSION or typeof(data.get("companies")) != TYPE_DICTIONARY:
		return null
	var saved_companies: Dictionary = data["companies"]
	var account_data: Variant = data.get("account")
	if typeof(account_data) != TYPE_DICTIONARY or not account_data.has("cash") \
			or saved_companies.is_empty():
		return null
	for key in ["sectorFactors", "stats", "rngState"]:
		if typeof(data.get(key, {})) != TYPE_DICTIONARY:
			return null
	for key in ["orders", "trades", "news", "corporateActions", "rightsOfferings"]:
		var records: Variant = data.get(key, [])
		if typeof(records) != TYPE_ARRAY:
			return null
		for record in records:
			if typeof(record) != TYPE_DICTIONARY:
				return null
	for key in ["positions", "shorts"]:
		var positions: Variant = account_data.get(key, {})
		if typeof(positions) != TYPE_DICTIONARY:
			return null
		for position in positions.values():
			if not _valid_stock_position(position, "avgPrice" if key == "shorts" else "avgCost"):
				return null
	for key in ["trades", "equityHistory", "dividends", "adjustments", "options",
			"optionTrades", "futures", "futuresTrades", "bonds", "fx", "commodities", "crypto",
			"replayHistory"]:
		var rows: Variant = account_data.get(key, [])
		if typeof(rows) != TYPE_ARRAY:
			return null
		for row in rows:
			if typeof(row) != TYPE_DICTIONARY:
				return null
	for company in saved_companies.values():
		if typeof(company) != TYPE_DICTIONARY or typeof(company.get("book", {})) != TYPE_DICTIONARY \
				or typeof(company.get("series", {})) != TYPE_DICTIONARY:
			return null
		if not SmaOrderBook.is_valid_snapshot(company.get("book", {})):
			return null
	for order in data.get("orders", []):
		if not order.has("ticker") or not order.has("id"):
			return null
	for key in ["cash", "fees", "realizedPnl"]:
		if typeof(account_data.get(key, 0.0)) not in [TYPE_INT, TYPE_FLOAT]:
			return null
	if typeof(data.get("seed", "")) != TYPE_STRING \
			or typeof(data.get("openingPreview", false)) != TYPE_BOOL:
		return null
	var packed_series := {}
	if data.has("packedSeries"):
		packed_series = _unpack_chart_series(data["packedSeries"], saved_companies)
		if packed_series.is_empty():
			return null
	var seed_value := String(data.get("seed", "sim-exchange-v1"))
	var cash := float(account_data.get("cash", START_CASH))
	var engine := SmaExchange.new(seed_value, cash)
	if not saved_companies.keys().any(func(ticker): return engine.state["companies"].has(ticker)):
		return null
	for key in ["positions", "shorts"]:
		for ticker in account_data.get(key, {}):
			if not engine.state["companies"].has(ticker):
				return null
	for point in account_data.get("replayHistory", []):
		if typeof(point.get("day")) not in [TYPE_INT, TYPE_FLOAT] \
				or typeof(point.get("equity")) not in [TYPE_INT, TYPE_FLOAT] \
				or typeof(point.get("marks")) != TYPE_DICTIONARY:
			return null
		for key in ["positions", "shorts"]:
			if typeof(point.get(key)) != TYPE_DICTIONARY:
				return null
			for position in point[key].values():
				if not _valid_stock_position(position, "avgPrice" if key == "shorts" else "avgCost"):
					return null
	engine.fee_bps = float(data.get("feeBps", FEE_BPS))
	engine.state["quotes"] = {}
	engine._dirty_liquidity.clear()
	engine._resting_dirty.clear()
	engine._has_conditional = false
	engine._has_pending = false
	engine.state["rngState"] = data.get("rngState", engine.state["rngState"])
	engine.state["openingPreview"] = data.get("openingPreview", false)
	engine.state["rivalCloseCache"] = SmaRivals.normalize_cache(data.get("rivalCloseCache"),
		int(data.get("dayIndex", 0)), seed_value)
	engine.state["dayIndex"] = int(data.get("dayIndex", 0))
	engine.state["second"] = int(data.get("second", 0))
	engine.state["nextOrderId"] = int(data.get("nextOrderId", 1))
	engine.state["marketFactor"] = float(data.get("marketFactor", 0.0))
	engine.state["optionStyle"] = "american" \
		if String(data.get("optionStyle", "european")) == "american" else "european"
	var factors: Dictionary = data.get("sectorFactors", {})
	for sector in factors.keys():
		if engine.state["sectorFactors"].has(sector):
			engine.state["sectorFactors"][sector] = float(factors[sector])
	engine.state["orders"] = data.get("orders", []).duplicate(true)
	engine.state["trades"] = _normalize_market_trades(data.get("trades", []))
	engine.state["news"] = data.get("news", []).duplicate(true)
	engine.state["newsToday"] = engine.state["news"].filter(
		func(item: Dictionary): return int(item.get("day", -1)) == int(engine.state["dayIndex"]))
	engine.state["newsSeq"] = int(data.get("newsSeq", 1))
	engine.state["corporateActions"] = data.get("corporateActions", []).duplicate(true)
	var raw_effects: Variant = data.get("catalystEffects", {})
	if raw_effects is Dictionary:
		for ticker in raw_effects:
			var effect: Variant = raw_effects[ticker]
			if effect is Dictionary and engine.state["companies"].has(ticker):
				engine.state["catalystEffects"][ticker] = {
					"untilDay": int(effect.get("untilDay", -1)),
					"spreadMult": clampf(float(effect.get("spreadMult", 1.0)), 1.0, 8.0),
					"depthMult": clampf(float(effect.get("depthMult", 1.0)), 0.1, 1.0),
					"askDepthMult": clampf(float(effect.get("askDepthMult", 1.0)), 0.1, 1.0),
					"borrowAdd": clampf(float(effect.get("borrowAdd", 0.0)), 0.0, 1.0),
				}
	engine.state["rightsOfferings"] = data.get("rightsOfferings", []).duplicate(true)
	var saved_account: Dictionary = account_data.duplicate(true)
	var defaults: Dictionary = engine.state["account"]
	for key in defaults.keys():
		if not saved_account.has(key):
			saved_account[key] = defaults[key]
	engine.state["account"] = SmaMargin.normalize_account(saved_account)
	engine.state["stats"] = data.get("stats", engine.state["stats"]).duplicate(true)
	for ticker in engine.state["companies"].keys():
		var cs: Dictionary = engine.state["companies"][ticker]
		var saved: Dictionary = saved_companies.get(ticker, {})
		if saved.is_empty():
			continue
		for key in ["fairValue", "last", "prevClose", "open", "high", "low",
				"volume", "trades", "inventory", "ema", "splitFactor",
				"capitalFactor", "delisted"]:
			if saved.has(key):
				cs[key] = saved[key]
		var until: Variant = saved.get("haltedUntilDay")
		var multiplier: Variant = saved.get("haltReopenMultiplier")
		if typeof(until) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(until)) and float(until) >= 0.0:
			cs["haltedUntilDay"] = int(until)
			if typeof(multiplier) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(multiplier)) \
					and float(multiplier) >= 0.78 and float(multiplier) <= 1.24:
				cs["haltReopenMultiplier"] = float(multiplier)
		if saved.has("lastEarnings") and saved["lastEarnings"] is Dictionary:
			cs["lastEarnings"] = saved["lastEarnings"].duplicate(true)
		if saved.has("flashDay"):
			cs["flashDay"] = int(saved["flashDay"])
		var breakout: Variant = saved.get("breakoutSecond")
		if typeof(breakout) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(breakout)) \
				and float(breakout) >= 0.0 and float(breakout) <= float(engine.state["second"]):
			cs["breakoutSecond"] = int(breakout)
		cs["series"] = packed_series[ticker] if packed_series.has(ticker) \
			else saved.get("series", SmaMinuteSeries.create())
		if int(engine.state["dayIndex"]) == 0:
			_normalize_first_session_close(cs)
		var book := SmaOrderBook.new(ticker)
		var book_data: Dictionary = saved.get("book", {})
		if book_data.is_empty():
			engine.refresh_liquidity(ticker)
		else:
			book.restore(book_data)
			cs["book"] = book
	for order in engine.state["orders"]:
		if not engine.is_live_order(order):
			continue
		if String(order.get("status", "")) == "pending":
			engine._has_pending = true
			continue
		elif ["stop", "stopLimit", "trailing"].has(String(order.get("type", ""))):
			engine._has_conditional = true
		if String(order.get("type", "")) != "limit":
			continue
		var cs: Dictionary = engine.state["companies"].get(String(order["ticker"]), {})
		if cs.is_empty():
			continue
		cs["book"].add_resting({
			"id": String(order["id"]),
			"side": engine.book_side_for_order(order),
			"price": float(order.get("limitPrice", 0.0)),
			"remaining": int(order.get("qty", 0)) - int(order.get("filledQty", 0)),
			"owner": String(order.get("owner", "")),
			"action": String(order.get("action", "")),
		})
	engine._refresh_session_drifts()
	return engine


static func _normalize_first_session_close(company: Dictionary) -> void:
	var daily: Variant = company["series"].get("daily", [])
	if not daily is Array or daily.size() < 2:
		return
	var latest: Variant = daily[-1]
	var penultimate: Variant = daily[-2]
	if latest is Dictionary and penultimate is Dictionary and latest.get("d") == SmaCalendar.iso_date(-1) \
			and float(latest.get("c", 0.0)) > 0.0 \
			and is_equal_approx(float(company["prevClose"]), float(penultimate.get("c", -1.0))):
		# Old saves used the second-to-last historical candle as the opening reference.
		company["prevClose"] = float(latest["c"])


static func _valid_stock_position(position: Variant, cost_key: String) -> bool:
	if typeof(position) != TYPE_DICTIONARY:
		return false
	var qty: Variant = position.get("qty")
	var cost: Variant = position.get(cost_key)
	return typeof(qty) in [TYPE_INT, TYPE_FLOAT] and typeof(cost) in [TYPE_INT, TYPE_FLOAT] \
		and is_finite(float(qty)) and float(qty) >= 0.0 and floorf(float(qty)) == float(qty) \
		and is_finite(float(cost)) and float(cost) >= 0.0


static func _finite(value: Variant) -> bool:
	if value == null:
		return false
	var number := float(value)
	return is_finite(number)
