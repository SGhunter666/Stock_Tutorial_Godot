## Event-driven narrative runner.
##
## Domain events (trade filled, day closed, margin call, new game) are matched
## against trigger definitions in data/stories/manifest.json. The runner is
## UI-free: it emits view_changed and calls a small host interface for numbers
## and cash effects, so story content is data — never engine code.
class_name SmaStoryService
extends RefCounted

signal view_changed
signal story_started(story_id: String)
signal story_finished(story_id: String)
signal milestone_decided

const MANIFEST_PATH := "res://data/stories/manifest.json"
const CHARACTERS_PATH := "res://data/stories/characters.json"
const HISTORY_LIMIT := 200
const BEAR_ARC := "arc_bear_wave_survival"
const MACRO_ARC := "arc_macro_regime_shift"
const TROPHY_ARC := "arc_first_season_trophy"
const MILESTONE_ARCS := [BEAR_ARC, MACRO_ARC, TROPHY_ARC]

var host: Object = null
var stories: Dictionary = {}
var characters: Dictionary = {}
var speaker_lookup: Dictionary = {}
var triggers: Array = []
var flags: Dictionary = {}
var seen: Dictionary = {}
var history: Array = []
var queue: Array[String] = []

var active_id: String = ""
var active_story: Dictionary = {}
var node_id: String = ""
var last_finished_id: String = ""
var replay_mode := false
var finishing_replay := false


func setup(target_host: Object) -> void:
	host = target_host


func set_flag(flag_name: String, value: Variant = true) -> void:
	if flag_name.is_empty():
		return
	flags[flag_name] = value


func load_content() -> bool:
	var manifest_file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if manifest_file == null:
		push_error("SmaStoryService: missing manifest %s" % MANIFEST_PATH)
		return false
	var manifest: Variant = JSON.parse_string(manifest_file.get_as_text())
	if typeof(manifest) != TYPE_DICTIONARY:
		push_error("SmaStoryService: malformed manifest")
		return false
	stories.clear()
	for file_name in manifest.get("stories", []):
		var path := "res://data/stories/%s" % String(file_name)
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			push_error("SmaStoryService: missing story %s" % path)
			continue
		var story: Variant = JSON.parse_string(file.get_as_text())
		if typeof(story) != TYPE_DICTIONARY or not story.has("nodes") or not story.has("start"):
			push_error("SmaStoryService: invalid story %s" % path)
			continue
		stories[String(story.get("id", file_name.get_basename()))] = story
	triggers.clear()
	var trigger_file: Variant = manifest.get("triggers", "")
	if String(trigger_file) != "":
		var handle := FileAccess.open("res://data/stories/%s" % String(trigger_file), FileAccess.READ)
		if handle != null:
			var parsed: Variant = JSON.parse_string(handle.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				triggers = parsed.get("triggers", [])
	_load_characters()
	return not stories.is_empty()


func _load_characters() -> void:
	characters.clear()
	speaker_lookup.clear()
	var file := FileAccess.open(CHARACTERS_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for id in parsed:
		var entry: Variant = parsed[id]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = entry
		if String(data.get("portrait", "")) == "":
			continue
		characters[String(id)] = data
		for alias in data.get("aliases", []):
			speaker_lookup[String(alias)] = String(id)


func is_active() -> bool:
	return not active_id.is_empty()


static func has_pending_bear_redemption(fund: Dictionary) -> bool:
	for client: Dictionary in fund.get("clients", []):
		var request: Variant = client.get("request")
		if request is Dictionary and request.get("reason") == "bearMarket":
			return true
	return false


func observe_bear_wave(day: int, fund: Dictionary, had_pending: bool, events: Array = []) -> void:
	if fund.get("status") != "active":
		return
	var shielded := events.any(func(event: Dictionary): return event.get("type") == "bearWaveShielded")
	if shielded or (had_pending and not has_pending_bear_redemption(fund)):
		_remember_milestone(BEAR_ARC, day)


func observe_macro_shift(day: int, previous_regime: String, macro: Dictionary) -> void:
	var regime := String(macro.get("regime", ""))
	if regime != previous_regime and regime in ["inflation", "slowdown"]:
		_remember_milestone(MACRO_ARC, day, {
			"regime": regime, "policyRate": float(macro["policyRate"]), "inflation": float(macro["inflation"]),
		})


static func is_podium_award(award: Dictionary) -> bool:
	var rank := int(award.get("rank", 0))
	return rank >= 1 and rank <= 3 and int(award.get("trophyCount", 0)) > 0


func observe_season_award(day: int, had_podium: bool, award: Dictionary) -> void:
	if not had_podium and is_podium_award(award):
		_remember_milestone(TROPHY_ARC, day, {"rank": int(award["rank"])})


func _remember_milestone(id: String, day: int, context: Dictionary = {}) -> void:
	if not flags.has(id):
		flags[id] = {"day": day, "started": false, "context": context}


## Milestones wait outside the normal story queue until the host permits them.
func start_pending_milestone() -> bool:
	if is_active() or not queue.is_empty():
		return false
	var next := ""
	var earliest := 0
	for id: String in MILESTONE_ARCS:
		var entry: Dictionary = flags.get(id, {})
		if not entry.is_empty() and not entry["started"] and (next.is_empty() or int(entry["day"]) < earliest):
			next = id
			earliest = int(entry["day"])
	return not next.is_empty() and start_story(next)


func start_story(story_id: String) -> bool:
	if not stories.has(story_id):
		return false
	if story_id in MILESTONE_ARCS:
		var entry: Dictionary = flags.get(story_id, {})
		if is_active() or entry.is_empty() or entry["started"]:
			return false
		entry["started"] = true
	if is_active():
		if active_id != story_id and not queue.has(story_id):
			queue.append(story_id)
		return false
	replay_mode = false
	active_id = story_id
	active_story = stories[story_id]
	seen[story_id] = true
	node_id = String(active_story.get("start", ""))
	_record("start")
	story_started.emit(active_id)
	view_changed.emit()
	return true


## Replays an already seen chapter in read-only mode so choices do not mutate
## flags, grant cash, add fund clients or queue follow-up chapters.
func start_replay(story_id: String, archived_stills: Array = []) -> bool:
	var unlocked := SmaProtagonist.main_still(story_id) in archived_stills
	if not stories.has(story_id) or not (unlocked or bool(seen.get(story_id, false))):
		return false
	if is_active():
		return false
	replay_mode = true
	active_id = story_id
	active_story = stories[story_id]
	node_id = String(active_story.get("start", ""))
	story_started.emit(active_id)
	view_changed.emit()
	return true


func advance() -> void:
	if not is_active():
		return
	var node := current_node()
	if node.is_empty():
		_finish()
		return
	var node_type := String(node.get("type", "line"))
	if node_type == "choice":
		if _available_choices(node).is_empty():
			_finish()
		return
	if node_type == "end":
		_finish()
		return
	var next_id := String(node.get("next", ""))
	if next_id.is_empty():
		_finish()
	else:
		_goto(next_id)


func choose(index: int) -> bool:
	if not is_active():
		return false
	var node := current_node()
	if String(node.get("type", "")) != "choice":
		return false
	var choices: Array = node.get("choices", [])
	if index < 0 or index >= choices.size():
		return false
	var choice: Dictionary = choices[index]
	if not evaluate(choice.get("condition", null)):
		return false
	var milestone := not replay_mode and active_id in MILESTONE_ARCS
	if not replay_mode:
		_apply_effects(choice.get("effects", []))
	var next_id := String(choice.get("next", ""))
	if next_id.is_empty():
		_finish()
	else:
		_goto(next_id)
	if milestone:
		milestone_decided.emit()
	return true


func current_node() -> Dictionary:
	if not is_active():
		return {}
	var nodes: Dictionary = active_story.get("nodes", {})
	return nodes.get(node_id, {})


## UI-facing snapshot. Choices that fail their condition are excluded.
func current_view() -> Dictionary:
	if not is_active():
		return {"active": false}
	var node := current_node()
	var node_type := String(node.get("type", "line"))
	var choices: Array = []
	if node_type == "choice":
		for choice in _available_choices(node):
			choices.append({"index": int(choice["index"]), "text": _resolve(choice["text"])})
	var speaker := _resolve(node.get("speaker", ""))
	var character_id := ""
	var portrait := String(node.get("portrait", ""))
	var portrait_color := String(node.get("portraitColor", ""))
	if speaker != "":
		var speaker_name := speaker.get_slice(" · ", 0).strip_edges()
		var hero: bool = node.get("character") == "protagonist" or str(node.get("speaker")).contains("{playerName}")
		if hero or speaker_lookup.has(speaker_name):
			character_id = "protagonist" if hero else String(speaker_lookup[speaker_name])
			var character: Dictionary = characters.get(character_id, {})
			if portrait.is_empty():
				portrait = String(character.get("portrait", ""))
			if portrait_color.is_empty():
				portrait_color = String(character.get("color", ""))
	return {
		"active": true,
		"story_id": active_id,
		"title": _resolve(active_story.get("title", "")),
		"speaker": speaker,
		"text": _node_text(node),
		"type": node_type,
		"choices": choices,
		"background": String(node.get("background", "")),
		"cg": String(node.get("cg","")),
		"cgEffects": node.get("cgEffects",{}),
		"portrait": portrait,
		"portraitColor": portrait_color,
		"character": character_id,
		"can_continue": node_type == "line",
		"node_id": node_id,
		"replay": replay_mode,
	}


func _available_choices(node: Dictionary) -> Array:
	var available: Array = []
	var raw: Array = node.get("choices", [])
	for index in raw.size():
		var choice: Dictionary = raw[index]
		if evaluate(choice.get("condition", null)):
			var entry := choice.duplicate(true)
			entry["index"] = index
			available.append(entry)
	return available


func handle_event(event_name: String, payload: Dictionary = {}) -> void:
	if event_name == "rival_margin_called":
		flags["rival_margin_call"] = int(_host_number("get_day"))
		# A margin alert may have queued the debrief before the close arrived.
		queue.erase("leverage_night")
	for trigger in triggers:
		if String(trigger.get("event", "")) != event_name:
			continue
		var story_id := String(trigger.get("story", ""))
		if story_id.is_empty() or not stories.has(story_id):
			continue
		if bool(trigger.get("once", false)) and bool(seen.get(story_id, false)):
			continue
		if not evaluate(trigger.get("condition", null)):
			continue
		if is_active():
			if active_id != story_id and not queue.has(story_id):
				queue.append(story_id)
		else:
			start_story(story_id)


## Structured conditions instead of an expression parser: predictable, testable
## and impossible for content to execute arbitrary code.
func evaluate(condition: Variant) -> bool:
	if condition == null:
		return true
	if typeof(condition) == TYPE_BOOL:
		return bool(condition)
	if typeof(condition) != TYPE_DICTIONARY:
		return true
	var data: Dictionary = condition
	if data.has("all"):
		for entry in data["all"]:
			if not evaluate(entry):
				return false
	if data.has("any"):
		var matched := false
		for entry in data["any"]:
			if evaluate(entry):
				matched = true
				break
		if not matched:
			return false
	if data.has("not") and evaluate(data["not"]):
		return false
	if data.has("flag"):
		var flag_name := String(data["flag"])
		var expected: Variant = data.get("value", true)
		var actual: Variant = flags.get(flag_name, false)
		if typeof(expected) == TYPE_BOOL:
			if bool(actual) != bool(expected):
				return false
		elif str(actual) != str(expected):
			return false
	if data.has("cash_gte") and _host_number("get_cash") < float(data["cash_gte"]):
		return false
	if data.has("cash_lte") and _host_number("get_cash") > float(data["cash_lte"]):
		return false
	if data.has("equity_gte") and _host_number("get_equity") < float(data["equity_gte"]):
		return false
	if data.has("equity_lte") and _host_number("get_equity") > float(data["equity_lte"]):
		return false
	if data.has("equity_pct_lte"):
		var base := _host_number("get_initial_cash") if host != null and host.has_method("get_initial_cash") else 100000.0
		# Compare in cents so 100000 * 0.58 includes exactly $58,000.
		if _host_number("get_equity") > snappedf(base * float(data.equity_pct_lte), 0.01):
			return false
	if data.has("mandate_completed"):
		var completed := host != null and host.has_method("has_completed_mandate") and bool(host.has_completed_mandate())
		if completed != bool(data.mandate_completed):
			return false
	if data.has("rival_call_today"):
		var today := int(flags.get("rival_margin_call", -1)) == int(_host_number("get_day"))
		if today != bool(data.rival_call_today):
			return false
	if data.has("day_gte") and _host_number("get_day") < float(data["day_gte"]):
		return false
	if data.has("trade_count_gte") and _host_number("get_trade_count") < float(data["trade_count_gte"]):
		return false
	if data.has("rival_gu_ahead"):
		var expected_ahead := bool(data["rival_gu_ahead"])
		var is_ahead := false
		if host != null and host.has_method("is_rival_gu_ahead"):
			is_ahead = bool(host.is_rival_gu_ahead())
		if is_ahead != expected_ahead:
			return false
	if data.has("rival_gu_margin_called"):
		var expected_mc := bool(data["rival_gu_margin_called"])
		var is_mc := false
		if host != null and host.has_method("is_rival_gu_margin_called"):
			is_mc = bool(host.is_rival_gu_margin_called())
		if is_mc != expected_mc:
			return false
	if data.has("position_qty_gte"):
		var spec: Dictionary = data["position_qty_gte"]
		var held := 0
		if host != null and host.has_method("get_position_qty"):
			held = int(host.get_position_qty(String(spec.get("ticker", ""))))
		if held < int(spec.get("qty", 0)):
			return false
	if data.has("story_seen"):
		if not bool(seen.get(String(data["story_seen"]), false)):
			return false
	if data.has("finished_story"):
		if String(data["finished_story"]) != last_finished_id:
			return false
	if data.has("black_friday_complete"):
		if host == null or not host.has_method("is_black_friday_complete") or host.is_black_friday_complete() != data.black_friday_complete:
			return false
	if data.has("ending_id"):
		if host == null or not host.has_method("current_ending") or host.current_ending().get("id") != data.ending_id:
			return false
	if data.has("origin_id"):
		if host == null or not host.has_method("protagonist_origin") or host.protagonist_origin() != data.origin_id:
			return false
	if data.has("preset_id"):
		if host == null or not host.has_method("current_preset_id") or host.current_preset_id() != data.preset_id:
			return false
	if data.has("bond_rank_gte"):
		if host == null or not host.has_method("story_bond_rank") or host.story_bond_rank(data.character)<data.bond_rank_gte:
			return false
	if data.has("unit_complete"):
		var u_id := String(data["unit_complete"])
		if host != null and host.has_method("is_unit_complete"):
			if not bool(host.is_unit_complete(u_id)):
				return false
	if data.has("career_rank_gte"):
		var rank_val := int(data["career_rank_gte"])
		if host != null and host.has_method("get_career_rank"):
			if int(host.get_career_rank()) < rank_val:
				return false
	if data.has("fund_active"):
		var expected_active := bool(data["fund_active"])
		var is_fund := false
		if host != null and host.has_method("is_fund_active"):
			is_fund = bool(host.is_fund_active())
		if is_fund != expected_active:
			return false
	if data.has("drawdown_gte"):
		var dd_threshold := float(data["drawdown_gte"])
		var actual_dd := 0.0
		if host != null and host.has_method("get_fund_drawdown"):
			actual_dd = float(host.get_fund_drawdown())
		if actual_dd < dd_threshold:
			return false
	return true


func _host_number(method_name: String) -> float:
	if host != null and host.has_method(method_name):
		return float(host.call(method_name))
	return 0.0


func _apply_effects(effects: Array) -> void:
	for effect in effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		if effect.has("set_flag"):
			flags[String(effect["set_flag"])] = effect.get("value", true)
		if effect.has("milestone_choice") and active_id in MILESTONE_ARCS \
				and host != null and host.has_method("story_apply_milestone_choice"):
			host.story_apply_milestone_choice(active_id, String(effect["milestone_choice"]))
		if effect.has("add_cash"):
			var amount := float(effect["add_cash"])
			if host != null and host.has_method("story_add_cash"):
				host.story_add_cash(amount, String(effect.get("memo", "story")))
		if effect.has("toast"):
			var message := _resolve(effect["toast"])
			if host != null and host.has_method("toast"):
				host.toast(message)
		if effect.has("add_fund_client"):
			var client: Variant = effect["add_fund_client"]
			if typeof(client) == TYPE_DICTIONARY and host != null \
					and host.has_method("story_add_fund_client"):
				host.story_add_fund_client(String(client.get("name", "")),
					float(client.get("principal", 0.0)),
					String(client.get("tag", "")),
					String(client.get("risk", "medium")))


## A node may carry flag-specific variants of its narration.
## - "text_blocks_by_flag" collects every matching block in order and joins them.
## - "text_by_flag" uses the first matching entry.
## Otherwise the default "text" is used.
func _node_text(node: Dictionary) -> String:
	var blocks: Variant = node.get("text_blocks_by_flag", [])
	if typeof(blocks) == TYPE_ARRAY and not blocks.is_empty():
		var matched: Array[String] = []
		for entry in blocks:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			if evaluate(entry.get("condition", null)):
				var resolved := _resolve(entry.get("text", ""))
				if resolved != "":
					matched.append(resolved)
		if not matched.is_empty():
			return "\n\n".join(matched)
	var value: Variant = node.get("text", "")
	var variants: Variant = node.get("text_by_flag", [])
	if typeof(variants) == TYPE_ARRAY:
		for entry in variants:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			if evaluate(entry.get("condition", null)):
				value = entry.get("text", value)
				break
	return _resolve(value)


func _resolve(value: Variant) -> String:
	if host != null and host.has_method("localize"):
		if active_id in MILESTONE_ARCS and host.has_method("localize_milestone"):
			var entry: Dictionary = flags.get(active_id, {})
			return String(host.localize_milestone(value, entry.get("context", {})))
		return String(host.localize(value))
	if typeof(value) == TYPE_DICTIONARY:
		var table: Dictionary = value
		for key in table.keys():
			return String(table[key])
		return ""
	return String(value)


func _goto(next_id: String) -> void:
	var nodes: Dictionary = active_story.get("nodes", {})
	# Optional memories have no default dialogue. Skip them without adding
	# empty pages to the backlog or changing the saved IDs of existing nodes.
	var remaining := nodes.size()
	while nodes.has(next_id) and not evaluate(nodes[next_id].get("show_if")):
		remaining -= 1
		if remaining <= 0:
			push_error("Story condition loop in " + active_id)
			_finish()
			return
		next_id = str(nodes[next_id].get("next", ""))
	if next_id.is_empty() or not nodes.has(next_id):
		_finish()
		return
	var next_node: Dictionary = nodes[next_id]
	if String(next_node.get("type", "line")) == "end":
		_finish()
		return
	node_id = next_id
	if not replay_mode:
		_record("node")
	view_changed.emit()


func _finish() -> void:
	var finished_id := active_id
	var was_replay := replay_mode
	replay_mode = false
	active_id = ""
	active_story = {}
	node_id = ""
	if not finished_id.is_empty():
		if not was_replay:
			_record("finish")
		finishing_replay = was_replay
		story_finished.emit(finished_id)
		finishing_replay = false
		if not was_replay:
			last_finished_id = finished_id
			handle_event("story_finished", {"story_id": finished_id})
	view_changed.emit()
	if not was_replay and not queue.is_empty():
		var next_story: String = queue.pop_front()
		start_story(next_story)


func _record(kind: String) -> void:
	history.append({"kind": kind, "story": active_id, "node": node_id,
		"day": int(_host_number("get_day"))})
	if history.size() > HISTORY_LIMIT:
		history = history.slice(history.size() - HISTORY_LIMIT)


func to_dict() -> Dictionary:
	return {
		"flags": flags,
		"seen": seen,
		"history": history,
		"activeId": "" if replay_mode else active_id,
		"nodeId": "" if replay_mode else node_id,
		"queue": queue,
	}


func from_dict(data: Dictionary) -> void:
	replay_mode = false
	flags = data.get("flags", {})
	_normalize_milestone_flags()
	seen = data.get("seen", {})
	history = data.get("history", [])
	queue.clear()
	for item in data.get("queue", []):
		queue.append(String(item))
	active_id = String(data.get("activeId", ""))
	node_id = String(data.get("nodeId", ""))
	active_story = stories.get(active_id, {})
	if active_id.is_empty():
		active_story = {}
	view_changed.emit()


func _normalize_milestone_flags() -> void:
	for id: String in MILESTONE_ARCS:
		if not flags.has(id):
			continue
		var event: Variant = flags[id]
		if not event is Dictionary or not _is_finite_number(event.get("day")) or event["day"] < 0:
			flags.erase(id)
			continue
		var raw: Variant = event.get("context", {})
		var context: Dictionary = raw if raw is Dictionary else {}
		if id == MACRO_ARC:
			if context.get("regime") not in ["slowdown", "inflation"] \
					or not _is_finite_number(context.get("policyRate")) \
					or not _is_finite_number(context.get("inflation")):
				flags.erase(id)
				continue
		elif id == TROPHY_ARC:
			var rank: Variant = context.get("rank")
			if not _is_finite_number(rank) or rank < 1 or rank > 3 or rank != floorf(float(rank)):
				flags.erase(id)
				continue
		flags[id] = {"day": int(event["day"]), "started": event.get("started", false) == true, "context": context}


static func _is_finite_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))
