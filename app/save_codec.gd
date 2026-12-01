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
		"exchange": host.exchange.to_dict(),
		"narrative": host.narrative.to_dict() if host.narrative != null else {},
		"academy": host.academy,
		"history": host.history.to_dict() if host.history != null else {},
		"challenges": host.challenges,
		"career": host.career,
		"quant": host.quant,
		"fund": host.fund,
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
	for key in ["settings", "academy", "challenges", "career", "quant", "fund",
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
	for key in ["speed", "masterVolume", "musicVolume", "sfxVolume"]:
		if typeof(saved_settings.get(key, 0)) not in [TYPE_INT, TYPE_FLOAT]:
			return {}
	if typeof(payload.get("selectedTicker", "")) != TYPE_STRING:
		return {}
	var saved_intro: Dictionary = payload.get("intro", {})
	if not saved_intro.is_empty():
		for key in ["plan", "receipt", "review"]:
			if typeof(saved_intro.get(key)) != TYPE_DICTIONARY:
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
	if not SmaOpeningGap.is_valid(saved_gap) \
			or (not saved_gap.is_empty() and not bool(saved_intro.get("complete", false))):
		return {}
	var saved_bf: Dictionary = payload.get("blackFriday", {})
	if not SmaBlackFriday.is_valid(saved_bf):
		return {}
	for key in ["flags", "seen"]:
		if typeof(saved_story.get(key, {})) != TYPE_DICTIONARY:
			return {}
	for key in ["history", "queue"]:
		if typeof(saved_story.get(key, [])) != TYPE_ARRAY:
			return {}
	var saved_history: Dictionary = payload.get("history", {})
	if typeof(saved_history.get("runs", {})) != TYPE_DICTIONARY:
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
		"career": SmaCareer.normalize_state(payload.get("career", {}), saved_day),
		"quant": SmaQuant.normalize_config(saved_quant),
		"fund": SmaFund.normalize_state(payload.get("fund", {}), saved_day, String(engine.state["seed"])),
		"alerts": SmaAlerts.normalize_state(payload.get("alerts", {})),
		"office": SmaOffice.normalize_state(payload.get("office", {})),
		"lastCloseRecap": payload.get("lastCloseRecap", {}),
		"intro": saved_intro,
		"openingGap": saved_gap,
		"blackFriday": saved_bf,
		"settings": saved_settings, "selectedTicker": payload.get("selectedTicker", default_ticker),
	}
