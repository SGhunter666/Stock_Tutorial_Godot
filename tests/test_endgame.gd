extends "res://tests/test_base.gd"

const AudioScript := preload("res://app/audio.gd")


func _make_fund(created_day: int = 25, trust: float = 88.0) -> Dictionary:
	var f := SmaFund.create_state()
	f["status"] = "active"
	f["name"] = "Farview Flagship"
	f["createdDay"] = created_day
	f["lastAwardDay"] = created_day
	f["initialAum"] = 1000000.0
	f["units"] = 1000000.0
	f["account"] = {"cash": 1000000.0, "positions": {}, "trades": [], "dividends": [], "equityHistory": []}
	f["clients"] = [
		{"id": "c1", "name": "Northwind Pension", "typeKey": "fund.clientType.pension",
			"risk": "low", "principal": 1000000.0, "units": 1000000.0, "trust": trust,
			"joinedDay": created_day, "request": null},
	]
	return f


func run() -> void:
	describe("fund-seasonal-and-annual-awards")
	var fund := _make_fund(25, 88.0)
	var wallet := SmaWallet.create_state(5)
	var peers := [
		{"id": "p1", "totalReturn": 4.0},
		{"id": "p2", "totalReturn": 6.5},
		{"id": "p3", "totalReturn": 2.0},
		{"id": "p4", "totalReturn": 8.0},
		{"id": "p5", "totalReturn": 1.0},
	]
	eq(SmaEndgame.days_until_next_award(fund, 25), 60, "60 sessions until first season award")
	check(SmaEndgame.evaluate_season_award(fund, wallet,
		{"nav": 1100000.0, "totalReturn": 10.0, "drawdown": 3.0}, peers, 84).is_empty(),
		"award does not fire before AWARD_INTERVAL")
	var w_before := float(wallet["cash"])
	var s1 := SmaEndgame.evaluate_season_award(fund, wallet,
		{"nav": 1100000.0, "totalReturn": 10.0, "drawdown": 3.0}, peers, 85)
	eq(int(s1["season"]), 1, "first award is season 1")
	eq(int(s1["rank"]), 1, "10% return beats all 5 peers for #1")
	check((s1["badges"] as Array).has("gold_podium"), "rank #1 wins gold_podium")
	check((s1["badges"] as Array).has("iron_shield"), "low drawdown + 0 risk breaches wins iron_shield")
	check((s1["badges"] as Array).has("lp_choice"), "88 avg trust wins lp_choice")
	eq(int(s1["trophyCount"]), 3, "earned 3 trophies in sweep")
	approx(float(s1["walletPrize"]), 6100.0, 0.01, "sweep pays 3500 + 1400 + 1200 = $6,100")
	approx(float(wallet["cash"]) - w_before, 6100.0, 0.01, "wallet credited with exact award prize")
	eq(fund["candidates"].size(), 1, "lp_choice attracts Crown Laurel Endowment candidate")
	check(SmaEndgame.has_award_badge(fund, "gold_podium"), "has_award_badge detects gold_podium")

	# Season 2: fallback scorecard when behind peers, high DD, low trust
	fund["clients"][0]["trust"] = 60.0
	var s2 := SmaEndgame.evaluate_season_award(fund, wallet,
		{"nav": 960000.0, "totalReturn": -4.0, "drawdown": 12.0}, peers, 145)
	eq(int(s2["rank"]), 6, "-4% return places #6 of 6")
	eq(int(s2["trophyCount"]), 0, "season_review yields 0 trophies")
	approx(float(s2["walletPrize"]), 400.0, 0.01, "season_review pays $400 stipend")

	# Season 3 + Season 4 Annual Gala (1.5x prize)
	SmaEndgame.evaluate_season_award(fund, wallet,
		{"nav": 1070000.0, "totalReturn": 7.0, "drawdown": 10.0}, peers, 205)
	var s4 := SmaEndgame.evaluate_season_award(fund, wallet,
		{"nav": 1070000.0, "totalReturn": 7.0, "drawdown": 10.0}, peers, 265)
	check(bool(s4["annual"]), "every 4th season is an Annual Gala")
	check((s4["badges"] as Array).has("silver_podium"), "rank #2 earns silver_podium")
	approx(float(s4["walletPrize"]), 2700.0, 0.01, "annual gala multiplies silver_podium $1,800 by 1.5x")
	eq(SmaEndgame.total_fund_trophies(fund), 5, "total_fund_trophies sums across all seasons")

	check(SmaEndgame.is_valid_awards(null), "null legacy awards valid")
	check(SmaEndgame.is_valid_awards([]), "empty awards valid")
	check(not SmaEndgame.is_valid_awards([{"badges": ["fake_award"]}]), "unknown award badge rejected")

	describe("multi-ending-priority-and-codex")
	eq(SmaEndgame.ENDINGS.size(), 7, "seven distinct career endings defined")
	eq(String(SmaEndgame.evaluate_ending({
		"careerRank": 6, "fundActive": true, "hasGoldPodium": true,
		"maxDrawdownPct": 9.0, "prestigeCount": 2, "blackFridayDone": true, "netReturnPct": 18.0,
	})["id"]), "legend_titan", "Titan of Farview takes highest priority")
	eq(String(SmaEndgame.evaluate_ending({
		"careerRank": 5, "fundActive": true, "blackFridayDone": true,
		"maxDrawdownPct": 4.2, "mandatesDone": 2, "netReturnPct": 6.0,
	})["id"]), "iron_guardian", "Iron Risk Guardian resolves for disciplined Black Friday clear")
	eq(String(SmaEndgame.evaluate_ending({
		"careerRank": 4, "hasQuantCluster": true, "netReturnPct": 3.0, "maxDrawdownPct": 12.0,
	})["id"]), "quant_architect", "Quant Architect resolves for automated quant build")
	eq(String(SmaEndgame.evaluate_ending({
		"careerRank": 5, "fundActive": true, "netReturnPct": 2.0, "maxDrawdownPct": 12.0,
	})["id"]), "boutique_master", "Boutique Partner resolves for profitable active fund")
	eq(String(SmaEndgame.evaluate_ending({
		"careerRank": 2, "mandatesDone": 1, "netReturnPct": -2.0, "day": 15,
	})["id"]), "crisis_survivor", "Crisis Survivor resolves after first mandate or Day 30")
	eq(String(SmaEndgame.evaluate_ending({
		"careerRank": 1, "day": 2, "netReturnPct": 0.0,
	})["id"]), "steady_apprentice", "Rising Desk Trader is fallback baseline ending")
	check(not SmaEndgame.can_archive_career({"day": 3, "mandatesDone": 0, "blackFridayDone": false, "fundActive": false}),
		"cannot archive brand-new Day 04 run")
	check(SmaEndgame.can_archive_career({"day": 10}), "can archive at MIN_ARCHIVE_DAY")

	describe("new-game-plus-legacy-and-challenge-seeds")
	var crisis := {"blackFridayDone":true,"careerRank":6,"avgTrust":85,"fundActive":true,"prestigeCount":3,"hasGoldPodium":true,"clientTrustFlag":"high","linLanTruthUnlocked":true}
	eq(SmaEndgame.evaluate_ending(crisis).id,"iron_guardian","guardian before titan")
	check(SmaEndgame.evaluate_ending(crisis).trueSeal,"truth seal")
	crisis.crisisChoiceFlag="attack"
	eq(SmaEndgame.evaluate_ending(crisis).id,"legend_titan","attack alone excludes guardian")
	for reason in ["leverage","drawdown","unpaidRedemption"]:
		crisis.fundCloseReason=reason
		eq(SmaEndgame.evaluate_ending(crisis).id,"leverage_echo","default "+reason)
	eq(SmaEndgame.evaluate_ending({"clientTrustFlag":"low","crisisChoiceFlag":"attack"}).id,"leverage_echo","breach")
	eq(SmaEndgame.evaluate_ending({"careerRank":5}).id,"boutique_master","independent")
	eq(SmaEndgame.normalize_legacy({}).unlockedCutscenes,[],"legacy films optional")
	var legacy := SmaEndgame.create_legacy()
	approx(SmaEndgame.ng_plus_wallet_bonus(legacy), 0.0, 0.01, "first run receives $0 NG+ wallet bonus")
	var rec1 := SmaEndgame.record_run(legacy, {
		"playerName": "Hunter", "careerRank": 5, "fundActive": true, "blackFridayDone": true,
		"maxDrawdownPct": 5.0, "mandatesDone": 2, "netReturnPct": 11.4, "equity": 111400.0,
		"fundAum": 1200000.0, "trophies": 2, "day": 64, "date": "2026-04-06", "presetId": "standard",
	})
	eq(int(rec1["cycle"]), 1, "first archive advances cycle to 1")
	check(bool(rec1["newlyUnlocked"]), "first iron_guardian archive flagged newlyUnlocked")
	approx(SmaEndgame.ng_plus_wallet_bonus(legacy), 550.0, 0.01, "1 ending + 1 cycle grants $550 wallet bonus")
	var codex := SmaEndgame.evaluate_all_progress({"careerRank": 1, "day": 0}, legacy)
	var archived_iron := false
	for row in codex:
		if String(row["id"]) == "iron_guardian" and bool(row["archived"]):
			archived_iron = true
	check(archived_iron, "codex marks archived ending across fresh runs")

	# Cap test with all 6 endings unlocked
	legacy["unlockedEndings"] = SmaEndgame.ending_ids()
	legacy["cycle"] = 5
	approx(SmaEndgame.ng_plus_wallet_bonus(legacy), SmaEndgame.MAX_NG_WALLET_BONUS, 0.01,
		"NG+ wallet grant caps cleanly at $2,500")
	var bad_norm := SmaEndgame.normalize_legacy({"cycle": -2, "unlockedEndings": ["bogus", "legend_titan"],
		"hallOfFame": [{"endingId": "bad", "presetId": "bad_preset"}]})
	eq(int(bad_norm["cycle"]), 0, "negative legacy cycle clamped to 0")
	eq((bad_norm["unlockedEndings"] as Array).size(), 1, "invalid ending ID stripped on normalize")
	eq(String(bad_norm["hallOfFame"][0]["presetId"]), "standard", "invalid preset falls back to standard")

	# Verify deterministic challenge macro seeds
	var crisis_macro := SmaMacro.snapshot(0, "farview-crisis-1")
	eq(String(crisis_macro["regime"]), "slowdown", "crisis_gauntlet seed opens in macro slowdown")
	var rates_macro := SmaMacro.snapshot(0, "farview-rates-99")
	check(float(rates_macro["policyRate"]) >= 3.5 and float(rates_macro["inflation"]) >= 3.0,
		"high_rates seed opens at peak policy rate and elevated inflation")

	# Verify new endgame procedural audio keys
	check(AudioScript.SFX_KEYS.has("award_fanfare"), "SFX catalog includes award_fanfare")
	check(AudioScript.SFX_KEYS.has("ending_seal"), "SFX catalog includes ending_seal")
