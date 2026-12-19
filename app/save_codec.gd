## Career save encoding and validation of imported or restored payloads.
class_name SmaSaveCodec
extends RefCounted


static func parse_payload(raw_json: String) -> Variant:
	return JSON.parse_string(raw_json)


static func build_payload(host: Node, save_version: int) -> Dictionary:
	return {
		"version": save_version,
		"savedAt": int(Time.get_unix_time_from_system()),
		"settings": host.settings,
		"selectedTicker": host.selected_ticker,
		"chartDrawings": host.chart_drawings,
		"exchange": host.exchange.to_dict(true),
		"narrative": host.narrative.to_dict() if host.narrative != null else {},
		"academy": host.academy,
		"history": host.history.to_dict() if host.history != null else {},
		"challenges": host.challenges,
		"career": host.career,
		"wallet": host.wallet,
		"quant": host.quant,
		"fund": host.fund,
		"mandate": host.mandate,
		"openingMandateRecord": host.opening_mandate_record,
		"alerts": host.alerts,
		"office": host.office,
		"lastCloseRecap": host.last_close_recap,
		"intro": host.intro,
		"openingGap": host.opening_gap,
		"blackFriday": host.black_friday,
	}


static func decode(host: Node, payload: Dictionary, save_version: int, default_ticker: String) -> Dictionary:
	if payload.get("version") != save_version \
			or typeof(payload.get("exchange")) != TYPE_DICTIONARY:
		return {}
	for key in ["settings", "academy", "challenges", "career", "wallet", "quant", "fund", "mandate",
			"alerts", "office", "history", "narrative", "intro", "openingGap", "blackFriday",
			"lastCloseRecap"]:
		if typeof(payload.get(key, {})) != TYPE_DICTIONARY:
			return {}
	var saved_story: Dictionary = payload.get("narrative", {})
	var saved_settings: Dictionary = payload.get("settings", {})
	for key in ["locale", "layout", "theme", "colorScheme", "playerName", "displayMode",
			"windowPreset", "uiScale", "chartTimeframe", "fontScale"]:
		if typeof(saved_settings.get(key, "")) != TYPE_STRING:
			return {}
	for key in ["speed", "masterVolume", "musicVolume", "sfxVolume", "ambientVolume"]:
		if typeof(saved_settings.get(key, 0)) not in [TYPE_INT, TYPE_FLOAT]:
			return {}
	if not SmaFastForward.is_move_setting(saved_settings.get("ffStopDailyMovePct", SmaFastForward.DEFAULT_MOVE_PCT)):
		return {}
	var saved_recap: Dictionary = payload.get("lastCloseRecap", {})
	if saved_recap.has("jump") and not SmaFastForward.is_valid_result(saved_recap["jump"]):
		return {}
	if typeof(payload.get("selectedTicker", "")) != TYPE_STRING:
		return {}
	var saved_intro: Dictionary = payload.get("intro", {})
	if not saved_intro.is_empty():
		for key in ["plan", "receipt", "review"]:
			if typeof(saved_intro.get(key)) != TYPE_DICTIONARY:
				return {}
		var preview_shares: Variant = saved_intro.get("openingPreviewShares", 0)
		if typeof(preview_shares) not in [TYPE_INT, TYPE_FLOAT] \
				or not is_finite(float(preview_shares)) \
				or float(preview_shares) != floorf(float(preview_shares)):
			return {}
		if saved_intro.has("risk"):
			var risk: Variant = saved_intro["risk"]
			if not risk is Dictionary or saved_intro["receipt"].is_empty():
				return {}
			for key in ["openQty", "openBasis", "maxLoss"]:
				var value: Variant = risk.get(key)
				if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) \
						or float(value) < 0.0:
					return {}
			var held: float = float(risk["openQty"])
			var receipt: Dictionary = saved_intro["receipt"]
			var filled: Variant = receipt.get("qty")
			if typeof(filled) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(filled)) \
					or held != floorf(held) or held > float(filled) \
					or not receipt.get("side") in ["buy", "short"] \
					or not receipt.get("ticker") is String:
				return {}
		var max_loss: Variant = saved_intro["review"].get("maxOpenLoss", 0.0)
		if typeof(max_loss) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(max_loss)) \
				or float(max_loss) < 0.0:
			return {}
	var saved_gap: Dictionary = payload.get("openingGap", {})
	var reached_first_close: bool = payload["exchange"].get("openingPreview", false) == true \
		and not saved_intro.get("review", {}).is_empty()
	if not SmaOpeningGap.is_valid(saved_gap) or (not saved_gap.is_empty() \
			and not (bool(saved_intro.get("complete", false)) or reached_first_close)):
		return {}
	var saved_bf: Dictionary = payload.get("blackFriday", {})
	if not SmaBlackFriday.is_valid(saved_bf):
		return {}
	var saved_mandate: Dictionary = payload.get("mandate", {})
	var opening_record: Variant = payload.get("openingMandateRecord", {})
	if not SmaMandate.is_valid(saved_mandate) or not SmaMandate.is_valid(opening_record):
		return {}
	if not opening_record.is_empty() and (opening_record.get("clientId") != SmaMandate.CLIENT_ID \
			or opening_record.get("status") != "completed" \
			or not SmaMandate.client_ids().has(String(saved_mandate.get("clientId", ""))) \
			or String(saved_mandate.get("clientId", "")) == SmaMandate.CLIENT_ID):
		return {}
	var saved_fund: Dictionary = payload.get("fund", {})
	if saved_fund.has("boardroom") and not SmaFundEvents.is_valid(saved_fund.get("boardroom")):
		return {}
	if saved_fund.has("staffSkills") and not SmaStaffSkills.is_valid(saved_fund.get("staffSkills")):
		return {}
	if saved_fund.has("hedgeOps") and not SmaHedgeOps.is_valid(saved_fund.get("hedgeOps")):
		return {}
	if saved_fund.has("awards") and not SmaEndgame.is_valid_awards(saved_fund.get("awards")):
		return {}
	var saved_career_check: Dictionary = payload.get("career", {})
	if not SmaCareer.is_valid(saved_career_check):
		return {}
	if saved_career_check.has("bonds") and not SmaDeskBonds.is_valid(saved_career_check.get("bonds")):
		return {}
	if saved_career_check.has("mindset") and not SmaMindset.is_valid(saved_career_check.get("mindset")):
		return {}
	if saved_career_check.has("ipo") and not SmaIpoDesk.is_valid(saved_career_check.get("ipo")):
		return {}
	if saved_career_check.has("duels") and not SmaDuels.is_valid(saved_career_check.get("duels")):
		return {}
	if saved_career_check.has("microEvents") and not SmaMicroEvents.is_valid(saved_career_check.get("microEvents")):
		return {}
	if saved_career_check.has("seasonTwo") and not SmaSeasonTwo.is_valid(saved_career_check.get("seasonTwo")):
		return {}
	var saved_office_check: Dictionary = payload.get("office", {})
	if saved_office_check.has("visitors") and not SmaVisitors.is_valid(saved_office_check.get("visitors")):
		return {}
	for key in ["flags", "seen"]:
		if typeof(saved_story.get(key, {})) != TYPE_DICTIONARY:
			return {}
	var saved_flags: Dictionary = saved_story.get("flags", {})
	for key in [SmaRivals.LEAD_DAY, SmaRivals.MARGIN_DAY]:
		var activity_day: Variant = saved_flags.get(key, 0)
		if typeof(activity_day) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(activity_day)) \
				or float(activity_day) < 0.0 or float(activity_day) != floorf(float(activity_day)):
			return {}
	for key in ["history", "queue"]:
		if typeof(saved_story.get(key, [])) != TYPE_ARRAY:
			return {}
	var saved_history: Dictionary = payload.get("history", {})
	if typeof(saved_history.get("runs", {})) != TYPE_DICTIONARY:
		return {}
	if saved_history.has("bestRecords") and typeof(saved_history.get("bestRecords")) != TYPE_DICTIONARY:
		return {}
	for run_data in saved_history.get("runs", {}).values():
		if typeof(run_data) != TYPE_DICTIONARY:
			return {}
	var saved_academy: Dictionary = payload.get("academy", {})
	if typeof(saved_academy.get("units", {})) != TYPE_DICTIONARY:
		return {}
	for unit in saved_academy.get("units", {}).values():
		if typeof(unit) != TYPE_DICTIONARY:
			return {}
	var saved_quant: Dictionary = payload.get("quant", {})
	if typeof(saved_quant.get("params", {})) != TYPE_DICTIONARY:
		return {}
	var engine := SmaExchange.from_dict(payload["exchange"])
	if engine == null:
		return {}
	var saved_day := int(engine.state["dayIndex"])
	var saved_career: Dictionary = payload.get("career", {})
	if not SmaProtagonist.is_valid(saved_career.get("protagonist")):
		saved_career = saved_career.duplicate()
		saved_career["protagonist"] = SmaProtagonist.normalize_state(saved_career.get("protagonist"))
	var infer_quests := not SmaQuests.is_valid(saved_career.get("quests"))
	var risk_review: Variant = saved_career.get("riskReview", {})
	if not risk_review is Dictionary or not SmaCareer.valid_risk_review(risk_review):
		return {}
	var career := SmaCareer.normalize_state(saved_career, saved_day)
	var wallet: Dictionary = payload.get("wallet", {})
	if not SmaWallet.is_valid(wallet, saved_day):
		return {}
	if wallet.is_empty():
		wallet = SmaWallet.create_state(int(career["rank"]), saved_day)
	var history_service := SmaHistoryService.new()
	history_service.from_dict(saved_history)
	var story_service := SmaStoryService.new()
	story_service.setup(host)
	if not story_service.load_content():
		return {}
	story_service.from_dict(saved_story)
	if story_service.is_active() and story_service.current_node().is_empty():
		return {}
	return {
		"exchange": engine, "history": history_service, "narrative": story_service,
		"academy": SmaAcademy.normalize_state(saved_academy),
		"challenges": SmaChallenges.normalize_state(payload.get("challenges", {})),
		"inferQuests": infer_quests, "career": career, "wallet": wallet,
		"quant": SmaQuant.normalize_config(saved_quant),
		"fund": SmaFund.normalize_state(payload.get("fund", {}), saved_day, String(engine.state["seed"])),
		"mandate": SmaMandate.normalize_state(saved_mandate, saved_day),
		"openingMandateRecord": SmaMandate.normalize_state(opening_record, saved_day) \
			if not opening_record.is_empty() else {},
		"alerts": SmaAlerts.normalize_state(payload.get("alerts", {})),
		"office": SmaOffice.normalize_state(payload.get("office", {})),
		"lastCloseRecap": _normalize_close_recap(saved_recap),
		"intro": saved_intro,
		"openingGap": saved_gap,
		"blackFriday": saved_bf,
		"settings": saved_settings.merged({"ambientVolume": 0.35}), "selectedTicker": payload.get("selectedTicker", default_ticker),
		"chartDrawings": normalize_chart_drawings(payload.get("chartDrawings", {})),
	}


static func _normalize_close_recap(saved: Dictionary) -> Dictionary:
	var recap := saved.duplicate(true)
	for key in ["botCount","botPnl"]:
		if not _is_recap_number(recap.get(key)):
			recap.erase(key)
	for key in ["bestExit","worstExit"]:
		var item: Variant = recap.get(key)
		if not (item is Dictionary and item.get("ticker") is String and _is_recap_number(item.get("pnl"))):
			recap.erase("bestExit")
			recap.erase("worstExit")
			break
	var raw: Variant = recap.get("sessionUpdates", [])
	var updates: Array = []
	if raw is Array:
		for entry: Variant in raw:
			if entry is Dictionary and entry.get("key") is String and entry.get("params") is Dictionary:
				updates.append(entry)
	if updates.is_empty():
		recap.erase("sessionUpdates")
	else:
		recap["sessionUpdates"] = updates
	if not _is_recap_number(recap.get("walletDelta")):
		recap.erase("walletDelta")
	var mindset_score: Variant = recap.get("mindsetScore")
	if recap.get("mindsetState") not in SmaMindset.STATES or not _is_recap_number(mindset_score):
		recap.erase("mindsetState")
		recap.erase("mindsetScore")
	else:
		recap["mindsetScore"] = clampi(int(mindset_score), 0, 100)
	var discipline: Variant = recap.get("disciplineDelta")
	if not _is_recap_number(discipline):
		recap.erase("disciplineDelta")
	else:
		recap["disciplineDelta"] = int(discipline)
	var summary: Variant = recap.get("fundSummary")
	if summary is Dictionary and _is_recap_number(summary.get("navChangePct")) \
			and summary.get("strategyStatus") in ["aligned", "neutral", "drift"]:
		recap["fundSummary"] = {
			"navChangePct": float(summary["navChangePct"]),
			"strategyStatus": summary["strategyStatus"],
			"bearActive": summary.get("bearActive", false) == true,
		}
		if _is_recap_number(summary.get("navPerUnit")) and float(summary["navPerUnit"]) > 0.0:
			recap["fundSummary"]["navPerUnit"] = float(summary["navPerUnit"])
	else:
		recap.erase("fundSummary")
	return recap


static func _is_recap_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func normalize_chart_drawings(raw: Variant) -> Dictionary:
	var result := {}
	if not raw is Dictionary:
		return result
	for ticker: Variant in raw:
		if not ticker is String or not raw[ticker] is Dictionary:
			continue
		var drawings: Dictionary = raw[ticker]
		var lines: Array = []
		var trends: Array = []
		if drawings.get("hlines") is Array:
			for price: Variant in drawings["hlines"].slice(-8):
				if _valid_price(price):
					lines.append(float(price))
		if drawings.get("trendlines") is Array:
			for line: Variant in drawings["trendlines"].slice(-6):
				if not line is Dictionary:
					continue
				var first: Variant = line.get("d1")
				var second: Variant = line.get("d2")
				if _valid_stamp(first) and _valid_stamp(second) and first != second \
						and _valid_price(line.get("p1")) and _valid_price(line.get("p2")):
					trends.append({"d1": first, "d2": second, "p1": float(line["p1"]), "p2": float(line["p2"])})
		if not lines.is_empty() or not trends.is_empty():
			result[ticker] = {"hlines": lines, "trendlines": trends}
	return result


static func _valid_price(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) > 0.0


static func _valid_stamp(value: Variant) -> bool:
	if not value is String or value.length() != 19:
		return false
	if value[4] != "-" or value[7] != "-" or value[10] != "T" or value[13] != ":" or value[16] != ":":
		return false
	for index in [0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18]:
		if value.unicode_at(index) < 48 or value.unicode_at(index) > 57:
			return false
	return int(value.substr(5, 2)) in range(1, 13) and int(value.substr(8, 2)) in range(1, 32) \
		and int(value.substr(11, 2)) < 24 and int(value.substr(14, 2)) < 60 and int(value.substr(17, 2)) < 60
