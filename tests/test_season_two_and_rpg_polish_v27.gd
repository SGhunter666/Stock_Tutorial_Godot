extends "res://tests/test_base.gd"


func run() -> void:
	describe("Season 2 core state, progression, CGs & v2.7 font/locale gates")

	# 1. Both Season 2 PC-98 CGs exist, are exact 320x180 RGB8, <= 55 KiB.
	eq(SmaProtagonist.SEASON2_CGS.size(), 2, "two Season 2 CG plates registered")
	for spec in SmaProtagonist.SEASON2_CGS:
		var path := SmaProtagonist.season2_cg(String(spec.id))
		check(FileAccess.file_exists(path), "Season 2 CG file exists: " + path)
		var f := FileAccess.open(path, FileAccess.READ)
		check(f != null and f.get_length() <= 56320, "Season 2 CG <= 55 KiB: " + path)
		var tex := load(path) as Texture2D
		var img := tex.get_image() if tex != null else null
		check(img != null and img.get_width() == 320 and img.get_height() == 180,
			"Season 2 CG exact 320x180: " + path)

	# 2. Season 2 strictly inactive before Day 50 / before epilogue seen (zero Day 1-45 drift).
	var career := SmaCareer.create_state()
	var wallet := SmaWallet.create_state()
	var ex := SmaExchange.new("academy-2026", 100000.0)
	var pre_res := SmaSeasonTwo.advance_day(career, 45, 105000.0, ex.state, wallet, true)
	eq(pre_res.unlockedNow, false, "Season 2 does not unlock before Day 50")
	var no_epi := SmaSeasonTwo.advance_day(career, 52, 105000.0, ex.state, wallet, false)
	eq(no_epi.unlockedNow, false, "Season 2 requires epilogue seen")

	# 3. Day 50 unlocks Act I; starting and running 15 days settles cleanly with prize & rep.
	var d50 := SmaSeasonTwo.advance_day(career, 50, 105000.0, ex.state, wallet, true)
	eq(d50.unlockedNow, true, "Day 50 with epilogue unlocks Season 2")
	var start_res := SmaSeasonTwo.start_rival_duel(career, 50, 105000.0, ex.state)
	check(start_res.ok, "rival duel starts")
	var settled := false
	for step in range(1, SmaSeasonTwo.RIVAL_DUEL_DAYS + 1):
		var adv := SmaSeasonTwo.advance_day(career, 50 + step, 105000.0 + float(step) * 800.0, ex.state, wallet, true)
		if adv.rivalSettled:
			settled = true
	check(settled, "rival duel settles after 15 sessions")
	check(String(career.seasonTwo.rival.status) in ["won", "lost", "draw"], "rival duel reached terminal state")
	ge(float(wallet.cash), 2500.0, "duel prize credited to wallet")

	# 4. Act II Sovereign Endowment 3-Round Pitch injects $1.5M client into active fund.
	var d60 := SmaSeasonTwo.advance_day(career, 60, 118000.0, ex.state, wallet, true)
	eq(String(career.seasonTwo.pitch.status), "available", "Day 60 opens Sovereign Pitch")
	var fund_res := SmaFund.setup("Farview Alpha", "longOnly", "balanced", 500000.0,
		0.02, 0.2, "index", 0.0, false, "none", 50, "academy-2026", 100.0)
	check(fund_res.ok, "fixture fund created")
	var fund: Dictionary = fund_res.fund
	var cash_before := float(fund.account.cash)
	var clients_before: int = fund.clients.size()
	var r1 := SmaSeasonTwo.answer_pitch(career, "cash_tier", fund, wallet, 60)
	check(r1.ok and r1.correct and not r1.done, "pitch round 1 correct")
	var r2 := SmaSeasonTwo.answer_pitch(career, "high_water", fund, wallet, 60)
	check(r2.ok and r2.correct and not r2.done, "pitch round 2 correct")
	var r3 := SmaSeasonTwo.answer_pitch(career, "index_hedge", fund, wallet, 60)
	check(r3.ok and r3.correct and r3.done and r3.won, "pitch round 3 completes & wins mandate")
	eq(fund.clients.size(), clients_before + 1, "Sovereign Endowment added to fund clients")
	approx(float(fund.account.cash), cash_before + SmaSeasonTwo.SOVEREIGN_ALLOCATION, 0.01, "$1.5M sovereign cash wired")

	# 5. Act III Short-Seller Raid defense resolves cleanly and raises trust & reputation.
	SmaSeasonTwo.advance_day(career, 70, 120000.0, ex.state, wallet, true)
	eq(String(career.seasonTwo.attack.status), "available", "Day 70 opens Short-Seller Raid")
	var rep_before := int(career.reputation)
	var atk := SmaSeasonTwo.resolve_attack(career, "publish_audit", fund, wallet, 70, true)
	check(atk.ok and atk.outcome == "audit_cleared", "audit defense resolves raid")
	eq(int(career.reputation), rep_before + 30, "audit defense awards +30 rep")

	# 6. Save backward compatibility (SAVE_VERSION = 1) & Legacy Season 2 CG backfill.
	var old_career := SmaCareer.create_state()
	old_career.erase("seasonTwo")
	check(SmaCareer.is_valid(old_career), "v2.6 career without seasonTwo remains valid")
	var roundtrip := SmaSeasonTwo.normalize_state(JSON.parse_string(JSON.stringify(career.seasonTwo)))
	eq(String(roundtrip.pitch.status), "won", "seasonTwo survives JSON round-trip")
	eq(String(roundtrip.attack.outcome), "audit_cleared", "attack outcome survives JSON round-trip")
	var leg := SmaEndgame.normalize_legacy({}, {"s2_rival_fund_launch": true, "s2_apex_summit": true})
	eq(leg.unlockedSeason2Cgs, ["s2_rival_challenge", "s2_sovereign_summit"], "legacy backfills both Season 2 CGs")
	var leg_rt := SmaEndgame.normalize_legacy(JSON.parse_string(JSON.stringify(leg)))
	eq(leg_rt.unlockedSeason2Cgs, leg.unlockedSeason2Cgs, "Season 2 CG unlocks persist across save reload")

	# 7. All v2.7 locale keys parity + Fusion Pixel 10px/12px font glyph coverage.
	var zh: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://locales/zh_CN.json"))
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://locales/en.json"))
	eq(zh.size(), en.size(), "v2.7 locale key parity")
	for px in [10, 12]:
		var font := load("res://assets/fonts/fusion-pixel-%dpx-proportional-zh_hans.ttf" % px) as FontFile
		for key: String in zh:
			if key.begins_with("s2.") or key.begins_with("album.s2_") or key == "album.season2" \
					or key.begins_with("career.coach.") or key.begins_with("academy.coach.") or key == "academy.unitCleared" \
					or key.begins_with("portfolio.coach.") or key.begins_with("market.brief.") \
					or key.begins_with("fund.brief.") or key == "trade.riskRuler" or key.begins_with("trade.catalyst."):
				check(en.has(key), "en has key " + key)
				for c in String(zh[key]) + String(en[key]):
					var code: int = c.unicode_at(0)
					check(code < 65536 and code not in [0xfe0f, 0x26a0, 0x26a1] and font.has_char(code),
						"glyph ok %s '%s'" % [key, c])
