extends "res://tests/test_base.gd"

const AudioScript := preload("res://app/audio.gd")


func _make_companies() -> Dictionary:
	return {
		"APLA": {"last": 182.0, "open": 178.0, "prevClose": 179.0, "delisted": false, "isEtf": false,
			"company": {"sector": "technology", "div": 0.005}},
		"NVDO": {"last": 130.0, "open": 122.0, "prevClose": 124.0, "delisted": false, "isEtf": false,
			"company": {"sector": "technology", "div": 0.001}},
		"JNJX": {"last": 160.0, "open": 162.0, "prevClose": 163.0, "delisted": false, "isEtf": false,
			"company": {"sector": "healthcare", "div": 0.031}},
		"XOMN": {"last": 115.0, "open": 116.0, "prevClose": 117.0, "delisted": false, "isEtf": false,
			"company": {"sector": "energy", "div": 0.034}},
		"CSTK": {"last": 95.0, "open": 94.0, "prevClose": 94.0, "delisted": false, "isEtf": false,
			"company": {"sector": "consumer", "div": 0.022}},
	}


func run() -> void:
	describe("specialist-active-desk-skills")
	eq(SmaStaffSkills.SKILLS.size(), 7, "all 7 specialist roles define active skills")
	var fund := SmaFund.create_state()
	fund["status"] = "active"
	fund["createdDay"] = 20
	fund["companyCash"] = 5000.0
	fund["riskBreachDays"] = 2
	fund["account"] = {"cash": 800000.0, "positions": {"APLA": {"qty": 1000, "avgCost": 180.0}},
		"trades": [], "dividends": [], "equityHistory": []}
	fund["clients"] = [
		{"id": "c1", "name": "Northwind", "typeKey": "fund.clientType.pension",
			"risk": "low", "principal": 1000000.0, "units": 1000000.0, "trust": 70.0, "joinedDay": 20, "request": null},
	]
	var wallet := SmaWallet.create_state(5)
	var mandate := SmaMandate.create_state()
	var comps := _make_companies()
	var empty_team: Array = []
	check(not bool(SmaStaffSkills.activate(fund, wallet, mandate, empty_team, comps, "research", 25, "academy-2026")["ok"]),
		"cannot cast skill for unhired specialist")

	var full_team: Array = []
	for role in SmaFund.ROLES:
		full_team.append({"id": String(role["id"]), "role": String(role["id"]), "name": String(role["person"])})
	eq(SmaStaffSkills.ready_roles(fund, full_team, 25).size(), 7, "all 7 hired roles start ready")

	var r_res := SmaStaffSkills.activate(fund, wallet, mandate, full_team, comps, "research", 25, "academy-2026")
	check(bool(r_res["ok"]) and String(r_res["intel"]["ticker"]) != "", "research alpha_memo picks ticker")
	check(not SmaStaffSkills.is_ready(fund, "research", 25), "research enters cooldown immediately")
	eq(SmaStaffSkills.cooldown_remaining(fund, "research", 27), 3, "research reports 3 days remaining")
	check(SmaStaffSkills.is_ready(fund, "research", 30), "research ready again after 5 sessions")

	var w0 := float(wallet["cash"])
	var r_quant := SmaStaffSkills.activate(fund, wallet, mandate, full_team, comps, "quant", 25, "academy-2026")
	check(bool(r_quant["ok"]), "quant factor_scan activates")
	approx(float(wallet["cash"]), w0, 0.01, "quant scan supplies intel without a fixed cash payment")
	eq(String(r_quant["intel"]["momentumTicker"]), "NVDO", "quant flags NVDO as top momentum")

	var r_risk := SmaStaffSkills.activate(fund, wallet, mandate, full_team, comps, "risk", 25, "academy-2026")
	check(bool(r_risk["ok"]), "risk hedge_audit activates")
	eq(int(fund["riskBreachDays"]), 1, "risk skill trims 1 breach day")
	approx(float(fund["clients"][0]["trust"]), 73.0, 0.01, "risk skill lifts fund LP trust +3")

	var cc0 := float(fund["companyCash"])
	eq(SmaStaffSkills.ready_roles(fund, full_team, 25).size(), 0, "three actions exhaust the large team quota")
	var exhausted := SmaStaffSkills.activate(fund, wallet, mandate, full_team, comps, "trader", 25, "academy-2026")
	eq(exhausted.get("error"), "staff.skill.errorQuota", "cooldown-ready role still needs a shared action")
	var r_trader := SmaStaffSkills.activate(fund, wallet, mandate, full_team, comps, "trader", 30, "academy-2026")
	check(bool(r_trader["ok"]) and SmaStaffSkills.twap_active(fund, 32), "reset quota funds a 3-day TWAP window")
	check(not SmaStaffSkills.twap_active(fund, 33), "TWAP window expires on day + 3")
	approx(float(fund["companyCash"]), cc0, 0.01, "trader benefits execution without a fixed rebate")

	var r_macro := SmaStaffSkills.activate(fund, wallet, mandate, full_team, comps, "macro", 30, "academy-2026")
	var expected_next := SmaMarketThemes.active(36, "academy-2026")
	eq(String(r_macro["intel"]["nextWaveId"]), String(expected_next["id"]),
		"macro wave_forecast accurately predicts next 12-session theme wave")

	var r_ops := SmaStaffSkills.activate(fund, wallet, mandate, full_team, comps, "operations", 30, "academy-2026")
	check(bool(r_ops["ok"]) and float(r_ops["companyCashDelta"]) == 0.0, "operations earns a fee discount tied to trading")
	approx(SmaFund._trade_fee(fund, 34), 0.80, 0.01, "operations discount affects an actual stock commission")
	approx(SmaFund._trade_fee(fund, 35), 1.0, 0.01, "commission returns to baseline after the window")

	var r_comp := SmaStaffSkills.activate(fund, wallet, mandate, full_team, comps, "compliance", 35, "academy-2026")
	check(bool(r_comp["ok"]) and fund["candidates"].size() == 1, "compliance briefing attracts Trust LP candidate")
	check(SmaStaffSkills.is_valid(fund["staffSkills"]), "staffSkills passes validator")
	check(not SmaStaffSkills.is_valid({"totalUsed": -1}), "negative totalUsed rejected")
	var studio := SmaFund.create_state()
	var small_team := full_team.slice(0, 2)
	eq(SmaStaffSkills.action_quota(studio, small_team, 25)["capacity"], 1, "mini studio has one action")
	check(SmaStaffSkills.activate(studio, wallet, mandate, small_team, comps, "research", 25, "academy-2026")["ok"],
		"mini studio can spend its action")
	studio = SmaFund.normalize_state(JSON.parse_string(JSON.stringify(studio)), 25)
	eq(SmaStaffSkills.action_quota(studio, small_team, 25)["left"], 0, "studio quota persists when loading")
	eq(SmaStaffSkills.action_quota(studio, small_team, 25, true)["capacity"], 3, "upgraded office has three actions")

	describe("desk-character-bonds-and-side-stories")
	eq(SmaDeskBonds.CHARACTERS.size(), 7, "seven core trading floor bond characters registered")
	var bonds := SmaDeskBonds.create_state()
	eq(SmaDeskBonds.rank(bonds, "gu_yan"), 1, "bond starts at Lv.1")
	var t1 := SmaDeskBonds.talk(bonds, "gu_yan", 4)
	check(bool(t1["ok"]) and int(t1["points"]) == SmaDeskBonds.TALK_GAIN, "first desk talk grants +12 affinity")
	check(not bool(SmaDeskBonds.talk(bonds, "gu_yan", 5)["ok"]), "desk talk enforces 2-session cooldown")
	var t2 := SmaDeskBonds.talk(bonds, "gu_yan", 6)
	check(bool(t2["ok"]) and int(t2["points"]) == 24, "second desk talk succeeds after cooldown")
	check(SmaDeskBonds.can_launch_story(bonds, "gu_yan", {}), "24 affinity unlocks Gu Yan side story (min 20)")
	var done1 := SmaDeskBonds.mark_story_completed(bonds, "gu_comeback")
	check(bool(done1["ok"]) and bool(done1["firstTime"]), "first completion awards affinity")
	var done2 := SmaDeskBonds.mark_story_completed(bonds, "gu_comeback")
	check(not bool(done2["firstTime"]) and int(done2["gain"]) == 0, "replay does not double-award affinity")

	var previous := SmaDeskBonds.normalize_state({"points":{"gu_yan":30,"chen_xi":40,"lao_chen":9,"su_he":18,"lin_lan":66}})
	eq(previous.points.gu_yan,30,"preserve affinity")
	for cid in ["zhou_heng","wang"]:
		eq(previous.points[cid],0,"new role starts at zero")
		check(SmaDeskBonds.can_launch_story(previous,cid,{"sideQuests":{"sq_"+cid:{"status":"completed"}}}),"personal quest unlock")
	for example in [["lao_chen",{"hasTechOverweight":true,"pathFlag":"value"},0],["gu_yan",{"guMarginCalled":true},0],["su_he",{"mindsetState":"focused"},1],["chen_xi",{"liveBots":2},0],["wang",{"avgTrust":90},0],["lin_lan",{"chapter":4},3],["zhou_heng",{"crossAsset":true},1]]:
		eq(SmaDeskBonds.contextual_quote(example[0],example[1],0),"bond.live.%s.%d"%[example[0],example[2]],"context "+example[0])
	for lang in ["zh_CN","en"]:
		var keys:Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://locales/"+lang+".json"))
		for cid in SmaDeskBonds.character_ids():
			for n in (4 if cid=="lin_lan" else 3):
				check(keys.has("bond.live.%s.%d"%[cid,n]),"live quote "+cid)
	for cid in ["lao_chen","chen_xi","su_he","lin_lan","gu_yan"]:
		SmaDeskBonds.add_affinity(bonds, cid, 80)
	var bperks := SmaDeskBonds.active_perks(bonds)
	eq(int(bperks["xpBonusPct"]), 5, "Gu Yan Lv.3 grants +5% XP")
	eq(int(bperks["researchBonusPct"]), 10, "Chen Xi Lv.3 grants +10% research bonus")
	eq(int(bperks["clientTrustBonus"]), 6, "Lao Chen + Su He Lv.3 grant +6 client trust")
	eq(int(bperks["privateAllocationBonusPct"]), 8, "Lin Lan Lv.3 grants +8% private allocation")
	for cid in ["zhou_heng","wang"]:
		SmaDeskBonds.add_affinity(bonds,cid,90)
	eq(SmaDeskBonds.active_perks(bonds).researchBonusPct,15,"Zhou research bonus")
	eq(SmaDeskBonds.active_perks(bonds).clientTrustBonus,8,"Wang trust bonus")
	var bnorm := SmaDeskBonds.normalize_state({"points": {"gu_yan": 999}, "completedStories": ["bogus", "gu_comeback"]})
	eq(int(bnorm["points"]["gu_yan"]), 100, "affinity clamped to MAX_AFFINITY 100")
	eq((bnorm["completedStories"] as Array).size(), 1, "invalid completed story stripped")

	describe("rare-institutional-tender-mandates")
	eq(SmaMandate.CLIENTS.size(), 6, "base 6 named clients preserved")
	eq(SmaMandate.RARE_TENDERS.size(), 4, "four rule-constrained rare institutional tenders defined")
	var t_r3 := SmaMandate.active_tenders(0, "academy-2026", 3, [])
	eq(t_r3.size(), 2, "two rare tenders rotate active per 12-session wave")
	check(SmaMandate.is_rare_tender("tender_tech_wave"), "is_rare_tender identifies tenders")
	check(not SmaMandate.is_rare_tender("aurora"), "standard client not flagged rare")

	var quotes := {
		"APLA": {"last": 100.0, "ask": 100.0, "bid": 100.0},
		"XOMN": {"last": 100.0, "ask": 100.0, "bid": 100.0},
		"JNJX": {"last": 100.0, "ask": 100.0, "bid": 100.0},
	}
	# Tech-only rule enforcement
	var m_tech := SmaMandate.create_state()
	check(SmaMandate.start(m_tech, 15, 0.0, "tender_tech_wave")["ok"], "can sign tech-only tender")
	var bad_energy := SmaMandate.buy(m_tech, quotes, "XOMN", 10, 15, 0.0, {"sector": "energy", "div": 0.034})
	check(not bool(bad_energy["ok"]) and String(bad_energy["error"]) == "mandate.errorRuleSectorOnly",
		"tech-only tender blocks energy stock")
	check(bool(SmaMandate.buy(m_tech, quotes, "APLA", 10, 15, 0.0, {"sector": "technology", "div": 0.005})["ok"]),
		"tech-only tender allows technology stock")

	# Dividend >= 1.5% rule enforcement
	var m_div := SmaMandate.create_state()
	check(SmaMandate.start(m_div, 15, 0.0, "tender_dividend_shield")["ok"], "can sign dividend tender")
	var bad_div := SmaMandate.buy(m_div, quotes, "APLA", 10, 15, 0.0, {"sector": "technology", "div": 0.005})
	check(not bool(bad_div["ok"]) and String(bad_div["error"]) == "mandate.errorRuleMinDiv",
		"dividend tender blocks 0.5% yield stock")
	check(bool(SmaMandate.buy(m_div, quotes, "JNJX", 10, 15, 0.0, {"sector": "healthcare", "div": 0.031})["ok"]),
		"dividend tender allows 3.1% yield stock")

	# Zero-tech defensive exclusion
	var m_extech := SmaMandate.create_state()
	check(SmaMandate.start(m_extech, 15, 0.0, "tender_defensive_ex_tech")["ok"], "can sign ex-tech tender")
	var bad_tech := SmaMandate.buy(m_extech, quotes, "APLA", 10, 15, 0.0, {"sector": "technology", "div": 0.005})
	check(not bool(bad_tech["ok"]) and String(bad_tech["error"]) == "mandate.errorRuleSectorExclude",
		"ex-tech tender blocks technology stock")
	check(bool(SmaMandate.buy(m_extech, quotes, "XOMN", 10, 15, 0.0, {"sector": "energy", "div": 0.034})["ok"]),
		"ex-tech tender allows energy stock")

	# Audio keys
	check(AudioScript.SFX_KEYS.has("skill_cast"), "SFX catalog includes skill_cast")
	check(AudioScript.SFX_KEYS.has("bond_chime"), "SFX catalog includes bond_chime")
