extends "res://tests/test_base.gd"

const CANONICAL_ZH := [
	"{playerName}", "林岚", "顾言", "苏禾", "老陈", "陈曦", "周衡", "王先生",
	"远望交易大厅", "远望档案室",
]
const CANONICAL_EN := [
	"{playerName}", "Lin Lan", "Gu Yan", "Su He", "Lao Chen", "Chen Xi", "Zhou Heng", "Mr. Wang",
	"Farview Trading Floor", "Farview Archives",
]
const BANNED_LEAKS := [
	"删档", "情景客户", "压力测试", "实盘模拟", "向学院",
	"stress test", "simulated book", "academy liquidity", "scenario client",
]
const SIDE_STORIES := {
	"lin_lan_partner_talk": "res://assets/cg/char_lin_lan.png",
	"gu_comeback": "res://assets/cg/char_gu_yan.png",
	"chen_factor_lab": "res://assets/cg/char_chen_xi.png",
	"lao_chen_crash_tea": "res://assets/cg/char_lao_chen.png",
	"su_he_stress_test": "res://assets/cg/char_su_he.png",
	"zhou_heng_cycle_notes": "res://assets/cg/char_zhou_heng.png",
	"wang_tea_and_ledger": "res://assets/cg/char_wang.png",
}


class _CraftHost:
	extends RefCounted
	var initial_cash := 100000.0
	var equity := 100000.0
	var cash := 100000.0
	var day := 0
	var trades := 0
	var mandate_done := false
	var fund_active := false
	var gu_margin_called := false
	var origin_id := "career_switcher"
	var preset_id := "standard"
	func get_initial_cash() -> float: return initial_cash
	func get_equity() -> float: return equity
	func get_cash() -> float: return cash
	func get_day() -> int: return day
	func get_trade_count() -> int: return trades
	func has_completed_mandate() -> bool: return mandate_done
	func is_fund_active() -> bool: return fund_active
	func is_unit_complete(_id: String) -> bool: return false
	func is_rival_gu_margin_called() -> bool: return gu_margin_called
	func protagonist_origin() -> String: return origin_id
	func current_preset_id() -> String: return preset_id
	func localize(v: Variant) -> String:
		if v is Dictionary:
			return String(v.get("zh_CN", v.get("en", "")))
		return String(v)


func _scan_cond(cond: Variant, read_flags: Dictionary) -> void:
	if not cond is Dictionary:
		return
	if cond.has("flag"):
		read_flags[String(cond["flag"])] = true
	for key in ["all", "any"]:
		if cond.get(key) is Array:
			for sub in cond[key]:
				_scan_cond(sub, read_flags)
	if cond.has("not"):
		_scan_cond(cond["not"], read_flags)


func _collect_strings(value: Variant, out: Array[String]) -> void:
	if value is String:
		out.append(value)
	elif value is Dictionary:
		for v in value.values():
			_collect_strings(v, out)
	elif value is Array:
		for item in value:
			_collect_strings(item, out)


func run() -> void:
	describe("v24-narrative-lint-and-continuity")
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/stories/manifest.json"))
	var triggers_doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/stories/triggers.json"))
	var floor_src := FileAccess.get_file_as_string("res://core/floor_director.gd")
	var set_flags := {}
	var read_flags := {}
	for trig in triggers_doc.get("triggers", []):
		_scan_cond(trig.get("condition", null), read_flags)

	var story_chars := {}
	var stories := {}
	for file_name in manifest.get("stories", []):
		var path := "res://data/stories/%s" % String(file_name)
		var raw := FileAccess.get_file_as_string(path)
		var story: Dictionary = JSON.parse_string(raw)
		var sid := String(story.get("id", ""))
		stories[sid] = story

		# 1. Zero fourth-wall / meta leaks.
		var lower_raw := raw.to_lower()
		for banned in BANNED_LEAKS:
			check(not raw.contains(banned) and not lower_raw.contains(banned),
				"no fourth-wall leak '%s' in %s" % [banned, sid])

		# 2. Collect flags, check canonical speakers, and scan text glyphs.
		var nodes: Dictionary = story.get("nodes", {})
		for nid in nodes:
			var node: Dictionary = nodes[nid]
			_scan_cond(node.get("show_if", null), read_flags)
			for tb in node.get("text_by_flag", []):
				_scan_cond(tb.get("condition", null), read_flags)
			for tb in node.get("text_blocks_by_flag", []):
				_scan_cond(tb.get("condition", null), read_flags)
			for ch in node.get("choices", []):
				_scan_cond(ch.get("condition", null), read_flags)
				for eff in ch.get("effects", []):
					if eff is Dictionary and eff.has("set_flag"):
						set_flags[String(eff["set_flag"])] = sid + "." + String(nid)
			var spk: Variant = node.get("speaker")
			if spk is Dictionary:
				var zh_spk := String(spk.get("zh_CN", ""))
				var en_spk := String(spk.get("en", ""))
				if zh_spk != "":
					check(zh_spk in CANONICAL_ZH, "canonical zh speaker '%s' in %s.%s" % [zh_spk, sid, nid])
				if en_spk != "":
					check(en_spk in CANONICAL_EN, "canonical en speaker '%s' in %s.%s" % [en_spk, sid, nid])
			var texts: Array[String] = []
			_collect_strings(node.get("text", ""), texts)
			for tb in node.get("text_by_flag", []):
				_collect_strings(tb.get("text", ""), texts)
			for tb in node.get("text_blocks_by_flag", []):
				_collect_strings(tb.get("text", ""), texts)
			for ch in node.get("choices", []):
				_collect_strings(ch.get("text", ""), texts)
			for s_text in texts:
				for idx in s_text.length():
					var cp := s_text.unicode_at(idx)
					check(cp <= 0xFFFF and cp != 0xFE0F and cp != 0x26A0 and cp != 0x26A1,
						"safe codepoint U+%X in %s.%s" % [cp, sid, nid])
					if (cp >= 0x0020 and cp <= 0x007E) or (cp >= 0x4E00 and cp <= 0x9FFF) \
							or (cp >= 0x3000 and cp <= 0x303F):
						story_chars[cp] = true

	# 3. Zero dead-end choice flags.
	var dead_flags: Array[String] = []
	for flag_name in set_flags:
		if not read_flags.has(flag_name) and not floor_src.contains('"%s"' % flag_name):
			dead_flags.append("%s (%s)" % [flag_name, set_flags[flag_name]])
	check(dead_flags.is_empty(), "all story choice flags are read somewhere: %s" % str(dead_flags))

	# 4. All 7 character side stories have protagonist dialogue, matching CG, and choices.
	for sid in SIDE_STORIES:
		var story: Dictionary = stories.get(sid, {})
		check(not story.is_empty(), "side story exists: " + sid)
		var hero_lines := 0
		var has_choice := false
		var found_cg := ""
		for node in story.get("nodes", {}).values():
			if node.get("character") == "protagonist" or str(node.get("speaker", "")).contains("{playerName}"):
				hero_lines += 1
			if node.get("type") == "choice":
				has_choice = true
			if String(node.get("cg", "")) != "":
				found_cg = String(node["cg"])
		check(hero_lines >= 2, "protagonist speaks in side story %s (%d)" % [sid, hero_lines])
		check(has_choice, "side story %s has player choice" % sid)
		eq(found_cg, SIDE_STORIES[sid], "side story %s matches expected CG" % sid)
		check(ResourceLoader.exists(found_cg), "CG plate exists: " + found_cg)

	# 5. Relative equity triggers (no false tilt/bailout on profitable low-cash presets).
	var host := _CraftHost.new()
	var svc := SmaStoryService.new()
	svc.setup(host)
	check(svc.load_content(), "story service loads for V24 runtime checks")
	for prior in ["opening", "first_trade", "day_one", "dividend", "rival_mania", "diversify"]:
		svc.seen[prior] = true
	host.preset_id = "bootstrap"
	host.initial_cash = 30000.0
	host.equity = 32000.0
	host.day = 3
	host.trades = 3
	svc.handle_event("day_closed", {})
	check(svc.active_id != "tilt_intervention" and svc.active_id != "bailout_rescue" \
			and not svc.queue.has("tilt_intervention") and not svc.queue.has("bailout_rescue"),
		"profitable $30k bootstrap does not falsely trigger tilt or bailout")

	host.equity = 28800.0 # -4% loss on $30k
	svc.handle_event("day_closed", {})
	eq(svc.active_id, "tilt_intervention", "$30k bootstrap -4% drawdown triggers tilt_intervention")
	svc.seen["tilt_intervention"] = true
	svc.active_id = ""
	svc.queue.clear()

	host.equity = 17100.0 # -43% loss on $30k
	svc.handle_event("day_closed", {})
	eq(svc.active_id, "bailout_rescue", "$30k bootstrap -43% drawdown triggers bailout_rescue")
	svc.active_id = ""

	# Standard $100k keeps exact legacy thresholds ($96,500 and $58,000).
	var std_host := _CraftHost.new()
	var std_svc := SmaStoryService.new()
	std_svc.setup(std_host)
	std_svc.load_content()
	for prior in ["opening", "first_trade", "day_one", "dividend", "rival_mania", "diversify"]:
		std_svc.seen[prior] = true
	std_host.initial_cash = 100000.0
	std_host.equity = 96500.0
	std_host.day = 3
	std_host.trades = 2
	std_svc.handle_event("day_closed", {})
	eq(std_svc.active_id, "tilt_intervention", "standard $100k triggers tilt at exact $96,500")
	std_svc.seen["tilt_intervention"] = true
	std_svc.active_id = ""
	std_svc.queue.clear()
	std_host.equity = 58000.0
	std_svc.handle_event("day_closed", {})
	eq(std_svc.active_id, "bailout_rescue", "standard $100k triggers bailout at exact $58,000")
	std_svc.active_id = ""
	std_svc.queue.clear()

	# 6. Continuity: returning Mr. Wang in client_trust & no same-day Gu Yan blowout double-fire.
	std_host.mandate_done = false
	std_svc.start_story("client_trust")
	var first_meet: String = std_svc.current_view().text
	std_svc.active_id = ""
	std_host.mandate_done = true
	std_svc.start_story("client_trust")
	var return_meet: String = std_svc.current_view().text
	check(first_meet != return_meet and not return_meet.is_empty(),
		"client_trust adapts when player already completed a mandate")
	std_svc.active_id = ""

	std_host.day = 12
	std_host.trades = 8
	std_host.gu_margin_called = true
	std_svc.handle_event("rival_margin_called", {})
	eq(std_svc.active_id, "rival_margin_call", "rival_margin_called starts rival_margin_call")
	std_svc.active_id = ""
	std_svc.handle_event("day_closed", {})
	check(std_svc.active_id != "leverage_night" and not std_svc.queue.has("leverage_night"),
		"leverage_night does not collide on the exact same day as rival_margin_call")

	# 7. Choice flag payoffs in epilogue, black_friday, and SmaFloorDirector.
	var ep_svc := SmaStoryService.new()
	ep_svc.setup(std_host)
	ep_svc.load_content()
	ep_svc.flags.merge({
		"bond_linlan_path": "boutique_steward",
		"bond_gu_path": "sharpe_duel",
		"bond_suhe_path": "lp_transparency",
		"bond_chen_path": "oos_friction",
		"bond_laochen_path": "margin_of_safety",
		"zhou_lesson": "buffer",
		"wang_followup": "referred",
		"bailout_choice": "grit",
	}, true)
	ep_svc.start_story("epilogue")
	var ep_texts: Array[String] = []
	for step in 40:
		if not ep_svc.is_active():
			break
		var view := ep_svc.current_view()
		ep_texts.append(String(view.text))
		if view.type == "choice":
			ep_svc.choose(0)
		else:
			ep_svc.advance()
	check(ep_texts.size() >= 10, "epilogue plays full choice-enriched arc")
	check(SmaFloorDirector.actor_dialogue("lin_lan", {"day": 10, "flags": ep_svc.flags}) != "floor.line.bell",
		"floor director reflects lin_lan bond choice")
	check(SmaFloorDirector.actor_dialogue("gu_yan", {"day": 10, "flags": ep_svc.flags}) != "floor.line.bell",
		"floor director reflects gu_yan bond choice")

	# 8. 100% bundled GB2312 pixel font coverage across all 37 story scripts.
	for font_path in [
		"res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf",
		"res://assets/fonts/fusion-pixel-10px-proportional-zh_hans.ttf",
	]:
		var font := load(font_path) as FontFile
		check(font != null, "story glyph check font loads: " + font_path)
		if font == null:
			continue
		var missing: Array[String] = []
		for cp in story_chars.keys():
			if not font.has_char(int(cp)):
				missing.append(String.chr(int(cp)))
		check(missing.is_empty(), "all 37 story chars exist in %s (missing: %s)" % [font_path, str(missing)])
