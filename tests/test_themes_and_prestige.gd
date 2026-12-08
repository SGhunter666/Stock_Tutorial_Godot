extends "res://tests/test_base.gd"


func run() -> void:
	describe("market-theme-waves-determinism")
	var w0 := SmaMarketThemes.active(0, "academy-2026")
	var w0_repeat := SmaMarketThemes.active(0, "academy-2026")
	eq(w0["id"], w0_repeat["id"], "theme wave is deterministic for seed and day")
	eq(int(w0["daysLeft"]), SmaMarketThemes.DURATION, "first day has full duration left")
	eq(int(SmaMarketThemes.active(SmaMarketThemes.DURATION - 1, "academy-2026")["daysLeft"]),
		1, "last day of wave reports 1 session left")
	check(not SmaMarketThemes.did_rotate(0), "day 0 is not a rotation")
	check(SmaMarketThemes.did_rotate(SmaMarketThemes.DURATION), "boundary day triggers rotation")
	for seed_idx in 8:
		var prev_id := ""
		var test_seed := "academy-2026-%d" % seed_idx
		for cycle in 18:
			var cur := SmaMarketThemes.active(cycle * SmaMarketThemes.DURATION, test_seed)
			check(String(cur["id"]) != prev_id, "no back-to-back duplicate wave at %s cycle %d" % [test_seed, cycle])
			prev_id = String(cur["id"])
	var hot_sec := String(w0["hot"][0])
	var cold_sec := String(w0["cold"][0])
	check(SmaMarketThemes.sector_drift(0, "academy-2026", hot_sec) > 0.0, "hot sector receives positive drift")
	check(SmaMarketThemes.sector_drift(0, "academy-2026", cold_sec) < 0.0, "cold sector receives negative drift")

	var legacy_ex := SmaExchange.new("theme-isolation", 100000.0, 1.0)
	var desk_ex := SmaExchange.new("theme-isolation", 100000.0, 1.0)
	desk_ex.state["openingPreview"] = true
	desk_ex._refresh_session_drifts()
	var iso_wave := SmaMarketThemes.active(0, "theme-isolation")
	var found_diff := false
	for tk in legacy_ex.state["companies"]:
		var cs_l: Dictionary = legacy_ex.state["companies"][tk]
		if bool(cs_l.get("isEtf", false)):
			continue
		if (iso_wave["hot"] as Array).has(String(cs_l["company"].get("sector", ""))):
			var d_l := float(cs_l["sessionDrift"])
			var d_d := float(desk_ex.state["companies"][tk]["sessionDrift"])
			if absf(d_d - d_l) > 1e-7:
				found_diff = true
				break
	check(found_diff, "openingPreview enables theme sector drift while legacy seeds stay unchanged")

	describe("prestige-office-money-sinks")
	eq(SmaOffice.ITEMS.size(), 12, "8 core + 4 prestige office items registered")
	var total_shop := 0.0
	for item in SmaOffice.ITEMS:
		total_shop += SmaOffice.price(item)
	check(total_shop > 30000.0, "total office sink exceeds $30,000 for late-game wallet balance")
	eq(SmaOffice.price(SmaOffice.by_id("espresso_bar")), 360.0, "legacy espresso price preserved")
	eq(SmaOffice.price(SmaOffice.by_id("skyline_penthouse")), 12500.0, "penthouse explicit wallet price used")
	var office := SmaOffice.create_state()
	var wallet := SmaWallet.create_state(6)
	SmaWallet.credit(wallet, 30000.0, "bonus", 10)
	check(not SmaOffice.purchase_with_wallet(office, wallet, "skyline_penthouse", 5, 10)["ok"],
		"penthouse enforces Rank 6 gate")
	for pid in ["server_rack", "bloomberg_rig", "macro_globe", "private_vault", "quant_cluster", "skyline_penthouse"]:
		check(SmaOffice.purchase_with_wallet(office, wallet, pid, 6, 10)["ok"], "purchased " + pid)
	var perks := SmaOffice.active_perks(office)
	eq(int(perks["botSlots"]), 4, "quant cluster expands live bot slots to 4")
	eq(int(perks["executionImprovementPct"]), 15, "spread improvement capped at 15 percent")
	eq(int(perks["researchBonusPct"]), 15, "macro globe grants +15 percent research bonus")
	eq(int(perks["clientTrustBonus"]), 6, "private vault grants +6 client trust")
	eq(int(perks["redemptionGraceBonus"]), 1, "private vault grants +1 redemption grace day")
	eq(int(perks["privateAllocationBonusPct"]), 20, "penthouse grants +20 percent allocation bonus")
	check(bool(perks["hasPenthouse"]) and bool(perks["hasMacroGlobe"]), "prestige flags active")

	describe("six-client-mandate-roster")
	eq(SmaMandate.CLIENTS.size(), 6, "six named mandate clients available")
	eq(SmaMandate.roster_for_rank(2, ["wang"]).size(), 2, "Rank 2 unlocks sun_clinic and aurora")
	eq(SmaMandate.roster_for_rank(3, ["wang"]).size(), 4, "Rank 3 unlocks zhao_tech and he_family")
	eq(SmaMandate.roster_for_rank(4, ["wang"]).size(), 5, "Rank 4 unlocks all 5 post-Wang clients")
	eq(SmaMandate.roster_for_rank(4, ["wang", "aurora", "zhao_tech"]).size(), 3, "completed clients excluded")
	check(not SmaMandate.is_valid({"clientId": "unknown_client"}), "unknown client rejected by validator")
	check(not SmaMandate.is_valid({"clientId": "wang", "completedClients": ["bogus"]}),
		"invalid completedClients entry rejected")

	var zhao := SmaMandate.create_state()
	zhao["completedClients"] = ["wang"]
	check(SmaMandate.start(zhao, 15, 0.0, "zhao_tech")["ok"], "can sign Zhao Tech $160k mandate")
	approx(float(zhao["capital"]), 160000.0, 0.01, "Zhao Tech starts at $160,000")
	var q := {"APLA": {"last": 100.0, "ask": 100.0, "bid": 100.0}}
	check(SmaMandate.buy(zhao, q, "APLA", 700, 15)["ok"], "Zhao Tech allows up to 45% single position")
	q["APLA"]["last"] = 110.0
	var done := SmaMandate.apply_close(zhao, q, 27)
	eq(String(done["event"]), "completed", "Zhao Tech settles after 12 sessions")
	var expected_payout := SmaFormat.round_to(950.0 + (float(done["equity"]) - 160000.0) * 0.20, 2)
	approx(float(done["payout"]), expected_payout, 0.01, "Zhao Tech pays custom 20% performance fee")
	check(zhao["completedClients"].has("wang") and zhao["completedClients"].has("zhao_tech"),
		"completedClients accumulates completed clients")
	var norm := SmaMandate.normalize_state(zhao, 27)
	check(norm["completedClients"].has("zhao_tech"), "normalized state preserves completedClients")
