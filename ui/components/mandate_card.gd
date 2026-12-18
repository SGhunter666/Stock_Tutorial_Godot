## Shared interactive card for Mr. Wang's Day 05 seed client mandate ($50,000
## independent cash account). Rendered on Dashboard and on Fund screen pre-Rank 5.
class_name SmaMandateCard
extends RefCounted


static func build(game_ref: Variant, mobile: bool, show_advance: bool,
		on_changed: Callable, on_navigate: Callable, on_fund_desk: bool = false,
		selected_state: Dictionary = {}) -> Control:
	if game_ref == null or not game_ref.started:
		return null
	var status := String(game_ref.mandate.get("status", "none"))
	match status:
		"active":
			return _build_active(game_ref, mobile, show_advance, on_changed,
				on_navigate, on_fund_desk, selected_state)
		"completed", "breached":
			return _build_settled(game_ref, mobile, on_changed, on_navigate, on_fund_desk)
		_:
			return _build_offer(game_ref, mobile, show_advance, on_changed, on_navigate, on_fund_desk)


static func update_live(card: Control, game_ref: Variant) -> void:
	if card == null or not is_instance_valid(card) or game_ref == null or not game_ref.is_mandate_active():
		return
	if not card.has_meta("live_labels"):
		return
	var labels: Dictionary = card.get_meta("live_labels")
	var m: Dictionary = game_ref.mandate_metrics()
	if m.is_empty():
		return
	var eq_lbl := labels.get("equity") as Label
	if eq_lbl != null and is_instance_valid(eq_lbl):
		eq_lbl.text = "%s (%s)" % [
			SmaFormat.money(float(m["equity"])),
			SmaFormat.pct(float(m["returnPct"]), 2),
		]
		eq_lbl.add_theme_color_override("font_color", SmaKit.value_color(float(m["pnl"])))
	var cash_lbl := labels.get("cash") as Label
	if cash_lbl != null and is_instance_valid(cash_lbl):
		cash_lbl.text = "%s (%.1f%%)" % [
			SmaFormat.money(float(m["cash"])),
			float(m["cashPct"]),
		]
	var dd_lbl := labels.get("dd") as Label
	if dd_lbl != null and is_instance_valid(dd_lbl):
		var dd := float(m["drawdownPct"])
		dd_lbl.text = "%s / %s" % [
			SmaFormat.pct_plain(dd, 2),
			SmaFormat.pct_plain(float(m["maxDrawdownLimitPct"]), 0),
		]
		var dd_col := SmaUiTheme.POSITIVE
		if dd >= float(m["maxDrawdownLimitPct"]) * 0.75:
			dd_col = SmaUiTheme.NEGATIVE
		elif dd >= float(m["maxDrawdownLimitPct"]) * 0.45:
			dd_col = SmaUiTheme.WARNING
		dd_lbl.add_theme_color_override("font_color", dd_col)


static func _wrapped(text: String, size: int = 12, color: Color = SmaUiTheme.MUTED) -> Label:
	var lbl := SmaKit.label(text, size, color)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return lbl


static func _build_offer(game_ref: Variant, mobile: bool, show_advance: bool,
		on_changed: Callable, on_navigate: Callable, on_fund_desk: bool) -> Control:
	var card := SmaKit.card(14)
	card.name = "OpeningMandateInvite"
	var box := SmaKit.vbox(6)
	card.add_child(box)
	var head: BoxContainer = SmaKit.vbox(2) if mobile else SmaKit.hbox(8)
	var title := _wrapped(I18n.t("desk.inviteTitle"), 18, SmaUiTheme.ACCENT)
	head.add_child(title)
	head.add_child(SmaKit.label(I18n.t("mandate.badgeOffer"), 11, SmaUiTheme.GOLD))
	box.add_child(head)
	box.add_child(_wrapped(I18n.t("desk.inviteBrief"), 12, SmaUiTheme.TEXT))
	box.add_child(_wrapped(I18n.t("desk.inviteTerms", {
		"amount": SmaFormat.money(SmaMandate.CAPITAL),
		"days": SmaMandate.DURATION_DAYS,
		"drawdown": SmaFormat.pct_plain(SmaPresets.drawdown_limit(game_ref.mandate,SmaMandate.MAX_DRAWDOWN_PCT), 0),
		"fee": SmaFormat.money(SmaMandate.BASE_FEE*SmaPresets.modifier(game_ref.mandate,"feeIncomeMult")),
		"perf": SmaFormat.pct_plain(SmaMandate.PERF_FEE_RATE * 100.0*SmaPresets.modifier(game_ref.mandate,"feeIncomeMult"), 1),
	}), 12, SmaUiTheme.MUTED))
	box.add_child(_wrapped(I18n.t("mandate.rulesLine", {
		"cap": SmaFormat.pct_plain(SmaMandate.MAX_POSITION_WEIGHT * 100.0, 0),
		"cash": SmaFormat.pct_plain(SmaMandate.MIN_CASH_WEIGHT * 100.0, 0),
		"target": SmaFormat.pct_plain(SmaMandate.TARGET_RETURN_PCT, 0),
	}), 11, SmaUiTheme.DIM))
	var actions := SmaKit.flow(8)
	var accept := SmaKit.button(I18n.t("mandate.acceptBtn", {
		"amount": SmaFormat.compact(SmaMandate.CAPITAL),
	}), func():
		var res: Dictionary = game_ref.accept_opening_mandate()
		if bool(res.get("ok", false)) and on_changed.is_valid():
			on_changed.call(), true)
	accept.name = "OpeningMandateAccept"
	accept.disabled = game_ref.is_story_paused() or game_ref.is_fast_forwarding()
	actions.add_child(accept)
	var fund_ready: bool = game_ref.fund_unlocked()
	if not (on_fund_desk and fund_ready):
		var next_target := "fund" if fund_ready else "career"
		var next := SmaKit.button(I18n.t("objective.goFund" if fund_ready else "desk.inviteNext"), func():
			if on_navigate.is_valid():
				on_navigate.call(next_target))
		next.name = "OpeningMandateNext"
		actions.add_child(next)
	if show_advance and game_ref.get_day() == game_ref.FIRST_MANDATE_DAY:
		var advance := SmaKit.button(I18n.t("desk.nextSession"), game_ref.step_day)
		advance.name = "OpeningDeskAdvance"
		advance.disabled = game_ref.is_story_paused() or game_ref.is_fast_forwarding()
		actions.add_child(advance)
	box.add_child(actions)
	return card


static func _build_active(game_ref: Variant, mobile: bool, show_advance: bool,
		on_changed: Callable, on_navigate: Callable, on_fund_desk: bool,
		selected_state: Dictionary) -> Control:
	var m: Dictionary = game_ref.mandate_metrics()
	var card := PanelContainer.new()
	card.name = "OpeningMandateActive"
	var border := SmaUiTheme.GOLD if SmaUiTheme.is_pixel() else SmaUiTheme.ACCENT
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, border, 12, false))
	var box := SmaKit.vbox(8)
	card.add_child(box)

	var head: BoxContainer = SmaKit.vbox(2) if mobile else SmaKit.hbox(8)
	var cid := String(game_ref.mandate.get("clientId", SmaMandate.CLIENT_ID))
	var cdef := SmaMandate.client_def(cid)
	head.add_child(_wrapped(I18n.t(String(cdef["titleKey"])), 16, SmaUiTheme.GOLD))
	head.add_child(SmaKit.label(I18n.t("mandate.daysLeft", {
		"left": int(m["daysLeft"]),
		"total": int(m["durationDays"]),
	}), 11, SmaUiTheme.INFO))
	box.add_child(head)
	if SmaMandate.is_rare_tender(cid):
		var rule_lbl := _wrapped(I18n.t("mandate.activeRuleBanner", {
			"rule": I18n.t(String(cdef.get("ruleKey", ""))),
		}), 11, SmaUiTheme.GOLD)
		rule_lbl.name = "MandateRuleBanner"
		box.add_child(rule_lbl)

	var kpis := GridContainer.new()
	kpis.columns = 2 if mobile else 4
	kpis.add_theme_constant_override("h_separation", 10)
	kpis.add_theme_constant_override("v_separation", 6)
	kpis.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var eq_box := _kpi(I18n.t("mandate.kpi.equity"), "%s (%s)" % [
		SmaFormat.money(float(m["equity"])), SmaFormat.pct(float(m["returnPct"]), 2),
	], SmaKit.value_color(float(m["pnl"])))
	var cash_box := _kpi(I18n.t("mandate.kpi.cash"), "%s (%.1f%%)" % [
		SmaFormat.money(float(m["cash"])), float(m["cashPct"]),
	], SmaUiTheme.TEXT)
	var dd := float(m["drawdownPct"])
	var dd_col := SmaUiTheme.NEGATIVE if dd >= float(m["maxDrawdownLimitPct"]) * 0.75 else (
		SmaUiTheme.WARNING if dd >= float(m["maxDrawdownLimitPct"]) * 0.45 else SmaUiTheme.POSITIVE)
	var dd_box := _kpi(I18n.t("mandate.kpi.drawdown"), "%s / %s" % [
		SmaFormat.pct_plain(dd, 2), SmaFormat.pct_plain(float(m["maxDrawdownLimitPct"]), 0),
	], dd_col)
	var trust_val := int(m["trust"])
	var trust_col := SmaUiTheme.POSITIVE if trust_val >= 70 else (
		SmaUiTheme.WARNING if trust_val >= 45 else SmaUiTheme.NEGATIVE)
	var trust_box := _kpi(I18n.t("mandate.kpi.trust"), "%d / 100" % trust_val, trust_col)
	for entry in [eq_box, cash_box, dd_box, trust_box]:
		kpis.add_child(entry["node"])
	box.add_child(kpis)
	card.set_meta("live_labels", {
		"equity": eq_box["value"],
		"cash": cash_box["value"],
		"dd": dd_box["value"],
	})

	box.add_child(_wrapped(I18n.t("mandate.separateHint", {
		"cap": SmaFormat.pct_plain(float(m["maxPositionWeight"]) * 100.0, 0),
		"cash": SmaFormat.pct_plain(float(m["minCashWeight"]) * 100.0, 0),
	}), 11, SmaUiTheme.DIM))

	var tickers: Array[String] = game_ref.mandate_unlocked_tickers()
	var quotes: Dictionary = game_ref.fund_quotes()
	var error_lbl := _wrapped("", 11, SmaUiTheme.NEGATIVE)
	error_lbl.visible = false
	if not tickers.is_empty():
		var saved_tk := String(selected_state.get("ticker", tickers[0]))
		var sel_idx := tickers.find(saved_tk)
		if sel_idx < 0:
			sel_idx = 0
		var cur_tk := tickers[sel_idx]
		selected_state["ticker"] = cur_tk
		var order_row: Container = SmaKit.vbox(6) if mobile else SmaKit.hbox(6)
		order_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var select := OptionButton.new()
		select.name = "MandateTickerSelect"
		select.clip_text = true
		select.fit_to_longest_item = false
		select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		select.custom_minimum_size.x = 0 if mobile else 170
		for i in tickers.size():
			var tk := tickers[i]
			var px := float(quotes.get(tk, {}).get("last", 0.0))
			select.add_item("%s · %s" % [tk, SmaFormat.money(px)], i)
		select.selected = sel_idx
		order_row.add_child(select)

		var qty_spin := SpinBox.new()
		qty_spin.name = "MandateQtySpin"
		qty_spin.min_value = 1
		qty_spin.max_value = 10000
		qty_spin.step = 1
		qty_spin.value = maxi(1, int(selected_state.get("qty", 25)))
		qty_spin.custom_minimum_size.x = 92
		order_row.add_child(qty_spin)

		var btns := SmaKit.flow(6)
		var set_budget := func(dollars: float):
			var tk := tickers[clampi(select.selected, 0, tickers.size() - 1)]
			var q: Dictionary = game_ref.exchange.quote(tk)
			var ask := float(q.get("ask", q.get("last", 0.0)))
			var max_q := SmaMandate.max_buyable_qty(game_ref.mandate, game_ref.fund_quotes(), tk)
			if ask > 0.0:
				var target_q := int(floor(dollars / ask))
				qty_spin.value = maxi(1, mini(target_q, max_q) if max_q > 0 else target_q)
				selected_state["qty"] = int(qty_spin.value)
		btns.add_child(SmaKit.button("$5k", set_budget.bind(5000.0)))
		btns.add_child(SmaKit.button("$10k", set_budget.bind(10000.0)))

		var buy_btn := SmaKit.button(I18n.t("mandate.buyBtn"), func():
			var tk := tickers[clampi(select.selected, 0, tickers.size() - 1)]
			selected_state["ticker"] = tk
			selected_state["qty"] = int(qty_spin.value)
			var res: Dictionary = game_ref.mandate_buy(tk, int(qty_spin.value))
			if bool(res.get("ok", false)):
				if on_changed.is_valid():
					on_changed.call()
			else:
				error_lbl.text = I18n.t(String(res.get("error", "mandate.errorNotActive")))
				error_lbl.visible = true, true)
		buy_btn.name = "MandateBuyBtn"
		btns.add_child(buy_btn)

		var sell_btn := SmaKit.button(I18n.t("mandate.sellBtn"), func():
			var tk := tickers[clampi(select.selected, 0, tickers.size() - 1)]
			selected_state["ticker"] = tk
			selected_state["qty"] = int(qty_spin.value)
			var res: Dictionary = game_ref.mandate_sell(tk, int(qty_spin.value))
			if bool(res.get("ok", false)):
				if on_changed.is_valid():
					on_changed.call()
			else:
				error_lbl.text = I18n.t(String(res.get("error", "mandate.errorNoPosition")))
				error_lbl.visible = true)
		sell_btn.name = "MandateSellBtn"
		btns.add_child(sell_btn)

		select.item_selected.connect(func(idx: int):
			if idx >= 0 and idx < tickers.size():
				selected_state["ticker"] = tickers[idx]
				error_lbl.visible = false)
		qty_spin.value_changed.connect(func(v: float):
			selected_state["qty"] = int(v))

		order_row.add_child(btns)
		box.add_child(order_row)
		box.add_child(SmaKit.button(I18n.t("desk22.jump"),func():
			game_ref.open_trade_for(selected_state.ticker,"mandate"),true))
		box.add_child(error_lbl)

	var rows: Array = game_ref.mandate_positions()
	if rows.is_empty():
		box.add_child(_wrapped(I18n.t("mandate.emptyBook"), 11, SmaUiTheme.MUTED))
	else:
		var book_box := SmaKit.vbox(4)
		for r in rows:
			var tk := String(r["ticker"])
			var qty := int(r["qty"])
			var pnl := float(r["pnl"])
			var line: Container = SmaKit.flow(6) if mobile else SmaKit.hbox(8)
			line.add_child(SmaKit.label("%s ×%s" % [tk, SmaFormat.quantity(qty)], 12, SmaUiTheme.TEXT))
			line.add_child(SmaKit.muted("@ %s → %s" % [
				SmaFormat.money(float(r["avgCost"])), SmaFormat.money(float(r["last"])),
			], 11))
			if not mobile:
				line.add_child(SmaKit.hspacer())
			line.add_child(SmaKit.label("%s (%s)" % [
				SmaFormat.signed_money(pnl), SmaFormat.pct(float(r["pnlPct"]), 2),
			], 11, SmaKit.value_color(pnl)))
			var close_btn := SmaKit.button(I18n.t("mandate.sellAll"), func():
				var res: Dictionary = game_ref.mandate_sell(tk, qty)
				if bool(res.get("ok", false)) and on_changed.is_valid():
					on_changed.call())
			var jump := SmaKit.button(I18n.t("desk22.chart"),game_ref.open_trade_for.bind(tk,"mandate"))
			jump.name = "MandateChart_"+tk
			line.add_child(jump)
			line.add_child(close_btn)
			book_box.add_child(line)
		box.add_child(book_box)

	var footer := SmaKit.flow(8)
	if not on_fund_desk:
		var desk_btn := SmaKit.button(I18n.t("mandate.openDesk"), func():
			if on_navigate.is_valid():
				on_navigate.call("fund"))
		desk_btn.name = "MandateOpenDeskBtn"
		footer.add_child(desk_btn)
	var fund_ready: bool = game_ref.fund_unlocked()
	if not (on_fund_desk and fund_ready):
		var next_btn := SmaKit.button(I18n.t("objective.goFund" if fund_ready else "desk.inviteNext"), func():
			if on_navigate.is_valid():
				on_navigate.call("fund" if fund_ready else "career"))
		next_btn.name = "OpeningMandateNext"
		footer.add_child(next_btn)
	if show_advance and game_ref.get_day() == game_ref.FIRST_MANDATE_DAY:
		var adv := SmaKit.button(I18n.t("desk.nextSession"), game_ref.step_day)
		adv.name = "OpeningDeskAdvance"
		adv.disabled = game_ref.is_story_paused() or game_ref.is_fast_forwarding()
		footer.add_child(adv)
	if footer.get_child_count() > 0:
		box.add_child(footer)
	else:
		footer.free()
	return card


static func _build_settled(game_ref: Variant, _mobile: bool, on_changed: Callable,
		on_navigate: Callable, on_fund_desk: bool) -> Control:
	var m: Dictionary = game_ref.mandate_metrics()
	var cid := String(game_ref.mandate.get("clientId", SmaMandate.CLIENT_ID))
	var cdef := SmaMandate.client_def(cid)
	var is_wang := cid == SmaMandate.CLIENT_ID
	var passed := String(m["status"]) == "completed"
	var card := PanelContainer.new()
	card.name = "OpeningMandateResult"
	var border := SmaUiTheme.POSITIVE if passed else SmaUiTheme.NEGATIVE
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, border, 12, false))
	var box := SmaKit.vbox(6)
	card.add_child(box)
	var title_txt := I18n.t("mandate.completedTitle" if passed else "mandate.breachedTitle") if is_wang \
		else "%s · %s" % [I18n.t(String(cdef["nameKey"])), I18n.t("mandate.statusDone" if passed else "mandate.statusBreached")]
	box.add_child(_wrapped(title_txt, 16, border))
	if passed:
		var body_key := "mandate.completedBody" if is_wang else "mandate.clientCompletedBody"
		box.add_child(_wrapped(I18n.t(body_key, {
			"client": I18n.t(String(cdef["nameKey"])),
			"days": int(cdef["days"]),
			"equity": SmaFormat.money(float(m["equity"])),
			"ret": SmaFormat.pct(float(m["returnPct"]), 2),
			"dd": SmaFormat.pct_plain(float(m["maxDrawdownPct"]), 2),
			"payout": SmaFormat.money(float(m["payout"])),
			"xp": int(m["xpAwarded"]),
		}), 12, SmaUiTheme.TEXT))
	else:
		box.add_child(_wrapped(I18n.t("mandate.breachedBody", {
			"equity": SmaFormat.money(float(m["equity"])),
			"dd": SmaFormat.pct_plain(float(m["maxDrawdownPct"]), 2),
			"limit": SmaFormat.pct_plain(float(m["maxDrawdownLimitPct"]), 0),
		}), 12, SmaUiTheme.TEXT))
	var actions := SmaKit.flow(8)
	if not passed:
		var retry := SmaKit.button(I18n.t("mandate.retryBtn"), func():
			var res: Dictionary = game_ref.accept_opening_mandate()
			if bool(res.get("ok", false)) and on_changed.is_valid():
				on_changed.call(), true)
		retry.name = "OpeningMandateAccept"
		retry.disabled = not bool(m["canRetry"]) or game_ref.is_story_paused() or game_ref.is_fast_forwarding()
		actions.add_child(retry)
		if not bool(m["canRetry"]):
			box.add_child(_wrapped(I18n.t("mandate.retryTomorrow"), 11, SmaUiTheme.DIM))
	var fund_ready: bool = game_ref.fund_unlocked()
	if not (on_fund_desk and fund_ready):
		var next := SmaKit.button(I18n.t("objective.goFund" if fund_ready else "desk.inviteNext"), func():
			if on_navigate.is_valid():
				on_navigate.call("fund" if fund_ready else "career"), passed)
		next.name = "OpeningMandateNext"
		actions.add_child(next)
	box.add_child(actions)
	return card


static func _kpi(label_txt: String, value_txt: String, col: Color) -> Dictionary:
	var box := SmaKit.vbox(1)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(SmaKit.caption(label_txt))
	var val := SmaKit.label(value_txt, 12, col)
	val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(val)
	return {"node": box, "value": val}
