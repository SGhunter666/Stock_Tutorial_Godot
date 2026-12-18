extends "res://tests/test_base.gd"


class FakeHost:
	var cash := 100000.0
	var day := 0
	var trades := 0
	var cash_effects: Array = []
	var messages: Array = []
	var story_clients: Array = []
	var milestone_choices: Array = []
	var translations: Dictionary = {}

	func get_cash() -> float:
		return cash

	func get_equity() -> float:
		return cash

	func get_position_qty(_ticker: String) -> int:
		return 0

	func get_trade_count() -> int:
		return trades

	func get_day() -> int:
		return day

	var completed_units: Dictionary = {}
	var career_rank: int = 1
	var fund_active: bool = false
	var cleared := false

	func is_black_friday_complete() -> bool:
		return cleared

	var fund_drawdown: float = 0.0
	var rival_gu_ahead: bool = false
	var rival_gu_mc: bool = false

	func is_unit_complete(unit_id: String) -> bool:
		return bool(completed_units.get(unit_id, false))

	func get_career_rank() -> int:
		return career_rank

	func is_fund_active() -> bool:
		return fund_active

	func get_fund_drawdown() -> float:
		return fund_drawdown

	func is_rival_gu_ahead() -> bool:
		return rival_gu_ahead

	func is_rival_gu_margin_called() -> bool:
		return rival_gu_mc

	func story_add_cash(amount: float, memo: String) -> void:
		cash += amount
		cash_effects.append([amount, memo])

	func toast(message: String) -> void:
		messages.append(message)

	func story_add_fund_client(client_name: String, principal: float,
			tag: String = "", risk: String = "medium") -> void:
		story_clients.append([client_name, principal, tag, risk])

	func localize(value: Variant) -> String:
		if typeof(value) == TYPE_DICTIONARY:
			var table: Dictionary = value
			return String(table.get("zh_CN", table.get("en", "")))
		return String(translations.get(String(value), value))

	func story_apply_milestone_choice(id: String, choice: String) -> void:
		milestone_choices.append([id, choice])


func _make_service(host: FakeHost) -> SmaStoryService:
	var service := SmaStoryService.new()
	service.setup(host)
	check(service.load_content(), "story content loads")
	return service


func _advance_to_choice(service: SmaStoryService) -> Dictionary:
	for i in 12:
		if not service.is_active():
			break
		var view: Dictionary = service.current_view()
		if String(view.get("type", "")) == "choice":
			return view
		service.advance()
	return service.current_view()


func run() -> void:
	describe("story-load")
	var host := FakeHost.new()
	var service := _make_service(host)
	eq(service.stories.size(), 42, "main, side and Season 2 stories registered")
	eq(service.triggers.size(), 54, "trigger definitions registered")
	eq(service.characters.size(), 8, "eight character portraits registered")
	check(service.speaker_lookup.has("Lin Lan"), "english character alias registered")
	check(service.speaker_lookup.has("Mr. Wang"), "client character alias registered")
	for character_id in service.characters:
		check(ResourceLoader.exists(String(service.characters[character_id].get("portrait", ""))),
			"portrait asset exists: " + String(character_id))
		check(ResourceLoader.exists(String(service.characters[character_id].get("pixelPortrait", ""))),
			"pixel portrait asset exists: " + String(character_id))

	for id in ["ch1_wang_enters","ch2_old_fund_rumor","ch3_protagonist_past","ch3_storm_gathering","ch4_aftermath_verdict"]:
		var chapter:Dictionary = service.stories[id]
		check(chapter.nodes.has(chapter.start),"start "+id)
		for node in chapter.nodes.values():
			if node.type=="end": continue
			check(node.text.zh_CN!="" and node.text.en!="","bilingual "+id)
			check(chapter.nodes.has(node.next),"link "+id)
	for phrase in ["压力测试","情景推演","STRESS TEST","Scenario call"]:
		check(not str(service.stories.black_friday).contains(phrase),"immersive storm")
	var hero := _make_service(FakeHost.new())
	hero.start_story("ch1_wang_enters")
	hero.advance()
	eq(hero.current_view().character,"protagonist","hero portrait")
	var practicum := FakeHost.new()
	practicum.day=42
	practicum.cleared=true
	practicum.fund_active=true
	var live := _make_service(practicum)
	for trigger in live.triggers:
		if trigger.story not in ["graduation","graduation_unfunded","epilogue"]:
			live.seen[trigger.story]=true
	live.handle_event("day_closed")
	eq(live.active_id,"graduation","live track without u32")
	for i in 35:
		if live.active_id!="graduation": break
		if live.current_view().type=="choice": live.choose(0)
		else: live.advance()
	eq(live.active_id,"epilogue","live track farewell")
	check(not live.evaluate({"ending_id":"iron_guardian"}) and not live.evaluate({"origin_id":"finance_grad"}),"absent host API")
	var solo_host := FakeHost.new()
	solo_host.day=55
	solo_host.career_rank=5
	var solo_path := _make_service(solo_host)
	for trigger in solo_path.triggers:
		if trigger.story not in ["graduation","graduation_unfunded","epilogue"]:
			solo_path.seen[trigger.story]=true
	solo_path.seen.erase("black_friday")
	solo_path.handle_event("day_closed")
	check(not solo_path.seen.has("graduation_unfunded"),"no forced retirement")
	solo_path.set_flag("requestFinale",true)
	solo_path.handle_event("unit_completed")
	eq(solo_path.active_id,"graduation_unfunded","opt-in independent graduation")
	describe("story-opening")
	service.handle_event("game_new")
	check(service.is_active(), "new game starts the opening")
	var view := service.current_view()
	check(String(view.get("text", "")).contains("远望"), "opening text resolves zh_CN")
	eq(String(view.get("speaker", "")).contains("林岚"), true, "speaker resolves")
	eq(String(view.get("character", "")), "lin_lan", "opening resolves Lin Lan")
	eq(String(view.get("portrait", "")), "res://assets/portraits/lin_lan.jpg",
		"opening uses Lin Lan portrait")
	check(String(view.get("portraitColor", "")) != "", "speaker accent color resolves")
	view = _advance_to_choice(service)
	eq(String(view.get("type", "")), "choice", "opening reaches a choice")
	eq(view["choices"].size(), 2, "opening offers two choices")
	check(service.choose(0), "first choice accepted")
	eq(String(service.flags.get("path", "")), "value", "choice sets the path flag")
	for i in 8:
		if not service.is_active():
			break
		service.advance()
	check(not service.is_active(), "opening finishes")

	describe("story-system-speaker")
	var system_host := FakeHost.new()
	var system_service := _make_service(system_host)
	system_service.start_story("black_friday")
	var system_view: Dictionary = system_service.current_view()
	eq(String(system_view.get("portrait", "")), "", "system speaker has no portrait")
	eq(String(system_view.get("character", "")), "", "system speaker has no character")

	describe("story-trigger-once")
	service.handle_event("trade_filled", {"ticker": "APLA"})
	check(service.is_active(), "first fill triggers first_trade")
	eq(service.active_id, "first_trade", "correct story started")
	view = _advance_to_choice(service)
	eq(view["choices"].size(), 2, "value path shows its conditional choice plus the basic one")
	check(service.choose(0), "value choice accepted")
	for i in 8:
		if not service.is_active():
			break
		service.advance()
	service.handle_event("trade_filled", {"ticker": "APLA"})
	check(not service.is_active(), "once trigger does not replay")

	describe("story-conditions")
	var host2 := FakeHost.new()
	var service2 := _make_service(host2)
	service2.flags["path"] = "momentum"
	service2.start_story("first_trade")
	var momentum_view := _advance_to_choice(service2)
	eq(momentum_view["choices"].size(), 2, "momentum path also has two visible choices")
	eq(int(momentum_view["choices"][0]["index"]), 1, "value choice is filtered out")

	describe("story-day-condition")
	var host3 := FakeHost.new()
	var service3 := _make_service(host3)
	service3.handle_event("day_closed", {"day": 0})
	check(not service3.is_active(), "day trigger waits for day 1")
	host3.day = 1
	service3.handle_event("day_closed", {"day": 1})
	check(service3.is_active(), "day trigger fires on day 1")
	eq(service3.active_id, "day_one", "day-one story started")

	describe("story-effects")
	var host4 := FakeHost.new()
	var service4 := _make_service(host4)
	service4.stories["effect_test"] = {
		"id": "effect_test",
		"title": {"zh_CN": "效果测试", "en": "Effect test"},
		"start": "choice",
		"nodes": {
			"choice": {
				"type": "choice",
				"text": {"zh_CN": "接受", "en": "Accept"},
				"choices": [{
					"text": {"zh_CN": "领取补贴", "en": "Take the grant"},
					"next": "end",
					"effects": [
						{"set_flag": "paid", "value": true},
						{"add_cash": 250.0, "memo": "grant"},
						{"toast": {"zh_CN": "补贴到账", "en": "Grant received"}},
					],
				}],
			},
			"end": {"type": "end"},
		},
	}
	service4.start_story("effect_test")
	check(service4.choose(0), "effect choice accepted")
	eq(bool(service4.flags.get("paid", false)), true, "set_flag effect applied")
	approx(host4.cash, 100250.0, 0.001, "add_cash effect applied")
	eq(host4.messages.size(), 1, "toast effect forwarded to host")

	describe("story-persistence")
	var saved := service.to_dict()
	var host5 := FakeHost.new()
	var service5 := _make_service(host5)
	service5.from_dict(saved)
	eq(String(service5.flags.get("path", "")), "value", "flags survive restore")
	check(bool(service5.seen.get("opening", false)), "seen stories survive restore")
	eq(service5.stories.size(), 42, "stories are re-registered on load")

	describe("story-new-conditions")
	var host8 := FakeHost.new()
	var service8 := _make_service(host8)
	host8.completed_units["u5"] = true
	service8.handle_event("unit_completed", {"unit_id": "u5"})
	check(service8.is_active(), "unit_completed triggers dividend story")
	eq(service8.active_id, "dividend", "dividend story started")

	describe("story-unfunded-graduation")
	var host10 := FakeHost.new()
	var service10 := _make_service(host10)
	host10.completed_units["u32"] = true
	host10.fund_active = false
	service10.handle_event("unit_completed", {"unit_id": "u32"})
	check(service10.is_active(), "u32 without a fund triggers graduation")
	eq(service10.active_id, "graduation_unfunded", "unfunded graduation story started")
	var reached_epilogue := false
	for i in 10:
		if not service10.is_active():
			break
		if service10.active_id == "epilogue":
			reached_epilogue = true
			break
		var unfunded_view: Dictionary = service10.current_view()
		if String(unfunded_view.get("type", "")) == "choice":
			service10.choose(0)
		else:
			service10.advance()
	check(reached_epilogue, "unfunded graduation leads into the epilogue")

	var host11 := FakeHost.new()
	var service11 := _make_service(host11)
	host11.completed_units["u32"] = true
	host11.fund_active = true
	service11.handle_event("unit_completed", {"unit_id": "u32"})
	check(not service11.is_active(), "fund-active player does not get the unfunded branch")

	describe("story-graduation-priority")
	var host12 := FakeHost.new()
	var service12 := _make_service(host12)
	host12.completed_units["u32"] = true
	host12.fund_active = false
	service12.seen["black_friday"] = true
	service12.handle_event("unit_completed", {"unit_id": "u32"})
	eq(service12.active_id, "graduation", "fund-line graduation wins after Black Friday")
	check(not service12.queue.has("graduation_unfunded"),
		"unfunded graduation is not queued behind the fund graduation")

	describe("story-epilogue-manager")
	var host13 := FakeHost.new()
	var service13 := _make_service(host13)
	service13.flags["ending_path"] = "manager"
	service13.start_story("epilogue")
	var manager_view: Dictionary = _advance_to_choice(service13)
	var manager_visible := false
	for choice in manager_view["choices"]:
		if String(choice["text"]).contains("稳健掌舵人"):
			manager_visible = true
	check(manager_visible, "manager choice follows the graduation decision")

	describe("story-independent-ending")
	var host14 := FakeHost.new()
	var service14 := _make_service(host14)
	service14.flags["ending_path"] = "independent"
	service14.start_story("epilogue")
	var independent_view: Dictionary = _advance_to_choice(service14)
	var independent_visible := false
	var star_visible := false
	for choice in independent_view["choices"]:
		if String(choice["text"]).contains("独立交易员"):
			independent_visible = true
		if String(choice["text"]).contains("明星交易员"):
			star_visible = true
	check(independent_visible, "independent trader gets its own epilogue branch")
	check(not star_visible, "independent trader does not get the hedge-fund ending")

	describe("story-unfunded-choice")
	var host15 := FakeHost.new()
	var service15 := _make_service(host15)
	host15.completed_units["u32"] = true
	service15.handle_event("unit_completed", {"unit_id": "u32"})
	for i in 8:
		if not service15.is_active():
			break
		var unfunded_choice_view: Dictionary = service15.current_view()
		if String(unfunded_choice_view.get("type", "")) == "choice":
			service15.choose(1)
			break
		service15.advance()
	eq(String(service15.flags.get("ending_path", "")), "independent",
		"independent choice sets its own ending flag")

	describe("story-gate-ending")
	var host16 := FakeHost.new()
	var service16 := _make_service(host16)
	service16.flags["crisis_choice"] = "gate"
	service16.start_story("epilogue")
	var gate_view: Dictionary = _advance_to_choice(service16)
	var gate_visible := false
	for choice in gate_view["choices"]:
		if String(choice["text"]).contains("暂停赎回"):
			gate_visible = true
	check(gate_visible, "gate decision gets its own epilogue branch")

	describe("story-flag-text")
	var host17 := FakeHost.new()
	var service17 := _make_service(host17)
	service17.flags["option_style"] = "covered"
	service17.start_story("epilogue")
	service17.advance()
	var style_view: Dictionary = service17.current_view()
	check(String(style_view.get("text", "")).contains("收租"),
		"flag-specific epilogue text resolves")

	var host18 := FakeHost.new()
	var service18 := _make_service(host18)
	service18.start_story("epilogue")
	service18.advance()
	var default_view: Dictionary = service18.current_view()
	check(String(default_view.get("text", "")).contains("档案只记录"),
		"default epilogue text used when no flag matches")

	describe("story-client-subscription")
	var host19 := FakeHost.new()
	var service19 := _make_service(host19)
	service19.start_story("client_trust")
	var client_choice: Dictionary = _advance_to_choice(service19)
	eq(client_choice["choices"].size(), 2, "client trust offers two choices")
	service19.choose(0)
	eq(host19.story_clients.size(), 1, "high-trust choice subscribes the client")
	eq(String(host19.story_clients[0][0]), "王先生", "client name forwarded")
	approx(float(host19.story_clients[0][1]), 50000.0, 0.001, "principal forwarded")
	eq(String(host19.story_clients[0][2]), "client_trust", "client story tag forwarded")
	eq(String(host19.story_clients[0][3]), "low", "client risk profile forwarded")

	describe("story-epilogue-branching")
	var host9 := FakeHost.new()
	var service9 := _make_service(host9)
	service9.flags["ending_path"] = "manager"
	service9.flags["client_trust"] = "high"
	service9.flags["crisis_choice"] = "protect"
	service9.start_story("epilogue")
	check(service9.is_active(), "epilogue story starts")
	var epilogue_view := _advance_to_choice(service9)
	eq(String(epilogue_view.get("type", "")), "choice", "epilogue presents branch choice")
	check(epilogue_view["choices"].size() >= 2, "manager choice is available")

	describe("story-post-epilogue-guard")
	var host20 := FakeHost.new()
	host20.completed_units["u29"] = true
	host20.fund_active = true
	var service20 := _make_service(host20)
	service20.seen["client_trust"] = true
	service20.seen["epilogue"] = true
	service20.handle_event("unit_completed", {"unit_id": "u29"})
	check(not service20.is_active(), "crisis eve is blocked after the epilogue")

	var host21 := FakeHost.new()
	host21.completed_units["u31"] = true
	host21.fund_active = true
	var service21 := _make_service(host21)
	service21.seen["client_trust"] = true
	service21.seen["crisis_eve"] = true
	service21.seen["epilogue"] = true
	service21.handle_event("unit_completed", {"unit_id": "u31"})
	check(not service21.is_active(), "black friday is blocked after the epilogue")

	describe("story-low-trust-call")
	var host22 := FakeHost.new()
	var service22 := _make_service(host22)
	service22.flags["client_trust"] = "low"
	service22.start_story("black_friday")
	for i in 8:
		if String(service22.current_view().get("node_id", "")) == "mr_wang_call":
			break
		service22.advance()
	var low_view: Dictionary = service22.current_view()
	check(String(low_view.get("text", "")).contains("不会亏"),
		"low-trust client recalls the overpromise")

	var host23 := FakeHost.new()
	var service23 := _make_service(host23)
	service23.flags["client_trust"] = "high"
	service23.start_story("black_friday")
	for i in 8:
		if String(service23.current_view().get("node_id", "")) == "mr_wang_call":
			break
		service23.advance()
	var high_view: Dictionary = service23.current_view()
	check(String(high_view.get("text", "")).contains("两成"),
		"high-trust client recalls the honest disclosure")

	describe("story-career-ending-separation")
	var host24 := FakeHost.new()
	var service24 := _make_service(host24)
	service24.flags["ending_path"] = "mentor"
	service24.flags["crisis_choice"] = "attack"
	service24.start_story("epilogue")
	var career_view: Dictionary = _advance_to_choice(service24)
	var has_manager := false
	var has_star := false
	for choice in career_view["choices"]:
		var label := String(choice["text"])
		if label.contains("稳健掌舵人"):
			has_manager = true
		if label.contains("明星交易员"):
			has_star = true
	check(not has_manager, "manager file follows the manager ending path")
	check(not has_star, "star file follows the star ending path")

	describe("story-low-trust-manager-ending")
	var host25 := FakeHost.new()
	var service25 := _make_service(host25)
	service25.flags["ending_path"] = "manager"
	service25.flags["client_trust"] = "low"
	service25.start_story("epilogue")
	var manager_choice: Dictionary = _advance_to_choice(service25)
	var manager_index := -1
	for choice in manager_choice["choices"]:
		if String(choice["text"]).contains("稳健掌舵人"):
			manager_index = int(choice["index"])
	if manager_index >= 0:
		service25.choose(manager_index)
		var manager_low_view: Dictionary = service25.current_view()
		check(String(manager_low_view.get("text", "")).contains("没有寄过桂花茶"),
			"low-trust manager ending reflects the lost trust")
	else:
		check(false, "manager ending available for the manager path")

	describe("story-replay-readonly")
	var replay_host := FakeHost.new()
	var replay_service := _make_service(replay_host)
	replay_service.stories["replay_grant"] = {
		"id": "replay_grant",
		"title": {"zh_CN": "回放隔离测试", "en": "Replay isolation test"},
		"start": "choice",
		"nodes": {
			"choice": {
				"type": "choice",
				"text": {"zh_CN": "选择", "en": "Choose"},
				"choices": [{
					"text": {"zh_CN": "领奖励", "en": "Claim"},
					"next": "end",
					"effects": [
						{"set_flag": "replayed_flag", "value": true},
						{"add_cash": 500.0, "memo": "replay_grant"},
						{"toast": {"zh_CN": "不应弹出", "en": "Should not toast"}},
					],
				}],
			},
			"end": {"type": "end"},
		},
	}
	check(not replay_service.start_replay("replay_grant"), "unseen story cannot be replayed")
	replay_service.seen["replay_grant"] = true
	check(replay_service.start_replay("replay_grant"), "seen story opens in replay mode")
	eq(bool(replay_service.current_view().get("replay", false)), true, "replay view marks read-only")
	var replay_saved := replay_service.to_dict()
	eq(replay_saved.get("active", null), null, "active replay is not serialized to save")
	check(replay_service.choose(0), "replay choice advances cleanly")
	eq(bool(replay_service.flags.get("replayed_flag", false)), false, "replay does not mutate flags")
	approx(replay_host.cash, 100000.0, 0.001, "replay does not grant cash")
	eq(replay_host.messages.size(), 0, "replay does not emit effect toasts")
	eq(replay_service.history.size(), 0, "replay does not pollute story history")

	describe("story-multi-flag-blocks")
	var multi_host := FakeHost.new()
	var multi_service := _make_service(multi_host)
	multi_service.flags["option_style"] = "covered"
	multi_service.flags["income_style"] = "reinvest"
	multi_service.flags["risk_response"] = "cut"
	multi_service.start_story("epilogue")
	multi_service.advance()
	var multi_text := String(multi_service.current_view().get("text", ""))
	check(multi_text.contains("收租"), "multi-flag epilogue includes option_style block")
	check(multi_text.contains("复利"), "multi-flag epilogue includes income_style block")
	check(multi_text.contains("换成现金"), "multi-flag epilogue includes risk_response block")

	describe("story-beta19-dual-track-and-encounters")
	var dual_host := FakeHost.new()
	var dual_service := _make_service(dual_host)
	dual_service.seen["day_one"] = true
	dual_host.day = 4
	dual_host.trades = 2
	dual_service.handle_event("day_closed", {"day": 4})
	eq(dual_service.active_id, "dividend", "dual-track play unlocks dividend story without u5")

	var tilt_host := FakeHost.new()
	var tilt_service := _make_service(tilt_host)
	tilt_service.seen["day_one"] = true
	tilt_host.day = 3
	tilt_host.trades = 2
	tilt_host.cash = 94800.0
	tilt_service.handle_event("day_closed", {"day": 3})
	eq(tilt_service.active_id, "tilt_intervention", "drawdown triggers Su He coffee intervention")
	var tilt_choice := _advance_to_choice(tilt_service)
	eq(tilt_choice["choices"].size(), 2, "tilt intervention offers two recovery protocols")
	check(tilt_service.choose(0), "half-size recovery accepted")
	eq(String(tilt_service.flags.get("tilt_response", "")), "halve", "tilt_response flag recorded")

	var earn_host := FakeHost.new()
	var earn_service := _make_service(earn_host)
	for sid in ["day_one", "dividend", "rival_mania", "diversify", "research", "macro_shock"]:
		earn_service.seen[sid] = true
	earn_host.day = 15
	earn_host.trades = 3
	earn_service.handle_event("day_closed", {"day": 15})
	eq(earn_service.active_id, "earnings_paradox", "earnings season triggers beat-but-drop story")

	var wang_host := FakeHost.new()
	var wang_service := _make_service(wang_host)
	wang_service.seen["day_one"] = true
	wang_service.seen["client_trust"] = true
	wang_service.flags["client_trust"] = "high"
	wang_host.fund_active = true
	wang_host.day = 10
	wang_service.handle_event("day_closed", {"day": 10})
	eq(wang_service.active_id, "wang_letter", "active fund triggers Mr. Wang follow-up letter")
	var wang_choice := _advance_to_choice(wang_service)
	eq(wang_choice["choices"].size(), 2, "high-trust Mr. Wang letter unlocks Teacher Zhou referral")
	check(wang_service.choose(0), "referral subscription accepted")
	eq(wang_host.story_clients.size(), 1, "Teacher Zhou added to fund clients")
	eq(String(wang_host.story_clients[0][0]), "周老师", "referral client name matches")
	approx(float(wang_host.story_clients[0][1]), 30000.0, 0.001, "referral AUM matches")

	describe("rivals-and-dual-unlock")
	var acad_state := SmaAcademy.create_state()
	check(not SmaAcademy.is_tool_unlocked(acad_state, "order.limit", 0), "limit locked on day 0")
	check(SmaAcademy.is_tool_unlocked(acad_state, "order.limit", 2), "limit auto-unlocks on day 2")
	check(SmaAcademy.is_tool_unlocked(acad_state, "order.stop", 4), "stop auto-unlocks on day 4")
	check(SmaAcademy.is_tool_unlocked(acad_state, "trade.short", 8), "short auto-unlocks on day 8")
	check(SmaAcademy.is_tool_unlocked(acad_state, "options.trade", 12), "options auto-unlock on day 12")
	check(bool(SmaAcademy.market_lock_info(acad_state, "SLDY", "energy", false, 0).get("locked", false)),
		"energy locked on day 0")
	check(not bool(SmaAcademy.market_lock_info(acad_state, "SLDY", "energy", false, 4).get("locked", false)),
		"energy auto-unlocks on day 4")
	check(not bool(SmaAcademy.market_lock_info(acad_state, "MKT", "etf", true, 4).get("locked", false)),
		"ETFs auto-unlock on day 4")

	var ex := SmaExchange.new("rival-test-seed", 100000.0, 1.0)
	var board := SmaRivals.leaderboard(ex.state, ex.equity(), 100000.0)
	eq(board.size(), 4, "four traders in Farview Cohort Arena")
	var day0_iso := SmaCalendar.iso_date(0)
	for sym in ["NVDO", "CONB", "TSLO", "RDDX"]:
		var cs: Dictionary = ex.state["companies"][sym]
		var p0 := float(cs["last"])
		cs["series"]["daily"].append({"t": day0_iso, "o": p0, "h": p0, "l": p0 * 0.85, "c": p0 * 0.88, "v": 10000})
		cs["prevClose"] = p0 * 0.88
		cs["last"] = p0 * 0.88
	ex.state["dayIndex"] = 1
	var gu_crash := SmaRivals.gu_yan_snapshot(ex.state, 100000.0)
	check(bool(gu_crash.get("marginCalled", false)), "Gu Yan triggers margin call on -12% basket crash")
	approx(float(gu_crash.get("leverage", 0.0)), 0.85, 0.01, "Gu Yan leverage cut to 0.85x after blow-up")

	var rotation := SmaExchange.new("rival-rotation")
	var initial := SmaRivals.gu_yan_snapshot(rotation.state)
	approx(float(initial["returnPct"]), 0.0, 0.001, "flat opening marks grant Gu Yan no invisible return")
	for ticker: String in rotation.state["companies"]:
		var stock: Dictionary = rotation.state["companies"][ticker]
		var price := float(stock["last"])
		for day in SmaRivals.REBALANCE_DAYS:
			var close := price * 1.65 if ticker == "APLA" and day == SmaRivals.REBALANCE_DAYS - 1 else price
			stock["series"]["daily"].append({"d": SmaCalendar.iso_date(day), "c": close})
		stock["last"] = stock["series"]["daily"][-1]["c"]
	rotation.state["dayIndex"] = SmaRivals.REBALANCE_DAYS
	var rotated := SmaRivals.gu_yan_snapshot(rotation.state)
	check("APLA" not in initial["basket"] and "APLA" in rotated["basket"],
		"day-12 rotation selects today's strongest confirmed momentum")
	var cached: Dictionary = rotation.state["rivalCloseCache"]["frames"]["gu_yan"]
	var close_value := float(cached["equity"])
	rotation.state["companies"]["APLA"]["last"] *= 1.04
	check(float(SmaRivals.gu_yan_snapshot(rotation.state)["equity"]) > float(rotated["equity"]),
		"intraday update reprices the cached rotation basket")
	approx(float(cached["equity"]), close_value, 0.00001, "intraday prices do not rewrite closed net asset value")
	var loaded := SmaExchange.from_dict(JSON.parse_string(JSON.stringify(rotation.to_dict())))
	check(loaded != null and loaded.state["rivalCloseCache"]["frames"].has("gu_yan"),
		"the normalized closed rival frame survives save/load")

	describe("beta20-bailout-and-live-career")
	var bail_host := FakeHost.new()
	var bail_service := _make_service(bail_host)
	bail_service.seen["day_one"] = true
	bail_service.seen["tilt_intervention"] = true
	bail_host.day = 5
	bail_host.cash = 48000.0
	bail_service.handle_event("day_closed", {"day": 5})
	eq(bail_service.active_id, "bailout_rescue", "equity <= 58k triggers Farview bailout protocol")
	var bail_choice := _advance_to_choice(bail_service)
	eq(bail_choice["choices"].size(), 2, "bailout offers full restructure or iron-grit path")
	check(bail_service.choose(0), "restructure injection accepted")
	approx(bail_host.cash, 83000.0, 0.01, "+$35,000 recovery capital credited")
	eq(String(bail_service.flags.get("bailout_choice", "")), "restructure", "bailout_choice flag saved")

	var live_career := SmaCareer.create_state(0)
	var empty_acad := SmaAcademy.create_state()
	for target_rank in [2, 3, 4, 5]:
		var ctx := {
			"academy": empty_acad,
			"day": 20,
			"equity": 120000.0,
			"initialCash": 100000.0,
			"careerIncome": 0.0,
			"trades": 24,
			"optionTrades": 0,
			"futuresTrades": 0,
			"equityHistory": [],
			"challengesCompleted": [],
			"tickers": ["APLA", "NVDO"],
		}
		var prom := SmaCareer.promote(live_career, ctx, 20)
		check(bool(prom.get("ok", false)), "live-track promotes to rank %d without quizzes" % target_rank)
	eq(int(live_career["rank"]), 5, "live-track reaches Rank 5 Portfolio Manager")
	check(SmaFund.unlocked(live_career), "Rank 5 via live-track unlocks founding a Hedge Fund")

	var risk_def := SmaChallenges.by_id("riskManager")
	check(not SmaChallenges.is_unlocked(empty_acad, risk_def, 0), "riskManager locked on day 0 without u15")
	check(SmaChallenges.is_unlocked(empty_acad, risk_def, 6), "riskManager auto-unlocks on day 6")

	var next_nvdo := SmaEarnings.next_for_ticker("NVDO", 10)
	check(not next_nvdo.is_empty() and int(next_nvdo.get("daysUntil", -1)) >= 0,
		"next_for_ticker computes upcoming earnings countdown")

	_check_milestone_arcs()


func _check_milestone_arcs() -> void:
	describe("world-milestone-triggers")
	var host := FakeHost.new()
	var service := _make_service(host)
	var bear := SmaStoryService.BEAR_ARC
	var macro := SmaStoryService.MACRO_ARC
	var trophy := SmaStoryService.TROPHY_ARC
	var market := {"regime": "inflation", "policyRate": 4.2, "inflation": 3.8}
	var fund := {"status": "active", "clients": [{"request": {"reason": "bearMarket"}}]}
	service.observe_bear_wave(28, fund, true)
	service.observe_macro_shift(28, "inflation", market)
	service.observe_season_award(28, false, {"rank": 4, "trophyCount": 1})
	service.observe_season_award(29, false, {"rank": 2, "trophyCount": 0})
	service.observe_season_award(30, true, {"rank": 2, "trophyCount": 1})
	check(not service.start_pending_milestone(), "ongoing wave, unchanged regime, and non-first podium do not trigger")
	service.observe_bear_wave(30, {"status": "closed"}, true, [{"type": "bearWaveShielded"}])
	check(not service.flags.has(bear), "closed fund cannot survive a wave")
	var disarmed := _make_service(host)
	disarmed.observe_bear_wave(32, {"status": "active", "clients": []}, false, [{"type": "bearWaveShielded"}])
	eq(disarmed.flags.get(bear, {}).get("day"), 32, "shielded wave qualifies immediately")
	fund["clients"][0]["request"] = null
	service.observe_bear_wave(31, fund, true)
	service.observe_macro_shift(31, "neutral", market)
	service.observe_season_award(31, false, {"rank": 3, "trophyCount": 1})
	service.observe_macro_shift(32, "neutral", {"regime": "slowdown", "policyRate": 1.6, "inflation": 1.3})
	eq(service.flags.get(macro, {}).get("context"), market, "queued macro data preserves the first transition")
	var slowdown := _make_service(host)
	slowdown.observe_macro_shift(32, "inflation", {"regime": "slowdown", "policyRate": 1.6, "inflation": 1.3})
	check(slowdown.flags.has(macro), "a shift into slowdown also qualifies")
	service.start_story("day_one")
	check(not service.start_pending_milestone() and service.queue.is_empty(), "milestones wait behind normal dialogue")
	for step in 12:
		if service.is_active():
			if service.current_view()["type"] == "choice":
				service.choose(0)
			else:
				service.advance()
	check(not service.is_active(), "normal dialogue finishes independently")
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(service.to_dict()))
	for locale in ["zh_CN", "en"]:
		describe("world-milestone-content-" + locale)
		host.translations = JSON.parse_string(FileAccess.get_file_as_string("res://locales/%s.json" % locale))
		var restored := _make_service(host)
		restored.from_dict(snapshot.duplicate(true))
		var branch := 0 if locale == "zh_CN" else 1
		var choices_by_arc := {bear: ["lp_letter", "stress_data"], macro: ["compare_yields", "hedge_plan"],
			trophy: ["research", "team_dinner"]}
		for id in [bear, macro, trophy]:
			check(restored.start_pending_milestone(), "saved queued milestone starts: " + id)
			eq(restored.active_id, id, "expected milestone activates")
			for step in 4:
				var line := restored.current_view()
				check(line["type"] == "line" and line["character"] != "", "identified speaker for each line")
				check(not String(line["text"]).is_empty() and not String(line["text"]).begins_with("story.")
					and not String(line["title"]).begins_with("story."), "title and line are translated")
				restored.advance()
			var decision := restored.current_view()
			eq(decision["choices"].size(), 2, "milestone has exactly two choices")
			for option in decision["choices"]:
				check(not String(option["text"]).begins_with("story."), "choice is translated")
			check(restored.choose(branch), "milestone decision accepted")
			var last_choice: Array = [] if host.milestone_choices.is_empty() else host.milestone_choices[-1]
			eq(last_choice, [id, choices_by_arc[id][branch]], "expected effect reaches host")
			var reply := restored.current_view()
			check(not String(reply["text"]).begins_with("story."), "decision response is translated")
			restored.advance()
		var completed := _make_service(host)
		completed.from_dict(JSON.parse_string(JSON.stringify(restored.to_dict())))
		completed.observe_bear_wave(40, fund, true)
		completed.observe_macro_shift(40, "neutral", market)
		completed.observe_season_award(40, false, {"rank": 1, "trophyCount": 1})
		check(not completed.start_pending_milestone(), "completed flags prevent all three repeats after load")
		for id in [bear, macro, trophy]:
			check(not completed.start_story(id), "normal entry cannot reopen completed milestone")
		var effect_count := host.milestone_choices.size()
		check(completed.start_replay(trophy), "completed milestone is replayable")
		_advance_to_choice(completed)
		check(completed.choose(1 - branch), "alternate decision is readable in replay")
		eq(host.milestone_choices.size(), effect_count, "replay cannot grant rewards")
