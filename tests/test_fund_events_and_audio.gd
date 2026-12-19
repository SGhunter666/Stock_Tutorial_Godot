extends "res://tests/test_base.gd"

const AudioScript := preload("res://app/audio.gd")


func _make_active_fund(day: int = 25, company_cash: float = 10000.0) -> Dictionary:
	var f := SmaFund.create_state()
	f["status"] = "active"
	f["name"] = "Farview Alpha"
	f["createdDay"] = day
	f["initialAum"] = 1000000.0
	f["units"] = 1000000.0
	f["account"] = {"cash": 1000000.0, "positions": {}, "trades": [], "dividends": [], "equityHistory": []}
	f["companyCash"] = company_cash
	f["clients"] = [
		{"id": "c1", "name": "Northwind Pension", "typeKey": "fund.clientType.pension",
			"risk": "low", "principal": 600000.0, "units": 600000.0, "trust": 70.0, "joinedDay": day, "request": null},
		{"id": "c2", "name": "Kestrel Family Office", "typeKey": "fund.clientType.familyOffice",
			"risk": "medium", "principal": 400000.0, "units": 400000.0, "trust": 72.0, "joinedDay": day, "request": null},
	]
	return f


func run() -> void:
	describe("fund-boardroom-events-schedule")
	eq(SmaFundEvents.EVENTS.size(), 6, "six executive boardroom events registered")
	for ev in SmaFundEvents.EVENTS:
		eq((ev["choices"] as Array).size(), 3, "event %s exposes 3 strategic choices" % String(ev["id"]))
	for seed_idx in 8:
		var prev := ""
		var s := "boardroom-seed-%d" % seed_idx
		for idx in 18:
			var picked := SmaFundEvents._pick_event_for_index(idx, s)
			var eid := String(picked["id"])
			check(eid != prev, "no back-to-back boardroom repeat for %s index %d" % [s, idx])
			prev = eid

	var fund := _make_active_fund(25, 10000.0)
	check(SmaFundEvents.advance_day(fund, 28, "academy-2026")["spawned"].is_empty(),
		"boardroom event waits until FIRST_EVENT_OFFSET sessions after creation")
	var spawned: Dictionary = SmaFundEvents.advance_day(fund, 29, "academy-2026")["spawned"]
	check(not spawned.is_empty(), "first boardroom event spawns on day createdDay + 4")
	var expired_early := String(SmaFundEvents.advance_day(fund, 33, "academy-2026")["expired"])
	eq(expired_early, "", "event remains active through expiresDay")
	var expired := String(SmaFundEvents.advance_day(fund, 34, "academy-2026")["expired"])
	eq(expired, String(spawned["id"]), "ignored event expires gracefully after WINDOW_DAYS")
	check(SmaFundEvents.active_event(fund).is_empty(), "expired event clears active slot")
	check(SmaFundEvents.advance_day(fund, 37, "academy-2026")["spawned"].is_empty(),
		"cooldown prevents spawning before COOLDOWN_DAYS")
	check(not SmaFundEvents.advance_day(fund, 38, "academy-2026")["spawned"].is_empty(),
		"next boardroom event spawns after COOLDOWN_DAYS")

	describe("fund-boardroom-resolutions-and-synergies")
	var broke_fund := _make_active_fund(25, 500.0)
	var wallet := SmaWallet.create_state(5)
	SmaFundEvents.spawn_specific(broke_fund, "lp_roadshow", 30)
	var low_cash := SmaFundEvents.resolve(broke_fund, wallet, "host_gala",
		SmaOffice.active_perks(SmaOffice.create_state()), {"nav": 1000000.0, "navPerUnit": 1.0, "totalReturn": 5.0}, 30)
	check(not bool(low_cash["ok"]) and String(low_cash["error"]) == "fund.boardroom.errorCash",
		"host_gala rejects when companyCash is insufficient")

	var f_plain := _make_active_fund(25, 10000.0)
	var f_pent := _make_active_fund(25, 10000.0)
	var office_pent := {"owned": ["bull_statue", "macro_globe", "private_vault", "quant_cluster", "skyline_penthouse"], "hidden": []}
	var perks_plain := SmaOffice.active_perks(SmaOffice.create_state())
	var perks_pent := SmaOffice.active_perks(office_pent)
	SmaFundEvents.spawn_specific(f_plain, "lp_roadshow", 30)
	SmaFundEvents.spawn_specific(f_pent, "lp_roadshow", 30)
	var r_plain := SmaFundEvents.resolve(f_plain, wallet, "host_gala", perks_plain,
		{"nav": 1000000.0, "navPerUnit": 1.0, "totalReturn": 4.0}, 30)
	var r_pent := SmaFundEvents.resolve(f_pent, wallet, "host_gala", perks_pent,
		{"nav": 1000000.0, "navPerUnit": 1.0, "totalReturn": 4.0}, 30)
	check(bool(r_plain["ok"]) and bool(r_pent["ok"]), "host_gala resolves cleanly")
	approx(float(r_plain["trustDelta"]), 7.0, 0.01, "host_gala grants +7 base LP trust")
	approx(float(r_pent["trustDelta"]), 10.0, 0.01, "penthouse boosts host_gala LP trust to +10")
	check(bool(r_pent["synergyTriggered"]), "penthouse synergy flag reported")
	eq(f_pent["candidates"].size(), 1, "host_gala adds institutional family office candidate")
	approx(float(f_pent["companyCash"]), 7600.0, 0.01, "companyCash deducted accurately")

	# rival_poach equity_pitch fee waiver with penthouse
	approx(SmaFundEvents.effective_cost("rival_poach", "equity_pitch", perks_plain), 600.0, 0.01,
		"equity_pitch charges $600 without penthouse")
	approx(SmaFundEvents.effective_cost("rival_poach", "equity_pitch", perks_pent), 0.0, 0.01,
		"penthouse waives rival_poach equity_pitch legal fee")

	# anchor_coinvest preserves exact navPerUnit while scaling AUM by privateAllocationBonusPct
	var f_anchor := _make_active_fund(25, 10000.0)
	f_anchor["account"]["cash"] = 1250000.0
	var nav_before := 1.25
	var w_before := float(wallet["cash"])
	SmaFundEvents.spawn_specific(f_anchor, "anchor_coinvest", 35)
	var r_anchor := SmaFundEvents.resolve(f_anchor, wallet, "accept_full", perks_pent,
		{"nav": 1250000.0, "navPerUnit": nav_before, "totalReturn": 25.0}, 35)
	check(bool(r_anchor["ok"]), "anchor_coinvest accept_full resolves")
	var expected_ticket := SmaFormat.round_to(1250000.0 * 0.18 * 1.35, 2)
	approx(float(r_anchor["aumAdded"]), expected_ticket, 0.01,
		"anchor ticket scaled by +35% bull+penthouse allocation bonus")
	var nav_after := float(f_anchor["account"]["cash"]) / float(f_anchor["units"])
	approx(nav_after, nav_before, 0.0001, "anchor LP subscription leaves NAV per unit mathematically pure")
	approx(float(wallet["cash"]) - w_before, 1600.0, 0.01, "anchor structuring fee credited to operating wallet")

	# distressed_window macro_globe edge
	var f_dist := _make_active_fund(25, 10000.0)
	SmaFundEvents.spawn_specific(f_dist, "distressed_window", 40)
	var r_dist := SmaFundEvents.resolve(f_dist, wallet, "commit_block", perks_pent,
		{"nav": 1000000.0, "navPerUnit": 1.0, "totalReturn": 2.0}, 40, -2.2)
	check(bool(r_dist["ok"]) and float(r_dist["companyCashDelta"]) > 0.0 and bool(r_dist["synergyTriggered"]),
		"macro_globe cushions distressed_window downside in negative tape")

	# compliance_audit internal_review synergy with private_vault
	var f_audit := _make_active_fund(25, 10000.0)
	SmaFundEvents.spawn_specific(f_audit, "compliance_audit", 44)
	var r_audit := SmaFundEvents.resolve(f_audit, wallet, "internal_review", perks_pent,
		{"nav": 1000000.0, "navPerUnit": 1.0, "totalReturn": 1.0}, 44)
	approx(float(r_audit["trustDelta"]), 5.0, 0.01, "private_vault lifts internal audit trust bonus to +5")

	describe("fund-boardroom-save-validation")
	check(SmaFundEvents.is_valid({}), "empty legacy boardroom dict valid")
	check(SmaFundEvents.is_valid(null), "null legacy boardroom field valid")
	check(not SmaFundEvents.is_valid({"active": {"id": "bogus_event"}}), "unknown active event rejected")
	check(not SmaFundEvents.is_valid({"resolvedCount": -3}), "negative resolvedCount rejected")
	var legacy_fund := SmaFund.normalize_state({"status": "active", "initialAum": 250000.0, "units": 250000.0}, 25)
	check(legacy_fund.has("boardroom") and (legacy_fund["boardroom"] as Dictionary).has("active"),
		"legacy fund saves normalize cleanly with empty boardroom state")

	describe("office-perk-source-attribution")
	var full_office := {
		"owned": ["espresso_bar", "bloomberg_rig", "server_rack", "vip_lounge", "bull_statue",
			"macro_globe", "private_vault", "quant_cluster", "skyline_penthouse"],
		"hidden": [],
	}
	var srcs := SmaOffice.perk_sources(full_office, true, true, true)
	eq((srcs["botSlots"] as Array).size(), 4, "all 4 extra bot slot sources attributed")
	eq((srcs["researchBonusPct"] as Array).size(), 3, "espresso + macro_globe + analyst license attributed")
	eq((srcs["executionImprovementPct"] as Array).size(), 3, "server + quant_cluster + trader attributed")
	eq((srcs["clientTrustBonus"] as Array).size(), 2, "vip_lounge + private_vault trust attributed")
	eq((srcs["redemptionGraceBonus"] as Array).size(), 2, "vip_lounge + private_vault grace attributed")
	eq((srcs["privateAllocationBonusPct"] as Array).size(), 2, "bull_statue + penthouse allocation attributed")

	_check_talk_catalog()
	describe("procedural-audio-option-b-catalog")
	var keys: Array = AudioScript.SFX_KEYS
	for expected_key in [
		"stamp_s","stamp_a","stamp_warn","rival_crash","cg_reveal",
		"market_open_bell", "day_close",
		"headline_crisis", "headline_bull", "headline_wave", "headline_milestone",
		"prestige_buy", "mandate_sign", "mandate_payout", "fund_event_open", "fund_event_win",
	]:
		check(keys.has(expected_key), "SFX catalog registers %s" % expected_key)
	eq(AudioScript.headline_sound("crisis"), "headline_crisis", "crisis headline maps to crisis alert")
	eq(AudioScript.headline_sound("bull"), "headline_bull", "bull headline maps to bull fanfare")
	eq(AudioScript.headline_sound("wave"), "headline_wave", "wave headline maps to radar sweep")
	eq(AudioScript.headline_sound("milestone"), "headline_milestone", "milestone headline maps to gold chime")

	describe("procedural market cues and independent music")
	var opening := AudioScript.market_bell_notes("market_open_bell")
	var closing := AudioScript.market_bell_notes("day_close")
	eq(opening.size(), 2, "open uses two bell strikes")
	check(opening[0]["wave"] == "bell" and opening[0]["freq"] < opening[1]["freq"], "open rings upward")
	check(closing[0]["freq"] > closing.back()["freq"] and closing[0]["wave"] == "keys", "close settles downward")
	var trading := AudioScript.music_bar("pixel_session", 0)
	var calm := AudioScript.music_bar("pixel_calm", 0)
	var crisis := AudioScript.music_bar("pixel_crisis", 0)
	for layer in ["harmony", "bass", "melody", "hat", "kick"]:
		check(trading[layer] != calm[layer] and trading[layer] != crisis[layer] and calm[layer] != crisis[layer],
			"each mood has its own %s" % layer)
	for mood in ["pixel_session", "pixel_calm", "pixel_crisis","pixel_prologue","pixel_finale","pixel_quant","pixel_title","pixel_duel"]:
		var first := AudioScript.music_bar(mood, 0)
		var reprise := AudioScript.music_bar(mood, 8)
		eq(reprise.harmony, first.harmony, "%s reprises its opening chords" % mood)
		check(reprise.arp != first.arp, "%s varies the reprise" % mood)
		eq(AudioScript.music_bar(mood, 32), first, "%s wraps at 32 bars" % mood)
		check(AudioScript.music_bar(mood, 12)["melody"] != first["melody"], "%s has a distinct chorus" % mood)
		approx(AudioScript.music_duration(mood), float(first["seconds"]) * 32.0, 0.0001, "32-bar loop")
		for index in 32:
			var bar := AudioScript.music_bar(mood, index)
			for step in bar["kick"] + bar["hat"]:
				check(float(step[0]) >= 0.0 and float(step[0]) < 8.0, "drum hit stays in its bar")
				le(float(step[1]), 0.05, "percussion stays gentle")
	check(calm["seconds"] > trading["seconds"] and trading["seconds"] > crisis["seconds"],
		"tempo tracks the mood")
	if DisplayServer.get_name() == "headless":
		var service := AudioScript.new()
		service._ready()
		service.set_music_mood("pixel_session")
		service.play("market_open_bell")
		service.play_talk_blip("wang")
		eq(service._talk_step, 0, "headless talk is silent")
		check(not service._built and service._streams.is_empty() and service._bgm_cache.is_empty(),
			"headless skips sound effects and score rendering")
		service.free()


func _check_talk_catalog() -> void:
	describe("dialogue synthesis and release")
	eq(ProjectSettings.get_setting("application/config/version"), "v2.9.0", "release version")
	var service := AudioScript.new()
	service._build_streams()
	var registered := AudioScript.SFX_KEYS.duplicate()
	var actual := service._streams.keys()
	registered.sort()
	actual.sort()
	eq(actual, registered, "all synthesized effects registered exactly once")
	for key in ["peak_profit", "stop_shield"]:
		check(actual.has(key), "trade cue " + key)
	var characters: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/stories/characters.json"))
	var ids := characters.keys() + ["default"]
	eq(AudioScript.TALK_VOICES.size(), ids.size(), "one voice per character and fallback")
	for id in ids:
		var spec: Dictionary = AudioScript.TALK_VOICES.get(id, {})
		var stream := service._streams.get("talk_" + id) as AudioStreamWAV
		check(not spec.is_empty() and stream != null, "voice " + id)
		if spec.is_empty() or stream == null:
			continue
		check(spec.volume >= 0.055 and spec.volume <= 0.070, "gentle level " + id)
		check(stream.get_length() >= 0.024 and stream.get_length() <= 0.032, "short blip " + id)
		var data := stream.data
		var peak := 0
		for i in range(0, data.size(), 2):
			peak = maxi(peak, absi(data.decode_s16(i)))
		check(peak > 0 and peak <= 2294 and data.decode_s16(0) == 0, "audible with soft attack " + id)
	for pitch in AudioScript.TALK_PITCH:
		check(absf(1.0 - pitch) <= 0.03, "pitch stays within three percent")
	check(service._take_talk_slot(0), "first syllable plays immediately")
	check(not service._take_talk_slot(64), "rapid syllable suppressed")
	check(service._take_talk_slot(65), "suppressed requests do not extend the cooldown")
	service.free()
