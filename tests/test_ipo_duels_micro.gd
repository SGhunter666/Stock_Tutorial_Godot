extends "res://tests/test_base.gd"

const AudioScript := preload("res://app/audio.gd")


func run() -> void:
	_test_ipo_desk()
	_test_duels()
	_test_micro_events()
	_test_halt_reopening()
	_test_live_earnings()
	_test_unified_market_events()
	_test_ipo_sector_market()
	_test_audio_and_ui_purity()


func _make_exchange_state(seed_str: String = "ipo-duel-seed") -> Dictionary:
	var ex := SmaExchange.new(seed_str, 100000.0)
	return ex.state


func _test_ipo_desk() -> void:
	describe("SmaIpoDesk: 6 offerings, roadshow, lottery/refund, cornerstone lockup & wave bias")
	eq(SmaIpoDesk.OFFERINGS.size(), 6, "catalog has 6 IPO issuers")
	eq(SmaIpoDesk.TIERS.size(), 3, "catalog has 3 subscription tiers")

	var career := SmaCareer.create_state()
	var wallet := SmaWallet.create_state()
	wallet["cash"] = 5000.0
	var office := SmaOffice.create_state()

	# Hot wave increases oversubscription & expected debut pop relative to cold wave
	var c_hot := SmaCareer.create_state()
	var c_cold := SmaCareer.create_state()
	var act_hot := SmaIpoDesk.spawn_offering(c_hot, 3, "wave-seed", 3.5, {"hot": ["technology"], "cold": []}, "CLDA")
	var act_cold := SmaIpoDesk.spawn_offering(c_cold, 3, "wave-seed", 3.5, {"hot": [], "cold": ["technology"]}, "CLDA")
	check(float(act_hot["oversub"]) > float(act_cold["oversub"]), "hot wave raises oversubscription")
	check(float(act_hot["debutPopPct"]) > float(act_cold["debutPopPct"]), "hot wave lifts debut pop")
	eq(String(act_hot["waveBias"]), "hot", "hot wave bias recorded")
	eq(String(act_cold["waveBias"]), "cold", "cold wave bias recorded")

	# Rate-sensitive issuer penalized under high policy rate
	var c_low := SmaCareer.create_state()
	var c_hi := SmaCareer.create_state()
	var a_low := SmaIpoDesk.spawn_offering(c_low, 3, "rate-seed", 2.5, {}, "CLDA")
	var a_hi := SmaIpoDesk.spawn_offering(c_hi, 3, "rate-seed", 5.0, {}, "CLDA")
	check(float(a_low["debutPopPct"]) > float(a_hi["debutPopPct"]), "lower policy rate boosts rate-sensitive IPO pop")

	# Roadshow clue reveals signal once and raises allocation odds
	var spawned := SmaIpoDesk.spawn_offering(career, 3, "demo-seed", 3.0, {"hot": ["financials"]}, "FINL")
	eq(String(spawned["symbol"]), "FINL", "forced FINL offering spawned")
	eq(String(spawned["phase"]), "bookbuild", "starts in bookbuild phase")
	var rs := SmaIpoDesk.inspect_roadshow(career)
	check(bool(rs.get("ok", false)), "roadshow inspection succeeds once")
	check(String(rs.get("signal", "")) in ["strong", "mixed", "weak"], "roadshow returns valid signal")
	var rs_dup := SmaIpoDesk.inspect_roadshow(career)
	check(not bool(rs_dup.get("ok", false)), "roadshow cannot be inspected twice")

	# Rank gate on syndicate (minRank 2) & cornerstone (minRank 4 or bull_statue)
	var bad_syn := SmaIpoDesk.subscribe(career, wallet, "syndicate", 3, 1, office)
	check(not bool(bad_syn.get("ok", false)) and String(bad_syn.get("error", "")) == "ipo.errorRank",
		"syndicate blocked below rank 2")
	var bad_cs := SmaIpoDesk.subscribe(career, wallet, "cornerstone", 3, 2, office)
	check(not bool(bad_cs.get("ok", false)) and String(bad_cs.get("error", "")) == "ipo.errorCornerstoneLocked",
		"cornerstone blocked below rank 4 without bull_statue")

	# Retail lottery subscription, debut refund, manual exit
	var cash_before := float(wallet["cash"])
	var sub := SmaIpoDesk.subscribe(career, wallet, "retail", 3, 1, office)
	check(bool(sub.get("ok", false)), "retail subscribe succeeds")
	approx(float(wallet["cash"]), cash_before - 400.0, 0.01, "retail deposit debited from wallet")
	var sub_dup := SmaIpoDesk.subscribe(career, wallet, "retail", 3, 1, office)
	check(not bool(sub_dup.get("ok", false)), "duplicate subscribe blocked")

	var debut_day := int(spawned["debutDay"])
	var adv_list := SmaIpoDesk.advance_day(career, wallet, debut_day, "demo-seed", 3.0, {"hot": ["financials"]}, office, 10)
	var listed: Dictionary = adv_list.get("listed", {})
	check(not listed.is_empty(), "IPO lists on debutDay")
	check(int(listed.get("shares", 0)) >= 1, "at least 1 share allocated")
	var view := SmaIpoDesk.active_view(career, debut_day, 1, office)
	eq(String(view["phase"]), "listed", "view switches to listed")
	check(bool(view["canExit"]), "retail share unlocked on debut day")
	var alloc_cost := float(view["allocatedCost"])
	var refund := float(listed["refund"])
	approx(alloc_cost + refund, 400.0, 0.02, "allocatedCost + refund equals original deposit")

	var ex_res := SmaIpoDesk.exit_position(career, wallet, debut_day)
	check(bool(ex_res.get("ok", false)), "retail exit succeeds")
	approx(float(wallet["cash"]), cash_before + float(ex_res["netPnl"]), 0.02,
		"wallet reflects exact net P&L after deposit/refund/payout")
	eq(int(career["ipo"]["totalCompleted"]), 1, "totalCompleted incremented")
	check(SmaIpoDesk.active_view(career, debut_day, 1, office).is_empty(), "active cleared after exit")

	# Cornerstone unlocked by bull_statue -> 5% discount, 100% fill, 3-day lockup & auto-exit
	var office_bull := SmaOffice.create_state()
	office_bull["owned"].append("bull_statue")
	check(SmaIpoDesk.can_cornerstone(1, office_bull), "bull_statue unlocks cornerstone at rank 1")
	var c2 := SmaCareer.create_state()
	var w2 := SmaWallet.create_state()
	w2["cash"] = 4000.0
	var s2 := SmaIpoDesk.spawn_offering(c2, 10, "cs-seed", 3.2, {}, "VOLT")
	var sub_cs := SmaIpoDesk.subscribe(c2, w2, "cornerstone", 10, 1, office_bull)
	check(bool(sub_cs.get("ok", false)), "cornerstone subscribe succeeds with bull_statue")
	var d2 := int(s2["debutDay"])
	var l2 := SmaIpoDesk.advance_day(c2, w2, d2, "cs-seed", 3.2, {}, office_bull, 0)
	var expected_entry := SmaFormat.round_to(21.0 * 0.95, 2)
	approx(float(l2["listed"]["entryPrice"]), expected_entry, 0.01, "cornerstone gets 5% offer discount")
	eq(int(l2["listed"]["lockup"]), SmaIpoDesk.CORNERSTONE_LOCKUP, "cornerstone lockup is 3 days")
	var early_exit := SmaIpoDesk.exit_position(c2, w2, d2 + 1)
	check(not bool(early_exit.get("ok", false)) and String(early_exit.get("error", "")) == "ipo.errorLocked",
		"cornerstone cannot exit during 3-day lockup")
	# Advance to autoExitDay -> forces settlement
	var auto_day := d2 + SmaIpoDesk.MAX_HOLD_DAYS
	var a_res := {}
	for dd in range(d2 + 1, auto_day + 1):
		a_res = SmaIpoDesk.advance_day(c2, w2, dd, "cs-seed", 3.2, {}, office_bull, 0)
	check(bool((a_res.get("autoSettled", {}) as Dictionary).get("ok", false)), "auto-exit settles after MAX_HOLD_DAYS")
	eq(int(c2["ipo"]["cornerstoneCount"]), 1, "cornerstoneCount incremented")

	# Unsubscribed offering closes cleanly on debut
	var c_skip := SmaCareer.create_state()
	var w_skip := SmaWallet.create_state()
	var ss := SmaIpoDesk.spawn_offering(c_skip, 5, "skip-seed", 3.5, {}, "BIOR")
	var adv_skip := SmaIpoDesk.advance_day(c_skip, w_skip, int(ss["debutDay"]), "skip-seed", 3.5, {}, office, 0)
	eq(String(adv_skip["skippedClosed"]), "BIOR", "unsubscribed offering logged as skippedClosed")

	# Validation & normalization
	check(SmaIpoDesk.is_valid(career["ipo"]), "valid IPO state passes is_valid")
	check(not SmaIpoDesk.is_valid({"spawnCount": -1}), "negative spawnCount rejected")
	check(not SmaIpoDesk.is_valid({"active": {"symbol": "FAKE", "phase": "bookbuild"}}), "unknown IPO symbol rejected")
	var norm := SmaIpoDesk.normalize_state({"spawnCount": -5, "active": {"symbol": "CLDA", "phase": "bookbuild", "allocRatio": 4.0}})
	eq(int(norm["spawnCount"]), 0, "normalize clamps negative spawnCount")
	approx(float(norm["active"]["allocRatio"]), 1.0, 0.001, "normalize clamps allocRatio to 1.0")

	# Ledger kinds valid
	var kinds: Array = wallet["ledger"].map(func(e: Dictionary): return String(e["kind"]))
	check("ipo_deposit" in kinds and "ipo_payout" in kinds, "wallet ledger records ipo_deposit & ipo_payout")


func _test_duels() -> void:
	describe("SmaDuels: 1v1 formats, Cup rank gate, drawdown cap, settlement & cooldown")
	eq(SmaDuels.FORMATS.size(), 4, "4 duel/cup formats defined")

	var ex_state := _make_exchange_state("duel-test-seed")
	var career := SmaCareer.create_state()
	var wallet := SmaWallet.create_state()
	wallet["cash"] = 1000.0

	# Cup requires Rank 2+
	var cup_locked := SmaDuels.start_match(career, "tournament_cup", ex_state, 100000.0, 100000.0, 1, 1)
	check(not bool(cup_locked.get("ok", false)) and String(cup_locked.get("error", "")) == "duel.errorRank",
		"tournament_cup gated behind Rank 2")

	# Start gu_yan 5-day 1v1 sprint and win via strong equity lead
	var st_ok := SmaDuels.start_match(career, "gu_yan", ex_state, 100000.0, 100000.0, 1, 1)
	check(bool(st_ok.get("ok", false)), "gu_yan 1v1 starts cleanly")
	eq(int(st_ok["endDay"]), 6, "5-day duel ends on day 6")
	var dup := SmaDuels.start_match(career, "chen_xi", ex_state, 100000.0, 100000.0, 1, 1)
	check(not bool(dup.get("ok", false)) and String(dup.get("error", "")) == "duel.errorActive",
		"cannot start second concurrent duel")

	var lv := SmaDuels.live_view(career, ex_state, 108000.0, 100000.0, 3)
	eq(int(lv["daysLeft"]), 3, "live_view tracks daysLeft")
	eq(int(lv["playerRank"]), 1, "player ranked #1 when +8% vs flat rival")
	eq((lv["standings"] as Array).size(), 2, "1v1 standings contain 2 entries")

	var mid := SmaDuels.advance_day(career, wallet, ex_state, 105000.0, 100000.0, 4)
	check(mid.is_empty(), "advance_day before endDay does not settle")
	var settled := SmaDuels.advance_day(career, wallet, ex_state, 112000.0, 100000.0, 6)
	check(bool(settled.get("settled", false)), "duel settles on endDay")
	eq(String(settled["outcome"]), "win", "player wins with +12% equity")
	approx(float(settled["prize"]), 650.0, 0.01, "gu_yan win awards $650 prize")
	approx(float(wallet["cash"]), 1650.0, 0.01, "duel prize credited to wallet")
	eq(int(career["duels"]["wins"]), 1, "win counter incremented")

	# 2-day cooldown blocks immediate rematch
	eq(SmaDuels.cooldown_remaining(career, 6), 2, "2d cooldown immediately after finish")
	var cd_block := SmaDuels.start_match(career, "chen_xi", ex_state, 112000.0, 100000.0, 7, 2)
	check(not bool(cd_block.get("ok", false)) and String(cd_block.get("error", "")) == "duel.errorCooldown",
		"cooldown blocks rematch 1 day later")

	# lao_chen 4.0% max drawdown cap forces instant loss even if ending return is positive!
	var c_lc := SmaCareer.create_state()
	var w_lc := SmaWallet.create_state()
	check(bool(SmaDuels.start_match(c_lc, "lao_chen", ex_state, 100000.0, 100000.0, 10, 1).get("ok", false)),
		"lao_chen match starts")
	# Spike to 105k, dip to 99k (~5.71% DD > 4.0% cap), then recover to 120k
	SmaDuels.advance_day(c_lc, w_lc, ex_state, 105000.0, 100000.0, 11)
	SmaDuels.advance_day(c_lc, w_lc, ex_state, 99000.0, 100000.0, 12)
	var lc_end := SmaDuels.advance_day(c_lc, w_lc, ex_state, 120000.0, 100000.0, 15)
	check(bool(lc_end.get("ddBreached", false)), "lao_chen flags ddBreached when DD > 4%")
	eq(String(lc_end["outcome"]), "loss", "lao_chen DD breach forces loss")

	# 4-trader tournament_cup draw & win check at Rank 2
	var c_cup := SmaCareer.create_state()
	var w_cup := SmaWallet.create_state()
	check(bool(SmaDuels.start_match(c_cup, "tournament_cup", ex_state, 100000.0, 100000.0, 1, 2).get("ok", false)),
		"tournament_cup unlocked at Rank 2")
	var cup_lv := SmaDuels.live_view(c_cup, ex_state, 100000.0, 100000.0, 2)
	eq((cup_lv["standings"] as Array).size(), 4, "cup standings contain all 4 traders")
	var cup_draw := SmaDuels.advance_day(c_cup, w_cup, ex_state, 100000.0, 100000.0, 9)
	eq(String(cup_draw["outcome"]), "draw", "flat vs flat settles as draw")
	approx(float(cup_draw["prize"]), 525.0, 0.01, "cup draw splits 35% of $1500 prize")
	# Win a cup to increment cupTitles
	check(bool(SmaDuels.start_match(c_cup, "tournament_cup", ex_state, 100000.0, 100000.0, 12, 2).get("ok", false)),
		"second cup starts after cooldown")
	var cup_win := SmaDuels.advance_day(c_cup, w_cup, ex_state, 115000.0, 100000.0, 20)
	eq(String(cup_win["outcome"]), "win", "cup victory settled")
	eq(int(c_cup["duels"]["cupTitles"]), 1, "cupTitles incremented on cup win")

	# Validation & normalization
	check(SmaDuels.is_valid(career["duels"]), "valid duel state passes is_valid")
	check(not SmaDuels.is_valid({"wins": -2}), "negative wins rejected")
	check(not SmaDuels.is_valid({"active": {"formatId": "invalid", "playerStart": 1000.0}}), "invalid format rejected")
	var dnorm := SmaDuels.normalize_state({"losses": -3, "totalPrize": -100.0})
	eq(int(dnorm["losses"]), 0, "normalize clamps negative losses")
	approx(float(dnorm["totalPrize"]), 0.0, 0.001, "normalize clamps negative totalPrize")


func _test_micro_events() -> void:
	describe("SmaMicroEvents: 6 Earnings Call Q&A cases & 4 Halt Call-Auctions")
	eq(SmaMicroEvents.EARNINGS_QA.size(), 6, "6 live earnings Q&A cases")
	eq(SmaMicroEvents.HALT_AUCTIONS.size(), 4, "4 intraday halt call-auction cases")

	var career := SmaCareer.create_state()
	var wallet := SmaWallet.create_state()
	wallet["cash"] = 1000.0

	# Verify sharp question bonus + hit mastery across all 6 Q&A cases
	for qdef in SmaMicroEvents.EARNINGS_QA:
		var qid := String(qdef["id"])
		SmaMicroEvents.spawn_qa(career, 2, "qa-seed", qid)
		var ask_ok := SmaMicroEvents.ask_qa_question(career, String(qdef["bestQuestion"]))
		check(bool(ask_ok.get("ok", false)) and bool(ask_ok.get("sharp", false)),
			"%s sharp question detected" % qid)
		var ask_dup := SmaMicroEvents.ask_qa_question(career, String(qdef["bestQuestion"]))
		check(not bool(ask_dup.get("ok", false)), "%s blocks second question" % qid)
		var ans := SmaMicroEvents.answer_qa_call(career, wallet, String(qdef["correctCall"]), 2)
		check(bool(ans.get("ok", false)) and bool(ans.get("hit", false)), "%s correct call hits" % qid)
		approx(float(ans["payout"]), 280.0, 0.01, "%s sharp hit pays $280" % qid)
	eq((career["microEvents"]["qaSolved"] as Array).size(), 6, "all 6 Q&A cases marked solved")
	eq(int(career["microEvents"]["qaHits"]), 6, "qaHits == 6")

	# Generic question pays $200 on hit, hedge pays $85, miss pays $0
	var c_g := SmaCareer.create_state()
	var w_g := SmaWallet.create_state()
	w_g["cash"] = 500.0
	SmaMicroEvents.spawn_qa(c_g, 1, "g-seed", "qa_apla")
	var g_ask := SmaMicroEvents.ask_qa_question(c_g, "q_units")
	check(bool(g_ask["ok"]) and not bool(g_ask["sharp"]), "generic question flagged sharp=false")
	var g_hit := SmaMicroEvents.answer_qa_call(c_g, w_g, "rally", 1)
	approx(float(g_hit["payout"]), 200.0, 0.01, "generic hit pays $200")

	SmaMicroEvents.spawn_qa(c_g, 2, "g-seed", "qa_nvdo")
	var h_ans := SmaMicroEvents.answer_qa_call(c_g, w_g, "hedge", 2)
	approx(float(h_ans["payout"]), 85.0, 0.01, "hedge pays safe $85")

	SmaMicroEvents.spawn_qa(c_g, 3, "g-seed", "qa_jgch")
	var m_ans := SmaMicroEvents.answer_qa_call(c_g, w_g, "rally", 3)
	check(not bool(m_ans["hit"]) and is_equal_approx(float(m_ans["payout"]), 0.0), "miss pays $0")

	# All 4 Halt Call-Auctions & all 4 order choices
	var h_career := SmaCareer.create_state()
	var h_wallet := SmaWallet.create_state()
	h_wallet["cash"] = 2000.0
	SmaMicroEvents.spawn_halt(h_career, 4, "halt-seed", {"LLLY": 210.0}, "halt_fda")
	var h_view := SmaMicroEvents.halt_view(h_career, 4)
	eq(String(h_view["ticker"]), "LLLY", "halt_fda tracks LLLY")
	approx(float(h_view["refPrice"]), 210.0, 0.01, "halt refPrice uses passed quote")
	var r_agg := SmaMicroEvents.resolve_halt(h_career, h_wallet, "bid_aggressive", 4, "halt-seed", {"hot": ["healthcare"]})
	check(bool(r_agg["ok"]) and bool(r_agg["hit"]) and float(r_agg["netPnl"]) > 0.0, "halt_fda bid_aggressive profits on positive gap")

	SmaMicroEvents.spawn_halt(h_career, 5, "halt-seed", {"TSMX": 150.0}, "halt_buyout")
	var r_fade := SmaMicroEvents.resolve_halt(h_career, h_wallet, "fade_auction", 5, "halt-seed", {})
	check(bool(r_fade["ok"]) and float(r_fade["gapPct"]) < 0.0 and float(r_fade["netPnl"]) > 0.0,
		"halt_buyout fade_auction profits on rumor fade")

	SmaMicroEvents.spawn_halt(h_career, 6, "halt-seed", {"NVDO": 130.0}, "halt_sec")
	var r_lim := SmaMicroEvents.resolve_halt(h_career, h_wallet, "bid_limit", 6, "halt-seed", {})
	check(bool(r_lim["ok"]) and float(r_lim["netPnl"]) < 0.0, "halt_sec bid_limit takes halved loss on gap-down")

	SmaMicroEvents.spawn_halt(h_career, 7, "halt-seed", {"MSFY": 320.0}, "halt_guidance")
	var cash_pre_stand := float(h_wallet["cash"])
	var r_stand := SmaMicroEvents.resolve_halt(h_career, h_wallet, "stand_aside", 7, "halt-seed", {})
	check(bool(r_stand["ok"]) and is_equal_approx(float(r_stand["netPnl"]), 0.0), "stand_aside has zero P&L")
	approx(float(h_wallet["cash"]), cash_pre_stand, 0.001, "stand_aside leaves wallet untouched")

	# Insufficient wallet cash rejected for staked choices
	var poor_w := SmaWallet.create_state()
	poor_w["cash"] = 100.0
	SmaMicroEvents.spawn_halt(h_career, 8, "halt-seed", {}, "halt_fda")
	var r_poor := SmaMicroEvents.resolve_halt(h_career, poor_w, "bid_aggressive", 8, "halt-seed", {})
	check(not bool(r_poor["ok"]) and String(r_poor["error"]) == "wallet.insufficient",
		"bid_aggressive checks wallet stake")

	# advance_day spawns & expires halt cleanly
	var c_adv := SmaCareer.create_state()
	var a1 := SmaMicroEvents.advance_day(c_adv, 1, "adv-seed", {})
	check(not (a1["qaSpawned"] as Dictionary).is_empty(), "advance_day spawns first Q&A on day 1")
	var a4 := SmaMicroEvents.advance_day(c_adv, 4, "adv-seed", {"LLLY": 180.0})
	check(not (a4["haltSpawned"] as Dictionary).is_empty(), "advance_day spawns first halt on day 4")
	var a7 := SmaMicroEvents.advance_day(c_adv, 7, "adv-seed", {})
	check(String(a7["haltExpired"]) != "", "unanswered halt expires after HALT_WINDOW")

	# Validation & normalization
	check(SmaMicroEvents.is_valid(career["microEvents"]), "valid microEvents passes is_valid")
	check(not SmaMicroEvents.is_valid({"qaHits": -1}), "negative qaHits rejected")
	check(not SmaMicroEvents.is_valid({"activeQa": {"id": "bogus"}}), "unknown QA id rejected")
	check(not SmaMicroEvents.is_valid({"activeHalt": {"id": "bogus"}}), "unknown halt id rejected")
	var mnorm := SmaMicroEvents.normalize_state({"qaSolved": ["qa_apla", "qa_apla", "nope"]})
	eq((mnorm["qaSolved"] as Array).size(), 1, "normalize deduplicates and filters qaSolved")


func _test_halt_reopening() -> void:
	describe("Exchange-backed halt: frozen book, saved reopening and repriced portfolios")
	var exchange := SmaExchange.new("halt-roundtrip")
	var ticker := "LLLY"
	var order := {"ticker": ticker, "type": "market", "side": "buy", "qty": 10}
	check(exchange.submit_order(order)["ok"], "can open a position before the halt")
	var reference := float(exchange.quote(ticker)["last"])
	var mark := exchange.equity()
	exchange.schedule_trading_halt(ticker, 1, 1.125)
	check(exchange.is_trading_halted(ticker), "scheduled halt stops trading")
	eq(exchange.submit_order(order).get("error"), "order.halted", "market order rejected during halt")
	var restored := SmaExchange.from_dict(JSON.parse_string(JSON.stringify(exchange.to_dict())))
	check(restored != null, "halt is accepted by version 1 exchange persistence")
	if restored == null:
		return
	check(restored.is_trading_halted(ticker), "halt survives JSON load")
	for day in [1, 2]:
		restored.state["second"] = SmaExchange.SESSION_SECONDS - 1
		restored.advance_second()
		if day == 1:
			check(restored.is_trading_halted(ticker), "halt includes the expiry session")
			approx(float(restored.quote(ticker)["last"]), reference, 0.005, "halted price remains frozen")
	var target := SmaFormat.round_to(reference * 1.125, 2)
	var quote := restored.quote(ticker)
	check(not restored.is_trading_halted(ticker), "ignored auction automatically reopens")
	eq(restored.state["companies"][ticker]["haltedUntilDay"], null, "expiry clears the lock")
	for field in ["last", "open", "fairValue"]:
		approx(float(quote[field]), target, 0.005, "reopening quote " + field)
	approx(float(restored.get_candles(ticker, "1D")[-1]["c"]), target, 0.005, "daily candle reflects reopening")
	approx(restored.equity() - mark, 10.0 * (target - reference), 0.02, "held shares accrue the reopening gap")
	var reopens := restored.news_today().filter(func(item: Dictionary): return item["template"] == "haltReopen")
	eq(reopens.size(), 1, "expiry publishes exactly one reopening")
	check(not restored.settle_expired_halts(), "expiry processing is idempotent")
	var manual := SmaExchange.new("halt-intraday")
	manual.schedule_trading_halt(ticker, 1, 1.05)
	manual.state["second"] = 600
	var auction := manual.reopen_trading(ticker, 1.05)
	approx(float(manual.quote(ticker)["open"]), float(auction["offer"]), 0.005,
		"first auction print supplies the open when a halt lasted from the opening bell")


func _test_live_earnings() -> void:
	describe("Actual earnings report supplies the question, clue and scored direction")
	var exchange := SmaExchange.new("qa-real")
	var day := SmaFundamentals.report_day_for("NVDO", 0)
	exchange.state["dayIndex"] = day
	var reports := SmaEarnings.maybe_emit(exchange.state, day)
	var nvdo := reports.filter(func(item: Dictionary): return item["ticker"] == "NVDO")
	check(not nvdo.is_empty(), "NVDO actual filing published on its report date")
	if nvdo.is_empty():
		return
	var report: Dictionary = nvdo[0]
	var career := SmaCareer.create_state()
	SmaMicroEvents.spawn_qa(career, day - 2, "qa-real", "qa_nvdo")
	SmaMicroEvents.advance_day(career, day, "qa-real", {}, nvdo, true)
	var view := SmaMicroEvents.qa_view(career)
	eq(view.get("ticker"), report["ticker"], "live filing replaces untouched practice case")
	eq(view.get("epsSurprise"), report["surprisePct"], "EPS surprise equals exchange news")
	var snapshot: Dictionary = view.get("report", {})
	for field in SmaMicroEvents.REPORT_FIELDS + ["guidance", "reactionReason"]:
		eq(snapshot.get(field), report[field], "live report preserves " + field)
	var question := SmaMicroEvents._live_question(report)
	check(SmaMicroEvents.ask_qa_question(career, question).get("sharp", false), "the actual driver yields the sharp clue")
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(career["microEvents"]))
	check(SmaMicroEvents.is_valid(parsed), "version 1 validator accepts dynamic report")
	career["microEvents"] = SmaMicroEvents.normalize_state(parsed)
	var loaded := SmaMicroEvents.qa_view(career)
	eq(loaded.get("askedQuestion"), question, "question persists at stage two")
	check(loaded.get("gotSharpClue", false), "sharp clue persists after normalization")
	var impact := float(report["impact"])
	var call := "hedge" if is_zero_approx(impact) else ("rally" if impact > 0.0 else "drop")
	check(SmaMicroEvents.answer_qa_call(career, SmaWallet.create_state(), call, day)["hit"],
		"call is scored against the real filing impact")
	parsed["activeQa"]["report"]["impact"] = "invalid"
	check(not SmaMicroEvents.is_valid(parsed), "validator rejects malformed dynamic fields")


func _test_unified_market_events() -> void:
	describe("Modern 30-session calendar retains catalysts and removes legacy duplicates")
	var exchange := SmaExchange.new("wp3-calendar")
	var career := SmaCareer.create_state()
	var academy := SmaAcademy.create_state()
	var wallet := SmaWallet.create_state()
	exchange.state["openingPreview"] = true
	var found_ipo := false
	var found_catalyst := false
	for day in range(1, 31):
		exchange.state["second"] = SmaExchange.SESSION_SECONDS - 1
		exchange.advance_second()
		SmaMarketEvents.tick_active_catalysts(exchange.state, academy)
		var event := SmaMarketEvents.active_event(exchange.state, academy)
		check(event.get("kind") not in ["ipo", "earnings_call"], "no duplicate legacy desks on day %d" % day)
		found_catalyst = found_catalyst or SmaMarketCatalysts.is_live_kind(String(event.get("kind", "")))
		var ipo := SmaIpoDesk.advance_day(career, wallet, day, "wp3-calendar", 3.5, {}, {}, 0, exchange.state)
		found_ipo = found_ipo or not (ipo["spawned"] as Dictionary).is_empty()
	check(found_ipo and found_catalyst, "IPO desk and live market catalysts continue running")
	exchange.state["openingPreview"] = false
	exchange.state["dayIndex"] = 1
	eq(SmaMarketEvents.active_event(exchange.state, academy).get("kind"), "ipo", "legacy calendar still resolves original template")


func _test_ipo_sector_market() -> void:
	describe("IPO debut and the next five sessions reflect actual sector marks")
	var strong := _make_exchange_state()
	var weak := _make_exchange_state()
	strong["second"] = 1
	weak["second"] = 1
	for stock: Dictionary in strong["companies"].values():
		if stock["company"]["sector"] == "technology":
			stock["last"] = float(stock["prevClose"]) * 1.035
	for stock: Dictionary in weak["companies"].values():
		if stock["company"]["sector"] == "technology":
			stock["last"] = float(stock["prevClose"]) * 0.965
	var strong_market := SmaIpoDesk.sector_snapshot(strong, "technology")
	approx(float(strong_market["dayPct"]), 3.5, 0.001, "daily equal-weight peer return")
	var rolled := {"second": 0, "companies": {"NVDO": {
		"company": {"sector": "technology"}, "last": 126.0, "prevClose": 120.0,
		"series": {"daily": [{"c": 100.0}, {"c": 120.0}]},
	}}}
	approx(float(SmaIpoDesk.sector_snapshot(rolled, "technology", false)["dayPct"]),
		26.0, 0.001, "rollover includes the finished session and opening gap")
	check(strong_market["medianPe"] != null and strong_market["fiveDayPct"] != null, "roadshow has peer P/E and five-session return")
	var paths: Array[Array] = []
	for market in [strong, weak]:
		var career := SmaCareer.create_state()
		var wallet := SmaWallet.create_state()
		wallet["cash"] = 6000.0
		var offer := SmaIpoDesk.spawn_offering(career, 2, "sector-ipo", 3.5, {}, "CLDA")
		SmaIpoDesk.subscribe(career, wallet, "retail", 2, 1, {})
		var debut := int(offer["debutDay"])
		var listing := SmaIpoDesk.advance_day(career, wallet, debut, "sector-ipo", 3.5, {}, {}, 0, market)
		var debut_price := float(listing["listed"]["debutPrice"])
		var relative_prices := [debut_price]
		for day in range(debut + 1, debut + SmaIpoDesk.MAX_HOLD_DAYS):
			SmaIpoDesk.advance_day(career, wallet, day, "sector-ipo", 3.5, {}, {}, 0, market)
			relative_prices.append(float(career["ipo"]["active"]["currentPrice"]) / debut_price)
		paths.append(relative_prices)
	for index in paths[0].size():
		check(paths[0][index] > paths[1][index], "strong sector boosts IPO price on session %d" % index)


func _test_audio_and_ui_purity() -> void:
	describe("Audio SFX catalog & core UI-free invariants for Packs 1+2+3")
	for skey in ["ipo_bell", "duel_gong", "auction_chime"]:
		check(AudioScript.SFX_KEYS.has(skey), "SFX_KEYS contains %s" % skey)
	eq(AudioScript.SFX_KEYS.size(), 46, "38 effects and 8 dialogue voices")

	var forbidden := ["Control", "PanelContainer", "TextureRect", "SmaKit", "SmaUiTheme", "I18n.t("]
	for path in ["res://core/ipo_desk.gd", "res://core/duels.gd", "res://core/micro_events.gd"]:
		var txt := FileAccess.get_file_as_string(path)
		check(txt.length() > 100, "%s readable" % path)
		for tok in forbidden:
			check(not txt.contains(tok), "%s stays free of UI token '%s'" % [path, tok])
