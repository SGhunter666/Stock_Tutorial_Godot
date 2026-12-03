class_name SmaMarketTreemap
extends Control

signal ticker_selected(ticker: String)
signal sector_selected(sector: String)

const UP_SHADES := [0.30, 0.50, 0.72]

var _state: Dictionary = {}
var _tree: Dictionary = {}
var _pointer := Vector2(-1, -1)


func _init() -> void:
	custom_minimum_size.y = 360.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_relayout)
	mouse_exited.connect(func(): _set_pointer(Vector2(-1, -1)))


func set_market_state(state: Dictionary) -> void:
	_state = state
	_relayout()


func _relayout() -> void:
	_tree = SmaTreemap.build_market_tree(_state, Rect2(Vector2.ZERO, size))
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
		return I18n.t("market.heatmapTooltip", {"sector": SmaKit.sector_label(sector["id"])})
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
	if absolute < 0.75:
		return Color("#26374d")
	var bucket := 2 if absolute >= 4.0 else (1 if absolute >= 2.25 else 0)
	return Color("#111c2d").lerp(SmaUiTheme.crt_value_color(change), UP_SHADES[bucket])


func _draw() -> void:
	var font := SmaUiTheme.pixel_font_10()
	for sector: Dictionary in _tree.get("sectors", []):
		var title: Rect2 = sector["titleRect"]
		draw_rect(title, Color("#121c2b"))
		if title.size.x > 12.0 and title.size.y >= 10.0:
			draw_string(font, title.position + Vector2(3, 10), SmaKit.sector_label(sector["id"]),
				HORIZONTAL_ALIGNMENT_LEFT, title.size.x - 6, 10, Color("#f6ce87"))
	for stock: Dictionary in _tree.get("stocks", []):
		var tile: Rect2 = stock["rect"]
		var change := float(stock["changePct"])
		draw_rect(tile, _tile_color(change))
		draw_rect(tile, Color("#0c1423"), false)
		var ticker: String = stock["ticker"]
		var label_width := font.get_string_size(ticker, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		if tile.size.x < label_width + 8.0 or tile.size.y < 15.0:
			continue
		var two_lines := tile.size.x >= 56.0 and tile.size.y >= 33.0
		var baseline := tile.get_center().y + (0.0 if two_lines else 3.0)
		draw_string(font, Vector2(tile.position.x, baseline), ticker,
			HORIZONTAL_ALIGNMENT_CENTER, tile.size.x, 10, Color.WHITE)
		if two_lines:
			draw_string(font, Vector2(tile.position.x, baseline + 12.0), SmaFormat.pct(change, 1),
				HORIZONTAL_ALIGNMENT_CENTER, tile.size.x, 10, Color.WHITE)
	var hovered := _stock_at(_pointer)
	if not hovered.is_empty():
		draw_rect(hovered["rect"], Color("#ffd876"), false, 2.0)
