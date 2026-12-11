class_name SmaMarketTreemap
extends Control

signal ticker_selected(ticker: String)
signal sector_selected(sector: String)

const LEADER_THRESHOLD := 3.0

var _state: Dictionary = {}
var _tree: Dictionary = {}
var _pointer := Vector2(-1, -1)
var _leaders: Dictionary = {}
var _hot_sectors: Array = []


func _init() -> void:
	custom_minimum_size.y = 360.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_relayout)
	mouse_exited.connect(func(): _set_pointer(Vector2(-1, -1)))


func set_market_state(state: Dictionary) -> void:
	_state = state
	_hot_sectors = SmaMarketThemes.active(int(state.get("dayIndex", 0)), String(state.get("seed", "")))["hot"] \
		if bool(state.get("openingPreview", false)) else []
	_relayout()


func _relayout() -> void:
	_tree = SmaTreemap.build_market_tree(_state, Rect2(Vector2.ZERO, size))
	_leaders.clear()
	for sector: Dictionary in _tree["sectors"]:
		var rises := ""
		var falls := ""
		var up := 0.0
		var down := 0.0
		for stock: Dictionary in sector["stocks"]:
			var change := float(stock["changePct"])
			if change > up:
				rises = stock["ticker"]
				up = change
			elif change < down:
				falls = stock["ticker"]
				down = change
		if up >= LEADER_THRESHOLD:
			_leaders[rises] = true
		if down <= -LEADER_THRESHOLD:
			_leaders[falls] = true
	queue_redraw()


func _set_pointer(at: Vector2) -> void:
	_pointer = at
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if not _stock_at(at).is_empty() \
		or not _sector_at(at, true).is_empty() else CURSOR_ARROW
	queue_redraw()


func _stock_at(at: Vector2) -> Dictionary:
	for stock: Dictionary in _tree.get("stocks", []):
		if Rect2(stock["rect"]).has_point(at):
			return stock
	return {}


func _sector_at(at: Vector2, title_only: bool) -> Dictionary:
	for sector: Dictionary in _tree.get("sectors", []):
		var rect: Rect2 = sector["titleRect" if title_only else "rect"]
		if rect.has_point(at):
			return sector
	return {}


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_set_pointer(event.position)
	if not event is InputEventMouseButton or not event.pressed:
		return
	var left_click: bool = event.button_index == MOUSE_BUTTON_LEFT
	if not left_click and event.button_index != MOUSE_BUTTON_RIGHT:
		return
	var sector := _sector_at(event.position, left_click)
	if not sector.is_empty():
		sector_selected.emit(sector["id"])
		accept_event()
	elif left_click:
		var stock := _stock_at(event.position)
		if not stock.is_empty():
			ticker_selected.emit(stock["ticker"])
			accept_event()


func _get_tooltip(at_position: Vector2) -> String:
	var stock := _stock_at(at_position)
	if stock.is_empty():
		var sector := _sector_at(at_position, true)
		if sector.is_empty():
			return ""
		var sector_title := SmaKit.sector_label(sector["id"])
		return I18n.t("market.treemapHotSector" if sector["id"] in _hot_sectors else "market.heatmapTooltip",
			{"sector": sector_title})
	return I18n.t("market.treemapStock", {
		"name": stock["name"], "ticker": stock["ticker"],
		"last": SmaFormat.money(float(stock["last"])),
		"change": SmaFormat.pct(float(stock["changePct"]), 2),
		"cap": SmaFormat.compact(float(stock["marketCap"])),
		"reason": SmaKit.format_attribution(_state, stock["ticker"]),
	})


func _make_custom_tooltip(for_text: String) -> Control:
	var card := SmaKit.card(8)
	var copy := SmaKit.label(for_text, 12)
	copy.custom_minimum_size.x = 290.0
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(copy)
	return card


func _tile_color(change: float) -> Color:
	var absolute := absf(change)
	var amount := 0.18 * smoothstep(0.0, 0.15, absolute)
	amount += 0.68 * smoothstep(0.15, 5.0, absolute)
	var neutral := SmaUiTheme.PANEL_ALT
	var hue := SmaUiTheme.POSITIVE if change >= 0.0 else SmaUiTheme.NEGATIVE
	return neutral.srgb_to_linear().lerp(hue.srgb_to_linear(), amount).linear_to_srgb()


static func _tile_ink(fill: Color) -> Color:
	var linear := fill.srgb_to_linear()
	var luminance := linear.r * 0.2126 + linear.g * 0.7152 + linear.b * 0.0722
	return Color.BLACK if luminance >= 0.179 else Color.WHITE


func _draw() -> void:
	var font := SmaUiTheme.pixel_font_10()
	for sector: Dictionary in _tree.get("sectors", []):
		var title: Rect2 = sector["titleRect"]
		draw_rect(title, SmaUiTheme.PANEL)
		if title.size.x > 12.0 and title.size.y >= 10.0:
			var marked: bool = sector["id"] in _hot_sectors and title.size.x >= 24.0
			var inset := 11.0 if marked else 3.0
			if marked:
				draw_rect(Rect2(title.position + Vector2(3, floorf((title.size.y - 5.0) * 0.5)),
					Vector2(5, 5)), SmaUiTheme.GOLD)
			draw_string(font, title.position + Vector2(inset, 10), SmaKit.sector_label(sector["id"]),
				HORIZONTAL_ALIGNMENT_LEFT, title.size.x - inset - 3.0, 10, SmaUiTheme.TEXT)
	for stock: Dictionary in _tree.get("stocks", []):
		var tile: Rect2 = stock["rect"]
		var change := float(stock["changePct"])
		var fill := _tile_color(change)
		var ink := _tile_ink(fill)
		draw_rect(tile, fill)
		draw_rect(tile, SmaUiTheme.PANEL, false)
		var ticker: String = stock["ticker"]
		if _leaders.has(ticker) and tile.size.x >= 8.0 and tile.size.y >= 8.0:
			draw_rect(tile.grow(-1.0), ink, false, 2.0)
		var label_width := font.get_string_size(ticker, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		if tile.size.x < label_width + 8.0 or tile.size.y < 15.0:
			continue
		var two_lines := tile.size.x >= 56.0 and tile.size.y >= 33.0
		var baseline := tile.get_center().y + (0.0 if two_lines else 3.0)
		draw_string(font, Vector2(tile.position.x, baseline), ticker,
			HORIZONTAL_ALIGNMENT_CENTER, tile.size.x, 10, ink)
		if two_lines:
			draw_string(font, Vector2(tile.position.x, baseline + 12.0), SmaFormat.pct(change, 1),
				HORIZONTAL_ALIGNMENT_CENTER, tile.size.x, 10, ink)
	var hovered := _stock_at(_pointer)
	if not hovered.is_empty():
		draw_rect(hovered["rect"], SmaUiTheme.GOLD, false, 2.0)
