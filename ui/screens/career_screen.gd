## Career screen: rank ladder, promotion requirements, research tasks, report
## submission, performance reviews, certificates and salary status.
class_name SmaCareerScreen
extends SmaScreen

var _scroll: ScrollContainer
var _body: VBoxContainer
var _active_tab := "promotion"
var _drafts: Dictionary = {}


var _mobile_layout := false


func set_mobile_layout(enabled: bool) -> void:
	if enabled == _mobile_layout:
		return
	_mobile_layout = enabled
	if built and visible:
		refresh("layout")


func _build() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var root := SmaKit.vbox(10)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_scroll = SmaKit.scroll()
	root.add_child(_scroll)
	_body = SmaKit.vbox(12)
	_scroll.add_child(_body)


func refresh(reason: String = "") -> void:
	_refresh_page(reason)
	SmaKit.mobile_page(self, _mobile_layout)


func _refresh_page(_reason: String) -> void:
	if not built:
		return
	var saved_scroll := _scroll.scroll_vertical if _scroll != null else 0
	SmaKit.clear_children(_body)
	if game == null or not game.started:
		return
	var data: Dictionary = game.career_progress()
	_render_header(data)
	_render_wallet(data)
	_render_stats(data)
	_render_tabs()
	match _active_tab:
		"tasks":
			_render_practical_tasks()
			_render_tasks(data)
			_render_reports(data)
		"certs":
			_render_certificates(data)
			_render_ladder(data)
		"legacy":
			_render_legacy()
		_:
			_render_current(data)
			_render_evaluations(data)
	_body.add_child(SmaKit.muted(I18n.t("career.note"), 10))
	_restore_scroll.call_deferred(saved_scroll)


func _restore_scroll(pos: int) -> void:
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = pos


func _render_tabs() -> void:
	var row := SmaKit.flow(6)
	var group := ButtonGroup.new()
	for spec in [
		["promotion", "career.tab.promotion"],
		["tasks", "career.tab.tasks"],
		["certs", "career.tab.certs"],
		["legacy", "career.tab.legacy"],
	]:
		var tab_id := String(spec[0])
		var btn := SmaKit.toggle(I18n.t(String(spec[1])), group)
		btn.button_pressed = _active_tab == tab_id
		btn.pressed.connect(func():
			_active_tab = tab_id
			if is_instance_valid(_scroll):
				_scroll.scroll_vertical = 0
			refresh("tab"))
		row.add_child(btn)
	_body.add_child(row)


func _render_header(data: Dictionary) -> void:
	var header := SmaKit.adaptive_stack(_mobile_layout, 10)
	var titles := SmaKit.vbox(2)
	titles.add_child(SmaKit.label(I18n.t("career.title"), 20))
	var subtitle := SmaKit.muted(I18n.t("career.subtitle"), 12)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(subtitle)
	header.add_child(titles)
	if not _mobile_layout:
		header.add_child(SmaKit.hspacer())
	header.add_child(SmaKit.label(I18n.t(String(data["rank"]["titleKey"])), 12,
		SmaUiTheme.speaker_color(SmaUiTheme.ACCENT)))
	_body.add_child(header)

	var dossier := SmaKit.card(10)
	dossier.name = "CareerDossierCard"
	var d_row := SmaKit.adaptive_stack(_mobile_layout, 10)
	dossier.add_child(d_row)
	var ready_now := bool(data.get("ready", false))
	var id_box := SmaKit.hbox(10)
	id_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_box.add_child(SmaKit.cast_portrait("protagonist", "praise" if ready_now else "focus", 48))
	var id_meta := SmaKit.vbox(3)
	id_meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rank_num := int(data.get("rank", {}).get("number", 1))
	id_meta.add_child(SmaKit.wrapped("%s · %s" % [
		game.display_player_name(), I18n.t("career.rankLabel", {"number": rank_num})
	], 14, SmaUiTheme.speaker_color(SmaUiTheme.GOLD)))
	var badge := SmaKit.wrapped(I18n.t("trait."+game.protagonist_origin()),12,SmaUiTheme.speaker_color(SmaUiTheme.ACCENT))
	badge.name = "OriginTrait"
	id_meta.add_child(badge)
	var rules := SmaKit.wrapped(I18n.t("rules."+game.career.presetId),12,SmaUiTheme.speaker_color(SmaUiTheme.INFO))
	rules.name = "RunRules"
	id_meta.add_child(rules)
	var checks: Array = data["requirements"]
	# Live trading can also qualify the player for promotion.
	if ready_now and not data["academicReady"]:
		checks = data["liveTrack"]["checks"]
	var done_checks := 0
	for chk in checks:
		if typeof(chk) == TYPE_DICTIONARY and bool(chk.get("done", false)):
			done_checks += 1
	var pct := 1.0 if checks.is_empty() else float(done_checks) / float(checks.size())
	var rank_bar := SmaKit.pressure_bar(pct, SmaUiTheme.GOLD if ready_now else SmaUiTheme.ACCENT, SmaUiTheme.BORDER)
	rank_bar.name = "CareerRankBar"
	id_meta.add_child(rank_bar)
	id_box.add_child(id_meta)
	d_row.add_child(id_box)

	var coach_key := "career.coach.ready" if ready_now else ("career.coach.max" if checks.is_empty() else "career.coach.climb")
	var coach := SmaKit.coach_strip("lin_lan", "praise" if (ready_now or checks.is_empty()) else "focus",
		I18n.t(coach_key, {"done": done_checks, "total": maxi(1, checks.size())}), 40)
	coach.name = "CareerCoachStrip"
	coach.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_row.add_child(coach)
	_body.add_child(dossier)


func _render_stats(data: Dictionary) -> void:
	var grid := GridContainer.new()
	grid.columns = 2 if _mobile_layout else 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_child(_stat("career.currentRank", I18n.t(String(data["rank"]["titleKey"])),
		I18n.t("career.rankLabel", {"number": int(data["rank"]["number"])})))
	grid.add_child(_stat("career.salaryLabel",
		SmaFormat.money(float(data["salary"])) if float(data["salary"]) > 0.0
			else I18n.t("career.noSalary"),
		I18n.t("career.salaryIn", {"days": int(data["daysToSalary"])})
			if int(data["daysToSalary"]) >= 0 else I18n.t("career.noSalarySub")))
	grid.add_child(_stat("career.careerIncome", SmaFormat.money(float(data["careerIncome"])),
		I18n.t("career.careerIncomeSub")))
	grid.add_child(_stat("career.xpLabel", SmaFormat.num(float(game.academy.get("xp", 0)), 0),
		I18n.t("career.xpSub")))
	_body.add_child(grid)


func _render_wallet(data: Dictionary) -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	var wallet: Dictionary = game.wallet
	var line := SmaKit.flow(8)
	line.add_child(SmaKit.label(I18n.t("wallet.cashLine", {
		"value": SmaFormat.money(float(wallet["cash"]))}), 16, SmaUiTheme.GOLD))
	line.add_child(SmaKit.label(I18n.t("wallet.rentDebt", {
		"rent": SmaFormat.money(float(wallet["monthlyRent"])),
		"debt": SmaFormat.money(float(wallet["debt"]))}), 11, SmaUiTheme.MUTED))
	box.add_child(line)
	var evaluations: Array = data["evaluations"]
	if not evaluations.is_empty():
		var result: Dictionary = evaluations[0]
		var grade := String(result["grade"])
		var details := SmaKit.label(I18n.t("wallet.result", {
			"date": SmaCalendar.iso_date(int(result["day"])), "grade": grade,
			"score": int(result["score"]),
		}), 13, SmaUiTheme.POSITIVE if grade in ["S", "A", "B"] else SmaUiTheme.WARNING)
		details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(details)
	var review: Dictionary = game.career["riskReview"]
	var status := String(review["status"])
	if status != "normal":
		var note := SmaKit.label(I18n.t("wallet.review%s" % status.capitalize()), 12, SmaUiTheme.WARNING)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(note)
	if status == "pending":
		var actions := SmaKit.flow(6)
		actions.add_child(SmaKit.button(I18n.t("wallet.restart"), func():
			game.resolve_career_review(false), true))
		actions.add_child(SmaKit.button(I18n.t("wallet.retire"), func():
			if game.resolve_career_review(true):
				var main := get_tree().get_first_node_in_group("main")
				if main != null:
					main.open_poster()))
		box.add_child(actions)
	var ledger: Array = wallet["ledger"]
	if not ledger.is_empty():
		var recent := SmaKit.flow(5)
		for entry: Dictionary in ledger.slice(0, 3):
			recent.add_child(SmaKit.badge(I18n.t("wallet.entry", {
				"kind": I18n.t("wallet.ledger." + String(entry["kind"])),
				"amount": SmaFormat.signed_money(float(entry["amount"])),
			}), SmaUiTheme.PANEL_ALT, SmaKit.value_color(float(entry["amount"]))))
		box.add_child(recent)
	_body.add_child(card)


func _stat(label_key: String, value: String, sub: String) -> PanelContainer:
	var card := SmaKit.card(10)
	var box := SmaKit.vbox(2)
	card.add_child(box)
	box.add_child(SmaKit.caption(I18n.t(label_key)))
	box.add_child(SmaKit.label(value, 15))
	box.add_child(SmaKit.muted(sub, 10))
	return card


func _render_current(data: Dictionary) -> void:
	var rank: Dictionary = data["rank"]
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(7)
	card.add_child(box)
	var head := SmaKit.adaptive_stack(_mobile_layout, 8)
	head.add_child(SmaKit.label(I18n.t("career.currentTitle"), 15))
	if not _mobile_layout:
		head.add_child(SmaKit.hspacer())
	var next: Dictionary = data["next"]
	head.add_child(SmaKit.muted(I18n.t("career.nextRankLabel") + ": " + (
		I18n.t(String(next["titleKey"])) if not next.is_empty()
			else I18n.t("career.maxRank")), 11))
	box.add_child(head)
	var description := SmaKit.muted(I18n.t(String(rank["descKey"])), 11)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(description)

	var requirements: Array = data["requirements"]
	if requirements.is_empty():
		box.add_child(SmaKit.muted(I18n.t("career.maxRankText"), 11))
	for requirement in requirements:
		var row := SmaKit.vbox(2)
		var line := SmaKit.adaptive_stack(_mobile_layout, 8)
		var done := bool(requirement["done"])
		line.add_child(SmaKit.label("◆" if done else "○", 12,
			SmaUiTheme.POSITIVE if done else SmaUiTheme.DIM))
		line.add_child(SmaKit.label(_requirement_label(requirement), 12,
			SmaUiTheme.TEXT if done else SmaUiTheme.MUTED))
		if not _mobile_layout:
			line.add_child(SmaKit.hspacer())
		line.add_child(SmaKit.muted(_requirement_value(requirement), 11))
		row.add_child(line)
		var bar := ProgressBar.new()
		bar.max_value = 100.0
		bar.value = float(requirement["pct"])
		bar.show_percentage = false
		bar.custom_minimum_size.y = 4
		row.add_child(bar)
		box.add_child(row)

	var live_track: Dictionary = data.get("liveTrack", {})
	if bool(live_track.get("available", false)):
		box.add_child(SmaKit.separator())
		var lt_head := SmaKit.adaptive_stack(_mobile_layout, 8)
		var lt_done := bool(live_track.get("done", false))
		lt_head.add_child(SmaKit.label(I18n.t("career.liveTrack.title"), 13,
			SmaUiTheme.POSITIVE if lt_done else SmaUiTheme.GOLD))
		if not _mobile_layout:
			lt_head.add_child(SmaKit.hspacer())
		lt_head.add_child(SmaKit.caption(I18n.t("career.liveTrack.badgeReady" if lt_done
			else "career.liveTrack.badgeAlt")))
		box.add_child(lt_head)
		for check in live_track.get("checks", []):
			var ck_kind := String(check.get("kind", ""))
			var ck_done := bool(check.get("done", false))
			var ck_line := SmaKit.adaptive_stack(_mobile_layout, 8)
			ck_line.add_child(SmaKit.label("◆" if ck_done else "○", 12,
				SmaUiTheme.POSITIVE if ck_done else SmaUiTheme.DIM))
			var ck_lbl := I18n.t("career.req.equity", {"value": SmaFormat.money(float(check["target"]))}) \
				if ck_kind == "equity" else I18n.t("career.liveTrack.%s" % ck_kind, {
					"target": int(check["target"]),
				})
			ck_line.add_child(SmaKit.label(ck_lbl, 12,
				SmaUiTheme.TEXT if ck_done else SmaUiTheme.MUTED))
			if not _mobile_layout:
				ck_line.add_child(SmaKit.hspacer())
			var ck_val := "%s / %s" % [SmaFormat.money(float(check["current"])), SmaFormat.money(float(check["target"]))] \
				if ck_kind == "equity" else "%d / %d" % [int(check["current"]), int(check["target"])]
			ck_line.add_child(SmaKit.muted(ck_val, 11))
			box.add_child(ck_line)

	var actions := SmaKit.adaptive_row(_mobile_layout, 8)
	if not next.is_empty():
		var button := SmaKit.button(I18n.t("career.promote", {
			"rank": I18n.t(String(next["titleKey"])),
		}), _promote, true)
		button.disabled = not bool(data["ready"])
		actions.add_child(button)
	else:
		actions.add_child(SmaKit.label(I18n.t("career.maxRankReached"), 11,
			SmaUiTheme.POSITIVE))
	box.add_child(actions)
	box.add_child(SmaKit.muted(I18n.t("career.promoteHint"), 10))
	_body.add_child(card)


func _requirement_label(requirement: Dictionary) -> String:
	var kind := String(requirement["kind"])
	var raw: Dictionary = requirement["requirement"]
	match kind:
		"unit":
			var unit := SmaCareer.requirement_unit(raw)
			return I18n.t("career.req.unit", {"unit": I18n.t(String(unit.get("titleKey", "")))})
		"demo":
			return I18n.t("career.req.demo", {"demo": I18n.t("demo.%s.title" % String(raw.get("demoId", "")))})
		"challenge":
			var challenge := SmaCareer.requirement_challenge(raw)
			return I18n.t("career.req.challenge", {
				"challenge": I18n.t(String(challenge.get("titleKey", ""))),
			})
		"equity":
			return I18n.t("career.req.equity", {
				"value": SmaFormat.money(float(raw.get("target", 0.0))),
			})
		_:
			return I18n.t("career.req.%s" % kind, {"target": int(requirement["target"])})


func _requirement_value(requirement: Dictionary) -> String:
	var kind := String(requirement["kind"])
	var current := minf(float(requirement["rawCurrent"]), float(requirement["target"]))
	var target := float(requirement["target"])
	if kind == "equity":
		return "%s / %s" % [SmaFormat.money(current), SmaFormat.money(target)]
	return I18n.t("career.progressValue", {
		"current": SmaFormat.num(current, 0), "target": SmaFormat.num(target, 0),
	})


func _promote() -> void:
	game.promote_career()
	refresh()


func _render_practical_tasks() -> void:
	var tasks: Array = game.career_practical_tasks()
	if tasks.is_empty():
		return
	var card := SmaKit.card(10)
	card.name = "CareerPracticalTasks"
	var body := SmaKit.vbox(6)
	card.add_child(body)
	body.add_child(SmaKit.label(I18n.t("career.practical.title"), 15, SmaUiTheme.ACCENT))
	for task: Dictionary in tasks:
		var id := String(task["id"])
		var status := String(task["status"])
		var target: Dictionary = task["target"]
		var tile := SmaKit.card(7)
		tile.name = "CareerPractical_" + id
		var box := SmaKit.vbox(3)
		tile.add_child(box)
		var head := SmaKit.flow(5)
		head.add_child(SmaKit.label(I18n.t("career.practical.%s.title" % id), 13))
		head.add_child(SmaKit.label(I18n.t("career.practical.status." + status), 11,
			SmaUiTheme.POSITIVE if status != "available" else SmaUiTheme.INFO))
		box.add_child(head)
		var detail := SmaKit.muted(I18n.t("career.practical.%s.desc" % id), 11)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(detail)
		var reward := SmaKit.muted(I18n.t("career.practical.reward", {
			"cash": SmaFormat.money(float(task["rewardCash"]), 0), "xp": task["rewardXp"],
			"points": task["discipline"],
		}), 11)
		reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(reward)
		if status == "completed":
			var claim := SmaKit.button(I18n.t("career.practical.claim"), game.claim_career_practical_task.bind(id), true)
			claim.name = "CareerPracticalClaim_" + id
			var row := SmaKit.flow(5)
			row.add_child(claim)
			box.add_child(row)
		elif status == "available" and target.has("page"):
			var go := SmaKit.button(I18n.t("career.practical.open." + String(target["page"])),
				_open_practical_target.bind(target))
			go.name = "CareerPracticalOpen_" + id
			var row := SmaKit.flow(5)
			row.add_child(go)
			box.add_child(row)
		elif status == "available" and target.has("hint"):
			var hint := SmaKit.muted(I18n.t(target["hint"]), 11)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		body.add_child(tile)
	_body.add_child(card)


func _open_practical_target(target: Dictionary) -> void:
	var main := get_tree().get_first_node_in_group("main") as SmaMain
	if main == null:
		return
	match String(target["page"]):
		"options":
			main._screens["options"].select_protective_put(String(target["ticker"]))
			main.open_ticker(String(target["ticker"]), "options")
		"multiasset":
			main._screens["multiasset"].select_macro_hedge_asset(String(target["assetId"]))
			main.navigate("multiasset")
		"fund":
			main._screens["fund"].select_hedge_tab(String(target.get("assetId", "")))
			main.navigate("fund")
		"trade":
			main.open_ticker(String(target["ticker"]))


func _render_tasks(data: Dictionary) -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(7)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("career.tasksTitle"), 15))
	box.add_child(SmaKit.muted(I18n.t("career.tasksSubtitle", {
		"active": int(data["activeTasks"]), "available": int(data["availableTasks"]),
	}), 11))
	var res_bonus := int(game.office_perks().get("researchBonusPct", 0))
	if res_bonus > 0:
		var res_sources: Array = game.office_perk_sources().get("researchBonusPct", [])
		var wrap := SmaKit.vbox(2)
		wrap.name = "CareerResearchBonus"
		var row := SmaKit.flow(6)
		var has_globe := bool(game.office_perks().get("hasMacroGlobe", false))
		row.add_child(SmaKit.badge(
			I18n.t("office.perkBarResearch", {"pct": res_bonus}),
			SmaUiTheme.PANEL_ALT, SmaUiTheme.GOLD if has_globe else SmaUiTheme.POSITIVE))
		wrap.add_child(row)
		var src_txt := SmaKit.format_perk_sources(res_sources)
		if src_txt != "":
			var src_lbl := SmaKit.muted(I18n.t("office.source.inline", {"sources": src_txt}), 10)
			src_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			wrap.add_child(src_lbl)
		box.add_child(wrap)
	var tasks: Array = data["tasks"].duplicate(true)
	tasks.reverse()
	if tasks.is_empty():
		box.add_child(SmaKit.muted(I18n.t("career.tasksEmpty"), 12))
	for task in tasks.slice(0, 6):
		box.add_child(_task_entry(task))
	_body.add_child(card)


func _task_entry(task: Dictionary) -> PanelContainer:
	var status := String(task["status"])
	var card := SmaKit.card(9)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	var head := SmaKit.adaptive_stack(_mobile_layout, 8)
	var titles := SmaKit.vbox(1)
	titles.add_child(SmaKit.label(I18n.t(String(task["titleKey"])), 13))
	titles.add_child(SmaKit.muted(I18n.t(String(task["descKey"]), {
		"ticker": String(task["ticker"]),
	}), 11))
	head.add_child(titles)
	if not _mobile_layout:
		head.add_child(SmaKit.hspacer())
	head.add_child(SmaKit.label(I18n.t("career.task.status.%s" % status), 11,
		SmaUiTheme.MUTED))
	box.add_child(head)
	box.add_child(SmaKit.muted(I18n.t("career.task.deadline", {
		"day": SmaCalendar.iso_date(int(task["deadlineDay"])),
	}) + " · " + I18n.t("career.task.rewardXp", {"xp": int(task["rewardXp"])})
		+ " · " + I18n.t("career.task.rewardCash", {
			"cash": SmaFormat.money(float(task["rewardCash"])),
		}), 10))
	if status == "available":
		box.add_child(SmaKit.button(I18n.t("career.task.accept"),
			_accept_task.bind(String(task["id"])), true))
	elif status == "active":
		box.add_child(_report_form(task))
	elif status == "completed" and task.get("reportId", null) != null:
		var report := _find_report(String(task["reportId"]))
		if not report.is_empty():
			box.add_child(SmaKit.label(I18n.t("career.task.completedScore", {
				"grade": String(report["grade"]), "score": int(report["score"]),
			}), 11, SmaUiTheme.POSITIVE))
	return card


func _find_report(report_id: String) -> Dictionary:
	for report in game.career.get("reports", []):
		if String(report.get("id", "")) == report_id:
			return report
	return {}


func _accept_task(task_id: String) -> void:
	game.accept_research_task(task_id)
	refresh()


func _report_form(task: Dictionary) -> VBoxContainer:
	var box := SmaKit.vbox(5)
	var task_id := String(task["id"])
	var draft: Dictionary = _drafts.get(task_id, {})
	var context_data: Dictionary = game.career_report_context(task_id)
	var last := float(context_data.get("last", 0.0))
	if draft.is_empty():
		draft = {
			"thesis": 0, "conviction": 2, "target": maxf(0.01, last * 1.05),
			"summary": "",
		}
		_drafts[task_id] = draft

	var row := SmaKit.adaptive_stack(_mobile_layout, 10)
	var thesis_box := SmaKit.vbox(1)
	thesis_box.add_child(SmaKit.caption(I18n.t("career.report.thesis")))
	var thesis := OptionButton.new()
	for key in ["bull", "bear", "neutral"]:
		thesis.add_item(I18n.t("career.report.%s" % key))
	thesis.selected = int(draft["thesis"])
	thesis_box.add_child(thesis)
	row.add_child(thesis_box)

	var conviction_box := SmaKit.vbox(1)
	conviction_box.add_child(SmaKit.caption(I18n.t("career.report.conviction")))
	var conviction := OptionButton.new()
	for value in [1, 2, 3, 4, 5]:
		conviction.add_item(I18n.t("career.report.convictionValue", {"value": value}))
	conviction.selected = int(draft["conviction"]) - 1
	conviction_box.add_child(conviction)
	row.add_child(conviction_box)

	var target_box := SmaKit.vbox(1)
	target_box.add_child(SmaKit.caption(I18n.t("career.report.target")))
	var target := SpinBox.new()
	target.min_value = 0.01
	target.max_value = 1000000
	target.step = 0.01
	target.value = float(draft["target"])
	target.custom_minimum_size.x = 130
	target_box.add_child(target)
	row.add_child(target_box)
	box.add_child(row)

	box.add_child(SmaKit.caption(I18n.t("career.report.summary")))
	var summary := TextEdit.new()
	summary.custom_minimum_size.y = 80
	summary.text = String(draft["summary"])
	summary.placeholder_text = I18n.t("career.report.summaryHint")
	box.add_child(summary)
	box.add_child(SmaKit.muted(I18n.t("career.report.summaryNote", {"min": 40}), 10))

	var actions := SmaKit.adaptive_row(_mobile_layout, 8)
	var submit := SmaKit.button(I18n.t("career.report.submit"), Callable(), true)
	submit.pressed.connect(func():
		_drafts[task_id] = {
			"thesis": thesis.selected,
			"conviction": conviction.selected + 1,
			"target": target.value,
			"summary": summary.text,
		}
		game.submit_investment_report({
			"taskId": task_id,
			"thesis": ["bull", "bear", "neutral"][thesis.selected],
			"conviction": conviction.selected + 1,
			"targetPrice": target.value,
			"summary": summary.text,
		})
		refresh())
	actions.add_child(submit)
	box.add_child(actions)
	return box


func _render_reports(data: Dictionary) -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("career.reportsTitle"), 15))
	var reports: Array = data["reports"]
	box.add_child(SmaKit.muted(I18n.t("career.reportsSubtitle", {
		"passed": int(data["passedReports"]), "total": reports.size(),
	}), 11))
	if reports.is_empty():
		box.add_child(SmaKit.muted(I18n.t("career.reportsEmpty"), 12))
	else:
		box.add_child(SmaKit.header_row(
			["career.report.day", "career.report.ticker", "career.report.thesis",
				"career.report.target", "career.report.grade", "career.report.score"],
			[1.0, 0.8, 0.9, 1.0, 0.7, 0.7],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT]))
		for report in reports.slice(0, 8):
			box.add_child(SmaKit.data_row([
				SmaCalendar.iso_date(int(report["day"])), String(report["ticker"]),
				I18n.t("career.report.%s" % String(report["thesis"])),
				SmaFormat.money(float(report["targetPrice"])), String(report["grade"]),
				SmaFormat.num(float(report["score"]), 0),
			], [1.0, 0.8, 0.9, 1.0, 0.7, 0.7]))
	_body.add_child(card)


func _render_evaluations(data: Dictionary) -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("career.evalsTitle"), 15))
	var evaluations: Array = data["evaluations"]
	if evaluations.is_empty():
		box.add_child(SmaKit.muted(I18n.t("career.evalsEmpty"), 12))
	else:
		box.add_child(SmaKit.header_row(
			["career.eval.day", "career.eval.return", "career.eval.drawdown",
				"career.eval.reports", "career.report.grade", "career.report.score"],
			[1.0, 0.9, 0.9, 0.8, 0.7, 0.7],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT]))
		for evaluation in evaluations.slice(0, 6):
			var return_pct := float(evaluation["returnPct"])
			box.add_child(SmaKit.data_row([
				SmaCalendar.iso_date(int(evaluation["day"])),
				SmaFormat.pct(return_pct, 2),
				SmaFormat.pct_plain(float(evaluation["drawdownPct"]), 2),
				SmaFormat.num(float(evaluation["reports"]), 0),
				String(evaluation["grade"]), SmaFormat.num(float(evaluation["score"]), 0),
			], [1.0, 0.9, 0.9, 0.8, 0.7, 0.7],
			[SmaUiTheme.TEXT, SmaKit.value_color(return_pct), SmaUiTheme.NEGATIVE,
				SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.TEXT],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT]))
			if float(evaluation.get("alphaBonus", 0.0)) > 0.0:
				var bonus := SmaKit.muted(I18n.t("recap.alphaBonus", {
					"amount": SmaFormat.money(float(evaluation["alphaBonus"])),
					"alpha": SmaFormat.pct(float(evaluation["alphaPct"]), 2),
				}), 11)
				bonus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				box.add_child(bonus)
	_body.add_child(card)


func _render_certificates(data: Dictionary) -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("career.certsTitle"), 15))
	box.add_child(SmaKit.muted(I18n.t("career.certsSubtitle"), 11))
	for certificate in data["certificates"]:
		var earned := bool(certificate["earned"])
		var line := SmaKit.adaptive_stack(_mobile_layout, 8)
		line.add_child(SmaKit.label("◆" if earned else "○", 12,
			SmaUiTheme.POSITIVE if earned else SmaUiTheme.DIM))
		line.add_child(SmaKit.label(I18n.t(String(certificate["titleKey"])), 12))
		if not _mobile_layout:
			line.add_child(SmaKit.hspacer())
		line.add_child(SmaKit.muted(
			I18n.t("career.cert.earned") if earned else I18n.t("career.progressValue", {
				"current": int(certificate["current"]), "target": int(certificate["target"]),
			}), 10))
		box.add_child(line)
	_body.add_child(card)


func _render_ladder(data: Dictionary) -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("career.ladderTitle"), 15))
	box.add_child(SmaKit.muted(I18n.t("career.ladderSubtitle"), 11))
	var current := int(data["rank"]["number"])
	for rank in SmaCareer.RANKS:
		var number := int(rank["number"])
		var line := SmaKit.adaptive_stack(_mobile_layout, 8)
		var color := SmaUiTheme.ACCENT if number == current else (
			SmaUiTheme.POSITIVE if number < current else SmaUiTheme.DIM)
		line.add_child(SmaKit.label("%d" % number, 12, color))
		line.add_child(SmaKit.label(I18n.t(String(rank["titleKey"])), 12,
			SmaUiTheme.TEXT if number <= current else SmaUiTheme.MUTED))
		if not _mobile_layout:
			line.add_child(SmaKit.hspacer())
		line.add_child(SmaKit.muted(I18n.t("career.salaryValue", {
			"amount": SmaFormat.money(float(rank["salary"])),
			"days": SmaCareer.SALARY_INTERVAL,
		}) if float(rank["salary"]) > 0.0 else I18n.t("career.noSalary"), 10))
		box.add_child(line)
	_body.add_child(card)


func _render_legacy() -> void:
	var snap: Dictionary = game.ending_snapshot()
	var ending: Dictionary = game.current_ending()
	var codex: Array[Dictionary] = game.ending_codex()
	var leg: Dictionary = game.legacy
	var can_archive: bool = game.can_archive_ending()
	var end_col := Color(String(ending.get("colorHex", "#fbbf24")))

	var hero := PanelContainer.new()
	hero.name = "CareerEndingPreview"
	hero.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, end_col, 12, false))
	var hbox_body := SmaKit.vbox(8)
	hero.add_child(hbox_body)

	var head: BoxContainer = SmaKit.vbox(3) if _mobile_layout else SmaKit.hbox(8)
	var tier_pill := SmaKit.badge(
		"%s %s" % [String(ending.get("badge", "★")), I18n.t("legacy.tierBadge", {"tier": String(ending["tier"])})],
		SmaUiTheme.PANEL, end_col)
	tier_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tier_pill)
	var ttl := SmaKit.label(I18n.t(String(ending["titleKey"])), 17, end_col)
	ttl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ttl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ttl)
	var cur_preset := String(snap.get("presetId", "standard"))
	var ng_cycle := int(snap.get("ngCycle", 0))
	var mode_txt := I18n.t("legacy.runTag", {
		"cycle": ng_cycle + 1,
		"preset": I18n.t("start.presetShort." + cur_preset),
	})
	var mode_pill := SmaKit.badge(mode_txt, SmaUiTheme.PANEL, SmaUiTheme.ACCENT)
	mode_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(mode_pill)
	hbox_body.add_child(head)

	var epilogue := SmaKit.muted(I18n.t(String(ending["epilogueKey"])), 12)
	epilogue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hbox_body.add_child(epilogue)

	var meta_txt := I18n.t("legacy.previewStats", {
		"day": int(snap["day"]) + 1,
		"ret": SmaFormat.pct(float(snap["netReturnPct"]), 2),
		"dd": SmaFormat.pct_plain(float(snap["maxDrawdownPct"]), 2),
		"mandates": int(snap["mandatesDone"]),
		"trophies": int(snap["trophies"]),
		"boardroom": int(snap["boardroomResolved"]),
	})
	var meta_lbl := SmaKit.caption(meta_txt)
	meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hbox_body.add_child(meta_lbl)

	var controls := SmaKit.flow(8)
	var poster_btn := SmaKit.button(I18n.t("legacy.openPoster"), func():
		var main := get_tree().get_first_node_in_group("main") as SmaMain
		if main != null:
			main.open_poster())
	controls.add_child(poster_btn)

	var archive_btn := SmaKit.button(I18n.t("legacy.archiveOnly"), func():
		var res: Dictionary = game.archive_career_ending(false)
		if bool(res.get("ok", false)):
			refresh("legacy"))
	archive_btn.name = "ArchiveEndingBtn"
	archive_btn.disabled = not can_archive
	controls.add_child(archive_btn)
	hbox_body.add_child(controls)

	var ng_row: Container = SmaKit.vbox(6) if _mobile_layout else SmaKit.hbox(8)
	var picker := OptionButton.new()
	picker.name = "NgPresetPicker"
	picker.clip_text = true
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _mobile_layout else Control.SIZE_SHRINK_BEGIN
	var preset_ids: Array = Game.CAREER_PRESETS.keys()
	for pid: String in preset_ids:
		picker.add_item(I18n.t("start.presetShort."+pid)+" · $"+SmaFormat.compact(Game.CAREER_PRESETS[pid].cash))
	picker.selected = maxi(0, preset_ids.find("crisis_gauntlet"))
	ng_row.add_child(picker)
	var ng_btn := SmaKit.button(I18n.t("legacy.startNgPlus"), func():
		var chosen := String(preset_ids[maxi(0, picker.selected)])
		_confirm_ng_plus(chosen, ending), true)
	ng_btn.name = "StartNgPlusBtn"
	ng_btn.disabled = not can_archive
	ng_row.add_child(ng_btn)
	hbox_body.add_child(ng_row)
	var modifiers := SmaKit.wrapped(I18n.t("rules."+preset_ids[picker.selected]),12,SmaUiTheme.INFO)
	picker.item_selected.connect(func(index): modifiers.text = I18n.t("rules."+preset_ids[index]))
	hbox_body.add_child(modifiers)

	var bonus_now := SmaEndgame.ng_plus_wallet_bonus(leg)
	var hint_txt := I18n.t("legacy.unlockHint", {"days": SmaEndgame.MIN_ARCHIVE_DAY}) if not can_archive \
		else I18n.t("legacy.ngHint", {"bonus": SmaFormat.money(bonus_now)})
	var hint_lbl := SmaKit.muted(hint_txt, 10)
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hbox_body.add_child(hint_lbl)
	_body.add_child(hero)

	# 6-Ending Collector's Codex
	var codex_card := SmaKit.card(12)
	codex_card.name = "EndingCodexGrid"
	var cbox := SmaKit.vbox(8)
	codex_card.add_child(cbox)
	var unlocked_count := (leg.get("unlockedEndings", []) as Array).size()
	var chead := SmaKit.flow(8)
	chead.add_child(SmaKit.label(I18n.t("legacy.codexTitle"), 15))
	chead.add_child(SmaKit.badge(
		I18n.t("legacy.codexProgress", {"done": unlocked_count, "total": SmaEndgame.ENDINGS.size()}),
		SmaUiTheme.PANEL_ALT, SmaUiTheme.GOLD))
	cbox.add_child(chead)

	var grid := GridContainer.new()
	grid.columns = 1 if _mobile_layout else 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for entry: Dictionary in codex:
		var ec := Color(String(entry["colorHex"]))
		var qualified := bool(entry["qualified"])
		var archived := bool(entry["archived"])
		var is_cur := bool(entry["isCurrent"])
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT,
				ec if (is_cur or archived) else SmaUiTheme.BORDER, 9, false))
		var cb := SmaKit.vbox(4)
		cell.add_child(cb)
		var top := SmaKit.flow(6)
		top.add_child(SmaKit.label("%s [%s] %s" % [
			String(entry["badge"]), String(entry["tier"]), I18n.t(String(entry["titleKey"])),
		], 12, ec if (qualified or archived) else SmaUiTheme.MUTED))
		var status_key := "legacy.status.archived" if archived else (
			"legacy.status.current" if is_cur else (
			"legacy.status.qualified" if qualified else "legacy.status.locked"))
		var status_col := SmaUiTheme.GOLD if archived else (
			SmaUiTheme.POSITIVE if qualified else SmaUiTheme.DIM)
		top.add_child(SmaKit.label(I18n.t(status_key, {"pct": int(entry["progressPct"])}), 11, status_col))
		cb.add_child(top)
		var req := SmaKit.muted(I18n.t(String(entry["reqKey"])), 10)
		req.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.add_child(req)
		var bar := ProgressBar.new()
		bar.max_value = 100.0
		bar.value = 100.0 if archived else float(entry["progressPct"])
		bar.show_percentage = false
		bar.custom_minimum_size.y = 6
		cb.add_child(bar)
		grid.add_child(cell)
	cbox.add_child(grid)
	_body.add_child(codex_card)

	# Cross-Save Legacy KPIs & Hall of Fame
	var hof_card := SmaKit.card(12)
	hof_card.name = "LegacyHallOfFame"
	var hbox2 := SmaKit.vbox(8)
	hof_card.add_child(hbox2)
	hbox2.add_child(SmaKit.label(I18n.t("legacy.hofTitle"), 15))
	var kpi := GridContainer.new()
	kpi.columns = 2 if _mobile_layout else 4
	kpi.add_theme_constant_override("h_separation", 8)
	kpi.add_theme_constant_override("v_separation", 6)
	for spec in [
		[I18n.t("legacy.kpi.cycles"), "%d" % int(leg.get("cycle", 0)), SmaUiTheme.GOLD],
		[I18n.t("legacy.kpi.trophies"), "%d" % int(leg.get("totalTrophies", 0)), SmaUiTheme.ACCENT],
		[I18n.t("legacy.kpi.bestReturn"), SmaFormat.pct(float(leg.get("bestReturnPct", 0.0)), 2),
			SmaKit.value_color(float(leg.get("bestReturnPct", 0.0)))],
		[I18n.t("legacy.kpi.ngBonus"), "+" + SmaFormat.money(bonus_now), SmaUiTheme.POSITIVE],
	]:
		var box_card := SmaKit.card(8)
		var kb := SmaKit.vbox(2)
		box_card.add_child(kb)
		kb.add_child(SmaKit.caption(String(spec[0])))
		kb.add_child(SmaKit.label(String(spec[1]), 14, spec[2]))
		kpi.add_child(box_card)
	hbox2.add_child(kpi)
	var hof: Array = leg.get("hallOfFame", [])
	if hof.is_empty():
		var empty_lbl := SmaKit.muted(I18n.t("legacy.hofEmpty"), 11)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hbox2.add_child(empty_lbl)
	else:
		for run: Dictionary in hof:
			var eid := String(run.get("endingId", "steady_apprentice"))
			var edef := SmaEndgame.ending_def(eid)
			var row_txt := I18n.t("legacy.hofRow", {
				"cycle": int(run.get("cycle", 1)),
				"name": String(run.get("playerName", "Trader")),
				"tier": String(edef["tier"]),
				"ending": I18n.t("ending.%s.title" % eid),
				"preset": I18n.t("start.presetShort." + String(run.get("presetId", "standard"))),
				"days": int(run.get("day", 1)),
				"ret": SmaFormat.pct(float(run.get("returnPct", 0.0)), 2),
				"dd": SmaFormat.pct_plain(float(run.get("maxDrawdownPct", 0.0)), 1),
				"trophies": int(run.get("trophies", 0)),
			})
			var rlbl := SmaKit.muted(row_txt, 10)
			rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hbox2.add_child(rlbl)
	_body.add_child(hof_card)


func _confirm_ng_plus(preset_id: String, ending: Dictionary) -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = I18n.t("legacy.confirmTitle")
	dlg.dialog_text = I18n.t("legacy.confirmBody", {
		"ending": I18n.t(String(ending["titleKey"])),
		"tier": String(ending["tier"]),
		"preset": I18n.t("start.preset." + preset_id),
	})
	dlg.ok_button_text = I18n.t("legacy.startNgPlus")
	dlg.get_cancel_button().text = I18n.t("start.cancel")
	dlg.canceled.connect(dlg.queue_free)
	dlg.confirmed.connect(func():
		dlg.queue_free()
		game.archive_career_ending(true, preset_id))
	add_child(dlg)
	dlg.popup_centered()
