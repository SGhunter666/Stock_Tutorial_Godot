class_name SmaTradePostmortem
extends RefCounted

const TRADE_ACTIONS := {"buy": "openLong", "sell": "closeLong",
	"short": "openShort", "cover": "closeShort"}


static func latest_closed_summary(account: Dictionary, wave: Dictionary, mindset: Dictionary,
		corporate_actions: Array = []) -> Dictionary:
	var trades: Array = account.get("trades", [])
	var trips := build_round_trips(trades, corporate_actions)
	if trips.is_empty():
		return {}
	var recent: Dictionary = trips.back()
	var exit: Dictionary = trades[int(recent["exitIndex"])]
	var order_id := String(exit.get("orderId", ""))
	var net := 0.0
	var basis := 0.0
	var fees := 0.0
	var slippage := 0.0
	var qty := 0
	var held_days := 0
	var tilted := false
	for index in range(trips.size() - 1, -1, -1):
		var row: Dictionary = trips[index]
		if row["exitIndex"] != recent["exitIndex"] and (order_id.is_empty() \
				or trades[int(row["exitIndex"])].get("orderId") != order_id):
			break
		var entry: Dictionary = trades[int(row["entryIndex"])]
		var shares := int(row["qty"])
		var entry_notional := float(row["entryPrice"]) * shares
		qty += shares
		basis += entry_notional
		net += float(row["netPnl"])
		fees += float(row["fees"])
		slippage += float(row["slippage"])
		held_days = maxi(held_days, int(row["holdingDays"]))
		tilted = tilted or entry.get("tiltedEntry", false) == true
	var ticker := String(recent["ticker"])
	var side := String(recent["direction"])
	var sector := String(SmaCompanyCatalog.get_company(ticker).get("sector", ""))
	var wave_sectors: Array = wave.get("hot" if side == "long" else "cold", [])
	var aligned := not sector.is_empty() and wave_sectors.has(sector)
	var stopped: bool = exit.get("exitTrigger") in ["stop", "stopLimit", "trailing"]
	var fee_pct := fees / maxf(0.01, basis) * 100.0
	var slip_pct := slippage / maxf(0.01, basis) * 100.0
	var equity := maxf(0.01, float(mindset.get("equity", account.get("initialCash", basis))))
	var tag := "postmortem.tag.closed"
	if stopped and net < 0.0:
		tag = "postmortem.tag.stopHonored"
	elif (tilted or mindset.get("state") == "tilted") and 100.0 * basis / equity >= SmaMindset.TILT_CONFIRM_WEIGHT:
		tag = "postmortem.tag.tiltOversize"
	elif fee_pct + slip_pct >= 0.5:
		tag = "postmortem.tag.feeDrag"
	elif aligned and net > 0.0:
		tag = "postmortem.tag.cleanTrend"
	return {"ticker": ticker, "direction": side, "qty": qty, "exitDay": recent["exitDay"],
		"exitIndex": recent["exitIndex"], "orderId": order_id, "netPnl": SmaFormat.round_to(net, 2),
		"returnPct": net / maxf(0.01, basis) * 100.0, "holdingDays": held_days,
		"feesPct": fee_pct, "slippagePct": slip_pct, "alignedWithWave": aligned, "tagKey": tag}


static func round_trips_through_day(trades: Array, max_day: int, corporate_actions: Array = []) -> Dictionary:
	var through: Array = []
	var day_fills: Array = []
	for fill: Dictionary in trades:
		var day := int(fill.get("day", 0))
		if day > max_day:
			continue
		through.append(fill)
		if day == max_day:
			day_fills.append(fill)
	var trips := build_round_trips(through, corporate_actions)
	trips.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["exitDay"] != b["exitDay"]:
			return int(a["exitDay"]) > int(b["exitDay"])
		if a["exitIndex"] != b["exitIndex"]:
			return int(a["exitIndex"]) > int(b["exitIndex"])
		return int(a["entryIndex"]) < int(b["entryIndex"]))
	var wins := 0
	var realized := 0.0
	for trip: Dictionary in trips:
		var pnl := float(trip["netPnl"])
		realized += pnl
		if pnl > 0.0:
			wins += 1
	return {"dayFills": day_fills, "closedTrips": trips, "winCount": wins,
		"closedCount": trips.size(), "realizedPnl": SmaFormat.round_to(realized, 2)}


## The ledger is chronological. Split events are applied from session open,
## before any fills on that day, so both sides match in the same share units.
static func build_round_trips(trades: Array, corporate_actions: Array = []) -> Array:
	var splits := corporate_actions.filter(func(event):
		return event.get("type") == "split" and float(event.get("ratio", 0.0)) > 0.0)
	splits.sort_custom(func(a, b): return int(a["day"]) < int(b["day"]))
	var split_index := 0
	var books := {}
	var result: Array = []
	for index in trades.size():
		var fill: Dictionary = trades[index]
		var day := int(fill.get("day", 0))
		while split_index < splits.size() and int(splits[split_index]["day"]) <= day:
			_apply_split(books, splits[split_index])
			split_index += 1
		var ticker := String(fill.get("ticker", ""))
		var action := String(fill.get("action", TRADE_ACTIONS.get(fill.get("side", ""), "")))
		var quantity := int(fill.get("qty", 0))
		var price := float(fill.get("price", 0.0))
		if ticker.is_empty() or quantity <= 0 or price <= 0.0 \
				or action not in ["openLong", "closeLong", "openShort", "closeShort"]:
			continue
		var direction := "short" if action.ends_with("Short") else "long"
		var key := "%s|%s" % [ticker, direction]
		var queue: Array = books.get_or_add(key, [])
		var unit_fee := float(fill.get("fee", 0.0)) / quantity
		var unit_slippage := float(fill.get("slippage", 0.0)) / quantity
		if action.begins_with("open"):
			queue.append({"index": index, "day": day, "price": price, "quantity": quantity,
				"unitFee": unit_fee, "unitSlippage": unit_slippage})
			continue
		var remaining := quantity
		while remaining > 0 and not queue.is_empty():
			var lot: Dictionary = queue.front()
			var matched := mini(remaining, int(lot["quantity"]))
			if matched <= 0:
				queue.pop_front()
				continue
			var gross := (price - float(lot["price"])) * matched * (-1.0 if direction == "short" else 1.0)
			var fees := (float(lot["unitFee"]) + unit_fee) * matched
			var net := gross - fees
			result.append({"ticker": ticker, "direction": direction, "entryIndex": lot["index"],
				"exitIndex": index, "entryDay": lot["day"], "exitDay": day,
				"entryPrice": lot["price"], "exitPrice": price, "qty": matched,
				"netPnl": SmaFormat.round_to(net, 2), "holdingDays": day - int(lot["day"]),
				"fees": fees, "slippage": (float(lot["unitSlippage"]) + unit_slippage) * matched})
			remaining -= matched
			lot["quantity"] -= matched
			if lot["quantity"] == 0:
				queue.pop_front()
	return result


static func _apply_split(books: Dictionary, split: Dictionary) -> void:
	var ratio := float(split["ratio"])
	for direction in ["long", "short"]:
		for lot: Dictionary in books.get("%s|%s" % [split["ticker"], direction], []):
			lot["quantity"] = int(roundf(float(lot["quantity"]) * ratio))
			lot["price"] /= ratio
			lot["unitFee"] /= ratio
			lot["unitSlippage"] /= ratio


static func analyze(state: Dictionary, round_trip: Dictionary, pad_before: int = 10, pad_after: int = 10) -> Dictionary:
	var ticker := String(round_trip["ticker"])
	var stock: Dictionary = state.get("companies", {}).get(ticker, {})
	var entry_day := int(round_trip["entryDay"])
	var exit_day := int(round_trip["exitDay"])
	var current_day := int(state.get("dayIndex", exit_day))
	var entry_date := SmaCalendar.iso_date(entry_day)
	var exit_date := SmaCalendar.iso_date(exit_day)
	var current_date := SmaCalendar.iso_date(current_day)
	var first := SmaCalendar.iso_date(entry_day - maxi(0, pad_before))
	var last := SmaCalendar.iso_date(mini(current_day, exit_day + maxi(0, pad_after)))
	var adjusted_by := 1.0
	for event: Dictionary in state.get("corporateActions", []):
		if event.get("type") == "split" and event.get("ticker") == ticker and int(event["day"]) > exit_day:
			adjusted_by *= maxf(0.00001, float(event["ratio"]))
	var entry := float(round_trip["entryPrice"]) / adjusted_by
	var exit := float(round_trip["exitPrice"]) / adjusted_by
	var direction := -1.0 if round_trip["direction"] == "short" else 1.0
	var exit_move := (exit / entry - 1.0) * direction * 100.0
	var favorable := maxf(0.0, exit_move)
	var adverse := minf(0.0, exit_move)
	var session_count := 0
	var after_5: Variant = null
	var after_10: Variant = null
	var bars: Array = []
	var daily := SmaMinuteSeries.candles(stock.get("series", {}), "1D", current_date,
		int(state.get("second", 0)), float(stock.get("open", exit))) if not stock.is_empty() else []
	for bar: Dictionary in daily:
		var date := String(bar["d"])
		if date < first or date > current_date:
			continue
		if date <= last:
			bars.append(bar)
		# Entry and exit sessions can contain moves outside the holding period.
		# Only include their actual fills plus complete intervening sessions.
		if date > entry_date and date < exit_date:
			var upper := (float(bar["h"]) / entry - 1.0) * direction * 100.0
			var lower := (float(bar["l"]) / entry - 1.0) * direction * 100.0
			favorable = maxf(favorable, maxf(upper, lower))
			adverse = minf(adverse, minf(upper, lower))
		if date > exit_date and not bool(bar.get("partial", false)):
			session_count += 1
			if session_count == 5:
				after_5 = (float(bar["c"]) / exit - 1.0) * 100.0
			if session_count == 10:
				after_10 = (float(bar["c"]) / exit - 1.0) * 100.0
				break
	var follow_through: Variant = after_10 if after_10 != null else after_5
	var verdict := "pending"
	if follow_through != null:
		var signed_follow := float(follow_through) * direction
		if signed_follow >= 3.0:
			verdict = "soldTooEarly"
		elif exit_move < 0.0 and signed_follow <= -3.0:
			verdict = "goodStop"
		elif adverse <= -5.0 and exit_move < 0.0:
			verdict = "heldThroughDrawdown"
		else:
			verdict = "cleanExit"
	return {"candles": bars, "entryPrice": entry, "exitPrice": exit, "entryDate": entry_date,
		"exitDate": exit_date, "mfePct": favorable, "maePct": adverse,
		"after5Pct": after_5, "after10Pct": after_10, "diagnosis": verdict}
