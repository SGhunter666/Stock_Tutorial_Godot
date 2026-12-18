## Small UI factory used by every screen. These helpers exist to keep screens
## focused on layout and state, not on repeating Control boilerplate.
class_name SmaKit
extends RefCounted


static func set_touch_targets(root: Control, enabled: bool) -> void:
	for button: Control in root.find_children("*", "BaseButton", true, false):
		if enabled:
			if not button.has_meta("desktop_min_height"):
				button.set_meta("desktop_min_height", button.custom_minimum_size.y)
			button.custom_minimum_size.y = maxf(36.0, float(button.get_meta("desktop_min_height")))
		elif button.has_meta("desktop_min_height"):
			button.custom_minimum_size.y = float(button.get_meta("desktop_min_height"))
			button.remove_meta("desktop_min_height")


static func set_mobile_wrap(root: Control, enabled: bool) -> void:
	for node: Label in root.find_children("*", "Label", true, false):
		var parent := node.get_parent()
		if not (parent is VBoxContainer or parent is PanelContainer):
			continue
		if parent.get_parent() is HFlowContainer:
			continue
		if enabled:
			if not node.has_meta("desktop_autowrap"):
				node.set_meta("desktop_autowrap", node.autowrap_mode)
			if node.autowrap_mode == TextServer.AUTOWRAP_OFF:
				node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		elif node.has_meta("desktop_autowrap"):
			node.autowrap_mode = int(node.get_meta("desktop_autowrap")) as TextServer.AutowrapMode
			node.remove_meta("desktop_autowrap")


static func label(text: String, size: int = 13,
		color: Color = Color(0, 0, 0, 0)) -> Label:
	var node := Label.new()
	node.text = text
	if SmaUiTheme.is_pixel():
		var snapped := SmaUiTheme.resolve_font(size, true)
		node.add_theme_font_override("font", snapped["font"])
		node.add_theme_font_size_override("font_size", int(snapped["size"]))
	else:
		var scaled := maxi(9, int(round(float(size) * SmaUiTheme.density)))
		node.add_theme_font_size_override("font_size", scaled)
	node.add_theme_color_override("font_color",
		SmaUiTheme.TEXT if color.a <= 0.0 else color)
	return node


static func muted(text: String, size: int = 12) -> Label:
	return label(text, size, SmaUiTheme.MUTED)


static func title(text: String, size: int = 20) -> Label:
	var light_mode := SmaUiTheme.mode == "light"
	var col := Color("#7c2d12") if light_mode else Color("#fef3c7")
	var decorated := text
	if text != "" and not (text.begins_with("◆") or text.begins_with("★") or text.begins_with("▶")):
		decorated = "◆ " + text
	var node := label(decorated, size, col)
	node.add_theme_color_override("font_shadow_color",
		Color(1.0, 0.98, 0.92, 0.85) if light_mode else Color("#04070e"))
	node.add_theme_constant_override("shadow_offset_x", 1 if light_mode else 2)
	node.add_theme_constant_override("shadow_offset_y", 1 if light_mode else 2)
	return node


static func caption(text: String) -> Label:
	var node := label(text, 11, SmaUiTheme.DIM)
	return node


static func card(margin: int = 12) -> PanelContainer:
	var panel := PanelContainer.new()
	var pad := maxi(5, int(round(float(margin) * SmaUiTheme.density)))
	var style := SmaUiTheme.panel_style(SmaUiTheme.PANEL, SmaUiTheme.BORDER, pad, true)
	panel.add_theme_stylebox_override("panel", style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return panel


static func modal_card(margin: int = 20) -> PanelContainer:
	var panel := PanelContainer.new()
	var pad := maxi(8, int(round(float(margin) * SmaUiTheme.density)))
	var bg := Color("#fffaf0") if SmaUiTheme.mode == "light" else Color("#0f1b30")
	var hi := SmaUiTheme.GOLD
	panel.add_theme_stylebox_override("panel", SmaUiTheme.panel_style(bg, hi, pad, true))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return panel


static func modal_shell(dialog: Control, dismiss: Callable, layer: int, margin: int) -> PanelContainer:
	dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	dialog.z_index = layer
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.08, 0.82)
	dim.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			dismiss.call())
	dialog.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialog.add_child(center)
	var panel := modal_card(margin)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	return panel


## Use the actual parent size, including native mobile scaling. CenterContainer
## handles positioning while the scrollable child absorbs height changes.
static func fit_modal(dialog: Control, panel: PanelContainer, preferred: Vector2,
		inset := Vector2(16, 24)) -> void:
	panel.name = "DialogPanel"
	var fit := func():
		panel.custom_minimum_size = preferred.min((dialog.size - inset).max(Vector2.ZERO))
	dialog.resized.connect(fit)
	fit.call()


static func wrapped(text: String, px: int, color: Color = Color.TRANSPARENT) -> Label:
	var result := label(text, px, color)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return result


static func set_small_font(node: Control, px: int = 10) -> void:
	if SmaUiTheme.is_pixel():
		var snapped := SmaUiTheme.resolve_font(px, false)
		node.add_theme_font_override("font", snapped["font"])
		node.add_theme_font_size_override("font_size", int(snapped["size"]))
	else:
		node.add_theme_font_size_override("font_size", px)


static func vbox(separation: int = SmaUiTheme.GAP) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",
		maxi(1, int(round(float(separation) * SmaUiTheme.density))))
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box


static func hbox(separation: int = SmaUiTheme.GAP) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation",
		maxi(1, int(round(float(separation) * SmaUiTheme.density))))
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box


static func flow(separation: int = SmaUiTheme.GAP) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", separation)
	row.add_theme_constant_override("v_separation", 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return row


static func button(text: String, callback: Callable = Callable(), primary: bool = false) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE
	node.pressed.connect(_play_click)
	if SmaUiTheme.is_pixel():
		var snapped := SmaUiTheme.resolve_font(12, true)
		node.add_theme_font_override("font", snapped["font"])
		node.add_theme_font_size_override("font_size", int(snapped["size"]))
	else:
		node.add_theme_font_size_override("font_size",
			maxi(9, int(round(12.0 * SmaUiTheme.density))))
	if primary:
		SmaUiTheme.apply_arcade_button(node, "primary", 8)
	if callback.is_valid():
		node.pressed.connect(callback)
	return node


static func arcade_button(text: String, kind: String, callback: Callable = Callable(),
		font_px: int = 12) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE
	node.pressed.connect(_play_click)
	if SmaUiTheme.is_pixel():
		var snapped := SmaUiTheme.resolve_font(font_px, true)
		node.add_theme_font_override("font", snapped["font"])
		node.add_theme_font_size_override("font_size", int(snapped["size"]))
	else:
		node.add_theme_font_size_override("font_size", font_px)
	SmaUiTheme.apply_arcade_button(node, kind, 8)
	if callback.is_valid():
		node.pressed.connect(callback)
	return node


static func toggle(text: String, group: ButtonGroup = null) -> Button:
	var node := button(text)
	node.toggle_mode = true
	node.button_group = group
	return node


static func icon_rect(kind: String, px_size: Vector2 = Vector2(16, 16)) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = SmaPixelArt.icon(kind)
	rect.custom_minimum_size = px_size
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func badge(text: String, bg: Color, fg: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", SmaPixelArt.readout_box(bg, fg, 8, 4))
	pill.add_child(label(text, 11, fg))
	return pill


static func cell(text: String, ratio: float = 1.0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
		color: Color = Color(0, 0, 0, 0), size: int = 12) -> Label:
	var node := label(text, size, color)
	node.horizontal_alignment = align
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.size_flags_stretch_ratio = ratio
	node.clip_text = true
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func header_row(columns: Array, ratios: Array, aligns: Array = []) -> HBoxContainer:
	var row := hbox(8)
	row.add_theme_constant_override("separation", 8)
	var col := SmaUiTheme.GOLD if SmaUiTheme.is_pixel() else SmaUiTheme.DIM
	for index in columns.size():
		var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
		if index < aligns.size():
			align = aligns[index]
		var text := I18n.t(String(columns[index]))
		row.add_child(cell(text, float(ratios[index]), align, col, 11))
	return row


static func data_row(values: Array, ratios: Array, colors: Array = [], aligns: Array = []) -> HBoxContainer:
	var row := hbox(8)
	for index in values.size():
		var color := SmaUiTheme.TEXT
		if index < colors.size():
			color = colors[index]
		var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
		if index < aligns.size():
			align = aligns[index]
		row.add_child(cell(String(values[index]), float(ratios[index]), align, color, 12))
	return row


static func separator() -> HSeparator:
	var line := HSeparator.new()
	var style := StyleBoxFlat.new()
	style.anti_aliasing = false
	style.bg_color = Color("#04070e") if SmaUiTheme.mode != "light" else Color("#b58450")
	style.border_color = SmaUiTheme.BORDER
	style.border_width_bottom = 2
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	line.add_theme_stylebox_override("separator", style)
	return line


static func spacer(height: float = 0.0, expand: bool = false) -> Control:
	var node := Control.new()
	if height > 0.0:
		node.custom_minimum_size.y = height
	if expand:
		node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## Horizontal spring for HBox rows. Kept separate from spacer() so vertical and
## horizontal layouts cannot silently steal each other's expansion.
static func hspacer() -> Control:
	var node := Control.new()
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


static func scroll(height: float = 0.0) -> ScrollContainer:
	var node := ScrollContainer.new()
	node.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if height > 0.0:
		node.custom_minimum_size.y = height
	return node


static func value_color(value: float) -> Color:
	if value > 0.0:
		return SmaUiTheme.POSITIVE
	if value < 0.0:
		return SmaUiTheme.NEGATIVE
	return SmaUiTheme.MUTED


static func sector_label(sector: String) -> String:
	var key := "sector.%s" % sector
	if I18n.has_key(key):
		return I18n.t(key)
	return sector.capitalize()


static func liquidity_label(liquidity: String) -> String:
	var key := "liquidity.%s" % liquidity
	if I18n.has_key(key):
		return I18n.t(key)
	return liquidity.capitalize()


static func style_label(style: String) -> String:
	var key := "style.%s" % style
	if I18n.has_key(key):
		return I18n.t(key)
	return style.capitalize()


## Formats `SmaAttribution.explain_today` into localized human-readable prose so
## no stock drop or surge ever appears unexplained.
static func format_attribution(state: Dictionary, ticker: String) -> String:
	var info := SmaAttribution.explain_today(state, ticker)
	var key := String(info.get("key", "attr.flatConsolidation"))
	var params: Dictionary = info.get("params", {}).duplicate()
	if key == "attr.earningsToday":
		var r := String(params.get("reason", "inlineDigest"))
		params["short"] = I18n.t("earnings.reasonShort.%s" % r)
		params["desc"] = I18n.t("earnings.reasonDesc.%s" % r)
	elif key == "attr.companyNews":
		var tmpl := String(params.get("template", "downgrade"))
		var comp_name := String(SmaCompanyCatalog.get_company(ticker).get("name", ticker))
		var chg := absf(float(info.get("changePct", 0.0)))
		params["headline"] = I18n.t("news.template.%s" % tmpl, {
			"company": comp_name,
			"pct": SmaFormat.num(chg, 1) + "%",
		})
	elif key == "attr.catalyst":
		params["headline"] = I18n.t("news.template.%s" % params.get("template", ""), params)
	elif params.has("sector"):
		params["sector"] = sector_label(String(params["sector"]))
	var body := I18n.t(key, params) if I18n.has_key(key) else I18n.t("attr.orderFlowSell")
	return I18n.t("attr.prefix") + body


## Formats `SmaAttribution.candle_catalyst_map` into date -> localized short tag
## for `SmaCandleChart` crosshair hover tooltips.
static func format_candle_catalysts(state: Dictionary, ticker: String) -> Dictionary:
	var raw := SmaAttribution.candle_catalyst_map(state, ticker)
	var out := {}
	for date_key in raw.keys():
		var item: Dictionary = raw[date_key]
		var k := String(item.get("kind", ""))
		if k == "earnings":
			var r := String(item.get("reason", "inlineDigest"))
			out[date_key] = I18n.t("attr.candle.earnings", {
				"period": String(item.get("period", "")),
				"short": I18n.t("earnings.reasonShort.%s" % r),
			})
		elif k == "corporate":
			var act := String(item.get("type", ""))
			var act_key := "corporate.type.%s" % act
			out[date_key] = I18n.t("attr.candle.corp", {
				"action": I18n.t(act_key) if I18n.has_key(act_key) else act,
			})
		elif k == "news":
			out[date_key] = I18n.t("attr.candle.news")
		elif k == "catalyst":
			out[date_key] = I18n.t("news.kind.catalyst")
		elif k == "macro":
			out[date_key] = I18n.t("attr.candle.macro")
	return out


## Builds the interactive High-Stakes Market Event Decision Card (IPO,
## Earnings Call Q&A, FOMC Rate Night) shared by Dashboard and News screens.
static func build_market_event_card(game_ref: Variant, on_resolved: Callable, mobile: bool = false) -> Control:
	if game_ref == null or not game_ref.started:
		return null
	var evt: Dictionary = game_ref.active_market_event()
	if evt.is_empty():
		return null
	var kind := String(evt.get("kind", "ipo"))
	var catalyst := SmaMarketCatalysts.is_live_kind(kind)
	var ticker := String(evt.get("ticker", ""))
	var resolved := bool(evt.get("resolved", false))
	var card := PanelContainer.new()
	var border_col := SmaUiTheme.POSITIVE if resolved else SmaUiTheme.GOLD
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, border_col, 12, false))
	var box := vbox(7)
	card.add_child(box)
	_event_speaker(box, "chen_xi" if "earn" in kind else "zhou_heng", border_col)

	var head: BoxContainer = vbox(3) if mobile else hbox(8)
	head.add_child(label(I18n.t("events.kind.%s" % kind), 11, SmaUiTheme.GOLD))
	var title_label := label(I18n.t(String(evt.get("titleKey", "")), {
		"ticker": String(evt.get("ticker", "")),
		"issuer": String(evt.get("issuer", "")),
	}), 15)
	if mobile:
		title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(title_label)
	if not mobile:
		head.add_child(hspacer())
	var status_txt := I18n.t("events.statusDone") if resolved else I18n.t("events.statusLive", {
		"days": maxi(1, int(evt.get("expiresDay", 0)) - int(evt.get("day", 0)) + 1),
	})
	head.add_child(label(status_txt, 11, SmaUiTheme.POSITIVE if resolved else SmaUiTheme.WARNING))
	box.add_child(head)

	var m: Dictionary = evt.get("metrics", {})
	var clue_txt := I18n.t(String(evt.get("clueKey", "")), {
		"issuer": String(evt.get("issuer", "")),
		"ticker": String(evt.get("ticker", "")),
		"revGrowth": SmaFormat.pct(float(m.get("revGrowth", 0.0)), 0),
		"netMargin": SmaFormat.pct(float(m.get("netMargin", 0.0)), 0),
		"ps": "%.1fx" % float(m.get("psMultiple", 0.0)),
		"oversub": "%.1fx" % float(m.get("oversub", 0.0)),
		"surprise": SmaFormat.pct(float(m.get("surprisePct", 0.0)), 1),
		"runup": SmaFormat.pct(float(m.get("runupPct", 0.0)), 1),
		"rate": "%.2f%%" % float(m.get("policyRate", 0.0)),
		"inflation": "%.2f%%" % float(m.get("inflation", 0.0)),
	})
	var clue := muted(clue_txt, 12)
	clue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(clue)
	if catalyst:
		var research := flow(6)
		var offer := float(evt.get("offer", 0.0))
		if offer > 0.0:
			box.add_child(caption(I18n.t("events.offer", {"price": SmaFormat.money(offer)})))
		research.add_child(button(I18n.t("events.tradeTicker"), func():
			_open_catalyst_research(game_ref, ticker, false)))
		research.add_child(button(I18n.t("events.researchTicker"), func():
			_open_catalyst_research(game_ref, ticker, true)))
		box.add_child(research)

	if not resolved:
		var actions := flow(8)
		for choice in evt.get("choices", []):
			var cid := String(choice.get("id", ""))
			var stake := float(choice.get("stake", 0.0))
			var btn_lbl := I18n.t(String(choice.get("labelKey", "")), {
				"stake": SmaFormat.money(stake),
			})
			var primary := cid in ["light", "drop", "rally", "hedge"]
			var btn := button(btn_lbl, func():
				var res: Dictionary = game_ref.resolve_market_event(cid)
				if bool(res.get("ok", false)):
					if on_resolved.is_valid():
						on_resolved.call()
					if catalyst and cid in ["long", "short"]:
						_open_catalyst_research(game_ref, ticker, false, cid), primary)
			actions.add_child(btn)
		box.add_child(actions)
	elif catalyst:
		box.add_child(label(I18n.t("events.catalystIntent"), 12, SmaUiTheme.INFO))
		var explanation := muted(I18n.t("events.%s.explain" % kind), 11)
		explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(explanation)
	else:
		var res: Dictionary = evt.get("resolution", {})
		var delta := float(res.get("cashDelta", 0.0))
		var tone := String(res.get("tone", "neutral"))
		var tone_col := SmaUiTheme.POSITIVE if tone == "win" else (
			SmaUiTheme.NEGATIVE if tone == "loss" else SmaUiTheme.ACCENT)
		var metric_raw := String(res.get("metricText", ""))
		var metric_disp := I18n.t(metric_raw) if I18n.has_key(metric_raw) else metric_raw
		var verdict_line := label("%s · %s · %s (+%d XP)" % [
			I18n.t(String(res.get("verdictKey", "events.verdict.neutral"))),
			metric_disp,
			SmaFormat.signed_money(delta),
			int(res.get("xp", 0)),
		], 13, tone_col)
		verdict_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(verdict_line)
		var exp_lbl := muted(I18n.t(String(res.get("explainKey", ""))), 11)
		exp_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(exp_lbl)
	return card


## Formats pure perk source entries from SmaOffice.perk_sources() into concise
## localized attribution text (prefixing prestige expansions with ★).
static func format_perk_sources(entries: Array) -> String:
	var parts: PackedStringArray = []
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var prefix := "★ " if bool(entry.get("prestige", false)) else ""
		parts.append("%s%s %s" % [
			prefix,
			I18n.t(String(entry.get("key", ""))),
			String(entry.get("val", "")),
		])
	return " · ".join(parts)


## Builds the interactive Post-Fund Executive Boardroom Event card shared by
## the Fund Hall and Dashboard once a formal fund is live.
static func build_fund_event_card(game_ref: Variant, on_resolved: Callable, mobile: bool = false) -> Control:
	if game_ref == null or not game_ref.started:
		return null
	var evt: Dictionary = game_ref.active_fund_event()
	if evt.is_empty():
		return null
	var eid := String(evt.get("id", ""))
	var tone := String(evt.get("tone", "milestone"))
	var border_col := SmaUiTheme.GOLD
	if tone == "crisis":
		border_col = SmaUiTheme.NEGATIVE
	elif tone == "bull":
		border_col = SmaUiTheme.POSITIVE
	elif tone == "wave":
		border_col = SmaUiTheme.INFO

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, border_col, 12, false))
	var box := vbox(7)
	card.add_child(box)
	_event_speaker(box, "wang" if eid in ["lp_roadshow","anchor_coinvest"] else "lin_lan", border_col)

	var head: BoxContainer = vbox(3) if mobile else hbox(8)
	var kicker_badge := badge(I18n.t("fund.boardroom.kicker"), SmaUiTheme.PANEL, border_col)
	kicker_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(kicker_badge)
	var ttl := label(I18n.t("fund.boardroom.%s.title" % eid), 15, SmaUiTheme.TEXT)
	ttl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ttl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ttl)
	var days_left := maxi(1, int(evt.get("expiresDay", 0)) - int(game_ref.get_day()) + 1)
	var win_lbl := label(I18n.t("fund.boardroom.window", {"days": days_left}), 11, SmaUiTheme.WARNING)
	win_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(win_lbl)
	box.add_child(head)

	var body_lbl := muted(I18n.t("fund.boardroom.%s.body" % eid), 12)
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(body_lbl)

	var synergy_id := String(evt.get("synergyItem", ""))
	if synergy_id != "":
		var owned := SmaOffice.is_owned(game_ref.office, synergy_id)
		var item_name := I18n.t("office.item.%s.title" % synergy_id)
		var syn_key := "fund.boardroom.synergyActive" if owned else "fund.boardroom.synergyHint"
		var syn_lbl := label(I18n.t(syn_key, {"item": item_name}), 10,
			SmaUiTheme.GOLD if owned else SmaUiTheme.MUTED)
		syn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(syn_lbl)

	var company_cash := float(game_ref.fund.get("companyCash", 0.0))
	var grid := GridContainer.new()
	grid.columns = 1 if mobile else 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var choices: Array = evt.get("choices", [])
	for idx in choices.size():
		var choice: Dictionary = choices[idx]
		var cid := String(choice.get("id", ""))
		var cost := float(game_ref.fund_event_cost(eid, cid))
		var affordable := cost <= 0.0 or company_cash + 0.001 >= cost
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL, SmaUiTheme.BORDER, 8, false))
		var cb := vbox(4)
		cell.add_child(cb)
		var cost_txt := I18n.t("fund.boardroom.costFree") if cost <= 0.0 else I18n.t(
			"fund.boardroom.costCompany", {"amount": SmaFormat.money(cost)})
		var btn_txt := I18n.t("fund.boardroom.%s.%s.label" % [eid, cid])
		var btn := button(btn_txt, func():
			var res: Dictionary = game_ref.resolve_fund_event(cid)
			if bool(res.get("ok", false)) and on_resolved.is_valid():
				on_resolved.call(), idx == 0)
		btn.name = "BoardroomChoice_%s_%s" % [eid, cid]
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.disabled = not affordable or game_ref.is_story_paused() or game_ref.is_fast_forwarding()
		cb.add_child(btn)
		var hint_lbl := muted(I18n.t("fund.boardroom.%s.%s.hint" % [eid, cid]) + " · " + cost_txt, 10)
		hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if not affordable:
			hint_lbl.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)
		cb.add_child(hint_lbl)
		grid.add_child(cell)
	box.add_child(grid)
	return card


## Renders a high-drama post-fund Hedge Special Situation card (rival short raid,
## cross-sector M&A arbitrage, factor unwind, activist proxy battle).
static func build_hedge_special_card(game_ref: Node, on_resolved: Callable,
		mobile: bool = false) -> Control:
	if game_ref == null or not game_ref.has_method("active_hedge_special"):
		return null
	var evt: Dictionary = game_ref.active_hedge_special()
	if evt.is_empty():
		return null
	var eid := String(evt.get("id", ""))
	var ticker := String(evt.get("ticker", "APLA"))
	var tone := String(evt.get("tone", "wave"))
	var border := SmaUiTheme.NEGATIVE if tone == "crisis" else (
		SmaUiTheme.POSITIVE if tone == "bull" else (
		SmaUiTheme.GOLD if tone == "milestone" else SmaUiTheme.ACCENT))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, border, 12, false))
	var box := vbox(7)
	card.add_child(box)

	var head: BoxContainer = vbox(2) if mobile else hbox(8)
	var badge := label("! " + I18n.t("hedge.special.badge"), 10, border)
	head.add_child(badge)
	var ttl := label(I18n.t("hedge.special.%s.title" % eid, {"ticker": ticker}), 15, SmaUiTheme.TEXT)
	ttl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ttl)
	var left_lbl := label(I18n.t("fund.boardroom.windowBadge", {
		"days": int(evt.get("daysLeft", 1)),
	}), 10, SmaUiTheme.GOLD)
	head.add_child(left_lbl)
	box.add_child(head)

	var body_lbl := muted(I18n.t("hedge.special.%s.body" % eid, {"ticker": ticker}), 11)
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(body_lbl)

	var syn_item := String(evt.get("synergyItem", ""))
	if syn_item != "":
		var has_syn := bool(evt.get("hasSynergy", false))
		var syn_lbl := label(I18n.t(
			"hedge.special.synergyActive" if has_syn else "hedge.special.synergyLocked", {
				"item": I18n.t("office.item.%s.title" % syn_item),
			}), 10, SmaUiTheme.GOLD if has_syn else SmaUiTheme.DIM)
		syn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(syn_lbl)

	var company_cash := float(game_ref.fund.get("companyCash", 0.0))
	var grid := GridContainer.new()
	grid.columns = 1 if mobile else 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var choices: Array = evt.get("choices", [])
	for idx in choices.size():
		var ch: Dictionary = choices[idx]
		var cid := String(ch.get("id", ""))
		var cost := float(game_ref.hedge_special_cost(eid, cid))
		var affordable := cost <= 0.0 or company_cash + 0.001 >= cost
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL, SmaUiTheme.BORDER, 8, false))
		var cb := vbox(4)
		cell.add_child(cb)
		var cost_txt := I18n.t("fund.boardroom.costFree") if cost <= 0.0 else I18n.t(
			"fund.boardroom.costCompany", {"amount": SmaFormat.money(cost)})
		var btn := button(I18n.t("hedge.special.%s.%s.label" % [eid, cid]), func():
			var res: Dictionary = game_ref.resolve_hedge_special(cid)
			if bool(res.get("ok", false)) and on_resolved.is_valid():
				on_resolved.call(), idx == 0)
		btn.name = "HedgeSpecialChoice_%s_%s" % [eid, cid]
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.disabled = not affordable or game_ref.is_story_paused() or game_ref.is_fast_forwarding()
		cb.add_child(btn)
		var hint_lbl := muted(I18n.t("hedge.special.%s.%s.hint" % [eid, cid]) + " · " + cost_txt, 10)
		hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if not affordable:
			hint_lbl.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)
		cb.add_child(hint_lbl)
		grid.add_child(cell)
	box.add_child(grid)
	return card


## Renders a snappy 2-choice random trading floor visitor encounter card.
static func build_visitor_card(game_ref: Node, on_resolved: Callable,
		mobile: bool = false) -> Control:
	if game_ref == null or not game_ref.has_method("active_floor_visitor"):
		return null
	var vis: Dictionary = game_ref.active_floor_visitor()
	if vis.is_empty():
		return null
	var vid := String(vis.get("id", ""))
	var tk := String(vis.get("ticker", "APLA"))
	var accent := Color(String(vis.get("colorHex", "#38bdf8")))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, accent, 11, false))
	var box := vbox(6)
	card.add_child(box)

	var top := hbox(10)
	var ava := TextureRect.new()
	ava.texture = SmaPixelArt.visitor_avatar(vid, String(vis.get("colorHex", "#38bdf8")),
		String(vis.get("hairHex", "#1e293b")), bool(vis.get("female", false)), 3)
	ava.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ava.custom_minimum_size = Vector2(44, 44)
	ava.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(ava)

	var meta := vbox(2)
	meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var kicker := label("★ " + I18n.t("visitor.badge") + " · " + I18n.t("visitor.daysLeft", {
		"days": int(vis.get("daysLeft", 1)),
	}), 10, accent)
	kicker.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta.add_child(kicker)
	var name_lbl := label(I18n.t("visitor.%s.name" % vid), 14, SmaUiTheme.GOLD)
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta.add_child(name_lbl)
	var role_lbl := caption(I18n.t("visitor.%s.role" % vid))
	role_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta.add_child(role_lbl)
	top.add_child(meta)
	box.add_child(top)

	var pitch := muted(I18n.t("visitor.%s.pitch" % vid, {"ticker": tk}), 11)
	pitch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(pitch)

	var wallet_cash := float(game_ref.wallet.get("cash", 0.0))
	var grid := GridContainer.new()
	grid.columns = 1 if mobile else 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var choices: Array = vis.get("choices", [])
	for idx in choices.size():
		var ch: Dictionary = choices[idx]
		var cid := String(ch.get("id", ""))
		var wcost := float(ch.get("walletCost", 0.0))
		var ok_cash := wcost <= 0.0 or wallet_cash + 0.001 >= wcost
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL, SmaUiTheme.BORDER, 8, false))
		var cb := vbox(3)
		cell.add_child(cb)
		var btn := button(I18n.t("visitor.%s.%s.label" % [vid, cid], {"ticker": tk}), func():
			var res: Dictionary = game_ref.resolve_floor_visitor(cid)
			if bool(res.get("ok", false)) and on_resolved.is_valid():
				on_resolved.call(), idx == 0)
		btn.name = "VisitorChoice_%s_%s" % [vid, cid]
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.disabled = not ok_cash or game_ref.is_story_paused() or game_ref.is_fast_forwarding()
		cb.add_child(btn)
		var cost_str := I18n.t("visitor.costFree") if wcost <= 0.0 else I18n.t(
			"visitor.costWallet", {"amount": SmaFormat.money(wcost)})
		var h_lbl := muted(I18n.t("visitor.%s.%s.hint" % [vid, cid], {"ticker": tk}) + " · " + cost_str, 10)
		h_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if not ok_cash:
			h_lbl.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)
		cb.add_child(h_lbl)
		grid.add_child(cell)
	box.add_child(grid)
	return card


## Renders the interactive office tabby cat ("橘宝 / Mochi") card.
static func build_desk_pet_card(game_ref: Node, on_changed: Callable,
		mobile: bool = false) -> Control:
	if game_ref == null or not game_ref.has_method("desk_pet_summary"):
		return null
	var p: Dictionary = game_ref.desk_pet_summary()
	var mood := int(p.get("mood", 64))
	var tier := String(p.get("tier", "happy"))
	var card := PanelContainer.new()
	card.name = "DeskPetCard"
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.GOLD, 10, false))
	var box := vbox(6)
	card.add_child(box)

	var top := hbox(10)
	var ava := TextureRect.new()
	ava.texture = SmaPixelArt.desk_cat_avatar(tier, 3)
	ava.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ava.custom_minimum_size = Vector2(44, 44)
	ava.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(ava)

	var info := vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ttl := label("♥ " + I18n.t("visitor.pet.title"), 13, SmaUiTheme.GOLD)
	ttl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(ttl)
	var sub := muted(I18n.t("visitor.pet.status", {
		"mood": mood,
		"tier": I18n.t("visitor.pet.tier." + tier),
		"pets": int(p.get("petCount", 0)),
	}), 10)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(sub)
	var bar := ProgressBar.new()
	bar.max_value = 100.0
	bar.value = float(mood)
	bar.show_percentage = false
	bar.custom_minimum_size.y = 7
	info.add_child(bar)
	top.add_child(info)
	box.add_child(top)

	var row: Container = vbox(4) if mobile else flow(8)
	var can_pet := bool(p.get("canPet", false))
	var pet_btn := button(I18n.t("visitor.pet.petBtn" if can_pet else "visitor.pet.petDone"), func():
		var res: Dictionary = game_ref.pet_desk_cat()
		if bool(res.get("ok", false)) and on_changed.is_valid():
			on_changed.call(), can_pet)
	pet_btn.name = "PetCatBtn"
	pet_btn.disabled = not can_pet
	row.add_child(pet_btn)

	var can_treat := bool(p.get("canTreat", false))
	var tcost := float(p.get("treatCost", 30.0))
	var has_cash := float(game_ref.wallet.get("cash", 0.0)) + 0.001 >= tcost
	var treat_btn := button(I18n.t("visitor.pet.treatBtn" if can_treat else "visitor.pet.treatDone", {
		"amount": SmaFormat.money(tcost),
	}), func():
		var res: Dictionary = game_ref.treat_desk_cat()
		if bool(res.get("ok", false)) and on_changed.is_valid():
			on_changed.call())
	treat_btn.name = "TreatCatBtn"
	treat_btn.disabled = not can_treat or not has_cash
	row.add_child(treat_btn)
	box.add_child(row)
	return card


## Renders the multi-stage IPO Bookbuilding, Roadshow & Lockup Allocation Desk card.
static func build_ipo_desk_card(game_ref: Node, on_changed: Callable,
		mobile: bool = false) -> Control:
	if game_ref == null or not game_ref.has_method("active_ipo_offering"):
		return null
	var ipo: Dictionary = game_ref.active_ipo_offering(true)
	if ipo.is_empty():
		return null
	var sym := String(ipo["symbol"])
	var phase := String(ipo["phase"])
	var wbias := String(ipo.get("waveBias", "neutral"))
	var accent := SmaUiTheme.GOLD if phase == "bookbuild" else (
		SmaUiTheme.POSITIVE if float(ipo.get("debutPopPct", 0.0)) >= 0.0 else SmaUiTheme.NEGATIVE)
	var card := PanelContainer.new()
	card.name = "IpoBookbuildCard"
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, accent, 12, false))
	var box := vbox(7)
	card.add_child(box)
	_event_speaker(box, "zhou_heng", accent)

	var head: BoxContainer = vbox(2) if mobile else hbox(8)
	var badge_lbl := label("★ " + I18n.t("ipo.badge." + phase), 10, accent)
	head.add_child(badge_lbl)
	var ttl := label("%s · %s" % [sym, I18n.t("ipo.issuer.%s.name" % sym)], 15, SmaUiTheme.TEXT)
	ttl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ttl)
	var status_txt := I18n.t("ipo.daysToDebut", {"days": int(ipo["daysToDebut"])}) if phase == "bookbuild" \
		else (I18n.t("ipo.lockupLeft", {"days": int(ipo["lockupDaysLeft"])}) if int(ipo["lockupDaysLeft"]) > 0 \
			else I18n.t("ipo.readyExit", {"days": int(ipo["autoExitDaysLeft"])}))
	var st_lbl := label(status_txt, 10, SmaUiTheme.GOLD)
	if mobile:
		st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(st_lbl)
	box.add_child(head)

	var pitch := muted(I18n.t("ipo.issuer.%s.desc" % sym), 11)
	pitch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(pitch)

	var kpi := GridContainer.new()
	kpi.columns = 2 if mobile else 4
	kpi.add_theme_constant_override("h_separation", 8)
	kpi.add_theme_constant_override("v_separation", 5)
	kpi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var kpi_specs := [
		[I18n.t("ipo.kpi.offerPrice"), SmaFormat.money(float(ipo["offerPrice"])), SmaUiTheme.TEXT],
		[I18n.t("ipo.kpi.revGrowth"), SmaFormat.pct(float(ipo["revGrowth"]), 0), SmaUiTheme.POSITIVE],
		[I18n.t("ipo.kpi.marginPs"), "%s / %.1fx" % [SmaFormat.pct(float(ipo["netMargin"]), 0), float(ipo["psMultiple"])],
			SmaUiTheme.POSITIVE if float(ipo["netMargin"]) >= 0.0 else SmaUiTheme.WARNING],
		[I18n.t("ipo.kpi.oversub"), "%.1fx · %s" % [float(ipo["oversub"]), I18n.t("ipo.wave." + wbias)],
			SmaUiTheme.POSITIVE if wbias == "hot" else (SmaUiTheme.NEGATIVE if wbias == "cold" else SmaUiTheme.INFO)],
	]
	for ks in kpi_specs:
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL, SmaUiTheme.BORDER, 7, false))
		var cb := vbox(1)
		cell.add_child(cb)
		var kl := caption(String(ks[0]))
		kl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.add_child(kl)
		var vl := label(String(ks[1]), 12, ks[2])
		vl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.add_child(vl)
		kpi.add_child(cell)
	box.add_child(kpi)

	var blocked: bool = game_ref.is_story_paused() or game_ref.is_fast_forwarding() or game_ref.is_career_suspended()
	if phase == "bookbuild":
		var sector_market: Dictionary = ipo.get("sectorMarket", {})
		if not sector_market.is_empty():
			var pe: Variant = sector_market.get("medianPe")
			var five_days: Variant = sector_market.get("fiveDayPct")
			var market_line := muted(I18n.t("ipo.sectorMarket", {
				"sector": sector_label(String(ipo["sector"])),
				"pe": "—" if pe == null else SmaFormat.num(float(pe), 1),
				"today": SmaFormat.pct(float(sector_market["dayPct"]), 1),
				"fiveDays": "—" if five_days == null else SmaFormat.pct(float(five_days), 1),
			}), 11)
			market_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(market_line)
		if bool(ipo.get("roadshowDone", false)):
			var sig := String(ipo.get("demandSignal", "mixed"))
			var scol := SmaUiTheme.POSITIVE if sig == "strong" else (SmaUiTheme.NEGATIVE if sig == "weak" else SmaUiTheme.GOLD)
			var slbl := label("◆ " + I18n.t("ipo.roadshowReveal", {"signal": I18n.t("ipo.signal." + sig)}), 11, scol)
			slbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(slbl)
		else:
			var rrow: Container = vbox(4) if mobile else flow(8)
			var rbtn := button(I18n.t("ipo.roadshowBtn"), func():
				var res: Dictionary = game_ref.inspect_ipo_roadshow()
				if bool(res.get("ok", false)) and on_changed.is_valid():
					on_changed.call())
			rbtn.name = "IpoRoadshowBtn"
			rbtn.disabled = blocked
			if mobile:
				rbtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			set_small_font(rbtn, 10)
			rrow.add_child(rbtn)
			box.add_child(rrow)

		var sub_tier := String(ipo.get("tier", ""))
		if sub_tier != "":
			var conf := label("◆ " + I18n.t("ipo.subscribedBanner", {
				"tier": I18n.t("ipo.tier.%s.title" % sub_tier),
				"amount": SmaFormat.money(float(ipo["deposit"])),
				"days": int(ipo["daysToDebut"]),
			}), 11, SmaUiTheme.ACCENT)
			conf.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(conf)
		else:
			var wcash := float(game_ref.wallet.get("cash", 0.0))
			var rank: int = game_ref.get_career_rank()
			var grid := GridContainer.new()
			grid.columns = 1 if mobile else 3
			grid.add_theme_constant_override("h_separation", 8)
			grid.add_theme_constant_override("v_separation", 6)
			grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for tdef in SmaIpoDesk.TIERS:
				var tid := String(tdef["id"])
				var dep := float(tdef["deposit"])
				var unlocked := bool(ipo["canCornerstone"]) if tid == "cornerstone" else (rank >= int(tdef["minRank"]))
				var afford := wcash + 0.001 >= dep
				var tcell := PanelContainer.new()
				tcell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				tcell.add_theme_stylebox_override("panel",
					SmaUiTheme.panel_style(SmaUiTheme.PANEL, SmaUiTheme.GOLD if tid == "cornerstone" else SmaUiTheme.BORDER, 8, false))
				var tcb := vbox(3)
				tcell.add_child(tcb)
				var sbtn := button(I18n.t("ipo.tier.%s.title" % tid) + " · " + SmaFormat.money(dep), func():
					var res: Dictionary = game_ref.subscribe_ipo(tid)
					if bool(res.get("ok", false)) and on_changed.is_valid():
						on_changed.call(), tid == "syndicate" and unlocked and afford)
				sbtn.name = "IpoSub_" + tid
				sbtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				sbtn.disabled = blocked or not unlocked or not afford
				tcb.add_child(sbtn)
				var thint := muted(I18n.t("ipo.tier.%s.hint" % tid), 10)
				thint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				if not unlocked or not afford:
					thint.add_theme_color_override("font_color", SmaUiTheme.DIM if not unlocked else SmaUiTheme.NEGATIVE)
				tcb.add_child(thint)
				grid.add_child(tcell)
			box.add_child(grid)
	else:
		var unreal := float(ipo["unrealizedPnl"])
		var pos_lbl := label(I18n.t("ipo.holdingLine", {
			"tier": I18n.t("ipo.tier.%s.title" % String(ipo["tier"])),
			"ratio": int(ipo["allocRatioPct"]),
			"shares": int(ipo["shares"]),
			"entry": SmaFormat.money(float(ipo["entryPrice"])),
			"last": SmaFormat.money(float(ipo["currentPrice"])),
			"pop": SmaFormat.pct(float(ipo["debutPopPct"]), 1),
			"pnl": SmaFormat.signed_money(unreal),
		}), 11, value_color(unreal))
		pos_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(pos_lbl)
		var can_exit := bool(ipo.get("canExit", false))
		var erow: Container = vbox(4) if mobile else flow(8)
		var ebtn := button(I18n.t("ipo.exitBtn" if can_exit else "ipo.lockedBtn", {
			"proceeds": SmaFormat.money(float(ipo["shares"]) * float(ipo["currentPrice"])),
			"days": int(ipo["lockupDaysLeft"]),
		}), func():
			var res: Dictionary = game_ref.exit_ipo_position()
			if bool(res.get("ok", false)) and on_changed.is_valid():
				on_changed.call(), can_exit)
		ebtn.name = "IpoExitBtn"
		ebtn.disabled = blocked or not can_exit
		if mobile:
			ebtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		erow.add_child(ebtn)
		box.add_child(erow)
	return card


## Renders an Intraday Trading Halt & Reopen Call-Auction mini-event card.
static func build_halt_auction_card(game_ref: Node, on_resolved: Callable,
		mobile: bool = false) -> Control:
	if game_ref == null or not game_ref.has_method("active_halt_auction"):
		return null
	var halt: Dictionary = game_ref.active_halt_auction()
	if halt.is_empty():
		return null
	var hid := String(halt["id"])
	var tk := String(halt["ticker"])
	var imb := int(halt["imbalancePct"])
	var border := SmaUiTheme.NEGATIVE if imb < 0 else SmaUiTheme.GOLD
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, border, 11, false))
	var box := vbox(6)
	card.add_child(box)
	_event_speaker(box, "su_he", border)

	var head: BoxContainer = vbox(2) if mobile else hbox(8)
	head.add_child(label("! " + I18n.t("micro.halt.badge"), 10, border))
	var ttl := label(I18n.t("micro.halt.%s.title" % hid, {"ticker": tk}), 14, SmaUiTheme.TEXT)
	ttl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ttl)
	var dleft := label(I18n.t("micro.halt.daysLeft", {"days": int(halt["daysLeft"])}), 10, SmaUiTheme.GOLD)
	if mobile:
		dleft.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(dleft)
	box.add_child(head)

	var body_lbl := muted(I18n.t("micro.halt.%s.body" % hid, {
		"ticker": tk, "price": SmaFormat.money(float(halt["refPrice"])),
	}), 11)
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(body_lbl)

	var imb_lbl := label(I18n.t("micro.halt.imbalance", {
		"price": SmaFormat.money(float(halt["refPrice"])),
		"imb": "%+d%%" % imb,
		"side": I18n.t("micro.halt.sideBuy" if imb >= 0 else "micro.halt.sideSell"),
	}), 11, SmaUiTheme.POSITIVE if imb >= 0 else SmaUiTheme.NEGATIVE)
	imb_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(imb_lbl)

	var wcash := float(game_ref.wallet.get("cash", 0.0))
	var blocked: bool = game_ref.is_story_paused() or game_ref.is_fast_forwarding()
	var grid := GridContainer.new()
	grid.columns = 1 if mobile else 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for ch in halt["choices"]:
		var cid := String(ch["id"])
		var stk := float(ch["stake"])
		var ok_c := stk <= 0.0 or wcash + 0.001 >= stk
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL, SmaUiTheme.BORDER, 7, false))
		var cb := vbox(3)
		cell.add_child(cb)
		var btxt := I18n.t("micro.halt.choice.%s.label" % cid)
		if stk > 0.0:
			btxt += " (%s)" % SmaFormat.money(stk)
		var btn := button(btxt, func():
			var res: Dictionary = game_ref.resolve_halt_auction(cid)
			if bool(res.get("ok", false)) and on_resolved.is_valid():
				on_resolved.call(), cid == "bid_limit" and ok_c)
		btn.name = "HaltChoice_" + cid
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.disabled = blocked or not ok_c
		cb.add_child(btn)
		var hlbl := muted(I18n.t("micro.halt.choice.%s.hint" % cid), 10)
		hlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if not ok_c:
			hlbl.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)
		cb.add_child(hlbl)
		grid.add_child(cell)
	box.add_child(grid)
	return card


## Renders the interactive 2-stage Live Earnings Call Q&A desk card.
static func build_earnings_qa_card(game_ref: Node, on_changed: Callable,
		mobile: bool = false) -> Control:
	if game_ref == null or not game_ref.has_method("active_earnings_qa"):
		return null
	var qa: Dictionary = game_ref.active_earnings_qa()
	var stats: Dictionary = game_ref.earnings_qa_stats()
	var card := PanelContainer.new()
	card.name = "EarningsQaCard"
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT,
			SmaUiTheme.ACCENT if not qa.is_empty() else SmaUiTheme.BORDER, 11, false))
	var box := vbox(6)
	card.add_child(box)
	_event_speaker(box, "chen_xi", SmaUiTheme.ACCENT)

	var head: BoxContainer = vbox(2) if mobile else hbox(8)
	var ttl := label("◆ " + I18n.t("micro.qa.deskTitle"), 14, SmaUiTheme.ACCENT)
	ttl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ttl)
	var st_lbl := caption(I18n.t("micro.qa.mastery", {
		"solved": int(stats.get("solved", 0)),
		"total": int(stats.get("total", 6)),
		"hits": int(stats.get("hits", 0)),
	}))
	if mobile:
		st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(st_lbl)
	box.add_child(head)

	if qa.is_empty():
		var idle := muted(I18n.t("micro.qa.idle"), 11)
		idle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(idle)
		return card

	var qid := String(qa["id"])
	var tk := String(qa["ticker"])
	var report: Dictionary = qa.get("report", {})
	var live := not report.is_empty()
	var brief := label(I18n.t("micro.qa.reportBrief" if live else "micro.qa.practiceBrief", {
		"ticker": tk, "eps": SmaFormat.pct(float(qa["epsSurprise"]), 1),
		"revenue": SmaFormat.pct(float(qa["revSurprise"]), 1),
		"period": String(report.get("periodLabel", "")),
		"title": "" if live else I18n.t("micro.qa.%s.title" % qid),
	}), 12, SmaUiTheme.GOLD)
	brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(brief)

	var intro := muted(I18n.t("micro.qa.reportIntro" if live else "micro.qa.%s.intro" % qid), 11)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(intro)

	var asked := String(qa.get("askedQuestion", ""))
	var blocked: bool = game_ref.is_story_paused() or game_ref.is_fast_forwarding()
	if asked == "":
		var step1 := label(I18n.t("micro.qa.step1Label"), 11, SmaUiTheme.INFO)
		step1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(step1)
		var qgrid := GridContainer.new()
		qgrid.columns = 1 if mobile else 3
		qgrid.add_theme_constant_override("h_separation", 8)
		qgrid.add_theme_constant_override("v_separation", 5)
		qgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for qkey_raw in qa["questions"]:
			var qkey := String(qkey_raw)
			var question_key := "micro.qa.report.%s" % qkey if live else "micro.qa.%s.%s" % [qid, qkey]
			var qbtn := button(I18n.t(question_key), func():
				var res: Dictionary = game_ref.ask_earnings_qa(qkey)
				if bool(res.get("ok", false)) and on_changed.is_valid():
					on_changed.call())
			qbtn.name = "QaAsk_" + qkey
			qbtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			qbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			qbtn.disabled = blocked
			qgrid.add_child(qbtn)
		box.add_child(qgrid)
	else:
		var sharp := bool(qa.get("gotSharpClue", false))
		var resp_box := PanelContainer.new()
		resp_box.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL, SmaUiTheme.POSITIVE if sharp else SmaUiTheme.DIM, 8, false))
		var rb := vbox(2)
		resp_box.add_child(rb)
		var tag := label(I18n.t("micro.qa.sharpTag" if sharp else "micro.qa.genericTag"), 10,
			SmaUiTheme.POSITIVE if sharp else SmaUiTheme.MUTED)
		tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rb.add_child(tag)
		var reply_text := ""
		if live:
			reply_text = I18n.t("micro.qa.report.reply.%s" % asked, {
				"margin": SmaFormat.num(float(report["gmDeltaBps"]), 0),
				"guidance": I18n.t("news.guidance.%s" % report["guidance"]),
				"capex": SmaFormat.pct(float(report["capexYoYPct"]), 1),
				"runup": SmaFormat.pct(float(report["preRunupPct"]), 1),
			})
			if sharp:
				reply_text += "\n" + I18n.t("earnings.reasonShort.%s" % report["reactionReason"])
		else:
			reply_text = I18n.t("micro.qa.%s.%s" % [qid, "sharpTell" if sharp else "genericTell"])
		var reply := label(reply_text, 11, SmaUiTheme.TEXT)
		reply.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rb.add_child(reply)
		box.add_child(resp_box)

		var step2 := label(I18n.t("micro.qa.step2Label"), 11, SmaUiTheme.GOLD)
		step2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(step2)
		var cgrid := GridContainer.new()
		cgrid.columns = 1 if mobile else 3
		cgrid.add_theme_constant_override("h_separation", 8)
		cgrid.add_theme_constant_override("v_separation", 5)
		cgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for cid in ["rally", "drop", "hedge"]:
			var cbtn := button(I18n.t("micro.qa.call." + cid), func():
				var res: Dictionary = game_ref.answer_earnings_qa(cid)
				if bool(res.get("ok", false)) and on_changed.is_valid():
					on_changed.call(), false)
			cbtn.name = "QaCall_" + cid
			cbtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cbtn.disabled = blocked
			cgrid.add_child(cbtn)
		box.add_child(cgrid)
	return card


static func _open_catalyst_research(game_ref: Node, ticker: String, financials: bool,
		direction: String = "") -> void:
	var main := game_ref.get_tree().get_first_node_in_group("main")
	if main == null:
		return
	if financials:
		var dialog := SmaFinancialsDialog.new()
		main.add_child(dialog)
		dialog.setup(game_ref, ticker)
	else:
		main.open_ticker(ticker)
		if not direction.is_empty() and main._current_screen == "trade":
			var trade_screen = main._screens["trade"]
			trade_screen._on_side("short" if direction == "short" else "buy")
			trade_screen._select_mobile_tab("order")


## UI sounds are optional: the autoload is absent in headless logic tests, so
## every helper fails quietly instead of requiring a running audio server.
static func _play_click() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var audio := tree.root.get_node_or_null("Sfx")
	if audio != null and audio.has_method("play_click"):
		audio.play_click()


## Apply control sizing after a compact page renders, including rebuilt rows.
static func mobile_page(root: Control, enabled: bool) -> void:
	set_touch_targets(root, enabled)
	set_mobile_wrap(root, enabled)
	for picker: OptionButton in root.find_children("*", "OptionButton", true, false):
		if enabled and not picker.has_meta("wide_options"):
			picker.set_meta("wide_options", Vector2i(int(picker.clip_text), int(picker.fit_to_longest_item)))
			picker.clip_text = true
			picker.fit_to_longest_item = false
		elif not enabled and picker.has_meta("wide_options"):
			var options: Vector2i = picker.get_meta("wide_options")
			picker.clip_text = bool(options.x)
			picker.fit_to_longest_item = bool(options.y)
			picker.remove_meta("wide_options")
	for chart: Control in root.find_children("*", "Control", true, false):
		if not (chart is SmaLineChart or chart is SmaCandleChart or chart is SmaFinancialChart 				or chart is SmaSparkline or chart is SmaRadarChart):
			continue
		if enabled and chart.custom_minimum_size.x > 240.0:
			chart.set_meta("wide_plot_width", chart.custom_minimum_size.x)
			chart.custom_minimum_size.x = 240.0
		elif not enabled and chart.has_meta("wide_plot_width"):
			chart.custom_minimum_size.x = float(chart.get_meta("wide_plot_width"))
			chart.remove_meta("wide_plot_width")


static func adaptive_row(mobile: bool, gap: int = 8) -> Container:
	if mobile:
		return flow(gap)
	return hbox(gap)


static func adaptive_stack(mobile: bool, gap: int = 8) -> BoxContainer:
	if mobile:
		return vbox(gap)
	return hbox(gap)


## Center a modal when it fits and keep its controls reachable on short displays.
static func scroll_center(root: Control, margin: int = 12) -> CenterContainer:
	var scroll_view := scroll()
	scroll_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll_view.offset_left = margin
	scroll_view.offset_top = margin
	scroll_view.offset_right = -margin
	scroll_view.offset_bottom = -margin
	scroll_view.follow_focus = true
	root.add_child(scroll_view)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_view.add_child(center)
	return center


static func draw_chart_tip(canvas: Control, lines: Array[String], anchor: Vector2) -> void:
	var font := SmaUiTheme.pixel_font_10()
	var width := 0.0
	for line in lines:
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x)
	width = minf(width + 16.0, canvas.size.x - 12.0)
	var height := 12.0 + lines.size() * 15.0
	var x := anchor.x + 10.0 if anchor.x < canvas.size.x * 0.5 else anchor.x - width - 10.0
	var y := 7.0 if anchor.y >= canvas.size.y * 0.5 else canvas.size.y - height - 24.0
	var rect := Rect2(clampf(x, 6.0, maxf(6.0, canvas.size.x - width - 6.0)), y, width, height)
	var light := SmaUiTheme.mode == "light"
	var ink := Color("#302012") if light else Color("#e2efff")
	canvas.draw_rect(rect, Color("#fff5df") if light else Color("#081629"))
	canvas.draw_rect(rect, Color("#80613c") if light else Color("#80b6d7"), false)
	for index in lines.size():
		canvas.draw_string(font, rect.position + Vector2(8, 17 + index * 15), lines[index],
			HORIZONTAL_ALIGNMENT_LEFT, width - 14.0, 10, ink)


static func cast_portrait(id: String, mood: String, width := 48) -> TextureRect:
	var face := TextureRect.new()
	face.name = "Portrait_" + id
	face.texture = load("res://assets/portraits/pixel/%s.png" % id)
	face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.custom_minimum_size = Vector2(width, roundi(width * 4.0 / 3))
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	face.clip_contents = true
	var animator := SmaPortraitAnimator.new()
	face.add_child(animator)
	animator.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	animator.configure(id, face.texture, mood)
	return face


static func _event_speaker(box: Control, id: String, accent: Color) -> void:
	var row := hbox(8)
	box.add_child(row)
	var stripe := ColorRect.new()
	stripe.color = accent
	stripe.custom_minimum_size.x = 4
	row.add_child(stripe)
	row.add_child(cast_portrait(id, "crisis" if accent == SmaUiTheme.NEGATIVE else "focus", 40))
	row.add_child(wrapped(I18n.t("story.char."+id+".name")+"  /  "+I18n.t("cast."+id),13))


static func coach_strip(who: String, tone: String, line: String, width := 40) -> HBoxContainer:
	var row := hbox(9)
	row.add_child(cast_portrait(who, tone, width))
	var copy := vbox(2)
	row.add_child(copy)
	copy.add_child(label(I18n.t("story.char.%s.name" % who), 12, SmaUiTheme.speaker_color(SmaUiTheme.ACCENT)))
	copy.add_child(wrapped(line, 12))
	return row


static func award_seal(text: String, ink: Color, id: String) -> Label:
	var seal := wrapped(text, 15, SmaUiTheme.speaker_color(ink))
	seal.name = id
	seal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seal.add_theme_stylebox_override("normal", SmaUiTheme.panel_style(SmaUiTheme.PANEL, ink, 6, false))
	return seal


static func pressure_bar(value: float, ink: Color, track: Color, pulse := false) -> Control:
	var bar := ColorRect.new()
	bar.color = track
	bar.custom_minimum_size.y = 8
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fill := ColorRect.new()
	fill.color = ink
	bar.add_child(fill)
	fill.anchor_right = clampf(value,0,1)
	fill.anchor_bottom = 1.0
	if pulse:
		bar.draw.connect(func(): bar.draw_rect(Rect2(Vector2.ZERO,bar.size).grow(1), SmaUiTheme.GOLD,false,1))
		fill.tree_entered.connect(func():
			var tween := fill.create_tween().set_loops()
			tween.tween_property(fill,"modulate:a",0.72,0.6)
			tween.tween_property(fill,"modulate:a",1.0,0.6))
	return bar


static func duel_header(live: Dictionary, compact := false) -> Control:
	var rival := {"id":"gu_yan","returnPct":0.0}
	for entry in live.get("standings", []):
		if not entry.isPlayer:
			rival = entry
			break
	var gap := float(live.get("leadSpread",0))
	var box := vbox(5)
	box.name = "DuelVsHeader"
	var row := hbox(8)
	box.add_child(row)
	if not compact:
		row.add_child(cast_portrait("protagonist","focus"))
	var bars := vbox(4)
	bars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bars)
	var score := hbox(4)
	bars.add_child(score)
	var left := wrapped(SmaFormat.pct(live.get("playerReturnPct",0)),14,SmaUiTheme.ACCENT)
	var right := wrapped(SmaFormat.pct(rival.returnPct),14,SmaUiTheme.WARNING)
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score.add_child(left)
	score.add_child(label("VS",16,SmaUiTheme.GOLD))
	score.add_child(right)
	var bar := pressure_bar(0.5+0.47*tanh(gap/4.0),SmaUiTheme.ACCENT,SmaUiTheme.WARNING)
	bar.name = "LeadBar"
	bars.add_child(bar)
	row.add_child(cast_portrait(rival.id,"smirk" if gap<=0 else "focus", 36 if compact else 48))
	if not compact:
		var key := "behind" if gap < 0 else ("ahead" if gap > 0 else "even")
		box.add_child(wrapped(I18n.t("story.char."+rival.id+".name")+"  /  "+I18n.t("duel.line."+key),13))
	return box
