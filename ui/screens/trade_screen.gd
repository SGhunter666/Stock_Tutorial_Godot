## Trading desk: quote header, candle chart, depth order book, quick-size
## ticket, position controls and working orders. All mutations go through Game.
class_name SmaTradeScreen
extends SmaScreen

const RANGE_OPTIONS := [60, 120, 250]

var _timeframe := "1m"
var _side := "buy"
var _order_type := "market"
var _side_group := ButtonGroup.new()
var _type_group := ButtonGroup.new()
var _timeframe_group := ButtonGroup.new()
var _timeframe_buttons: Dictionary = {}
var _range_group := ButtonGroup.new()
var _range_buttons: Dictionary = {}
var _side_buttons: Dictionary = {}
var _type_buttons: Dictionary = {}
var _limit_type_button: Button
var _limit_hint: Label
var _stop_row: HBoxContainer
var _stop_price: SpinBox
var _stop_ticker := ""
var _trail_row: HBoxContainer
var _trail_pct: SpinBox

var _name_label: Label
var _ticker_label: Label
var _ticker_badge: TextureRect
var _meta_label: Label
var _profile_label: Label
var _sensitivity_label: Label
var _reason_label: Label
var _earnings_badge_label: Label
var _desk_sentiment_label: Label
var _ticker_news_box: VBoxContainer
var _ticker_news_key := ""
var _watch_button: Button
var _indicators_card: PanelContainer
var _indicator_labels: Dictionary = {}
var _indicator_cache_key := ""
var _catalyst_cache_key := ""
var _last_label: Label
var _change_label: Label
var _stat_labels: Dictionary = {}
var _chart: SmaCandleChart
var _chart_hint_label: Label
var _compare_toggle: Button
var _start_chart: Button
var _ma_toggle: Button
var _boll_toggle: Button
var _px_step_toggle: Button
var _reset_pan_button: Button
var _subpane_group := ButtonGroup.new()
var _subpane_buttons: Dictionary = {}
var _tool_buttons: Dictionary = {}
var _drawings_ticker := ""
var _synced_drawings: Dictionary = {}
var _vwap_toggle: Button
var _book_rows: Array = []
var _book_meta: Label
var _book_depth_hint: Label
var _book_columns: GridContainer
var _imbalance_bar: OrderBookSplitBar
var _imbalance_label: Label
var _tape_panel: VBoxContainer
var _tape_rows: Array[Dictionary] = []
var _tape_empty: Label
var _book_ticker := ""
var _qty: SpinBox
var _limit: SpinBox
var _book_bar: HFlowContainer
var _book_buttons := {}
var _personal_cards := []
var _institution: SmaInstitutionalTicket
var _ticket_ticker := ""
var _limit_row: HBoxContainer
var _estimate_label: Label
var _risk_bar_host: VBoxContainer
var _risk_ruler_label: Label
var _chart_ruler_btn: Button
var _chart_ruler_on := false
var _fee_label: Label
var _weight_label: Label
var _available_label: Label
var _short_info_label: Label
var _micro_warn_label: Label
var _mindset_strip: PanelContainer
var _ticket_card: PanelContainer
var _ticket_style: StyleBox
var _tilted_ticket_style: StyleBoxFlat
var _focused_hint: Label
var _confirmed_order: Dictionary = {}
var _mindset_avatar: TextureRect
var _mindset_label: Label
var _mindset_breath_btn: Button
var _mindset_warn_label: Label
var _feedback: Label
var _intro_review: Button
var _close_review_card: PanelContainer
var _close_review_label: Label
var _oco_card: PanelContainer
var _oco_qty: SpinBox
var _oco_tp: SpinBox
var _oco_stop: SpinBox
var _oco_submit: Button
var _oco_feedback: Label
var _lock_card: PanelContainer
var _academy_link: Button
var _auction_link: Button
var _lock_title: Label
var _lock_body: Label
var _submit_button: Button
var _oco_action := "closeLong"
var _oco_key := ""
var _position_box: VBoxContainer
var _position_key := ""
var _position_pnl_labels: Dictionary = {}
var _orders_box: VBoxContainer
var _orders_key := ""
var _order_buttons: Dictionary = {}
var _right_scroll: ScrollContainer
var _left_scroll: ScrollContainer
var _body_scroll: ScrollContainer
var _right_column: VBoxContainer
var _root: VBoxContainer
var _estimates: HBoxContainer
var _ticket_actions: PanelContainer
var _mobile_tabs: HFlowContainer
var _mobile_left: VBoxContainer
var _quote_identity: VBoxContainer
var _quote_head: HFlowContainer
var _quote_body: VBoxContainer
var _quote_actions: HFlowContainer
var _quote_secondary: VBoxContainer
var _quote_stats: Array[Control] = []
var _mobile_order: VBoxContainer
var _mobile_book: VBoxContainer
var _book_card: PanelContainer
var _mobile_tab := "chart"
var _mobile_layout := false
var _rr_active := false
var _rr_risk_pct := 1.0
var _rr_ticker := ""
var _rr_side := ""
var _rr_toggle: Button
var _rr_risk_buttons: Dictionary = {}
var _rr_stop_spin: SpinBox
var _rr_tp_spin: SpinBox
var _rr_summary_label: Label
var _rr_apply_btn: Button
var _rr_bracket_btn: Button
var _rr_body: VBoxContainer


class OrderBookSplitBar extends Control:
	var ratio := 0.0
	var has_depth := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = 14.0
		resized.connect(queue_redraw)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), SmaUiTheme.PANEL_ALT)
		if has_depth:
			var bid_width := roundf(size.x * ratio)
			draw_rect(Rect2(0.0, 0.0, bid_width, size.y), SmaUiTheme.POSITIVE)
			draw_rect(Rect2(bid_width, 0.0, size.x - bid_width, size.y), SmaUiTheme.NEGATIVE)


class SmaPixelDepthBar extends Control:
	var accent: Color
	func _init(accent_col: Color = Color.WHITE) -> void:
		accent = accent_col
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)
	func _draw() -> void:
		if size.x <= 1.0 or size.y <= 1.0:
			return
		if not SmaUiTheme.is_pixel():
			draw_rect(Rect2(Vector2.ZERO, size), Color(accent.r, accent.g, accent.b, 0.24))
			return
		var seg_w := 6.0
		var gap := 2.0
		var body_col := Color(accent.r, accent.g, accent.b, 0.48)
		var hi_col := Color(accent.r, accent.g, accent.b, 0.92)
		var h := maxf(4.0, roundf(size.y / 2.0) * 2.0)
		var y := roundf((size.y - h) * 0.5)
		var x := 0.0
		var last_seg_x := 0.0
		var last_seg_w := 0.0
		while x < size.x - 0.5:
			var w := minf(seg_w, maxf(2.0, roundf(size.x - x)))
			draw_rect(Rect2(x, y, w, h), body_col)
			last_seg_x = x
			last_seg_w = w
			x += seg_w + gap
		if last_seg_w > 0.0:
			draw_rect(Rect2(last_seg_x, y, last_seg_w, h), hi_col)


func _build() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var root := SmaKit.vbox(8)
	_root = root
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	_book_bar = SmaKit.flow(5)
	root.add_child(_book_bar)
	var group := ButtonGroup.new()
	for id in ["personal","mandate","fund"]:
		var btn := SmaKit.toggle(I18n.t("desk22."+id),group)
		btn.name = "Book_"+id
		btn.pressed.connect(_switch_book.bind(id))
		SmaKit.set_small_font(btn,12)
		var accent: Color = {"personal":SmaUiTheme.ACCENT,"mandate":SmaUiTheme.GOLD,"fund":SmaUiTheme.INFO}[id]
		btn.add_theme_color_override("font_color",accent)
		# Keep the same content width as a normal button across book switches.
		var selected := SmaPixelArt.button_box(SmaUiTheme.PANEL_ALT,accent,accent.darkened(0.35),7,true)
		btn.add_theme_stylebox_override("pressed",selected)
		btn.add_theme_stylebox_override("hover_pressed",selected)
		btn.add_theme_color_override("font_pressed_color",SmaUiTheme.TEXT)
		_book_buttons[id] = btn
		_book_bar.add_child(btn)
	var quote_card := SmaKit.card(8)
	var quote_head := SmaKit.flow(14)
	_quote_head = quote_head
	var identity := SmaKit.vbox(2)
	_quote_identity = identity
	var id_head := SmaKit.hbox(8)
	if SmaUiTheme.is_pixel():
		_ticker_badge = TextureRect.new()
		_ticker_badge.custom_minimum_size = Vector2(28, 28)
		_ticker_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_ticker_badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_ticker_badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_ticker_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		id_head.add_child(_ticker_badge)
	_ticker_label = SmaKit.label("—", 24, SmaUiTheme.GOLD if SmaUiTheme.is_pixel() else SmaUiTheme.ACCENT)
	id_head.add_child(_ticker_label)
	_name_label = SmaKit.label("—", 14, SmaUiTheme.MUTED)
	_meta_label = SmaKit.caption("")
	_profile_label = SmaKit.caption("")
	identity.add_child(id_head)
	identity.add_child(_name_label)
	_sensitivity_label = SmaKit.caption("")
	quote_head.add_child(identity)
	var quote_actions := SmaKit.flow(6)
	_quote_actions = quote_actions
	_watch_button = SmaKit.button(I18n.t("trade.watchAdd"), _toggle_watch)
	_watch_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	quote_actions.add_child(_watch_button)
	var alert_button := SmaKit.button(I18n.t("trade.alertButton"), _open_alerts)
	alert_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	quote_actions.add_child(alert_button)
	var financials_button := SmaKit.button(I18n.t("financials.open"), _open_financials)
	financials_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	quote_actions.add_child(financials_button)
	_intro_review = SmaKit.button(I18n.t("intro.openReview"), _open_intro_review)
	_intro_review.name = "TradeFirstFillReview"
	_intro_review.visible = false
	SmaKit.set_small_font(_intro_review, 11)
	quote_actions.add_child(_intro_review)
	var last_box := SmaKit.vbox(0)
	_last_label = SmaKit.label("—", 30)
	_change_label = SmaKit.label("—", 14)
	last_box.add_child(_last_label)
	last_box.add_child(_change_label)
	quote_head.add_child(last_box)
	for key in ["high", "low", "bid", "ask", "volume"]:
		var stat := SmaKit.vbox(1)
		var caption := SmaKit.caption(I18n.t("market.%s" % key))
		var value := SmaKit.label("—", 13)
		stat.add_child(caption)
		stat.add_child(value)
		_stat_labels[key] = value
		quote_head.add_child(stat)
		_quote_stats.append(stat)
	quote_head.add_child(quote_actions)
	var quote_vbox := SmaKit.vbox(3)
	_quote_body = quote_vbox
	quote_vbox.add_child(quote_head)
	_focused_hint = SmaKit.label("", 11, SmaUiTheme.POSITIVE)
	_focused_hint.name = "TradeFocusedInsight"
	_focused_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_focused_hint.hide()
	quote_vbox.add_child(_focused_hint)
	_quote_secondary = SmaKit.vbox(2)
	quote_vbox.add_child(_quote_secondary)
	var metadata := SmaKit.flow(12)
	for item: Label in [_meta_label, _profile_label, _sensitivity_label]:
		metadata.add_child(item)
	_quote_secondary.add_child(metadata)
	_reason_label = SmaKit.label("", 11, SmaUiTheme.GOLD)
	_reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quote_secondary.add_child(_reason_label)
	_earnings_badge_label = SmaKit.label("", 11, SmaUiTheme.INFO)
	_earnings_badge_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quote_secondary.add_child(_earnings_badge_label)
	_desk_sentiment_label = SmaKit.label("", 11, SmaUiTheme.ACCENT)
	_desk_sentiment_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desk_sentiment_label.visible = false
	_quote_secondary.add_child(_desk_sentiment_label)
	quote_card.add_child(quote_vbox)
	root.add_child(quote_card)
	_build_close_review(root)

	_lock_card = SmaKit.card(10)
	var lock_box := SmaKit.vbox(4)
	_lock_card.add_child(lock_box)
	_lock_title = SmaKit.label("", 14, SmaUiTheme.WARNING)
	_lock_body = SmaKit.muted("", 11)
	_lock_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lock_box.add_child(_lock_title)
	lock_box.add_child(_lock_body)
	var lock_actions := SmaKit.hbox(8)
	lock_actions.add_child(SmaKit.hspacer())
	_academy_link = SmaKit.button(I18n.t("trade.lockedGoAcademy"), _go_academy, true)
	lock_actions.add_child(_academy_link)
	_auction_link = SmaKit.button(I18n.t("trade.haltGoAuction"), _go_halt_auction, true)
	_auction_link.name = "TradeHaltAuction"
	lock_actions.add_child(_auction_link)
	lock_box.add_child(lock_actions)
	_lock_card.visible = false
	root.add_child(_lock_card)

	_mobile_tabs = SmaKit.flow(6)
	_mobile_tabs.visible = false
	var tab_group := ButtonGroup.new()
	for tab in ["chart", "order", "positions"]:
		var button := SmaKit.toggle(I18n.t("trade.mobile.%s" % tab), tab_group)
		button.name = tab
		button.custom_minimum_size.y = 36.0
		button.set_pressed_no_signal(tab == _mobile_tab)
		button.pressed.connect(_select_mobile_tab.bind(tab))
		_mobile_tabs.add_child(button)
	root.add_child(_mobile_tabs)
	var body_scroll := SmaKit.scroll()
	_body_scroll = body_scroll
	body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body_scroll)
	var body := SmaKit.hbox(12)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.add_child(body)

	_left_scroll = SmaKit.scroll()
	_left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_left_scroll)
	var left := SmaKit.vbox(10)
	_mobile_left = left
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_scroll.add_child(left)

	var chart_card := SmaKit.card(10)
	var chart_box := SmaKit.vbox(8)
	chart_card.add_child(chart_box)
	var chart_head := SmaKit.flow(6)
	chart_head.add_child(SmaKit.label(I18n.t("trade.chart"), 14))
	for timeframe in SmaMinuteSeries.CHART_TIMEFRAMES:
		var button := SmaKit.toggle(timeframe, _timeframe_group)
		button.custom_minimum_size.x = 40
		button.pressed.connect(_on_timeframe.bind(timeframe))
		_timeframe_buttons[timeframe] = button
		chart_head.add_child(button)
	chart_box.add_child(chart_head)
	_range_group.allow_unpress = true
	var range_row := SmaKit.flow(6)
	range_row.add_child(SmaKit.caption(I18n.t("chart.range")))
	for count in RANGE_OPTIONS:
		var range_button := SmaKit.toggle("%d" % int(count), _range_group)
		range_button.custom_minimum_size.x = 36
		SmaKit.set_small_font(range_button, 11)
		range_button.pressed.connect(_on_range.bind(int(count)))
		_range_buttons[int(count)] = range_button
		range_row.add_child(range_button)
	_ma_toggle = SmaKit.toggle("MA")
	_ma_toggle.button_pressed = true
	SmaKit.set_small_font(_ma_toggle, 11)
	_ma_toggle.toggled.connect(func(_v): _sync_chart_overlays())
	range_row.add_child(_ma_toggle)
	_boll_toggle = SmaKit.toggle("BOLL")
	_boll_toggle.button_pressed = false
	SmaKit.set_small_font(_boll_toggle, 11)
	_boll_toggle.toggled.connect(func(_v): _sync_chart_overlays())
	range_row.add_child(_boll_toggle)
	_compare_toggle = SmaKit.toggle(I18n.t("chart.compareMkt"))
	SmaKit.set_small_font(_compare_toggle, 11)
	_compare_toggle.toggled.connect(func(_enabled: bool):
		if game.started and game.exchange != null:
			_update_chart(game.selected_ticker))
	range_row.add_child(_compare_toggle)
	_px_step_toggle = SmaKit.toggle(I18n.t("chart.pixelStep"))
	_px_step_toggle.button_pressed = bool(game.settings.get("chartPixelStepped", true)) \
		if game != null else true
	_px_step_toggle.tooltip_text = I18n.t("chart.pixelStepHint")
	SmaKit.set_small_font(_px_step_toggle, 11)
	_px_step_toggle.visible = SmaUiTheme.is_pixel()
	_px_step_toggle.toggled.connect(func(on: bool):
		if game != null:
			game.settings["chartPixelStepped"] = on
		_sync_chart_overlays())
	range_row.add_child(_px_step_toggle)
	for sub_spec in [["volume", "VOL"], ["macd", "MACD"], ["rsi", "RSI"]]:
		var sid := String(sub_spec[0])
		var sbtn := SmaKit.toggle(String(sub_spec[1]), _subpane_group)
		SmaKit.set_small_font(sbtn, 11)
		sbtn.button_pressed = sid == "volume"
		sbtn.pressed.connect(_on_subpane.bind(sid))
		_subpane_buttons[sid] = sbtn
		range_row.add_child(sbtn)
	_vwap_toggle = SmaKit.toggle("VWAP")
	_vwap_toggle.tooltip_text = I18n.t("chart.vwapHint")
	_vwap_toggle.toggled.connect(func(enabled: bool): _chart.set_vwap(enabled))
	range_row.add_child(_vwap_toggle)
	for tool_spec in [["hline", "chart.toolHline"], ["trendline", "chart.toolTrend"], ["ruler", "chart.toolRuler"]]:
		var tid := String(tool_spec[0])
		var tbtn := SmaKit.toggle(I18n.t(String(tool_spec[1])))
		SmaKit.set_small_font(tbtn, 11)
		if tid == "trendline":
			tbtn.tooltip_text = I18n.t("chart.trendHint")
		tbtn.toggled.connect(_on_chart_tool_toggled.bind(tid))
		_tool_buttons[tid] = tbtn
		range_row.add_child(tbtn)
	var clear_lines_btn := SmaKit.button(I18n.t("chart.clearLines"), _on_clear_chart_lines)
	SmaKit.set_small_font(clear_lines_btn, 11)
	range_row.add_child(clear_lines_btn)
	_reset_pan_button = SmaKit.button(I18n.t("chart.latest"), _reset_chart_pan)
	SmaKit.set_small_font(_reset_pan_button, 11)
	_reset_pan_button.visible = false
	range_row.add_child(_reset_pan_button)
	chart_box.add_child(range_row)
	_chart_hint_label = SmaKit.caption(I18n.t("chart.hintPro"))
	_chart_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chart_box.add_child(_chart_hint_label)
	_start_chart = SmaKit.button(I18n.t("header.play"), game.toggle_pause)
	_start_chart.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chart_box.add_child(_start_chart)
	_chart = SmaCandleChart.new()
	_left_scroll.resized.connect(_fit_chart_height)
	_fit_chart_height()
	_chart.visible_count_changed.connect(_on_chart_range_changed)
	_chart.pan_changed.connect(func(panned: bool):
		if _reset_pan_button != null:
			_reset_pan_button.visible = panned)
	_chart.chart_price_action.connect(_on_chart_price_action)
	_chart.user_drawings_changed.connect(_on_user_drawings_changed)
	_chart.order_reprice_requested.connect(_on_chart_order_reprice)
	_chart.order_cancel_requested.connect(_cancel)
	chart_box.add_child(_chart)
	_sync_chart_overlays()
	left.add_child(chart_card)

	_indicators_card = SmaKit.card(10)
	var indicator_box := SmaKit.vbox(5)
	_indicators_card.add_child(indicator_box)
	indicator_box.add_child(SmaKit.label(I18n.t("trade.indicatorsTitle"), 13))
	indicator_box.add_child(SmaKit.muted(I18n.t("trade.indicatorsSubtitle"), 10))
	var indicator_grid := GridContainer.new()
	indicator_grid.columns = 4
	indicator_grid.add_theme_constant_override("h_separation", 12)
	indicator_grid.add_theme_constant_override("v_separation", 2)
	for spec in [["sma20", "trade.sma20"], ["sma50", "trade.sma50"],
			["rsi14", "trade.rsi14"], ["trend", "trade.trend"],
			["volatility", "trade.volatility"], ["drawdown", "trade.drawdown"]]:
		indicator_grid.add_child(SmaKit.caption(I18n.t(String(spec[1]))))
		var value := SmaKit.label("—", 11)
		_indicator_labels[String(spec[0])] = value
		indicator_grid.add_child(value)
	indicator_box.add_child(indicator_grid)
	indicator_box.add_child(SmaKit.muted(I18n.t("trade.indicatorsNote"), 9))
	_indicators_card.visible = false
	left.add_child(_indicators_card)

	var book_card := SmaKit.card(10)
	_book_card = book_card
	var book_box := SmaKit.vbox(4)
	book_card.add_child(book_box)
	var book_top := SmaKit.flow(6)
	book_top.add_child(SmaKit.label(I18n.t("trade.book"), 13))
	_book_meta = SmaKit.caption("")
	book_top.add_child(_book_meta)
	book_top.add_child(SmaKit.caption(I18n.t("trade.bookClickHint")))
	book_box.add_child(book_top)
	_imbalance_label = SmaKit.caption("")
	_imbalance_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	book_box.add_child(_imbalance_label)
	_imbalance_bar = OrderBookSplitBar.new()
	_imbalance_bar.name = "OrderBookImbalanceBar"
	book_box.add_child(_imbalance_bar)
	_book_columns = GridContainer.new()
	_book_columns.columns = 2
	_book_columns.add_theme_constant_override("h_separation", 12)
	_book_columns.add_theme_constant_override("v_separation", 8)
	book_box.add_child(_book_columns)
	var ladder := SmaKit.vbox(4)
	ladder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_book_columns.add_child(ladder)
	var book_header := SmaKit.hbox(8)
	book_header.add_child(SmaKit.cell(I18n.t("trade.depthBar"), 1.6,
		HORIZONTAL_ALIGNMENT_LEFT, SmaUiTheme.DIM, 10))
	book_header.add_child(_book_cell(I18n.t("trade.price"), SmaUiTheme.DIM))
	book_header.add_child(_book_cell(I18n.t("trade.volume"), SmaUiTheme.DIM))
	ladder.add_child(book_header)
	var ask_box := SmaKit.vbox(2)
	var bid_box := SmaKit.vbox(2)
	for index in 5:
		var ask_item := _create_book_row(SmaUiTheme.NEGATIVE)
		ask_box.add_child(ask_item["container"])
		var bid_item := _create_book_row(SmaUiTheme.POSITIVE)
		bid_box.add_child(bid_item["container"])
		_book_rows.append({"ask": ask_item, "bid": bid_item})
	ladder.add_child(ask_box)
	ladder.add_child(SmaKit.separator())
	ladder.add_child(bid_box)
	_book_depth_hint = SmaKit.caption("")
	_book_depth_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_book_depth_hint.visible = false
	ladder.add_child(_book_depth_hint)
	_build_time_and_sales()
	left.add_child(book_card)

	_right_column = SmaKit.vbox(6)
	_right_column.custom_minimum_size.x = 400
	_right_column.size_flags_horizontal = Control.SIZE_FILL
	body.add_child(_right_column)
	_right_scroll = SmaKit.scroll()
	_right_column.add_child(_right_scroll)
	var right := SmaKit.vbox(12)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_scroll.add_child(right)
	_mobile_order = SmaKit.vbox(12)
	right.add_child(_mobile_order)
	_mobile_book = SmaKit.vbox(12)
	right.add_child(_mobile_book)

	var ticket_card := SmaKit.card(8)
	_ticket_card = ticket_card
	_ticket_style = SmaUiTheme.panel_style(SmaUiTheme.PANEL,SmaUiTheme.ACCENT,8,false)
	ticket_card.add_theme_stylebox_override("panel",_ticket_style)
	_tilted_ticket_style = StyleBoxFlat.new()
	_tilted_ticket_style.bg_color = SmaUiTheme.PANEL
	_tilted_ticket_style.border_color = Color("#ab565d")
	_tilted_ticket_style.set_border_width_all(2)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		_tilted_ticket_style.set_content_margin(side, _ticket_style.get_margin(side))
	_tilted_ticket_style.shadow_color = Color("#a9404955")
	_tilted_ticket_style.shadow_size = 3
	var ticket := SmaKit.vbox(4)
	ticket_card.add_child(ticket)
	ticket.add_child(SmaKit.label(I18n.t("desk22.personal")+" · "+I18n.t("trade.title"),14,SmaUiTheme.ACCENT))
	var side_row := SmaKit.flow(4)
	for entry in [["buy", "trade.buy"], ["sell", "trade.sell"], ["short", "trade.short"], ["cover", "trade.cover"]]:
		var side_id := String(entry[0])
		var button := SmaKit.toggle(I18n.t(String(entry[1])), _side_group)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 28
		SmaKit.set_small_font(button, 12)
		if SmaUiTheme.is_pixel():
			if side_id == "buy":
				SmaUiTheme.apply_arcade_button(button, "buy", 4)
			elif side_id == "sell":
				SmaUiTheme.apply_arcade_button(button, "sell", 4)
		button.pressed.connect(_on_side.bind(side_id))
		_side_buttons[side_id] = button
		side_row.add_child(button)
	ticket.add_child(side_row)
	var type_row := SmaKit.flow(4)
	for entry in [["market", "trade.market"], ["limit", "trade.limit"],
			["stop", "trade.stop"], ["trailing", "trade.trailing"]]:
		var button := SmaKit.toggle(I18n.t(String(entry[1])), _type_group)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 28
		SmaKit.set_small_font(button, 12)
		button.pressed.connect(_on_type.bind(String(entry[0])))
		_type_buttons[String(entry[0])] = button
		if String(entry[0]) == "limit":
			_limit_type_button = button
		type_row.add_child(button)
	ticket.add_child(type_row)
	_limit_hint = SmaKit.caption("")
	_limit_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ticket.add_child(_limit_hint)
	var qty_row := SmaKit.hbox(8)
	qty_row.add_child(SmaKit.label(I18n.t("trade.qty"), 12, SmaUiTheme.MUTED))
	qty_row.add_child(SmaKit.hspacer())
	_qty = SpinBox.new()
	_qty.min_value = 1
	_qty.max_value = 1000000
	_qty.step = 1
	_qty.value = 10
	_qty.custom_minimum_size.x = 130
	_qty.value_changed.connect(func(_value): _update_estimate())
	qty_row.add_child(_qty)
	ticket.add_child(qty_row)

	var quick_row := SmaKit.hbox(4)
	for spec in [["25%", 0.25], ["50%", 0.5], [I18n.t("trade.qtyMax"), 1.0]]:
		var btn := SmaKit.button(String(spec[0]), _apply_quick_ratio.bind(float(spec[1])))
		SmaKit.set_small_font(btn, 11)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quick_row.add_child(btn)
	for amount in [1000.0, 5000.0]:
		var btn := SmaKit.button("$%dk" % int(amount / 1000.0), _apply_quick_amount.bind(amount))
		SmaKit.set_small_font(btn, 11)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quick_row.add_child(btn)
	ticket.add_child(quick_row)

	_limit_row = SmaKit.hbox(8)
	_limit_row.add_child(SmaKit.label(I18n.t("trade.limit_price"), 12, SmaUiTheme.MUTED))
	_limit_row.add_child(SmaKit.hspacer())
	_limit = SpinBox.new()
	_limit.min_value = 0.01
	_limit.max_value = 1000000
	_limit.step = 0.01
	_limit.value = 100.0
	_limit.custom_minimum_size.x = 130
	_limit.value_changed.connect(func(_value): _update_estimate())
	_limit_row.add_child(_limit)
	ticket.add_child(_limit_row)
	_stop_row = SmaKit.hbox(8)
	_stop_row.add_child(SmaKit.label(I18n.t("trade.stop_price"), 12, SmaUiTheme.MUTED))
	_stop_row.add_child(SmaKit.hspacer())
	_stop_price = SpinBox.new()
	_stop_price.min_value = 0.01
	_stop_price.max_value = 1000000
	_stop_price.step = 0.01
	_stop_price.value = 95.0
	_stop_price.custom_minimum_size.x = 130
	_stop_price.value_changed.connect(func(_value): _update_estimate())
	_stop_row.add_child(_stop_price)
	ticket.add_child(_stop_row)
	_trail_row = SmaKit.hbox(8)
	_trail_row.add_child(SmaKit.label(I18n.t("trade.trail_pct"), 12, SmaUiTheme.MUTED))
	_trail_row.add_child(SmaKit.hspacer())
	_trail_pct = SpinBox.new()
	_trail_pct.min_value = 0.5
	_trail_pct.max_value = 49.0
	_trail_pct.step = 0.5
	_trail_pct.value = 5.0
	_trail_pct.custom_minimum_size.x = 130
	_trail_pct.value_changed.connect(func(_value): _update_estimate())
	_trail_row.add_child(_trail_pct)
	ticket.add_child(_trail_row)
	ticket.add_child(SmaKit.separator())
	var estimates := SmaKit.hbox(12)
	_estimates = estimates
	var estimate_row := SmaKit.vbox(0)
	estimate_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	estimate_row.add_child(SmaKit.caption(I18n.t("trade.estimate")))
	_estimate_label = SmaKit.label("—", 13)
	estimate_row.add_child(_estimate_label)
	estimates.add_child(estimate_row)
	var fee_row := SmaKit.vbox(0)
	fee_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fee_row.add_child(SmaKit.caption(I18n.t("trade.fee")))
	_fee_label = SmaKit.muted("—")
	fee_row.add_child(_fee_label)
	estimates.add_child(fee_row)
	# Keep the current session's warning next to its order inputs.
	_micro_warn_label = SmaKit.label("", 10, SmaUiTheme.WARNING)
	_micro_warn_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_micro_warn_label.visible = false
	ticket.add_child(_micro_warn_label)
	_weight_label = SmaKit.caption("")
	ticket.add_child(_weight_label)
	_risk_bar_host = SmaKit.vbox(2)
	_risk_bar_host.name = "TradeRiskGauge"
	var ruler_row := SmaKit.hbox(6)
	_risk_ruler_label = SmaKit.caption("")
	_risk_ruler_label.name = "TradeRiskRuler"
	_risk_ruler_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_risk_ruler_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ruler_row.add_child(_risk_ruler_label)
	_chart_ruler_btn = SmaKit.button(I18n.t("trade.chartRulerToggle"))
	_chart_ruler_btn.name = "TradeChartRulerBtn"
	_chart_ruler_btn.toggle_mode = true
	SmaKit.set_small_font(_chart_ruler_btn, 10)
	_chart_ruler_btn.toggled.connect(func(on: bool):
		_chart_ruler_on = on
		_update_estimate())
	ruler_row.add_child(_chart_ruler_btn)
	ticket.add_child(_risk_bar_host)
	ticket.add_child(ruler_row)
	_available_label = SmaKit.caption("")
	_available_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ticket.add_child(_available_label)
	_short_info_label = SmaKit.label("", 10, SmaUiTheme.GOLD)
	_short_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_short_info_label.visible = false
	ticket.add_child(_short_info_label)
	_mindset_strip = PanelContainer.new()
	_mindset_strip.name = "TradeMindsetStrip"
	var m_row := SmaKit.hbox(6)
	_mindset_strip.add_child(m_row)
	_mindset_avatar = TextureRect.new()
	_mindset_avatar.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mindset_avatar.custom_minimum_size = Vector2(18, 18)
	_mindset_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mindset_avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mindset_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	m_row.add_child(_mindset_avatar)
	_mindset_label = SmaKit.label("", 10, SmaUiTheme.INFO)
	_mindset_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_mindset_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_row.add_child(_mindset_label)
	_mindset_breath_btn = SmaKit.button(I18n.t("mindset.quickBreath"), func():
		if game != null and game.has_method("apply_mindset_action"):
			game.apply_mindset_action("breath")
			_update_mindset_strip(0.0))
	_mindset_breath_btn.name = "TradeMindsetBreathBtn"
	SmaKit.set_small_font(_mindset_breath_btn, 10)
	m_row.add_child(_mindset_breath_btn)
	_mindset_strip.visible = false
	ticket.add_child(_mindset_strip)
	_mindset_warn_label = SmaKit.label("", 10, SmaUiTheme.WARNING)
	_mindset_warn_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mindset_warn_label.visible = false
	ticket.add_child(_mindset_warn_label)
	_ticket_actions = SmaKit.card(6)
	_ticket_actions.name = "TradeOrderActions"
	var submission := SmaKit.vbox(3)
	_ticket_actions.add_child(submission)
	submission.add_child(estimates)
	_submit_button = SmaKit.arcade_button(I18n.t("trade.submit"), "buy", _submit, 14)
	_submit_button.name = "TradeSubmitOrder"
	_submit_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_submit_button.custom_minimum_size.y = 36
	submission.add_child(_submit_button)
	_feedback = SmaKit.muted("")
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback.hide()
	submission.add_child(_feedback)
	_right_column.add_child(_ticket_actions)
	_mobile_order.add_child(ticket_card)
	for button: Button in _side_buttons.values() + _type_buttons.values():
		_compact_selector(button)

	var rr_card := SmaKit.card(10)
	var rr_wrap := SmaKit.vbox(6)
	rr_card.add_child(rr_wrap)
	var rr_head := SmaKit.hbox(6)
	rr_head.add_child(SmaKit.label(I18n.t("riskSizer.title"), 13, SmaUiTheme.GOLD))
	rr_head.add_child(SmaKit.hspacer())
	_rr_toggle = SmaKit.toggle(I18n.t("riskSizer.togglePlot"))
	_rr_toggle.button_pressed = _rr_active
	SmaKit.set_small_font(_rr_toggle, 10)
	_rr_toggle.toggled.connect(func(on: bool):
		_rr_active = on
		if _rr_body != null:
			_rr_body.visible = on
		_update_risk_sizer(true))
	rr_head.add_child(_rr_toggle)
	rr_wrap.add_child(rr_head)
	_rr_body = SmaKit.vbox(6)
	_rr_body.visible = _rr_active
	rr_wrap.add_child(_rr_body)
	var risk_row := SmaKit.hbox(4)
	risk_row.add_child(SmaKit.caption(I18n.t("riskSizer.riskLabel")))
	var risk_grp := ButtonGroup.new()
	for rp in SmaRiskSizer.RISK_PRESETS:
		var rval := float(rp)
		var rbtn := SmaKit.toggle("%s%%" % SmaFormat.num(rval, 1 if rval < 1.0 else 0), risk_grp)
		rbtn.button_pressed = is_equal_approx(rval, _rr_risk_pct)
		SmaKit.set_small_font(rbtn, 10)
		rbtn.pressed.connect(func():
			_rr_risk_pct = rval
			_update_risk_sizer(false))
		_rr_risk_buttons[rval] = rbtn
		risk_row.add_child(rbtn)
	_rr_body.add_child(risk_row)
	_rr_stop_spin = _oco_spin_row(_rr_body, I18n.t("riskSizer.stopPrice"), 0.01, 0.05)
	_rr_tp_spin = _oco_spin_row(_rr_body, I18n.t("riskSizer.targetPrice"), 0.01, 0.05)
	_rr_stop_spin.value_changed.connect(func(_v): _update_risk_sizer(false))
	_rr_tp_spin.value_changed.connect(func(_v): _update_risk_sizer(false))
	_rr_summary_label = SmaKit.label("", 11, SmaUiTheme.ACCENT)
	_rr_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rr_body.add_child(_rr_summary_label)
	var rr_actions := SmaKit.hbox(6)
	_rr_apply_btn = SmaKit.button(I18n.t("riskSizer.applyQty"), _apply_risk_qty, true)
	SmaKit.set_small_font(_rr_apply_btn, 11)
	_rr_apply_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rr_actions.add_child(_rr_apply_btn)
	_rr_bracket_btn = SmaKit.arcade_button(I18n.t("riskSizer.buyBracket"), "amber", _submit_risk_bracket)
	SmaKit.set_small_font(_rr_bracket_btn, 10)
	_rr_bracket_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rr_actions.add_child(_rr_bracket_btn)
	_rr_body.add_child(rr_actions)
	_mobile_order.add_child(rr_card)

	_oco_card = SmaKit.card(12)
	var oco_box := SmaKit.vbox(6)
	_oco_card.add_child(oco_box)
	oco_box.add_child(SmaKit.label(I18n.t("exchange.ocoTitle"), 13))
	var oco_note := SmaKit.muted(I18n.t("exchange.ocoNote"), 10)
	oco_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	oco_box.add_child(oco_note)
	_oco_qty = _oco_spin_row(oco_box, I18n.t("common.qty"), 1.0, 1)
	_oco_tp = _oco_spin_row(oco_box, I18n.t("exchange.ocoTakeProfit"), 0.01, 0.01)
	_oco_stop = _oco_spin_row(oco_box, I18n.t("exchange.ocoStop"), 0.01, 0.01)
	_oco_submit = SmaKit.button(I18n.t("exchange.ocoSubmit"), _submit_oco, true)
	oco_box.add_child(_oco_submit)
	_oco_feedback = SmaKit.muted("")
	_oco_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	oco_box.add_child(_oco_feedback)
	_oco_card.visible = false
	_mobile_order.add_child(_oco_card)

	var position_card := SmaKit.card(10)
	var position_box := SmaKit.vbox(5)
	position_card.add_child(position_box)
	position_box.add_child(SmaKit.label(I18n.t("trade.position"), 13))
	position_box.add_child(SmaKit.header_row(["common.side", "common.qty",
		"portfolio.avg_cost", "portfolio.unrealized"], [0.9, 0.8, 0.9, 1.2],
		[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
	_position_box = SmaKit.vbox(4)
	position_box.add_child(_position_box)
	_mobile_book.add_child(position_card)

	var orders_card := SmaKit.card(10)
	var orders_box := SmaKit.vbox(5)
	orders_card.add_child(orders_box)
	orders_box.add_child(SmaKit.label(I18n.t("trade.open_orders"), 13))
	var order_scroll := SmaKit.scroll(140)
	_orders_box = SmaKit.vbox(3)
	order_scroll.add_child(_orders_box)
	orders_box.add_child(order_scroll)
	_mobile_book.add_child(orders_card)
	_personal_cards = [ticket_card,rr_card,position_card,orders_card]
	_institution = SmaInstitutionalTicket.new()
	_institution.setup(game)
	_mobile_order.add_child(_institution)

	var news_card := SmaKit.card(10)
	news_card.name = "TradeTickerNewsCard"
	var news_wrap := SmaKit.vbox(5)
	news_card.add_child(news_wrap)
	var news_head := SmaKit.hbox(6)
	news_head.add_child(SmaKit.label(I18n.t("trade.tickerNewsTitle"), 13))
	news_head.add_child(SmaKit.hspacer())
	var open_news_btn := SmaKit.button(I18n.t("nav.news"), func():
		var m := get_tree().get_first_node_in_group("main")
		if m != null and m.has_method("navigate"):
			m.navigate("news"))
	SmaKit.set_small_font(open_news_btn, 10)
	news_head.add_child(open_news_btn)
	news_wrap.add_child(news_head)
	_ticker_news_box = SmaKit.vbox(4)
	news_wrap.add_child(_ticker_news_box)
	_mobile_book.add_child(news_card)

	_select_defaults()
	refresh()


func set_mobile_layout(enabled: bool) -> void:
	if _mobile_tabs == null or enabled == _mobile_layout:
		return
	_mobile_layout = enabled
	_mobile_tabs.visible = enabled
	_book_columns.columns = 1 if enabled else 2
	if game != null and game.exchange != null:
		_update_close_review()
	_book_card.reparent(_mobile_book if enabled else _mobile_left, false)
	_intro_review.reparent(_quote_body if enabled else _quote_actions, false)
	_quote_actions.reparent(_mobile_book if enabled else _quote_head, false)
	_ticket_actions.reparent(_root if enabled else _right_column, false)
	_estimates.reparent(_ticket_card.get_child(0) if enabled else _ticket_actions.get_child(0),false)
	if not enabled: _ticket_actions.get_child(0).move_child(_estimates,0)
	if enabled:
		_mobile_book.move_child(_book_card, 0)
		_mobile_book.move_child(_quote_actions, 0)
	for stat in _quote_stats:
		stat.visible = not enabled
	_quote_secondary.reparent(_mobile_book if enabled else _quote_body, false)
	if not enabled:
		_quote_body.move_child(_quote_secondary, 1)
	_meta_label.visible = not enabled
	_profile_label.visible = not enabled
	_sensitivity_label.visible = not enabled
	_right_column.custom_minimum_size.x = 0.0 if enabled else 400.0
	_right_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL if enabled else Control.SIZE_FILL
	_body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if enabled else ScrollContainer.SCROLL_MODE_DISABLED
	var scroll_mode := ScrollContainer.SCROLL_MODE_DISABLED if enabled else ScrollContainer.SCROLL_MODE_AUTO
	_right_scroll.vertical_scroll_mode = scroll_mode
	_left_scroll.vertical_scroll_mode = scroll_mode
	_chart.custom_minimum_size.x = 260.0 if enabled else 320.0
	_chart_hint_label.text = I18n.t("chart.touchHint" if enabled else "chart.hintPro")
	_quote_identity.custom_minimum_size.x = 100.0 if enabled else 0.0
	# Leave space for the ticket on short viewports. Detailed company data
	# stays with the mobile order book, the last price stays above all tabs.
	_name_label.reparent(_quote_secondary if enabled else _quote_identity,false)
	_change_label.reparent(_quote_head if enabled else _last_label.get_parent(),false)
	_last_label.add_theme_font_size_override("font_size",19 if enabled else 30)
	_ticker_label.add_theme_font_size_override("font_size",17 if enabled else 24)
	_root.add_theme_constant_override("separation",4 if enabled else 8)
	_fit_chart_height()
	var chart_box := _chart.get_parent()
	chart_box.move_child(_chart,0 if enabled else chart_box.get_child_count()-1)
	for label: Label in [_name_label, _meta_label, _profile_label, _sensitivity_label]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if enabled else TextServer.AUTOWRAP_OFF
	SmaKit.set_touch_targets(self, enabled)
	_size_quote_actions()
	_apply_mobile_tab()


func _build_close_review(root: VBoxContainer) -> void:
	_close_review_card = SmaKit.card(5)
	_close_review_card.name = "TradeCloseMicroReview"
	var row := SmaKit.hbox(6)
	_close_review_card.add_child(row)
	_close_review_label = SmaKit.cell("", 1.0, HORIZONTAL_ALIGNMENT_LEFT, SmaUiTheme.TEXT, 11)
	_close_review_label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(_close_review_label)
	var review := SmaKit.button(I18n.t("postmortem.microOpen"), _open_trade_journal)
	SmaKit.set_small_font(review, 10)
	row.add_child(review)
	var dismiss := SmaKit.button("×", func():
		game.last_stock_close_review.clear()
		_close_review_card.hide())
	dismiss.tooltip_text = I18n.t("common.close")
	SmaKit.set_small_font(dismiss, 10)
	row.add_child(dismiss)
	_close_review_card.hide()
	root.add_child(_close_review_card)


func _update_close_review() -> void:
	var summary: Dictionary = game.last_stock_close_review
	_close_review_card.visible = game.active_trade_book=="personal" and not summary.is_empty() and summary.get("exitDay") == game.get_day() \
		and summary.get("exchangeId") == game.exchange.get_instance_id()
	if not _close_review_card.visible:
		return
	var pnl := float(summary["netPnl"])
	var direction := "postmortem.side.long" if summary["direction"] == "long" else "postmortem.side.short"
	var fields := {"ticker": summary["ticker"], "side": I18n.t(direction),
		"pnl": SmaFormat.signed_money(pnl), "return": SmaFormat.pct(float(summary["returnPct"])),
		"tag": I18n.t(String(summary["tagKey"]))}
	var line := I18n.t("postmortem.microLine", fields)
	_close_review_label.text = I18n.t("postmortem.microMobile", fields) if _mobile_layout else line
	_close_review_label.tooltip_text = line + "\n" + I18n.t("postmortem.microDetails", {
		"days": summary["holdingDays"], "fees": SmaFormat.pct_plain(float(summary["feesPct"]), 2),
		"slippage": SmaFormat.pct_plain(float(summary["slippagePct"]), 2)})
	_close_review_label.add_theme_color_override("font_color", SmaKit.value_color(pnl))


func _open_trade_journal() -> void:
	var main := get_tree().get_first_node_in_group("main") as SmaMain
	if main == null:
		return
	game.review_last_close()
	main.navigate("portfolio", true)
	var portfolio: SmaPortfolioScreen = main._screens["portfolio"]
	portfolio.show_trade_journal()


func _size_quote_actions() -> void:
	var width := 0.0
	if not _mobile_layout:
		for button: Control in _quote_actions.get_children():
			if button.visible:
				width += button.get_combined_minimum_size().x + 6.0
	_quote_actions.custom_minimum_size.x = maxf(0.0, width - 6.0)


func _compact_selector(button: Button) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var style := button.get_theme_stylebox(state).duplicate() as StyleBox
		style.set_content_margin(SIDE_TOP, 4.0)
		style.set_content_margin(SIDE_BOTTOM, 4.0)
		button.add_theme_stylebox_override(state, style)


func _fit_chart_height() -> void:
	# Leave room for the toolbar, hint and lower axis on short desktops.
	_chart.custom_minimum_size.y = 266 if _mobile_layout else clampf(_left_scroll.size.y - 180, 252, 320)


func _select_mobile_tab(tab: String) -> void:
	if not _mobile_layout:
		return
	_mobile_tab = tab
	for button in _mobile_tabs.get_children():
		button.set_pressed_no_signal(button.name==tab)
	_apply_mobile_tab()
	_body_scroll.scroll_vertical = 0


func _apply_mobile_tab() -> void:
	_left_scroll.visible = not _mobile_layout or _mobile_tab == "chart"
	_right_column.visible = not _mobile_layout or _mobile_tab != "chart"
	_mobile_order.visible = not _mobile_layout or _mobile_tab == "order"
	_mobile_book.visible = not _mobile_layout or _mobile_tab == "positions"
	_ticket_actions.visible = game.active_trade_book=="personal" and (not _mobile_layout or _mobile_tab == "order")


func _create_book_row(accent: Color) -> Dictionary:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.set_content_margin_all(2)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var row := SmaKit.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var bar_host := Control.new()
	bar_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_host.size_flags_stretch_ratio = 1.6
	bar_host.custom_minimum_size.y = 16
	bar_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := SmaPixelDepthBar.new(accent)
	bar.anchor_top = 0.1
	bar.anchor_bottom = 0.9
	bar.anchor_left = 0.0
	bar.anchor_right = 0.0
	bar_host.add_child(bar)
	row.add_child(bar_host)
	var price := _book_cell("—", accent)
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var size_lbl := _book_cell("—", SmaUiTheme.MUTED)
	size_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(price)
	row.add_child(size_lbl)
	var item := {"container": panel, "bar": bar, "price": price, "size": size_lbl,
		"value": 0.0, "volume": 0.0, "style": style, "pulse": null}
	panel.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if float(item["value"]) > 0.0:
				_pick_book_price(float(item["value"])))
	return item


func _build_time_and_sales() -> void:
	_tape_panel = SmaKit.vbox(4)
	_tape_panel.name = "TimeAndSalesPanel"
	_tape_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_book_columns.add_child(_tape_panel)
	_tape_panel.add_child(SmaKit.label(I18n.t("trade.tape.title"), 12))
	_tape_panel.add_child(SmaKit.header_row(["trade.tape.time", "trade.price", "common.qty"],
		[1.0, 1.2, 0.8], [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT]))
	_tape_empty = SmaKit.muted(I18n.t("trade.tape.empty"), 10)
	_tape_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tape_panel.add_child(_tape_empty)
	for index in 10:
		var row := SmaKit.hbox(5)
		var time := SmaKit.cell("", 1.0, HORIZONTAL_ALIGNMENT_LEFT, SmaUiTheme.MUTED, 10)
		var price := SmaKit.cell("", 1.2, HORIZONTAL_ALIGNMENT_RIGHT, SmaUiTheme.TEXT, 10)
		var qty := SmaKit.cell("", 0.8, HORIZONTAL_ALIGNMENT_RIGHT, SmaUiTheme.MUTED, 10)
		var own := SmaKit.label("★", 10, SmaUiTheme.ACCENT)
		own.mouse_filter = Control.MOUSE_FILTER_PASS
		own.tooltip_text = I18n.t("trade.tape.own")
		var block := SmaKit.label("◆", 10, SmaUiTheme.WARNING)
		block.mouse_filter = Control.MOUSE_FILTER_PASS
		block.tooltip_text = I18n.t("trade.tape.block")
		for cell in [time, price, qty, own, block]:
			row.add_child(cell)
		_tape_panel.add_child(row)
		_tape_rows.append({"row": row, "time": time, "price": price, "qty": qty, "own": own, "block": block})


func _update_time_and_sales(ticker: String) -> void:
	var trades: Array = game.recent_prints(ticker, _tape_rows.size())
	_tape_empty.visible = trades.is_empty()
	for index in _tape_rows.size():
		var refs := _tape_rows[index]
		refs["row"].visible = index < trades.size()
		if index >= trades.size():
			continue
		var trade: Dictionary = trades[index]
		refs["time"].text = String(trade.get("time", ""))
		refs["price"].text = SmaFormat.money(float(trade["price"]))
		refs["qty"].text = SmaFormat.quantity(float(trade["qty"]))
		var color := SmaUiTheme.TEXT
		match trade["aggressor"]:
			"buy":
				color = SmaUiTheme.POSITIVE
			"sell":
				color = SmaUiTheme.NEGATIVE
		refs["price"].add_theme_color_override("font_color", color)
		refs["own"].visible = trade["isPlayer"]
		refs["block"].visible = trade["isBlock"]


func _pick_book_price(price: float) -> void:
	if game.active_trade_book!="personal":
		_institution.prefill(price,"limit")
		_select_mobile_tab("order")
		return
	if _order_type == "stop":
		_stop_price.value = SmaFormat.round_to(price, 2)
		_update_estimate()
		return
	if game.academy_is_tool_unlocked("order.limit"):
		if _order_type != "limit":
			_type_buttons["limit"].set_pressed_no_signal(true)
			_on_type("limit")
		_limit.value = SmaFormat.round_to(price, 2)
		_update_estimate()


func _sync_chart_overlays() -> void:
	if _chart == null:
		return
	_chart.set_indicators(
		_ma_toggle.button_pressed if _ma_toggle != null else true,
		_boll_toggle.button_pressed if _boll_toggle != null else false)
	if _px_step_toggle != null:
		_chart.set_pixel_stepped(_px_step_toggle.button_pressed)


func _reset_chart_pan() -> void:
	if _chart != null:
		_chart.reset_pan()


func _apply_quick_ratio(ratio: float) -> void:
	if game == null or not game.started or game.exchange == null:
		return
	var ticker: String = game.selected_ticker
	var qty := 0
	if _side == "sell":
		var held: int = game.manual_available_shares(ticker)
		qty = maxi(1, int(floor(float(held) * ratio))) if held > 0 else 1
	elif _side == "cover":
		var short_held: int = game.manual_available_short_shares(ticker)
		qty = maxi(1, int(floor(float(short_held) * ratio))) if short_held > 0 else 1
	else:
		var price := _current_price()
		if price <= 0.0:
			return
		var bp: float = game.effective_buying_power()
		var unit_cost := price * (1.0 + float(game.exchange.fee_bps) / 10000.0)
		qty = maxi(1, int(floor((bp * ratio) / maxf(0.01, unit_cost))))
	_qty.value = clampi(qty, 1, int(_qty.max_value))
	_update_estimate()


func _apply_quick_amount(amount: float) -> void:
	if game == null or not game.started:
		return
	var price := _current_price()
	if price <= 0.0:
		return
	var qty := maxi(1, int(floor(amount / price)))
	_qty.value = clampi(qty, 1, int(_qty.max_value))
	_update_estimate()


func _quick_close(side: String, qty: int) -> void:
	if game.active_trade_book!="personal": return
	if game == null or not game.started or qty <= 0:
		return
	var result: Dictionary = game.submit_order({
		"ticker": game.selected_ticker,
		"side": side,
		"type": "market",
		"qty": qty,
	})
	if bool(result.get("ok", false)):
		_set_ticket_feedback(I18n.t("trade.order_filled"))
		_feedback.add_theme_color_override("font_color", SmaUiTheme.POSITIVE)
		_orders_key = ""
		_position_key = ""
	else:
		var error_key := String(result.get("error", "order.invalid"))
		_set_ticket_feedback(I18n.error_text(error_key))
		_feedback.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)
	refresh()


func _go_halt_auction() -> void:
	var main := get_tree().get_first_node_in_group("main") as SmaMain
	if main != null:
		main.navigate("news")
		main._screens["news"].focus_halt_auction()


func _go_academy() -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null and main.has_method("navigate"):
		main.navigate("academy")


func _open_financials() -> void:
	if game == null or not game.started or game.selected_ticker == "":
		return
	var main := get_tree().get_first_node_in_group("main")
	if main == null:
		return
	var dialog := SmaFinancialsDialog.new()
	main.add_child(dialog)
	dialog.closed.connect(func(): refresh("financials"))
	dialog.setup(game, game.selected_ticker)


func _toggle_watch() -> void:
	if game == null or not game.started:
		return
	game.toggle_watch(game.selected_ticker)
	refresh("watch")


func _open_alerts() -> void:
	if game == null or not game.started or game.selected_ticker == "":
		return
	var main := get_tree().get_first_node_in_group("main")
	if main == null:
		return
	var dialog := SmaPriceAlertDialog.new()
	main.add_child(dialog)
	dialog.closed.connect(func(): refresh("alerts"))
	dialog.setup(game, game.selected_ticker)


func _book_cell(text: String, color: Color) -> Label:
	var node := SmaKit.label(text, 11, color)
	node.custom_minimum_size.x = 84
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	node.size_flags_horizontal = Control.SIZE_SHRINK_END
	return node


func _select_defaults() -> void:
	for button in _side_group.get_buttons():
		button.button_pressed = button.text == I18n.t("trade.buy")
	for button in _type_group.get_buttons():
		button.button_pressed = button.text == I18n.t("trade.market")
	var default_tf: String = String(game.chart_timeframe()) if game != null else "1D"
	_timeframe = default_tf
	for tf in _timeframe_buttons:
		(_timeframe_buttons[tf] as Button).set_pressed_no_signal(String(tf) == _timeframe)
	for button in _range_group.get_buttons():
		button.button_pressed = button.text == "60"
	if _limit_row != null:
		_limit_row.visible = false
	if _stop_row != null:
		_stop_row.visible = false
	if _trail_row != null:
		_trail_row.visible = false


func refresh(reason: String = "") -> void:
	if reason in ["nav", "selection", "loaded"]:
		_confirmed_order.clear()
	if game == null or not game.started or game.exchange == null:
		_set_empty(true)
		return
	_set_empty(false)
	_update_close_review()
	var ticker: String = game.selected_ticker
	var timeframe: String = game.chart_timeframe()
	if _timeframe != timeframe:
		_timeframe = timeframe
		for tf in _timeframe_buttons:
			(_timeframe_buttons[tf] as Button).set_pressed_no_signal(String(tf) == _timeframe)
	var show_intro_review: bool = game.active_trade_book=="personal" and game.has_intro_task() and not game.intro["receipt"].is_empty()
	if show_intro_review and not _intro_review.visible:
		_right_scroll.set_deferred("scroll_vertical", 0)
		_select_mobile_tab("order")
	_intro_review.visible = show_intro_review
	var lock: Dictionary = game.market_lock_info(ticker)
	var locked: bool = game.active_trade_book!="fund" and bool(lock.get("locked", false))
	var halted: bool = game.exchange.is_trading_halted(ticker)
	var auction: Dictionary = game.active_halt_auction() if halted else {}
	_submit_button.disabled = halted
	if _lock_card != null:
		_lock_card.visible = locked or halted
		_academy_link.visible = locked and not halted
		_auction_link.visible = auction.get("ticker") == ticker
		_lock_title.text = I18n.t("trade.lockedTitle")
		var unlock_day := int(lock.get("unlockDay", 0))
		if unlock_day > 0:
			_lock_body.text = I18n.t("trade.lockedBodyDual", {
				"ticker": ticker,
				"unit": I18n.t(String(lock.get("unitTitleKey", ""))),
				"day": unlock_day + 1,
			})
		else:
			_lock_body.text = I18n.t("trade.lockedBody", {
				"ticker": ticker,
				"unit": I18n.t(String(lock.get("unitTitleKey", ""))),
			})
		if halted:
			_lock_title.text = I18n.t("trade.haltTitle")
			_lock_body.text = I18n.t("trade.haltBody", {"ticker": ticker})
	var company: Dictionary = game.exchange.company(ticker)
	var quote: Dictionary = game.exchange.quote(ticker)
	var last := float(quote.get("last", 0.0))
	_ticker_label.text = ticker
	if _ticker_badge != null:
		_ticker_badge.texture = SmaPixelArt.ticker_badge(ticker, String(company.get("sector", "")), locked)
	_name_label.text = String(company.get("name", ticker))
	if _watch_button != null:
		var watched: bool = game.is_watched(ticker)
		var watch_label := I18n.t(
			"trade.watchRemove" if watched else "trade.watchAdd")
		if _watch_button.text != watch_label:
			_watch_button.text = watch_label
			_watch_button.add_theme_color_override("font_color",
				SmaUiTheme.ACCENT if watched else SmaUiTheme.TEXT)
	_size_quote_actions()
	_meta_label.text = "%s · %s · %s" % [
		SmaKit.sector_label(String(company.get("sector", ""))),
		SmaKit.liquidity_label(String(company.get("liquidity", ""))),
		SmaKit.style_label(SmaAcademy.style_of(ticker)),
	]
	var split_factor := float(game.exchange.state.get("companies", {}).get(ticker, {})
		.get("splitFactor", 1.0))
	var live_fin := SmaFundamentals.live_valuation(ticker, last, game.get_day(), split_factor)
	if not live_fin.is_empty():
		var raw_pe: Variant = live_fin.get("pe", null)
		var pe_str := ("P/E " + SmaFormat.num(float(raw_pe), 1) + " · ") \
			if (raw_pe != null and float(raw_pe) > 0.0) else ""
		_profile_label.text = "%s%s %.2f%% · %s %s" % [
			pe_str,
			I18n.t("company.dividendYield"), float(live_fin.get("dividendYieldPct", 0.0)),
			I18n.t("company.marketCap"), SmaFormat.compact(float(live_fin.get("marketCap", 0.0))),
		]
		if raw_pe != null and float(raw_pe) > 0.0 and SmaAcademy.has_license(game.academy, "analyst"):
			var percentile := _peer_pe_percentile(ticker, String(company.get("sector", "")), float(raw_pe))
			if percentile >= 0:
				_profile_label.text += " · " + I18n.t("license.peRank", {"pct": percentile})
	else:
		var financials: Dictionary = company.get("financials", {})
		var dividend_yield := float(financials.get("dividendPerShare", 0.0)) / maxf(0.01, last) * 100.0
		var live_cap := float(company.get("sharesOutstanding", company.get("shares", 0.0))) * last
		if live_cap <= 0.0:
			live_cap = float(company.get("marketCap", 0.0))
		_profile_label.text = "%s %.2f%% · %s %s" % [
			I18n.t("company.dividendYield"), dividend_yield,
			I18n.t("company.marketCap"), SmaFormat.compact(live_cap),
		]
	var sensitivity := SmaIndustry.sector_sensitivity(String(company.get("sector", "")))
	_sensitivity_label.text = "%s · %s / %s / %s" % [
		I18n.t("exchange.macroSensitivity"),
		_signed_num(float(sensitivity["growth"])),
		_signed_num(float(sensitivity["rates"])),
		_signed_num(float(sensitivity["energy"])),
	]
	if SmaAcademy.has_license(game.academy, "hedge"):
		var rate_sensitivity := float(sensitivity["rates"])
		var hint := "license.ratesHeadwind" if rate_sensitivity < 0.0 else "license.ratesTailwind"
		_sensitivity_label.text += " · " + I18n.t(hint)
	_update_quote_numbers(quote)
	if _order_type == "limit" and _ticket_ticker != ticker:
		_limit.set_value_no_signal(maxf(0.01, SmaFormat.round_to(last, 2)))
	var ticker_changed := _ticket_ticker != ticker
	_ticket_ticker = ticker
	if _order_type == "stop" and _stop_ticker != ticker:
		_reset_stop_price()
	if ticker_changed:
		_position_key = ""
		_indicator_cache_key = ""
		_ticker_news_key = ""
	var drawings: Dictionary = game.chart_drawings_for(ticker)
	if _drawings_ticker != ticker or drawings != _synced_drawings:
		_chart.set_user_drawings(drawings.get("hlines", []), drawings.get("trendlines", []))
		_drawings_ticker = ticker
		_synced_drawings = drawings
	_vwap_toggle.disabled = _timeframe not in ["1m", "5m", "15m"]
	_update_tool_gates()
	_update_book(ticker)
	_update_chart(ticker)
	_update_indicators(ticker, last)
	_update_position(ticker)
	_update_orders()
	_update_ticker_news(ticker)
	_update_available()
	_update_estimate()
	_update_oco(ticker, last)
	_sync_books()


func _peer_pe_percentile(ticker: String, sector: String, own_pe: float) -> int:
	var count := 0
	var lower := 0.0
	for peer: String in game.exchange.state["companies"]:
		var entry: Dictionary = game.exchange.state["companies"][peer]
		if peer == ticker or entry.get("delisted", false) or entry.get("isEtf", false) \
				or entry.get("company", {}).get("sector") != sector:
			continue
		var valuation := SmaFundamentals.live_valuation(peer, float(entry["last"]), game.get_day(),
			float(entry.get("splitFactor", 1.0)))
		var pe: Variant = valuation.get("pe")
		if pe == null or float(pe) <= 0.0:
			continue
		count += 1
		if is_equal_approx(float(pe), own_pe):
			lower += 0.5
		elif float(pe) < own_pe:
			lower += 1.0
	return int(roundf(100.0 * lower / count)) if count > 0 else -1


func _update_quote_numbers(quote: Dictionary) -> void:
	var last := float(quote.get("last", 0.0))
	var change := float(quote.get("changePct", 0.0))
	_last_label.text = SmaFormat.money(last)
	_change_label.text = SmaFormat.pct(change)
	_change_label.add_theme_color_override("font_color", SmaKit.value_color(change))
	_stat_labels["high"].text = SmaFormat.money(float(quote.get("high", 0.0)))
	_stat_labels["low"].text = SmaFormat.money(float(quote.get("low", 0.0)))
	_stat_labels["bid"].text = _price_text(quote.get("bid", null))
	_stat_labels["ask"].text = _price_text(quote.get("ask", null))
	_stat_labels["volume"].text = SmaFormat.compact(float(quote.get("volume", 0)))
	if _reason_label != null and game != null and game.exchange != null:
		var sym := String(quote.get("ticker", game.selected_ticker))
		_reason_label.text = SmaKit.format_attribution(game.exchange.state, sym)
		_reason_label.add_theme_color_override("font_color",
			SmaUiTheme.GOLD if absf(change) >= 0.25 else SmaUiTheme.MUTED)
		if _earnings_badge_label != null:
			var cur_day: int = int(game.get_day())
			var next_er := SmaEarnings.next_for_ticker(sym, cur_day)
			if next_er.is_empty():
				_earnings_badge_label.visible = false
			else:
				_earnings_badge_label.visible = true
				var d_left := int(next_er["daysUntil"])
				var period := String(next_er["periodLabel"])
				if d_left == 0:
					_earnings_badge_label.text = I18n.t("trade.earningsTodayBadge", {"period": period})
					_earnings_badge_label.add_theme_color_override("font_color", SmaUiTheme.WARNING)
				elif d_left <= 8:
					_earnings_badge_label.text = I18n.t("trade.earningsSoonBadge", {
						"period": period, "days": d_left,
					})
					_earnings_badge_label.add_theme_color_override("font_color", SmaUiTheme.WARNING)
				else:
					_earnings_badge_label.text = I18n.t("trade.earningsNormalBadge", {
						"period": period, "days": d_left,
					})
					_earnings_badge_label.add_theme_color_override("font_color", SmaUiTheme.INFO)
			for action in SmaCorporate.upcoming_actions(game.exchange.state, sym):
				_earnings_badge_label.text += " · " + I18n.t("chart.scheduled", {
					"date": action["date"], "action": SmaCandleChart.event_description(action)})
		if _desk_sentiment_label != null:
			var perks: Dictionary = game.office_perks()
			if bool(perks.get("hasDeskSentiment", false)) and game.exchange.state["companies"].has(sym):
				var comp: Dictionary = game.exchange.state["companies"][sym]
				var fv := float(comp.get("fairValue", last))
				var gap := (fv - last) / maxf(0.01, last) * 100.0
				var tone_key := "trade.deskBull" if gap >= 4.0 else ("trade.deskBear" if gap <= -4.0 else "trade.deskNeutral")
				var sector := String(comp["company"].get("sector", ""))
				var sector_flow := float(game.exchange.state["sectorFactors"].get(sector, 0.0))
				var flow_key := "wallet.flowNeutral"
				if absf(sector_flow) >= 0.00045:
					flow_key = "wallet.flowIn" if sector_flow > 0.0 else "wallet.flowOut"
				_desk_sentiment_label.text = I18n.t("trade.deskSentiment", {
					"tone": I18n.t(tone_key),
					"gap": SmaFormat.pct(gap, 1),
					"sector": SmaKit.sector_label(sector), "flow": I18n.t(flow_key),
				})
				_desk_sentiment_label.add_theme_color_override("font_color",
					SmaKit.value_color(gap) if absf(gap) >= 4.0 else SmaUiTheme.ACCENT)
				_desk_sentiment_label.visible = true
			else:
				_desk_sentiment_label.visible = false
	_update_risk_sizer(false)


func _update_ticker_news(ticker: String) -> void:
	if _ticker_news_box == null or game == null or game.exchange == null:
		return
	var seq := int(game.exchange.state.get("newsSeq", 0))
	var cur_day: int = int(game.get_day())
	var nkey := "%s|%d|%d" % [ticker, cur_day, seq]
	if nkey == _ticker_news_key:
		return
	_ticker_news_key = nkey
	SmaKit.clear_children(_ticker_news_box)
	if game.has_opening_desk() and ticker == SmaEarnings.OPENING_PREVIEW_TICKER \
			and cur_day < SmaEarnings.OPENING_PREVIEW_DAY:
		var preview := SmaKit.label(I18n.t("desk.previewDetail", {
			"date": SmaCalendar.iso_date(SmaEarnings.OPENING_PREVIEW_DAY),
		}), 11, SmaUiTheme.ACCENT)
		preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_ticker_news_box.add_child(preview)
	var all_news: Array = game.news_items()
	var matched: Array = []
	for idx in range(all_news.size() - 1, -1, -1):
		var item: Dictionary = all_news[idx]
		if String(item.get("ticker", "")) == ticker:
			matched.append(item)
			if matched.size() >= 3:
				break
	if matched.size() < 2 and not SmaEtfs.is_etf(ticker):
		var q_prev := SmaFundamentals.latest_quarter(cur_day, ticker)
		var hist_ev := SmaEarnings.historical_event(ticker, q_prev,
			String(game.exchange.state.get("seed", "sim-exchange-v1")))
		if not hist_ev.is_empty() and int(hist_ev.get("day", 999)) <= cur_day:
			var dup := false
			for m in matched:
				if String(m.get("kind", "")) == "earnings" and int(m.get("day", -999)) == int(hist_ev["day"]):
					dup = true
					break
			if not dup:
				matched.append(hist_ev)
	if matched.is_empty():
		_ticker_news_box.add_child(SmaKit.muted(I18n.t("trade.tickerNewsEmpty"), 11))
		return
	var company_name := String(SmaCompanyCatalog.get_company(ticker).get("name", ticker))
	for item in matched:
		var item_day := int(item.get("day", -1))
		var item_pct := float(item.get("pct", 0.0))
		if item_day == cur_day and absf(item_pct) >= 1.5:
			var c_who := "su_he" if item_pct <= -4.0 else ("chen_xi" if item_pct >= 0.0 else "zhou_heng")
			var c_mood := "crisis" if item_pct <= -4.0 else ("praise" if item_pct >= 2.0 else "focus")
			var c_key := "trade.catalyst.surge" if item_pct >= 0.0 else "trade.catalyst.drop"
			var pulse := SmaKit.coach_strip(c_who, c_mood, I18n.t(c_key, {
				"ticker": ticker,
				"pct": SmaFormat.pct(item_pct, 1),
			}), 32)
			pulse.name = "TradeCatalystPulse"
			_ticker_news_box.add_child(pulse)
			break
	for item in matched:
		var pct := float(item.get("pct", 0.0))
		var tkey := "news.template.%s" % String(item.get("template", ""))
		var headline := I18n.t(tkey, {
			"company": company_name,
			"pct": SmaFormat.num(absf(pct), 1) + "%",
			"period": String(item.get("periodLabel", "")),
			"eps": SmaFormat.num(float(item.get("eps", 0.0)), 2),
			"expected": SmaFormat.num(float(item.get("expectedEps", 0.0)), 2),
			"surprise": SmaFormat.pct(float(item.get("surprisePct", 0.0)), 1),
		})
		var line := SmaKit.label("[%s · %s] %s" % [
			SmaCalendar.iso_date(int(item.get("day", 0))),
			SmaFormat.pct(pct, 1),
			headline,
		], 11, SmaKit.value_color(pct) if absf(pct) >= 1.5 else SmaUiTheme.MUTED)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_ticker_news_box.add_child(line)


func _update_tool_gates() -> void:
	if game == null:
		return
	var limit_ok: bool = game.academy_is_tool_unlocked("order.limit")
	var stop_ok: bool = game.academy_is_tool_unlocked("order.stop")
	var short_ok: bool = game.academy_is_tool_unlocked("trade.short")
	if _limit_type_button != null:
		_limit_type_button.disabled = not limit_ok
		_limit_type_button.tooltip_text = "" if limit_ok else game.seat_tool_unlock_hint("order.limit")
	for key in ["stop", "trailing"]:
		var btn: Button = _type_buttons.get(key)
		if btn != null:
			btn.disabled = not stop_ok
			btn.tooltip_text = "" if stop_ok else game.seat_tool_unlock_hint("order.stop")
	var short_btn: Button = _side_buttons.get("short")
	if short_btn != null:
		short_btn.disabled = not short_ok
		short_btn.tooltip_text = "" if short_ok else game.seat_tool_unlock_hint("trade.short")
	if _limit_hint != null:
		var hints: Array[String] = []
		if not limit_ok:
			hints.append(game.seat_tool_unlock_hint("order.limit"))
		elif not short_ok or not stop_ok:
			hints.append(I18n.t("trade.toolsProgressiveHint"))
		_limit_hint.visible = not hints.is_empty()
		_limit_hint.text = " · ".join(hints)
		_limit_hint.tooltip_text = _limit_hint.text
	if not limit_ok and _order_type == "limit":
		_order_type = "market"
		_limit_row.visible = false
		for key in _type_buttons:
			_type_buttons[key].set_pressed_no_signal(key == _order_type)
	if not stop_ok and (_order_type == "stop" or _order_type == "trailing"):
		_order_type = "market"
		_stop_row.visible = false
		_trail_row.visible = false
		for key in _type_buttons:
			_type_buttons[key].set_pressed_no_signal(key == _order_type)
	if not short_ok and _side == "short":
		_side = "buy"
		for key in _side_buttons:
			_side_buttons[key].set_pressed_no_signal(key == _side)


func on_tick() -> void:
	if game == null or not game.started or game.exchange == null:
		return
	var ticker: String = game.selected_ticker
	if ticker != _ticket_ticker:
		refresh("selection")
		return
	var quote: Dictionary = game.exchange.quote(ticker)
	_update_quote_numbers(quote)
	_update_book(ticker)
	_update_chart(ticker)
	_update_position(ticker)
	_update_orders()
	_update_available()
	_update_estimate()
	_sync_books()


func capture_draft() -> Dictionary:
	if not game.started or _ticket_ticker.is_empty():
		return {}
	var values: Array = []
	for field in _draft_fields(not _oco_key.is_empty()):
		values.append([field.value, field.get_line_edit().text])
	return {"ticker": _ticket_ticker, "side": _side, "type": _order_type,
		"ocoKey": _oco_key, "values": values}


func restore_draft(draft: Dictionary) -> void:
	if draft.get("ticker") != _ticket_ticker or not draft.has("values"):
		return
	var side: String = draft["side"]
	var order_type: String = draft["type"]
	if order_type == "limit" and _limit_type_button.disabled:
		order_type = "market"
	if order_type in ["stop", "trailing"] and _type_buttons.get("stop") != null \
			and _type_buttons["stop"].disabled:
		order_type = "market"
	if side == "short" and _side_buttons.get("short") != null and _side_buttons["short"].disabled:
		side = "buy"
	for button in _side_group.get_buttons():
		button.set_pressed_no_signal(button.text == I18n.t("trade.%s" % side))
	for button in _type_group.get_buttons():
		button.set_pressed_no_signal(button.text == I18n.t("trade.%s" % order_type))
	_on_side(side)
	_on_type(order_type)
	var fields := _draft_fields(not _oco_key.is_empty() and draft["ocoKey"] == _oco_key)
	var values: Array = draft["values"]
	for index in fields.size():
		var field := fields[index]
		field.set_value_no_signal(values[index][0])
		field.get_line_edit().text = values[index][1]
		field.apply()
	_update_estimate()


func _draft_fields(include_oco: bool) -> Array[SpinBox]:
	var fields: Array[SpinBox] = [_qty, _limit, _stop_price, _trail_pct]
	if include_oco:
		fields.append_array([_oco_qty, _oco_tp, _oco_stop])
	return fields


func _set_empty(empty: bool) -> void:
	var hint: Control = get_node_or_null("EmptyHint")
	for child in get_children():
		if child.name == "EmptyHint":
			continue
		child.visible = not empty
	if empty and hint == null:
		var label := SmaKit.muted(I18n.t("trade.no_selection"))
		label.name = "EmptyHint"
		label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		add_child(label)
	elif hint != null:
		hint.visible = empty


func _price_text(value: Variant) -> String:
	return SmaFormat.num(float(value), 2) if value != null else "—"


func _update_book(ticker: String) -> void:
	var depth_unlocked: bool = game.origin_traits().depth or game.academy_is_tool_unlocked("market.depth")
	var levels := 5 if depth_unlocked else 1
	var animate: bool = _book_ticker == ticker and not game.settings.get("reducedMotion", false) \
		and DisplayServer.get_name() != "headless"
	_book_ticker = ticker
	_imbalance_label.visible = depth_unlocked
	_imbalance_bar.visible = depth_unlocked
	if depth_unlocked:
		var imbalance: Dictionary = game.order_book_imbalance(ticker)
		_imbalance_bar.has_depth = int(imbalance["bidVol"]) + int(imbalance["askVol"]) > 0
		_imbalance_bar.ratio = float(imbalance["ratio"])
		_imbalance_bar.queue_redraw()
		var bid_pct := roundi(_imbalance_bar.ratio * 100.0)
		_imbalance_label.text = I18n.t("trade.tape.imbalance", {"bid": bid_pct,
			"ask": 100 - bid_pct if _imbalance_bar.has_depth else 0})
	_update_time_and_sales(ticker)
	var book: Dictionary = game.exchange.get_book(ticker, levels)
	var asks: Array = book.get("asks", [])
	var bids: Array = book.get("bids", [])
	if not asks.is_empty() and not bids.is_empty():
		var best_ask := float(asks[0]["price"])
		var best_bid := float(bids[0]["price"])
		_book_meta.text = "%s %s · %s %s" % [
			I18n.t("trade.spread"), SmaFormat.num(best_ask - best_bid, 2),
			I18n.t("trade.mid"), SmaFormat.num((best_ask + best_bid) * 0.5, 2),
		]
	else:
		_book_meta.text = ""
	var max_size := 1.0
	for entry in asks:
		max_size = maxf(max_size, float(entry.get("size", 0.0)))
	for entry in bids:
		max_size = maxf(max_size, float(entry.get("size", 0.0)))
	for index in _book_rows.size():
		var pair: Dictionary = _book_rows[index]
		var ask_item: Dictionary = pair["ask"]
		var bid_item: Dictionary = pair["bid"]
		var show_ask := depth_unlocked or index == _book_rows.size() - 1
		var show_bid := depth_unlocked or index == 0
		ask_item["container"].visible = show_ask
		bid_item["container"].visible = show_bid
		var ask_index := asks.size() - 1 - index if depth_unlocked else 0
		var ask: Dictionary = asks[ask_index] if show_ask and ask_index >= 0 and ask_index < asks.size() else {}
		var bid: Dictionary = bids[index] if show_bid and index < bids.size() else {}
		_update_book_level(ask_item, ask, max_size, SmaUiTheme.NEGATIVE, animate)
		_update_book_level(bid_item, bid, max_size, SmaUiTheme.POSITIVE, animate)
	if _book_depth_hint != null:
		_book_depth_hint.visible = not depth_unlocked
		if not depth_unlocked:
			_book_depth_hint.text = game.seat_tool_unlock_hint("market.depth")


func _update_book_level(row: Dictionary, level: Dictionary, max_size: float,
		color: Color, animate: bool) -> void:
	var price := float(level.get("price", 0.0))
	var volume := float(level.get("size", 0.0))
	var changed: bool = price != row["value"] or volume != row["volume"]
	row["value"] = price
	row["volume"] = volume
	row["price"].text = SmaFormat.num(price, 2) if price > 0.0 else "—"
	row["size"].text = SmaFormat.quantity(volume) if price > 0.0 else "—"
	row["bar"].anchor_right = clampf(volume / max_size, 0.04, 1.0) if price > 0.0 else 0.0
	var style: StyleBoxFlat = row["style"]
	if not animate or changed:
		if row["pulse"] is Tween and row["pulse"].is_valid():
			row["pulse"].kill()
		style.bg_color = Color.TRANSPARENT
		if animate and price > 0.0:
			style.bg_color = Color(color, 0.22)
			var tween: Tween = row["container"].create_tween()
			tween.tween_property(style, "bg_color", Color.TRANSPARENT, 0.35)
			row["pulse"] = tween


func _update_chart(ticker: String) -> void:
	var candles: Array = game.exchange.get_candles(ticker, _timeframe)
	_start_chart.visible = candles.is_empty() and game.paused
	_start_chart.disabled = game.is_story_paused() or game.is_fast_forwarding()
	var title := "%s · %s" % [ticker, _timeframe]
	if _timeframe == "1m":
		var second := int(game.exchange.state["second"]) % 60
		title += " · " + I18n.t("chart.referenceQuote")
		title += " · " + I18n.t("chart.nextMinute", {"seconds": 60 - second})
	_chart.set_candles(candles, _timeframe, title)
	_compare_toggle.disabled = ticker == "MKT"
	var compare: Array = game.exchange.get_candles("MKT", _timeframe) \
		if ticker != "MKT" and _compare_toggle.button_pressed else []
	_chart.set_compare_series(compare, "MKT")
	var cat_key := "%s|%d|%d|%d" % [
		ticker,
		int(game.exchange.state.get("dayIndex", 0)),
		int(game.exchange.state.get("newsSeq", 0)),
		int(game.exchange.state.get("corporateActions", []).size()),
	]
	cat_key += "|%s|%s|%d" % [_timeframe, game.exchange.get_instance_id(),
		game.exchange.state["account"].get("dividends", []).size()]
	if cat_key != _catalyst_cache_key:
		_chart.set_event_markers(SmaCorporate.daily_events(game.exchange.state, ticker) if _timeframe == "1D" else [])
		_catalyst_cache_key = cat_key
		_chart.set_candle_notes(SmaKit.format_candle_catalysts(game.exchange.state, ticker))
	var account: Dictionary = game.exchange.state["account"]
	if game.active_trade_book=="mandate": account = game.mandate
	if game.active_trade_book=="fund": account = game.fund.account
	var markers: Array = []
	for trade in account.get("trades", []):
		if String(trade.get("ticker", "")) == ticker:
			markers.append(trade)
	_chart.set_trade_markers(markers)
	var long_cost := 0.0
	var short_cost := 0.0
	var position: Dictionary = account.get("positions", {}).get(ticker, {})
	if int(position.get("qty", 0)) > 0:
		long_cost = float(position.get("avgCost", 0.0))
	var short_position: Dictionary = account.get("shorts", {}).get(ticker, {})
	if int(short_position.get("qty", 0)) > 0:
		short_cost = float(short_position.get("avgPrice", 0.0))
	if game.active_trade_book=="fund" and position.get("qty",0)<0:
		short_cost = position.avgCost
	_chart.set_position_cost(long_cost, short_cost)
	_chart.set_price_lines(_collect_price_lines(ticker))


func _collect_price_lines(ticker: String) -> Array:
	var lines: Array = []
	for alert in game.price_alerts():
		if bool(alert.get("active", false)) and String(alert.get("ticker", "")) == ticker:
			var side := String(alert.get("side", "above"))
			var tag := I18n.t("alerts.above" if side == "above" else "alerts.below")
			lines.append({
				"price": float(alert.get("price", 0.0)),
				"label": "⚑ %s" % tag,
				"color": SmaUiTheme.INFO,
			})
	if game.active_trade_book!="personal":
		var ledger: Dictionary = game.fund if game.active_trade_book=="fund" else game.mandate
		for o in ledger.pendingOrders:
			if o.ticker==ticker:
				lines.append({"price":o.price,"label":I18n.t("trade."+o.type),"color":SmaUiTheme.GOLD})
		return lines
	for order in game.exchange.open_order_rows("player"):
		if String(order.get("ticker", "")) != ticker:
			continue
		var order_type := String(order.get("type", ""))
		var price := 0.0
		if order_type == "limit" and order.get("limitPrice") != null:
			price = float(order["limitPrice"])
		elif order.get("stopPrice") != null:
			price = float(order["stopPrice"])
		if price <= 0.0:
			continue
		var is_buy := String(order.get("side", "")) in ["buy", "cover"]
		lines.append({
			"price": price,
			"orderId": String(order["id"]),
			"draggable": game.exchange.order_price_editable(order),
			"label": "%s %s" % [I18n.t("trade.%s" % String(order.get("side", "buy"))),
				I18n.t("trade.%s" % order_type) if I18n.has_key("trade.%s" % order_type) else order_type],
			"color": SmaUiTheme.POSITIVE if is_buy else SmaUiTheme.NEGATIVE,
		})
	return lines


func _on_range(count: int) -> void:
	if _chart == null:
		return
	_chart.set_visible_count(count)
	for value in _range_buttons.keys():
		_range_buttons[value].button_pressed = int(value) == int(count)


func _on_chart_range_changed(count: int) -> void:
	for value in _range_buttons.keys():
		_range_buttons[value].button_pressed = int(value) == int(count)


func _on_subpane(mode: String) -> void:
	if _chart != null:
		_chart.set_subpane_mode(mode)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.alt_pressed \
			or not (key.ctrl_pressed or key.meta_pressed) or key.keycode not in [KEY_ENTER, KEY_KP_ENTER]:
		return
	if not is_visible_in_tree() or game == null or not game.started \
			or _submit_button == null or not _submit_button.is_visible_in_tree():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit or focus is SpinBox:
		return
	var main := get_tree().get_first_node_in_group("main") as SmaMain
	if main != null and main.trade_shortcuts_blocked():
		return
	_submit()
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not is_visible_in_tree() or _chart == null or game == null or not game.started:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.alt_pressed:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit or focus is SpinBox:
		return
	var main := get_tree().get_first_node_in_group("main") as SmaMain
	if main != null and main.trade_shortcuts_blocked():
		return
	if key.ctrl_pressed or key.meta_pressed:
		return
	if game.active_trade_book!="personal" and key.keycode not in [KEY_BRACKETLEFT,KEY_BRACKETRIGHT]:
		return
	match key.keycode:
		KEY_BRACKETLEFT:
			game.cycle_trade_ticker(-1)
		KEY_BRACKETRIGHT:
			game.cycle_trade_ticker(1)
		KEY_L:
			if not game.academy_is_tool_unlocked("order.limit"):
				return
			_on_type("market" if _order_type == "limit" else "limit")
		KEY_ESCAPE:
			if _chart.tool_mode == "pan" and _chart._trend_start.is_empty():
				return
			for button: Button in _tool_buttons.values():
				button.set_pressed_no_signal(false)
			_chart.set_tool_mode("pan")
		KEY_B:
			_on_side("buy")
		KEY_S:
			_on_side("sell")
		_:
			return
	get_viewport().set_input_as_handled()


func _on_chart_tool_toggled(pressed: bool, tid: String) -> void:
	if _chart == null:
		return
	if pressed:
		for other_id in _tool_buttons.keys():
			if String(other_id) != tid:
				_tool_buttons[other_id].set_pressed_no_signal(false)
		_chart.set_tool_mode(tid)
	else:
		var any_on := false
		for other_id in _tool_buttons.keys():
			if bool(_tool_buttons[other_id].button_pressed):
				any_on = true
		if not any_on:
			_chart.set_tool_mode("pan")


func _on_clear_chart_lines() -> void:
	if _chart != null:
		_chart.clear_user_drawings()


func _on_user_drawings_changed(lines: Array, trends: Array) -> void:
	if game != null and not _drawings_ticker.is_empty():
		game.set_chart_drawings(_drawings_ticker, lines, trends)
		_synced_drawings = game.chart_drawings_for(_drawings_ticker)


func _on_chart_order_reprice(order_id: String, price: float) -> void:
	if game.active_trade_book!="personal": return
	var result: Dictionary = game.modify_order_price(order_id, price)
	if bool(result.get("ok", false)):
		_set_ticket_feedback(I18n.t("chart.orderRepriced", {"order": order_id, "price": SmaFormat.money(price)}))
		_feedback.add_theme_color_override("font_color", SmaUiTheme.INFO)
	else:
		_set_ticket_feedback(I18n.error_text(String(result["error"])))
		_feedback.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)


func _on_chart_price_action(price: float, action: String) -> void:
	if game == null:
		return
	var p := SmaFormat.round_to(maxf(0.01, price), 2)
	if action == "alert":
		var ticker: String = game.selected_ticker
		var last := float(game.exchange.quote(ticker)["last"])
		if not is_finite(price) or price < 0.01 or price > 1000000.0:
			game.toast(I18n.t("alerts.invalidPrice"))
			return
		if p == SmaFormat.round_to(last, 2):
			game.toast(I18n.t("alerts.atMarket"))
			return
		var side := "above" if p > last else "below"
		var result: Dictionary = game.add_price_alert(ticker, side, p)
		if result["ok"]:
			game.toast(ticker + " · " + I18n.t("alerts.added", {
				"direction": I18n.t("alerts." + side), "price": SmaFormat.money(p)}))
		else:
			game.toast(I18n.t(result["error"]))
		return
	if game.active_trade_book!="personal":
		_institution.prefill(p,action)
		_select_mobile_tab("order")
		return
	if action == "limit_buy" or action == "limit_sell":
		if not bool(game.academy_is_tool_unlocked("order.limit")):
			_set_ticket_feedback(I18n.t("error.order.limitLocked"))
			_feedback.add_theme_color_override("font_color", SmaUiTheme.WARNING)
			return
		_on_side("buy" if action == "limit_buy" else "sell")
		_on_type("limit")
		_limit.value = p
		_select_mobile_tab("order")
		_update_estimate()
		_set_ticket_feedback(I18n.t("chart.prefilledOrder", {
			"side": I18n.t("trade.%s" % ("buy" if action == "limit_buy" else "sell")),
			"type": I18n.t("trade.limit"),
			"price": SmaFormat.money(p),
		}))
		_feedback.add_theme_color_override("font_color", SmaUiTheme.INFO)
	elif action == "stop_sell":
		if not bool(game.academy_is_tool_unlocked("order.stop")):
			_set_ticket_feedback(I18n.t("error.order.stopLocked"))
			_feedback.add_theme_color_override("font_color", SmaUiTheme.WARNING)
			return
		_on_side("sell")
		_on_type("stop")
		_stop_price.value = p
		_select_mobile_tab("order")
		_update_estimate()
		_set_ticket_feedback(I18n.t("chart.prefilledOrder", {
			"side": I18n.t("trade.sell"),
			"type": I18n.t("trade.stop"),
			"price": SmaFormat.money(p),
		}))
		_feedback.add_theme_color_override("font_color", SmaUiTheme.INFO)


func _update_indicators(ticker: String, last: float) -> void:
	if _indicators_card == null:
		return
	_indicators_card.visible = String(game.settings.get("layout", "beginner")) == "advanced"
	if not _indicators_card.visible:
		return
	var daily: Array = game.exchange.get_candles(ticker, "1D")
	var cache_key := "%s|%d|%d|%.2f" % [ticker, game.get_day(), daily.size(), last]
	if cache_key == _indicator_cache_key:
		return
	_indicator_cache_key = cache_key
	var snapshot := SmaIndicators.snapshot(daily, last)
	if snapshot.is_empty():
		for key in _indicator_labels.keys():
			_indicator_labels[key].text = "—"
		return
	var sma20 := float(snapshot["sma20"])
	var sma50 := float(snapshot["sma50"])
	var rsi14 := float(snapshot["rsi14"])
	var volatility := float(snapshot["volatility"])
	var drawdown := float(snapshot["drawdown"])
	_indicator_labels["sma20"].text = "—" if is_nan(sma20) else SmaFormat.money(sma20)
	_indicator_labels["sma50"].text = "—" if is_nan(sma50) else SmaFormat.money(sma50)
	_indicator_labels["rsi14"].text = "—" if is_nan(rsi14) else SmaFormat.num(rsi14, 1)
	var trend := String(snapshot["trend"])
	var trend_key := "trade.trendUnknown"
	var trend_color := SmaUiTheme.MUTED
	if trend == "up":
		trend_key = "trade.trendUp"
		trend_color = SmaUiTheme.POSITIVE
	elif trend == "down":
		trend_key = "trade.trendDown"
		trend_color = SmaUiTheme.NEGATIVE
	elif trend == "flat":
		trend_key = "trade.trendFlat"
	_indicator_labels["trend"].text = I18n.t(trend_key)
	_indicator_labels["trend"].add_theme_color_override("font_color", trend_color)
	_indicator_labels["volatility"].text = "—" if is_nan(volatility) \
		else SmaFormat.pct_plain(volatility, 1)
	_indicator_labels["drawdown"].text = "—" if is_nan(drawdown) \
		else SmaFormat.pct_plain(drawdown, 1)
	_indicator_labels["drawdown"].add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)


func _signed_num(value: float) -> String:
	return ("+" if value > 0.0 else "") + SmaFormat.num(value, 2)


func _update_position(ticker: String) -> void:
	var long_position: Dictionary = game.exchange.state["account"]["positions"].get(ticker, {})
	var short_position: Dictionary = game.exchange.state["account"]["shorts"].get(ticker, {})
	var manual_qty: int = game.manual_available_shares(ticker)
	var manual_short: int = game.manual_available_short_shares(ticker)
	var key := "%s|%d|%.4f|%d|%.4f|%d|%d" % [
		ticker,
		int(long_position.get("qty", 0)), float(long_position.get("avgCost", 0.0)),
		int(short_position.get("qty", 0)), float(short_position.get("avgPrice", 0.0)),
		manual_qty, manual_short,
	]
	var quote: Dictionary = game.exchange.quote(ticker)
	var last := float(quote.get("last", 0.0))
	key += "|%s|%d|%d" % [game.exchange.is_trading_halted(ticker), game.get_day(), game.exchange.get_instance_id()]
	if key == _position_key:
		_update_position_pnl_live(ticker, last)
		return
	_position_key = key
	_position_pnl_labels.clear()
	SmaKit.clear_children(_position_box)
	if long_position.is_empty() and short_position.is_empty():
		_position_box.add_child(SmaKit.muted(I18n.t("trade.no_position")))
		return
	if not long_position.is_empty():
		var qty := int(long_position["qty"])
		var avg := float(long_position["avgCost"])
		var unrealized := (last - avg) * qty
		var row := SmaKit.data_row([
			I18n.t("trade.buy"), SmaFormat.quantity(qty), SmaFormat.num(avg, 2),
			SmaFormat.signed_money(unrealized),
		], [0.9, 0.8, 0.9, 1.2], [SmaUiTheme.POSITIVE, SmaUiTheme.TEXT, SmaUiTheme.MUTED,
			SmaKit.value_color(unrealized)], [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT])
		_position_pnl_labels["long"] = row.get_child(3)
		_position_box.add_child(row)
		var actions := SmaKit.hbox(6)
		actions.add_child(SmaKit.hspacer())
		if manual_qty >= 2:
			var half_btn := SmaKit.button(I18n.t("trade.closeHalf"),
				_quick_close.bind("sell", int(floor(manual_qty / 2.0))))
			SmaKit.set_small_font(half_btn, 11)
			actions.add_child(half_btn)
		actions.add_child(_flatten_button(ticker, "sell", manual_qty))
		_position_box.add_child(actions)
	if not short_position.is_empty():
		var qty := int(short_position["qty"])
		var avg := float(short_position["avgPrice"])
		var unrealized := (avg - last) * qty
		var row := SmaKit.data_row([
			I18n.t("trade.short"), SmaFormat.quantity(qty), SmaFormat.num(avg, 2),
			SmaFormat.signed_money(unrealized),
		], [0.9, 0.8, 0.9, 1.2], [SmaUiTheme.NEGATIVE, SmaUiTheme.TEXT, SmaUiTheme.MUTED,
			SmaKit.value_color(unrealized)], [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT,
			HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT])
		_position_pnl_labels["short"] = row.get_child(3)
		_position_box.add_child(row)
		var actions := SmaKit.hbox(6)
		actions.add_child(SmaKit.hspacer())
		if manual_short >= 2:
			var half_btn := SmaKit.button(I18n.t("trade.closeHalf"),
				_quick_close.bind("cover", int(floor(manual_short / 2.0))))
			SmaKit.set_small_font(half_btn, 11)
			actions.add_child(half_btn)
		actions.add_child(_flatten_button(ticker, "cover", manual_short))
		_position_box.add_child(actions)
	if _mobile_layout:
		SmaKit.set_touch_targets(_position_box, true)


func _update_position_pnl_live(ticker: String, last: float) -> void:
	var long_position: Dictionary = game.exchange.state["account"]["positions"].get(ticker, {})
	if not long_position.is_empty() and _position_pnl_labels.has("long"):
		var lbl: Label = _position_pnl_labels["long"]
		if is_instance_valid(lbl):
			var unrealized := (last - float(long_position["avgCost"])) * int(long_position["qty"])
			lbl.text = SmaFormat.signed_money(unrealized)
			lbl.add_theme_color_override("font_color", SmaKit.value_color(unrealized))
	var short_position: Dictionary = game.exchange.state["account"]["shorts"].get(ticker, {})
	if not short_position.is_empty() and _position_pnl_labels.has("short"):
		var lbl: Label = _position_pnl_labels["short"]
		if is_instance_valid(lbl):
			var unrealized := (float(short_position["avgPrice"]) - last) * int(short_position["qty"])
			lbl.text = SmaFormat.signed_money(unrealized)
			lbl.add_theme_color_override("font_color", SmaKit.value_color(unrealized))


func _order_price_summary(order: Dictionary) -> String:
	var order_type := String(order.get("type", ""))
	if order_type == "limit" and order.get("limitPrice") != null:
		return "@%s" % SmaFormat.money(float(order["limitPrice"]))
	if order_type == "trailing":
		var pct := float(order.get("trailPct", 0.0)) * 100.0
		var stop_v: Variant = order.get("stopPrice")
		if stop_v != null:
			return "-%.1f%% (%s)" % [pct, SmaFormat.money(float(stop_v))]
		return "-%.1f%%" % pct
	if order.get("stopPrice") != null:
		return "@%s" % SmaFormat.money(float(order["stopPrice"]))
	return ""


func _update_orders() -> void:
	var orders: Array = game.exchange.open_order_rows("player")
	var key_parts: Array[String] = []
	for order in orders:
		key_parts.append("%s:%s:%s:%s:%s" % [order.get("id", ""), order.get("status", ""),
			order.get("filledQty", 0), str(order.get("stopPrice", "")), str(order.get("limitPrice", ""))])
	var key := "|".join(key_parts)
	if key == _orders_key:
		return
	_orders_key = key
	SmaKit.clear_children(_orders_box)
	_order_buttons.clear()
	if orders.is_empty():
		_orders_box.add_child(SmaKit.muted(I18n.t("trade.no_orders")))
		return
	for order in orders:
		var row := SmaKit.hbox(6)
		var side_key := "trade.%s" % String(order.get("side", "buy"))
		var side_label := I18n.t(side_key) if I18n.has_key(side_key) else String(order.get("side", ""))
		var type_key := "trade.%s" % String(order.get("type", "market"))
		var type_label := I18n.t(type_key) if I18n.has_key(type_key) else String(order.get("type", ""))
		var price_text := _order_price_summary(order)
		var label := "%s %s %s %s · %s/%s" % [
			String(order.get("ticker", "")),
			side_label,
			type_label,
			price_text,
			SmaFormat.quantity(float(order.get("filledQty", 0))),
			SmaFormat.quantity(float(order.get("qty", 0))),
		]
		row.add_child(SmaKit.cell(label.strip_edges(), 1.0, HORIZONTAL_ALIGNMENT_LEFT, SmaUiTheme.MUTED, 11))
		var cancel := SmaKit.button(I18n.t("trade.cancel"), _cancel.bind(String(order.get("id", ""))))
		SmaKit.set_small_font(cancel, 11)
		row.add_child(cancel)
		_orders_box.add_child(row)
	if _mobile_layout:
		SmaKit.set_touch_targets(_orders_box, true)


func _update_available() -> void:
	var cash: float = float(game.exchange.available_cash())
	var bp: float = game.effective_buying_power()
	var suffix := "" if game.academy_is_tool_unlocked("trade.margin") \
		else " (%s)" % I18n.t("trade.cashAccount")
	_available_label.text = "%s %s · %s %s%s" % [
		I18n.t("trade.available_cash"), SmaFormat.money(cash),
		I18n.t("trade.buying_power"), SmaFormat.money(bp),
		suffix,
	]
	var ticker := String(game.selected_ticker)
	var company: Dictionary = game.exchange.company(ticker)
	var quote: Dictionary = game.exchange.quote(ticker)
	if _short_info_label != null:
		var has_short := int(game.exchange.state["account"]["shorts"].get(ticker, {}).get("qty", 0)) > 0
		if _side in ["short", "cover"] or has_short:
			var borrow_rate := SmaMargin.current_borrow_fee(game.exchange.state, ticker) * 100.0
			var m_rate := SmaMargin.live_margin_rate(game.exchange.state) * 100.0
			var si_pct := SmaMargin.short_interest_pct(company, game.get_day(),
				String(game.exchange.state.get("seed", "sim-exchange-v1")))
			var tier_key := "trade.htbExtreme" if borrow_rate >= 25.0 \
				else ("trade.htbHard" if borrow_rate >= 10.0 else "trade.htbEasy")
			_short_info_label.text = I18n.t("trade.shortInfo", {
				"borrowRate": SmaFormat.pct_plain(borrow_rate, 1),
				"tier": I18n.t(tier_key),
				"shortInterest": SmaFormat.pct_plain(si_pct, 1),
				"marginRate": SmaFormat.pct_plain(m_rate, 1),
			})
			_short_info_label.add_theme_color_override("font_color",
				SmaKit.value_color(-1.0) if borrow_rate >= 25.0 else SmaUiTheme.GOLD)
			_short_info_label.visible = true
		else:
			_short_info_label.visible = false
	if _micro_warn_label != null:
		var s_mult := float(quote.get("spreadMult", 1.0))
		if s_mult >= 1.35:
			_micro_warn_label.text = I18n.t("trade.liquidityStressWarn", {
				"mult": SmaFormat.num(s_mult, 1),
			})
			_micro_warn_label.visible = true
		else:
			_micro_warn_label.visible = false


func _oco_spin_row(box: VBoxContainer, label_text: String, minimum: float,
		step: float) -> SpinBox:
	var row := SmaKit.hbox(8)
	row.add_child(SmaKit.label(label_text, 12, SmaUiTheme.MUTED))
	row.add_child(SmaKit.hspacer())
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = 1000000
	spin.step = step
	spin.custom_minimum_size.x = 130
	row.add_child(spin)
	box.add_child(row)
	return spin


## OCO exits only make sense for an open long or short. Quotes can carry two
## legs that reserve the same shares, so the card hides once both are working.
func _update_oco(ticker: String, last: float) -> void:
	if _oco_card == null:
		return
	var account: Dictionary = game.exchange.state["account"]
	var long_qty := int(account["positions"].get(ticker, {}).get("qty", 0))
	var short_qty := int(account["shorts"].get(ticker, {}).get("qty", 0))
	var action := "closeLong" if long_qty > 0 else "closeShort"
	var available: int = game.manual_available_shares(ticker) if long_qty > 0 \
		else game.manual_available_short_shares(ticker)
	_oco_card.visible = available > 0 and game.active_trade_book=="personal"
	if not _oco_card.visible:
		_oco_key = ""
		_oco_feedback.text = ""
		return
	var key := "%s|%s" % [ticker, action]
	if key != _oco_key:
		_oco_key = key
		_oco_action = action
		_oco_qty.max_value = float(available)
		_oco_qty.value = float(available)
		var take_profit := last * (1.1 if action == "closeLong" else 0.9)
		var stop := last * (0.9 if action == "closeLong" else 1.1)
		_oco_tp.value = maxf(0.01, SmaFormat.round_to(take_profit, 2))
		_oco_stop.value = maxf(0.01, SmaFormat.round_to(stop, 2))
		_oco_feedback.text = ""
	else:
		_oco_qty.max_value = float(available)
	var limit_ok: bool = game.academy_is_tool_unlocked("order.limit")
	var stop_ok: bool = game.academy_is_tool_unlocked("order.stop")
	var unlocked := limit_ok and stop_ok
	_oco_submit.disabled = not unlocked
	if not limit_ok:
		_oco_feedback.text = I18n.t("error.order.limitLocked")
		_oco_feedback.add_theme_color_override("font_color", SmaUiTheme.WARNING)
	elif not stop_ok:
		_oco_feedback.text = I18n.t("error.order.stopLocked")
		_oco_feedback.add_theme_color_override("font_color", SmaUiTheme.WARNING)
	elif _oco_feedback.text in [I18n.t("error.limitLocked"), I18n.t("error.order.stopLocked")]:
		_oco_feedback.text = ""


func _current_price() -> float:
	var ticker: String = game.selected_ticker
	var quote: Dictionary = game.exchange.quote(ticker)
	if _order_type == "limit":
		return _limit.value
	if _order_type == "stop":
		return _stop_price.value
	var buying := _side == "buy" or _side == "cover"
	var value: Variant = game.exchange.player_executable_price(ticker, "buy" if buying else "sell")
	return float(value) if value != null else float(quote.get("last", 0.0))


func _update_estimate() -> void:
	if _estimate_label == null or game == null or not game.started:
		return
	var price := _current_price()
	var value := price * _qty.value
	var fee := SmaFormat.round_to(value * float(game.exchange.fee_bps) / 10000.0, 2)
	_estimate_label.text = SmaFormat.money(value)
	_fee_label.text = SmaFormat.money(fee)
	if _weight_label != null and game.exchange != null:
		var equity: float = game.get_equity()
		var ticker: String = game.selected_ticker
		var held := int(game.exchange.state["account"]["positions"].get(ticker, {}).get("qty", 0))
		var short_held := int(game.exchange.state["account"]["shorts"].get(ticker, {}).get("qty", 0))
		var post_qty := held
		if _side == "buy":
			post_qty = held + int(_qty.value)
		elif _side == "sell":
			post_qty = maxi(0, held - int(_qty.value))
		elif _side == "short":
			post_qty = short_held + int(_qty.value)
		elif _side == "cover":
			post_qty = maxi(0, short_held - int(_qty.value))
		var pct := (float(post_qty) * price / equity * 100.0) if equity > 0.0 else 0.0
		_weight_label.text = I18n.t("trade.postWeight", {"pct": SmaFormat.pct_plain(pct, 1)})
		_weight_label.add_theme_color_override("font_color",
			SmaUiTheme.WARNING if pct > 25.0 else SmaUiTheme.DIM)
		if _risk_bar_host != null and _risk_ruler_label != null:
			var ratio := clampf(pct / 40.0, 0.0, 1.0)
			var bar_col := SmaUiTheme.NEGATIVE if pct > 30.0 else (SmaUiTheme.WARNING if pct > 20.0 else SmaUiTheme.POSITIVE)
			SmaKit.clear_children(_risk_bar_host)
			var bar := SmaKit.pressure_bar(ratio, bar_col, SmaUiTheme.BORDER)
			bar.name = "TradeRiskBar"
			_risk_bar_host.add_child(bar)
			var stop_gap := 0.05
			if _stop_price != null and _stop_row != null and _stop_row.visible and price > 0.0:
				stop_gap = clampf(absf(price - _stop_price.value) / price, 0.005, 0.5)
			var risk_amt := value * stop_gap
			var reward_amt := value * (stop_gap * 2.0)
			var nav_risk_pct := (risk_amt / equity * 100.0) if equity > 0.0 else 0.0
			_risk_ruler_label.text = I18n.t("trade.riskRuler", {
				"stopPct": SmaFormat.pct_plain(stop_gap * 100.0, 1),
				"risk": SmaFormat.money(risk_amt),
				"reward": SmaFormat.money(reward_amt),
				"navRisk": SmaFormat.pct_plain(nav_risk_pct, 1),
			})
			_risk_ruler_label.add_theme_color_override("font_color",
				SmaUiTheme.speaker_color(SmaUiTheme.NEGATIVE if nav_risk_pct >= 2.5 else SmaUiTheme.MUTED))
			if _chart != null and not _rr_active:
				var show_band := (_chart_ruler_on or (_stop_row != null and _stop_row.visible)) \
					and _side in ["buy", "short"] and price > 0.0 and _qty.value > 0
				if show_band:
					var dir := 1.0 if _side == "buy" else -1.0
					var sl_px := price * (1.0 - dir * stop_gap)
					var tp_px := price * (1.0 + dir * stop_gap * 2.0)
					_chart.set_rr_plan({
						"entry": price,
						"stop": maxf(0.01, sl_px),
						"target": maxf(0.01, tp_px),
						"stopPct": stop_gap * 100.0,
						"targetPct": stop_gap * 200.0,
						"rrRatio": 2.0,
					})
				elif not _chart.rr_plan.is_empty():
					_chart.set_rr_plan({})
		var order_w := (value / equity * 100.0) if (equity > 0.0 and _side in ["buy", "short"]) else 0.0
		_update_mindset_strip(order_w)


func _update_mindset_strip(order_weight_pct: float) -> void:
	if _mindset_strip == null or game == null or not game.started:
		return
	if game.sandbox_mode or game.daily_sprint_active or not game.has_method("mindset_summary"):
		_mindset_strip.visible = false
		_update_mindset_ticket("calm", false)
		return
	var ms: Dictionary = game.mindset_summary()
	var sid := String(ms.get("state", "calm"))
	_update_mindset_ticket(sid, SmaMindset.needs_confirmation(ms, order_weight_pct))
	var meta: Dictionary = ms.get("meta", {})
	var col := Color(String(meta.get("colorHex", "#60a5fa")))
	_mindset_strip.visible = true
	_mindset_strip.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, col, 3, false))
	_mindset_avatar.texture = SmaPixelArt.mindset_avatar(sid, 2)
	_mindset_label.text = "%s %s · %d" % [
		String(meta.get("badge", "●")),
		I18n.t(String(meta.get("titleKey", "mindset.state.calm.title"))),
		int(roundf(float(ms.get("composure", 72.0)))),
	]
	_mindset_label.add_theme_color_override("font_color", SmaUiTheme.speaker_color(col))
	var breath_ready := false
	for act: Dictionary in ms.get("actions", []):
		if String(act.get("id", "")) == "breath":
			breath_ready = bool(act.get("ready", false))
			break
	_mindset_breath_btn.visible = sid != "calm"
	_mindset_breath_btn.disabled = not breath_ready or game.is_story_paused() or game.is_fast_forwarding()
	var adv: Dictionary = game.mindset_order_advisory(order_weight_pct)
	var akey := String(adv.get("key", ""))
	if akey != "":
		_mindset_warn_label.visible = true
		_mindset_warn_label.text = I18n.t(akey)
		var tone := String(adv.get("tone", "warn"))
		_mindset_warn_label.add_theme_color_override("font_color",
			SmaUiTheme.NEGATIVE if tone == "danger" else (
			SmaUiTheme.POSITIVE if tone == "good" else SmaUiTheme.WARNING))
	else:
		_mindset_warn_label.visible = false


func _on_side(side: String) -> void:
	if game != null and side in ["short", "cover"] and not game.academy_is_tool_unlocked("trade.short"):
		return
	_side = side
	for key in _side_buttons:
		_side_buttons[key].set_pressed_no_signal(key == _side)
	if _submit_button != null:
		SmaUiTheme.apply_arcade_button(_submit_button,
			"buy" if _side in ["buy", "cover"] else "sell", 8)
	_set_ticket_feedback("")
	if _order_type == "stop":
		_reset_stop_price()
	_update_available()
	_update_estimate()
	_update_risk_sizer(false)


func _on_type(order_type: String) -> void:
	if game != null:
		if order_type == "limit" and not game.academy_is_tool_unlocked("order.limit"):
			return
		if order_type in ["stop", "trailing"] and not game.academy_is_tool_unlocked("order.stop"):
			return
	_order_type = order_type
	for key in _type_buttons:
		_type_buttons[key].set_pressed_no_signal(key == _order_type)
	_limit_row.visible = order_type == "limit"
	_stop_row.visible = order_type == "stop"
	_trail_row.visible = order_type == "trailing"
	if order_type == "limit":
		var quote: Dictionary = game.exchange.quote(game.selected_ticker)
		var reference := float(quote.get("last", _limit.value))
		_limit.value = maxf(0.01, SmaFormat.round_to(reference, 2))
	elif order_type == "stop":
		_reset_stop_price()
	_update_estimate()


func _reset_stop_price() -> void:
	if _stop_price == null or game == null or not game.started:
		return
	var quote: Dictionary = game.exchange.quote(game.selected_ticker)
	var reference := float(quote.get("last", _stop_price.value))
	var buying := _side == "buy" or _side == "cover"
	_stop_ticker = game.selected_ticker
	_stop_price.value = maxf(0.01,
		SmaFormat.round_to(reference * (1.05 if buying else 0.95), 2))


func _on_timeframe(timeframe: String) -> void:
	game.set_chart_timeframe(timeframe)


func show_replay_session(day: int) -> void:
	_on_timeframe("1D")
	_select_mobile_tab("chart")
	_chart.pan_to_daily_session(SmaCalendar.iso_date(day))


func _open_intro_review() -> void:
	var main := get_tree().get_first_node_in_group("main") as SmaMain
	if main != null:
		main.navigate("dashboard")
		if not game.intro.get("review", {}).is_empty():
			main._screens["dashboard"].show_first_trade_review()


func _set_ticket_feedback(message: String) -> void:
	_feedback.text = message
	_feedback.visible = not message.is_empty()


func _update_mindset_ticket(state: String, confirm: bool) -> void:
	var skin: StyleBox = _tilted_ticket_style if state == "tilted" else _ticket_style
	if _ticket_card.get_theme_stylebox("panel") != skin:
		_ticket_card.add_theme_stylebox_override("panel", skin)
	if not confirm or (not _confirmed_order.is_empty() and _confirmation_key() != _confirmed_order):
		_confirmed_order.clear()
	_submit_button.text = I18n.t("trade.submit" if _confirmed_order.is_empty() else "trade.mindsetConfirm")
	var focused := state == "focused"
	_focused_hint.visible = focused
	if focused:
		var levels: Dictionary = game.exchange.get_book(game.selected_ticker, 3)
		var depth := {"bids": 0.0, "asks": 0.0}
		for side: String in depth:
			for level: Dictionary in levels[side]:
				depth[side] += float(level["size"])
		var total := float(depth["bids"] + depth["asks"])
		var tilt := 100.0 * float(depth["bids"] - depth["asks"]) / total if total > 0.0 else 0.0
		_focused_hint.text = I18n.t("trade.focusedBook", {"imbalance": SmaFormat.pct(tilt, 1)})


func _order_params() -> Dictionary:
	var params := {
		"ticker": game.selected_ticker,
		"side": _side,
		"type": _order_type,
		"qty": int(_qty.value),
	}
	if _order_type == "limit":
		params["limitPrice"] = _limit.value
	elif _order_type == "stop":
		params["stopPrice"] = _stop_price.value
	elif _order_type == "trailing":
		params["trailPct"] = _trail_pct.value / 100.0
	return params


func _confirmation_key() -> Dictionary:
	return {"day": game.get_day(), "order": _order_params()}


func _submit() -> void:
	if game.active_trade_book!="personal": return
	if game == null or not game.started or _submit_button.disabled:
		return
	var params := _order_params()
	var weight := _current_price() * _qty.value / maxf(1.0, game.get_equity()) * 100.0
	if _side in ["buy", "short"] and not game.sandbox_mode and not game.daily_sprint_active \
			and SmaMindset.needs_confirmation(game.mindset_summary(), weight):
		var key := _confirmation_key()
		if key != _confirmed_order:
			_confirmed_order = key
			_submit_button.text = I18n.t("trade.mindsetConfirm")
			return
	_confirmed_order.clear()
	var result: Dictionary = game.submit_order(params)
	if bool(result.get("ok", false)):
		var order: Dictionary = result.get("order", {})
		var filled := int(order.get("filledQty", 0))
		_set_ticket_feedback(I18n.t("trade.order_filled") if filled > 0 else I18n.t("trade.order_submitted"))
		_feedback.add_theme_color_override("font_color", SmaUiTheme.POSITIVE)
		_orders_key = ""
		_position_key = ""
	else:
		var error_key := String(result.get("error", "order.invalid"))
		_set_ticket_feedback(I18n.error_text(error_key))
		_feedback.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)
	refresh()


func _cancel(order_id: String) -> void:
	if game.active_trade_book!="personal": return
	var result: Dictionary = game.cancel_order(order_id)
	_orders_key = ""
	refresh()
	if not bool(result.get("ok", false)):
		_set_ticket_feedback(I18n.error_text(String(result["error"])))
		_feedback.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)


func _submit_oco() -> void:
	if game.active_trade_book!="personal": return
	if game == null or not game.started or _oco_card == null:
		return
	var quantity := int(_oco_qty.value)
	var result: Dictionary = game.submit_oco({
		"ticker": game.selected_ticker,
		"action": _oco_action,
		"qty": quantity,
		"takeProfitPrice": _oco_tp.value,
		"stopPrice": _oco_stop.value,
	})
	if bool(result.get("ok", false)):
		game.toast(I18n.t("exchange.ocoSubmitted", {"qty": quantity}))
		_orders_key = ""
		refresh()
		return
	var error_key := String(result.get("error", "order.oco"))
	_oco_feedback.text = I18n.error_text(error_key)
	_oco_feedback.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)


func set_risk_sizer_open(open: bool) -> void:
	_rr_active = open
	if _rr_toggle != null:
		_rr_toggle.set_pressed_no_signal(open)
	if _rr_body != null:
		_rr_body.visible = open
	_update_risk_sizer(true)


func _current_risk_calc() -> Dictionary:
	if game == null or not game.started or game.exchange == null or _side not in ["buy", "short"]:
		return {}
	var executable: Variant = game.exchange.player_executable_price(game.selected_ticker,
		"sell" if _side == "short" else "buy")
	if executable == null:
		return {"noLiquidity": true}
	var price := float(executable)
	var equity: float = float(game.get_equity())
	var bp: float = float(game.effective_buying_power())
	return SmaRiskSizer.calculate(price, _rr_stop_spin.value, _rr_tp_spin.value,
		equity, _rr_risk_pct, _side, bp)


func _update_risk_sizer(reset_levels: bool) -> void:
	if _rr_stop_spin == null or game == null or not game.started or game.exchange == null:
		return
	var ticker: String = String(game.selected_ticker)
	var calc_side := "short" if _side == "short" else "buy"
	if reset_levels or ticker != _rr_ticker or calc_side != _rr_side:
		var q: Dictionary = game.exchange.quote(ticker)
		var last := float(q.get("last", 0.0))
		if last > 0.0:
			var defs := SmaRiskSizer.default_levels(last, calc_side)
			_rr_ticker = ticker
			_rr_side = calc_side
			_rr_stop_spin.set_value_no_signal(float(defs["stop"]))
			_rr_tp_spin.set_value_no_signal(float(defs["target"]))
	if not _rr_active:
		if _chart != null and not _chart.rr_plan.is_empty():
			_chart.set_rr_plan({})
		return
	var calc := _current_risk_calc()
	if calc.is_empty():
		_rr_summary_label.text = I18n.t("riskSizer.openingOnly")
		_rr_summary_label.add_theme_color_override("font_color", SmaUiTheme.MUTED)
		_rr_apply_btn.disabled = true
		_rr_bracket_btn.disabled = true
		_chart.set_rr_plan({})
		return
	if bool(calc.get("ok", false)):
		_rr_summary_label.text = I18n.t("riskSizer.summary", {
			"budget": SmaFormat.money(float(calc["riskBudget"])),
			"qty": int(calc["qty"]),
			"rr": "1 : %.2f" % float(calc["rrRatio"]),
			"weight": SmaFormat.pct_plain(float(calc["weightPct"]), 1),
		})
		_rr_summary_label.add_theme_color_override("font_color",
			SmaUiTheme.POSITIVE if float(calc["rrRatio"]) >= 2.0 else SmaUiTheme.GOLD)
		_rr_apply_btn.disabled = false
		var oco_ok: bool = game.academy_is_tool_unlocked("order.limit") and game.academy_is_tool_unlocked("order.stop")
		_rr_bracket_btn.disabled = not (oco_ok and bool(calc.get("validTarget", false)))
		if _chart != null:
			_chart.set_rr_plan(calc)
	else:
		_rr_summary_label.text = I18n.t("error.order.noLiquidity" if calc.get("noLiquidity", false)
			else "riskSizer.invalidStop")
		_rr_summary_label.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)
		_rr_apply_btn.disabled = true
		_rr_bracket_btn.disabled = true
		if _chart != null:
			_chart.set_rr_plan({})


func _apply_risk_qty() -> void:
	var calc := _current_risk_calc()
	var q := int(calc.get("qty", 0))
	if q > 0 and _qty != null:
		_qty.value = float(q)
		_update_estimate()


func _submit_risk_bracket() -> void:
	if game.active_trade_book!="personal": return
	var calc := _current_risk_calc()
	if not bool(calc.get("ok", false)) or not bool(calc.get("validTarget", false)):
		return
	var res: Dictionary = game.submit_risk_bracket(game.selected_ticker, _side,
		int(calc["qty"]), float(calc["target"]), float(calc["stop"]))
	_orders_key = ""
	_position_key = ""
	refresh()
	var error := String(res.get("error", "order.invalid"))
	if not res.get("ok", false):
		_set_ticket_feedback(I18n.error_text(error))
		_feedback.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)
		return
	var exposed := int(res["unprotectedQty"])
	if exposed > 0:
		_set_ticket_feedback(I18n.t("riskSizer.bracketUnprotected", {
			"qty": exposed, "error": I18n.error_text(error)}))
		_feedback.add_theme_color_override("font_color", SmaUiTheme.NEGATIVE)
		game.toast(_feedback.text)
		return
	_set_ticket_feedback(I18n.t("riskSizer.bracketDone", {
		"filled": int(res["filledQty"]), "protected": int(res["protectedQty"]),
		"closed": int(res["closedQty"]),
	}))
	_feedback.add_theme_color_override("font_color", SmaUiTheme.POSITIVE)


func _flatten_button(ticker: String, side: String, qty: int) -> Button:
	var button := SmaKit.button(I18n.t("trade.closeAll"))
	button.name = "FlattenPositionBtn"
	button.disabled = qty <= 0 or game.exchange.is_trading_halted(ticker)
	SmaKit.set_small_font(button, 11)
	var timer := Timer.new()
	timer.one_shot = true
	timer.ignore_time_scale = true
	button.add_child(timer)
	var reset := func():
		timer.stop()
		button.text = I18n.t("trade.closeAll")
	timer.timeout.connect(reset)
	button.visibility_changed.connect(reset)
	button.pressed.connect(func():
		if button.disabled or not button.is_inside_tree() or ticker != game.selected_ticker:
			return
		var available: int = game.manual_available_shares(ticker) if side == "sell" else game.manual_available_short_shares(ticker)
		if game.exchange.is_trading_halted(ticker) or available != qty:
			reset.call()
			_update_position(ticker)
			return
		if timer.is_stopped():
			button.text = I18n.t("trade.flattenConfirm")
			timer.start(3.0)
			return
		reset.call()
		_quick_close(side, qty))
	return button


func _switch_book(id: String) -> void:
	game.active_trade_book = id
	_confirmed_order.clear()
	_right_scroll.scroll_vertical = 0
	_select_mobile_tab("order")
	refresh("selection")


func _sync_books() -> void:
	var active: String = game.active_trade_book
	var personal := active=="personal"
	var show_fund: bool = game.is_fund_active()
	var show_client: bool = game.is_mandate_active()
	_book_bar.visible = (show_fund or show_client) and not game.sandbox_mode and not game.daily_sprint_active
	_book_buttons.mandate.visible = show_client
	_book_buttons.fund.visible = show_fund
	if show_client:
		_book_buttons.mandate.text = I18n.t("desk22.mandate")+" · "+I18n.t("desk22.days",{"n":maxi(0,game.mandate.endDay-game.get_day())})
	if show_fund:
		var nav := SmaFund.equity(game.fund.account,game.fund_quotes())-float(game.fund.get("feePayable",0))
		_book_buttons.fund.text = I18n.t("desk22.fund")+" · $"+SmaFormat.compact(roundf(nav/100)*100)
	for id in _book_buttons:
		var btn: Button = _book_buttons[id]
		btn.set_pressed_no_signal(id==active)
	for panel in _personal_cards:
		panel.visible = personal
	_ticket_actions.visible = personal and (not _mobile_layout or _mobile_tab=="order")
	_institution.visible = not personal
	if not personal:
		_oco_card.hide()
		_institution.sync()
