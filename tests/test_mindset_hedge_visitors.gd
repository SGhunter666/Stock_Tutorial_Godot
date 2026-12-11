extends "res://tests/test_base.gd"

const AudioScript := preload("res://app/audio.gd")


func run() -> void:
	_test_mindset()
	_test_fund_short_and_hedge_ops()
	_test_visitors_and_desk_cat()
	_test_audio_and_core_purity()


func _test_mindset() -> void:
	var st := SmaMindset.create_state()
	eq(String(st["state"]), "calm", "mindset starts in calm state")
	eq(SmaMindset.xp_bonus_pct(st), 0, "calm grants 0% XP bonus")
	check(SmaMindset.is_valid(st), "initial mindset passes is_valid")
	var resting := SmaMindset.create_state()
	resting["composure"] = 100.0
	eq(SmaMindset.apply_action(resting, "breath", 1)["xp"], 0, "fully composed recovery cannot farm XP")
	var tilted := {"state": "tilted", "composure": 28.0, "intensity": 48.0}
	check(SmaMindset.needs_confirmation(tilted, 15.0) and not SmaMindset.needs_confirmation(tilted, 14.99),
		"tilted large exposure requires confirmation at 15 percent")
	SmaMindset.record_fill(tilted, {"side": "sell", "realized": -25.0}, 100000.0, 5000.0, 2)
	eq(SmaMindset.discipline_points(SmaMindset.normalize_state(tilted), 0, 2), 3,
		"cutting exposure on tilt earns persistent discipline credit")

	# 2 disciplined winning closes bring trader into focused flow (composure >= 68, intensity 38..72)
	SmaMindset.record_fill(st, {"side": "sell", "realized": 420.0}, 100000.0, 12000.0, 1)
	SmaMindset.record_fill(st, {"side": "sell", "realized": 380.0}, 100400.0, 10000.0, 1)
	eq(int(st["winStreak"]), 2, "two winning fills increment winStreak")
	eq(String(st["state"]), "focused", "two winning fills trigger focused flow")
	eq(SmaMindset.xp_bonus_pct(st), SmaMindset.FOCUSED_XP_BONUS_PCT, "focused grants +12% XP bonus")
	var flow_adv := SmaMindset.order_advisory(st, 10.0)
	check(not bool(flow_adv["warn"]) and String(flow_adv["tone"]) == "good", "focused gives positive advisory")

	# Extended hot streak pushes intensity > 72 -> euphoric
	SmaMindset.record_fill(st, {"side": "sell", "realized": 900.0}, 101000.0, 10000.0, 1)
	SmaMindset.record_fill(st, {"side": "sell", "realized": 1200.0}, 102000.0, 10000.0, 1)
	eq(String(st["state"]), "euphoric", "four consecutive wins push intensity into euphoric state")
	var euph_adv := SmaMindset.order_advisory(st, 25.0)
	check(bool(euph_adv["warn"]) and String(euph_adv["key"]) == "mindset.warn.euphoricSize",
		"euphoric warns on >=20% equity orders")

	# Heavy losing streak + overtrading drives composure < 36 -> tilted
	for _i in 4:
		SmaMindset.record_fill(st, {"side": "sell", "realized": -850.0}, 95000.0, 42000.0, 2)
	eq(String(st["state"]), "tilted", "repeated heavy losses push trader into tilted state")
	eq(int(st["winStreak"]), 0, "loss resets winStreak")
	check(int(st["lossStreak"]) >= 4, "lossStreak tracks consecutive losses")
	var tilt_adv := SmaMindset.order_advisory(st, 15.0)
	check(bool(tilt_adv["warn"]) and String(tilt_adv["tone"]) == "danger",
		"tilted triggers danger advisory on >=12% order")

	# Desk recovery actions with cooldown enforcement and espresso bonus
	var before_comp := float(st["composure"])
	var bres := SmaMindset.apply_action(st, "breath", 2, true)
	check(bool(bres.get("ok", false)), "breath recovery succeeds")
	check(float(st["composure"]) > before_comp + 16.0, "espresso boosts breath composure gain to +18")
	var bdup := SmaMindset.apply_action(st, "breath", 2, true)
	check(not bool(bdup.get("ok", false)) and String(bdup.get("error", "")) == "mindset.errorCooldown",
		"breath enforces 1-day cooldown")
	var wres := SmaMindset.apply_action(st, "walk", 2, false)
	check(bool(wres.get("ok", false)), "terrace walk succeeds")
	eq(int(st["lossStreak"]), 0, "terrace walk clears lossStreak sting")
	check(String(st["state"]) in ["calm", "focused"], "breath + walk recovers trader from tilted state")
	check(int(st["tiltRecoveries"]) >= 1, "tiltRecoveries counter increments")
	var jres := SmaMindset.apply_action(st, "journal", 2, false)
	check(bool(jres.get("ok", false)), "journal reset succeeds")
	eq(SmaMindset.cooldown_remaining(st, "journal", 3), 1, "journal has 1 day left after 1 elapsed day")

	# Overnight advance resets dayTrades and softens intensity
	st["dayTrades"] = 7
	SmaMindset.advance_day(st, 3, -4.2, 10.0)
	eq(int(st["dayTrades"]), 0, "advance_day resets intraday trade count")
	check(SmaMindset.is_valid(st), "mutated mindset stays valid")
	var norm := SmaMindset.normalize_state(st)
	eq(String(norm["state"]), String(st["state"]), "normalize_state preserves classified state")
	check(not SmaMindset.is_valid({"composure": 140.0}), "is_valid rejects out-of-range composure")
	check(not SmaMindset.is_valid({"state": "panicked"}), "is_valid rejects unknown state name")


func _test_fund_short_and_hedge_ops() -> void:
	var catalog := SmaCompanyCatalog.load_companies()
	var quotes := {
		"APLA": {"last": 100.0, "bid": 100.0, "ask": 100.0},
		"GOGL": {"last": 100.0, "bid": 100.0, "ask": 100.0},
		"NVDO": {"last": 200.0, "bid": 200.0, "ask": 200.0},
		"INTL": {"last": 50.0, "bid": 50.0, "ask": 50.0},
		"LLLY": {"last": 250.0, "bid": 250.0, "ask": 250.0},
		"PFZR": {"last": 25.0, "bid": 25.0, "ask": 25.0},
		"MKT": {"last": 100.0, "bid": 100.0, "ask": 100.0},
	}
	var setup_res := SmaFund.setup("Farview L/S", "quant", "balanced", 1000000.0,
		0.02, 0.20, "mkt", 0.0, true, "none", 10, "hedge-test", 100.0)
	check(bool(setup_res.get("ok", false)), "balanced leveraged fund setups cleanly")
	var fund: Dictionary = setup_res["fund"]

	# Short accounting test: short 500 GOGL @ $100
	var sres := SmaFund.short_sell(fund, quotes, "GOGL", 500, 10)
	check(bool(sres.get("ok", false)), "fund short_sell executes cleanly")
	eq(int(fund["account"]["positions"]["GOGL"]["qty"]), -500, "short position stored as negative qty")
	var block_buy := SmaFund.buy(fund, quotes, "GOGL", 10, 10)
	eq(String(block_buy.get("error", "")), "fund.errorCoverFirst", "cannot mix long buy on active short")

	# Price falls $100 -> $90 => +$5,000 profit minus fee
	quotes["GOGL"] = {"last": 90.0, "bid": 90.0, "ask": 90.0}
	var eq_after_drop := SmaFund.equity(fund["account"], quotes)
	check(eq_after_drop > 1004900.0 and eq_after_drop <= 1005000.0, "short position gains when price falls")
	var cres := SmaFund.cover(fund, quotes, "GOGL", 500, 11)
	check(bool(cres.get("ok", false)), "fund cover closes short cleanly")
	check(float(cres.get("realized", 0.0)) > 4950.0, "cover realizes short profit")
	check(not fund["account"]["positions"].has("GOGL"), "full cover removes position key")

	# Buy long $200k APLA + $200k NVDO, then test Beta exposure & One-Click Beta Hedge
	check(bool(SmaFund.buy(fund, quotes, "APLA", 2000, 12).get("ok", false)), "buy 2000 APLA")
	check(bool(SmaFund.buy(fund, quotes, "NVDO", 1000, 12).get("ok", false)), "buy 1000 NVDO")
	var block_short := SmaFund.short_sell(fund, quotes, "APLA", 10, 12)
	eq(String(block_short.get("error", "")), "fund.errorSellLongFirst", "cannot short on active long")

	var exp_before := SmaHedgeOps.exposure_summary(fund, quotes, catalog)
	check(float(exp_before["portfolioBeta"]) > 0.4, "long book creates positive portfolio Beta")
	eq(String(exp_before["hedgeAction"]), "short", "Beta hedge recommends shorting MKT")
	var hres := SmaHedgeOps.execute_beta_hedge(fund, quotes, catalog, 12)
	check(bool(hres.get("ok", false)), "one-click Beta-neutral hedge executes")
	check(absf(float(hres["betaAfter"])) < 0.05, "portfolio Beta reduced near 0.0")
	check(int(fund["account"]["positions"]["MKT"]["qty"]) < 0, "MKT short position opened")

	# Atomic pair trade test: fresh fund
	var f2: Dictionary = SmaFund.setup("Pair Test", "marketNeutral", "balanced", 1000000.0,
		0.02, 0.20, "mkt", 0.0, true, "none", 1, "pair-seed", 100.0)["fund"]
	var ideas := SmaHedgeOps.suggested_pairs(quotes, catalog, SmaMarketThemes.WAVES[0])
	check(ideas.size() >= 2, "suggested_pairs returns wave + curated pairs")
	var pres := SmaHedgeOps.execute_pair(f2, quotes, "NVDO", "INTL", 50000.0, 2)
	check(bool(pres.get("ok", false)), "atomic pair trade executes both legs")
	eq(int(f2["account"]["positions"]["NVDO"]["qty"]), 250, "long leg qty matches notional")
	eq(int(f2["account"]["positions"]["INTL"]["qty"]), -1000, "short leg qty matches notional")
	eq(int(f2["hedgeOps"]["pairsExecuted"]), 1, "pairsExecuted increments")

	# Rollback test when short leg fails (INTL already fine, try APLA/APLA and excessive notional)
	var same_res := SmaHedgeOps.execute_pair(f2, quotes, "APLA", "APLA", 25000.0, 2)
	eq(String(same_res.get("error", "")), "hedge.errorSameTicker", "rejects identical long/short tickers")
	var snap_cash := float(f2["account"]["cash"])
	var fail_res := SmaHedgeOps.execute_pair(f2, quotes, "LLLY", "NVDO", 50000.0, 2)
	check(not bool(fail_res.get("ok", false)), "short leg conflict on existing long fails pair")
	check(not f2["account"]["positions"].has("LLLY"), "failed short leg rolls back long leg atomically")
	approx(float(f2["account"]["cash"]), snap_cash, 0.01, "failed pair preserves exact cash balance")

	# Special situations: spawn, synergy discount & resolve all 4 event types
	eq(SmaHedgeOps.SPECIAL_EVENTS.size(), 4, "four hedge special situations registered")
	var off_syn := SmaOffice.create_state()
	off_syn["owned"] = ["quant_cluster", "macro_globe", "private_vault"]
	var wallet := SmaWallet.create_state(5, 20)
	f2["companyCash"] = 20000.0
	for ev in SmaHedgeOps.SPECIAL_EVENTS:
		var eid := String(ev["id"])
		f2["hedgeOps"]["activeSpecial"] = {"id": eid, "ticker": "NVDO", "spawnDay": 20, "expiresDay": 24}
		var cid0 := String(ev["choices"][0]["id"])
		var full_cost := SmaHedgeOps.special_cost(eid, cid0, false)
		var syn_cost := SmaHedgeOps.special_cost(eid, cid0, true)
		check(syn_cost < full_cost, "prestige synergy discounts %s choice cost" % eid)
		var rres := SmaHedgeOps.resolve_special(f2, wallet, cid0, off_syn, 20)
		check(bool(rres.get("ok", false)), "special event %s resolves cleanly" % eid)
		check(float(rres.get("walletDelta", 0.0)) > 0.0, "special event %s credits wallet bonus" % eid)
	eq(int(f2["hedgeOps"]["resolvedSpecialCount"]), 4, "all 4 special situations counted")
	check(SmaHedgeOps.is_valid(f2["hedgeOps"]), "hedgeOps passes validation")
	check(SmaWallet.is_valid(wallet, 20), "wallet ledger stays valid after hedge_event credits")

	# Verify daily short borrow fee executes on SmaFund.advance_day only when short
	var ex := SmaExchange.new("borrow-test", 100000.0)
	var f_short: Dictionary = SmaFund.setup("Borrow Fund", "quant", "balanced", 1000000.0,
		0.02, 0.20, "mkt", 0.0, true, "none", 0, "borrow-test", 100.0)["fund"]
	var fq := {"APLA": ex.quote("APLA"), "MKT": ex.quote("MKT")}
	check(bool(SmaFund.short_sell(f_short, fq, "MKT", 1000, 0).get("ok", false)), "short 1000 MKT")
	var fees_before := float(f_short["account"]["fees"])
	SmaFund.advance_day(f_short, ex, 1)
	check(float(f_short["account"]["fees"]) > fees_before, "advance_day charges borrow fee on open short")


func _test_visitors_and_desk_cat() -> void:
	eq(SmaVisitors.VISITORS.size(), 6, "six floor visitor archetypes registered")
	var off := SmaOffice.create_state()
	var wallet := SmaWallet.create_state(4, 20)

	# Desk tabby cat daily pet & tuna treat
	var p1 := SmaVisitors.pet_cat(off, 2)
	check(bool(p1.get("ok", false)) and int(p1["mood"]) == 74, "first pet boosts cat mood +10")
	var p_dup := SmaVisitors.pet_cat(off, 2)
	check(not bool(p_dup.get("ok", false)), "cannot pet cat twice on same day")
	var cash_before := float(wallet["cash"])
	var t1 := SmaVisitors.treat_cat(off, wallet, 2)
	check(bool(t1.get("ok", false)) and int(t1["mood"]) == 94, "tuna treat boosts mood +20")
	approx(float(wallet["cash"]), cash_before - SmaVisitors.TREAT_COST, 0.01, "treat charges $30 from wallet")
	check(not bool(SmaVisitors.treat_cat(off, wallet, 2).get("ok", false)), "treat cooldown enforced same day")

	# Deterministic visitor spawning & expiration
	var off2 := SmaOffice.create_state()
	var spawned_any := false
	for d in range(1, 8):
		var ares := SmaVisitors.advance_day(off2, d, "vis-seed", "NVDO")
		if not (ares.get("spawned", {}) as Dictionary).is_empty():
			spawned_any = true
			break
	check(spawned_any, "visitor spawns deterministically within first week")
	var av := SmaVisitors.active_view(off2, 2)
	check(not av.is_empty(), "active_view returns visitor details")
	var exp_day := int(av["expiresDay"])
	var exp_res := SmaVisitors.advance_day(off2, exp_day + 1, "vis-seed", "NVDO")
	check(String(exp_res.get("expired", "")) != "", "unattended visitor expires after stay window")

	# Resolve every visitor archetype cleanly
	for vdef in SmaVisitors.VISITORS:
		var vid := String(vdef["id"])
		var ch0 := String(vdef["choices"][0]["id"])
		off["visitors"]["active"] = {"id": vid, "spawnDay": 10, "expiresDay": 11, "ticker": "NVDO"}
		var rres := SmaVisitors.resolve(off, wallet, ch0, 10, 4, true)
		check(bool(rres.get("ok", false)), "visitor %s choice %s resolves" % [vid, ch0])
		if vid == "barista":
			eq((rres["bondGains"] as Dictionary).size(), 5, "barista treat_floor boosts all 5 desk bonds")
		elif vid == "reporter":
			check(bool(rres["headline"]), "reporter interview triggers headline at Rank 4")
	eq(int(off["visitors"]["resolvedCount"]), 6, "all 6 visitors resolved")
	check(SmaVisitors.is_valid(off["visitors"]), "visitors state passes validation")
	check(SmaWallet.is_valid(wallet, 20), "wallet stays valid after visitor & pet_treat ledger entries")

	# Backward compatibility: SmaOffice.normalize_state preserves optional visitors, omits when absent
	var old_off := SmaOffice.normalize_state({"owned": ["espresso_bar"], "hidden": []})
	check(not old_off.has("visitors"), "legacy office saves remain clean without visitors key")
	var new_off := SmaOffice.normalize_state(off)
	check(new_off.has("visitors") and int(new_off["visitors"]["resolvedCount"]) == 6,
		"normalize_state preserves visitors sub-state")


func _test_audio_and_core_purity() -> void:
	for skey in ["mindset_calm", "hedge_exec", "visitor_knock", "cat_purr"]:
		check(AudioScript.SFX_KEYS.has(skey), "SFX catalog includes %s" % skey)
	for path in ["res://core/mindset.gd", "res://core/hedge_ops.gd", "res://core/visitors.gd"]:
		var text := FileAccess.get_file_as_string(path)
		check(not text.contains("extends Control") and not text.contains("extends Node") \
			and not text.contains("CanvasItem") and not text.contains("SmaKit"),
			"%s remains strictly UI-free" % path)
