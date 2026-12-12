class_name SmaScenarioDrills
extends RefCounted

const INITIAL_EQUITY := 10000.0
const STEP_SECONDS := 30.0
const XP_FIRST_COMPLETE := 45
const XP_COMPARE_COMPLETE := 25
const DRILLS := {
	"iv_crush": {"path": [100.0, 100.4, 99.7, 101.9, 102.3, 102.0, 102.5],
		"choices": ["heavy_call", "light_stock", "sell_put", "observe"],
		"units": ["u21", "u24"]},
	"squeeze_night": {"path": [112.0, 117.0, 124.0, 120.0, 138.0, 156.0, 164.0],
		"choices": ["stop_now", "hedge_call", "hold_short"],
		"units": ["u17", "u18"]},
	"flash_liquidity": {"path": [96.0, 93.0, 96.5, 97.0, 98.0, 99.1, 99.3],
		"choices": ["market_exit", "staged_limit", "buy_dip"],
		"units": ["u4", "u19"]},
	"value_trap": {"path": [100.0, 99.0, 94.0, 77.0, 71.0, 72.0, 70.0],
		"choices": ["all_in_yield", "check_fcf_skip", "pair_hedge"], "units": ["u11", "u12"]},
	"margin_cascade": {"path": [100.0, 92.0, 83.0, 64.0, 67.0, 73.0, 78.0],
		"choices": ["hold_margin", "deleverage_half", "cut_and_wait"], "units": ["u18", "u20"]},
	"merger_break": {"path": [95.0, 96.0, 97.0, 69.0, 62.0, 65.0, 63.0],
		"choices": ["heavy_arb", "sized_arb_put", "skip_event"], "units": ["u15", "u25"]},
	"stop_discipline": {"path": [100.0, 96.5, 92.0, 86.0, 81.5, 79.0, 82.0],
		"choices": ["honor_stop", "trim_and_trail", "average_down"], "units": ["u3", "u19"]},
	"earnings_trap": {"path": [100.0, 104.5, 99.0, 93.5, 89.0, 87.5, 88.5],
		"choices": ["chase_beat", "wait_confirmation", "fade_exhaustion"], "units": ["u9", "u10", "u11"]},
	"protective_put": {"path": [100.0, 97.0, 91.0, 82.0, 76.0, 79.0, 81.0],
		"choices": ["unhedged_hold", "buy_put_shield", "sell_half_cash"], "units": ["u23", "u30"]},
	"short_vol_tail": {"path": [100.0, 100.5, 99.8, 100.2, 84.0, 79.0, 81.5],
		"iv": [0.24, 0.23, 0.24, 0.25, 0.68, 0.72, 0.62],
		"choices": ["naked_short_put", "defined_put_spread", "small_covered_put"], "units": ["u24", "u25"]},
	"rate_shock_duration": {"path": [100.0, 96.0, 91.5, 86.0, 82.0, 79.0, 78.5],
		"choices": ["hold_high_pe", "rotate_defensive", "cash_and_gold"], "units": ["u13", "u14"]},
	"overfit_backtest": {"path": [100.0, 102.0, 98.5, 101.8, 97.8, 101.2, 99.0],
		"choices": ["overfit_high_turnover", "robust_low_turnover", "walk_forward_light"],
		"units": ["u27", "u28", "u29"]},
}


static func drill_for_unit(unit_id: String) -> String:
	var matches := drills_for_unit(unit_id)
	return "" if matches.is_empty() else matches.front()


static func drills_for_unit(unit_id: String) -> Array[String]:
	var matches: Array[String] = []
	for id: String in DRILLS:
		if unit_id in DRILLS[id]["units"]:
			matches.append(id)
	return matches


static func completed_count(academy: Dictionary) -> int:
	var done := 0
	for id in DRILLS:
		if not attempts(academy, String(id)).is_empty():
			done += 1
	return done


static func create(id: String, attempt: int) -> Dictionary:
	if not DRILLS.has(id):
		return {}
	var cash := INITIAL_EQUITY
	var shares := 0
	if id == "squeeze_night":
		cash += 10000.0
		shares = -100
	elif id == "flash_liquidity":
		cash -= 8000.0
		shares = 80
	elif id == "margin_cascade":
		shares = 200
		cash -= shares * float(DRILLS[id]["path"][0])
	elif id == "stop_discipline":
		shares = 80
		cash -= shares * float(DRILLS[id]["path"][0])
	elif id == "protective_put":
		shares = 95
		cash -= shares * float(DRILLS[id]["path"][0])
	var run := {"id": id, "attempt": clampi(attempt, 1, 2), "step": 0, "choice": "",
		"cash": cash, "shares": shares, "defensiveShares": 0, "option": {}, "cost": 0.0, "fills": [],
		"peak": INITIAL_EQUITY, "maxDrawdown": 0.0, "forced": false, "done": false,
		"equityHistory": []}
	_mark(run)
	return run


static func quote(run: Dictionary) -> Dictionary:
	var id := String(run["id"])
	var step := int(run["step"])
	var price := float(DRILLS[id]["path"][step])
	var spread := 0.12
	var depth := 100
	var iv := 0.42
	if id == "short_vol_tail":
		iv = DRILLS[id]["iv"][step]
	elif id == "iv_crush":
		iv = 0.85 if step < 3 else 0.32
	elif id == "squeeze_night":
		iv = 0.65
		spread = 0.40
		depth = 42
	elif id == "flash_liquidity" and step < 2:
		spread *= 8.0
		depth = 15
	elif id == "earnings_trap":
		spread = 0.22 if step < 2 else 0.14
		iv = 0.62 if step < 2 else 0.36
	elif id == "protective_put":
		const PUT_IV := [0.34, 0.40, 0.48, 0.56, 0.60, 0.54, 0.50]
		iv = float(PUT_IV[clampi(step, 0, PUT_IV.size() - 1)])
	return {"price": price, "spread": spread, "depth": depth, "iv": iv}


static func choose(run: Dictionary, choice: String) -> bool:
	if run.is_empty() or not String(run["choice"]).is_empty() \
			or choice not in DRILLS[run["id"]]["choices"]:
		return false
	run["choice"] = choice
	match choice:
		"heavy_call":
			var contract := {"type": "call", "strike": 100.0, "qty": 1}
			var premium := _option_mark(run, contract)
			contract["qty"] = maxi(1, int(floor(INITIAL_EQUITY * 0.8 / (premium * SmaOptions.CONTRACT_SIZE + 1.0))))
			_open_option(run, contract)
		"light_stock":
			_trade_stock(run, "buy", 20)
		"sell_put":
			_open_option(run, {"type": "put", "strike": 95.0, "qty": -1})
		"stop_now":
			_trade_stock(run, "buy", -int(run["shares"]))
		"hedge_call":
			_open_option(run, {"type": "call", "strike": 115.0, "qty": 1})
		"market_exit":
			_trade_stock(run, "sell", int(run["shares"]))
		"buy_dip":
			_trade_stock(run, "buy", 12, 93.50)
		"all_in_yield":
			_trade_stock(run, "buy", 98)
		"check_fcf_skip":
			_trade_stock(run, "buy", 5)
		"pair_hedge":
			_trade_stock(run, "buy", 20)
			var hedge_lot := 55
			run["defensiveShares"] = hedge_lot
			run["cash"] -= _defensive_price(run) * hedge_lot + 1.0
			run["cost"] += 1.0
		"deleverage_half":
			_trade_stock(run, "sell", floori(int(run["shares"]) * 0.5))
		"cut_and_wait":
			_trade_stock(run, "sell", int(run["shares"]))
		"heavy_arb":
			_trade_stock(run, "buy", 100)
		"sized_arb_put":
			_trade_stock(run, "buy", 50)
			_open_option(run, {"type": "put", "strike": 77.5, "qty": 1})
		"trim_and_trail":
			_trade_stock(run, "sell", floori(int(run["shares"]) * 0.5))
		"buy_put_shield":
			_open_option(run, {"type": "put", "strike": 95.0, "qty": 1})
		"sell_half_cash":
			_trade_stock(run, "sell", 48)
		"naked_short_put":
			_open_option(run, {"type": "put", "strike": 95.0, "qty": -6})
		"defined_put_spread":
			_open_option(run, {"type": "put", "strike": 95.0, "qty": -1, "wing": 90.0})
		"small_covered_put":
			_open_option(run, {"type": "put", "strike": 80.0, "qty": -1})
		"hold_high_pe", "robust_low_turnover":
			_trade_stock(run, "buy", 99)
		"rotate_defensive", "cash_and_gold":
			var price := _defensive_price(run)
			var budget := 6000.0 if choice == "rotate_defensive" else 2000.0
			run["defensiveShares"] = floori(budget / price)
			run["cash"] -= price * run["defensiveShares"] + 1.0
			run["cost"] += 1.0
		"walk_forward_light":
			_trade_stock(run, "buy", 50)
	_mark(run)
	return true


static func advance(run: Dictionary) -> bool:
	if run.is_empty() or bool(run["done"]) or String(run["choice"]).is_empty():
		return false
	run["step"] += 1
	var step := int(run["step"])
	var finish: bool = step == DRILLS[run["id"]]["path"].size() - 1
	var id := String(run["id"])
	var choice := String(run["choice"])
	if id == "squeeze_night" and int(run["shares"]) < 0:
		var required := absf(float(run["shares"])) * float(quote(run)["price"]) * SmaMargin.MAINTENANCE_SHORT
		if _equity(run) < required:
			run["forced"] = true
			_trade_stock(run, "buy", -int(run["shares"]))
	if id == "margin_cascade" and int(run["shares"]) > 0 and float(run["cash"]) < 0.0:
		var required := float(run["shares"]) * float(quote(run)["price"]) * SmaMargin.MAINTENANCE_LONG
		if _equity(run) < required:
			run["forced"] = true
			_trade_stock(run, "sell", int(run["shares"]))
	if id == "value_trap" and step == 4:
		# The announced cut reduces the cash dividend payable on still-held shares.
		run["cash"] += 0.25 * int(run["shares"])
	if id == "flash_liquidity":
		if choice == "staged_limit" and step >= 2:
			_trade_stock(run, "sell", mini(20, int(run["shares"])), 96.40)
		elif choice == "buy_dip" and step == 1:
			_trade_stock(run, "buy", 12, 93.50)
	if id == "stop_discipline":
		if choice == "honor_stop" and step == 1 and int(run["shares"]) > 0:
			_trade_stock(run, "sell", int(run["shares"]))
		elif choice == "trim_and_trail" and step == 2 and int(run["shares"]) > 0:
			_trade_stock(run, "sell", int(run["shares"]))
		elif choice == "average_down" and step == 1:
			_trade_stock(run, "buy", 20)
	if id == "earnings_trap":
		if choice == "chase_beat" and step == 1:
			_trade_stock(run, "buy", 90)
		elif choice == "wait_confirmation" and step == 5:
			_trade_stock(run, "buy", 15)
		elif choice == "fade_exhaustion":
			if step == 1:
				_trade_stock(run, "sell", 35)
			elif step == 5 and int(run["shares"]) < 0:
				_trade_stock(run, "buy", -int(run["shares"]))
	if id == "short_vol_tail" and choice == "naked_short_put" and not run["option"].is_empty():
		var liability := _option_mark(run, run["option"]) * absi(run["option"]["qty"]) * SmaOptions.CONTRACT_SIZE
		if _equity(run) < liability * SmaMargin.MAINTENANCE_SHORT:
			run["forced"] = true
			run["cash"] -= liability + absi(run["option"]["qty"])
			run["cost"] += absi(run["option"]["qty"])
			run["option"] = {}
	if id == "overfit_backtest" and choice != "walk_forward_light":
		var threshold := 1.0 if choice == "overfit_high_turnover" else 5.0
		var path: Array = DRILLS[id]["path"]
		var bars := [{"c": path[step - 1]}, {"c": path[step]}]
		var signal_side := SmaQuant.signal_at("momentum", {"lookback": 1, "threshold": threshold}, bars, 1)
		if signal_side == "buy" and run["shares"] == 0 and not finish:
			_trade_stock(run, "buy", floori(run["cash"] / (path[step] * 1.002)))
		elif signal_side == "sell" and run["shares"] > 0:
			_trade_stock(run, "sell", run["shares"])
	if finish:
		if int(run["defensiveShares"]) > 0:
			run["cash"] += _defensive_price(run) * int(run["defensiveShares"]) - 1.0
			run["cost"] += 1.0
			run["defensiveShares"] = 0
		var shares := int(run["shares"])
		if shares != 0:
			_trade_stock(run, "sell" if shares > 0 else "buy", absi(shares))
		if not run["option"].is_empty():
			var option: Dictionary = run["option"]
			run["cash"] += _option_mark(run, option) * int(option["qty"]) * SmaOptions.CONTRACT_SIZE
			run["option"] = {}
		run["done"] = true
	_mark(run)
	return true


static func _option_mark(run: Dictionary, option: Dictionary) -> float:
	var mark := quote(run)
	var remaining := 0.0
	if run["id"] in ["iv_crush", "merger_break"]:
		remaining = maxf(0.0, (6.0 - int(run["step"])) / 3.0)
	else:
		remaining = 30.0 - int(run["step"])
	var inputs := {"type": option["type"], "strike": option["strike"], "spot": mark["price"],
		"vol": mark["iv"], "years": remaining / SmaOptions.TRADING_DAYS}
	var price := float(SmaOptions.black_scholes(inputs)["price"])
	if option.has("wing"):
		inputs["strike"] = option["wing"]
		price -= float(SmaOptions.black_scholes(inputs)["price"])
	return price


static func _open_option(run: Dictionary, position: Dictionary) -> void:
	var fee := absi(int(position["qty"])) * (2.0 if position.has("wing") else 1.0)
	run["cash"] -= _option_mark(run, position) * int(position["qty"]) * SmaOptions.CONTRACT_SIZE + fee
	run["cost"] += fee
	run["option"] = position


static func _trade_stock(run: Dictionary, side: String, quantity: int, limit: float = 0.0) -> void:
	if quantity <= 0:
		return
	var mark := quote(run)
	var price := float(mark["price"])
	var half := float(mark["spread"]) * 0.5
	var book := SmaOrderBook.new("DRILL")
	book.set_market_maker(price - half, price + half, float(mark["depth"]))
	if run["id"] == "flash_liquidity" and int(run["step"]) < 2:
		for level in book.mm_bids.size():
			book.mm_bids[level]["price"] -= level * 0.65
			book.mm_asks[level]["price"] += level * 0.65
	var result := book.match_order({"side": side, "qty": quantity,
		"type": "limit" if limit > 0.0 else "market", "limitPrice": limit})
	var direction := 1 if side == "buy" else -1
	for fill: Dictionary in result["fills"]:
		var qty := int(fill["qty"])
		var execution := float(fill["price"])
		var fee := SmaFormat.round_to(qty * execution * 0.0005, 2)
		run["shares"] += qty * direction
		run["cash"] -= qty * execution * direction + fee
		run["cost"] += qty * absf(execution - price) + fee
		run["fills"].append({"step": run["step"], "side": side, "qty": qty, "price": execution})


static func _defensive_price(run: Dictionary) -> float:
	if run["choice"] == "cash_and_gold":
		var step := int(run["step"])
		var macro := SmaMacro.snapshot(step, run["id"])
		macro["realRate"] = 1.5 + step * 0.25
		return SmaCommodities.price(SmaCommodities.definition("gold"), step, run["id"], macro)
	return [100.0, 100.3, 100.6, 101.1, 102.0, 102.0, 102.4][int(run["step"])]


static func _equity(run: Dictionary) -> float:
	var equity := float(run["cash"]) + float(run["shares"]) * float(quote(run)["price"])
	equity += float(run["defensiveShares"]) * _defensive_price(run)
	var option: Dictionary = run["option"]
	if not option.is_empty():
		equity += _option_mark(run, option) * int(option["qty"]) * SmaOptions.CONTRACT_SIZE
	return SmaFormat.round_to(equity, 2)


static func _mark(run: Dictionary) -> void:
	var equity := _equity(run)
	var peak := maxf(equity, float(run["peak"]))
	run["peak"] = peak
	run["maxDrawdown"] = maxf(float(run["maxDrawdown"]), (1.0 - equity / peak) * 100.0)
	var history: Array = run["equityHistory"]
	if history.size() <= int(run["step"]):
		history.append(equity)
	else:
		history[-1] = equity


static func summary(run: Dictionary) -> Dictionary:
	return {"id": run["id"], "attempt": run["attempt"], "choice": run["choice"],
		"equity": _equity(run), "maxDrawdown": float(run["maxDrawdown"]),
		"cost": SmaFormat.round_to(float(run["cost"]), 2), "forced": bool(run["forced"]),
		"equityHistory": run["equityHistory"].duplicate()}


static func attempts(academy: Dictionary, id: String) -> Array:
	var raw: Variant = academy.get("milestones", {}).get("scenarioDrills", {})
	if not raw is Dictionary or not raw.get(id, []) is Array:
		return []
	return raw.get(id, []).filter(func(record): return record is Dictionary).slice(0, 2)


static func record_attempt(academy: Dictionary, run: Dictionary) -> bool:
	if run.is_empty() or not bool(run["done"]):
		return false
	var id := String(run["id"])
	var milestones: Dictionary = academy["milestones"]
	var raw: Variant = milestones.get("scenarioDrills", {})
	var store: Dictionary = raw if raw is Dictionary else {}
	var records := attempts(academy, id)
	var record := summary(run)
	var index := int(run["attempt"]) - 1
	if index < records.size():
		records[index] = record
	else:
		records.append(record)
	store[id] = records
	milestones["scenarioDrills"] = store
	return true


static func award_completion(academy: Dictionary, run: Dictionary, day: int = 0) -> Dictionary:
	if not record_attempt(academy, run):
		return {"ok": false, "xpGained": 0, "practiceUnits": [], "completedUnits": []}
	var id := String(run["id"])
	var records := attempts(academy, id)
	var xp_gained := SmaAcademy.award_xp(academy, "drill:%s:first" % id, XP_FIRST_COMPLETE)
	if records.size() >= 2 and String(records[0].get("choice", "")) != String(records[1].get("choice", "")):
		xp_gained += SmaAcademy.award_xp(academy, "drill:%s:compare" % id, XP_COMPARE_COMPLETE)
	var practice_units: Array[String] = []
	var completed_units: Array[String] = []
	for unit_id_raw in DRILLS.get(id, {}).get("units", []):
		var unit_id := String(unit_id_raw)
		if not SmaAcademy.is_unit_unlocked(academy, unit_id):
			continue
		var prog := SmaAcademy.ensure_unit(academy, unit_id)
		if bool(prog.get("practiceDone", false)):
			continue
		var outcome := SmaAcademy.record_practice(academy, unit_id, day)
		if bool(outcome.get("ok", false)):
			practice_units.append(unit_id)
			xp_gained += int(outcome.get("xpGained", 0))
			if bool(outcome.get("completed", false)):
				completed_units.append(unit_id)
	return {
		"ok": true,
		"id": id,
		"attempt": int(run.get("attempt", 1)),
		"xpGained": xp_gained,
		"practiceUnits": practice_units,
		"completedUnits": completed_units,
	}


static func attempt_curve(id: String, record: Dictionary) -> Array:
	var saved: Variant = record.get("equityHistory", [])
	if saved is Array and saved.size() >= 2 and saved.all(func(value):
			return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))):
		return saved
	# Older completions recorded the decision but did not persist samples.
	var replay := create(id, int(record.get("attempt", 1)))
	if not choose(replay, String(record.get("choice", ""))):
		return []
	while advance(replay):
		pass
	return replay["equityHistory"]
