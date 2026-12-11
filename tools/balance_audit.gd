extends SceneTree

## Run with --headless --script res://tools/balance_audit.gd.
## SMA_BALANCE_REPORT writes the full per-seed and per-day JSON. Use
## -- --live-tape to replay all intraday matching ticks instead of the scenario marks.

const SESSIONS := 120
const SEEDS := [
	"academy-2026", "farview-bootstrap", "farview-whipsaw", "farview-rates-99",
	"farview-fiduciary", "audit-expansion", "farview-crisis-1", "audit-crisis-2",
	"audit-crisis-3", "audit-crisis-4", "audit-crisis-5", "audit-crisis-6",
]
const CHECKPOINTS := [1, 15, 30, 60, 120]
const STRATEGIES := ["longOnly", "macro", "quant", "marketNeutral"]
const STOCK_BOOK := ["APLA", "MSFY", "XOMN", "JNJX", "JGCH"]
const PASSIVE_BOOK := ["NVDO", "TSLO", "APLA", "MSFY", "GOGL"]
const OFFICE_ITEMS := ["espresso_bar", "research_board"]

var _game: Node
var _catalog := SmaCompanyCatalog.load_companies()
var _symbols: Array = _catalog.keys()
var _notices := {"headlines": 0, "toasts": 0}
var _live_tape := false
var _issues: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = root.get_node("Game")
	_game.set_process(false)
	_live_tape = "--live-tape" in OS.get_cmdline_user_args()
	_symbols.sort()
	_game.settings_path = ""
	_game.legacy_path = ""
	_game.save_path = OS.get_cache_dir().path_join("sma-balance-%d.json" % OS.get_process_id())
	var temp_dir := OS.get_environment("TMPDIR")
	if not temp_dir.is_empty():
		_game.save_path = temp_dir.path_join(_game.save_path.get_file())
	_game.daily_records_path = ""
	_game.headline_requested.connect(func(_payload): _notices["headlines"] += 1)
	_game.toast_requested.connect(func(_message): _notices["toasts"] += 1)
	var runs := []
	for index in SEEDS.size():
		var result := _run_seed(SEEDS[index], index >= 6, index == 0)
		runs.append(result)
		print("BALANCE SEED ", JSON.stringify({
			"seed": result["seed"], "bearScenario": result["bearScenario"],
			"worstMarketWindowPct": result["worstMarketWindowPct"], "funds": result["funds"],
			"performance": result["performance"],
		}))
		await process_frame
	var summary := _summarize(runs)
	if not _live_tape:
		_check_balance_targets(summary)
	var report := {
		"seeds": SEEDS.size(), "sessions": SESSIONS, "fundRuns": runs.size() * STRATEGIES.size() * 2,
		"marketTape": "live intraday matching" if _live_tape else "seeded daily marks, two stress windows in six scenarios",
		"careerPolicy": "Rank 2 before the opening mandate, Rank 3 before studio hiring, Rank 5 after Day 30. Promotion eligibility is covered by autoplay.",
		"summary": summary, "runs": runs, "issues": _issues,
	}
	print("BALANCE SUMMARY ", JSON.stringify(summary))
	print("BALANCE PERFORMANCE ", JSON.stringify(summary["performance"]))
	var output := OS.get_environment("SMA_BALANCE_REPORT")
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		if file == null:
			_issues.append("Unable to write %s" % output)
		else:
			file.store_string(JSON.stringify(report, "\t"))
	for issue in _issues:
		printerr("BALANCE ISSUE ", issue)
	SmaSaveService.clear(_game.save_path)
	quit(0 if _issues.is_empty() else 1)


func _run_seed(seed_text: String, stress: bool, benchmark_step: bool) -> Dictionary:
	_game.new_game(seed_text)
	_clear_dialogue()
	var books := []
	for strategy: String in STRATEGIES:
		for disciplined in [true, false]:
			var fund: Dictionary = SmaFund.setup("Balance Audit", strategy, "balanced",
				1000000.0, 0.02, 0.2, "index", 0.0, false, "none", 0,
				seed_text, _game.exchange.market_index())["fund"]
			if disciplined and strategy == "quant":
				fund["quantPlan"]["enabled"] = true
				fund["quantPlan"]["autoRebalance"] = true
				fund["quantPlan"]["cashBuffer"] = 0.34
			books.append({
				"fund": fund, "policy": "disciplined" if disciplined else "passive",
				"waves": 0, "shielded": 0, "resolved": 0, "openWaves": [],
				"alignedDays": 0, "driftDays": 0, "minCash": INF, "maxDrawdown": 0.0,
			})

	var tape := SmaRng.new(seed_text + "|balance|daily")
	var career := {}
	var events := []
	var advance_usec := []
	var worst_window := 0.0
	var office_ready := false
	for session in range(1, SESSIONS + 1):
		var day: int = _game.get_day()
		_notices = {"headlines": 0, "toasts": 0}
		_play_career(day)
		var start_quotes: Dictionary = _game.fund_quotes()
		for book: Dictionary in books:
			_trade_book(book, start_quotes, day)
		if not _live_tape:
			_mark_daily_tape(tape, day, stress)
		var steps: int = SmaExchange.SESSION_SECONDS - int(_game.exchange.state["second"])
		var start := Time.get_ticks_usec()
		_game._advance_steps(steps, false)
		advance_usec.append(Time.get_ticks_usec() - start)
		_clear_dialogue()
		var next_quotes: Dictionary = _game.fund_quotes()
		for book: Dictionary in books:
			_settle_book(book, next_quotes, session)
		worst_window = minf(worst_window, SmaFund.market_window_return_pct(_game.exchange.state))
		events.append(_event_counts(session))
		if session in CHECKPOINTS:
			var snapshot := _career_snapshot(session)
			career[str(session)] = snapshot
			if session == 30:
				office_ready = SmaFund.has_staff(_game.office_staff(), "research") \
					and OFFICE_ITEMS.all(func(item): return SmaOffice.is_owned(_game.office, item)) \
					and float(snapshot["walletDebt"]) == 0.0
		for amount in [_game.get_cash(), _game.get_equity(), _game.wallet["cash"], _game.wallet["debt"]]:
			if not is_finite(float(amount)) or float(amount) < 0.0:
				_issues.append("%s invalid career balance on session %d" % [seed_text, session])
				break
	var results := []
	for book: Dictionary in books:
		var fund: Dictionary = book["fund"]
		var last: Dictionary = fund["history"][-1]
		var ending_nav := float(book.get("endingNavPerUnit", last["navPerUnit"]))
		var trusts: Array = fund["clients"].map(func(client): return float(client["trust"]))
		var fees := float(fund["managementFees"]) + float(fund["performanceFees"])
		results.append({
			"strategy": fund["strategy"], "policy": book["policy"],
			"returnPct": _round((ending_nav - 1.0) * 100.0),
			"maxDrawdownPct": _round(book["maxDrawdown"]),
			"lpTrust": _round(_mean(trusts)), "waves": book["waves"],
			"resolved": book["resolved"], "shielded": book["shielded"],
			"status": fund["status"], "closeReason": fund["closeReason"], "lastSession": last["day"],
			"fees": _round(fees), "minCash": book["minCash"],
			"alignedDays": book["alignedDays"], "driftDays": book["driftDays"],
		})
	var performance := _measure_save(seed_text)
	performance["advanceMeanMs"] = _round(_mean(advance_usec) / 1000.0)
	performance["advanceMaxMs"] = _round(float(advance_usec.max()) / 1000.0)
	if benchmark_step:
		performance["stepDayMs"] = _measure_live_step()
	return {
		"seed": seed_text, "bearScenario": stress,
		"worstMarketWindowPct": worst_window, "funds": results,
		"career": career, "day30OfficeReady": office_ready, "events": events,
		"performance": performance,
	}


func _measure_save(seed_text: String) -> Dictionary:
	var start := Time.get_ticks_usec()
	var saved: bool = _game.save_game(false)
	var save_ms := _round((Time.get_ticks_usec() - start) / 1000.0)
	var size := FileAccess.get_size(_game.save_path) if saved else 0
	if size <= 0 or size >= SmaExchange.CAREER_SAVE_TARGET_BYTES:
		_issues.append("%s: session %d career save has %d bytes" % [seed_text, SESSIONS, size])
	return {"saveBytes": size, "saveGameMs": save_ms}


func _measure_live_step() -> float:
	# Measure the player's one-day command from the close of a long career,
	# using real matching ticks even when the audit itself uses daily marks.
	if not _game.load_game() or _game.get_day() != SESSIONS:
		_issues.append("Unable to reload the session %d career for step_day" % SESSIONS)
		return -1.0
	if _game.is_career_suspended() and not _game.resolve_career_review(false):
		_issues.append("The session %d career could not reopen for step_day" % SESSIONS)
		return -1.0
	_clear_dialogue()
	var start := Time.get_ticks_usec()
	_game.step_day()
	while _game.is_fast_forwarding():
		_game._process_fast_forward()
	var elapsed := _round((Time.get_ticks_usec() - start) / 1000.0)
	if _game.get_day() != SESSIONS + 1:
		_issues.append("Live step_day did not advance one session from day %d" % SESSIONS)
	_clear_dialogue()
	return elapsed


func _play_career(day: int) -> void:
	if day == 0:
		for ticker in STOCK_BOOK:
			var ask := float(_game.exchange.quote(ticker).get("ask", 0.0))
			if ask > 0.0:
				_game.submit_order({"ticker": ticker, "side": "buy", "type": "market", "qty": int(12000.0 / ask)})
	elif day == _game.FIRST_MANDATE_DAY:
		_game.career["rank"] = 2
		_game.accept_opening_mandate()
		_game.mandate_buy("APLA", 15)
		_game.mandate_buy("MSFY", 15)
	elif day == 14:
		_game.career["rank"] = 3
		_game.fund_hire("research")
		for item in OFFICE_ITEMS:
			_game.purchase_office_item(item)
	elif day == 30:
		_game.career["rank"] = 5
		_game.create_fund({"name": "Balance Audit Event Desk"})
	if day in [7, 35, 65, 95]:
		_game.start_rival_duel("chen_xi")
	_clear_dialogue()


func _clear_dialogue() -> void:
	for index in 64:
		if not _game.is_story_paused():
			return
		if _game.narrative.current_view().get("type") == "choice":
			_game.narrative.choose(0)
		else:
			_game.narrative.advance()


func _mark_daily_tape(tape: SmaRng, day: int, stress: bool) -> void:
	# One closing print per symbol. The normal exchange close still owns
	# settlement, earnings, auctions, dividends and next-session accounting.
	var companies: Dictionary = _game.exchange.state["companies"]
	var shock := stress and (day in range(35, 43) or day in range(80, 88))
	var market_move := tape.normal() * 0.009 + (-0.018 if shock else 0.0008)
	var sectors := {}
	for ticker: String in _symbols:
		var stock: Dictionary = companies[ticker]
		if _game.exchange.is_trading_halted(ticker):
			continue
		var sector := String(stock["company"]["sector"])
		if not sectors.has(sector):
			sectors[sector] = tape.normal() * 0.005
		var move := market_move * float(stock["company"]["beta"]) + float(sectors[sector])
		move += tape.normal() * float(stock["company"]["vol"]) * 0.20
		move += float(stock.get("sessionDrift", 0.0)) * 780.0
		var price := maxf(0.01, _round(float(stock["last"]) * exp(move)))
		stock["last"] = price
		stock["fairValue"] = price
		stock["high"] = maxf(float(stock["high"]), price)
		stock["low"] = minf(float(stock["low"]), price)
	SmaEtfs.mark(companies)
	var close_second := SmaExchange.SESSION_SECONDS - 1
	for stock: Dictionary in companies.values():
		SmaMinuteSeries.apply_auction_price(stock["series"], SmaCalendar.iso_date(day),
			close_second, float(stock["last"]))
	_game.exchange.state["second"] = close_second


func _trade_book(book: Dictionary, quotes: Dictionary, day: int) -> void:
	var fund: Dictionary = book["fund"]
	if fund["status"] != "active":
		return
	var strategy := String(fund["strategy"])
	var metrics := _fund_metrics(fund, quotes, day)
	var nav := float(metrics["nav"])
	if book["policy"] == "passive":
		if day == 0:
			_set_targets(fund, quotes, PASSIVE_BOOK, minf(0.16, float(fund["maxPosition"]) - 0.01), nav, day)
		return

	# Raise cash for actual requests, rather than treating an ignored request
	# as a failure of the strategy rules. The passive policy leaves them alone.
	var pending_units := 0.0
	for lp: Dictionary in fund["clients"]:
		pending_units += float((lp["request"] as Dictionary).get("units", 0.0)) if lp["request"] is Dictionary else 0.0
	var hold_back := minf(0.75, pending_units * float(metrics["navPerUnit"]) / maxf(nav, 1.0))
	if strategy == "quant":
		if hold_back > 0.10:
			_reduce_book(fund, quotes, day, hold_back)
		return
	if strategy == "macro":
		var regime := String(_game.exchange.macro_world().get("regime", "neutral"))
		var favored: Array = SmaFund.MACRO_REGIME_SECTORS[regime]
		var names := _symbols.filter(func(ticker): return favored.has(_catalog[ticker]["sector"]))
		_set_targets(fund, quotes, names.slice(0, 4), minf(0.15, (0.65 - hold_back) / 4.0), nav, day)
	elif strategy == "marketNeutral":
		_set_targets(fund, quotes, ["APLA", "MSFY", "JNJX"], minf(0.105, (0.60 - hold_back) / 3.0), nav, day)
		if absf(float(SmaHedgeOps.exposure_summary(fund, quotes, _catalog)["portfolioBeta"])) > 0.15:
			SmaHedgeOps.execute_beta_hedge(fund, quotes, _catalog, day)
	else:
		_set_targets(fund, quotes, STOCK_BOOK, minf(0.15, (0.80 - hold_back) / 5.0), nav, day)


func _set_targets(fund: Dictionary, quotes: Dictionary, symbols: Array,
		weight: float, nav: float, day: int) -> void:
	var positions: Dictionary = fund["account"]["positions"]
	var quantities := {}
	for ticker: String in symbols:
		var ask := float(quotes.get(ticker, {}).get("ask", 0.0))
		if ask > 0.0:
			quantities[ticker] = int(maxf(0.0, nav * weight) / ask)
	for ticker: String in positions.keys():
		var trim := int(positions[ticker]["qty"]) - int(quantities.get(ticker, 0))
		if trim > 0 and (not quantities.has(ticker) or trim > 2):
			SmaFund.sell(fund, quotes, ticker, trim, day)
	for ticker: String in quantities:
		var increment := int(quantities[ticker]) - int(positions.get(ticker, {}).get("qty", 0))
		if increment > 2:
			SmaFund.buy(fund, quotes, ticker, increment, day)


func _reduce_book(fund: Dictionary, quotes: Dictionary, day: int, fraction: float) -> void:
	var positions: Dictionary = fund["account"]["positions"]
	for ticker: String in positions.keys():
		var qty := int(float(positions[ticker]["qty"]) * fraction)
		if qty > 0:
			SmaFund.sell(fund, quotes, ticker, qty, day)


func _fund_metrics(fund: Dictionary, quotes: Dictionary, day: int) -> Dictionary:
	return SmaFund.metrics(fund, quotes, _game.exchange.market_index(),
		float(quotes.get("MKT", {}).get("last", 0.0)), day)


func _settle_book(book: Dictionary, quotes: Dictionary, day: int) -> void:
	var fund: Dictionary = book["fund"]
	if fund["status"] != "active":
		return
	var settlement := SmaFund.advance_day(fund, _game.exchange, day)
	var metrics := _fund_metrics(fund, quotes, day)
	var strategy := SmaFund.strategy_status(fund, quotes, _game.exchange.state, metrics, day)
	for event: Dictionary in settlement["events"]:
		match event["type"]:
			"bearRedemptionWave":
				book["waves"] += 1
				book["openWaves"].append(day)
			"bearWaveShielded":
				book["shielded"] += 1
	var open_waves: Array = book["openWaves"]
	if fund["status"] == "active":
		for wave_day: int in open_waves.duplicate():
			var has_request: bool = fund["clients"].any(func(lp):
				var request: Variant = lp["request"]
				return request is Dictionary and request.get("reason") == "bearMarket" and request.get("requestedDay") == wave_day)
			if not has_request:
				book["resolved"] += 1
				open_waves.erase(wave_day)
	var status := String(strategy.get("status", ""))
	book["alignedDays"] += int(status == "aligned")
	book["driftDays"] += int(status == "drift")
	book["endingNavPerUnit"] = float(metrics["navPerUnit"])
	book["maxDrawdown"] = maxf(book["maxDrawdown"], float(metrics["drawdown"]))
	var cash := float(fund["account"]["cash"])
	book["minCash"] = minf(book["minCash"], cash)
	for amount in [cash, metrics["nav"], metrics["navPerUnit"], metrics["drawdown"], fund["companyCash"]]:
		if not is_finite(float(amount)) or float(amount) < 0.0:
			_issues.append("%s %s/%s invalid balance on session %d" % [fund["seed"], fund["strategy"], book["policy"], day])
			break
	SmaFund.auto_rebalance(fund, _game.exchange, day)


func _event_counts(day: int) -> Dictionary:
	var ipo: Dictionary = _game.career.get("ipo", {}).get("active", {})
	var duel: Dictionary = _game.career.get("duels", {}).get("active", {})
	var micro: Dictionary = _game.career.get("microEvents", {})
	var visitor: Dictionary = _game.office.get("visitors", {}).get("active", {})
	var board: Dictionary = _game.fund.get("boardroom", {}).get("active", {})
	var hedge: Dictionary = _game.fund.get("hedgeOps", {}).get("activeSpecial", {})
	var halt: Dictionary = micro.get("activeHalt", {})
	var qa: Dictionary = micro.get("activeQa", {})
	var rush: bool = bool(_game.fund.get("bearStress", {}).get("active", false))
	var earnings: int = _game.exchange.news_today().filter(func(item): return item.get("kind") == "earnings").size()
	var open: Dictionary = {"ipo": ipo, "duel": duel, "halt": halt, "qa": qa,
		"visitor": visitor, "boardroom": board, "hedge": hedge}
	var spawned := {}
	for id: String in open:
		spawned[id] = int(open[id].get("spawnDay", open[id].get("startDay", open[id].get("openDay", -1)))) == day
	return {
		"day": day, "active": open.values().filter(func(value): return not value.is_empty()).size(),
		"regularSpawns": int(spawned["ipo"]) + int(spawned["visitor"]) + int(spawned["boardroom"]) + int(spawned["hedge"]),
		"spawned": spawned, "earningsReports": earnings, "bearPressure": rush,
		"headlines": _notices["headlines"], "toasts": _notices["toasts"],
	}


func _career_snapshot(day: int) -> Dictionary:
	var ledger: Array = _game.wallet["ledger"]
	var bonuses := 0.0
	for review: Dictionary in _game.career["evaluations"]:
		bonuses += float(review.get("alphaBonus", 0.0))
	return {"day": day, "rank": _game.get_career_rank(), "cash": _game.get_cash(),
		"equity": _game.get_equity(), "wallet": _game.wallet["cash"], "walletDebt": _game.wallet["debt"],
		"alphaDividends": _round(bonuses), "mandate": _game.mandate["status"],
		"studioPaid": ledger.filter(func(row): return row["kind"] == "studioPayroll").size()}


func _summarize(runs: Array) -> Dictionary:
	var funds := {}
	var bear_gaps := []
	var wave_counts := []
	var wallet := {}
	var events := []
	for run: Dictionary in runs:
		events.append_array(run["events"])
		var long_dd := 0.0
		for row: Dictionary in run["funds"]:
			var key := "%s/%s" % [row["strategy"], row["policy"]]
			var group: Array = funds.get_or_add(key, [])
			group.append(row)
			if row["policy"] != "disciplined":
				continue
			wave_counts.append(row["waves"])
			if row["strategy"] == "longOnly":
				long_dd = float(row["maxDrawdownPct"])
			if row["strategy"] == "marketNeutral" and float(run["worstMarketWindowPct"]) <= -8.0:
				bear_gaps.append(long_dd - float(row["maxDrawdownPct"]))
	for key: String in funds:
		var group: Array = funds[key]
		var means := {}
		for field in ["returnPct", "maxDrawdownPct", "lpTrust", "waves", "resolved", "shielded", "fees", "alignedDays", "driftDays"]:
			means[field] = _round(_mean(group.map(func(row): return row[field])))
		means["liquidationPct"] = _round(100.0 * group.filter(func(row): return row["status"] == "closed").size() / group.size())
		funds[key] = means
	for day in CHECKPOINTS:
		var group := runs.map(func(run): return run["career"][str(day)])
		var row := {}
		for field in ["cash", "equity", "wallet", "walletDebt", "alphaDividends", "rank"]:
			var values := group.map(func(snapshot): return snapshot[field])
			row[field] = {"min": values.min(), "mean": _round(_mean(values)), "max": values.max()}
		wallet[str(day)] = row
	var event_stats := {}
	for field in ["active", "regularSpawns", "headlines", "toasts", "earningsReports"]:
		var values := events.map(func(row): return row[field])
		event_stats[field] = {"mean": _round(_mean(values)), "max": values.max()}
	event_stats["daysWithStackedRegularSpawns"] = events.filter(func(row): return int(row["regularSpawns"]) > 1).size()
	var timings := runs.map(func(run): return run["performance"])
	return {
		"funds": funds, "career": wallet, "events": event_stats,
		"performance": {
			"saveBytesMax": timings.map(func(row): return row["saveBytes"]).max(),
			"saveGameMeanMs": _round(_mean(timings.map(func(row): return row["saveGameMs"]))),
			"saveGameMaxMs": timings.map(func(row): return row["saveGameMs"]).max(),
			"auditAdvanceMeanMs": _round(_mean(timings.map(func(row): return row["advanceMeanMs"]))),
			"auditAdvanceMaxMs": timings.map(func(row): return row["advanceMaxMs"]).max(),
			"liveStepDayMs": timings[0]["stepDayMs"],
		},
		"disciplinedMeanWaves": _round(_mean(wave_counts)),
		"bearMarketSeeds": bear_gaps.size(), "bearMeanNeutralDrawdownAdvantagePp": _round(_mean(bear_gaps)),
		"day30OfficeReadySeeds": runs.filter(func(run): return run["day30OfficeReady"]).size(),
	}


func _check_balance_targets(summary: Dictionary) -> void:
	for strategy in STRATEGIES:
		if float(summary["funds"][strategy + "/disciplined"]["liquidationPct"]) >= 15.0:
			_issues.append("%s disciplined liquidation rate reached 15%%" % strategy)
	var waves := float(summary["disciplinedMeanWaves"])
	if waves < 0.5 or waves > 3.0:
		_issues.append("Disciplined mean redemption waves out of range: %.2f" % waves)
	if int(summary["bearMarketSeeds"]) == 0 or float(summary["bearMeanNeutralDrawdownAdvantagePp"]) <= 0.0:
		_issues.append("Market-neutral drawdown was not lower in bear scenarios")
	if int(summary["day30OfficeReadySeeds"]) != SEEDS.size():
		_issues.append("Some careers could not cover the studio and two upgrades by Day 30")
	if int(summary["events"]["daysWithStackedRegularSpawns"]) != 0:
		_issues.append("Some trading days generated multiple regular interactive events")


func _mean(values: Array) -> float:
	var total := 0.0
	for value in values:
		total += float(value)
	return total / maxi(1, values.size())


func _round(value: float) -> float:
	return SmaFormat.round_to(value, 2)
