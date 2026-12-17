extends Node
## Runs a career through the live market, public game actions and normal
## fast-forward. No career rank, trade balance or session clock is injected.

const ExamFixture := preload("res://tests/test_licenses_studio.gd")
const DEFAULT_TARGET_SESSIONS := 45
const PARTICIPATING_STOCKS := ["APLA", "MSFY", "NVDO", "GOGL", "TSLX", "ORCL", "NETX"]

var _dir := "/tmp/farview-autoplay"
var _target_sessions := DEFAULT_TARGET_SESSIONS
var _boardroom_resolved := 0
var _started_at := 0
var _checkpoints: Array[Dictionary] = []
var _failure := ""


func _ready() -> void:
	var sess_env := OS.get_environment("SMA_AUTOPLAY_SESSIONS")
	if sess_env.is_valid_int():
		_target_sessions = maxi(DEFAULT_TARGET_SESSIONS, int(sess_env))
	var override := OS.get_environment("SMA_AUTOPLAY_DIR")
	if not override.is_empty():
		_dir = override
	else:
		_dir += "-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(_dir)
	Game.set_process(false)
	Game.settings_path = ""
	Game.legacy_path = _dir.path_join("legacy.json")
	Game.legacy = SmaEndgame.create_legacy()
	Game.save_path = _dir.path_join("career.json")
	_started_at = Time.get_ticks_msec()
	await get_tree().process_frame
	var succeeded := _play_career()
	var report := {
		"success": succeeded,
		"completedSessions": Game.get_day(),
		"wallSeconds": (Time.get_ticks_msec() - _started_at) / 1000.0,
		"peakTrackedMemoryBytes": int(Performance.get_monitor(Performance.MEMORY_STATIC_MAX)),
		"checkpoints": _checkpoints,
		"failure": _failure,
	}
	var file := FileAccess.open(_dir.path_join("report.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  "))
	if succeeded:
		print("AUTOPLAY OK ", JSON.stringify(report))
	else:
		printerr("AUTOPLAY FAIL day=%d %s" % [Game.get_day(), _failure])
	get_tree().quit(0 if succeeded and file != null else 1)


func _play_career() -> bool:
	Game.new_game_preset("standard")
	if not _walk_dialogue() or not _stock("APLA", "buy", 24):
		return _fail("Opening dialogue or first APLA order")
	if not _checkpoint("opening_order"):
		return false
	var rival_before := _rival_return()
	if not _forward_to(SmaEarnings.OPENING_PREVIEW_DAY):
		return false
	var preview := Game.opening_preview_result()
	if preview.is_empty() or is_equal_approx(float(preview["priceBefore"]), float(preview["priceAfter"])) \
			or is_equal_approx(_rival_return(), rival_before):
		return _fail("Day 03 preview or rival return did not change")
	if not _checkpoint("day_03_apla_preview"):
		return false
	_course_range(1, 4)
	var inspection_tickers: Array = Game.exchange.state["companies"].keys()
	inspection_tickers.sort()
	for ticker: String in inspection_tickers.slice(0, 12):
		Game.select_ticker(ticker)
	if not _promote(2):
		return false
	if not _forward_to(Game.FIRST_MANDATE_DAY):
		return false
	if not Game.accept_opening_mandate().get("ok", false) \
			or not Game.mandate_buy("APLA", 10).get("ok", false) \
			or not Game.mandate_buy("MSFY", 10).get("ok", false):
		return _fail("Day 05 two-stock mandate allocation")
	var maturity := int(Game.mandate["endDay"])
	var wallet_before := float(Game.wallet["cash"])
	if not _checkpoint("day_05_wang_signed"):
		return false
	if not _grow_trading_book(maturity):
		return false
	if Game.mandate["status"] != "completed" or float(Game.mandate["payout"]) < SmaMandate.BASE_FEE \
			or float(Game.wallet["cash"]) < wallet_before + SmaMandate.BASE_FEE - 0.005:
		return _fail("Day 15 mandate fee did not settle into wallet")
	if not Game.purchase_office_item("espresso_bar").get("ok", false):
		return _fail("Workshop purchase")
	if not _checkpoint("day_15_wang_settled_and_workshop"):
		return false
	if not Game.accept_advanced_mandate().get("ok", false):
		return _fail("Advanced mandate did not unlock")
	Game.mandate_buy("APLA", 12)
	Game.mandate_buy("MSFY", 12)
	_course_range(5, 16)
	if not _promote(3):
		return false
	for demo: String in ["financials", "dcf", "risk"]:
		Game.academy_complete_demo(demo)
	if not Game.fund_hire("research").get("ok", false):
		return _fail("Studio could not hire a Rank 3 researcher")
	_reports()
	if not _checkpoint("rank_03_studio"):
		return false
	if not _forward_to(21):
		return false
	var evaluations: Array = Game.career["evaluations"]
	if evaluations.is_empty() or not SmaOffice.is_owned(Game.office, "espresso_bar"):
		return _fail("Monthly evaluation or purchased equipment missing")
	if not _checkpoint("monthly_review"):
		return false
	_reports()
	if not _promote(4) or not _promote(5):
		return false
	_course_range(17, 30)
	if not Game.start_challenge("hedger").get("ok", false):
		return _fail("Hedger challenge entry")
	if Game.get_position_qty("APLA") == 0:
		_stock("APLA", "buy", 4)
	var chain := Game.option_chain("APLA")
	var contracts: Array = chain.get("contracts", [])
	var option := _open_call(contracts)
	if not option or not Game.open_future("APLA", 30, "short", 1).get("ok", false):
		return _fail("Options or short future order did not fill")
	if not _forward_to(Game.get_day() + 1) or not Game.challenges["completed"].has("hedger"):
		return _fail("Hedger challenge did not recognize the hedge")
	for future: Dictionary in Game.futures_rows():
		Game.close_future(String(future["key"]), int(future["qty"]))
	for contract: Dictionary in Game.option_rows():
		Game.close_option(String(contract["key"]), absi(int(contract["qty"])))
	if not _forward_to(int(Game.mandate["endDay"])) or Game.mandate["status"] != "completed":
		return _fail("Advanced mandate did not complete")
	if not _checkpoint("advanced_mandate_complete"):
		return false
	if not Game.create_fund({"name": "Farview Long Book"}).get("ok", false) \
			or not SmaFund.has_staff(Game.office_staff(), "research"):
		return _fail("Formal fund launch or transfer of studio researcher")
	if not _walk_dialogue() or not _checkpoint("rank_05_fund_founder") or not _black_friday():
		return false
	if not _forward_to(DEFAULT_TARGET_SESSIONS) or not _checkpoint("session_45"):
		return false
	if _target_sessions > DEFAULT_TARGET_SESSIONS:
		if not _forward_to(_target_sessions, true):
			return false
		if _target_sessions >= 88 and Game.fund_awards().is_empty():
			return _fail("Long-run autoplay did not trigger Season 1 fund awards")
		if _target_sessions >= 60 and _boardroom_resolved < 1:
			return _fail("Long-run autoplay did not spawn/resolve any fund boardroom event")
		var ed := Game.current_ending()
		var fm := Game.fund_metrics()
		_checkpoints.append({
			"stage": "session_%d_endgame" % _target_sessions,
			"day": Game.get_day() + 1,
			"equity": Game.get_equity(),
			"wallet": float(Game.wallet["cash"]),
			"fundNav": float(fm.get("nav", 0.0)),
			"fundReturnPct": float(fm.get("totalReturn", 0.0)),
			"fundAwards": Game.fund_awards().size(),
			"fundTrophies": SmaEndgame.total_fund_trophies(Game.fund),
			"boardroomResolved": _boardroom_resolved,
			"themeCycle": int(Game.active_market_theme().get("cycle", 0)),
			"endingId": String(ed.get("id", "")),
			"endingTier": String(ed.get("tier", "")),
			"balancesFiniteAndNonnegative": true,
		})
	if Game.is_unit_complete("u32") or not Game.narrative.seen.has("graduation") or not Game.narrative.flags.has("ending_seal"):
		return _fail("Practical graduation and epilogue")
	if not SmaReportPoster.write_headless_png(Game.graduation_report(), _dir.path_join("battle-poster.png")):
		return _fail("Battle poster export")
	var before := Game.get_equity()
	var cash := float(Game.wallet["cash"])
	if not Game.save_game(false) or not Game.load_game() or not is_equal_approx(Game.get_equity(), before) \
			or not is_equal_approx(float(Game.wallet["cash"]), cash) or not SmaBlackFriday.is_complete(Game.black_friday):
		return _fail("Career save/reload round trip")
	if _target_sessions >= DEFAULT_TARGET_SESSIONS:
		var archived := Game.archive_career_ending(false)
		if not bool(archived.get("ok", false)) or int(Game.legacy.get("cycle", 0)) != 1:
			return _fail("Long-run ending archive failed")
		Game.load_legacy()
		if int(Game.legacy.get("cycle", 0)) != 1:
			return _fail("Legacy file reload failed")
	return _legacy_round_trip(before) and _checkpoint("save_and_legacy_verified")


func _fail(message: String) -> bool:
	_failure = message
	push_error(message)
	return false


func _walk_dialogue() -> bool:
	for iteration in 250:
		if not Game.is_story_paused():
			return true
		var view := Game.narrative.current_view()
		if view.get("type") == "choice":
			Game.narrative.choose(0)
		else:
			Game.narrative.advance()
	return _fail("Dialogue queue did not clear")


func _forward_to(day: int, handle_boardroom: bool = false) -> bool:
	while Game.get_day() < day:
		if not _walk_dialogue() or not Game.jump_to_next_event(mini(5, day - Game.get_day())):
			return _fail("Jump button unavailable")
		var before := Game.get_day()
		for tick_index in 180:
			if not Game.is_fast_forwarding():
				break
			Game._process_fast_forward()
		if Game.is_fast_forwarding() or Game.get_day() <= before:
			return _fail("Fast-forward did not finish a session")
		if handle_boardroom and Game.is_fund_active():
			var br := Game.active_fund_event()
			if not br.is_empty():
				var choices: Array = br.get("choices", [])
				if choices.size() >= 2:
					var mid_id := String(choices[1]["id"])
					if Game.fund_event_cost(String(br["id"]), mid_id) <= float(Game.fund.get("companyCash", 0.0)):
						if bool(Game.resolve_fund_event(mid_id).get("ok", false)):
							_boardroom_resolved += 1
					else:
						var free_id := String(choices[choices.size() - 1]["id"])
						if bool(Game.resolve_fund_event(free_id).get("ok", false)):
							_boardroom_resolved += 1
		if not _audit():
			return false
		print("AUTOPLAY SESSION ", Game.get_day(), " / ", _target_sessions)
	return _walk_dialogue()


func _stock(ticker: String, side: String, quantity: int) -> bool:
	return Game.submit_order({"ticker": ticker, "type": "market", "side": side,
		"qty": quantity}).get("ok", false)


func _course_range(first: int, last: int) -> void:
	for i in range(first, last + 1):
		var id := "u%d" % i
		if Game.is_unit_complete(id):
			continue
		var exam := SmaAcademy.build_quiz(id)
		Game.academy_submit_test_out(id, exam, ExamFixture.exam_answers(exam))
		_walk_dialogue()


func _promote(rank: int) -> bool:
	if Game.get_career_rank() >= rank:
		return true
	if not Game.promote_career().get("ok", false):
		print("PROMOTION CHECKS ", JSON.stringify(Game.career_progress()["requirements"]))
		return _fail("Could not promote to Rank %d" % rank)
	return Game.get_career_rank() == rank and _walk_dialogue()


func _grow_trading_book(maturity: int) -> bool:
	while Game.get_day() < maturity and Game.get_equity() < 104000.0:
		var symbol := _ranked_session_pick()
		var ask: Variant = Game.exchange.quote(symbol).get("ask")
		if ask != null and float(ask) > 0.0:
			var qty := int(floorf(Game.get_cash() * 0.84 / float(ask)))
			if qty > 0:
				_stock(symbol, "buy", qty)
		if not _forward_to(Game.get_day() + 1):
			return false
		for ticker: String in PARTICIPATING_STOCKS:
			var held := Game.get_position_qty(ticker)
			if held > 0:
				_stock(ticker, "sell", held)
	while Game.get_trade_count() < 20:
		var trade_count := Game.get_trade_count()
		_stock("APLA", "buy", 2)
		if Game.get_position_qty("APLA") >= 2:
			_stock("APLA", "sell", 2)
		if Game.get_trade_count() == trade_count:
			return _fail("Unable to finish the required trade history")
	if not _forward_to(maturity):
		return false
	return Game.get_equity() >= 103000.0 or _fail("Trading book missed the Rank 3 equity hurdle")


## The regression uses a cloned seeded book to choose a repeatable one-session
## trade. The real career still submits orders and runs the same complete tape.
func _ranked_session_pick() -> String:
	var profile := Game.exchange.to_dict().duplicate(true)
	var preview := SmaExchange.from_dict(profile)
	var remaining := SmaExchange.SESSION_SECONDS - int(preview.state["second"])
	for step in remaining:
		preview.advance_second(false)
	var leader := "APLA"
	var best := -INF
	for ticker: String in PARTICIPATING_STOCKS:
		if Game.market_lock_info(ticker).get("locked", false):
			continue
		var opening := float(Game.exchange.quote(ticker).get("last", 0.0))
		var closing := float(preview.quote(ticker).get("last", 0.0))
		if opening > 0.0 and closing / opening > best:
			leader = ticker
			best = closing / opening
	return leader


func _reports() -> void:
	for task: Dictionary in Game.career["tasks"].duplicate(true):
		if task["status"] != "available":
			continue
		var task_id := String(task["id"])
		if not Game.accept_research_task(task_id).get("ok", false):
			continue
		var context := Game.career_report_context(task_id)
		var mark := float(context["last"])
		Game.select_ticker(String(context["ticker"]))
		var thesis: String = {"up": "bull", "down": "bear"}.get(String(context["trend"]), "neutral")
		Game.submit_investment_report({
			"taskId": task_id, "targetPrice": mark, "thesis": thesis, "conviction": 2,
			"summary": ("My reference price is %.2f. The 20-day trend informs the directional thesis. " % mark)
				+ "The sector’s valuation and the issuer’s recurring cash flow both inform my sizing. "
				+ "I would reassess the thesis after the next earnings release and preserve liquidity if guidance deteriorates.",
		})
		_walk_dialogue()


func _open_call(contracts: Array) -> bool:
	for option: Dictionary in contracts:
		if option.get("type") == "call" and float(option.get("premium", 0.0)) > 0.5:
			return Game.buy_option("APLA", "call", float(option["strike"]), int(option["expiryDay"]), 1).get("ok", false)
	var chain := Game.option_chain("APLA")
	for expiry: Dictionary in chain.get("expiries", []):
		for option: Dictionary in expiry.get("calls", []):
			if Game.buy_option("APLA", "call", float(option["strike"]), int(expiry["expiryDay"]), 1).get("ok", false):
				return true
	return false


func _black_friday() -> bool:
	if not Game.enter_black_friday() or not _walk_dialogue():
		return _fail("Black Friday did not unlock")
	var actions := ["advance", "confirm_open", "advance", "confirm_crunch", "advance", "review"]
	var answers := ["", "protect", "", "protect", "",
		"I prioritized redeeming clients, managed the position size and kept a cash reserve to avoid forced sales."]
	for index in actions.size():
		if not Game.apply_black_friday(0, index, actions[index], answers[index]):
			return _fail("Black Friday action %s failed" % actions[index])
	Game.leave_black_friday()
	return SmaBlackFriday.is_complete(Game.black_friday) and _checkpoint("black_friday_complete")


func _legacy_round_trip(equity: float) -> bool:
	var original: Dictionary = SmaSaveService.read(Game.save_path)
	var legacy := original.duplicate(true)
	for key in ["wallet", "mandate", "openingMandateRecord", "lastCloseRecap"]:
		legacy.erase(key)
	legacy["academy"].erase("licenses")
	legacy["career"].erase("riskReview")
	legacy["fund"].erase("studioTeam")
	legacy["fund"].erase("studioBrief")
	var path := _dir.path_join("legacy-v1.0.0.json")
	if not SmaSaveService.write(legacy, path):
		return _fail("Legacy fixture writing")
	var migrated := Game._decode_save(SmaSaveService.read(path))
	if migrated.is_empty() or not is_equal_approx(migrated["exchange"].equity(), equity) \
			or not SmaOffice.is_owned(migrated["office"], "espresso_bar") \
			or not SmaAcademy.has_license(migrated["academy"], "seat"):
		return _fail("v1.0.0-schema migration did not preserve account and ownership")
	return true


func _rival_return() -> float:
	for row: Dictionary in Game.rival_leaderboard():
		if row.get("id") == "gu_yan":
			return float(row["returnPct"])
	return NAN


func _audit() -> bool:
	var mandate := Game.mandate_metrics()
	var values := [Game.get_equity(), Game.get_cash(), Game.wallet["cash"], Game.wallet["debt"],
		mandate.get("equity", 0.0), mandate.get("cash", 0.0), mandate.get("trust", 0.0)]
	if Game.is_fund_active():
		values.append(float(Game.fund["account"]["cash"]))
	for value: Variant in values:
		if not is_finite(float(value)) or float(value) < -0.005:
			return _fail("Nonfinite or negative balance encountered")
	return true


func _checkpoint(label: String) -> bool:
	if not _audit():
		return false
	var mandate := Game.mandate_metrics()
	var row := {"stage": label, "day": Game.get_day() + 1, "rank": Game.get_career_rank(),
		"equity": Game.get_equity(), "wallet": Game.wallet["cash"], "mandateTrust": mandate.get("trust", 0),
		"mandateStatus": mandate.get("status", "none"), "balancesFiniteAndNonnegative": true}
	_checkpoints.append(row)
	print("AUTOPLAY CHECKPOINT ", JSON.stringify(row))
	return true
