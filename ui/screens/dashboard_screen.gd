## Trading-room homepage with the next decision, account and session results.
class_name SmaDashboardScreen
extends SmaScreen

var _body: VBoxContainer
var _scroll: ScrollContainer
var _greeting: Label
var _greeting_key := ""
var _portfolio_labels: Array[Label] = []
var _index_labels: Array[Label] = []
var _mover_rows: Array[HBoxContainer] = []
var _briefs_open := false
var _mandate_card: Control = null
var _mandate_ui_state: Dictionary = {}
var _mobile_layout := false
var _inbox_day := -1
var _inbox_selection := ""


func set_mobile_layout(enabled: bool) -> void:
	if enabled == _mobile_layout:
		return
	_mobile_layout = enabled
	if built:
		refresh("layout")


func _build() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var root := SmaKit.vbox(10)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_scroll = SmaKit.scroll()
	root.add_child(_scroll)
	_body = SmaKit.vbox(10)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)


func refresh(reason: String = "") -> void:
	if not built:
		return
	SmaKit.clear_children(_body)
	_portfolio_labels.clear()
	_index_labels.clear()
	_mover_rows.clear()
	_mandate_card = null
	_greeting = null
	_greeting_key = ""
	if game == null or not game.started:
		return
	var opening_desk: bool = game.has_opening_desk()
	var has_gap: bool = game.opening_gap_unlocked()
	var day: int = game.get_day()
	var show_mandate: bool = game.show_opening_mandate_card()
	_render_header()
	if game.career["riskReview"]["status"] == "pending":
		_body.add_child(SmaKit.button(I18n.t("wallet.reviewPending"), func():
			var main := get_tree().get_first_node_in_group("main")
			if main != null:
				main.navigate("career"), true))
	if reason == "nav":
		_scroll.set_deferred("scroll_vertical", 0)
	if show_mandate:
		_mandate_card = _render_mandate_invite()
		_body.add_child(_mandate_card)
	elif opening_desk and day < game.FIRST_MANDATE_DAY:
		_body.add_child(_render_opening_desk())
	elif game.black_friday_unlocked() and game.career.quests.currentChapter == 4:
		_body.add_child(_render_black_friday())
	elif not game.sandbox_mode and not game.daily_sprint_active:
		_body.add_child(_quest_tracker())
	else:
		_body.add_child(_render_objective())
	_body.add_child(_render_action_inbox(day, not opening_desk or day >= game.FIRST_MANDATE_DAY))
	var standings: Container = SmaKit.vbox(12) if _mobile_layout else SmaKit.hbox(12)
	var rivals := _render_rivals()
	rivals.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	standings.add_child(rivals)
	var portfolio := _render_portfolio()
	portfolio.custom_minimum_size.x = 0 if _mobile_layout else 300
	portfolio.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _mobile_layout else Control.SIZE_FILL
	standings.add_child(portfolio)
	_body.add_child(standings)
	if not game.last_close_recap.is_empty():
		_body.add_child(_render_close_recap())
	if not game.sandbox_mode and not game.daily_sprint_active and not _body.find_child("QuestTracker", true, false):
		_body.add_child(_quest_tracker())
	if not game.intro.is_empty():
		_body.add_child(_render_intro())
	if has_gap:
		_body.add_child(_render_opening_gap())
	if game.black_friday_unlocked() and (game.career.quests.currentChapter != 4 or show_mandate):
		_body.add_child(_render_black_friday())
	var briefs := SmaKit.vbox(10)
	briefs.name = "MoreDeskBriefs"
	briefs.visible = _briefs_open or game.career.riskReview.status == "pending"
	var expand := SmaKit.toggle(I18n.t("report.more"))
	expand.set_pressed_no_signal(briefs.visible)
	expand.toggled.connect(func(value: bool):
		_briefs_open = value
		briefs.visible = value)
	_body.add_child(expand)
	_body.add_child(briefs)
	var summaries := SmaKit.adaptive_stack(_mobile_layout, 10)
	summaries.name = "DashboardSessionSummaries"
	for card: Control in [_render_theme_wave(), _render_mindset_card()]:
		if card != null:
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			summaries.add_child(card)
	if summaries.get_child_count() > 0:
		briefs.add_child(summaries)
	else:
		summaries.free()
	var session_activity := SmaKit.adaptive_stack(_mobile_layout, 10)
	var market_pulse := _render_market_pulse()
	market_pulse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	market_pulse.size_flags_stretch_ratio = 2.0
	session_activity.add_child(market_pulse)
	var activity := _render_activity()
	activity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	session_activity.add_child(activity)
	briefs.add_child(session_activity)
	var bottom: Container = SmaKit.vbox(12) if _mobile_layout else SmaKit.hbox(12)
	var corporate := _render_corporate()
	corporate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(corporate)
	var review := _render_review()
	review.custom_minimum_size.x = 0 if _mobile_layout else 420
	review.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(review)
	briefs.add_child(bottom)
	on_tick()
	if _mobile_layout:
		SmaKit.set_touch_targets(self, true)
		SmaKit.set_mobile_wrap(self, true)


func _render_action_inbox(day: int, show_market: bool) -> Control:
	if _inbox_day != day:
		_inbox_day = day
		_inbox_selection = ""
	var inbox := SmaKit.card(8)
	inbox.name = "DashboardActionInbox"
	var box := SmaKit.vbox(5)
	inbox.add_child(box)
	var header := SmaKit.flow(6)
	header.add_child(SmaKit.label(I18n.t("dashboard.inboxTitle"), 14, SmaUiTheme.ACCENT))
	box.add_child(header)
	var halt: Dictionary = game.active_halt_auction()
	var boardroom: Dictionary = game.active_fund_event()
	var hedge: Dictionary = game.active_hedge_special()
	var market: Dictionary = game.active_market_event() if show_market else {}
	var ipo: Dictionary = game.active_ipo_offering()
	var duel: Dictionary = game.active_rival_duel()
	var visitor: Dictionary = game.active_floor_visitor()
	var cards := [
		["halt", "DashboardHaltCard", SmaKit.build_halt_auction_card(game, func(): refresh("micro"), _mobile_layout), halt],
		["boardroom", "DashboardBoardroomEvent", SmaKit.build_fund_event_card(game, func(): refresh("fund"), _mobile_layout), boardroom],
		["hedge", "DashboardHedgeSpecial", SmaKit.build_hedge_special_card(game, func(): refresh("fund"), _mobile_layout), hedge],
		["market", "DashboardMarketEvent", SmaKit.build_market_event_card(game, func(): refresh("market_event"), _mobile_layout) if show_market else null, market],
		["ipo", "DashboardIpoStrip", _render_ipo_strip(ipo), ipo],
		["duel", "DashboardDuelStrip", _render_duel_strip(duel), duel],
		["visitor", "DashboardVisitorCard", SmaKit.build_visitor_card(game, func(): refresh("office"), _mobile_layout), visitor],
	]
	var live_cards := {}
	var content := SmaKit.vbox(0)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroller: ScrollContainer
	if _mobile_layout:
		box.add_child(content)
	else:
		scroller = SmaKit.scroll()
		box.add_child(scroller)
		scroller.add_child(content)
	for entry: Array in cards:
		var card: Control = entry[2]
		if card == null:
			continue
		card.name = entry[1]
		content.add_child(card)
		live_cards[entry[0]] = card
	if live_cards.is_empty():
		header.add_child(SmaKit.muted(I18n.t("dashboard.inboxEmpty"), 11))
		if scroller != null:
			scroller.hide()
		return inbox

	var current: String = _inbox_selection if live_cards.has(_inbox_selection) else live_cards.keys()[0]
	var group := ButtonGroup.new()
	for entry: Array in cards:
		var id: String = entry[0]
		if not live_cards.has(id):
			continue
		var state: Dictionary = entry[3]
		var days := int(state.get("daysLeft", int(state.get("expiresDay", day)) - day + 1))
		var detail := I18n.t("dashboard.inboxDays", {"days": maxi(1, days)})
		if id == "ipo":
			if state["phase"] == "bookbuild":
				detail = I18n.t("dashboard.inboxBookbuild", {"days": maxi(1, int(state["daysToDebut"]))})
			else:
				detail = I18n.t("dashboard.inboxDays", {"days": maxi(1, int(state["lockupDaysLeft"]))})
		elif id == "market" and bool(state.get("resolved", false)):
			detail = I18n.t("events.statusDone")
		var title := I18n.t("dashboard.inbox." + id)
		var tab := SmaKit.toggle(I18n.t("dashboard.inboxTab", {"title": title, "detail": detail}), group)
		tab.tooltip_text = detail
		tab.name = "InboxTab_" + id
		SmaKit.set_small_font(tab, 11)
		tab.set_pressed_no_signal(id == current)
		tab.pressed.connect(func():
			_inbox_selection = id
			_show_inbox_card(live_cards, scroller, id))
		header.add_child(tab)
	_show_inbox_card(live_cards, scroller, current)
	return inbox


func _show_inbox_card(cards: Dictionary, scroller: ScrollContainer, id: String) -> void:
	for key in cards:
		cards[key].visible = key == id
	if scroller != null:
		scroller.scroll_vertical = 0
		var card: Control = cards[id]
		scroller.custom_minimum_size.y = clampf(card.get_combined_minimum_size().y, 55.0, 136.0)



func _render_header() -> void:
	var main := get_tree().get_first_node_in_group("main")
	var card := SmaKit.card(8)
	card.name = "DashboardHeroCard"
	_body.add_child(card)
	var desk: BoxContainer = SmaKit.vbox(6) if _mobile_layout else SmaKit.hbox(12)
	card.add_child(desk)
	var identity := SmaKit.hbox(8)
	desk.add_child(identity)
	var mind: Dictionary = game.mindset_summary()
	var mind_state := String(mind.get("state", "calm"))
	var hero_mood := "crisis" if mind_state == "tilted" else ("praise" if mind_state in ["focused", "euphoric"] else "calm")
	var portrait := SmaFloorActorDialog.portrait("protagonist", hero_mood, 48)
	var hit := Button.new()
	hit.flat = true
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hit.pressed.connect(func(): main.open_floor_actor("protagonist"))
	portrait.add_child(hit)
	identity.add_child(portrait)
	var title_box := SmaKit.vbox(3)
	identity.add_child(title_box)
	_greeting = SmaKit.wrapped("", 16)
	_greeting.name = "DashboardGreeting"
	title_box.add_child(_greeting)
	_update_greeting()
	var bio := SmaKit.flow(4)
	title_box.add_child(bio)
	for key in [SmaProtagonist.origin_def(game.protagonist_origin()).titleKey,
			SmaCareer.rank_def(game.get_career_rank()).titleKey, mind.meta.titleKey]:
		bio.add_child(SmaKit.badge(I18n.t(key), SmaUiTheme.PANEL_ALT, SmaUiTheme.ACCENT))
	var action := SmaKit.vbox(4)
	desk.add_child(action)
	var step: Dictionary = game.next_player_guidance()
	action.add_child(SmaKit.wrapped(step.title, 13))
	var header := SmaKit.flow(6)
	action.add_child(header)
	header.add_child(SmaKit.button(step.button, func(): main.follow_guidance(step), true))
	var bsum: Dictionary = game.quant_bots_summary()
	if int(bsum.get("count", 0)) <= 0:
		return
	var bpnl := float(bsum.get("totalPnl", 0.0))
	var bbtn := SmaKit.button(I18n.t("bots.dashboardChip", {
		"active": int(bsum.get("activeCount", 0)),
		"pnl": SmaFormat.signed_money(bpnl),
	}), func():
		var m := get_tree().get_first_node_in_group("main")
		if m != null and m.has_method("navigate"):
			m.navigate("quant"))
	bbtn.name = "DashboardBotChip"
	header.add_child(bbtn)


func _update_greeting() -> void:
	var second := int(game.exchange.state.get("second", 0))
	var key := "dashboard.greetingMorning"
	if second >= 18000:
		key = "dashboard.greetingEvening"
	elif second >= 7200:
		key = "dashboard.greetingAfternoon"
	if key != _greeting_key:
		_greeting_key = key
		var separator := "\n" if _mobile_layout else " · "
		_greeting.text = I18n.t(key) + separator + game.display_player_name()


func _render_opening_desk() -> Control:
	var card := SmaKit.card(10)
	card.name = "OpeningDesk"
	var box := SmaKit.vbox(6)
	card.add_child(box)
	var obj: Dictionary = game.current_objective()
	box.add_child(SmaKit.label(String(obj["title"]), 18, SmaUiTheme.ACCENT))
	var day: int = game.get_day()
	var actions := SmaKit.flow(8)
	var advance := SmaKit.button(I18n.t("desk.nextSession"), game.step_day, true)
	advance.name = "OpeningDeskAdvance"
	advance.disabled = game.is_fast_forwarding() or game.is_story_paused()
	if day < SmaEarnings.OPENING_PREVIEW_DAY:
		_add_intro_text(box, String(obj["detail"]))
		var consensus := SmaEarnings.expected_eps(SmaEarnings.OPENING_PREVIEW_TICKER,
			SmaEarnings.OPENING_PREVIEW_QUARTER)
		var estimate := I18n.t("desk.previewConsensus", {"eps": SmaFormat.money(consensus)})
		var shares: int = game.opening_preview_shares()
		var exposure := I18n.t("desk.exposureFlat") if shares == 0 else I18n.t("desk.exposure", {
			"shares": SmaFormat.quantity(absi(shares)),
			"side": I18n.t("desk.long" if shares > 0 else "desk.short"),
		})
		_add_intro_text(box, "%s  %s" % [estimate, exposure])
		var ticket := SmaKit.button(I18n.t("desk.openTicket"), _open_intro_trade, shares == 0)
		ticket.name = "OpeningDeskTrade"
		actions.add_child(ticket)
		if game.intro["receipt"].is_empty():
			actions.add_child(SmaKit.button(I18n.t("intro.openPlan"), _edit_intro_plan))
	else:
		var event: Dictionary = game.opening_preview_result()
		if not event.is_empty():
			var shares := int(game.intro.get("openingPreviewShares", 0))
			var price_before := float(event.get("priceBefore", 0.0))
			var price_after := float(event.get("priceAfter", 0.0))
			var pnl := (price_after - price_before) * shares
			_add_intro_text(box, I18n.t("desk.resultMove", {
				"before": SmaFormat.money(price_before), "after": SmaFormat.money(price_after),
				"guidance": I18n.t("news.guidance.%s" % String(event["guidance"])),
			}))
			var pnl_note := I18n.t("desk.resultFlat") if shares == 0 else I18n.t("desk.resultExposure", {
				"pnl": SmaFormat.signed_money(pnl), "shares": SmaFormat.quantity(absi(shares)),
				"side": I18n.t("desk.long" if shares > 0 else "desk.short"),
			})
			var result := SmaKit.label(pnl_note, 13, SmaKit.value_color(pnl))
			result.name = "OpeningPreviewPnl"
			result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(result)
		_add_intro_text(box, String(obj["detail"]))
		actions.add_child(SmaKit.button(I18n.t("desk.openTicket"), _open_intro_trade))
	actions.add_child(advance)
	box.add_child(actions)
	if not game.intro["receipt"].is_empty():
		actions.add_child(SmaKit.button(I18n.t("desk.firstTradeReview"), show_first_trade_review))
	return card


func _render_mandate_invite() -> Control:
	return SmaMandateCard.build(
		game,
		_mobile_layout,
		true,
		func(): refresh("mandate"),
		func(target: String):
			var main := get_tree().get_first_node_in_group("main") as SmaMain
			if main != null:
				main.navigate(target),
		false,
		_mandate_ui_state,
	)


func show_mandate() -> void:
	if is_instance_valid(_mandate_card):
		_scroll.ensure_control_visible.call_deferred(_mandate_card)


func show_first_trade_review() -> void:
	_briefs_open = true
	_body.get_node("MoreDeskBriefs").show()
	var card := _body.get_node_or_null("IntroTask") as Control
	if card != null:
		_scroll.ensure_control_visible.call_deferred(card)


func show_rival_leaderboard() -> void:
	_scroll_to_rival_leaderboard.call_deferred()


func _scroll_to_rival_leaderboard() -> void:
	var card := _body.find_child("RivalLeaderboard", true, false) as Control
	if card != null and _scroll.is_ancestor_of(card) and is_visible_in_tree():
		_scroll.ensure_control_visible(card)


func _render_close_recap() -> Control:
	var r: Dictionary = game.last_close_recap
	var card := PanelContainer.new()
	card.name = "CloseRecap"
	var border_col := SmaUiTheme.GOLD if SmaUiTheme.is_pixel() else SmaUiTheme.ACCENT
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, border_col, 10, false))
	var body := SmaKit.vbox(5)
	card.add_child(body)
	if r.has("jump"):
		var jump := SmaKit.label(game.jump_result_text(r["jump"]), 13, SmaUiTheme.ACCENT)
		jump.name = "JumpResult"
		jump.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(jump)
	body.add_child(SmaKit.button(I18n.t("report.reopen"), func():
		get_tree().get_first_node_in_group("main").open_close_recap()))
	if not r.has("nextDay"):
		return card
	var row: Container = SmaKit.flow(6) if _mobile_layout else SmaKit.hbox(12)
	body.add_child(row)
	var pnl := float(r.get("pnl", 0.0))
	var pct := float(r.get("pnlPct", 0.0))
	row.add_child(SmaKit.label(I18n.t("recap.title", {
		"date": String(r.get("date", "")),
	}), 13, SmaUiTheme.GOLD))
	row.add_child(SmaKit.label("%s (%s)" % [
		SmaFormat.signed_money(pnl), SmaFormat.pct(pct),
	], 13, SmaKit.value_color(pnl)))
	if bool(r.get("hasBook", false)):
		var b_tk := String(r.get("bestTicker", ""))
		var w_tk := String(r.get("worstTicker", ""))
		if b_tk != "":
			row.add_child(SmaKit.label(I18n.t("recap.best", {
				"ticker": b_tk, "pnl": SmaFormat.signed_money(float(r.get("bestPnl", 0.0))),
			}), 12, SmaKit.value_color(float(r.get("bestPnl", 0.0)))))
		if w_tk != "" and w_tk != b_tk:
			row.add_child(SmaKit.label(I18n.t("recap.worst", {
				"ticker": w_tk, "pnl": SmaFormat.signed_money(float(r.get("worstPnl", 0.0))),
			}), 12, SmaKit.value_color(float(r.get("worstPnl", 0.0)))))
	else:
		row.add_child(SmaKit.muted(I18n.t("recap.flatBook"), 11))
	var divs := float(r.get("dividends", 0.0))
	if divs > 0.0 and not r.has("sessionUpdates"):
		row.add_child(SmaKit.label(I18n.t("recap.dividend", {
			"amount": SmaFormat.money(divs),
		}), 11, SmaUiTheme.POSITIVE))
	if not _mobile_layout:
		row.add_child(SmaKit.hspacer())
	var now_r := int(r.get("rank", 1))
	var prev_r := int(r.get("prevRank", now_r))
	var delta_txt := "▲" if now_r < prev_r else ("▼" if now_r > prev_r else "•")
	row.add_child(SmaKit.label(I18n.t("recap.rankBadge", {
		"rank": now_r, "delta": delta_txt,
	}), 12, SmaUiTheme.ACCENT))
	var badges := _close_recap_badges(r)
	if badges.get_child_count() > 0:
		body.add_child(badges)
	else:
		badges.free()
	var updates: Container = SmaKit.vbox(3) if _mobile_layout else SmaKit.flow(8)
	for entry: Dictionary in r.get("sessionUpdates", []):
		var key := String(entry["key"])
		if I18n.has_key(key):
			var update := SmaKit.muted(I18n.t(key, entry["params"]), 11)
			if _mobile_layout:
				update.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			updates.add_child(update)
	if updates.get_child_count() > 0:
		body.add_child(updates)
	else:
		updates.free()
	for story: Dictionary in r.get("catalysts", []):
		var description := I18n.t("news.template.%s" % story["template"], {
			"company": story["ticker"], "offer": SmaFormat.money(float(story.get("offer", 0.0))),
		})
		var catalyst := SmaKit.muted(description, 11)
		catalyst.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(catalyst)
	return card


func _close_recap_badges(recap: Dictionary) -> HFlowContainer:
	var row := SmaKit.flow(5)
	row.name = "CloseRecapBadges"
	var wallet_delta := float(recap.get("walletDelta", 0.0))
	if not is_zero_approx(wallet_delta):
		row.add_child(_close_recap_badge(I18n.t("recap.walletDelta", {
			"amount": SmaFormat.signed_money(wallet_delta),
		}), SmaKit.value_color(wallet_delta)))
	var state := String(recap.get("mindsetState", ""))
	if state in SmaMindset.STATES:
		row.add_child(_close_recap_badge(I18n.t("recap.mindsetBadge", {
			"state": I18n.t("mindset.state.%s.title" % state), "score": int(recap["mindsetScore"]),
		}), SmaUiTheme.TEXT))
	var discipline := int(recap.get("disciplineDelta", 0))
	if discipline != 0:
		row.add_child(_close_recap_badge(I18n.t("recap.disciplineDelta", {"points": "%+d" % discipline}),
			SmaKit.value_color(discipline)))
	var fund: Dictionary = recap.get("fundSummary", {})
	if not fund.is_empty():
		var status := String(fund["strategyStatus"])
		var nav_change := float(fund["navChangePct"])
		row.add_child(_close_recap_badge(I18n.t("recap.fundBadge", {
			"pct": SmaFormat.pct(nav_change), "status": I18n.t("fund.strategyStatus.badge." + status),
		}), SmaUiTheme.WARNING if status == "drift" else SmaKit.value_color(nav_change)))
		if bool(fund["bearActive"]):
			row.add_child(_close_recap_badge(I18n.t("recap.fundBearPressure"), SmaUiTheme.WARNING))
	return row


func _close_recap_badge(caption: String, color: Color) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", SmaPixelArt.readout_box(SmaUiTheme.PANEL, color, 7, 2))
	badge.add_child(SmaKit.label(caption, 11, color))
	return badge


func _render_objective() -> Control:
	var obj: Dictionary = game.current_objective()
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	var head: BoxContainer = SmaKit.vbox(4) if _mobile_layout else SmaKit.hbox(8)
	head.add_child(SmaKit.label(I18n.t(String(obj.get("actKey", "objective.act1"))),
		11, SmaUiTheme.ACCENT))
	head.add_child(SmaKit.label(String(obj.get("title", "")), 15))
	if not _mobile_layout:
		head.add_child(SmaKit.hspacer())
	var target_screen := String(obj.get("target", "academy"))
	var jump := SmaKit.button(String(obj.get("button", I18n.t("objective.goAcademy"))), func():
		var main := get_tree().get_first_node_in_group("main") as SmaMain
		if main != null:
			main.navigate(target_screen), true)
	jump.disabled = (target_screen in ["opening_gap", "black_friday"]) \
		and (game.is_story_paused() or game.is_fast_forwarding())
	head.add_child(jump)
	box.add_child(head)
	_add_intro_text(box, String(obj.get("detail", "")))
	var path_hint := String(obj.get("pathHint", ""))
	if path_hint != "":
		var hint_lbl := SmaKit.caption(path_hint)
		hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hint_lbl)
	var ch: Dictionary = obj.get("challenge", {})
	if bool(ch.get("active", false)):
		var def: Dictionary = ch.get("definition", {})
		box.add_child(SmaKit.label(I18n.t("objective.activeChallenge", {
			"name": I18n.t(String(def.get("titleKey", ""))),
			"days": int(ch.get("daysLeft", 0)),
		}), 12, SmaUiTheme.INFO))
	return card


func _seat_next_unlock_text(day: int) -> String:
	if day < 2:
		return I18n.t("rivals.nextUnlock.day2", {"left": 2 - day})
	if day < 4:
		return I18n.t("rivals.nextUnlock.day4", {"left": 4 - day})
	if day < 6:
		return I18n.t("rivals.nextUnlock.day6", {"left": 6 - day})
	if day < 8:
		return I18n.t("rivals.nextUnlock.day8", {"left": 8 - day})
	if day < 12:
		return I18n.t("rivals.nextUnlock.day12", {"left": 12 - day})
	return I18n.t("rivals.nextUnlock.allOpen")


func _render_rivals() -> Control:
	var card := SmaKit.card(12)
	card.name = "RivalLeaderboard"
	var box := SmaKit.vbox(8)
	card.add_child(box)
	var head: Container = SmaKit.vbox(3) if _mobile_layout else SmaKit.flow(6)
	head.add_child(SmaKit.label(I18n.t("rivals.title"), 15, SmaUiTheme.ACCENT))
	head.add_child(SmaKit.muted(I18n.t("rivals.subtitle"), 11))
	head.add_child(SmaKit.label(_seat_next_unlock_text(game.get_day()), 11, SmaUiTheme.INFO))
	box.add_child(head)

	var board: Array = game.rival_leaderboard()
	var featured_quote := ""
	var featured_speaker := ""
	var featured_color := SmaUiTheme.MUTED
	for entry in board:
		var is_player := bool(entry.get("isPlayer", false))
		var rank := int(entry.get("rank", 1))
		var row_panel := PanelContainer.new()
		var border_col := SmaUiTheme.ACCENT if is_player else SmaUiTheme.BORDER
		row_panel.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, border_col, 6, false))
		var row := SmaKit.hbox(10)
		row_panel.add_child(row)

		var rank_col := SmaUiTheme.WARNING if rank == 1 else (
			SmaUiTheme.ACCENT if is_player else SmaUiTheme.MUTED)
		var rank_lbl := SmaKit.label("#%d" % rank, 14, rank_col)
		rank_lbl.custom_minimum_size.x = 28
		row.add_child(rank_lbl)

		if not is_player:
			var portrait_path := String(entry.get("portrait", ""))
			if SmaUiTheme.is_pixel():
				var px := String(entry.get("pixelPortrait", ""))
				if px != "" and ResourceLoader.exists(px):
					portrait_path = px
			if portrait_path != "" and ResourceLoader.exists(portrait_path):
				var tex := load(portrait_path) as Texture2D
				if tex != null:
					var rect := TextureRect.new()
					rect.texture = tex
					rect.custom_minimum_size = Vector2(30, 40)
					rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST \
						if SmaUiTheme.is_pixel() else CanvasItem.TEXTURE_FILTER_LINEAR
					row.add_child(rect)
		else:
			var you_icon := SmaKit.label("★", 16, SmaUiTheme.WARNING)
			you_icon.custom_minimum_size = Vector2(30, 36)
			you_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			you_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(you_icon)

		var name_col := SmaUiTheme.ACCENT
		var hex := String(entry.get("color", ""))
		if hex != "" and Color.html_is_valid(hex):
			name_col = Color.html(hex)
		var trader_name: String = String(game.display_player_name()) if is_player \
			else I18n.t(String(entry.get("nameKey", "")))
		var meta_box := SmaKit.vbox(1)
		meta_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name_row: Container = SmaKit.vbox(1) if _mobile_layout else SmaKit.flow(6)
		name_row.add_child(SmaKit.label(trader_name, 13, name_col))
		name_row.add_child(SmaKit.muted("· %s" % I18n.t(String(entry.get("styleKey", ""))), 11))
		var status_key := String(entry.get("statusKey", ""))
		if status_key != "" and I18n.has_key(status_key):
			var st_col := SmaKit.value_color(-1.0) if bool(entry.get("marginCalled", false)) \
				else (SmaUiTheme.WARNING if rank == 1 else SmaUiTheme.MUTED)
			name_row.add_child(SmaKit.label("[%s]" % I18n.t(status_key), 10, st_col))
		meta_box.add_child(name_row)

		var holdings: Array = entry.get("holdings", [])
		var hold_text := I18n.t("rivals.cashOnly") if holdings.is_empty() \
			else I18n.t("rivals.holdingsPrefix", {"tickers": " · ".join(holdings)})
		meta_box.add_child(SmaKit.caption(hold_text))
		row.add_child(meta_box)

		if not is_player and not holdings.is_empty():
			var first_ticker := String(holdings[0]).trim_prefix("-")
			var peek_btn := SmaKit.button(first_ticker, func():
				var main := get_tree().get_first_node_in_group("main")
				if main != null and main.has_method("open_ticker"):
					main.open_ticker(first_ticker))
			SmaKit.set_small_font(peek_btn, 10)
			row.add_child(peek_btn)

		var ret_pct := float(entry.get("returnPct", 0.0))
		var today_pct := float(entry.get("todayPct", 0.0))
		var stats_box := SmaKit.vbox(1)
		stats_box.custom_minimum_size.x = 0 if _mobile_layout else 150
		var eq_lbl := SmaKit.label(SmaFormat.money(float(entry.get("equity", 0.0))), 13)
		eq_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stats_box.add_child(eq_lbl)
		var ret_lbl := SmaKit.label("%s (%s)" % [
			SmaFormat.pct(ret_pct),
			I18n.t("rivals.todayTag", {"pct": SmaFormat.pct(today_pct)}),
		], 11, SmaKit.value_color(ret_pct))
		ret_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stats_box.add_child(ret_lbl)
		row.add_child(stats_box)
		box.add_child(row_panel)

		if not is_player and (featured_quote == "" or String(entry.get("id", "")) == "gu_yan"):
			var qk := String(entry.get("quoteKey", ""))
			if qk != "" and I18n.has_key(qk):
				featured_speaker = trader_name
				featured_quote = I18n.t(qk)
				featured_color = name_col

	if featured_quote != "":
		var quote_row := SmaKit.hbox(6)
		quote_row.add_child(SmaKit.label("%s:" % featured_speaker, 11, featured_color))
		var q_lbl := SmaKit.muted(featured_quote, 11)
		q_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		q_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quote_row.add_child(q_lbl)
		box.add_child(quote_row)
	return card


func _render_black_friday() -> Control:
	var card := SmaKit.card(14)
	var content := SmaKit.vbox(8)
	card.add_child(content)
	content.add_child(SmaKit.title(I18n.t("bf.title"), 19))
	_add_intro_text(content, I18n.t("bf.dashboardHint"))
	var state: Dictionary = game.black_friday
	var label := "bf.start"
	if not state.is_empty():
		var attempts: Array = state["attempts"]
		var last: Dictionary = attempts.back()
		label = "bf.resume"
		if int(last["stage"]) == SmaBlackFriday.Stage.REVIEWED or (attempts.size() == 2 \
				and int(last["stage"]) == SmaBlackFriday.Stage.CLOSED):
			label = "bf.viewResults"
	var actions := SmaKit.flow(8)
	var button := SmaKit.button(I18n.t(label), func():
		var main := get_tree().get_first_node_in_group("main") as SmaMain
		if main != null:
			main.navigate("black_friday"), true)
	button.name = "BlackFridayEntry"
	button.focus_mode = Control.FOCUS_ALL
	button.disabled = game.is_story_paused() or game.is_fast_forwarding()
	actions.add_child(button)
	content.add_child(actions)
	return card


func _render_opening_gap() -> Control:
	var card := SmaKit.card(14)
	card.name = "OpeningGapCard"
	var content := SmaKit.vbox(8)
	card.add_child(content)
	content.add_child(SmaKit.title(I18n.t("gap.title"), 19))
	_add_intro_text(content, I18n.t("gap.dashboardHint"))
	var state: Dictionary = game.opening_gap
	var label := "gap.start"
	if not state.is_empty():
		var attempts: Array = state["attempts"]
		var last: Dictionary = attempts.back()
		label = "gap.resume"
		if last["stage"] == SmaOpeningGap.Stage.REVIEWED or (attempts.size() == 2 \
				and last["stage"] == SmaOpeningGap.Stage.CLOSED):
			label = "gap.viewResults"
	var actions := SmaKit.flow(8)
	var button := SmaKit.button(I18n.t(label), func():
		var main := get_tree().get_first_node_in_group("main") as SmaMain
		if main != null:
			main.navigate("opening_gap"), true)
	button.name = "OpeningGapEntry"
	button.focus_mode = Control.FOCUS_ALL
	button.disabled = game.is_story_paused() or game.is_fast_forwarding()
	actions.add_child(button)
	content.add_child(actions)
	return card


func _render_intro() -> Control:
	var card := SmaKit.card(14)
	card.name = "IntroTask"
	var box := SmaKit.vbox(8)
	card.add_child(box)
	var receipt: Dictionary = game.intro["receipt"]
	var plan: Dictionary = game.intro["plan"]
	var review: Dictionary = game.intro["review"]
	var complete := bool(game.intro["complete"])
	var title := "intro.firstOrder" if receipt.is_empty() else (
		"intro.firstFill" if review.is_empty() else (
			"intro.completed" if complete else "intro.closeReview"))
	box.add_child(SmaKit.label(I18n.t(title), 19))
	if receipt.is_empty():
		_add_intro_text(box, I18n.t("intro.firstOrderHint", {
			"cash": SmaFormat.pct_plain(game.INTRO_CASH_TARGET, 0),
		}))
	else:
		var qty := int(receipt["qty"])
		var price := float(receipt["price"])
		var fee := float(receipt["fee"])
		_add_intro_text(box, I18n.t("intro.receipt", {
			"ticker": receipt["ticker"], "side": I18n.t("trade.%s" % receipt["side"]),
			"qty": SmaFormat.quantity(qty),
			"price": SmaFormat.money(price),
			"fee": SmaFormat.money(fee),
			"weight": SmaFormat.pct_plain(float(receipt["weight"]), 1),
		}))
		var gross := float(receipt.get("gross", price * qty))
		var pays_cash: bool = receipt["side"] in ["buy", "cover"]
		_add_intro_text(box, I18n.t("intro.cashPaid" if pays_cash else "intro.cashReceived", {
			"gross": SmaFormat.money(gross), "fee": SmaFormat.money(fee),
			"total": SmaFormat.money(gross + fee if pays_cash else gross - fee),
		}))
	if not plan.is_empty():
		_add_intro_text(box, I18n.t("intro.planSummary", {
			"reason": plan["reason"], "exit": plan["exitRule"],
			"loss": SmaFormat.money(float(plan["maxLoss"])),
		}))
	if not review.is_empty():
		_add_intro_text(box, I18n.t("intro.closeStats", {
			"date": SmaCalendar.iso_date(int(review["day"])),
			"equity": SmaFormat.money(float(review["equity"])),
			"cash": SmaFormat.pct_plain(float(review["cashPct"]), 1),
			"fees": SmaFormat.money(float(review["fees"])),
		}))
		_add_intro_text(box, I18n.t("intro.cashMet" if bool(review["cashTargetMet"])
			else "intro.cashBelow"))
		if review.has("firstTradePnl"):
			var pnl := float(review["firstTradePnl"])
			_add_intro_text(box, I18n.t("intro.closePnl", {"pnl": SmaFormat.signed_money(pnl)}))
			if not plan.is_empty():
				var budget := float(plan["maxLoss"])
				_add_intro_text(box, I18n.t("intro.riskBudgetMet" if pnl >= -budget \
					else "intro.riskBudgetExceeded", {"budget": SmaFormat.money(budget)}))
		if review.has("maxOpenLoss"):
			var loss := float(review["maxOpenLoss"])
			_add_intro_text(box, I18n.t("intro.maxOpenLoss", {"loss": SmaFormat.money(loss)}))
			if bool(plan.get("beforeFill", false)) and loss > float(plan["maxLoss"]):
				_add_intro_text(box, I18n.t("intro.openLossOverBudget", {
					"budget": SmaFormat.money(float(plan["maxLoss"])),
				}))
		var feedback := "intro.noPlan" if plan.is_empty() else (
			"intro.beforeFill" if bool(plan["beforeFill"]) else "intro.afterFill")
		_add_intro_text(box, I18n.t(feedback))
		if not plan.is_empty():
			var exit_row := SmaKit.flow(8)
			exit_row.add_child(SmaKit.muted(I18n.t("intro.exitCheck")))
			var outcomes := ["unrecorded", "triggered", "notTriggered"]
			var labels := ["intro.exitUnrecorded", "intro.exitTriggered", "intro.exitNotTriggered"]
			var selected := maxi(0, outcomes.find(String(review.get("exitOutcome", "unrecorded"))))
			if complete:
				exit_row.add_child(SmaKit.label(I18n.t(labels[selected])))
			else:
				var picker := OptionButton.new()
				for label in labels:
					picker.add_item(I18n.t(label))
				picker.select(selected)
				picker.item_selected.connect(func(index): game.set_intro_exit_outcome(outcomes[index]))
				exit_row.add_child(picker)
			box.add_child(exit_row)
	var actions := SmaKit.flow(8)
	var next_action: Button
	if receipt.is_empty():
		next_action = SmaKit.button(I18n.t("intro.openTrade"), _open_intro_trade, true)
	elif review.is_empty():
		next_action = SmaKit.button(I18n.t("intro.advanceClose"), game.step_day, true)
	elif not complete:
		next_action = SmaKit.button(I18n.t("intro.finishReview"), game.finish_intro_review, true)
	if next_action != null:
		next_action.name = "IntroNextAction"
		actions.add_child(next_action)
	if review.is_empty() and (receipt.is_empty() or not bool(plan.get("beforeFill", false))):
		actions.add_child(SmaKit.button(I18n.t("intro.openPlan"), _edit_intro_plan))
	if actions.get_child_count() > 0:
		box.add_child(actions)
	else:
		actions.free()
	return card


func _add_intro_text(box: VBoxContainer, text: String) -> void:
	var label := SmaKit.muted(text, 13)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(label)


func _open_intro_trade() -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null and main.has_method("open_ticker"):
		main.open_ticker(game.INTRO_TICKER)


func _edit_intro_plan() -> void:
	var plan: Dictionary = game.intro["plan"]
	var dialog := ConfirmationDialog.new()
	dialog.name = "IntroPlanDialog"
	dialog.title = I18n.t("intro.planTitle")
	dialog.ok_button_text = I18n.t("intro.savePlan")
	dialog.get_cancel_button().text = I18n.t("start.cancel")
	var form := SmaKit.vbox(8)
	form.custom_minimum_size.x = 260 if _mobile_layout else 470
	dialog.add_child(form)
	var reason := LineEdit.new()
	reason.max_length = 180
	reason.placeholder_text = I18n.t("intro.reasonExample")
	reason.text = String(plan.get("reason", ""))
	form.add_child(SmaKit.label(I18n.t("intro.reason")))
	form.add_child(reason)
	var exit_rule := LineEdit.new()
	exit_rule.max_length = 180
	exit_rule.placeholder_text = I18n.t("intro.exitExample")
	exit_rule.text = String(plan.get("exitRule", ""))
	form.add_child(SmaKit.label(I18n.t("intro.exitRule")))
	form.add_child(exit_rule)
	var max_loss := SpinBox.new()
	max_loss.max_value = 10000000.0
	max_loss.step = 0.01
	max_loss.prefix = "$"
	max_loss.value = float(plan.get("maxLoss", 0.0))
	form.add_child(SmaKit.label(I18n.t("intro.maxLoss")))
	form.add_child(max_loss)
	# An auto-wrapped label can grow the popup before its width is assigned.
	form.add_child(SmaKit.muted(I18n.t("intro.maxLossExample"), 12))
	var update_button := func():
		dialog.get_ok_button().disabled = reason.text.strip_edges().is_empty() \
			or exit_rule.text.strip_edges().is_empty() or max_loss.value <= 0.0
	reason.text_changed.connect(func(_value): update_button.call())
	exit_rule.text_changed.connect(func(_value): update_button.call())
	max_loss.value_changed.connect(func(_value): update_button.call())
	dialog.canceled.connect(dialog.queue_free)
	dialog.confirmed.connect(func():
		game.set_intro_plan(reason.text, exit_rule.text, max_loss.value)
		dialog.queue_free())
	add_child(dialog)
	update_button.call()
	dialog.popup_centered()
	reason.grab_focus()


func _render_portfolio() -> PanelContainer:
	var card := SmaKit.card(14)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.caption(I18n.t("dashboard.portfolioEyebrow")))
	_portfolio_labels.assign([SmaKit.label("", 26), SmaKit.label("", 12),
		SmaKit.muted("", 11), SmaKit.muted("", 11), SmaKit.label("", 12, SmaUiTheme.GOLD)])
	for label in _portfolio_labels:
		box.add_child(label)
	box.add_child(SmaKit.button(I18n.t("nav.portfolio"), _go_portfolio))
	return card


func _render_theme_wave() -> Control:
	if not game.has_opening_desk():
		return null
	var wave: Dictionary = game.active_market_theme()
	if wave.is_empty():
		return null
	var tone := String(wave.get("tone", "wave"))
	var border := SmaUiTheme.POSITIVE if tone == "bull" else (
		SmaUiTheme.WARNING if tone == "crisis" else SmaUiTheme.INFO)
	var card := PanelContainer.new()
	card.name = "DashboardThemeWave"
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, border, 10, false))
	var box := SmaKit.vbox(4)
	card.add_child(box)
	var head := SmaKit.flow(6)
	head.add_child(SmaKit.label(I18n.t("theme.wave.badge"), 10, border))
	var ttl := SmaKit.label(I18n.t(String(wave["titleKey"])), 14, SmaUiTheme.TEXT)
	ttl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ttl.custom_minimum_size.x = 120
	head.add_child(ttl)
	head.add_child(SmaKit.caption(I18n.t("theme.wave.daysLeft", {
		"days": int(wave["daysLeft"]),
	})))
	var hot_list: Array = wave.get("hot", [])
	var first_hot := String(hot_list[0]) if not hot_list.is_empty() else ""
	var go_btn := SmaKit.button(I18n.t("theme.wave.explore"), func():
		var main := get_tree().get_first_node_in_group("main") as SmaMain
		if main != null:
			main.navigate("market")
			if first_hot != "" and main._screens.has("market") and main._screens["market"].has_method("select_sector"):
				main._screens["market"].select_sector(first_hot))
	head.add_child(go_btn)
	box.add_child(head)
	var desc := SmaKit.muted(I18n.t(String(wave["descKey"])), 11)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(desc)
	var hot_names: PackedStringArray = []
	for s in hot_list:
		hot_names.append(SmaKit.sector_label(String(s)))
	var cold_names: PackedStringArray = []
	for s in wave.get("cold", []):
		cold_names.append(SmaKit.sector_label(String(s)))
	var hot_lbl := SmaKit.label("▲ " + I18n.t("theme.wave.hot", {"sectors": " · ".join(hot_names)}), 11, SmaUiTheme.POSITIVE)
	var cold_lbl := SmaKit.label("▼ " + I18n.t("theme.wave.cold", {"sectors": " · ".join(cold_names)}), 11, SmaUiTheme.NEGATIVE)
	var tags := SmaKit.vbox(1)
	for tag_lbl: Label in [hot_lbl, cold_lbl]:
		tag_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tags.add_child(hot_lbl)
	tags.add_child(cold_lbl)
	box.add_child(tags)
	return card


func _render_mindset_card() -> Control:
	if game == null or not game.started or game.sandbox_mode or game.daily_sprint_active:
		return null
	if not game.has_method("mindset_summary"):
		return null
	var ms: Dictionary = game.mindset_summary()
	var sid := String(ms.get("state", "calm"))
	var meta: Dictionary = ms.get("meta", {})
	var accent := Color(String(meta.get("colorHex", "#60a5fa")))
	var card := PanelContainer.new()
	card.name = "DashboardMindsetCard"
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, accent, 10, false))
	var box := SmaKit.vbox(4)
	card.add_child(box)

	var top := SmaKit.hbox(10)
	var ava := TextureRect.new()
	ava.texture = SmaPixelArt.mindset_avatar(sid, 3)
	ava.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ava.custom_minimum_size = Vector2(28, 28)
	ava.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ava.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(ava)

	var info := SmaKit.vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title := SmaKit.label("%s · %s" % [I18n.t("mindset.cardTitle"),
		I18n.t(String(meta.get("titleKey", "mindset.state.calm.title")))], 13, accent)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(title)
	var scores := SmaKit.caption("%s %d/100 · %s %d/100" % [
		I18n.t("mindset.composure"), roundi(float(ms.get("composure", 72.0))),
		I18n.t("mindset.intensity"), roundi(float(ms.get("intensity", 28.0))),
	])
	scores.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(scores)
	top.add_child(info)
	box.add_child(top)

	var desc := SmaKit.muted(I18n.t(String(meta.get("effectKey", "mindset.state.calm.effect"))), 10)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(desc)
	var act_row := SmaKit.flow(4)
	var actions: Array = ms.get("actions", [])
	for act: Dictionary in actions:
		var aid := String(act["id"])
		var ready := bool(act["ready"])
		var rem := int(act["cooldownLeft"])
		var btn_txt := I18n.t(String(act["titleKey"])) if ready else I18n.t("mindset.action.cooldown", {
			"title": I18n.t(String(act["titleKey"])),
			"days": rem,
		})
		var btn := SmaKit.button(btn_txt, func():
			var res: Dictionary = game.apply_mindset_action(aid)
			if bool(res.get("ok", false)):
				refresh("mindset"), ready and sid in ["tilted", "euphoric"] and aid == "breath")
		btn.name = "MindsetAction_" + aid
		btn.tooltip_text = I18n.t(String(act["hintKey"]))
		btn.disabled = not ready or game.is_story_paused() or game.is_fast_forwarding()
		if _mobile_layout:
			btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		SmaKit.set_small_font(btn, 10)
		act_row.add_child(btn)
	var pv: Dictionary = game.desk_pet_summary()
	var can_pet := bool(pv.get("canPet", false))
	var pet_btn := SmaKit.button("♥ " + I18n.t("visitor.pet.quickBtn" if can_pet else "visitor.pet.lobbyBtn"), func():
		if can_pet:
			game.pet_desk_cat()
			refresh("office")
		else:
			var main := get_tree().get_first_node_in_group("main")
			if main != null:
				var dlg := SmaOfficePopupDialog.new()
				main.add_child(dlg)
				dlg.navigate_requested.connect(func(dest: String): main.navigate(dest))
				dlg.setup(game, "visitor"))
	pet_btn.name = "DashboardPetBtn"
	if _mobile_layout:
		pet_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	SmaKit.set_small_font(pet_btn, 10)
	act_row.add_child(pet_btn)
	box.add_child(act_row)
	return card


func _render_duel_strip(live: Dictionary) -> Control:
	if live.is_empty():
		return null
	var card := PanelContainer.new()
	card.name = "DashboardDuelStrip"
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, Color(String(live["colorHex"])), 9, false))
	var row: BoxContainer = SmaKit.vbox(4) if _mobile_layout else SmaKit.hbox(10)
	row.add_child(SmaKit.duel_header(live, true))
	var spread := float(live["leadSpread"])
	var txt := SmaKit.label("! %s · #%d (%s %s) · %dd" % [
		I18n.t("duel.format.%s.title" % String(live["formatId"])),
		int(live["playerRank"]),
		I18n.t("duel.leadShort" if spread >= 0.0 else "duel.trailShort"),
		SmaFormat.pct(spread, 2),
		int(live["daysLeft"]),
	], 11, SmaUiTheme.POSITIVE if spread >= 0.0 else SmaUiTheme.WARNING)
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(txt)
	var go := SmaKit.button(I18n.t("duel.viewArena"), func():
		var m := get_tree().get_first_node_in_group("main") as SmaMain
		if m != null:
			m.navigate("challenges"))
	if _mobile_layout:
		go.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	SmaKit.set_small_font(go, 10)
	row.add_child(go)
	card.add_child(row)
	return card


func _render_ipo_strip(ipo: Dictionary) -> Control:
	if ipo.is_empty():
		return null
	var sym := String(ipo["symbol"])
	var phase := String(ipo["phase"])
	var card := PanelContainer.new()
	card.name = "DashboardIpoStrip"
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.GOLD, 9, false))
	var row: BoxContainer = SmaKit.vbox(4) if _mobile_layout else SmaKit.hbox(10)
	var msg := I18n.t("ipo.stripBookbuild" if phase == "bookbuild" else "ipo.stripListed", {
		"symbol": sym,
		"name": I18n.t("ipo.issuer.%s.name" % sym),
		"price": SmaFormat.money(float(ipo["offerPrice"] if phase == "bookbuild" else ipo["currentPrice"])),
		"days": int(ipo["daysToDebut"] if phase == "bookbuild" else ipo["lockupDaysLeft"]),
		"pop": SmaFormat.pct(float(ipo["debutPopPct"]), 1),
	})
	var lbl := SmaKit.label("★ " + msg, 11, SmaUiTheme.GOLD)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var go := SmaKit.button(I18n.t("ipo.goDesk"), func():
		var m := get_tree().get_first_node_in_group("main") as SmaMain
		if m != null:
			m.navigate("news"))
	if _mobile_layout:
		go.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	SmaKit.set_small_font(go, 10)
	row.add_child(go)
	card.add_child(row)
	return card


func _render_market_pulse() -> PanelContainer:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("dashboard.marketPulse"), 15))
	box.add_child(SmaKit.muted(I18n.t("dashboard.marketPulseSubtitle"), 11))
	var index_row := SmaKit.hbox(8)
	index_row.add_child(SmaKit.caption(I18n.t("dashboard.indexLabel")))
	index_row.add_child(SmaKit.hspacer())
	_index_labels.assign([SmaKit.label("", 16), SmaKit.label("", 12)])
	for label in _index_labels:
		index_row.add_child(label)
	box.add_child(index_row)
	box.add_child(SmaKit.caption(I18n.t("dashboard.gainers")))
	for index in 2:
		box.add_child(_mover_row())
	box.add_child(SmaKit.caption(I18n.t("dashboard.losers")))
	for index in 2:
		box.add_child(_mover_row())
	box.add_child(SmaKit.button(I18n.t("nav.market"), _go_market))
	return card


func _mover_row() -> HBoxContainer:
	var line := SmaKit.hbox(6)
	line.add_child(SmaKit.label("", 12))
	line.add_child(SmaKit.muted("", 10))
	line.add_child(SmaKit.hspacer())
	line.add_child(SmaKit.label("", 11))
	line.add_child(SmaKit.label("", 11))
	_mover_rows.append(line)
	return line


func on_tick() -> void:
	if _portfolio_labels.is_empty() or game.exchange == null:
		return
	_update_greeting()
	var account: Dictionary = game.exchange.state["account"]
	var equity: float = game.get_equity()
	var ret: float = game.trading_return_pct()
	_portfolio_labels[0].text = SmaFormat.money(equity)
	_portfolio_labels[1].text = "%s %s" % [SmaFormat.pct(ret, 2), I18n.t("dashboard.sinceStart")]
	_portfolio_labels[1].add_theme_color_override("font_color", SmaKit.value_color(ret))
	_portfolio_labels[2].text = I18n.t("dashboard.cashLine", {
		"value": SmaFormat.money(float(account["cash"]))})
	_portfolio_labels[4].text = I18n.t("wallet.cashLine", {
		"value": SmaFormat.money(float(game.wallet["cash"]))})
	_portfolio_labels[3].text = I18n.t("dashboard.positionsLine", {
		"value": account["positions"].size()})
	if _mandate_card != null:
		SmaMandateCard.update_live(_mandate_card, game)
	var index_change: float = game.market_index_change()
	_index_labels[0].text = SmaFormat.num(game.market_index(), 2)
	_index_labels[1].text = SmaFormat.pct(index_change, 2)
	_index_labels[1].add_theme_color_override("font_color", SmaKit.value_color(index_change))

	var companies: Dictionary = game.exchange.state["companies"]
	var movers: Array = []
	for ticker in companies:
		var company: Dictionary = companies[ticker]
		var last := float(company.get("last", 0.0))
		var previous := float(company.get("prevClose", last))
		var change := (last / previous - 1.0) * 100.0 if previous > 0.0 else 0.0
		movers.append({
			"ticker": String(ticker), "last": last, "change": change,
			"name": String(company.get("company", {}).get("name", ticker)),
		})
	movers.sort_custom(func(a, b): return float(a["change"]) > float(b["change"]))
	for i in _mover_rows.size():
		var at := i if i < 2 else movers.size() + 1 - i
		var line := _mover_rows[i]
		line.visible = at >= 0 and at < movers.size()
		if not line.visible:
			continue
		var row: Dictionary = movers[at]
		line.get_child(0).text = row["ticker"]
		line.get_child(1).text = row["name"]
		line.get_child(3).text = SmaFormat.money(row["last"])
		var change_label := line.get_child(4) as Label
		change_label.text = SmaFormat.pct(row["change"], 2)
		change_label.add_theme_color_override("font_color", SmaKit.value_color(row["change"]))


func _render_activity() -> PanelContainer:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("dashboard.activityTitle"), 15))
	box.add_child(SmaKit.muted(I18n.t("dashboard.activitySubtitle"), 11))
	var trades: Array = []
	if game.exchange != null:
		trades = game.exchange.state["account"].get("trades", [])
	if trades.is_empty():
		box.add_child(SmaKit.muted(I18n.t("dashboard.noTradesTitle"), 12))
		return card
	for index in mini(4, trades.size()):
		var trade: Dictionary = trades[index]
		var line := SmaKit.hbox(8)
		line.add_child(SmaKit.caption(String(trade.get("side", "")).to_upper()))
		line.add_child(SmaKit.label(String(trade.get("ticker", "")), 12))
		line.add_child(SmaKit.muted(I18n.t("dashboard.tradeMeta", {
			"qty": SmaFormat.num(float(trade.get("qty", 0)), 0),
			"price": SmaFormat.money(float(trade.get("price", 0.0)))}), 11))
		box.add_child(line)
	return card


func _render_corporate() -> PanelContainer:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("dashboard.corporateTitle"), 15))
	box.add_child(SmaKit.muted(I18n.t("dashboard.corporateSubtitle"), 11))
	var offerings: Array = game.rights_offerings()
	for offering in offerings:
		var line := SmaKit.vbox(2)
		var text := SmaKit.muted(I18n.t("dashboard.rightsTerms", {
			"ticker": String(offering["ticker"]),
			"ratio": SmaFormat.num(float(offering["ratio"]) * 100.0, 0),
			"price": SmaFormat.money(float(offering["price"])),
			"deadline": SmaCalendar.iso_date(int(offering["deadlineDay"])),
		}), 11)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_child(text)
		var actions := SmaKit.hbox(6)
		actions.add_child(SmaKit.button(I18n.t("dashboard.subscribe"),
			_subscribe_rights.bind(String(offering["id"])), true))
		actions.add_child(SmaKit.button(I18n.t("dashboard.decline"),
			_decline_rights.bind(String(offering["id"]))))
		line.add_child(actions)
		box.add_child(line)
	var actions_rows: Array = game.corporate_actions(6)
	if actions_rows.is_empty():
		box.add_child(SmaKit.muted(I18n.t("dashboard.noCorporate"), 11))
	for action in actions_rows:
		var kind := String(action.get("type", ""))
		var line := SmaKit.hbox(6)
		line.add_child(SmaKit.label(I18n.t("corporate.type.%s" % kind), 11,
			SmaUiTheme.ACCENT))
		line.add_child(SmaKit.label(String(action.get("ticker", "")), 11))
		line.add_child(SmaKit.hspacer())
		if action.has("ratio"):
			line.add_child(SmaKit.muted("×" + SmaFormat.num(float(action["ratio"]), 2), 10))
		if action.has("dps"):
			line.add_child(SmaKit.muted(SmaFormat.money(float(action["dps"])), 10))
		line.add_child(SmaKit.caption(SmaCalendar.iso_date(int(action.get("day", 0)))))
		box.add_child(line)
	return card


func _subscribe_rights(offering_id: String) -> void:
	game.subscribe_rights(offering_id)
	refresh()


func _decline_rights(offering_id: String) -> void:
	game.decline_rights(offering_id)
	refresh()


func _render_review() -> PanelContainer:
	var summary: Dictionary = game.review_summary()
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("dashboard.reviewTitle"), 15))
	box.add_child(SmaKit.muted(I18n.t("dashboard.reviewSubtitle"), 11))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 3)
	for spec in [
		["dashboard.winRate", SmaFormat.pct_plain(float(summary.get("winRatePct", 0.0)), 1)],
		["dashboard.profitFactor", SmaFormat.num(float(summary.get("profitFactor", 0.0)), 2)],
		["dashboard.realized", SmaFormat.signed_money(float(summary.get("realizedPnl", 0.0)))],
		["dashboard.dividends", SmaFormat.money(float(summary.get("dividends", 0.0)))],
		["dashboard.concentration", SmaFormat.pct_plain(float(
			summary.get("concentrationPct", 0.0)), 1)],
	]:
		var stat := SmaKit.vbox(0)
		stat.add_child(SmaKit.caption(I18n.t(String(spec[0]))))
		stat.add_child(SmaKit.label(String(spec[1]), 13))
		grid.add_child(stat)
	box.add_child(grid)
	box.add_child(SmaKit.separator())
	var timeline: Array = game.review_timeline(6)
	if timeline.is_empty():
		box.add_child(SmaKit.muted(I18n.t("dashboard.noTimeline"), 11))
	for row in timeline:
		var kind := String(row.get("kind", ""))
		var side := String(row.get("side", ""))
		var line := SmaKit.hbox(6)
		line.add_child(SmaKit.caption(SmaCalendar.iso_date(int(row.get("day", 0)))))
		line.add_child(SmaKit.label(I18n.t("review.kind.%s" % kind), 10,
			SmaUiTheme.MUTED))
		line.add_child(SmaKit.label(String(row.get("ticker", "")), 11))
		line.add_child(SmaKit.hspacer())
		line.add_child(SmaKit.muted(_side_text(kind, side), 10))
		line.add_child(SmaKit.label(SmaFormat.money(float(row.get("amount", 0.0))), 10))
		box.add_child(line)
	return card


func _side_text(kind: String, side: String) -> String:
	if kind == "dividend":
		return ""
	if kind == "futures":
		return I18n.t("futures.open" if side == "open" else "futures.close")
	if kind == "option":
		return I18n.t("trade.%s" % side) if I18n.has_key("trade.%s" % side) else side
	var key := "trade.%s" % side
	return I18n.t(key) if I18n.has_key(key) else side


func _go_portfolio() -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null:
		main.navigate("portfolio")


func _go_market() -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null:
		main.navigate("market")


func _quest_tracker() -> Control:
	var q:Dictionary = game.career.quests
	var n:int = q.currentChapter
	var card := SmaKit.card(9)
	card.name = "QuestTracker"
	card.add_theme_stylebox_override("panel",SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT,SmaUiTheme.GOLD,9,false))
	var box := SmaKit.vbox(4)
	card.add_child(box)
	var head := SmaKit.flow(6)
	head.add_child(SmaKit.badge(I18n.t("cg.ch%d"%n),SmaUiTheme.PANEL,SmaUiTheme.ACCENT))
	head.add_child(SmaKit.label(I18n.t("cg.sub%d"%n),14))
	head.add_child(SmaKit.button(I18n.t("quests.quests"),func():
		var main := get_tree().get_first_node_in_group("main")
		main.navigate("story")
		main._screens.story.select_tab("quests")))
	box.add_child(head)
	if n<=4:
		for id in SmaQuests.MAIN_CHAPTERS[n-1]:
			var done:bool = id in q.claimedMainSteps
			box.add_child(SmaKit.wrapped(("■ " if done else "□ ")+I18n.t("quests.%s"%id),12,SmaUiTheme.ACCENT if done else SmaUiTheme.TEXT))
	return card
