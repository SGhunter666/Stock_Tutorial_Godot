## Fund management screen: create a fund, trade its book, manage clients and
## staff and monitor fees, redemptions, risk limits, attribution and peers.
class_name SmaFundScreen
extends SmaScreen

var _scroll: ScrollContainer
var _body: VBoxContainer
var _active_tab := "overview"
var _hedge_ratio := 50
var _selected_ticker := ""
var _trade_qty := 10
var _liquidity_warning: Label
var _research: Dictionary = {}
var _optimizer: Dictionary = {}
var _optimizer_method := "minVariance"
var _optimizer_lookback := 60
var _optimizer_max_weight := 25
var _optimizer_cash := 10
var _mandate_card: Control = null
var _mandate_ui_state: Dictionary = {}
var _pair_long := "NVDO"
var _pair_short := "INTL"
var _pair_notional := 25000.0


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


func on_tick() -> void:
	if not built or game == null or not game.started:
		return
	if _mandate_card != null:
		SmaMandateCard.update_live(_mandate_card, game)
	_update_liquidity_warning()


func _refresh_page(_reason: String) -> void:
	if not built:
		return
	var saved_scroll := _scroll.scroll_vertical if _scroll != null else 0
	SmaKit.clear_children(_body)
	_mandate_card = null
	_liquidity_warning = null
	if game == null or not game.started:
		return
	_render_header()
	if not game.is_fund_active():
		if not game.available_client_mandates().is_empty() or not game.available_rare_tenders().is_empty():
			_render_advanced_offer()
		if game.get_career_rank() in [3, 4] or not game.office_staff().is_empty():
			_render_studio()
	if not game.fund_unlocked():
		if game.show_opening_mandate_card():
			_mandate_card = SmaMandateCard.build(
				game, _mobile_layout, false,
				func(): refresh("mandate"),
				func(target: String):
					var main := get_tree().get_first_node_in_group("main") as SmaMain
					if main != null:
						main.navigate(target),
				true, _mandate_ui_state)
			if _mandate_card != null:
				_body.add_child(_mandate_card)
		_render_locked()
		return
	var status := String(game.fund.get("status", "none"))
	if status != "active":
		if game.is_mandate_active():
			_mandate_card = SmaMandateCard.build(
				game, _mobile_layout, false,
				func(): refresh("mandate"),
				func(target: String):
					var main := get_tree().get_first_node_in_group("main") as SmaMain
					if main != null:
						main.navigate(target),
				true, _mandate_ui_state)
			if _mandate_card != null:
				_body.add_child(_mandate_card)
		_render_setup(status == "closed")
		if status == "closed" and not game.fund.get("quarterlyReports", []).is_empty():
			_render_quarterly_reports()
		return
	var boardroom_card := SmaKit.build_fund_event_card(game, func(): refresh("fund"), _mobile_layout)
	if boardroom_card != null:
		boardroom_card.name = "FundBoardroomEvent"
		_body.add_child(boardroom_card)
	var special_card := SmaKit.build_hedge_special_card(game, func(): refresh("fund"), _mobile_layout)
	if special_card != null:
		special_card.name = "FundSpecialOpCard"
		_body.add_child(special_card)
	_render_metrics()
	_render_tabs()
	match _active_tab:
		"hedge":
			_render_crisis_simulator()
			_render_macro_hedges()
			_render_hedge_desk()
		"quant":
			_render_plan()
			_render_research()
			_render_optimizer()
		"clients":
			_render_clients()
			_render_team()
			_render_staff_skills()
			_render_operations()
		"risk":
			_render_risk_model()
			_render_attribution()
			_render_quarterly_reports()
			_render_leaderboard()
			_render_insights()
		_:
			_render_staff_skills()
			_render_trading()
			_render_events()
	var note := SmaKit.muted(I18n.t("fund.note"), 10)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(note)
	_restore_scroll.call_deferred(saved_scroll)


func _render_advanced_offer() -> void:
	var roster: Array[Dictionary] = game.available_client_mandates()
	var tenders: Array[Dictionary] = game.available_rare_tenders()
	if roster.is_empty() and tenders.is_empty():
		return
	var blocked: bool = game.is_story_paused() or game.is_fast_forwarding() or game.is_career_suspended()
	if not tenders.is_empty():
		var tcard := PanelContainer.new()
		tcard.name = "RareTenderRoster"
		tcard.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.GOLD, 12, false))
		var tbox := SmaKit.vbox(8)
		tcard.add_child(tbox)
		var wave: Dictionary = game.active_market_theme()
		var thead: BoxContainer = SmaKit.vbox(2) if _mobile_layout else SmaKit.hbox(8)
		var tttl := SmaKit.label(I18n.t("mandate.tenderRosterTitle"), 15, SmaUiTheme.GOLD)
		tttl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		thead.add_child(tttl)
		thead.add_child(SmaKit.label(I18n.t("mandate.tenderWaveLeft", {
			"days": int(wave.get("daysLeft", SmaMarketThemes.DURATION)),
		}), 11, SmaUiTheme.WARNING))
		tbox.add_child(thead)
		var tsub := SmaKit.muted(I18n.t("mandate.tenderRosterSubtitle"), 11)
		tsub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tbox.add_child(tsub)
		var tgrid := GridContainer.new()
		tgrid.columns = 1 if _mobile_layout else 2
		tgrid.add_theme_constant_override("h_separation", 10)
		tgrid.add_theme_constant_override("v_separation", 8)
		tgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for spec: Dictionary in tenders:
			var tid := String(spec["id"])
			var item := PanelContainer.new()
			item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			item.add_theme_stylebox_override("panel",
				SmaUiTheme.panel_style(SmaUiTheme.PANEL, SmaUiTheme.GOLD, 10, false))
			var ib := SmaKit.vbox(5)
			item.add_child(ib)
			var top := SmaKit.flow(6)
			top.add_child(SmaKit.badge(I18n.t("mandate.tenderBadge"), SmaUiTheme.PANEL_ALT, SmaUiTheme.GOLD))
			top.add_child(SmaKit.label(I18n.t(String(spec["nameKey"])), 13, SmaUiTheme.GOLD))
			ib.add_child(top)
			var rule_line := SmaKit.label("★ " + I18n.t(String(spec["ruleKey"])), 11, SmaUiTheme.WARNING)
			rule_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ib.add_child(rule_line)
			var pitch := SmaKit.muted(I18n.t(String(spec["pitchKey"])), 11)
			pitch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ib.add_child(pitch)
			var terms_lbl := SmaKit.label(I18n.t("mandate.rosterTerms", {
				"amount": SmaFormat.compact(float(spec["capital"])),
				"days": int(spec["days"]),
				"dd": SmaFormat.pct_plain(SmaPresets.drawdown_limit(game.mandate,spec.drawdown),0),
				"fee": SmaFormat.money(spec.fee*SmaPresets.modifier(game.mandate,"feeIncomeMult")),
				"perf": SmaFormat.pct_plain(spec.perfRate*100*SmaPresets.modifier(game.mandate,"feeIncomeMult"),1),
			}), 11, SmaUiTheme.POSITIVE)
			terms_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ib.add_child(terms_lbl)
			var btn := SmaKit.button(I18n.t("mandate.acceptTenderBtn", {
				"amount": SmaFormat.compact(float(spec["capital"])),
			}), func():
				var res: Dictionary = game.accept_client_mandate(tid)
				if bool(res.get("ok", false)):
					refresh("mandate"), true)
			btn.name = "MandateSign_" + tid
			btn.disabled = blocked
			ib.add_child(btn)
			tgrid.add_child(item)
		tbox.add_child(tgrid)
		_body.add_child(tcard)
	if roster.is_empty():
		return
	var card := SmaKit.card(12)
	card.name = "MandateRoster"
	var box := SmaKit.vbox(8)
	card.add_child(box)
	var head: BoxContainer = SmaKit.vbox(2) if _mobile_layout else SmaKit.hbox(8)
	head.add_child(SmaKit.title(I18n.t("mandate.rosterTitle"), 16))
	if not _mobile_layout:
		head.add_child(SmaKit.hspacer())
	var done_count := 0
	for cid_done: String in game.completed_mandate_clients():
		if not SmaMandate.is_rare_tender(cid_done):
			done_count += 1
	head.add_child(SmaKit.label(I18n.t("mandate.rosterProgress", {
		"done": done_count, "total": SmaMandate.CLIENTS.size(),
	}), 11, SmaUiTheme.GOLD))
	box.add_child(head)
	var intro := SmaKit.muted(I18n.t("mandate.rosterSubtitle"), 11)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(intro)
	var roster_perks := _build_perk_strip(true)
	if roster_perks != null:
		box.add_child(roster_perks)
	var grid := GridContainer.new()
	grid.columns = 1 if _mobile_layout else 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for spec: Dictionary in roster:
		var cid := String(spec["id"])
		var item := PanelContainer.new()
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.BORDER, 10, false))
		var ib := SmaKit.vbox(5)
		item.add_child(ib)
		var top := SmaKit.flow(6)
		top.add_child(SmaKit.label(I18n.t(String(spec["nameKey"])), 13, SmaUiTheme.GOLD))
		top.add_child(SmaKit.caption(I18n.t(String(spec["styleKey"]))))
		ib.add_child(top)
		var pitch := SmaKit.muted(I18n.t(String(spec["pitchKey"])), 11)
		pitch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ib.add_child(pitch)
		var terms_lbl := SmaKit.label(I18n.t("mandate.rosterTerms", {
			"amount": SmaFormat.compact(float(spec["capital"])),
			"days": int(spec["days"]),
			"dd": SmaFormat.pct_plain(SmaPresets.drawdown_limit(game.mandate,spec.drawdown),0),
			"fee": SmaFormat.money(spec.fee*SmaPresets.modifier(game.mandate,"feeIncomeMult")),
			"perf": SmaFormat.pct_plain(spec.perfRate*100*SmaPresets.modifier(game.mandate,"feeIncomeMult"),1),
		}), 11, SmaUiTheme.ACCENT)
		terms_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ib.add_child(terms_lbl)
		var btn := SmaKit.button(I18n.t("mandate.acceptBtn", {
			"amount": SmaFormat.compact(float(spec["capital"])),
		}), func():
			var res: Dictionary = game.accept_client_mandate(cid)
			if bool(res.get("ok", false)):
				refresh("mandate"), true)
		btn.name = "MandateSign_" + cid
		btn.disabled = blocked
		ib.add_child(btn)
		grid.add_child(item)
	box.add_child(grid)
	_body.add_child(card)


func _render_studio() -> void:
	var card := SmaKit.card(12)
	card.name = "MiniStudio"
	var box := SmaKit.vbox(7)
	card.add_child(box)
	box.add_child(SmaKit.title(I18n.t("studio.title"), 16))
	var staff: Array = game.office_staff()
	var summary := SmaKit.muted(I18n.t("studio.summary", {
		"count": staff.size(), "cash": SmaFormat.money(float(game.wallet["cash"])),
	}), 12)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(summary)
	var roles := GridContainer.new()
	roles.columns = 1 if _mobile_layout else 2
	roles.add_theme_constant_override("h_separation", 10)
	roles.add_theme_constant_override("v_separation", 6)
	box.add_child(roles)
	for role: Dictionary in SmaFund.ROLES:
		var id := String(role["id"])
		if id not in ["research", "quant", "risk", "trader"]:
			continue
		var detail := SmaKit.vbox(3)
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail.add_child(SmaKit.label(I18n.t(String(role["nameKey"])), 13))
		var perk := SmaKit.muted(I18n.t("studio.perk." + id), 11)
		perk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.add_child(perk)
		var employed := SmaFund.has_staff(staff, id)
		var action := SmaKit.button(I18n.t("fund.team.fire") if employed else I18n.t("studio.hire", {
			"salary": SmaFormat.money(float(role["salary"])),
		}), _fire.bind(id) if employed else _hire.bind(id), not employed)
		action.name = "StudioHire_" + id
		action.disabled = not employed and (staff.size() >= 2 or game.get_career_rank() not in [3, 4] \
			or float(game.wallet["cash"]) < float(role["salary"]))
		detail.add_child(action)
		roles.add_child(detail)
	if SmaFund.has_staff(staff, "research"):
		var brief: Dictionary = game.fund.get("studioBrief", {})
		if not brief.is_empty():
			var pe: Variant = brief.get("pe")
			var note := SmaKit.muted(I18n.t("studio.brief", {
				"ticker": String(brief.get("ticker", "")), "date": SmaCalendar.iso_date(int(brief.get("reportDay", 0))),
				"pe": SmaFormat.num(float(pe), 1) if pe != null else "—",
			}), 11)
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(note)
	if SmaFund.has_staff(staff, "risk"):
		var top: Dictionary = game.studio_concentration()
		var mandate: Dictionary = game.mandate_metrics()
		var warning := SmaKit.muted(I18n.t("studio.risk", {
			"ticker": str(top.get("ticker", "—")) if not String(top.get("ticker", "")).is_empty() else "—",
			"weight": SmaFormat.pct_plain(float(top.get("weight", 0.0)) * 100.0, 1),
			"drawdown": SmaFormat.pct_plain(float(mandate.get("drawdownPct", 0.0)), 1),
		}), 11)
		warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if float(top.get("weight", 0.0)) >= 0.35 or float(mandate.get("drawdownPct", 0.0)) >= 4.0:
			warning.add_theme_color_override("font_color", SmaUiTheme.WARNING)
		box.add_child(warning)
	_body.add_child(card)
	if not staff.is_empty():
		_render_staff_skills()


func _render_staff_skills() -> void:
	var staff: Array = game.office_staff()
	if staff.is_empty():
		return
	var ready_list: Array[String] = game.ready_staff_skills()
	var quota: Dictionary = game.staff_action_quota()
	var exhausted := int(quota["left"]) == 0
	var card := PanelContainer.new()
	card.name = "StaffSkillDeck"
	var border := SmaUiTheme.GOLD if not ready_list.is_empty() else SmaUiTheme.BORDER
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, border, 12, false))
	var box := SmaKit.vbox(8)
	card.add_child(box)
	var head := SmaKit.flow(8)
	head.add_child(SmaKit.label(I18n.t("staff.skill.deckTitle"), 14, SmaUiTheme.GOLD if not ready_list.is_empty() else SmaUiTheme.TEXT))
	head.add_child(SmaKit.badge(I18n.t("staff.skill.quota", {"left": quota["left"],
		"capacity": quota["capacity"], "days": quota["resetsIn"]}),
		SmaUiTheme.PANEL, SmaUiTheme.MUTED if exhausted else SmaUiTheme.POSITIVE))
	if SmaStaffSkills.twap_active(game.fund, game.get_day()):
		head.add_child(SmaKit.badge(I18n.t("staff.skill.twapBadge"), SmaUiTheme.PANEL, SmaUiTheme.GOLD))
	box.add_child(head)

	var grid := GridContainer.new()
	grid.columns = 1 if _mobile_layout else 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var busy: bool = game.is_story_paused() or game.is_fast_forwarding()
	for member in staff:
		if typeof(member) != TYPE_DICTIONARY:
			continue
		var rid := String((member as Dictionary).get("role", (member as Dictionary).get("id", "")))
		var spec := SmaStaffSkills.skill_def(rid)
		if spec.is_empty():
			continue
		var rem: int = game.staff_skill_cooldown(rid)
		var ready := rem == 0 and not exhausted
		var col := Color(String(spec["colorHex"]))
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL, col if ready else SmaUiTheme.BORDER, 9, false))
		var cb := SmaKit.vbox(4)
		cell.add_child(cb)
		var top := SmaKit.flow(6)
		top.add_child(SmaKit.badge("[%s] %s" % [
			String(spec["bubble"]), I18n.t("fund.role.%s.name" % rid),
		], SmaUiTheme.PANEL_ALT, col))
		top.add_child(SmaKit.label(I18n.t("staff.skill.%s.title" % rid), 12,
			SmaUiTheme.TEXT if ready else SmaUiTheme.MUTED))
		cb.add_child(top)
		var desc := SmaKit.muted(I18n.t("staff.skill.%s.desc" % rid, {
			"cd": int(spec["cooldown"]),
		}), 10)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.add_child(desc)
		var act_row := SmaKit.flow(6)
		var btn_label := I18n.t("staff.skill.castBtn") if ready else I18n.t("staff.skill.cdBtn", {"days": rem})
		if exhausted and rem == 0:
			btn_label = I18n.t("staff.skill.errorQuota")
		var cast_btn := SmaKit.button(btn_label, func():
			var res: Dictionary = game.activate_staff_skill(rid)
			if bool(res.get("ok", false)):
				refresh("staff_skill"), ready)
		cast_btn.name = "StaffSkillBtn_" + rid
		cast_btn.disabled = (not ready) or busy
		act_row.add_child(cast_btn)
		var intel: Dictionary = game.staff_skill_intel(rid)
		if not intel.is_empty():
			var tk := String(intel.get("ticker", intel.get("momentumTicker", "")))
			if tk != "" and tk != "--":
				var go_btn := SmaKit.button(I18n.t("staff.skill.openTicker", {"ticker": tk}), func():
					var main := get_tree().get_first_node_in_group("main") as SmaMain
					if main != null:
						main.open_ticker(tk))
				act_row.add_child(go_btn)
		cb.add_child(act_row)
		if not intel.is_empty():
			var txt := _format_staff_intel(rid, intel)
			if txt != "":
				var ilbl := SmaKit.label(txt, 10, col)
				ilbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				cb.add_child(ilbl)
		grid.add_child(cell)
	box.add_child(grid)
	_body.add_child(card)


func _format_staff_intel(rid: String, intel: Dictionary) -> String:
	var day_num := int(intel.get("day", 0)) + 1
	match rid:
		"research":
			return I18n.t("staff.skill.research.result", {
				"day": day_num, "ticker": String(intel.get("ticker", "APLA")),
				"sector": SmaKit.sector_label(String(intel.get("sector", "technology"))),
				"price": SmaFormat.money(float(intel.get("last", 0.0))),
				"chg": SmaFormat.pct(float(intel.get("changePct", 0.0)), 2),
			})
		"quant":
			var result := I18n.t("staff.skill.quant.result", {
				"day": day_num,
				"mom": String(intel.get("momentumTicker", "APLA")),
				"momPct": SmaFormat.pct(float(intel.get("momentumPct", 0.0)), 2),
				"rev": String(intel.get("reversionTicker", "MSFY")),
				"revPct": SmaFormat.pct(float(intel.get("reversionPct", 0.0)), 2),
			})
			if String(intel.get("surpriseTicker", "")) != "":
				result += "\n" + I18n.t("staff.skill.quant.surprise", {
					"ticker": intel["surpriseTicker"], "pct": SmaFormat.pct(float(intel["surprisePct"]), 1),
				})
			return result
		"risk":
			return I18n.t("staff.skill.risk.result", {
				"day": day_num,
				"ticker": String(intel.get("topTicker", "--")),
				"weight": SmaFormat.pct_plain(float(intel.get("topWeightPct", 0.0)), 1),
				"trust": "%+.0f" % float(intel.get("trustDelta", 0.0)),
			})
		"trader":
			return I18n.t("staff.skill.trader.result", {
				"day": day_num,
				"until": int(intel.get("untilDay", day_num)) + 1,
			})
		"macro":
			var hot_names: PackedStringArray = []
			for s in intel.get("nextHot", []):
				hot_names.append(SmaKit.sector_label(String(s)))
			return I18n.t("staff.skill.macro.result", {
				"day": day_num,
				"wave": I18n.t(String(intel.get("nextTitleKey", ""))),
				"days": int(intel.get("daysUntil", 1)),
				"hot": " / ".join(hot_names),
			})
		"operations":
			if not intel.has("untilDay"):
				return I18n.t("staff.skill.operations.title")
			return I18n.t("staff.skill.operations.result", {
				"day": day_num,
				"until": int(intel["untilDay"]) + 1,
				"pct": SmaFormat.pct_plain(float(intel["discountPct"]), 0),
			})
		"compliance":
			return I18n.t("staff.skill.compliance.result", {
				"day": day_num,
				"trust": "%+.0f" % float(intel.get("trustDelta", 0.0)),
			})
	return ""


func _restore_scroll(pos: int) -> void:
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = pos


func select_hedge_tab(focus_asset: String = "") -> void:
	_active_tab = "hedge"
	_focus_hedge_tab.call_deferred(focus_asset)


func _focus_hedge_tab(focus_asset: String) -> void:
	if not built or not is_visible_in_tree():
		return
	var target_name := "HedgeExposureCard" if focus_asset.is_empty() else "FundMacroAsset_" + focus_asset
	var target := _body.find_child(target_name, true, false) as Control
	if target != null:
		_scroll.ensure_control_visible(target)


func _render_tabs() -> void:
	var row := SmaKit.flow(6)
	var group := ButtonGroup.new()
	for spec in [
		["overview", "fund.tab.overview"],
		["hedge", "fund.tab.hedge"],
		["quant", "fund.tab.quant"],
		["clients", "fund.tab.clients"],
		["risk", "fund.tab.risk"],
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
	if game.black_friday_unlocked():
		row.add_child(SmaKit.button(I18n.t("bf.start" if game.black_friday.is_empty() else "bf.resume"), func():
			var main := get_tree().get_first_node_in_group("main") as SmaMain
			if main != null:
				main.navigate("black_friday"), true))
	_body.add_child(row)


func _render_header() -> void:
	var header := SmaKit.adaptive_stack(_mobile_layout, 10)
	var titles := SmaKit.vbox(2)
	titles.add_child(SmaKit.label(I18n.t("fund.title"), 20))
	var subtitle := SmaKit.muted(I18n.t("fund.subtitle"), 12)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(subtitle)
	header.add_child(titles)
	if not _mobile_layout:
		header.add_child(SmaKit.hspacer())
	var status := String(game.fund.get("status", "none"))
	if status == "active":
		header.add_child(SmaKit.label(I18n.t("fund.status.active"), 11, SmaUiTheme.POSITIVE))
	elif status == "closed":
		header.add_child(SmaKit.label(I18n.t("fund.status.closed"), 11, SmaUiTheme.WARNING))
	_body.add_child(header)
	_render_partner_brief()
	_render_season_two_card()


func _render_partner_brief() -> void:
	var card := SmaKit.card(10)
	card.name = "FundPartnerBrief"
	var box := SmaKit.vbox(6)
	card.add_child(box)
	if not game.is_fund_active():
		var who := "wang" if game.is_mandate_active() else "lin_lan"
		var mood := "focus"
		var line := I18n.t("fund.brief.mandate" if game.is_mandate_active() else ("fund.brief.ready" if game.fund_unlocked() else "fund.brief.locked"), {
			"rank": SmaFund.RANK_REQUIREMENT,
			"current": game.get_career_rank(),
		})
		box.add_child(SmaKit.coach_strip(who, mood, line, 40))
		_body.add_child(card)
		return
	var metrics: Dictionary = game.fund_metrics()
	var dd_pct := float(metrics.get("drawdownPct", 0.0))
	var dd_limit := maxf(4.0, SmaPresets.drawdown_limit(game.fund, float(game.fund.get("drawdownLimitPct", 12.0))))
	var ratio := clampf(dd_pct / dd_limit, 0.0, 1.0)
	var pending := 0
	var avg_trust := 0.0
	var clients: Array = game.fund.get("clients", [])
	for c in clients:
		if typeof(c) == TYPE_DICTIONARY:
			avg_trust += float(c.get("trust", 70.0))
			if c.get("request", null) != null:
				pending += 1
	avg_trust = avg_trust / float(maxi(1, clients.size()))
	var who := "lin_lan"
	var mood := "calm"
	var key := "fund.brief.steady"
	if ratio >= 0.65 or pending > 0:
		who = "su_he"
		mood = "crisis"
		key = "fund.brief.alert"
	elif avg_trust >= 82.0 and float(metrics.get("navPerUnit", 1.0)) >= 1.02:
		who = "wang"
		mood = "praise"
		key = "fund.brief.trustHigh"
	box.add_child(SmaKit.coach_strip(who, mood, I18n.t(key, {
		"dd": SmaFormat.pct_plain(dd_pct, 1),
		"limit": SmaFormat.pct_plain(dd_limit, 0),
		"trust": roundi(avg_trust),
		"pending": pending,
	}), 40))
	var bar_col := SmaUiTheme.NEGATIVE if ratio >= 0.7 else (SmaUiTheme.WARNING if ratio >= 0.4 else SmaUiTheme.POSITIVE)
	var hbar := SmaKit.pressure_bar(ratio, bar_col, SmaUiTheme.BORDER, ratio >= 0.75 and not bool(game.settings.get("reducedMotion", false)))
	hbar.name = "FundHealthBar"
	box.add_child(hbar)
	_body.add_child(card)


func _render_season_two_card() -> void:
	var s2: Dictionary = game.season_two_view()
	if not bool(s2.get("unlocked", false)):
		return
	var card := SmaKit.card(12)
	card.name = "Season2CommandCard"
	var box := SmaKit.vbox(8)
	card.add_child(box)
	var head := SmaKit.hbox(8)
	head.add_child(SmaKit.wrapped(I18n.t("s2.card.title"), 15, SmaUiTheme.speaker_color(SmaUiTheme.GOLD)))
	var act := SmaKit.badge(I18n.t("s2.card.act", {"act": int(s2.get("act", 1))}), SmaUiTheme.PANEL_ALT, SmaUiTheme.speaker_color(SmaUiTheme.ACCENT))
	act.name = "Season2Act"
	act.custom_minimum_size.x = 74
	act.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(act)
	box.add_child(head)

	# Act I: Gu Yan's Red Tide 15-Day Institutional Duel
	var rival: Dictionary = s2.get("rival", {})
	var rstat := String(rival.get("status", "locked"))
	if rstat == "available":
		box.add_child(SmaKit.coach_strip("gu_yan", "smirk", I18n.t("s2.rival.prompt"), 40))
		var btn := SmaKit.button(I18n.t("s2.rival.accept"), func():
			game.start_season2_rival_duel()
			refresh("season2"), true)
		btn.name = "S2AcceptRivalDuel"
		box.add_child(btn)
	elif rstat == "active":
		box.add_child(SmaKit.coach_strip("gu_yan", "focus", I18n.t("s2.rival.live", {
			"day": int(rival.get("daysElapsed", 0)),
			"total": SmaSeasonTwo.RIVAL_DUEL_DAYS,
			"pScore": SmaFormat.pct(float(rival.get("playerScore", 0.0)), 1),
			"rScore": SmaFormat.pct(float(rival.get("rivalScore", 0.0)), 1),
		}), 38))
		var p_lead := clampf(0.5 + (float(rival.get("playerScore", 0.0)) - float(rival.get("rivalScore", 0.0))) / 20.0, 0.08, 0.92)
		var rbar := SmaKit.pressure_bar(p_lead, SmaUiTheme.POSITIVE if p_lead >= 0.5 else SmaUiTheme.WARNING, SmaUiTheme.BORDER)
		rbar.name = "S2RivalLeadBar"
		box.add_child(rbar)
	elif rstat in ["won", "lost", "draw"]:
		box.add_child(SmaKit.wrapped(I18n.t("s2.rival.done." + rstat, {
			"pScore": SmaFormat.pct(float(rival.get("playerScore", 0.0)), 1),
			"rScore": SmaFormat.pct(float(rival.get("rivalScore", 0.0)), 1),
		}), 12, SmaUiTheme.speaker_color(SmaUiTheme.POSITIVE if rstat == "won" else SmaUiTheme.MUTED)))

	# Act II: Sovereign Endowment 3-Round Pitch
	var pitch: Dictionary = s2.get("pitch", {})
	var pstat := String(pitch.get("status", "locked"))
	if pstat in ["available", "active"]:
		var ridx := clampi(int(pitch.get("round", 0)), 0, SmaSeasonTwo.PITCH_QUESTIONS.size() - 1)
		var q: Dictionary = SmaSeasonTwo.PITCH_QUESTIONS[ridx]
		var qid := String(q["id"])
		box.add_child(SmaKit.separator())
		box.add_child(SmaKit.coach_strip("zhou_heng", "focus", I18n.t("s2.pitch.q." + qid, {
			"round": ridx + 1, "total": SmaSeasonTwo.PITCH_QUESTIONS.size(), "score": int(pitch.get("score", 0)),
		}), 38))
		var qrow: Container = SmaKit.vbox(6) if _mobile_layout else SmaKit.flow(6)
		for cid in q["choices"]:
			var cbtn := SmaKit.button(I18n.t("s2.pitch.c." + String(cid)), func():
				game.answer_season2_pitch(String(cid))
				refresh("season2"))
			cbtn.name = "S2PitchChoice_" + String(cid)
			if _mobile_layout:
				cbtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			qrow.add_child(cbtn)
		box.add_child(qrow)
	elif pstat in ["won", "failed"]:
		box.add_child(SmaKit.wrapped(I18n.t("s2.pitch.done." + pstat, {"score": int(pitch.get("score", 0))}), 12,
			SmaUiTheme.speaker_color(SmaUiTheme.GOLD if pstat == "won" else SmaUiTheme.MUTED)))

	# Act III: Short-Seller Raid Defense
	var attack: Dictionary = s2.get("attack", {})
	var astat := String(attack.get("status", "locked"))
	if astat == "available":
		box.add_child(SmaKit.separator())
		box.add_child(SmaKit.coach_strip("su_he", "crisis", I18n.t("s2.attack.prompt"), 38))
		var arow: Container = SmaKit.vbox(6) if _mobile_layout else SmaKit.flow(6)
		for rid in SmaSeasonTwo.ATTACK_RESPONSES:
			var abtn := SmaKit.button(I18n.t("s2.attack.c." + String(rid)), func():
				game.resolve_season2_attack(String(rid))
				refresh("season2"), rid == "publish_audit")
			abtn.name = "S2AttackChoice_" + String(rid)
			if _mobile_layout:
				abtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				abtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			arow.add_child(abtn)
		box.add_child(arow)
	elif astat == "resolved":
		var seal := SmaKit.award_seal(I18n.t("s2.apex.seal"), SmaUiTheme.GOLD, "S2ApexSeal")
		box.add_child(seal)
	_body.add_child(card)


func _render_locked() -> void:
	var card := SmaKit.card(14)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.lockedTitle"), 15))
	box.add_child(SmaKit.muted(I18n.t("fund.lockedText", {
		"rank": SmaFund.RANK_REQUIREMENT, "current": int(game.career.get("rank", 1)),
	}), 12))
	var hint_dual := SmaKit.muted(I18n.t("fund.lockedHintDual"), 11)
	hint_dual.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint_dual)
	box.add_child(SmaKit.button(I18n.t("fund.goCareer"), _go_career, true))
	_body.add_child(card)


func _go_career() -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null and main.has_method("navigate"):
		main.navigate("career")


func _render_setup(reopening: bool) -> void:
	if reopening:
		var closure := SmaKit.card(12)
		var closure_box := SmaKit.vbox(3)
		closure.add_child(closure_box)
		closure_box.add_child(SmaKit.label(I18n.t("fund.close.title"), 14))
		closure_box.add_child(SmaKit.muted(I18n.t("fund.closeReason.%s" % String(
			game.fund.get("closeReason", ""))), 11))
		_body.add_child(closure)
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(8)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.reopenTitle" if reopening
		else "fund.setupTitle"), 15))
	box.add_child(SmaKit.muted(I18n.t("fund.setupSubtitle"), 11))
	var grid := GridContainer.new()
	grid.columns = 1 if _mobile_layout else 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)

	var name_input := LineEdit.new()
	name_input.text = I18n.t("fund.defaultName")
	name_input.max_length = 36
	name_input.custom_minimum_size.x = 200
	grid.add_child(_field("fund.nameLabel", name_input))

	var strategy := OptionButton.new()
	var strategy_keys: Array = SmaFund.STRATEGIES.keys()
	for index in strategy_keys.size():
		strategy.add_item(I18n.t(String(SmaFund.STRATEGIES[strategy_keys[index]]["nameKey"])))
	strategy.selected = 0
	strategy.custom_minimum_size.x = 180
	grid.add_child(_field("fund.strategyLabel", strategy))

	var risk := OptionButton.new()
	var risk_keys: Array = SmaFund.RISK_PROFILES.keys()
	for index in risk_keys.size():
		risk.add_item(I18n.t(String(SmaFund.RISK_PROFILES[risk_keys[index]]["nameKey"])))
	risk.selected = 1
	risk.custom_minimum_size.x = 160
	grid.add_child(_field("fund.riskLabel", risk))

	var aum := OptionButton.new()
	for index in SmaFund.AUM_OPTIONS.size():
		aum.add_item(SmaFormat.compact(float(SmaFund.AUM_OPTIONS[index])))
	aum.selected = 1
	aum.custom_minimum_size.x = 130
	grid.add_child(_field("fund.aumLabel", aum))

	var management := OptionButton.new()
	var rates := [0.01, 0.02]
	if SmaAcademy.has_license(game.academy, "steward"):
		rates.append_array([0.015, 0.025])
	for rate: float in rates:
		management.add_item(I18n.t("fund.managementFeeOption", {"value": SmaFormat.num(rate * 100.0, 1)}))
	management.selected = 1
	grid.add_child(_field("fund.managementFeeLabel", management))

	var performance := OptionButton.new()
	performance.add_item(I18n.t("fund.performanceFeeOption", {"value": 10}))
	performance.add_item(I18n.t("fund.performanceFeeOption", {"value": 20}))
	performance.selected = 1
	grid.add_child(_field("fund.performanceFeeLabel", performance))

	var benchmark := OptionButton.new()
	var benchmark_keys: Array = SmaFund.BENCHMARKS.keys()
	for index in benchmark_keys.size():
		benchmark.add_item(I18n.t(String(SmaFund.BENCHMARKS[benchmark_keys[index]]["nameKey"])))
	grid.add_child(_field("fund.benchmarkLabel", benchmark))

	var hurdle := OptionButton.new()
	for value in SmaFund.HURDLE_OPTIONS:
		hurdle.add_item(I18n.t("fund.hurdleOption", {"value": int(float(value) * 100.0)}))
	grid.add_child(_field("fund.hurdleLabel", hurdle))

	var leverage := OptionButton.new()
	leverage.add_item(I18n.t("fund.leverageOff"))
	leverage.add_item(I18n.t("fund.leverageOn"))
	grid.add_child(_field("fund.leverageLabel", leverage))

	var tax := OptionButton.new()
	var tax_keys: Array = SmaFund.TAX_PROFILES.keys()
	for index in tax_keys.size():
		tax.add_item(I18n.t(String(SmaFund.TAX_PROFILES[tax_keys[index]]["nameKey"])))
	grid.add_child(_field("fund.taxLabel", tax))

	var preview_card := PanelContainer.new()
	preview_card.name = "FundSetupStrategyPreview"
	preview_card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.BORDER, 8, false))
	var preview_box := SmaKit.vbox(3)
	preview_card.add_child(preview_box)
	var preview_title := SmaKit.label("", 12, SmaUiTheme.ACCENT)
	preview_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var preview_mandate := SmaKit.muted("", 11)
	preview_mandate.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var preview_perk := SmaKit.label("", 10, SmaUiTheme.GOLD)
	preview_perk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_box.add_child(preview_title)
	preview_box.add_child(preview_mandate)
	preview_box.add_child(preview_perk)
	var sync_strategy_preview := func(idx: int) -> void:
		var sid := String(strategy_keys[clampi(idx, 0, strategy_keys.size() - 1)])
		var spec: Dictionary = SmaFund.STRATEGIES[sid]
		preview_title.text = I18n.t("fund.setupStrategyTitle", {
			"name": I18n.t(String(spec["nameKey"])),
			"desc": I18n.t(String(spec["descKey"])),
		})
		preview_mandate.text = I18n.t(String(spec["mandateKey"]))
		preview_perk.text = "★ " + I18n.t(String(spec["perkKey"]))
	sync_strategy_preview.call(strategy.selected)
	strategy.item_selected.connect(sync_strategy_preview)
	box.add_child(preview_card)

	var create := SmaKit.button(I18n.t("fund.reopen" if reopening else "fund.create"),
		Callable(), true)
	create.pressed.connect(func():
		game.create_fund({
			"name": name_input.text,
			"strategy": String(strategy_keys[strategy.selected]),
			"riskProfile": String(risk_keys[risk.selected]),
			"initialAum": SmaFund.AUM_OPTIONS[aum.selected],
			"managementRate": rates[management.selected],
			"performanceRate": 0.1 if performance.selected == 0 else 0.2,
			"benchmarkId": String(benchmark_keys[benchmark.selected]),
			"hurdleRate": SmaFund.HURDLE_OPTIONS[hurdle.selected],
			"leverageEnabled": leverage.selected == 1,
			"taxProfileId": String(tax_keys[tax.selected]),
		})
		refresh())
	box.add_child(create)
	box.add_child(SmaKit.wrapped(I18n.t("fund.setupNote", {
		"fee": "2%", "interval": SmaFund.FEE_INTERVAL}), 10, SmaUiTheme.MUTED))
	_body.add_child(card)


func _field(label_key: String, control: Control) -> VBoxContainer:
	var box := SmaKit.vbox(1)
	box.add_child(SmaKit.caption(I18n.t(label_key)))
	box.add_child(control)
	return box


func _render_metrics() -> void:
	var metrics: Dictionary = game.fund_metrics()
	if metrics.is_empty():
		return
	var values: Array = []
	var dates: Array = []
	for entry in game.fund.get("history", []):
		values.append(float(entry.get("navPerUnit", 1.0)))
		dates.append(SmaCalendar.iso_date(int(entry.get("day", 0))))
	values.append(float(metrics["navPerUnit"]))
	dates.append(SmaCalendar.iso_date(game.get_day()))
	var chart_card := SmaKit.card(12)
	var chart_box := SmaKit.vbox(4)
	chart_card.add_child(chart_box)
	chart_box.add_child(SmaKit.label(I18n.t("fund.chart.title"), 14))
	var chart := SmaLineChart.new()
	chart.custom_minimum_size.y = 150
	chart_box.add_child(chart)
	chart.set_series(values, SmaUiTheme.ACCENT, "number")
	chart.readout_digits = 4
	chart.set_x_labels(dates, I18n.t("fund.chart.title"))
	chart_box.add_child(SmaKit.muted(I18n.t("fund.chart.note"), 10))
	_body.add_child(chart_card)

	var grid := GridContainer.new()
	grid.columns = 2 if _mobile_layout else 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.add_child(_stat("fund.stats.aum", SmaFormat.compact(float(metrics["nav"])),
		I18n.t("fund.stats.aumSub", {"count": game.fund["clients"].size()})))
	grid.add_child(_stat("fund.stats.navPerUnit",
		SmaFormat.money(float(metrics["navPerUnit"]), 4),
		I18n.t("fund.stats.navSub", {"units": SmaFormat.num(float(metrics["units"]), 0)})))
	grid.add_child(_stat("fund.stats.totalReturn",
		SmaFormat.pct(float(metrics["totalReturn"]), 2),
		I18n.t("fund.stats.vsBenchmark", {
			"value": SmaFormat.pct(float(metrics["alpha"]), 2)}),
		float(metrics["totalReturn"])))
	grid.add_child(_stat("fund.stats.drawdown",
		SmaFormat.pct_plain(float(metrics["drawdown"]), 2),
		I18n.t("fund.stats.drawdownSub", {"limit": metrics.drawdownLimit}),
		-float(metrics["drawdown"])))
	grid.add_child(_stat("fund.stats.cashRatio",
		SmaFormat.pct_plain(float(metrics["cashRatio"]), 2),
		I18n.t("fund.stats.cashSub", {
			"min": SmaFormat.num(float(metrics["cashFloorPct"]), 2) + "%"})))
	grid.add_child(_stat("fund.stats.companyCash",
		SmaFormat.money(float(game.fund["companyCash"])),
		I18n.t("fund.stats.companyCashSub", {
			"value": SmaFormat.money(float(game.fund.get("withdrawnToPersonal", 0.0)))})))
	grid.add_child(_stat("fund.stats.managementFees",
		SmaFormat.money(float(game.fund["managementFees"])),
		I18n.t("fund.stats.feeSub", {"days": maxi(0, int(game.fund["lastFeeDay"])
			+ SmaFund.FEE_INTERVAL - game.get_day())})))
	grid.add_child(_stat("fund.stats.performanceFees",
		SmaFormat.money(float(game.fund["performanceFees"])),
		I18n.t("fund.stats.hwmSub", {
			"value": SmaFormat.money(float(game.fund["highWaterMark"]), 4)})))
	_body.add_child(grid)
	var perk_strip := _build_perk_strip(false)
	if perk_strip != null:
		perk_strip.name = "FundPerkStrip"
		_body.add_child(perk_strip)
	_render_strategy_mandate()
	_render_awards_banner()
	_render_risk(metrics)


func _render_strategy_mandate() -> void:
	var strat: Dictionary = game.fund_strategy_status()
	if strat.is_empty():
		return
	var status := String(strat.get("status", "neutral"))
	var status_color := SmaUiTheme.POSITIVE if status == "aligned" \
		else (SmaUiTheme.WARNING if status == "drift" else SmaUiTheme.INFO)
	var bear_stress: Dictionary = game.fund.get("bearStress", {})
	var bear_active := bool(bear_stress.get("active", false))
	var panel := PanelContainer.new()
	panel.name = "FundStrategyMandate"
	var border := SmaUiTheme.WARNING if bear_active and float(strat.get("bearShield", 0.0)) < 0.50 \
		else (status_color if status != "neutral" else SmaUiTheme.BORDER)
	panel.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, border, 8, false))
	var box := SmaKit.vbox(4)
	panel.add_child(box)
	var head := SmaKit.flow(6)
	head.add_child(SmaKit.label(I18n.t("fund.strategyStatus.title", {
		"strategy": I18n.t(String(strat.get("nameKey", "fund.strategy.longOnly.name"))),
	}), 12, SmaUiTheme.ACCENT))
	head.add_child(SmaKit.badge(I18n.t("fund.strategyStatus.badge.%s" % status),
		SmaUiTheme.PANEL, status_color))
	var fee_disc := int(strat.get("feeDiscountPct", 0))
	if fee_disc > 0:
		head.add_child(SmaKit.badge(I18n.t("fund.strategyStatus.feeBadge", {
			"discount": fee_disc}), SmaUiTheme.PANEL, SmaUiTheme.GOLD))
	box.add_child(head)
	var params: Dictionary = strat.get("params", {}).duplicate(true)
	if params.has("regime"):
		params["regime"] = I18n.t("macro.regime.%s" % String(params["regime"]))
	var summary := SmaKit.label(I18n.t(String(strat.get("summaryKey", "")), params), 11, SmaUiTheme.TEXT)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(summary)
	var rule_line := SmaKit.muted("%s · %s" % [
		I18n.t(String(strat.get("mandateKey", ""))),
		I18n.t(String(strat.get("perkKey", ""))),
	], 10)
	rule_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(rule_line)
	if bear_active:
		var shield_pct := int(round(float(strat.get("bearShield", 0.0)) * 100.0))
		var drop_txt := SmaFormat.pct(float(bear_stress.get("marketDropPct", 0.0)), 1)
		var bear_color := SmaUiTheme.POSITIVE if shield_pct >= 50 else SmaUiTheme.WARNING
		var bear_lbl := SmaKit.label(I18n.t("fund.bearStress.banner", {
			"drop": drop_txt, "shield": shield_pct}), 10, bear_color)
		bear_lbl.name = "FundBearStressBanner"
		bear_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(bear_lbl)
	var waves := int(bear_stress.get("wavesTriggered", 0))
	if waves > 0:
		box.add_child(SmaKit.muted(I18n.t("fund.bearStress.wavesCount", {"count": waves}), 10))
	_body.add_child(panel)


func _render_awards_banner() -> void:
	var awards: Array = game.fund_awards()
	var days_left: int = game.days_until_fund_award()
	var next_season := awards.size() + 1
	var trophies := SmaEndgame.total_fund_trophies(game.fund)
	var panel := PanelContainer.new()
	panel.name = "FundAwardsCabinet"
	var border := SmaUiTheme.GOLD if trophies > 0 else SmaUiTheme.BORDER
	panel.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, border, 8, false))
	var box := SmaKit.vbox(4)
	panel.add_child(box)
	var head := SmaKit.flow(6)
	var heading := I18n.t("fund.award.cabinetTitle", {"trophies": trophies, "seasons": awards.size()})
	head.add_child(SmaKit.label(heading, 11, SmaUiTheme.GOLD if trophies > 0 else SmaUiTheme.ACCENT))
	var next_key := "fund.award.nextAnnual" if next_season % 4 == 0 else "fund.award.nextSeason"
	head.add_child(SmaKit.badge(I18n.t(next_key, {"season": next_season, "days": days_left}),
		SmaUiTheme.PANEL, SmaUiTheme.INFO))
	box.add_child(head)
	if awards.is_empty():
		var hint := SmaKit.muted(I18n.t("fund.award.emptyHint", {"interval": SmaEndgame.AWARD_INTERVAL}), 10)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hint)
	else:
		var recent: Array = awards.slice(maxi(0, awards.size() - 4))
		recent.reverse()
		for rec: Dictionary in recent:
			var badge_names: PackedStringArray = []
			for b in rec.get("badges", []):
				badge_names.append(I18n.t("fund.award.badge.%s" % String(b)))
			var tag := ("Y%d" % int(int(rec["season"]) / 4)) if bool(rec.get("annual", false)) \
				else ("S%d" % int(rec["season"]))
			var line := SmaKit.muted(I18n.t("fund.award.row", {
				"tag": tag,
				"day": int(rec.get("day", 0)) + 1,
				"rank": int(rec.get("rank", 1)),
				"total": int(rec.get("totalPeers", 6)),
				"badges": " · ".join(badge_names),
				"prize": SmaFormat.money(float(rec.get("walletPrize", 0.0))),
			}), 10)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(line)
	_body.add_child(panel)


func _build_perk_strip(mandate_only: bool) -> Control:
	var perks: Dictionary = game.office_perks()
	var sources: Dictionary = game.office_perk_sources()
	var pills: Array[Array] = []
	var src_lines: PackedStringArray = []

	var trust_pts := int(perks.get("clientTrustBonus", 0))
	if trust_pts > 0:
		pills.append([I18n.t("office.perkBarTrust", {"pts": trust_pts}),
			SmaUiTheme.GOLD if bool(perks.get("hasPrivateVault", false)) else SmaUiTheme.POSITIVE])
		var ts := SmaKit.format_perk_sources(sources.get("clientTrustBonus", []))
		if ts != "":
			src_lines.append("%s: %s" % [I18n.t("fund.clients.trust"), ts])

	var spread_pct := int(perks.get("executionImprovementPct", 0))
	if spread_pct > 0:
		pills.append([I18n.t("office.perkBarSpread", {"pct": spread_pct}),
			SmaUiTheme.GOLD if bool(perks.get("hasQuantCluster", false)) else SmaUiTheme.INFO])
		var ss := SmaKit.format_perk_sources(sources.get("executionImprovementPct", []))
		if ss != "":
			src_lines.append("%s: %s" % [I18n.t("office.source.spreadLabel"), ss])

	if not mandate_only:
		var grace_days := int(perks.get("redemptionGraceBonus", 0))
		if grace_days > 0:
			pills.append([I18n.t("office.perkBarGrace", {"days": grace_days}),
				SmaUiTheme.GOLD if bool(perks.get("hasPrivateVault", false)) else SmaUiTheme.ACCENT])
			var gs := SmaKit.format_perk_sources(sources.get("redemptionGraceBonus", []))
			if gs != "":
				src_lines.append("%s: %s" % [I18n.t("office.source.graceLabel"), gs])
		var alloc_pct := int(perks.get("privateAllocationBonusPct", 0))
		if alloc_pct > 0:
			pills.append([I18n.t("office.perkBarAlloc", {"pct": alloc_pct}),
				SmaUiTheme.GOLD if bool(perks.get("hasPenthouse", false)) else SmaUiTheme.ACCENT])
			var als := SmaKit.format_perk_sources(sources.get("privateAllocationBonusPct", []))
			if als != "":
				src_lines.append("%s: %s" % [I18n.t("office.source.allocLabel"), als])

	if pills.is_empty():
		return null
	var has_prestige := bool(perks.get("hasPrivateVault", false)) \
		or bool(perks.get("hasQuantCluster", false)) \
		or bool(perks.get("hasPenthouse", false))
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.GOLD if has_prestige else SmaUiTheme.BORDER, 8, false))
	var box := SmaKit.vbox(4)
	panel.add_child(box)
	var row := SmaKit.flow(6)
	row.add_child(SmaKit.label(I18n.t("office.source.fundHeading"), 11,
		SmaUiTheme.GOLD if has_prestige else SmaUiTheme.ACCENT))
	for p: Array in pills:
		row.add_child(SmaKit.badge(String(p[0]), SmaUiTheme.PANEL, p[1]))
	box.add_child(row)
	if not src_lines.is_empty():
		var detail := SmaKit.muted(" | ".join(src_lines), 10)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(detail)
	return panel


func _stat(label_key: String, value: String, sub: String, tone: float = 0.0) -> PanelContainer:
	var card := SmaKit.card(10)
	var box := SmaKit.vbox(2)
	card.add_child(box)
	box.add_child(SmaKit.caption(I18n.t(label_key)))
	box.add_child(SmaKit.label(value, 15, SmaKit.value_color(tone) if tone != 0.0
		else SmaUiTheme.TEXT))
	box.add_child(SmaKit.muted(sub, 10))
	return card


func _render_risk(metrics: Dictionary) -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.risk.title"), 14))
	var top_name := String(metrics["topTicker"])
	var top_limit := float(metrics["maxPositionPct"])
	var top_weight := float(metrics["topWeight"])
	var macro_top: Dictionary = metrics.get("topMacroHedge", {})
	var macro_weight := float(macro_top.get("weight", 0.0))
	if macro_weight > top_weight:
		var asset_id := String(macro_top["assetId"])
		var definition := SmaBonds.bond_def(asset_id) if asset_id == "gov10" else SmaCommodities.definition(asset_id)
		top_name = I18n.t(definition["nameKey"])
		top_limit = SmaFund.MACRO_HEDGE_MAX_WEIGHT * 100.0
		top_weight = macro_weight
	var rows := [
		["fund.risk.cash", SmaFormat.pct_plain(float(metrics["cashRatio"]), 2),
			I18n.t("fund.risk.cashFloor", {
				"value": SmaFormat.num(float(metrics["cashFloorPct"]), 2) + "%"}),
			bool(metrics["cashBreach"])],
		["fund.risk.leverage", SmaFormat.num(float(metrics["leverage"]), 2) + "x",
			I18n.t("fund.risk.maxLeverage", {
				"value": SmaFormat.num(float(metrics["leverageLimit"]), 2) + "x"}),
			bool(metrics["leverageBreach"])],
		["fund.risk.topPosition", "%s · %s" % [top_name, SmaFormat.pct_plain(top_weight, 1)] if not top_name.is_empty() else "—",
			I18n.t("fund.risk.maxPosition", {
				"value": SmaFormat.pct_plain(top_limit, 2)}),
			bool(metrics["positionBreach"]) or bool(metrics.get("macroHedgeBreach", false))],
		["fund.risk.drawdown", SmaFormat.pct_plain(float(metrics["drawdown"]), 2),
			I18n.t("fund.risk.maxDrawdown", {"value": str(metrics.drawdownLimit)}),
			float(metrics["drawdown"]) >= metrics.drawdownLimit],
	]
	for row in rows:
		var line := SmaKit.adaptive_stack(_mobile_layout, 8)
		line.add_child(SmaKit.label(I18n.t(String(row[0])), 11))
		if not _mobile_layout:
			line.add_child(SmaKit.hspacer())
		line.add_child(SmaKit.label(String(row[1]), 11))
		line.add_child(SmaKit.muted(String(row[2]), 10))
		line.add_child(SmaKit.label(I18n.t("fund.risk.breach" if bool(row[3])
			else "fund.risk.ok"), 10,
			SmaUiTheme.WARNING if bool(row[3]) else SmaUiTheme.POSITIVE))
		box.add_child(line)
	box.add_child(SmaKit.muted(I18n.t("fund.risk.days", {
		"days": int(metrics["riskDays"]), "max": SmaFund.MAX_RISK_DAYS}), 10))
	_body.add_child(card)


func _render_trading() -> void:
	var metrics: Dictionary = game.fund_metrics()
	var tickers: Array = game.fund_quotes().keys()
	tickers.sort()
	if _selected_ticker == "" or not tickers.has(_selected_ticker):
		_selected_ticker = String(tickers[0])
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.trade.title"), 14))
	box.add_child(SmaKit.muted(I18n.t("fund.trade.subtitle"), 11))
	box.add_child(SmaKit.muted(I18n.t("fund.trade.cash", {
		"value": SmaFormat.money(float(game.fund["account"]["cash"]))}), 11))
	var row := SmaKit.adaptive_stack(_mobile_layout, 8)
	var select := OptionButton.new()
	for index in tickers.size():
		select.add_item(String(tickers[index]))
		if String(tickers[index]) == _selected_ticker:
			select.selected = index
	select.custom_minimum_size.x = 160
	select.item_selected.connect(func(index):
		_selected_ticker = String(tickers[index])
		_update_liquidity_warning())
	row.add_child(select)
	var qty := SpinBox.new()
	qty.min_value = 1
	qty.max_value = 1000000
	qty.step = 1
	qty.value = _trade_qty
	qty.custom_minimum_size.x = 110
	qty.value_changed.connect(func(value):
		_trade_qty = int(value)
		_update_liquidity_warning())
	row.add_child(qty)
	var btn_bar := SmaKit.flow(6)
	btn_bar.add_child(SmaKit.button(I18n.t("fund.trade.buy"), _buy, true))
	btn_bar.add_child(SmaKit.button(I18n.t("fund.trade.sell"), _sell))
	btn_bar.add_child(SmaKit.button(I18n.t("fund.trade.short"), _short))
	btn_bar.add_child(SmaKit.button(I18n.t("fund.trade.cover"), _cover))
	row.add_child(btn_bar)
	box.add_child(row)
	var sizes := SmaKit.flow(5)
	for pct in [5,10,20]:
		sizes.add_child(SmaKit.button("%s%% NAV"%pct,func():
			var q: Dictionary = game.fund_quotes()
			if q.has(_selected_ticker):
				qty.value = floori(game.fund_metrics().nav*pct/100.0/maxf(0.01,q[_selected_ticker].last))))
	box.add_child(sizes)
	box.add_child(SmaKit.button(I18n.t("desk22.jump"),func(): game.open_trade_for(_selected_ticker,"fund"),true))
	_liquidity_warning = SmaKit.label("", 11, SmaUiTheme.WARNING)
	_liquidity_warning.name = "FundLiquidityImpactWarning"
	_liquidity_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_liquidity_warning)
	_update_liquidity_warning()
	var positions := SmaFund.position_rows(game.fund["account"], game.fund_quotes())
	if positions.is_empty():
		box.add_child(SmaKit.muted(I18n.t("fund.trade.noPositions"), 12))
	else:
		box.add_child(SmaKit.header_row(
			["fund.trade.ticker", "fund.trade.qty", "fund.trade.avgCost",
				"fund.trade.value", "fund.trade.pnl", "fund.trade.weight"],
			[1.1, 0.8, 1.0, 1.0, 1.0, 0.8],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
		for position in positions:
			var pnl := float(position["pnl"])
			var pqty := int(position["qty"])
			var weight := float(position["value"]) / maxf(1.0, float(metrics["nav"])) * 100.0
			var jump := SmaKit.button(position.ticker+" · "+I18n.t("desk22.chart"),game.open_trade_for.bind(position.ticker,"fund"))
			jump.name = "FundChart_"+position.ticker
			box.add_child(jump)
			var tk_label := String(position["ticker"]) + (" [S]" if pqty < 0 else "")
			box.add_child(SmaKit.data_row([
				tk_label, SmaFormat.num(float(pqty), 0),
				SmaFormat.money(float(position["avgCost"])),
				SmaFormat.money(float(position["value"])),
				SmaFormat.signed_money(pnl), SmaFormat.pct_plain(weight, 1),
			], [1.1, 0.8, 1.0, 1.0, 1.0, 0.8],
			[SmaUiTheme.WARNING if pqty < 0 else SmaUiTheme.TEXT, SmaUiTheme.TEXT, SmaUiTheme.MUTED, SmaUiTheme.TEXT,
				SmaKit.value_color(pnl), SmaUiTheme.MUTED],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
	_body.add_child(card)


func _buy() -> void:
	game.fund_buy(_selected_ticker, _trade_qty)
	refresh()


func _sell() -> void:
	game.fund_sell(_selected_ticker, _trade_qty)
	refresh()


func _short() -> void:
	game.fund_short(_selected_ticker, _trade_qty)
	refresh()


func _cover() -> void:
	game.fund_cover(_selected_ticker, _trade_qty)
	refresh()


func _render_macro_hedges() -> void:
	var quotes: Dictionary = game.fund_macro_hedge_quotes()
	var held: Dictionary = game.fund["account"].get("macroHedges", {})
	var blocked: bool = game.is_story_paused() or game.is_fast_forwarding() or game.is_career_suspended()
	var card := SmaKit.card(6 if _mobile_layout else 9)
	card.name = "FundMacroHedgeCard"
	var body := SmaKit.vbox(4)
	card.add_child(body)
	var head := SmaKit.flow(6)
	head.add_child(SmaKit.label(I18n.t("fund.macroHedge.title"), 15, SmaUiTheme.ACCENT))
	var regime := String(quotes.get("gov10", {}).get("regime", "neutral"))
	head.add_child(SmaKit.badge(I18n.t("macro.regime." + regime), SmaUiTheme.PANEL, SmaUiTheme.TEXT))
	if game.fund["strategy"] == "macro":
		head.add_child(SmaKit.badge(I18n.t("fund.macroHedge.zeroFee"), SmaUiTheme.PANEL, SmaUiTheme.POSITIVE))
	body.add_child(head)
	var cap := {"pct": SmaFormat.pct_plain(SmaFund.MACRO_HEDGE_MAX_WEIGHT * 100.0, 0)}
	var caption := SmaKit.muted(I18n.t("fund.macroHedge.limitShort" if _mobile_layout else "fund.macroHedge.limit", cap), 11)
	caption.tooltip_text = I18n.t("fund.macroHedge.limit", cap)
	caption.mouse_filter = Control.MOUSE_FILTER_PASS
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(caption)
	var assets := SmaKit.adaptive_stack(_mobile_layout, 4 if _mobile_layout else 6)
	body.add_child(assets)
	for asset_id: String in SmaFund.MACRO_HEDGE_ASSETS:
		var quote: Dictionary = quotes[asset_id]
		var quantity := int(held.get(asset_id, {}).get("qty", 0))
		var tile := SmaKit.card(5 if _mobile_layout else 7)
		tile.name = "FundMacroAsset_" + asset_id
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var box := SmaKit.vbox(2)
		tile.add_child(box)
		var heading := SmaKit.flow(4)
		heading.add_child(SmaKit.label(I18n.t(quote["nameKey"]), 12))
		if bool(quote["aligned"]):
			heading.add_child(SmaKit.label(I18n.t("fund.macroHedge.aligned"), 11, SmaUiTheme.POSITIVE))
		box.add_child(heading)
		var price := float(quote["price"])
		var price_row := SmaKit.flow(4)
		price_row.add_child(SmaKit.label(I18n.t("fund.macroHedge.price", {
			"price": SmaFormat.money(price), "unit": I18n.t(quote["unitKey"]),
		}), 11))
		var change := float(quote["changePct"])
		price_row.add_child(SmaKit.label(SmaFormat.pct(change), 11, SmaKit.value_color(change)))
		box.add_child(price_row)
		var position := SmaKit.muted(I18n.t("fund.macroHedge.position", {
			"qty": quantity, "value": SmaFormat.money(quantity * price),
		}), 11)
		position.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(position)
		var actions := SmaKit.flow(4)
		for budget in [25000, 50000]:
			var buy := SmaKit.button(I18n.t("fund.macroHedge.buy", {"amount": SmaFormat.money(budget, 0)}),
				_buy_macro_hedge.bind(asset_id, budget))
			buy.name = "FundMacroBuy%d_%s" % [budget, asset_id]
			buy.disabled = blocked
			SmaKit.set_small_font(buy, 11)
			actions.add_child(buy)
		var sell := SmaKit.button(I18n.t("fund.macroHedge.close"),
			func(): game.fund_sell_macro_hedge(asset_id, quantity))
		sell.name = "FundMacroSell_" + asset_id
		sell.disabled = blocked or quantity == 0
		SmaKit.set_small_font(sell, 11)
		actions.add_child(sell)
		box.add_child(actions)
		assets.add_child(tile)
	_body.add_child(card)


func _buy_macro_hedge(asset_id: String, budget: int) -> void:
	var price := float(game.fund_macro_hedge_quotes()[asset_id]["price"])
	game.fund_buy_macro_hedge(asset_id, floori(float(budget) / price))


func _render_hedge_desk() -> void:
	var quotes: Dictionary = game.fund_quotes()
	var exp: Dictionary = game.fund_exposure_summary()
	var blocked: bool = game.is_story_paused() or game.is_fast_forwarding() or game.is_career_suspended()

	# 1. Exposure & One-Click Beta-Neutral Hedge Card
	var exp_card := PanelContainer.new()
	exp_card.name = "HedgeExposureCard"
	exp_card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.ACCENT, 12, false))
	var ebox := SmaKit.vbox(8)
	exp_card.add_child(ebox)
	var ettl := SmaKit.label("◆ " + I18n.t("hedge.exposure.title"), 15, SmaUiTheme.ACCENT)
	ettl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ebox.add_child(ettl)
	var esub := SmaKit.muted(I18n.t("hedge.exposure.subtitle"), 11)
	esub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ebox.add_child(esub)

	var pbeta := float(exp.get("portfolioBeta", 0.0))
	if absf(pbeta) < 0.005:
		pbeta = 0.0
	var beta_col := SmaUiTheme.POSITIVE if absf(pbeta) <= 0.15 else (
		SmaUiTheme.GOLD if absf(pbeta) <= 0.55 else SmaUiTheme.WARNING)
	var kpi := GridContainer.new()
	kpi.columns = 2 if _mobile_layout else 4
	kpi.add_theme_constant_override("h_separation", 8)
	kpi.add_theme_constant_override("v_separation", 6)
	kpi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for spec in [
		[I18n.t("hedge.kpi.gross"), SmaFormat.pct_plain(float(exp.get("grossPct", 0.0)), 1), SmaUiTheme.TEXT],
		[I18n.t("hedge.kpi.net"), SmaFormat.pct(float(exp.get("netPct", 0.0)), 1), SmaUiTheme.INFO],
		[I18n.t("hedge.kpi.longShort"), "%s / %s" % [
			SmaFormat.compact(float(exp.get("longValue", 0.0))),
			SmaFormat.compact(float(exp.get("shortValue", 0.0))),
		], SmaUiTheme.GOLD],
		[I18n.t("hedge.kpi.beta"), "%.2f" % pbeta, beta_col],
	]:
		var cell := SmaKit.card(8)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cb := SmaKit.vbox(2)
		cell.add_child(cb)
		var kl := SmaKit.caption(String(spec[0]))
		kl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.add_child(kl)
		var vl := SmaKit.label(String(spec[1]), 14, spec[2])
		vl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.add_child(vl)
		kpi.add_child(cell)
	ebox.add_child(kpi)

	var h_act := String(exp.get("hedgeAction", "neutral"))
	var h_qty := int(exp.get("hedgeQty", 0))
	var mkt_short := int(exp.get("mktShortQty", 0))
	var hedge_note_txt := I18n.t("hedge.beta.alreadyNeutral", {"beta": "%.2f" % pbeta})
	if h_act == "short":
		hedge_note_txt = I18n.t("hedge.beta.planShort", {
			"qty": h_qty,
			"price": SmaFormat.money(float(exp.get("mktPrice", 100.0))),
			"after": "%.2f" % float(exp.get("projectedBeta", 0.0)),
		})
	elif h_act == "cover":
		hedge_note_txt = I18n.t("hedge.beta.planCover", {
			"qty": h_qty,
			"after": "%.2f" % float(exp.get("projectedBeta", 0.0)),
		})
	elif bool(exp.get("cappedByLeverage", false)):
		hedge_note_txt = I18n.t("hedge.beta.cappedFull", {
			"limit": SmaFormat.pct_plain(float(exp.get("leverageLimitPct", 100.0)), 0),
		})
	var hnote := SmaKit.label(hedge_note_txt, 11, SmaUiTheme.MUTED)
	hnote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ebox.add_child(hnote)
	if bool(exp.get("cappedByLeverage", false)) and h_qty > 0:
		var cap_lbl := SmaKit.label(I18n.t("hedge.beta.cappedNote", {
			"limit": SmaFormat.pct_plain(float(exp.get("leverageLimitPct", 100.0)), 0),
		}), 10, SmaUiTheme.WARNING)
		cap_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ebox.add_child(cap_lbl)

	var hrow: Container = SmaKit.vbox(5) if _mobile_layout else SmaKit.flow(8)
	var beta_btn := SmaKit.button(I18n.t("hedge.beta.execBtn"), func():
		var res: Dictionary = game.execute_fund_beta_hedge()
		if bool(res.get("ok", false)):
			refresh("fund"), h_act != "neutral" and h_qty > 0)
	beta_btn.name = "HedgeBetaBtn"
	beta_btn.disabled = blocked or h_act == "neutral" or h_qty <= 0
	if _mobile_layout:
		beta_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hrow.add_child(beta_btn)

	if mkt_short > 0:
		var clr_btn := SmaKit.button(I18n.t("hedge.beta.clearBtn", {"qty": mkt_short}), func():
			var res: Dictionary = game.clear_fund_mkt_hedge()
			if bool(res.get("ok", false)):
				refresh("fund"))
		clr_btn.name = "HedgeClearMktBtn"
		clr_btn.disabled = blocked
		if _mobile_layout:
			clr_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hrow.add_child(clr_btn)
	ebox.add_child(hrow)
	_body.add_child(exp_card)

	# 2. Atomic Pair Trade Builder Card
	var pcard := SmaKit.card(12)
	pcard.name = "PairTradeBuilderCard"
	var pbox := SmaKit.vbox(8)
	pcard.add_child(pbox)
	var pttl := SmaKit.label("★ " + I18n.t("hedge.pair.title"), 15, SmaUiTheme.GOLD)
	pttl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pbox.add_child(pttl)
	var psub := SmaKit.muted(I18n.t("hedge.pair.subtitle"), 11)
	psub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pbox.add_child(psub)

	var ideas: Array[Dictionary] = game.fund_suggested_pairs()
	if not ideas.is_empty():
		var idea_lbl := SmaKit.caption(I18n.t("hedge.pair.ideasLabel"))
		idea_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pbox.add_child(idea_lbl)
		var idea_row: Container = SmaKit.vbox(4) if _mobile_layout else SmaKit.flow(6)
		for idea: Dictionary in ideas:
			var lt := String(idea["longTicker"])
			var st_tk := String(idea["shortTicker"])
			var tag := "%s▲ %s / ▼ %s (%s)" % [
				"★ " if bool(idea.get("isWave", false)) else "",
				lt, st_tk, I18n.t(String(idea["rationaleKey"])),
			]
			var ibtn := SmaKit.button(tag, func():
				_pair_long = lt
				_pair_short = st_tk
				refresh("pair"), lt == _pair_long and st_tk == _pair_short)
			if _mobile_layout:
				ibtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			SmaKit.set_small_font(ibtn, 10)
			idea_row.add_child(ibtn)
		pbox.add_child(idea_row)

	var tickers: Array = SmaCompanyCatalog.load_companies().keys()
	tickers.sort()
	if not tickers.has(_pair_long):
		_pair_long = String(tickers[0])
	if not tickers.has(_pair_short) or _pair_short == _pair_long:
		_pair_short = String(tickers[1 if tickers.size() > 1 else 0])

	var form := GridContainer.new()
	form.columns = 1 if _mobile_layout else 3
	form.add_theme_constant_override("h_separation", 8)
	form.add_theme_constant_override("v_separation", 6)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var lcol := SmaKit.vbox(2)
	lcol.add_child(SmaKit.label("▲ " + I18n.t("hedge.pair.longLeg"), 10, SmaUiTheme.POSITIVE))
	var lsel := OptionButton.new()
	lsel.clip_text = true
	lsel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in tickers.size():
		var tk := String(tickers[i])
		lsel.add_item("%s · %s" % [tk, SmaFormat.money(float(quotes.get(tk, {}).get("last", 0.0)))])
		if tk == _pair_long:
			lsel.selected = i
	lsel.item_selected.connect(func(idx: int):
		_pair_long = String(tickers[idx])
		refresh("pair"))
	lcol.add_child(lsel)
	form.add_child(lcol)

	var scol := SmaKit.vbox(2)
	scol.add_child(SmaKit.label("▼ " + I18n.t("hedge.pair.shortLeg"), 10, SmaUiTheme.NEGATIVE))
	var ssel := OptionButton.new()
	ssel.clip_text = true
	ssel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in tickers.size():
		var tk := String(tickers[i])
		ssel.add_item("%s · %s" % [tk, SmaFormat.money(float(quotes.get(tk, {}).get("last", 0.0)))])
		if tk == _pair_short:
			ssel.selected = i
	ssel.item_selected.connect(func(idx: int):
		_pair_short = String(tickers[idx])
		refresh("pair"))
	scol.add_child(ssel)
	form.add_child(scol)

	var ncol := SmaKit.vbox(2)
	ncol.add_child(SmaKit.label(I18n.t("hedge.pair.legSize"), 10, SmaUiTheme.MUTED))
	var nsel := OptionButton.new()
	nsel.clip_text = true
	nsel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sizes := [10000.0, 25000.0, 50000.0, 100000.0]
	for i in sizes.size():
		nsel.add_item(SmaFormat.compact(sizes[i]))
		if is_equal_approx(sizes[i], _pair_notional):
			nsel.selected = i
	nsel.item_selected.connect(func(idx: int):
		_pair_notional = float(sizes[idx])
		refresh("pair"))
	ncol.add_child(nsel)
	form.add_child(ncol)
	pbox.add_child(form)

	var cat := SmaCompanyCatalog.load_companies()
	var lp := maxf(0.01, float(quotes.get(_pair_long, {}).get("last", 100.0)))
	var sp := maxf(0.01, float(quotes.get(_pair_short, {}).get("last", 100.0)))
	var lq_est := int(floorf(_pair_notional / lp))
	var sq_est := int(floorf(_pair_notional / sp))
	var bdiff := SmaHedgeOps.ticker_beta(_pair_long, cat) - SmaHedgeOps.ticker_beta(_pair_short, cat)
	var prev_lbl := SmaKit.label(I18n.t("hedge.pair.preview", {
		"long": _pair_long, "lqty": lq_est,
		"short": _pair_short, "sqty": sq_est,
		"bdiff": "%+.2f" % bdiff,
	}), 11, SmaUiTheme.ACCENT)
	prev_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pbox.add_child(prev_lbl)

	var exec_pair := SmaKit.button(I18n.t("hedge.pair.execBtn", {
		"amount": SmaFormat.compact(_pair_notional),
	}), func():
		var res: Dictionary = game.execute_fund_pair(_pair_long, _pair_short, _pair_notional)
		if bool(res.get("ok", false)):
			refresh("fund"), true)
	exec_pair.name = "PairExecuteBtn"
	exec_pair.disabled = blocked or _pair_long == _pair_short or lq_est <= 0 or sq_est <= 0
	exec_pair.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pbox.add_child(exec_pair)

	var hop: Dictionary = game.fund.get("hedgeOps", {}) if typeof(game.fund.get("hedgeOps")) == TYPE_DICTIONARY else {}
	var rec_pairs: Array = hop.get("recentPairs", [])
	if not rec_pairs.is_empty():
		pbox.add_child(SmaKit.separator())
		var rcap := SmaKit.caption(I18n.t("hedge.pair.recentTitle", {"count": int(hop.get("pairsExecuted", rec_pairs.size()))}))
		rcap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pbox.add_child(rcap)
		for ri in range(rec_pairs.size() - 1, maxi(-1, rec_pairs.size() - 5), -1):
			var rp: Dictionary = rec_pairs[ri]
			var rlt := String(rp.get("longTicker", ""))
			var rst := String(rp.get("shortTicker", ""))
			var cur_l := float(quotes.get(rlt, {}).get("last", rp.get("longEntry", 0.0)))
			var cur_s := float(quotes.get(rst, {}).get("last", rp.get("shortEntry", 0.0)))
			var spread_pnl := (cur_l - float(rp.get("longEntry", cur_l))) * float(rp.get("longQty", 0)) \
				+ (float(rp.get("shortEntry", cur_s)) - cur_s) * float(rp.get("shortQty", 0))
			var rline := SmaKit.label("D%02d · ▲%s×%d / ▼%s×%d · %s" % [
				int(rp.get("day", 0)) + 1, rlt, int(rp.get("longQty", 0)),
				rst, int(rp.get("shortQty", 0)), SmaFormat.signed_money(spread_pnl),
			], 10, SmaKit.value_color(spread_pnl))
			rline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			pbox.add_child(rline)
	_body.add_child(pcard)

	# 3. Active Short Book Card
	var scard := SmaKit.card(12)
	scard.name = "FundShortBookCard"
	var sbox := SmaKit.vbox(6)
	scard.add_child(sbox)
	sbox.add_child(SmaKit.label(I18n.t("hedge.shorts.title"), 14, SmaUiTheme.WARNING))
	var shorts: Array = []
	for pos_row in SmaFund.position_rows(game.fund["account"], quotes):
		if int(pos_row["qty"]) < 0:
			shorts.append(pos_row)
	if shorts.is_empty():
		var none_lbl := SmaKit.muted(I18n.t("hedge.shorts.empty"), 11)
		none_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sbox.add_child(none_lbl)
	else:
		for sr: Dictionary in shorts:
			var stk := String(sr["ticker"])
			var abs_q := absi(int(sr["qty"]))
			var spnl := float(sr["pnl"])
			var srow: Container = SmaKit.vbox(3) if _mobile_layout else SmaKit.hbox(8)
			var slbl := SmaKit.label("▼ %s ×%d @ %s → %s (%s)" % [
				stk, abs_q, SmaFormat.money(float(sr["avgCost"])),
				SmaFormat.money(float(sr["last"])), SmaFormat.signed_money(spnl),
			], 11, SmaKit.value_color(spnl))
			slbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			slbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			srow.add_child(slbl)
			var cbtn := SmaKit.button(I18n.t("fund.trade.cover"), func():
				var res: Dictionary = game.fund_cover(stk, abs_q)
				if bool(res.get("ok", false)):
					refresh("fund"))
			cbtn.name = "FundCover_" + stk
			cbtn.disabled = blocked
			SmaKit.set_small_font(cbtn, 10)
			srow.add_child(cbtn)
			sbox.add_child(srow)
	_body.add_child(scard)


func _render_plan() -> void:
	var config: Dictionary = game.fund.get("quantPlan", {})
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(7)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.plan.title"), 14))
	box.add_child(SmaKit.muted(I18n.t("fund.plan.subtitle"), 11))
	var grid := GridContainer.new()
	grid.columns = 1 if _mobile_layout else 3
	grid.add_theme_constant_override("h_separation", 12)
	box.add_child(grid)
	var enabled := OptionButton.new()
	enabled.add_item(I18n.t("fund.plan.off"))
	enabled.add_item(I18n.t("fund.plan.on"))
	enabled.selected = 1 if bool(config.get("enabled", false)) else 0
	grid.add_child(_field("fund.plan.enableLabel", enabled))
	var strategy := OptionButton.new()
	var strategy_keys: Array = SmaQuant.STRATEGIES.keys()
	for index in strategy_keys.size():
		strategy.add_item(I18n.t(String(SmaQuant.STRATEGIES[strategy_keys[index]]["nameKey"])))
		if String(strategy_keys[index]) == String(config.get("strategyId", "smaCross")):
			strategy.selected = index
	grid.add_child(_field("fund.plan.strategyLabel", strategy))
	var top_n := SpinBox.new()
	top_n.min_value = 2
	top_n.max_value = 10
	top_n.value = int(config.get("topN", 5))
	grid.add_child(_field("fund.plan.topNLabel", top_n))
	var rebalance := SpinBox.new()
	rebalance.min_value = 5
	rebalance.max_value = 60
	rebalance.value = int(config.get("rebalanceDays", 21))
	grid.add_child(_field("fund.plan.intervalLabel", rebalance))
	var auto := OptionButton.new()
	auto.add_item(I18n.t("fund.plan.off"))
	auto.add_item(I18n.t("fund.plan.on"))
	auto.selected = 1 if bool(config.get("autoRebalance", false)) else 0
	grid.add_child(_field("fund.plan.autoLabel", auto))
	var cash_buffer := SpinBox.new()
	cash_buffer.min_value = 0
	cash_buffer.max_value = 50
	cash_buffer.value = float(config.get("cashBuffer", 0.1)) * 100.0
	grid.add_child(_field("fund.plan.cashBufferLabel", cash_buffer))
	var params: Dictionary = config.get("params", {})
	var param_fields := {}
	var definition := SmaQuant.strategy(String(strategy_keys[strategy.selected]))
	for parameter in definition["params"]:
		var input := SpinBox.new()
		input.min_value = float(parameter["min"])
		input.max_value = float(parameter["max"])
		input.step = float(parameter["step"])
		input.value = float(params.get(String(parameter["id"]), parameter["default"]))
		param_fields[String(parameter["id"])] = input
		grid.add_child(_field(String(parameter["labelKey"]), input))
	var actions := SmaKit.adaptive_row(_mobile_layout, 8)
	var store := SmaKit.button(I18n.t("fund.plan.generate"), Callable(), true)
	store.pressed.connect(func():
		var next_params := {}
		for key in param_fields.keys():
			next_params[key] = (param_fields[key] as SpinBox).value
		game.fund_set_strategy({
			"enabled": enabled.selected == 1, "strategyId": String(strategy_keys[strategy.selected]),
			"params": next_params, "topN": int(top_n.value),
			"rebalanceDays": int(rebalance.value),
			"cashBuffer": cash_buffer.value / 100.0,
			"autoRebalance": auto.selected == 1,
			"lastPlanDay": config.get("lastPlanDay", null),
			"lastAutoDay": config.get("lastAutoDay", null),
			"plan": null,
		})
		game.fund_generate_plan()
		refresh())
	actions.add_child(store)
	box.add_child(actions)
	var plan: Variant = config.get("plan", null)
	if typeof(plan) == TYPE_DICTIONARY and not plan.is_empty():
		box.add_child(SmaKit.muted(I18n.t("fund.plan.generated", {
			"day": SmaCalendar.iso_date(int(plan.get("day", 0)))}), 10))
		box.add_child(SmaKit.muted(I18n.t("fund.plan.nav", {
			"value": SmaFormat.money(float(plan.get("nav", 0.0)))}), 10))
		var trades: Array = plan.get("trades", [])
		if trades.is_empty():
			box.add_child(SmaKit.muted(I18n.t("fund.plan.aligned"), 11))
		else:
			box.add_child(SmaKit.header_row(
				["fund.plan.side", "fund.plan.ticker", "fund.plan.qty", "fund.plan.price"],
				[0.5, 1.0, 0.8, 1.0]))
			for trade in trades.slice(0, 10):
				box.add_child(SmaKit.data_row([
					I18n.t("trade.%s" % String(trade["side"])), String(trade["ticker"]),
					SmaFormat.num(float(trade["qty"]), 0),
					SmaFormat.money(float(trade["price"])),
				], [0.5, 1.0, 0.8, 1.0]))
			box.add_child(SmaKit.button(I18n.t("fund.plan.apply"), _apply_plan, true))
	else:
		box.add_child(SmaKit.muted(I18n.t("fund.plan.noPlan"), 11))
	_body.add_child(card)


func _apply_plan() -> void:
	game.fund_apply_plan()
	refresh()


func _render_research() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.research.title"), 14))
	box.add_child(SmaKit.muted(I18n.t("fund.research.subtitle"), 11))
	box.add_child(SmaKit.button(I18n.t("fund.research.run"), _run_research, true))
	if _research.is_empty():
		box.add_child(SmaKit.muted(I18n.t("fund.research.empty"), 11))
	elif not bool(_research.get("ok", false)):
		box.add_child(SmaKit.muted(I18n.t(String(_research.get("error",
			"fund.research.empty"))), 11))
	else:
		var best: Dictionary = _research["best"]
		var config: Dictionary = best["config"]
		box.add_child(SmaKit.muted(I18n.t("fund.research.window", {
			"start": String(_research["startDay"]), "end": String(_research["endDay"]),
		}), 10))
		box.add_child(SmaKit.muted(I18n.t("fund.research.bestTitle", {
			"strategy": I18n.t(String(SmaQuant.strategy(String(
				_research["strategyId"]))["nameKey"]))}), 11))
		box.add_child(SmaKit.muted("%d · %d%% · %d" % [int(config["topN"]),
			int(float(config["cashBuffer"]) * 100.0), int(config["rebalanceDays"])], 11))
		box.add_child(SmaKit.muted(I18n.t("fund.research.split", {
			"value": int(_research["splitPct"])}), 10))
		box.add_child(SmaKit.button(I18n.t("fund.research.apply"),
			_apply_research.bind(config), true))
	_body.add_child(card)


func _run_research() -> void:
	_research = game.fund_research()
	refresh()


func _apply_research(config: Dictionary) -> void:
	game.fund_apply_research(config)
	_research = {}
	refresh()


func _render_optimizer() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.optimizer.title"), 14))
	box.add_child(SmaKit.muted(I18n.t("fund.optimizer.subtitle"), 11))
	var row := SmaKit.adaptive_stack(_mobile_layout, 10)
	var method := OptionButton.new()
	for index in SmaFund.OPTIMIZER_METHODS.size():
		var key := String(SmaFund.OPTIMIZER_METHODS[index])
		method.add_item(I18n.t("fund.optimizer.%s" % key))
		if key == _optimizer_method:
			method.selected = index
	method.item_selected.connect(func(index):
		_optimizer_method = String(SmaFund.OPTIMIZER_METHODS[index])
		_optimizer = {})
	row.add_child(_field("fund.optimizer.methodLabel", method))
	var lookback := SpinBox.new()
	lookback.min_value = 20
	lookback.max_value = 250
	lookback.value = _optimizer_lookback
	lookback.value_changed.connect(func(value): _optimizer_lookback = int(value))
	row.add_child(_field("fund.optimizer.lookbackLabel", lookback))
	var max_weight := SpinBox.new()
	max_weight.min_value = 5
	max_weight.max_value = 50
	max_weight.value = _optimizer_max_weight
	max_weight.value_changed.connect(func(value): _optimizer_max_weight = int(value))
	row.add_child(_field("fund.optimizer.maxWeightLabel", max_weight))
	var cash := SpinBox.new()
	cash.min_value = 5
	cash.max_value = 50
	cash.value = _optimizer_cash
	cash.value_changed.connect(func(value): _optimizer_cash = int(value))
	row.add_child(_field("fund.optimizer.cashBufferLabel", cash))
	box.add_child(row)
	box.add_child(SmaKit.button(I18n.t("fund.optimizer.run"), _run_optimizer, true))
	box.add_child(SmaKit.muted(I18n.t("fund.optimizer.%sDesc" % _optimizer_method), 10))
	box.add_child(SmaKit.muted(I18n.t("fund.optimizer.note"), 10))
	if _optimizer.is_empty():
		box.add_child(SmaKit.muted(I18n.t("fund.optimizer.empty"), 11))
	elif not bool(_optimizer.get("ok", false)):
		box.add_child(SmaKit.muted(I18n.t(String(_optimizer.get("error",
			"fund.optimizer.empty"))), 11))
	else:
		box.add_child(SmaKit.muted(I18n.t("fund.optimizer.expectedReturn", {
			"value": SmaFormat.pct(float(_optimizer["expectedReturnPct"]), 2)}), 10))
		box.add_child(SmaKit.muted(I18n.t("fund.optimizer.expectedVol", {
			"value": SmaFormat.pct_plain(float(_optimizer["expectedVolatilityPct"]), 2)})
			+ " · " + I18n.t("fund.optimizer.equalVol", {
				"value": SmaFormat.pct_plain(float(_optimizer["equalWeightVolatilityPct"]), 2)})
			+ " · " + I18n.t("fund.optimizer.cashWeight", {
				"value": SmaFormat.pct_plain(float(_optimizer["cashWeightPct"]), 1)}), 10))
		box.add_child(SmaKit.muted(I18n.t("fund.optimizer.diversification", {
			"value": SmaFormat.pct_plain(float(_optimizer["diversificationPct"]), 1)})
			+ " · " + I18n.t("fund.optimizer.sharpe", {
				"value": SmaFormat.num(float(_optimizer["expectedSharpe"]), 2)}), 10))
		box.add_child(SmaKit.muted(I18n.t("fund.optimizer.tableTitle", {
			"count": SmaFormat.num(float(_optimizer["universe"]), 0)}), 10))
		box.add_child(SmaKit.header_row(
			["fund.optimizer.ticker", "fund.optimizer.sector", "fund.optimizer.weight",
				"fund.optimizer.assetReturn", "fund.optimizer.assetVol",
				"fund.optimizer.riskContribution"],
			[0.8, 1.2, 0.8, 0.9, 0.8, 0.9],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
		for weight in _optimizer["weights"].slice(0, 14):
			box.add_child(SmaKit.data_row([
				String(weight["ticker"]), SmaKit.sector_label(String(weight["sector"])),
				SmaFormat.pct_plain(float(weight["weightPct"]), 1),
				SmaFormat.pct(float(weight["expectedReturnPct"]), 2),
				SmaFormat.pct_plain(float(weight.get("volatilityPct", 0.0)), 1),
				SmaFormat.pct_plain(float(weight.get("riskContributionPct", 0.0)), 1),
			], [0.8, 1.2, 0.8, 0.9, 0.8, 0.9],
			[SmaUiTheme.TEXT, SmaUiTheme.MUTED, SmaUiTheme.TEXT, SmaKit.value_color(
				float(weight["expectedReturnPct"])), SmaUiTheme.MUTED, SmaUiTheme.TEXT],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
				HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
		box.add_child(SmaKit.button(I18n.t("fund.optimizer.apply"),
			_apply_optimizer, true))
		box.add_child(SmaKit.muted(I18n.t("fund.optimizer.applyNote"), 10))
		box.add_child(SmaKit.muted(I18n.t("fund.optimizer.disclaimer"), 10))
	_body.add_child(card)


func _run_optimizer() -> void:
	_optimizer = game.fund_optimize(_optimizer_method, _optimizer_lookback,
		float(_optimizer_max_weight) / 100.0, float(_optimizer_cash) / 100.0)
	refresh()


func _apply_optimizer() -> void:
	if bool(_optimizer.get("ok", false)):
		game.fund_apply_optimizer(_optimizer["weights"])
	_optimizer = {}
	refresh()


func _render_clients() -> void:
	var metrics: Dictionary = game.fund_metrics()
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.clients.title", {
		"count": game.fund["clients"].size()}), 14))
	for client in game.fund["clients"]:
		var value := float(client["units"]) * float(metrics.get("navPerUnit", 1.0))
		var request: Variant = client.get("request", null)
		var line := SmaKit.adaptive_stack(_mobile_layout, 8)
		var cid_str := String(client.get("id", ""))
		if cid_str.contains("wang") or game.fund_client_name(client).contains("王"):
			line.add_child(SmaKit.cast_portrait("wang", "crisis" if request != null else "calm", 28))
		line.add_child(SmaKit.label(game.fund_client_name(client), 11))
		line.add_child(SmaKit.muted(I18n.t(String(client["typeKey"])), 10))
		if not _mobile_layout:
			line.add_child(SmaKit.hspacer())
		line.add_child(SmaKit.muted(SmaFormat.money(value), 10))
		line.add_child(SmaKit.muted(I18n.t("fund.clients.trust") + " " +
			SmaFormat.num(float(client["trust"]), 0), 10))
		if request != null:
			if String(request.get("reason", "")) == "bearMarket":
				line.add_child(SmaKit.badge(I18n.t("fund.clients.bearWaveTag"),
					SmaUiTheme.PANEL_ALT, SmaUiTheme.WARNING))
			line.add_child(SmaKit.label(I18n.t("fund.clients.requestPending", {
				"days": maxi(0, int(request["dueDay"]) - game.get_day())}), 10,
				SmaUiTheme.WARNING))
			line.add_child(SmaKit.button(I18n.t("fund.clients.settle"),
				_settle.bind(String(client["id"]))))
		else:
			line.add_child(SmaKit.label(I18n.t("fund.clients.active"), 10,
				SmaUiTheme.POSITIVE))
		box.add_child(line)
	box.add_child(SmaKit.label(I18n.t("fund.clients.candidates"), 12))
	if game.fund["candidates"].is_empty():
		box.add_child(SmaKit.muted(I18n.t("fund.clients.noCandidates"), 11))
	var alloc_bonus := float(game.office_perks().get("privateAllocationBonusPct", 0.0))
	for candidate in game.fund["candidates"]:
		var line := SmaKit.adaptive_stack(_mobile_layout, 8)
		line.add_child(SmaKit.label(game.fund_client_name(candidate), 11))
		var base_p := float(candidate["principal"])
		var ctype := String(candidate.get("typeKey", ""))
		var p_txt := I18n.t("fund.clients.principal", {"value": SmaFormat.money(base_p)})
		if alloc_bonus > 0.0 and ctype in ["fund.clientType.familyOffice", "fund.clientType.privateClient"]:
			var boosted := SmaFormat.round_to(base_p * (1.0 + alloc_bonus / 100.0), 2)
			p_txt += " -> %s (+%d%%)" % [SmaFormat.money(boosted), int(round(alloc_bonus))]
		var p_lbl := SmaKit.muted(p_txt, 10)
		if _mobile_layout:
			p_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_child(p_lbl)
		if not _mobile_layout:
			line.add_child(SmaKit.hspacer())
		line.add_child(SmaKit.button(I18n.t("fund.clients.accept"),
			_accept_client.bind(String(candidate["id"]))))
		box.add_child(line)
	_body.add_child(card)


func _settle(client_id: String) -> void:
	game.fund_settle_redemption(client_id)
	refresh()


func _accept_client(candidate_id: String) -> void:
	game.fund_accept_client(candidate_id)
	refresh()


func _render_team() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.team.title"), 14))
	box.add_child(SmaKit.muted(I18n.t("fund.team.subtitle"), 11))
	for role in SmaFund.ROLES:
		var hired: Dictionary = {}
		for employee in game.fund["employees"]:
			if String(employee.get("role", "")) == String(role["id"]):
				hired = employee
				break
		var line := SmaKit.adaptive_stack(_mobile_layout, 8)
		line.add_child(SmaKit.label(I18n.t(String(role["nameKey"])), 11))
		line.add_child(SmaKit.muted(I18n.t("fund.team.salary", {
			"value": SmaFormat.money(float(role["salary"]))}), 10))
		line.add_child(SmaKit.muted(I18n.t("fund.team.skill", {
			"value": int(role["skill"])}), 10))
		if not _mobile_layout:
			line.add_child(SmaKit.hspacer())
		if hired.is_empty():
			line.add_child(SmaKit.button(I18n.t("fund.team.hire"),
				_hire.bind(String(role["id"])), true))
		else:
			line.add_child(SmaKit.label(_employee_name(hired), 10, SmaUiTheme.MUTED))
			line.add_child(SmaKit.button(I18n.t("fund.team.fire"),
				_fire.bind(String(role["id"]))))
		box.add_child(line)
	box.add_child(SmaKit.muted(I18n.t("fund.team.note", {
		"max": SmaFund.MAX_UNPAID_DAYS}), 10))
	_body.add_child(card)


func _employee_name(record: Dictionary) -> String:
	var key := SmaFund.employee_name_key(record)
	return I18n.t(key) if I18n.has_key(key) else String(record.get("name", ""))


func _hire(role_id: String) -> void:
	game.fund_hire(role_id)
	refresh()


func _fire(role_id: String) -> void:
	game.fund_fire(role_id)
	refresh()


func _render_operations() -> void:
	var fund: Dictionary = game.fund
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.ops.title"), 14))
	for pair in [
		["fund.ops.managementRate", SmaFormat.num(float(fund["managementRate"]) * 100.0, 1) + "%"],
		["fund.ops.performanceRate", SmaFormat.num(float(fund["performanceRate"]) * 100.0, 1) + "%"],
		["fund.ops.hurdle", SmaFormat.num(float(fund["hurdleRate"]) * 100.0, 1) + "%"],
		["fund.ops.hwm", SmaFormat.money(float(fund["highWaterMark"]), 4)],
		["fund.ops.payrollDue", SmaFormat.money(float(fund["payrollDue"]))],
		["fund.ops.operatingDue", SmaFormat.money(float(fund["operatingDue"]))],
		["fund.ops.feePayable", SmaFormat.money(float(fund["feePayable"]))],
		["fund.ops.companyCash", SmaFormat.money(float(fund["companyCash"]))],
		["fund.ops.taxesPaid", SmaFormat.money(float(fund["account"].get("taxesPaid", 0.0)))],
	]:
		box.add_child(_kv(String(pair[0]), String(pair[1])))
	box.add_child(SmaKit.button(I18n.t("fund.ops.withdraw"), _withdraw))
	_body.add_child(card)


func _withdraw() -> void:
	game.fund_withdraw_company_cash()
	refresh()


func _kv(label_key: String, value: String) -> BoxContainer:
	var row := SmaKit.adaptive_stack(_mobile_layout, 8)
	row.add_child(SmaKit.muted(I18n.t(label_key), 11))
	if not _mobile_layout:
		row.add_child(SmaKit.hspacer())
	row.add_child(SmaKit.label(value, 11))
	return row


func _render_risk_model() -> void:
	var result: Dictionary = game.fund_risk_model()
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.riskModel.title"), 14))
	if not bool(result.get("ok", false)):
		box.add_child(SmaKit.muted(I18n.t(String(result.get("error",
			"fund.riskModel.history"))), 11))
		_body.add_child(card)
		return
	box.add_child(SmaKit.muted(I18n.t("fund.riskModel.totalRisk", {
		"value": SmaFormat.pct_plain(float(result["totalRiskPct"]), 2)}), 11))
	for row in result["contributions"]:
		box.add_child(_kv("fund.riskModel.%s" % String(row["id"]),
			SmaFormat.pct(float(row["contributionPct"]), 2)))
	for row in result["stress"]:
		box.add_child(_kv("fund.riskModel.%s" % String(row["id"]),
			SmaFormat.pct(float(row["impactPct"]), 2)))
	_body.add_child(card)


func _render_attribution() -> void:
	var attribution: Dictionary = game.fund_attribution()
	if attribution.is_empty():
		return
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.attr.title"), 14))
	box.add_child(SmaKit.muted(I18n.t("fund.attr.subtitle", {
		"beta": SmaFormat.num(float(attribution["beta"]), 2)}), 11))
	var contributions: Dictionary = attribution["contributions"]
	for key in ["market", "sector", "cash", "fees", "selection"]:
		box.add_child(_kv("fund.attr.%s" % key,
			SmaFormat.pct(float(contributions[key]), 2)))
	_body.add_child(card)


func _update_liquidity_warning() -> void:
	if _liquidity_warning == null or game.exchange == null:
		return
	var quote: Dictionary = game.exchange.quote(_selected_ticker)
	var mark := float(quote.get("last", 0.0))
	var improvement := float(game.fund.get("executionImprovementPct", 0.0))
	var impact := SmaFund.liquidity_impact(_selected_ticker, _trade_qty, mark, improvement)
	_liquidity_warning.visible = mark > 0.0 and impact["tier"] != "low"
	if _liquidity_warning.visible:
		_liquidity_warning.text = I18n.t("fund.trade.liquidityWarning", {
			"impact": SmaFormat.pct_plain(float(impact["impactPct"]), 2),
			"cost": SmaFormat.money(float(impact["impactCost"])),
		})


func _render_quarterly_reports() -> void:
	var card := SmaKit.card(12)
	card.name = "FundQuarterlyReportsCard"
	var column := SmaKit.vbox(6)
	card.add_child(column)
	column.add_child(SmaKit.label(I18n.t("fund.quarter.title"), 14))
	var reports: Array = game.fund.get("quarterlyReports", [])
	if reports.is_empty():
		var hint := SmaKit.muted(I18n.t("fund.quarter.empty", {"days": SmaEndgame.AWARD_INTERVAL}), 11)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(hint)
	for index in range(reports.size() - 1, maxi(-1, reports.size() - 5), -1):
		var report: Dictionary = reports[index]
		var status := I18n.t("fund.strategyStatus.badge." + String(report["strategyStatus"]))
		var title := SmaKit.label(I18n.t("fund.quarter.season", {
			"season": int(report["season"]), "date": report["date"],
			"rank": int(report["peerRank"]), "peers": int(report["totalPeers"]),
		}), 12)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(title)
		var details := SmaKit.muted(I18n.t("fund.quarter.metrics", {
			"pnl": SmaFormat.pct(float(report["periodReturnPct"])),
			"alpha": SmaFormat.pct(float(report["alphaPct"])),
			"selection": SmaFormat.pct(float(report["contributions"]["selection"])),
			"status": status,
		}), 11)
		details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(details)
		if report.get("baselineEstimated", false):
			var note := SmaKit.muted(I18n.t("fund.quarter.legacyBaseline"), 10)
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			column.add_child(note)
	_body.add_child(card)


func _render_leaderboard() -> void:
	var metrics: Dictionary = game.fund_metrics()
	if metrics.is_empty():
		return
	var rows: Array = game.fund_leaderboard()
	rows.append({"id": "player", "name": String(game.fund["name"]),
		"totalReturn": float(metrics["totalReturn"]), "aum": float(metrics["nav"]),
		"player": true})
	rows.sort_custom(func(a, b): return float(a["totalReturn"]) > float(b["totalReturn"]))
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.leaderboard.title"), 14))
	for index in rows.size():
		var row: Dictionary = rows[index]
		var name := String(row.get("name", "")) if bool(row.get("player", false)) \
			else I18n.t(String(row.get("nameKey", "")))
		box.add_child(SmaKit.data_row([
			"%d" % (index + 1), name,
			SmaFormat.pct(float(row["totalReturn"]), 2),
			SmaFormat.compact(float(row["aum"])),
		], [0.3, 2.0, 1.0, 1.0],
		[SmaUiTheme.MUTED, SmaUiTheme.ACCENT if bool(row.get("player", false))
			else SmaUiTheme.TEXT, SmaKit.value_color(float(row["totalReturn"])),
			SmaUiTheme.MUTED]))
	_body.add_child(card)


func _render_insights() -> void:
	var insights: Array = game.fund.get("insights", [])
	if insights.is_empty():
		return
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(3)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.insights.title"), 14))
	for insight in insights.slice(maxi(0, insights.size() - 6)):
		var text := ""
		var kind := String(insight.get("kind", ""))
		if kind == "research":
			text = I18n.t("fund.insight.research", {
				"ticker": String(insight["ticker"]),
				"rating": I18n.t("fund.rating.%s" % String(insight["rating"])),
				"momentum": SmaFormat.pct(float(insight["momentum"]), 2)})
		elif kind == "quant":
			text = I18n.t("fund.insight.quant", {
				"ticker": String(insight["ticker"]),
				"momentum": SmaFormat.pct(float(insight["momentum"]), 2)})
		elif kind == "quantFactor":
			text = I18n.t("fund.insight.quantFactor", {
				"top": String(insight.get("topTicker", "")),
				"topMove": SmaFormat.pct(float(insight.get("topMomentum", 0.0)), 1),
				"lag": String(insight.get("lagTicker", "")),
				"lagMove": SmaFormat.pct(float(insight.get("lagMomentum", 0.0)), 1),
				"spread": SmaFormat.pct(float(insight.get("spread", 0.0)), 1)})
		elif kind == "risk":
			text = I18n.t("fund.insight.risk", {
				"cash": SmaFormat.pct_plain(float(insight["cashRatio"]), 2),
				"top": SmaFormat.pct_plain(float(insight["topWeight"]), 2),
				"drawdown": SmaFormat.pct_plain(float(insight["drawdown"]), 2)})
		elif kind == "macro":
			var snapshot: Dictionary = insight.get("snapshot", {})
			text = I18n.t("fund.insight.macro", {
				"rate": SmaFormat.pct_plain(float(snapshot.get("policyRate", 0.0)), 2),
				"inflation": SmaFormat.pct_plain(float(snapshot.get("inflation", 0.0)), 2),
				"growth": SmaFormat.pct_plain(float(snapshot.get("growth", 0.0)), 2),
				"regime": I18n.t("macro.regime.%s" % String(snapshot.get("regime", "neutral")))})
		if text != "":
			box.add_child(SmaKit.muted("%s · %s" % [
				I18n.t("fund.role.%s.name" % String(insight.get("role", ""))), text], 10))
	_body.add_child(card)


func _render_events() -> void:
	var events: Array = game.fund.get("events", [])
	if events.is_empty():
		return
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(3)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("fund.events.title"), 14))
	for event in events.slice(0, 8):
		box.add_child(SmaKit.muted(_event_text(event), 10))
	_body.add_child(card)


func _event_text(event: Dictionary) -> String:
	var event_type := String(event.get("type", ""))
	match event_type:
		"created":
			return I18n.t("fund.event.created", {
				"amount": SmaFormat.money(float(event.get("amount", 0.0)))})
		"subscription":
			return I18n.t("fund.event.subscription", {
				"name": game.fund_client_name(event),
				"amount": SmaFormat.money(float(event.get("amount", 0.0)))})
		"redemption", "redemptionPaid":
			return I18n.t("fund.event.redemption", {
				"name": game.fund_client_name(event),
				"amount": SmaFormat.money(float(event.get("amount", 0.0)))})
		"redemptionRequest":
			return I18n.t("fund.event.redemptionRequest", {
				"name": game.fund_client_name(event)})
		"bearRedemptionWave":
			return I18n.t("fund.event.bearRedemptionWave", {
				"drop": SmaFormat.pct(float(event.get("marketDrop", 0.0)), 1),
				"count": int(event.get("count", 1))})
		"bearWaveShielded":
			return I18n.t("fund.event.bearWaveShielded", {
				"drop": SmaFormat.pct(float(event.get("marketDrop", 0.0)), 1)})
		"dividend":
			return I18n.t("fund.event.dividend", {
				"amount": SmaFormat.money(float(event.get("amount", 0.0)))})
		"managementFee":
			return I18n.t("fund.event.managementFee", {
				"amount": SmaFormat.money(float(event.get("amount", 0.0)))})
		"performanceFee":
			return I18n.t("fund.event.performanceFee", {
				"amount": SmaFormat.money(float(event.get("amount", 0.0)))})
		"payroll":
			return I18n.t("fund.event.payroll", {
				"amount": SmaFormat.money(float(event.get("amount", 0.0)))})
		"payrollShort":
			return I18n.t("fund.event.payrollShort", {
				"amount": SmaFormat.money(float(event.get("amount", 0.0)))})
		"operatingCost":
			return I18n.t("fund.event.operatingCost", {
				"amount": SmaFormat.money(float(event.get("amount", 0.0)))})
		"keyPerson":
			return I18n.t("fund.event.keyPerson", {
				"name": _employee_name(event),
				"role": I18n.t("fund.role.%s.name" % String(event.get("role", "")))})
		"candidate":
			return I18n.t("fund.event.candidate", {
				"name": game.fund_client_name(event),
				"amount": SmaFormat.money(float(event.get("amount", 0.0)))})
		"boardroom":
			var eid := String(event.get("eventId", ""))
			var cid := String(event.get("choiceId", ""))
			return I18n.t("fund.event.boardroom", {
				"title": I18n.t("fund.boardroom.%s.title" % eid),
				"choice": I18n.t("fund.boardroom.%s.%s.label" % [eid, cid]),
			})
		"award":
			return I18n.t("fund.event.award", {
				"season": int(event.get("season", 1)),
				"rank": int(event.get("rank", 1)),
				"award": I18n.t("fund.award.badge.%s" % String(event.get("badge", "season_review"))),
				"amount": SmaFormat.money(float(event.get("amount", 0.0))),
			})
		"closed":
			return I18n.t("fund.event.closed", {
				"reason": I18n.t("fund.closeReason.%s" % String(event.get("reason", "")))})
	return I18n.t("fund.event.other")


func _render_crisis_simulator() -> void:
	var card := SmaKit.card(10)
	card.name = "CrisisSimulator"
	var box := SmaKit.vbox(6)
	card.add_child(box)
	_body.add_child(card)
	box.add_child(SmaKit.wrapped(I18n.t("desk22.sim"),16,SmaUiTheme.INFO))
	var choices := SmaKit.flow(6)
	choices.add_child(SmaKit.label(I18n.t("desk22.ratio"),12))
	var group := ButtonGroup.new()
	for ratio in [25,50,75]:
		var btn := SmaKit.toggle(str(ratio)+"%",group)
		btn.set_pressed_no_signal(ratio==_hedge_ratio)
		btn.pressed.connect(func():
			_hedge_ratio = ratio
			refresh("hedge"))
		choices.add_child(btn)
	box.add_child(choices)
	var quotes: Dictionary = game.fund_quotes()
	var result := {}
	for shock in [-10,-20]:
		result = SmaHedgeOps.simulate_fund_shock(game.fund,quotes,shock,_hedge_ratio)
		box.add_child(SmaKit.wrapped("%d%%  "%shock+I18n.t("desk22.compare",{
			"value":SmaFormat.money(result.savedDollars,0)}),12))
		var row := SmaKit.hbox(8)
		for key in ["unhedgedDropPct","hedgedDropPct"]:
			var tint := SmaUiTheme.WARNING if key=="unhedgedDropPct" else SmaUiTheme.INFO
			row.add_child(SmaKit.label("%.2f%%"%result[key],12,tint))
			var bar := ProgressBar.new()
			bar.show_percentage = false
			bar.max_value = maxf(20,-result.unhedgedDropPct)
			bar.value = -result[key]
			bar.size_flags_horizontal = SIZE_EXPAND_FILL
			bar.add_theme_stylebox_override("fill",SmaUiTheme.panel_style(tint,tint,0,false))
			row.add_child(bar)
		box.add_child(row)
	box.add_child(SmaKit.wrapped(I18n.t("desk22.result",{"before":"%.1f%%"%result.netExposureBeforePct,
		"after":"%.1f%%"%result.netExposureAfterPct,"qty":result.suggestedMktShortShares,
		"cost":SmaFormat.money(result.suggestedCost)}),12))
	var execute := SmaKit.button(I18n.t("desk22.execute"),func():
		var live := SmaHedgeOps.simulate_fund_shock(game.fund,game.fund_quotes(),-20,_hedge_ratio)
		if live.suggestedMktShortShares>0: game.fund_short("MKT",live.suggestedMktShortShares)
		refresh("hedge"),true)
	execute.name = "CrisisExecute"
	execute.disabled = result.suggestedMktShortShares<=0
	box.add_child(execute)
