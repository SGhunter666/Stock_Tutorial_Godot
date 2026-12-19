## Market overview: every listed company with live simulated quotes. Clicking a
## row selects it and moves to the trading desk.
class_name SmaMarketScreen
extends SmaScreen

var _mobile_layout := false
var _outer_scroll: ScrollContainer
var _table_scroll: ScrollContainer
var _compact_columns: Array[Control] = []
var _rows: Dictionary = {}
var _search: LineEdit
var _sector_filter: OptionButton
var _sector_values: Array[String] = [""]
var _watch_only: Button
var _list: VBoxContainer
var _count_label: Label
var _index_label: Label
var _index_change: Label
var _wave_label: Label
var _brief_host: VBoxContainer
var _brief_sig := ""
var _heat_tiles: Dictionary = {}
var _heat_buckets: Dictionary = {}
var _sector_grid: GridContainer
var _treemap: SmaMarketTreemap
var _heat_hint: Label
var _heatmap_card: Control
var _heatmap_toggle: Button
var _sector_view_button: Button
var _tree_view_button: Button
var _heat_view_choice := -1
var _next_treemap_update := 0
var _sort_key := "ticker"
var _sort_desc := false
var _sort_buttons: Dictionary = {}


func set_mobile_layout(enabled: bool) -> void:
	if _mobile_layout == enabled:
		return
	_mobile_layout = enabled
	if _outer_scroll != null:
		_apply_mobile_layout()


func _apply_mobile_layout() -> void:
	_outer_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if _mobile_layout \
		else ScrollContainer.SCROLL_MODE_DISABLED
	_search.custom_minimum_size.x = 194 if _mobile_layout else 320
	_sector_filter.custom_minimum_size.x = 125 if _mobile_layout else 180
	_sector_filter.clip_text = _mobile_layout
	_sector_filter.fit_to_longest_item = not _mobile_layout
	_sector_grid.columns = 3 if _mobile_layout else 6
	_treemap.custom_minimum_size = Vector2(240, 185) if _mobile_layout else Vector2(0, 240)
	_table_scroll.custom_minimum_size.y = 268 if _mobile_layout else 0
	for column in _compact_columns:
		column.visible = not _mobile_layout
	SmaKit.set_mobile_wrap(self, _mobile_layout)
	SmaKit.set_touch_targets(self, _mobile_layout)


func _build() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS

	_outer_scroll = SmaKit.scroll()
	_outer_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_outer_scroll)
	var root := SmaKit.vbox(12)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_outer_scroll.add_child(root)

	var heading := SmaKit.vbox(2)
	heading.add_child(SmaKit.title(I18n.t("market.title"), 22))
	heading.add_child(SmaKit.muted(I18n.t("market.subtitle", {"etfCount": SmaEtfs.tickers().size()})))
	root.add_child(heading)

	var index_row := SmaKit.hbox(10)
	index_row.add_child(SmaKit.caption(I18n.t("market.index")))
	_index_label = SmaKit.label("—", 18)
	_index_change = SmaKit.label("—", 12)
	index_row.add_child(_index_label)
	index_row.add_child(_index_change)
	index_row.add_child(SmaKit.hspacer())
	root.add_child(index_row)

	_wave_label = SmaKit.label("", 11, SmaUiTheme.speaker_color(SmaUiTheme.INFO))
	_wave_label.name = "MarketThemeWave"
	_wave_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wave_label.visible = false
	root.add_child(_wave_label)
	_brief_host = SmaKit.vbox(4)
	_brief_host.name = "MarketBriefHost"
	root.add_child(_brief_host)

	var filters := SmaKit.flow(8)
	_search = LineEdit.new()
	_search.placeholder_text = I18n.t("market.search")
	_search.custom_minimum_size.x = 320
	_search.text_changed.connect(func(_text): _apply_filter())
	filters.add_child(_search)
	_sector_filter = OptionButton.new()
	_sector_filter.custom_minimum_size.x = 180
	_sector_filter.add_item(I18n.t("market.all_sectors"))
	_sector_values = [""]
	var sectors: Array = SmaCompanyCatalog.sectors()
	sectors.append(SmaEtfs.ETF_SECTOR)
	sectors.sort()
	for sector in sectors:
		_sector_filter.add_item(SmaKit.sector_label(String(sector)))
		_sector_values.append(String(sector))
	_sector_filter.item_selected.connect(func(_index): _apply_filter())
	filters.add_child(_sector_filter)
	var scope := ButtonGroup.new()
	var all := SmaKit.toggle(I18n.t("market.filterAll"), scope)
	all.button_pressed = true
	filters.add_child(all)
	_watch_only = SmaKit.toggle(I18n.t("market.filterWatchlist"), scope)
	_watch_only.toggled.connect(func(_on: bool): _apply_filter())
	filters.add_child(_watch_only)
	_heatmap_toggle = SmaKit.toggle(I18n.t("market.heatmapTitle"))
	_heatmap_toggle.name = "MarketHeatmapToggle"
	_heatmap_toggle.toggled.connect(_set_heatmap_visible)
	filters.add_child(_heatmap_toggle)
	_count_label = SmaKit.muted("")
	filters.add_child(_count_label)
	root.add_child(filters)
	_heatmap_card = _build_heatmap()
	_heatmap_card.hide()
	root.add_child(_heatmap_card)
	resized.connect(_sync_heatmap_view)
	_sync_heatmap_view()

	var table_card := SmaKit.card(4 if SmaUiTheme.is_pixel() else 0)
	table_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var table := SmaKit.vbox(0)
	table_card.add_child(table)
	var header_wrap := PanelContainer.new()
	var h_style := StyleBoxFlat.new()
	h_style.anti_aliasing = false
	h_style.bg_color = Color("#e3ca9e") if SmaUiTheme.mode == "light" else Color("#091224")
	h_style.border_color = SmaUiTheme.BORDER
	h_style.border_width_bottom = 2
	h_style.set_content_margin_all(6)
	header_wrap.add_theme_stylebox_override("panel", h_style)
	var header := SmaKit.hbox(8)
	header.custom_minimum_size.y = 26
	header_wrap.add_child(header)
	_sort_buttons.clear()
	var col_specs := [
		["market.watch", 0.35, HORIZONTAL_ALIGNMENT_CENTER, ""],
		["market.ticker", 0.85, HORIZONTAL_ALIGNMENT_LEFT, "ticker"],
		["market.company", 2.0, HORIZONTAL_ALIGNMENT_LEFT, "name"],
		["market.sector", 1.0, HORIZONTAL_ALIGNMENT_LEFT, ""],
		["market.last", 0.9, HORIZONTAL_ALIGNMENT_RIGHT, "last"],
		["market.change", 0.95, HORIZONTAL_ALIGNMENT_RIGHT, "change"],
		["market.trend", 0.75, HORIZONTAL_ALIGNMENT_CENTER, ""],
		["market.bid", 0.8, HORIZONTAL_ALIGNMENT_RIGHT, ""],
		["market.ask", 0.8, HORIZONTAL_ALIGNMENT_RIGHT, ""],
		["market.volume", 1.0, HORIZONTAL_ALIGNMENT_RIGHT, "volume"],
	]
	var head_col := SmaUiTheme.speaker_color(SmaUiTheme.GOLD) if SmaUiTheme.is_pixel() else SmaUiTheme.DIM
	for spec in col_specs:
		var sort_id := String(spec[3])
		if spec[0] == "market.watch":
			var star := SmaKit.cell("★", float(spec[1]), spec[2], head_col, 11)
			star.custom_minimum_size.x = 26
			star.tooltip_text = I18n.t("market.watch")
			header.add_child(star)
		elif sort_id == "":
			header.add_child(SmaKit.cell(I18n.t(String(spec[0])), float(spec[1]),
				spec[2], head_col, 11))
		else:
			var btn := Button.new()
			btn.flat = true
			btn.focus_mode = Control.FOCUS_NONE
			btn.alignment = spec[2]
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.size_flags_stretch_ratio = float(spec[1])
			btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			if SmaUiTheme.is_pixel():
				btn.add_theme_font_override("font", SmaUiTheme.pixel_font_12())
				btn.add_theme_font_size_override("font_size", 12)
			else:
				btn.add_theme_font_size_override("font_size", 11)
			btn.add_theme_color_override("font_color", head_col)
			btn.add_theme_color_override("font_hover_color", SmaUiTheme.ACCENT)
			btn.pressed.connect(_toggle_sort.bind(sort_id))
			_sort_buttons[sort_id] = {"button": btn, "labelKey": String(spec[0])}
			header.add_child(btn)
		if String(spec[0]) in ["market.sector", "market.trend", "market.bid", "market.ask", "market.volume"]:
			_compact_columns.append(header.get_child(-1))
	_sync_sort_labels()
	table.add_child(header_wrap)

	var scroll := SmaKit.scroll()
	scroll.name = "MarketStockList"
	_table_scroll = scroll
	_list = SmaKit.vbox(3)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	table.add_child(scroll)
	root.add_child(table_card)

	var companies := SmaCompanyCatalog.load_companies()
	for ticker in companies.keys():
		_create_row(String(ticker), companies[ticker], String(companies[ticker].get("sector", "")), false)
	var etfs := SmaEtfs.instruments()
	for ticker in etfs.keys():
		_create_row(String(ticker), etfs[ticker], SmaEtfs.ETF_SECTOR, true)
	_apply_mobile_layout()


func _create_row(ticker: String, company: Dictionary, sector: String,
		is_etf: bool) -> void:
	var panel := PanelContainer.new()
	var even := (_rows.size() % 2 == 0)
	var row_bg := SmaUiTheme.PANEL if even else SmaUiTheme.PANEL_ALT
	var row_rim := Color("#c49a68") if SmaUiTheme.mode == "light" else Color("#090f1d")
	panel.add_theme_stylebox_override("panel", SmaPixelArt.row_box(row_bg, row_rim, 8, 6))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.custom_minimum_size.y = 34
	panel.gui_input.connect(_on_row_input.bind(ticker))
	panel.mouse_entered.connect(func(): panel.self_modulate = Color(1.16, 1.16, 1.16))
	panel.mouse_exited.connect(func(): panel.self_modulate = Color.WHITE)
	var row := SmaKit.hbox(8)
	panel.add_child(row)
	var watch_cell := SmaKit.hbox(0)
	watch_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	watch_cell.size_flags_stretch_ratio = 0.35
	var watch_button := Button.new()
	watch_button.text = ""
	watch_button.icon = SmaPixelArt.icon("star_off")
	watch_button.flat = true
	watch_button.focus_mode = Control.FOCUS_NONE
	watch_button.custom_minimum_size = Vector2(26, 26)
	watch_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	watch_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	watch_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	watch_button.tooltip_text = I18n.t("market.watchAdd", {"ticker": ticker})
	watch_button.pressed.connect(_on_watch_pressed.bind(ticker))
	watch_cell.add_child(watch_button)
	row.add_child(watch_cell)
	var spark_wrap := SmaKit.hbox(0)
	spark_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spark_wrap.size_flags_stretch_ratio = 0.75
	var spark := SmaSparkline.new()
	spark.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	spark_wrap.add_child(spark)
	var ticker_wrap := SmaKit.hbox(6)
	ticker_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ticker_wrap.size_flags_stretch_ratio = 0.85
	ticker_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_rect: TextureRect = null
	if SmaUiTheme.is_pixel():
		badge_rect = TextureRect.new()
		badge_rect.texture = SmaPixelArt.ticker_badge(ticker, sector, false)
		badge_rect.custom_minimum_size = Vector2(20, 20)
		badge_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		badge_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ticker_wrap.add_child(badge_rect)
	var ticker_lbl := SmaKit.cell(ticker, 1.0, HORIZONTAL_ALIGNMENT_LEFT,
		SmaUiTheme.ACCENT if SmaUiTheme.is_pixel() else SmaUiTheme.TEXT)
	var ticker_font := ticker_lbl.get_theme_font("font")
	ticker_lbl.custom_minimum_size.x = ceilf(ticker_font.get_string_size(ticker,
		HORIZONTAL_ALIGNMENT_LEFT, -1, ticker_lbl.get_theme_font_size("font_size")).x)
	ticker_wrap.add_child(ticker_lbl)
	var cells := {
		"ticker": ticker_lbl,
		"name": SmaKit.cell(String(company.get("name", ticker)), 2.0),
		"sector": SmaKit.cell(SmaKit.sector_label(String(company.get("sector", ""))), 1.0, HORIZONTAL_ALIGNMENT_LEFT, SmaUiTheme.MUTED),
		"last": SmaKit.cell("—", 0.9, HORIZONTAL_ALIGNMENT_RIGHT),
		"change": SmaKit.cell("—", 0.95, HORIZONTAL_ALIGNMENT_RIGHT),
		"bid": SmaKit.cell("—", 0.8, HORIZONTAL_ALIGNMENT_RIGHT),
		"ask": SmaKit.cell("—", 0.8, HORIZONTAL_ALIGNMENT_RIGHT),
		"volume": SmaKit.cell("—", 1.0, HORIZONTAL_ALIGNMENT_RIGHT, SmaUiTheme.MUTED),
	}
	row.add_child(ticker_wrap)
	for key in ["name", "sector", "last", "change"]:
		row.add_child(cells[key])
	row.add_child(spark_wrap)
	_compact_columns.append(spark_wrap)
	for key in ["sector", "bid", "ask", "volume"]:
		_compact_columns.append(cells[key])
	for key in ["bid", "ask", "volume"]:
		row.add_child(cells[key])
	_list.add_child(panel)
	_rows[ticker] = {"panel": panel, "cells": cells, "spark": spark, "badge": badge_rect,
		"sector": sector, "name": String(company.get("name", ticker)),
		"is_etf": is_etf, "locked": false, "watch": watch_button}


func _toggle_sort(key: String) -> void:
	if _sort_key == key:
		_sort_desc = not _sort_desc
	else:
		_sort_key = key
		_sort_desc = key in ["last", "change", "volume"]
	_sync_sort_labels()
	_apply_sort()


func _sync_sort_labels() -> void:
	for key in _sort_buttons.keys():
		var info: Dictionary = _sort_buttons[key]
		var btn: Button = info["button"]
		var base := I18n.t(String(info["labelKey"]))
		if key == _sort_key:
			btn.text = "%s %s" % [base, "▼" if _sort_desc else "▲"]
			btn.add_theme_color_override("font_color", SmaUiTheme.ACCENT)
		else:
			btn.text = base
			btn.add_theme_color_override("font_color", SmaUiTheme.DIM)


func _apply_sort() -> void:
	if _list == null or game == null or game.exchange == null:
		return
	var tickers: Array = _rows.keys()
	var quotes: Dictionary = {}
	for t in tickers:
		quotes[t] = game.exchange.quote(String(t))
	tickers.sort_custom(func(a, b):
		var a_locked := bool(_rows[a]["locked"])
		var b_locked := bool(_rows[b]["locked"])
		if a_locked != b_locked and _sort_key in ["last", "change", "volume"]:
			return not a_locked
		var qa: Dictionary = quotes[a]
		var qb: Dictionary = quotes[b]
		var cmp := 0
		match _sort_key:
			"name":
				var na := String(_rows[a]["name"]).to_lower()
				var nb := String(_rows[b]["name"]).to_lower()
				cmp = -1 if na < nb else (1 if na > nb else 0)
			"last":
				var la := float(qa.get("last", 0.0))
				var lb := float(qb.get("last", 0.0))
				cmp = -1 if la < lb else (1 if la > lb else 0)
			"change":
				var ca := float(qa.get("changePct", 0.0))
				var cb := float(qb.get("changePct", 0.0))
				cmp = -1 if ca < cb else (1 if ca > cb else 0)
			"volume":
				var va := float(qa.get("volume", 0.0))
				var vb := float(qb.get("volume", 0.0))
				cmp = -1 if va < vb else (1 if va > vb else 0)
			_:
				var sa := String(a)
				var sb := String(b)
				cmp = -1 if sa < sb else (1 if sa > sb else 0)
		if cmp == 0:
			return String(a) < String(b)
		return cmp > 0 if _sort_desc else cmp < 0)
	for index in tickers.size():
		var panel: PanelContainer = _rows[tickers[index]]["panel"]
		_list.move_child(panel, index)


func _build_heatmap() -> Control:
	var card := SmaKit.card(10)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	var header := SmaKit.flow(8)
	header.add_child(SmaKit.label(I18n.t("market.heatmapTitle"), 14))
	_sector_view_button = SmaKit.toggle(I18n.t("market.heatmapSectorView"))
	_sector_view_button.pressed.connect(_choose_heatmap_view.bind(false))
	header.add_child(_sector_view_button)
	_tree_view_button = SmaKit.toggle(I18n.t("market.heatmapTreeView"))
	_tree_view_button.pressed.connect(_choose_heatmap_view.bind(true))
	header.add_child(_tree_view_button)
	box.add_child(header)
	_heat_hint = SmaKit.muted("", 10)
	_heat_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_heat_hint)
	_treemap = SmaMarketTreemap.new()
	_treemap.ticker_selected.connect(_open_market_ticker)
	_treemap.sector_selected.connect(_on_heatmap_sector)
	box.add_child(_treemap)
	var grid := GridContainer.new()
	_sector_grid = grid
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	var sectors: Array = SmaCompanyCatalog.sectors()
	sectors.append(SmaEtfs.ETF_SECTOR)
	sectors.sort()
	for sector in sectors:
		var button := Button.new()
		button.text = SmaKit.sector_label(String(sector))
		button.focus_mode = Control.FOCUS_NONE
		button.clip_text = true
		button.custom_minimum_size.y = 36
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		SmaKit.set_small_font(button, 11)
		button.tooltip_text = I18n.t("market.heatmapTooltip", {
			"sector": SmaKit.sector_label(String(sector))})
		button.pressed.connect(_on_heatmap_sector.bind(String(sector)))
		grid.add_child(button)
		_heat_tiles[String(sector)] = button
		_heat_buckets[String(sector)] = -999
		_apply_heat_style(button, 0.0)
	return card


func _choose_heatmap_view(tree_view: bool) -> void:
	_heat_view_choice = int(tree_view)
	_set_heatmap_visible(true)


func _set_heatmap_visible(show_heatmap: bool) -> void:
	_heatmap_toggle.set_pressed_no_signal(show_heatmap)
	_heatmap_card.visible = show_heatmap
	if show_heatmap:
		_sync_heatmap_view()
		_update_heatmap()


func _sync_heatmap_view() -> void:
	if not is_inside_tree():
		return
	var viewport_size := get_viewport_rect().size
	var compact := viewport_size.x < 960.0 or viewport_size.y < 760.0
	var show_tree := not compact if _heat_view_choice < 0 else _heat_view_choice == 1
	_treemap.visible = show_tree
	_sector_grid.visible = not show_tree
	_sector_view_button.set_pressed_no_signal(not show_tree)
	_tree_view_button.set_pressed_no_signal(show_tree)
	_heat_hint.text = I18n.t("market.heatmapTreeHint" if show_tree else "market.heatmapHint")
	_next_treemap_update = 0


func _update_heatmap() -> void:
	if not _heatmap_card.visible or _heat_tiles.is_empty() or game == null or game.exchange == null:
		return
	if _treemap.visible:
		var now := Time.get_ticks_msec()
		if now >= _next_treemap_update:
			_treemap.set_market_state(game.exchange.state)
			_next_treemap_update = now + 1000
		return
	var totals: Dictionary = {}
	var counts: Dictionary = {}
	for ticker in _rows.keys():
		var sector := String(_rows[ticker]["sector"])
		var quote: Dictionary = game.exchange.quote(String(ticker))
		totals[sector] = float(totals.get(sector, 0.0)) \
			+ float(quote.get("changePct", 0.0))
		counts[sector] = int(counts.get(sector, 0)) + 1
	for sector in _heat_tiles.keys():
		var count := int(counts.get(sector, 0))
		var average := 0.0
		if count > 0:
			average = float(totals.get(sector, 0.0)) / float(count)
		var button: Button = _heat_tiles[sector]
		button.text = "%s  %s" % [SmaKit.sector_label(String(sector)),
			SmaFormat.pct(average, 2) if count > 0 else "—"]
		button.add_theme_color_override("font_color",
			SmaUiTheme.TEXT if count == 0 else SmaKit.value_color(average))
		var bucket := int(round(average * 2.0))
		if int(_heat_buckets.get(sector, -999)) != bucket:
			_heat_buckets[sector] = bucket
			_apply_heat_style(button, average)


func _apply_heat_style(button: Button, average: float) -> void:
	var tint := SmaUiTheme.PANEL_ALT
	if average > 0.01:
		tint = SmaUiTheme.PANEL.lerp(SmaUiTheme.POSITIVE,
			clampf(average / 4.0, 0.14, 0.48))
	elif average < -0.01:
		tint = SmaUiTheme.PANEL.lerp(SmaUiTheme.NEGATIVE,
			clampf(-average / 4.0, 0.14, 0.48))
	if SmaUiTheme.is_pixel():
		var hi := tint.lightened(0.28)
		var ledge := tint.darkened(0.45)
		button.add_theme_stylebox_override("normal", SmaPixelArt.button_box(tint, hi, ledge, 5, false))
		button.add_theme_stylebox_override("hover", SmaPixelArt.button_box(tint.lightened(0.1), Color.WHITE, ledge, 5, false))
		button.add_theme_stylebox_override("pressed", SmaPixelArt.button_box(tint, hi, ledge, 5, true))
		return
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.border_color = SmaUiTheme.BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(5)
	button.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = tint.lightened(0.08)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)


func _on_heatmap_sector(sector: String) -> void:
	select_sector(sector)


func select_sector(sector: String) -> void:
	var index := _sector_values.find(sector)
	if index < 0:
		return
	_sector_filter.select(index)
	_apply_filter()


func _refresh_theme_wave() -> void:
	if _wave_label == null or game == null or not game.started or not game.has_opening_desk():
		if _wave_label != null:
			_wave_label.visible = false
		return
	var wave: Dictionary = game.active_market_theme()
	if wave.is_empty():
		_wave_label.visible = false
		return
	var hot_names: PackedStringArray = []
	for s in wave.get("hot", []):
		hot_names.append(SmaKit.sector_label(String(s)))
	var cold_names: PackedStringArray = []
	for s in wave.get("cold", []):
		cold_names.append(SmaKit.sector_label(String(s)))
	_wave_label.text = "%s · %s（%s） | ▲ %s | ▼ %s" % [
		I18n.t("theme.wave.badge"),
		I18n.t(String(wave["titleKey"])),
		I18n.t("theme.wave.daysLeft", {"days": int(wave["daysLeft"])}),
		" / ".join(hot_names),
		" / ".join(cold_names),
	]
	_wave_label.visible = true


func _refresh_morning_brief() -> void:
	if _brief_host == null or game == null or not game.started or game.exchange == null:
		return
	var wave: Dictionary = game.active_market_theme()
	var idx_chg := float(game.market_index_change())
	var who := "zhou_heng"
	var mood := "focus"
	var key := "market.brief.calm"
	var params := {"idx": SmaFormat.pct(idx_chg, 1)}
	if not wave.is_empty():
		who = "zhou_heng"
		mood = "focus"
		key = "market.brief.wave"
		var hots: PackedStringArray = []
		for s in wave.get("hot", []):
			hots.append(SmaKit.sector_label(String(s)))
		params["wave"] = I18n.t(String(wave["titleKey"]))
		params["hot"] = " / ".join(hots)
	elif idx_chg <= -1.2:
		who = "su_he"
		mood = "crisis"
		key = "market.brief.drop"
	elif idx_chg >= 1.2:
		who = "chen_xi"
		mood = "praise"
		key = "market.brief.rally"
	else:
		who = "lin_lan"
		mood = "calm"
		key = "market.brief.calm"
	var sig := "%s|%s|%s|%s" % [who, mood, key, params.get("wave", "")]
	if sig == _brief_sig:
		return
	_brief_sig = sig
	SmaKit.clear_children(_brief_host)
	var strip := SmaKit.coach_strip(who, mood, I18n.t(key, params), 36)
	strip.name = "MarketBriefStrip"
	_brief_host.add_child(strip)


func refresh(_reason: String = "") -> void:
	_next_treemap_update = 0
	_brief_sig = ""
	_refresh_theme_wave()
	_refresh_morning_brief()
	_update_rows()
	_apply_filter()
	_apply_sort()


func on_tick() -> void:
	_update_rows()


func _update_rows() -> void:
	if game == null or not game.started or game.exchange == null:
		if _count_label != null:
			_count_label.text = I18n.t("start.no_save")
		if _index_label != null:
			_index_label.text = "—"
			_index_change.text = "—"
		return
	if _index_label != null:
		var index_change := float(game.market_index_change())
		_index_label.text = SmaFormat.num(float(game.market_index()), 2)
		_index_change.text = SmaFormat.pct(index_change, 2)
		_index_change.add_theme_color_override("font_color", SmaKit.value_color(index_change))
	_update_heatmap()
	var visible_count := 0
	var locked_count := 0
	for ticker in _rows.keys():
		var entry: Dictionary = _rows[ticker]
		var panel: PanelContainer = entry["panel"]
		var watch_button: Button = entry["watch"]
		var watched: bool = game.is_watched(String(ticker))
		var target_star := SmaPixelArt.icon("star_on" if watched else "star_off")
		if watch_button.icon != target_star:
			watch_button.icon = target_star
			watch_button.tooltip_text = I18n.t(
				"market.watchRemove" if watched else "market.watchAdd",
				{"ticker": ticker})
		if not panel.visible:
			continue
		visible_count += 1
		var lock: Dictionary = game.market_lock_info(ticker)
		var locked := bool(lock.get("locked", false))
		entry["locked"] = locked
		if locked:
			locked_count += 1
		panel.modulate = Color(1, 1, 1, 0.55) if locked else Color.WHITE
		panel.tooltip_text = SmaKit.format_attribution(game.exchange.state, String(ticker)) \
			if not locked else I18n.t("market.lockedHint", {
				"unit": I18n.t(String(lock.get("unitTitleKey", ""))),
			})
		var quote: Dictionary = game.exchange.quote(ticker)
		var cells: Dictionary = entry["cells"]
		var change := float(quote.get("changePct", 0.0))
		var last := float(quote.get("last", 0.0))
		var spark: SmaSparkline = entry.get("spark", null)
		var badge_rect: TextureRect = entry.get("badge", null)
		if badge_rect != null:
			badge_rect.texture = SmaPixelArt.ticker_badge(String(ticker), String(entry["sector"]), locked)
		if locked:
			cells["ticker"].text = ticker if badge_rect != null else I18n.t("market.lockedTicker", {
				"ticker": ticker,
			})
			cells["last"].text = "—"
			cells["change"].text = I18n.t("market.locked")
			cells["change"].add_theme_color_override("font_color", SmaUiTheme.DIM)
			cells["bid"].text = "—"
			cells["ask"].text = "—"
			cells["volume"].text = "—"
			if spark != null:
				spark.visible = false
			continue
		if spark != null:
			spark.visible = true
			var bars: Array = game.exchange.get_candles(ticker, "1D")
			var closes: Array = []
			var start_idx := maxi(0, bars.size() - 20)
			for bi in range(start_idx, bars.size()):
				closes.append(float(bars[bi].get("c", last)))
			closes.append(last)
			spark.set_values(closes, change >= 0.0)
		cells["ticker"].text = ticker
		cells["last"].text = SmaFormat.num(last, 2)
		var arrow := ("▲ " if change > 0.0 else ("▼ " if change < 0.0 else "")) if SmaUiTheme.is_pixel() else ""
		cells["change"].text = arrow + SmaFormat.pct(change, 2)
		cells["change"].add_theme_color_override("font_color", SmaKit.value_color(change))
		var bid: Variant = quote.get("bid", null)
		var ask: Variant = quote.get("ask", null)
		cells["bid"].text = SmaFormat.num(float(bid), 2) if bid != null else "—"
		cells["ask"].text = SmaFormat.num(float(ask), 2) if ask != null else "—"
		cells["volume"].text = SmaFormat.compact(float(quote.get("volume", 0)))
	if _count_label != null:
		var count_text := "%d / %d · %s %d" % [visible_count, _rows.size(),
			I18n.t("market.lockedCount"), locked_count]
		if _watch_only != null and _watch_only.button_pressed and visible_count == 0:
			count_text = I18n.t("market.watchEmpty")
		_count_label.text = count_text


func _apply_filter() -> void:
	var query := _search.text.strip_edges().to_lower() if _search != null else ""
	var sector := ""
	var selected := _sector_filter.selected if _sector_filter != null else 0
	if selected > 0 and selected < _sector_values.size():
		sector = _sector_values[selected]
	var watch_only := _watch_only != null and _watch_only.button_pressed
	var companies := SmaCompanyCatalog.load_companies()
	var etfs := SmaEtfs.instruments()
	for ticker in _rows.keys():
		var symbol := String(ticker)
		var company: Dictionary = companies.get(symbol, etfs.get(symbol, {}))
		var matches_query: bool = query == "" or symbol.to_lower().contains(query) \
			or String(company.get("name", "")).to_lower().contains(query)
		var matches_sector: bool = sector == "" or String(company.get("sector", "")) == sector
		var matches_watch: bool = not watch_only or game.is_watched(symbol)
		_rows[symbol]["panel"].visible = matches_query and matches_sector and matches_watch
	_update_rows()


func _on_watch_pressed(ticker: String) -> void:
	if game == null:
		return
	game.toggle_watch(ticker)
	_apply_filter()


func _on_row_input(event: InputEvent, ticker: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_open_market_ticker(ticker)


func _open_market_ticker(ticker: String) -> void:
	var lock: Dictionary = game.market_lock_info(ticker)
	if bool(lock.get("locked", false)):
		var account: Dictionary = game.exchange.state["account"]
		var held := int(account.get("positions", {}).get(ticker, {}).get("qty", 0)) \
			+ int(account.get("shorts", {}).get(ticker, {}).get("qty", 0))
		if held <= 0:
			game.toast(I18n.t("market.lockedToast", {
				"ticker": ticker,
				"unit": I18n.t(String(lock.get("unitTitleKey", ""))),
			}))
			return
	game.select_ticker(ticker)
	var main := get_tree().get_first_node_in_group("main")
	if main != null and main.has_method("navigate"):
		if SmaEtfs.is_etf(ticker):
			main.navigate("etf")
			if main._screens.has("etf"):
				main._screens["etf"]._selected = ticker
				main._screens["etf"].refresh()
		else:
			main.navigate("trade")
