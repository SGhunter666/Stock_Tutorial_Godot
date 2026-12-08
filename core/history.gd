## Historical replay lab: synthetic scenario daily bars expanded into eight intraday
## ticks, with an account fully isolated from the academy simulation. Only data
## up to the current day/tick is ever exposed.
class_name SmaHistoryService
extends RefCounted

const CATALOG_PATH := "res://data/history/catalog.json"
const DATASET_DIR := "res://data/history"
const TICKS_PER_DAY := 8
const VOLUME_WEIGHTS := [0.18, 0.12, 0.10, 0.08, 0.09, 0.11, 0.14, 0.18]

var catalog: Dictionary = {}
var _datasets: Dictionary = {}
var runs: Dictionary = {}
var legacy_runs: Dictionary = {}
var best_records: Dictionary = {}


func _init() -> void:
	load_catalog()


func load_catalog() -> bool:
	var file := FileAccess.open(CATALOG_PATH, FileAccess.READ)
	if file == null:
		push_error("SmaHistory: missing catalog %s" % CATALOG_PATH)
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("SmaHistory: malformed catalog")
		return false
	catalog = parsed
	return true


func scenarios() -> Array:
	return catalog.get("scenarios", [])


func scenario(scenario_id: String) -> Dictionary:
	for entry in scenarios():
		if String(entry.get("id", "")) == scenario_id:
			return entry
	return {}


func load_dataset(scenario_id: String) -> Dictionary:
	if _datasets.has(scenario_id):
		return _datasets[scenario_id]
	var entry := scenario(scenario_id)
	if entry.is_empty():
		return {}
	var path := "%s/%s.json" % [DATASET_DIR, scenario_id]
	var gzip_path := path + ".gz"
	var json_text: String
	if FileAccess.file_exists(gzip_path):
		path = gzip_path
		var compressed := FileAccess.get_file_as_bytes(path)
		var decompressed := compressed.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		if decompressed.is_empty():
			push_error("SmaHistory: cannot decompress %s" % path)
			return {}
		json_text = decompressed.get_string_from_utf8()
	else:
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			push_error("SmaHistory: cannot open %s" % path)
			return {}
		json_text = file.get_as_text()
	var parsed: Variant = JSON.parse_string(json_text)
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("tickers"):
		push_error("SmaHistory: malformed dataset %s" % path)
		return {}
	_datasets[scenario_id] = parsed
	return parsed


func dataset_loaded(scenario_id: String) -> bool:
	return _datasets.has(scenario_id)


func create_run(scenario_id: String, start_cash: float = -1.0,
		daily_mode: bool = false) -> Dictionary:
	var cash := start_cash
	if cash < 0.0:
		cash = float(catalog.get("startCash", 10000))
	var dataset := load_dataset(scenario_id)
	var max_index := bar_count(dataset) - 1
	var warmup := mini(int(catalog.get("warmupDays", 20)), maxi(0, max_index))
	var first_tick := TICKS_PER_DAY - 1 if daily_mode else 0
	return {
		"scenarioId": scenario_id,
		"dataVersion": String(dataset.get("dataVersion", "")),
		"dayIndex": warmup,
		"startIndex": warmup,
		"tick": first_tick,
		"startTick": first_tick,
		"dailyMode": daily_mode,
		"selectedTicker": "",
		"account": _create_account(cash),
		"equityHistory": [{"day": warmup, "tick": first_tick, "equity": cash}],
	}


func ensure_run(scenario_id: String, dataset: Dictionary,
		daily_mode: bool = false) -> Dictionary:
	if not runs.has(scenario_id):
		runs[scenario_id] = create_run(scenario_id, -1.0, daily_mode)
	var run: Dictionary = runs[scenario_id]
	var max_index := maxi(0, bar_count(dataset) - 1)
	run["dayIndex"] = clampi(int(run.get("dayIndex", 0)), 0, max_index)
	run["startIndex"] = clampi(int(run.get("startIndex", 0)), 0, int(run["dayIndex"]))
	run["tick"] = clampi(int(run.get("tick", 0)), 0, TICKS_PER_DAY - 1)
	run["startTick"] = clampi(int(run.get("startTick", 0)), 0, TICKS_PER_DAY - 1)
	run["dailyMode"] = bool(run.get("dailyMode", int(run["tick"]) == TICKS_PER_DAY - 1))
	run["account"] = _normalize_account(run.get("account", {}))
	if not run.has("equityHistory"):
		run["equityHistory"] = [{"day": int(run["startIndex"]),
			"equity": float(run["account"]["initialCash"])}]
	return run


func reset_run(scenario_id: String, daily_mode: bool = false) -> Dictionary:
	runs[scenario_id] = create_run(scenario_id, -1.0, daily_mode)
	return runs[scenario_id]


func run(scenario_id: String) -> Dictionary:
	return runs.get(scenario_id, {})


func set_daily_mode(scenario_id: String, enabled: bool) -> void:
	if runs.has(scenario_id):
		runs[scenario_id]["dailyMode"] = enabled


func _create_account(cash: float) -> Dictionary:
	return {"cash": cash, "initialCash": cash, "positions": {}, "shorts": {}, "trades": [],
		"realizedPnl": 0.0, "fees": 0.0}


func _normalize_account(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return _create_account(float(catalog.get("startCash", 10000)))
	var account: Dictionary = raw
	for key in ["cash", "initialCash", "realizedPnl", "fees"]:
		if not account.has(key) or not is_finite(float(account[key])):
			account[key] = 0.0
	for key in ["positions", "shorts"]:
		if typeof(account.get(key)) != TYPE_DICTIONARY:
			account[key] = {}
	if not account.has("trades") or typeof(account["trades"]) != TYPE_ARRAY:
		account["trades"] = []
	return account


# ---------------------------------------------------------------------------
# Data helpers
# ---------------------------------------------------------------------------

static func bar_count(dataset: Dictionary) -> int:
	var tickers: Array = dataset.get("tickers", [])
	if tickers.is_empty():
		return 0
	return tickers[0].get("bars", []).size()


static func ticker_data(dataset: Dictionary, symbol: String) -> Dictionary:
	for ticker in dataset.get("tickers", []):
		if String(ticker.get("symbol", "")) == symbol:
			return ticker
	return {}


static func bars_for(dataset: Dictionary, symbol: String) -> Array:
	return ticker_data(dataset, symbol).get("bars", [])


static func current_date(dataset: Dictionary, day_index: int) -> String:
	var tickers: Array = dataset.get("tickers", [])
	if tickers.is_empty():
		return ""
	var bars: Array = tickers[0].get("bars", [])
	if day_index < 0 or day_index >= bars.size():
		return ""
	return String(bars[day_index][0])


static func _hash_string(value: String) -> int:
	var hash_value := 2166136261
	var bytes := value.to_utf16_buffer()
	var index := 0
	while index + 1 < bytes.size():
		var code: int = bytes[index] | (bytes[index + 1] << 8)
		hash_value = (hash_value ^ code) & 0xFFFFFFFF
		hash_value = (hash_value * 16777619) & 0xFFFFFFFF
		index += 2
	return hash_value


static func _imul(a: int, b: int) -> int:
	var al: int = a & 0xFFFF
	var ah: int = (a >> 16) & 0xFFFF
	var bl: int = b & 0xFFFF
	var bh: int = (b >> 16) & 0xFFFF
	return (al * bl + (((ah * bl + al * bh) & 0xFFFF) << 16)) & 0xFFFFFFFF


static func _noise(hash_value: int, salt: int) -> float:
	var mix := (hash_value ^ (salt * 2654435761)) & 0xFFFFFFFF
	var mixed := _imul(mix, 2654435761)
	return float(mixed) / 4294967295.0 * 2.0 - 1.0


static func _round(value: float, digits: int = 2) -> float:
	return SmaFormat.round_to(value, digits)


static func intraday_path(bar: Array, symbol: String) -> Array:
	var open_price := float(bar[1])
	var high := float(bar[2])
	var low := float(bar[3])
	var close := float(bar[4])
	if not is_finite(high) or not is_finite(low) or high <= low:
		var flat: Array = []
		for index in TICKS_PER_DAY:
			flat.append(_round(open_price))
		return flat
	var hash_value := _hash_string("%s|%s" % [symbol, bar[0]])
	var high_first := (hash_value & 1) == 0
	var anchors := [
		{"tick": 0, "price": open_price},
		{"tick": 2, "price": high if high_first else low},
		{"tick": 5, "price": low if high_first else high},
		{"tick": TICKS_PER_DAY - 1, "price": close},
	]
	var path: Array = []
	for tick in TICKS_PER_DAY:
		var right: Dictionary = anchors[anchors.size() - 1]
		for anchor in anchors:
			if int(anchor["tick"]) >= tick:
				right = anchor
				break
		var left: Dictionary = anchors[0]
		for anchor in anchors:
			if int(anchor["tick"]) <= tick:
				left = anchor
		var span := int(right["tick"]) - int(left["tick"])
		var ratio := float(tick - int(left["tick"])) / float(span) if span > 0 else 0.0
		var price := float(left["price"]) + (float(right["price"]) - float(left["price"])) * ratio
		if tick != int(left["tick"]):
			price += _noise(hash_value, tick + 11) * (high - low) * 0.06
		path.append(_round(clampf(price, low, high), 4))
	path[0] = _round(open_price, 4)
	path[2] = _round(float(anchors[1]["price"]), 4)
	path[5] = _round(float(anchors[2]["price"]), 4)
	path[TICKS_PER_DAY - 1] = _round(close, 4)
	return path


static func intraday_bar(bar: Array, symbol: String, tick: int = 0) -> Dictionary:
	var path := intraday_path(bar, symbol)
	var index := clampi(tick, 0, TICKS_PER_DAY - 1)
	var prices := path.slice(0, index + 1)
	var share := 0.0
	for i in range(index + 1):
		share += float(VOLUME_WEIGHTS[i])
	var high := -INF
	var low := INF
	for price in prices:
		high = maxf(high, float(price))
		low = minf(low, float(price))
	return {"d": bar[0], "o": float(path[0]), "h": high, "l": low,
		"c": float(path[index]), "v": int(round(float(bar[5] if bar.size() > 5 else 0) * share)),
		"tick": index}


static func quote_at_tick(dataset: Dictionary, symbol: String, day_index: int,
		tick: int = 0) -> Dictionary:
	var bars := bars_for(dataset, symbol)
	if day_index < 0 or day_index >= bars.size():
		return {}
	var bar: Array = bars[day_index]
	var intraday := intraday_bar(bar, symbol, tick)
	var prev_close := float((bars[day_index - 1] if day_index > 0 else bar)[4])
	var last := float(intraday["c"])
	return {
		"symbol": symbol, "date": bar[0], "open": intraday["o"], "high": intraday["h"],
		"low": intraday["l"], "last": last, "prevClose": prev_close,
		"volume": intraday["v"], "tick": intraday["tick"],
		"changePct": ((last - prev_close) / prev_close * 100.0) if prev_close > 0.0 else 0.0,
		"bid": maxf(0.01, _round(last - 0.01)), "ask": _round(last + 0.01),
	}


static func quotes_at_tick(dataset: Dictionary, day_index: int, tick: int = 0) -> Dictionary:
	var result := {}
	for ticker in dataset.get("tickers", []):
		var symbol := String(ticker.get("symbol", ""))
		result[symbol] = quote_at_tick(dataset, symbol, day_index, tick)
	return result


static func quote_at(dataset: Dictionary, symbol: String, day_index: int) -> Dictionary:
	var bars := bars_for(dataset, symbol)
	if day_index < 0 or day_index >= bars.size():
		return {}
	var bar: Array = bars[day_index]
	var prev_close := float((bars[day_index - 1] if day_index > 0 else bar)[4])
	return {"symbol": symbol, "date": bar[0], "open": float(bar[1]), "high": float(bar[2]),
		"low": float(bar[3]), "last": float(bar[4]), "prevClose": prev_close,
		"volume": float(bar[5] if bar.size() > 5 else 0),
		"changePct": ((float(bar[4]) - prev_close) / prev_close * 100.0) if prev_close > 0.0 else 0.0}


# ---------------------------------------------------------------------------
# Candles
# ---------------------------------------------------------------------------

static func _clock_text(minutes: int) -> String:
	return "%02d:%02d" % [int(minutes / 60.0), minutes % 60]


static func _week_key(date_text: String) -> String:
	var parsed := Time.get_datetime_dict_from_datetime_string(date_text + "T00:00:00", true)
	var weekday := int(parsed["weekday"])
	var offset := (weekday + 6) % 7
	var unix := Time.get_unix_time_from_datetime_dict(parsed) - offset * 86400
	return Time.get_datetime_string_from_unix_time(unix).substr(0, 10)


static func aggregate_by_period(candles: Array, timeframe: String) -> Array:
	var output: Array = []
	for candle in candles:
		var key := ""
		if timeframe == "1w":
			key = _week_key(String(candle["d"]))
		elif timeframe == "1mo":
			key = String(candle["d"]).substr(0, 7)
		else:
			key = String(candle["d"]).substr(0, 4)
		if not output.is_empty() and String(output[-1].get("key", "")) == key:
			var last: Dictionary = output[-1]
			last["h"] = maxf(float(last["h"]), float(candle["h"]))
			last["l"] = minf(float(last["l"]), float(candle["l"]))
			last["c"] = candle["c"]
			last["v"] = int(last.get("v", 0)) + int(candle.get("v", 0))
			last["end"] = candle["d"]
		else:
			output.append({"key": key, "d": candle["d"], "end": candle["d"],
				"o": candle["o"], "h": candle["h"], "l": candle["l"],
				"c": candle["c"], "v": candle.get("v", 0)})
	return output


static func history_candles(dataset: Dictionary, symbol: String, day_index: int,
		tick: int, timeframe: String, current_price: float) -> Dictionary:
	var bars := bars_for(dataset, symbol)
	if bars.is_empty():
		return {"candles": [], "labels": [], "intraday": false}
	if not ["1d", "1w", "1mo", "1y"].has(timeframe):
		return {"candles": [], "labels": [], "intraday": false}
	var completed: Array = []
	for index in mini(day_index, bars.size()):
		var bar: Array = bars[index]
		completed.append({"d": bar[0], "end": bar[0], "o": bar[1], "h": bar[2],
			"l": bar[3], "c": bar[4], "v": bar[5] if bar.size() > 5 else 0})
	if day_index < bars.size():
		var partial := intraday_bar(bars[day_index], symbol, tick)
		completed.append({"d": partial["d"], "end": partial["d"], "o": partial["o"],
			"h": partial["h"], "l": partial["l"], "c": partial["c"], "v": partial["v"]})
	var candles2: Array
	if timeframe == "1d":
		candles2 = completed
	else:
		candles2 = aggregate_by_period(completed, timeframe)
	var labels2 := ["", ""]
	if not candles2.is_empty():
		labels2 = [String(candles2[0].get("d", "")),
			String(candles2[-1].get("end", candles2[-1].get("d", "")))]
	return {"candles": candles2, "labels": labels2, "intraday": false}


static func _session_clock_text(tick: int) -> String:
	var minutes := 9 * 60 + 30 + clampi(tick, 0, TICKS_PER_DAY - 1) * 48
	return _clock_text(minutes)


# ---------------------------------------------------------------------------
# Run progression and trading
# ---------------------------------------------------------------------------

func advance_tick(scenario_id: String, dataset: Dictionary) -> Dictionary:
	var run_data := ensure_run(scenario_id, dataset)
	var tick := int(run_data["tick"]) + 1
	var day_closed := false
	var reached_end := false
	if tick >= TICKS_PER_DAY:
		day_closed = true
		var max_index := bar_count(dataset) - 1
		if int(run_data["dayIndex"]) >= max_index:
			tick = TICKS_PER_DAY - 1
			reached_end = true
		else:
			_record_equity(run_data, dataset)
			run_data["dayIndex"] = int(run_data["dayIndex"]) + 1
			tick = 0
	run_data["tick"] = tick
	return {"run": run_data, "dayClosed": day_closed, "reachedEnd": reached_end}


func advance_day(scenario_id: String, dataset: Dictionary,
		daily_mode: bool = false) -> Dictionary:
	var run_data := ensure_run(scenario_id, dataset)
	var max_index := bar_count(dataset) - 1
	if int(run_data["dayIndex"]) >= max_index:
		return {"run": run_data, "reachedEnd": true}
	run_data["dailyMode"] = daily_mode
	var next_index := mini(max_index, int(run_data["dayIndex"]) + 1)
	run_data["dayIndex"] = next_index
	run_data["tick"] = TICKS_PER_DAY - 1 if daily_mode else 0
	_record_equity(run_data, dataset)
	return {"run": run_data, "reachedEnd": next_index >= max_index}


func advance_to_event(scenario_id: String, dataset: Dictionary,
		daily_mode: bool = false) -> Dictionary:
	var run_data := ensure_run(scenario_id, dataset)
	var entry := scenario(scenario_id)
	var date := current_date(dataset, int(run_data["dayIndex"]))
	var target := ""
	for event in entry.get("events", []):
		if String(event.get("date", "")) > date:
			target = String(event["date"])
			break
	if target == "":
		return {"run": run_data, "reachedEnd": true}
	var bars := bars_for(dataset, String(dataset.get("tickers", [{}])[0].get("symbol", "")))
	for index in bars.size():
		if String(bars[index][0]) >= target:
			run_data["dayIndex"] = index
			run_data["dailyMode"] = daily_mode
			run_data["tick"] = TICKS_PER_DAY - 1 if daily_mode else 0
			_record_equity(run_data, dataset)
			return {"run": run_data, "reachedEnd": false}
	return {"run": run_data, "reachedEnd": true}


func trade(scenario_id: String, dataset: Dictionary, payload: Dictionary) -> Dictionary:
	var run_data := ensure_run(scenario_id, dataset)
	var symbol := String(payload.get("symbol", "")).to_upper()
	var side := String(payload.get("side", ""))
	var qty := int(floor(float(payload.get("qty", 0))))
	var tick := int(run_data["tick"])
	if qty <= 0 or not ["buy", "sell", "short", "cover"].has(side) or int(payload.get("tick", tick)) != tick:
		return {"ok": false, "error": "history.invalid"}
	if symbol == String(dataset.get("benchmark", "SMA-MKT")):
		return {"ok": false, "error": "error.benchmarkNotTradable"}
	var quote := quote_at_tick(dataset, symbol, int(run_data["dayIndex"]), tick)
	if quote.is_empty():
		return {"ok": false, "error": "history.noData"}
	var account: Dictionary = run_data["account"]
	var price := float(quote["last"])
	var fee := float(catalog.get("fee", 1))
	var gross := qty * price
	var is_short := side in ["short", "cover"]
	var opening := side in ["buy", "short"]
	var book: Dictionary = account["shorts" if is_short else "positions"]
	var position: Dictionary = book.get(symbol, {})
	var held := int(position.get("qty", 0))
	var realized := 0.0
	var cash_change := 0.0
	if opening:
		var other: Dictionary = account["positions" if is_short else "shorts"]
		if other.has(symbol):
			return {"ok": false, "error": "history.oppositePosition"}
		if is_short:
			var long_margin := _book_value(account["positions"], dataset, int(run_data["dayIndex"]), tick) * 0.5
			var collateral := _book_value(book, dataset, int(run_data["dayIndex"]), tick) * 0.5
			if equity(scenario_id, dataset) - long_margin - collateral + 1e-9 < gross * 0.5 + fee:
				return {"ok": false, "error": "history.shortMargin"}
			# Net proceeds per share include opening commissions, as long cost basis does.
			position["avgPrice"] = (float(position.get("avgPrice", 0.0)) * held + gross - fee) / (held + qty)
			cash_change = gross - fee
		else:
			var locked_short := _book_value(account["shorts"], dataset, int(run_data["dayIndex"]), tick) * 1.5
			if gross + fee > float(account["cash"]) - locked_short + 1e-9:
				return {"ok": false, "error": "history.insufficientCash"}
			position["costBasis"] = float(position.get("costBasis", 0.0)) + gross + fee
			cash_change = -gross - fee
		position["qty"] = held + qty
	else:
		if held < qty:
			return {"ok": false, "error": "history.insufficientShort" if is_short else "history.insufficientShares"}
		if is_short:
			cash_change = -gross - fee
			realized = qty * float(position["avgPrice"]) + cash_change
		else:
			var cost := float(position["costBasis"]) * qty / held
			cash_change = gross - fee
			realized = cash_change - cost
			position["costBasis"] = maxf(0.0, float(position["costBasis"]) - cost)
		position["qty"] = held - qty
	if int(position["qty"]) > 0:
		book[symbol] = position
	else:
		book.erase(symbol)
	account["cash"] = SmaFormat.round_to(float(account["cash"]) + cash_change, 2)
	account["fees"] = SmaFormat.round_to(float(account["fees"]) + fee, 2)
	account["realizedPnl"] = SmaFormat.round_to(float(account["realizedPnl"]) + realized, 2)
	account["trades"].append(_trade_record(symbol, side, qty, price, fee, realized,
		int(run_data["dayIndex"]), tick, String(quote["date"])))
	if account["trades"].size() > 400:
		account["trades"] = account["trades"].slice(account["trades"].size() - 400)
	run_data["selectedTicker"] = symbol
	return {"ok": true, "run": run_data, "price": price, "fee": fee}


func _trade_record(symbol: String, side: String, qty: int, price: float, fee: float,
		realized: float, day: int, tick: int, date: String) -> Dictionary:
	return {"symbol": symbol, "side": side, "qty": qty,
		"price": SmaFormat.round_to(price, 4), "fee": fee,
		"realized": SmaFormat.round_to(realized, 2), "day": day, "tick": tick,
		"date": date, "time": _session_clock_text(tick)}


func equity(scenario_id: String, dataset: Dictionary) -> float:
	var run_data := ensure_run(scenario_id, dataset)
	var account: Dictionary = run_data["account"]
	var day := int(run_data["dayIndex"])
	var tick := int(run_data["tick"])
	var value := float(account["cash"]) + _book_value(account["positions"], dataset, day, tick)
	value -= _book_value(account["shorts"], dataset, day, tick)
	return SmaFormat.round_to(value, 2)


func available_cash(scenario_id: String, dataset: Dictionary) -> float:
	var run_data := ensure_run(scenario_id, dataset)
	var account: Dictionary = run_data["account"]
	var day := int(run_data["dayIndex"])
	var tick := int(run_data["tick"])
	var locked_short := _book_value(account["shorts"], dataset, day, tick) * 1.5
	return maxf(0.0, SmaFormat.round_to(float(account["cash"]) - locked_short, 2))


func _book_value(book: Dictionary, dataset: Dictionary, day: int, tick: int) -> float:
	var value := 0.0
	for symbol in book:
		var quote := quote_at_tick(dataset, String(symbol), day, tick)
		value += int(book[symbol]["qty"]) * float(quote.get("last", 0.0))
	return value


func position_rows(scenario_id: String, dataset: Dictionary) -> Array:
	var run_data := ensure_run(scenario_id, dataset)
	var account: Dictionary = run_data["account"]
	var rows: Array = []
	for book in ["positions", "shorts"]:
		var is_short: bool = book == "shorts"
		for symbol in account[book]:
			var position: Dictionary = account[book][symbol]
			var quote := quote_at_tick(dataset, String(symbol), int(run_data["dayIndex"]), int(run_data["tick"]))
			var qty := int(position["qty"])
			var last := float(quote.get("last", 0.0))
			var avg_cost := float(position["avgPrice"]) if is_short else float(position["costBasis"]) / maxi(1, qty)
			rows.append({"symbol": symbol, "side": "short" if is_short else "long", "qty": qty,
				"avgCost": avg_cost, "last": last, "marketValue": SmaFormat.round_to(qty * last, 2),
				"unrealized": SmaFormat.round_to(qty * (avg_cost - last if is_short else last - avg_cost), 2)})
	rows.sort_custom(func(a, b): return float(a["marketValue"]) > float(b["marketValue"]))
	return rows


func summary(scenario_id: String, dataset: Dictionary) -> Dictionary:
	var run_data := ensure_run(scenario_id, dataset)
	var account: Dictionary = run_data["account"]
	var current_equity := equity(scenario_id, dataset)
	var initial := float(account["initialCash"])
	var return_pct := ((current_equity - initial) / initial * 100.0) if initial > 0.0 else 0.0
	var benchmark_pct := _benchmark_return(run_data, dataset)
	var peak := initial
	var max_drawdown := 0.0
	for point in run_data.get("equityHistory", []):
		var value := float(point.get("equity", initial))
		peak = maxf(peak, value)
		if peak > 0.0:
			max_drawdown = maxf(max_drawdown, (peak - value) / peak * 100.0)
	var wins := 0
	var closed := 0
	for trade in account["trades"]:
		if String(trade.get("side", "")) in ["sell", "cover"]:
			closed += 1
			if float(trade.get("realized", 0.0)) > 0.0:
				wins += 1
	return {
		"equity": current_equity, "cash": float(account["cash"]),
		"availableCash": available_cash(scenario_id, dataset),
		"initialCash": initial, "returnPct": return_pct,
		"benchmarkPct": benchmark_pct, "maxDrawdown": max_drawdown,
		"alphaPct": return_pct - benchmark_pct,
		"survivalGrade": survival_grade(return_pct - benchmark_pct, max_drawdown),
		"trades": account["trades"].size(), "closedTrades": closed,
		"winRate": (float(wins) / float(closed) * 100.0) if closed > 0 else 0.0,
		"realizedPnl": float(account["realizedPnl"]), "fees": float(account["fees"]),
		"dayIndex": int(run_data["dayIndex"]), "tick": int(run_data["tick"]),
	}


static func survival_score(alpha_pct: float, drawdown_pct: float) -> float:
	return _round(100.0 + alpha_pct - drawdown_pct * 1.5, 1)


static func survival_grade(alpha_pct: float, drawdown_pct: float) -> String:
	var score := 100.0 + alpha_pct - drawdown_pct * 1.5
	if score >= 108.0:
		return "S"
	if score >= 94.0:
		return "A"
	if score >= 80.0:
		return "B"
	return "C" if score >= 65.0 else "D"


static func survival_verdict(grade: String) -> Dictionary:
	match grade:
		"S":
			return {"grade": "S", "badge": "★", "colorHex": "#fbbf24",
				"titleKey": "history.verdict.S", "goldSeal": true}
		"A":
			return {"grade": "A", "badge": "◆", "colorHex": "#5eead4",
				"titleKey": "history.verdict.A", "goldSeal": true}
		"B":
			return {"grade": "B", "badge": "▲", "colorHex": "#60a5fa",
				"titleKey": "history.verdict.B", "goldSeal": false}
		"C":
			return {"grade": "C", "badge": "●", "colorHex": "#cbd5e1",
				"titleKey": "history.verdict.C", "goldSeal": false}
		_:
			return {"grade": "D", "badge": "▪", "colorHex": "#f87171",
				"titleKey": "history.verdict.D", "goldSeal": false}


func benchmark_curve(scenario_id: String, dataset: Dictionary) -> Dictionary:
	var run_data := ensure_run(scenario_id, dataset)
	var start := int(run_data["startIndex"])
	var last_day := int(run_data["dayIndex"])
	var symbol := String(dataset.get("benchmark", "SMA-MKT"))
	var bars := bars_for(dataset, symbol)
	var initial := maxf(0.01, float(run_data["account"]["initialCash"]))
	var start_tick := int(run_data["startTick"])
	var has_benchmark := start >= 0 and last_day < bars.size()
	var reference: Array = []
	var samples: Array[Vector2i] = [Vector2i(start, int(run_data["startTick"]))]
	var portfolio: Array = [0.0]
	var base := 0.0
	if has_benchmark:
		base = float(intraday_bar(bars[start], symbol, start_tick)["c"])
		if base > 0.0:
			reference.append(0.0)
		else:
			has_benchmark = false
	for point: Dictionary in run_data.get("equityHistory", []):
		var day := int(point.get("day", start))
		if day < start or day >= last_day:
			continue
		if day == start and (not point.has("tick") or int(point["tick"]) <= start_tick):
			continue
		portfolio.append((float(point["equity"]) / initial - 1.0) * 100.0)
		var tick := clampi(int(point.get("tick", TICKS_PER_DAY - 1)), 0, TICKS_PER_DAY - 1)
		samples.append(Vector2i(day, tick))
		if has_benchmark:
			var price := float(intraday_bar(bars[day], symbol, tick)["c"])
			reference.append((price / base - 1.0) * 100.0)
	samples.append(Vector2i(last_day, int(run_data["tick"])))
	portfolio.append((equity(scenario_id, dataset) / initial - 1.0) * 100.0)
	if has_benchmark:
		reference.append(_benchmark_return(run_data, dataset))
	return {"portfolio": portfolio, "reference": reference, "symbol": symbol, "samples": samples,
		"startDate": current_date(dataset, start), "endDate": current_date(dataset, last_day)}


func dca_benchmark_curve(scenario_id: String, dataset: Dictionary, installments: int = 12,
		curve: Dictionary = {}) -> Dictionary:
	if curve.is_empty():
		curve = benchmark_curve(scenario_id, dataset)
	var reference: Array = curve["reference"]
	var result: Array[float] = []
	if reference.is_empty():
		return {"dcaPct": result, "dcaReturnPct": 0.0}
	var samples: Array = curve["samples"]
	var start: Vector2i = samples.front()
	var end: Vector2i = samples.back()
	var periods := clampi(installments, 1, end.x - start.x + 1)
	var amount := 1.0 / periods
	var symbol: String = curve["symbol"]
	var bars := bars_for(dataset, symbol)
	var units := 0.0
	var deposited := 0
	for sample: Vector2i in samples:
		while deposited < periods:
			var day := start.x
			if periods > 1:
				day += roundi(float(end.x - start.x) * deposited / (periods - 1))
			var tick := start.y if day == start.x else 0
			if day > sample.x or (day == sample.x and tick > sample.y):
				break
			var price := float(intraday_bar(bars[day], symbol, tick)["c"])
			if price <= 0.0:
				return {"dcaPct": [], "dcaReturnPct": 0.0}
			units += amount / price
			deposited += 1
		var mark := float(intraday_bar(bars[sample.x], symbol, sample.y)["c"])
		result.append((1.0 - amount * deposited + units * mark - 1.0) * 100.0)
	return {"dcaPct": result, "dcaReturnPct": result.back()}


func _benchmark_return(run_data: Dictionary, dataset: Dictionary) -> float:
	var benchmark := String(dataset.get("benchmark", "SMA-MKT"))
	var start := int(run_data.get("startIndex", 0))
	var current := int(run_data.get("dayIndex", start))
	var start_quote := quote_at_tick(dataset, benchmark, start, int(run_data["startTick"]))
	var current_quote := quote_at_tick(dataset, benchmark, current, int(run_data["tick"]))
	if start_quote.is_empty() or current_quote.is_empty():
		return 0.0
	var start_price := float(start_quote["last"])
	return ((float(current_quote["last"]) - start_price) / start_price * 100.0) if start_price > 0.0 else 0.0


func _record_equity(run_data: Dictionary, dataset: Dictionary) -> void:
	var history: Array = run_data.get("equityHistory", [])
	var value := equity(String(run_data["scenarioId"]), dataset)
	var point := {"day": int(run_data["dayIndex"]), "tick": int(run_data["tick"]), "equity": value}
	if not history.is_empty() and int(history[-1].get("day", -1)) == int(point["day"]):
		history[-1] = point
	else:
		history.append(point)
	if history.size() > 500:
		history = history.slice(history.size() - 500)
	run_data["equityHistory"] = history


func events_up_to(scenario_id: String, date: String) -> Array:
	var result: Array = []
	for event in scenario(scenario_id).get("events", []):
		if String(event.get("date", "")) <= date:
			result.append(event)
	return result


func events_between(scenario_id: String, after_date: String, up_to_date: String) -> Array:
	var result: Array = []
	if up_to_date.is_empty() or up_to_date <= after_date:
		return result
	for event in scenario(scenario_id).get("events", []):
		var d := String(event.get("date", ""))
		if d > after_date and d <= up_to_date:
			result.append(event)
	return result


func next_event_info(scenario_id: String, dataset: Dictionary, day_index: int) -> Dictionary:
	var all_events: Array = scenario(scenario_id).get("events", [])
	var cur_date := current_date(dataset, day_index)
	var seen := 0
	var next_ev: Dictionary = {}
	for ev in all_events:
		var ed := String(ev.get("date", ""))
		if ed <= cur_date:
			seen += 1
		elif next_ev.is_empty():
			next_ev = ev
	var sessions_left := -1
	if not next_ev.is_empty():
		var target_date := String(next_ev.get("date", ""))
		var total_bars := bar_count(dataset)
		for idx in range(day_index + 1, total_bars):
			if current_date(dataset, idx) >= target_date:
				sessions_left = idx - day_index
				break
	return {
		"event": next_ev,
		"date": String(next_ev.get("date", "")),
		"sessionsLeft": sessions_left,
		"seenCount": seen,
		"totalCount": all_events.size(),
	}


func best_record(scenario_id: String) -> Dictionary:
	return best_records.get(scenario_id, {})


func record_best(scenario_id: String, dataset: Dictionary, completed: bool = false) -> Dictionary:
	if scenario(scenario_id).is_empty() or dataset.is_empty() or not runs.has(scenario_id):
		return {}
	var s := summary(scenario_id, dataset)
	var alpha := float(s.get("alphaPct", 0.0))
	var dd := float(s.get("maxDrawdown", 0.0))
	var score := survival_score(alpha, dd)
	var grade := String(s.get("survivalGrade", "C"))
	var day_idx := int(s.get("dayIndex", 0))
	var cur_date := current_date(dataset, day_idx)
	var is_done := completed or (day_idx >= maxi(0, bar_count(dataset) - 1))
	var seen_cnt := events_up_to(scenario_id, cur_date).size()
	var candidate := {
		"grade": grade,
		"score": score,
		"returnPct": _round(float(s.get("returnPct", 0.0)), 2),
		"alphaPct": _round(alpha, 2),
		"maxDrawdown": _round(dd, 2),
		"completed": is_done,
		"eventsSeen": seen_cnt,
		"date": cur_date,
	}
	var prev: Dictionary = best_records.get(scenario_id, {})
	if prev.is_empty():
		best_records[scenario_id] = candidate
	else:
		var prev_done := bool(prev.get("completed", false))
		var better := (is_done and not prev_done) \
			or (is_done == prev_done and score >= float(prev.get("score", -9999.0)))
		if better:
			candidate["completed"] = is_done or prev_done
			candidate["eventsSeen"] = maxi(seen_cnt, int(prev.get("eventsSeen", 0)))
			best_records[scenario_id] = candidate
		elif is_done and not prev_done:
			prev["completed"] = true
	return best_records[scenario_id]


func completed_count() -> int:
	var n := 0
	for rec in best_records.values():
		if typeof(rec) == TYPE_DICTIONARY and bool(rec.get("completed", false)):
			n += 1
	return n


func graded_count() -> int:
	return best_records.size()


static func _normalize_best_records(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for sid_raw in (raw as Dictionary).keys():
		var sid := String(sid_raw)
		var item: Variant = raw[sid_raw]
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item
		var grade := String(d.get("grade", "C"))
		if grade not in ["S", "A", "B", "C", "D"]:
			grade = "C"
		var score_val := float(d.get("score", 80.0))
		if not is_finite(score_val):
			score_val = 80.0
		out[sid] = {
			"grade": grade,
			"score": _round(score_val, 1),
			"returnPct": _round(float(d.get("returnPct", 0.0)) if is_finite(float(d.get("returnPct", 0.0))) else 0.0, 2),
			"alphaPct": _round(float(d.get("alphaPct", 0.0)) if is_finite(float(d.get("alphaPct", 0.0))) else 0.0, 2),
			"maxDrawdown": _round(maxf(0.0, float(d.get("maxDrawdown", 0.0)) if is_finite(float(d.get("maxDrawdown", 0.0))) else 0.0), 2),
			"completed": bool(d.get("completed", false)),
			"eventsSeen": maxi(0, int(d.get("eventsSeen", 0))),
			"date": String(d.get("date", "")),
		}
	return out


func to_dict() -> Dictionary:
	var out := {"runs": runs, "legacyRuns": legacy_runs}
	if not best_records.is_empty():
		out["bestRecords"] = best_records
	return out


func from_dict(data: Dictionary) -> void:
	runs = {}
	var archived: Variant = data.get("legacyRuns", {})
	legacy_runs = archived.duplicate(true) if archived is Dictionary else {}
	best_records = _normalize_best_records(data.get("bestRecords", {}))
	var saved_runs: Variant = data.get("runs", {})
	if not saved_runs is Dictionary:
		return
	for scenario_id in saved_runs:
		var candidate: Variant = saved_runs[scenario_id]
		var entry := scenario(String(scenario_id))
		if not candidate is Dictionary or entry.is_empty():
			continue
		var run_data: Dictionary = candidate.duplicate(true)
		if run_data.get("dataVersion", "") != entry.get("dataVersion", ""):
			# Old cost bases and price levels cannot be compared to synthetic
			# quotes. Preserve the original run inside the career save.
			legacy_runs[scenario_id] = run_data
			continue
		runs[scenario_id] = run_data
		run_data["account"] = _normalize_account(run_data.get("account", {}))
		if not run_data.has("equityHistory"):
			run_data["equityHistory"] = [{"day": int(run_data.get("dayIndex", 0)),
				"equity": float(run_data["account"]["initialCash"])}]
