## Canvas candle + volume chart with cached moving averages, optional Bollinger
## bands, horizontal history pan, price-alert / order lines, crosshair OHLC
## readout, volume MA, position cost lines and trade markers. Reads only the
## candles it is given; it never asks the engine for future data.
class_name SmaCandleChart
extends Control

signal visible_count_changed(count: int)
signal pan_changed(panned: bool)
signal chart_price_action(price: float, action: String)
signal user_drawings_changed(hlines: Array, trendlines: Array)
signal order_reprice_requested(order_id: String, new_price: float)
signal order_cancel_requested(order_id: String)

const MA_PERIODS := [5, 10, 20, 60]
const VMA_PERIOD := 5
const BOLL_PERIOD := 20
const VWAP_COLOR := Color("#f3bb56")
const MIN_VISIBLE := 20
const MAX_VISIBLE := 250
const DEFAULT_VISIBLE := 60
const DRAWING_HIT_RADIUS := 8.0
const CONTEXT_DELETE_DRAWING := 6
const CONTEXT_ALERT := 7
const EVENT_STYLE := {
	"earnings": ["E", Color("#fbbf24")],
	"dividend": ["D", Color("#5eead4")],
	"split": ["S", Color("#a5a0ff")],
}

var candles: Array = []
var title_text: String = ""
var timeframe: String = "1m"
var visible_count := DEFAULT_VISIBLE
var pan_offset := 0
var show_ma := true
var show_boll := false
var pixel_stepped := true
var subpane_mode := "volume"
var tool_mode := "pan"
var user_hlines: Array = []
var user_trendlines: Array = []
var show_vwap := false
var _trend_start: Dictionary = {}
var _drawing_anchors := PackedInt64Array()
var trade_markers: Array = []
var event_markers: Array = []
var _events_by_date := {}
var _event_hit_boxes := {}
var price_lines: Array = []
var comparison_label := ""
var comparison_closes := {}
var allow_price_actions := true
var candle_notes: Dictionary = {}
var long_cost := 0.0
var short_cost := 0.0

var _font: Font
var _font_size := 10
var _hover_index := -1
var _hover_pos := Vector2(-1, -1)
var _dragging := false
var _drag_start_x := 0.0
var _drag_start_pan := 0
var _ruler_dragging := false
var _ruler_active := false
var _ruler_start_abs := -1
var _ruler_end_abs := -1
var _ruler_start_price := 0.0
var _ruler_end_price := 0.0
var rr_plan: Dictionary = {}
var _visible_start := 0
var _ctx_menu: PopupMenu = null
var _ctx_price := 0.0
var _ctx_alert_price := 0.0
var _ctx_order_id := ""
var _ctx_drawing := {}
var _drawing_revision := 0
var _hover_order_id := ""
var _drag_order_id := ""
var _drag_order_origin := Vector2.ZERO
var _drag_order_axis := Vector2.ZERO
var _drag_order_original_price := 0.0
var _drag_order_preview := 0.0
var _touch_points := {}
var _touch_start := Vector2.ZERO
var _touch_pan := 0
var _touch_epoch := 0
var _touch_moved := false
var _pinch_start := 0.0
var _pinch_bars := 0
var _plot := Rect2()
var _left := 0.0
var _right := 0.0
var _top := 0.0
var _price_bottom := 0.0
var _volume_top := 0.0
var _volume_bottom := 0.0
var _slot := 0.0
var _visible: Array = []
var _low := 0.0
var _high := 0.0

var _cache_key := ""
var _ma_cache: Dictionary = {}
var _vma_cache: Array = []
var _boll_upper: Array = []
var _boll_lower: Array = []
var _macd_dif: Array = []
var _macd_dea: Array = []
var _macd_hist: Array = []
var _rsi_cache: Array = []
var _vwap_cache: Array[float] = []


func _init() -> void:
	custom_minimum_size = Vector2(320, 300)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	focus_mode = Control.FOCUS_NONE
	mouse_exited.connect(_on_mouse_exited)
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			_reset_touch())


func set_candles(next_candles: Array, next_timeframe: String = "1m",
		next_title: String = "") -> void:
	var tf_changed := timeframe != next_timeframe
	candles = next_candles
	_drawing_anchors.clear()
	timeframe = next_timeframe
	title_text = next_title
	if tf_changed:
		_trend_start.clear()
		_set_pan(0)
	else:
		_clamp_pan()
	_ensure_series_cache()
	queue_redraw()


func set_visible_count(count: int) -> void:
	var next_count := clampi(count, MIN_VISIBLE, MAX_VISIBLE)
	if next_count == visible_count:
		return
	visible_count = next_count
	_clamp_pan()
	visible_count_changed.emit(visible_count)
	queue_redraw()


func set_compare_series(next_candles: Array, label: String = "") -> void:
	comparison_closes.clear()
	for bar: Dictionary in next_candles:
		var close := float(bar.get("c", 0.0))
		if close > 0.0 and is_finite(close):
			comparison_closes[_candle_key(bar)] = close
	comparison_label = label
	queue_redraw()


func _candle_key(bar: Dictionary) -> String:
	return "%s|%s" % [bar.get("d", ""), bar.get("time", "")]


func _comparison_points() -> Dictionary:
	var values: Array[float] = []
	if comparison_closes.is_empty():
		return {"values": values, "strength": 0.0, "matched": 0}
	var main_base := 0.0
	var compare_base := 0.0
	var relative := 0.0
	var matched := 0
	for bar: Dictionary in _visible:
		var main_close := float(bar["c"])
		var compared := float(comparison_closes.get(_candle_key(bar), 0.0))
		if compared <= 0.0 or main_close <= 0.0:
			values.append(NAN)
			continue
		if compare_base <= 0.0:
			compare_base = compared
			main_base = main_close
		var ratio := compared / compare_base
		values.append(ratio * main_base)
		relative = (main_close / main_base - ratio) * 100.0
		matched += 1
	return {"values": values, "strength": relative, "matched": matched}


func set_indicators(ma_enabled: bool, boll_enabled: bool) -> void:
	if show_ma == ma_enabled and show_boll == boll_enabled:
		return
	show_ma = ma_enabled
	show_boll = boll_enabled
	queue_redraw()


func set_pixel_stepped(enabled: bool) -> void:
	if pixel_stepped == enabled:
		return
	pixel_stepped = enabled
	queue_redraw()


func set_subpane_mode(mode: String) -> void:
	var clean := mode if mode in ["volume", "macd", "rsi"] else "volume"
	if subpane_mode == clean:
		return
	subpane_mode = clean
	queue_redraw()


func set_tool_mode(mode: String) -> void:
	var clean := mode if mode in ["pan", "hline", "trendline", "ruler"] else "pan"
	tool_mode = clean
	if clean != "trendline":
		_trend_start.clear()
	if clean != "ruler":
		_ruler_dragging = false
		_ruler_active = false
	queue_redraw()


func set_user_drawings(lines: Array, trends: Array) -> void:
	user_hlines = lines.duplicate()
	user_trendlines = trends.duplicate(true)
	_trend_start.clear()
	_ctx_drawing.clear()
	_drawing_revision += 1
	queue_redraw()


func add_user_hline(price: float) -> void:
	var p := SmaFormat.round_to(maxf(0.01, price), 2)
	user_hlines.append(p)
	if user_hlines.size() > 8:
		user_hlines = user_hlines.slice(user_hlines.size() - 8)
	_emit_drawings()
	queue_redraw()


func remove_user_hline(index: int) -> void:
	if index >= 0 and index < user_hlines.size():
		user_hlines.remove_at(index)
		_emit_drawings()
		queue_redraw()


func remove_user_trendline(index: int) -> void:
	if index >= 0 and index < user_trendlines.size():
		user_trendlines.remove_at(index)
		_emit_drawings()
		queue_redraw()


func clear_user_drawings() -> void:
	user_hlines.clear()
	user_trendlines.clear()
	_trend_start.clear()
	_ruler_active = false
	_ruler_dragging = false
	_emit_drawings()
	queue_redraw()


func _emit_drawings() -> void:
	_ctx_drawing.clear()
	_drawing_revision += 1
	user_drawings_changed.emit(user_hlines.duplicate(), user_trendlines.duplicate(true))


func _select_trend_anchor(point: Vector2) -> void:
	if _visible.is_empty() or _slot <= 0.0:
		return
	var index := clampi(floori((point.x - _left) / _slot), 0, _visible.size() - 1)
	var anchor := SmaIndicators.candle_anchor(_visible[index])
	var price := SmaFormat.round_to(maxf(0.01, _price_from_y(point.y)), 4)
	if _trend_start.is_empty() or _trend_start["d1"] == anchor:
		_trend_start = {"d1": anchor, "p1": price}
		queue_redraw()
		return
	var line := _trend_start
	line["d2"] = anchor
	line["p2"] = price
	user_trendlines.append(line)
	if user_trendlines.size() > 6:
		user_trendlines.pop_front()
	_trend_start = {}
	_emit_drawings()
	queue_redraw()


func set_vwap(enabled: bool) -> void:
	show_vwap = enabled
	queue_redraw()


func reset_pan() -> void:
	_set_pan(0)
	queue_redraw()


func pan_to_daily_session(date: String) -> void:
	for index in range(candles.size() - 1, -1, -1):
		if String(candles[index]["d"]) > date:
			continue
		if index + 1 < visible_count:
			set_visible_count(index + 1)
		_set_pan(candles.size() - 1 - index)
		queue_redraw()
		return


func is_panned() -> bool:
	return pan_offset > 0


func set_trade_markers(next_markers: Array) -> void:
	trade_markers = next_markers
	queue_redraw()


func set_candle_notes(next_notes: Dictionary) -> void:
	candle_notes = next_notes
	queue_redraw()


func set_price_lines(next_lines: Array) -> void:
	price_lines = next_lines
	if _drag_order_id != "" and not price_lines.any(func(line):
		return line is Dictionary and line.get("orderId") == _drag_order_id \
			and bool(line.get("draggable", false))):
		_drag_order_id = ""
	queue_redraw()


func set_position_cost(next_long_cost: float, next_short_cost: float) -> void:
	long_cost = maxf(0.0, next_long_cost)
	short_cost = maxf(0.0, next_short_cost)
	queue_redraw()


func _max_pan() -> int:
	return maxi(0, candles.size() - mini(visible_count, candles.size()))


func _clamp_pan() -> void:
	_set_pan(clampi(pan_offset, 0, _max_pan()))


func _set_pan(next_pan: int) -> void:
	var clamped := clampi(next_pan, 0, _max_pan())
	if clamped == pan_offset:
		return
	var was_panned := pan_offset > 0
	pan_offset = clamped
	var now_panned := pan_offset > 0
	if was_panned != now_panned:
		pan_changed.emit(now_panned)


func _series_signature() -> String:
	if candles.is_empty():
		return "empty"
	var first: Dictionary = candles[0]
	var last: Dictionary = candles[-1]
	return "%s|%d|%s|%s|%.4f|%.4f|%.4f|%s" % [
		timeframe, candles.size(), String(first.get("d", "")), String(last.get("d", "")),
		float(last.get("c", 0.0)), float(last.get("h", 0.0)), float(last.get("l", 0.0)),
		str(last.get("v", 0)),
	]


func _ensure_series_cache() -> void:
	var sig := _series_signature()
	if sig == _cache_key:
		return
	_cache_key = sig
	_ma_cache.clear()
	_vma_cache.clear()
	_boll_upper.clear()
	_boll_lower.clear()
	_macd_dif.clear()
	_macd_dea.clear()
	_macd_hist.clear()
	_rsi_cache.clear()
	_vwap_cache.clear()
	if candles.is_empty():
		return
	for period in MA_PERIODS:
		_ma_cache[period] = _moving_average(period, "c")
	_vma_cache = _moving_average(VMA_PERIOD, "v")
	_compute_bollinger()
	var closes: Array = []
	for bar in candles:
		closes.append(float(bar.get("c", 0.0)))
	var macd := SmaIndicators.macd_series(closes, 12, 26, 9)
	_macd_dif = macd["dif"]
	_macd_dea = macd["dea"]
	_macd_hist = macd["hist"]
	_rsi_cache = SmaIndicators.rsi_series(closes, 14)
	if timeframe in ["1m", "5m", "15m"]:
		_vwap_cache = SmaIndicators.session_vwap(candles)


func _compute_bollinger() -> void:
	var n := candles.size()
	_boll_upper.resize(n)
	_boll_lower.resize(n)
	var mid_series: Array = _ma_cache.get(BOLL_PERIOD, [])
	for index in n:
		if index < BOLL_PERIOD - 1 or mid_series.size() != n:
			_boll_upper[index] = NAN
			_boll_lower[index] = NAN
			continue
		var mean := float(mid_series[index])
		var sum_sq := 0.0
		for offset in range(index - BOLL_PERIOD + 1, index + 1):
			var diff := float(candles[offset].get("c", 0.0)) - mean
			sum_sq += diff * diff
		var std := sqrt(sum_sq / float(BOLL_PERIOD))
		_boll_upper[index] = mean + 2.0 * std
		_boll_lower[index] = mean - 2.0 * std


func _draw() -> void:
	_event_hit_boxes.clear()
	var use_12 := SmaUiTheme.font_scale >= 1.15
	_font = SmaUiTheme.pixel_font_12() if use_12 else SmaUiTheme.pixel_font_10()
	var title_f := SmaUiTheme.resolve_font(12, false)
	var title_font: Font = title_f["font"]
	var title_px := int(title_f["size"])
	_font_size = 12 if use_12 else 10
	draw_rect(Rect2(Vector2.ZERO, size), Color("#04070e"))
	draw_rect(Rect2(2, 2, maxf(0.0, size.x - 4.0), maxf(0.0, size.y - 4.0)), SmaUiTheme.CRT_BG)
	if title_text != "":
		draw_string(title_font, Vector2(12, 20), title_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, Color("#b8d0eb"))
	if candles.is_empty():
		draw_string(title_font, Vector2(12, size.y * 0.5), I18n.t("chart.no_data"),
			HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, Color("#88a8cc"))
		return
	_ensure_series_cache()
	var count := mini(visible_count, candles.size())
	if count <= 0:
		return
	var max_start := maxi(0, candles.size() - count)
	var start := clampi(max_start - pan_offset, 0, max_start)
	_visible_start = start
	_visible = candles.slice(start, start + count)
	_left = 12.0
	_right = size.x - (82.0 if use_12 else 74.0)
	_top = 80.0 if timeframe == "1D" and not event_markers.is_empty() else 62.0
	_price_bottom = size.y - (94.0 if subpane_mode != "volume" else 76.0)
	_volume_top = _price_bottom + 14.0
	_volume_bottom = size.y - 22.0
	if _right <= _left or _price_bottom <= _top:
		return
	_low = INF
	_high = -INF
	var max_volume := 1.0
	for index in _visible.size():
		var bar: Dictionary = _visible[index]
		_low = minf(_low, float(bar["l"]))
		_high = maxf(_high, float(bar["h"]))
		max_volume = maxf(max_volume, float(bar.get("v", 0)))
		if show_boll and start + index < _boll_upper.size():
			var u := float(_boll_upper[start + index])
			var l := float(_boll_lower[start + index])
			if not is_nan(u):
				_high = maxf(_high, u)
			if not is_nan(l):
				_low = minf(_low, l)
	if timeframe == "1m":
		# Hold the initial scale steady while the first few quotes move the body.
		var opening_price := float(_visible[0]["o"])
		var half_range := maxf(0.06, opening_price * 0.003)
		_low = minf(_low, maxf(0.0, opening_price - half_range))
		_high = maxf(_high, opening_price + half_range)
	if not rr_plan.is_empty():
		var rr_s := float(rr_plan.get("stop", 0.0))
		var rr_t := float(rr_plan.get("target", 0.0))
		if rr_s > 0.0:
			_low = minf(_low, rr_s)
			_high = maxf(_high, rr_s)
		if rr_t > 0.0:
			_low = minf(_low, rr_t)
			_high = maxf(_high, rr_t)
	var comparison := _comparison_points()
	if int(comparison["matched"]) >= 2:
		for value: float in comparison["values"]:
			if not is_nan(value):
				_low = minf(_low, value)
				_high = maxf(_high, value)
	for line: Dictionary in price_lines:
		if bool(line.get("fitRange", false)) and float(line.get("price", 0.0)) > 0.0:
			_low = minf(_low, float(line["price"]))
			_high = maxf(_high, float(line["price"]))
	if _high - _low < 0.0001:
		_high += 0.5
		_low -= 0.5
	var padding := (_high - _low) * 0.08
	_high += padding
	_low -= padding
	if _drag_order_id != "":
		_low = _drag_order_axis.x
		_high = _drag_order_axis.y
	_slot = (_right - _left) / float(count)
	_plot = Rect2(_left, _top, _right - _left, _volume_bottom - _top)
	# Keep the crosshair under the pointer while live candles append or the
	# redraw timer fires; only its bar index is recomputed.
	_hover_index = -1
	if _hover_pos.x >= 0.0 and _plot.has_point(_hover_pos):
		_hover_index = clampi(int(floor((_hover_pos.x - _left) / _slot)),
			0, _visible.size() - 1)

	for index in _visible.size():
		if start + index < _vma_cache.size():
			var vval := float(_vma_cache[start + index])
			if not is_nan(vval):
				max_volume = maxf(max_volume, vval)
	var body_width := maxf(1.5, _slot * 0.62)
	if timeframe == "1m":
		body_width = minf(body_width, 24.0)
	_draw_grid()
	if subpane_mode == "macd":
		_draw_macd(start, body_width)
	elif subpane_mode == "rsi":
		_draw_rsi(start)
	else:
		_draw_volume(max_volume, body_width)
		_draw_vma(start, max_volume)
	if show_boll:
		_draw_bollinger(start)
	_draw_candles(body_width)
	_draw_comparison(comparison)
	if show_ma:
		_draw_ma_lines(start)
	_draw_cost_lines()
	_draw_price_lines()
	_draw_rr_zone()
	var hovered_drawing := _hit_user_drawing(_hover_pos)
	_draw_user_hlines(hovered_drawing)
	_draw_trendlines(hovered_drawing)
	if show_vwap and timeframe in ["1m", "5m", "15m"]:
		_draw_vwap()
	_draw_ruler(start)
	_draw_trade_markers(start)
	_draw_last_price()
	_draw_legend(start)
	_draw_time_axis()
	_draw_event_markers()
	if _hover_index >= 0 and _hover_index < _visible.size():
		_draw_crosshair()


func _draw_comparison(data: Dictionary) -> void:
	if int(data["matched"]) < 2:
		return
	var values: Array[float] = data["values"]
	var ink := Color("#fbbf24")
	for index in range(1, values.size()):
		if is_nan(values[index - 1]) or is_nan(values[index]):
			continue
		var left_x := _left + _slot * (index - 0.5)
		draw_line(Vector2(left_x, _price_y(values[index - 1])),
			Vector2(left_x + _slot, _price_y(values[index])), ink, 1.25)
	var legend := I18n.t("chart.compareStrength", {"label": comparison_label,
		"strength": SmaFormat.pct(float(data["strength"]), 1)})
	var width := _font.get_string_size(legend, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x
	if width < _right - _left:
		draw_string(_font, Vector2(_right - width, 20), legend, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, ink)


func _moving_average(period: int, field: String) -> Array:
	var result: Array = []
	result.resize(candles.size())
	var total := 0.0
	for index in candles.size():
		total += float(candles[index].get(field, 0.0))
		if index >= period:
			total -= float(candles[index - period].get(field, 0.0))
		result[index] = total / float(period) if index >= period - 1 else NAN
	return result


func _draw_grid() -> void:
	var pixel := SmaUiTheme.is_pixel()
	var crt_border := Color("#3d608c")
	var crt_dim := Color("#88a8cc")
	var h_col := Color(crt_border.r, crt_border.g, crt_border.b, 0.58)
	var v_col := Color(crt_border.r, crt_border.g, crt_border.b, 0.38)
	for step in 5:
		var ratio := float(step) / 4.0
		var y := roundf(lerpf(_top, _price_bottom, ratio)) if pixel else lerpf(_top, _price_bottom, ratio)
		if pixel:
			var x_cur := _left
			while x_cur < _right:
				draw_rect(Rect2(x_cur, y, 2.0, 1.0), h_col)
				x_cur += 5.0
		else:
			draw_line(Vector2(_left, y), Vector2(_right, y), h_col, 1.0)
		var price := lerpf(_high, _low, ratio)
		draw_string(_font, Vector2(_right + 6, y + 3), SmaFormat.num(price, 2),
			HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, crt_dim)
	for step in 4:
		var ratio := float(step) / 3.0
		var x := roundf(lerpf(_left, _right, ratio)) if pixel else lerpf(_left, _right, ratio)
		if pixel:
			var y_cur := _top
			while y_cur < _volume_bottom:
				draw_rect(Rect2(x, y_cur, 1.0, 2.0), v_col)
				y_cur += 5.0
		else:
			draw_line(Vector2(x, _top), Vector2(x, _volume_bottom), v_col, 1.0)
	if pixel:
		draw_rect(Rect2(_left - 2.0, _top - 2.0, (_right - _left) + 4.0,
			(_volume_bottom - _top) + 4.0), crt_border, false, 2.0)


func _draw_volume(max_volume: float, body_width: float) -> void:
	var pixel := SmaUiTheme.is_pixel()
	for index in _visible.size():
		var bar: Dictionary = _visible[index]
		var color := SmaUiTheme.CRT_POSITIVE if float(bar["c"]) >= float(bar["o"]) \
			else SmaUiTheme.CRT_NEGATIVE
		var volume := float(bar.get("v", 0))
		var height := (volume / max_volume) * maxf(2.0, _volume_bottom - _volume_top)
		var x := _left + _slot * (float(index) + 0.5)
		if pixel:
			var w := maxf(2.0, roundf(body_width))
			var h := maxf(2.0, roundf(height / 2.0) * 2.0) if volume > 0.0 else 0.0
			if h > 0.0:
				draw_rect(Rect2(roundf(x - w * 0.5), roundf(_volume_bottom) - h, w, h),
					Color(color.r, color.g, color.b, 0.46))
		else:
			draw_rect(Rect2(x - body_width * 0.5, _volume_bottom - height,
				body_width, height), Color(color.r, color.g, color.b, 0.38))
	var sep_col := Color(SmaUiTheme.BORDER.r, SmaUiTheme.BORDER.g, SmaUiTheme.BORDER.b, 0.45)
	if pixel:
		draw_rect(Rect2(_left, roundf(_volume_top), _right - _left, 1.0), sep_col)
	else:
		draw_line(Vector2(_left, _volume_top), Vector2(_right, _volume_top), sep_col, 1.0)


func _draw_macd(start: int, body_width: float) -> void:
	var pixel := SmaUiTheme.is_pixel()
	var sep_col := Color(SmaUiTheme.BORDER.r, SmaUiTheme.BORDER.g, SmaUiTheme.BORDER.b, 0.5)
	draw_rect(Rect2(_left, roundf(_volume_top), _right - _left, 1.0), sep_col)
	var max_abs := 0.05
	for i in _visible.size():
		var idx := start + i
		if idx >= _macd_dif.size():
			break
		for arr in [_macd_dif, _macd_dea, _macd_hist]:
			var v := float(arr[idx])
			if not is_nan(v):
				max_abs = maxf(max_abs, absf(v))
	max_abs *= 1.12
	var y_zero := lerpf(_volume_bottom, _volume_top, 0.5)
	draw_line(Vector2(_left, roundf(y_zero)), Vector2(_right, roundf(y_zero)),
		Color("#4a6b94", 0.55), 1.0)
	draw_string(_font, Vector2(_right + 6, y_zero + 3), "0.00",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#88a8cc"))

	var dif_pts := PackedVector2Array()
	var dea_pts := PackedVector2Array()
	for i in _visible.size():
		var idx := start + i
		if idx >= _macd_dif.size():
			break
		var x := _left + _slot * (float(i) + 0.5)
		var h_val := float(_macd_hist[idx])
		if not is_nan(h_val):
			var y_h := y_zero - (h_val / max_abs) * ((_volume_bottom - _volume_top) * 0.46)
			var col := SmaUiTheme.CRT_POSITIVE if h_val >= 0.0 else SmaUiTheme.CRT_NEGATIVE
			var w := maxf(2.0, roundf(body_width * 0.72)) if pixel else maxf(1.5, body_width * 0.68)
			var top_y := minf(y_zero, y_h)
			var bh := maxf(1.0, absf(y_h - y_zero))
			draw_rect(Rect2(roundf(x - w * 0.5), roundf(top_y), w, roundf(bh)),
				Color(col.r, col.g, col.b, 0.65))
		var d_val := float(_macd_dif[idx])
		if not is_nan(d_val):
			var yd := y_zero - (d_val / max_abs) * ((_volume_bottom - _volume_top) * 0.46)
			dif_pts.append(Vector2(x, clampf(yd, _volume_top + 1.0, _volume_bottom - 1.0)))
		var s_val := float(_macd_dea[idx])
		if not is_nan(s_val):
			var ys := y_zero - (s_val / max_abs) * ((_volume_bottom - _volume_top) * 0.46)
			dea_pts.append(Vector2(x, clampf(ys, _volume_top + 1.0, _volume_bottom - 1.0)))
	_draw_series(dif_pts, Color("#38bdf8"), 1.3)
	_draw_series(dea_pts, Color("#fbbf24"), 1.2)


func _draw_rsi(start: int) -> void:
	var sep_col := Color(SmaUiTheme.BORDER.r, SmaUiTheme.BORDER.g, SmaUiTheme.BORDER.b, 0.5)
	draw_rect(Rect2(_left, roundf(_volume_top), _right - _left, 1.0), sep_col)
	var y70 := lerpf(_volume_bottom, _volume_top, 0.70)
	var y30 := lerpf(_volume_bottom, _volume_top, 0.30)
	draw_rect(Rect2(_left, _volume_top, _right - _left, y70 - _volume_top),
		Color(SmaUiTheme.CRT_NEGATIVE.r, SmaUiTheme.CRT_NEGATIVE.g, SmaUiTheme.CRT_NEGATIVE.b, 0.08))
	draw_rect(Rect2(_left, y30, _right - _left, _volume_bottom - y30),
		Color(SmaUiTheme.CRT_POSITIVE.r, SmaUiTheme.CRT_POSITIVE.g, SmaUiTheme.CRT_POSITIVE.b, 0.08))
	draw_line(Vector2(_left, roundf(y70)), Vector2(_right, roundf(y70)),
		Color(SmaUiTheme.CRT_NEGATIVE.r, SmaUiTheme.CRT_NEGATIVE.g, SmaUiTheme.CRT_NEGATIVE.b, 0.55), 1.0)
	draw_line(Vector2(_left, roundf(y30)), Vector2(_right, roundf(y30)),
		Color(SmaUiTheme.CRT_POSITIVE.r, SmaUiTheme.CRT_POSITIVE.g, SmaUiTheme.CRT_POSITIVE.b, 0.55), 1.0)
	draw_string(_font, Vector2(_right + 6, y70 + 3), "70",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, SmaUiTheme.CRT_NEGATIVE)
	draw_string(_font, Vector2(_right + 6, y30 + 3), "30",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, SmaUiTheme.CRT_POSITIVE)
	var pts := PackedVector2Array()
	for i in _visible.size():
		var idx := start + i
		if idx >= _rsi_cache.size():
			break
		var r := float(_rsi_cache[idx])
		if is_nan(r):
			continue
		var x := _left + _slot * (float(i) + 0.5)
		var yr := lerpf(_volume_bottom, _volume_top, clampf(r, 0.0, 100.0) / 100.0)
		pts.append(Vector2(x, yr))
	_draw_series(pts, Color("#c084fc"), 1.5)


func set_rr_plan(plan: Dictionary) -> void:
	rr_plan = plan.duplicate(true)
	queue_redraw()


func _draw_rr_zone() -> void:
	if rr_plan.is_empty():
		return
	var entry := float(rr_plan.get("entry", 0.0))
	var stop := float(rr_plan.get("stop", 0.0))
	var target := float(rr_plan.get("target", 0.0))
	if entry <= 0.0 or stop <= 0.0 or target <= 0.0:
		return
	var span_bars := mini(22, maxi(6, _visible.size() / 3))
	var x_end := _right
	var x_start := maxf(_left, _right - _slot * float(span_bars))
	var y_entry := clampf(_price_y(entry), _top, _price_bottom)
	var y_stop := clampf(_price_y(stop), _top, _price_bottom)
	var y_target := clampf(_price_y(target), _top, _price_bottom)
	var w := maxf(4.0, x_end - x_start)

	# Green Take-Profit reward box
	var tp_top := minf(y_entry, y_target)
	var tp_h := maxf(2.0, absf(y_target - y_entry))
	draw_rect(Rect2(x_start, tp_top, w, tp_h),
		Color(SmaUiTheme.CRT_POSITIVE.r, SmaUiTheme.CRT_POSITIVE.g, SmaUiTheme.CRT_POSITIVE.b, 0.16))
	draw_line(Vector2(x_start, roundf(y_target)), Vector2(x_end, roundf(y_target)),
		SmaUiTheme.CRT_POSITIVE, 1.5)

	# Red Stop-Loss risk box
	var sl_top := minf(y_entry, y_stop)
	var sl_h := maxf(2.0, absf(y_stop - y_entry))
	draw_rect(Rect2(x_start, sl_top, w, sl_h),
		Color(SmaUiTheme.CRT_NEGATIVE.r, SmaUiTheme.CRT_NEGATIVE.g, SmaUiTheme.CRT_NEGATIVE.b, 0.18))
	draw_line(Vector2(x_start, roundf(y_stop)), Vector2(x_end, roundf(y_stop)),
		SmaUiTheme.CRT_NEGATIVE, 1.5)

	# Reserve separate lanes inside the plot, including short trades and
	# off-scale stops. Leave the price axis to the last-price marker.
	var rr := float(rr_plan.get("rrRatio", 0.0))
	var by := clampf(y_entry - 8.0, _top + 17.0, _price_bottom - 33.0)
	for take_profit in [true, false]:
		var price := target if take_profit else stop
		var y := y_target if take_profit else y_stop
		var ink := SmaUiTheme.CRT_POSITIVE if take_profit else SmaUiTheme.CRT_NEGATIVE
		var text := ("TP " if take_profit else "SL ") + SmaFormat.money(price)
		var full := text + " (%+.1f%%)" % ((price / entry - 1.0) * 100.0)
		if _font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 8 <= w:
			text = full
		var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 6.0
		var x := roundf(x_end - width - 4.0)
		var top := clampf(y, _top + 1, by - 15) if price > entry else clampf(y - 14, by + 17, _price_bottom - 15)
		draw_rect(Rect2(x, roundf(top), width, 14), Color(0.05, 0.10, 0.18, 0.94))
		draw_string(_font, Vector2(x + 3, roundf(top) + 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ink)
	if rr > 0.0:
		var badge := "R:R 1 : %.2f" % rr
		var bw := _font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 10.0
		var bx := x_end - bw - 4.0
		var bcol := SmaUiTheme.CRT_POSITIVE if rr >= 2.0 else (SmaUiTheme.GOLD if rr >= 1.2 else SmaUiTheme.WARNING)
		draw_rect(Rect2(roundf(bx), roundf(by), roundf(bw), 16.0), Color(0.05, 0.10, 0.18, 0.94))
		draw_rect(Rect2(roundf(bx), roundf(by), roundf(bw), 16.0), bcol, false, 1.5)
		draw_string(_font, Vector2(roundf(bx) + 5.0, roundf(by) + 12.0), badge,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, bcol)


func _draw_user_hlines(hit: Dictionary) -> void:
	var tint := Color("#f472b6")
	for i in user_hlines.size():
		var hovered: bool = hit.get("kind") == "hline" and hit.get("index") == i
		_draw_dashed_line(float(user_hlines[i]), tint.lightened(0.34) if hovered else tint,
			"S/R", false, false, hovered)


func _draw_vwap() -> void:
	if _vwap_cache.size() != candles.size():
		return
	for i in range(1, _visible.size()):
		var index := _visible_start + i
		if _visible[i]["d"] != _visible[i - 1]["d"] or is_nan(_vwap_cache[index]) or is_nan(_vwap_cache[index - 1]):
			continue
		var left := Vector2(_left + (i - 0.5) * _slot, _price_y(_vwap_cache[index - 1]))
		var right := Vector2(_left + (i + 0.5) * _slot, _price_y(_vwap_cache[index]))
		_draw_clipped_price_segment(left, right, VWAP_COLOR)


func _draw_trendlines(hit: Dictionary) -> void:
	if (user_trendlines.is_empty() and _trend_start.is_empty()) or candles.size() < 2:
		return
	var anchors := _trend_anchors()
	var tint := Color("#ec9ddd")
	for i in user_trendlines.size():
		var line: Dictionary = user_trendlines[i]
		var hovered: bool = hit.get("kind") == "trendline" and hit.get("index") == i
		_draw_clipped_price_segment(_trend_point(anchors, line["d1"], line["p1"]),
			_trend_point(anchors, line["d2"], line["p2"]), tint.lightened(0.34) if hovered else tint,
			2.5 if hovered else 1.5)
	if not _trend_start.is_empty():
		var point := _trend_point(anchors, _trend_start["d1"], _trend_start["p1"])
		if _in_price_plot(point):
			draw_rect(Rect2(point - Vector2(2, 2), Vector2(5, 5)), tint)


func _trend_anchors() -> PackedInt64Array:
	if _drawing_anchors.is_empty():
		for bar: Dictionary in candles:
			_drawing_anchors.append(Time.get_unix_time_from_datetime_string(SmaIndicators.candle_anchor(bar)))
	return _drawing_anchors


func _hit_user_drawing(point: Vector2) -> Dictionary:
	if not _in_price_plot(point):
		return {}
	var hit := {}
	var nearest := DRAWING_HIT_RADIUS
	for i in user_hlines.size():
		var y := _price_y(float(user_hlines[i]))
		var gap := absf(point.y - y)
		if y >= _top and y <= _price_bottom and gap <= nearest:
			hit = {"kind": "hline", "index": i}
			nearest = gap
	if user_trendlines.is_empty() or candles.size() < 2:
		return hit
	var anchors := _trend_anchors()
	for i in user_trendlines.size():
		var line: Dictionary = user_trendlines[i]
		var segment := _clip_price_segment(_trend_point(anchors, line["d1"], line["p1"]),
			_trend_point(anchors, line["d2"], line["p2"]))
		if segment.size() != 2 or segment[0].is_equal_approx(segment[1]):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(point, segment[0], segment[1])
		var gap := point.distance_to(closest)
		if gap <= nearest:
			hit = {"kind": "trendline", "index": i}
			nearest = gap
	return hit


func _trend_point(anchors: PackedInt64Array, stamp: String, price: float) -> Vector2:
	var index := SmaIndicators.candle_anchor_index(anchors, Time.get_unix_time_from_datetime_string(stamp))
	return Vector2(_left + (index - _visible_start + 0.5) * _slot, _price_y(price))


func _draw_clipped_price_segment(from: Vector2, to: Vector2, tint: Color, width: float = 1.5) -> void:
	var points := _clip_price_segment(from, to)
	if points.size() == 2:
		draw_line(points[0], points[1], tint, width)


func _clip_price_segment(from: Vector2, to: Vector2) -> Array[Vector2]:
	var rect := Rect2(_left, _top, _right - _left, _price_bottom - _top)
	var points: Array[Vector2] = []
	if rect.has_point(from):
		points.append(from)
	if rect.has_point(to):
		points.append(to)
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in 4:
		if points.size() >= 2:
			break
		var hit: Variant = Geometry2D.segment_intersects_segment(from, to, corners[i], corners[(i + 1) % 4])
		if hit is Vector2 and (points.is_empty() or not points[0].is_equal_approx(hit)):
			points.append(hit)
	return points


func _draw_ruler(start: int) -> void:
	if not _ruler_active or _ruler_start_abs < 0 or _ruler_end_abs < 0:
		return
	var vis_a := clampi(_ruler_start_abs - start, 0, maxi(0, _visible.size() - 1))
	var vis_b := clampi(_ruler_end_abs - start, 0, maxi(0, _visible.size() - 1))
	var x1 := _left + _slot * (float(vis_a) + 0.5)
	var x2 := _left + _slot * (float(vis_b) + 0.5)
	var y1 := clampf(_price_y(_ruler_start_price), _top, _price_bottom)
	var y2 := clampf(_price_y(_ruler_end_price), _top, _price_bottom)
	var diff := _ruler_end_price - _ruler_start_price
	var pct := (diff / maxf(0.01, _ruler_start_price)) * 100.0
	var bars := absi(_ruler_end_abs - _ruler_start_abs) + 1
	var col := SmaUiTheme.crt_value_color(diff)
	var rect := Rect2(minf(x1, x2), minf(y1, y2), maxf(2.0, absf(x2 - x1)), maxf(2.0, absf(y2 - y1)))
	draw_rect(rect, Color(col.r, col.g, col.b, 0.16))
	draw_rect(rect, col, false, 1.5)
	draw_line(Vector2(x1, y1), Vector2(x2, y2), col, 1.5)
	var tag := "%s (%s) · %d" % [
		SmaFormat.signed_money(diff), SmaFormat.pct(pct, 2), bars,
	]
	var tag_w := _font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
	var bx := clampf((x1 + x2) * 0.5 - tag_w * 0.5, _left + 4.0, _right - tag_w - 4.0)
	var by := clampf(minf(y1, y2) - 20.0, _top + 4.0, _price_bottom - 20.0)
	draw_rect(Rect2(roundf(bx), roundf(by), roundf(tag_w), 17.0), Color(0.05, 0.10, 0.18, 0.94))
	draw_rect(Rect2(roundf(bx), roundf(by), roundf(tag_w), 17.0), col, false, 1.5)
	draw_string(_font, Vector2(roundf(bx) + 6.0, roundf(by) + 12.0), tag,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)


func _draw_candles(body_width: float) -> void:
	var pixel := SmaUiTheme.is_pixel()
	for index in _visible.size():
		var bar: Dictionary = _visible[index]
		var open_price := float(bar["o"])
		var close_price := float(bar["c"])
		var high_price := float(bar["h"])
		var low_price := float(bar["l"])
		var x := _left + _slot * (float(index) + 0.5)
		var y_open := _price_y(open_price)
		var y_close := _price_y(close_price)
		var y_high := _price_y(high_price)
		var y_low := _price_y(low_price)
		var color := SmaUiTheme.CRT_POSITIVE if close_price >= open_price else SmaUiTheme.CRT_NEGATIVE
		if pixel:
			x = roundf(x)
			y_open = roundf(y_open)
			y_close = roundf(y_close)
			y_high = roundf(y_high)
			y_low = roundf(y_low)
			var w := maxf(2.0, roundf(body_width))
			draw_rect(Rect2(x - 1.0, y_high, 2.0, maxf(1.0, y_low - y_high)), color)
			var body_top := minf(y_open, y_close)
			var body_height := maxf(2.0, absf(y_close - y_open))
			var rect := Rect2(roundf(x - w * 0.5), body_top, w, body_height)
			draw_rect(rect, color)
			if w >= 5.0 and body_height >= 4.0:
				draw_rect(rect, Color(0, 0, 0, 0.35), false, 1.0)
		else:
			draw_line(Vector2(x, y_high), Vector2(x, y_low), color, 1.0)
			var body_top := minf(y_open, y_close)
			var body_height := maxf(1.0, absf(y_close - y_open))
			draw_rect(Rect2(x - body_width * 0.5, body_top, body_width, body_height), color)


func _draw_series(points: PackedVector2Array, col: Color, width: float = 1.2) -> void:
	if points.size() < 2:
		return
	if not (SmaUiTheme.is_pixel() and pixel_stepped):
		draw_polyline(points, col, width, true)
		return
	for i in range(points.size() - 1):
		var x0 := roundf(points[i].x / 2.0) * 2.0
		var y0 := roundf(points[i].y / 2.0) * 2.0
		var x1 := roundf(points[i + 1].x / 2.0) * 2.0
		var y1 := roundf(points[i + 1].y / 2.0) * 2.0
		var mid_x := roundf(((x0 + x1) * 0.5) / 2.0) * 2.0
		if mid_x > x0:
			draw_rect(Rect2(x0, y0 - 1.0, mid_x - x0, 2.0), col)
		draw_rect(Rect2(mid_x, minf(y0, y1) - 1.0, 2.0, absf(y1 - y0) + 2.0), col)
		if x1 > mid_x + 2.0:
			draw_rect(Rect2(mid_x + 2.0, y1 - 1.0, x1 - (mid_x + 2.0), 2.0), col)


func _draw_bollinger(start: int) -> void:
	var band_color := Color(SmaUiTheme.INFO.r, SmaUiTheme.INFO.g, SmaUiTheme.INFO.b, 0.65)
	for series in [_boll_upper, _boll_lower]:
		var points := PackedVector2Array()
		for index in _visible.size():
			if start + index >= series.size():
				continue
			var value := float(series[start + index])
			if is_nan(value):
				if points.size() > 1:
					_draw_series(points, band_color, 1.0)
				points = PackedVector2Array()
				continue
			points.append(Vector2(_left + _slot * (float(index) + 0.5), _price_y(value)))
		if points.size() > 1:
			_draw_series(points, band_color, 1.0)


func _draw_ma_lines(start: int) -> void:
	var colors := [SmaUiTheme.ACCENT, SmaUiTheme.WARNING, SmaUiTheme.INFO, Color("#a78bfa")]
	for period_index in MA_PERIODS.size():
		var period: int = MA_PERIODS[period_index]
		var series: Array = _ma_cache.get(period, [])
		if series.is_empty():
			continue
		var points := PackedVector2Array()
		for index in _visible.size():
			var value := float(series[start + index])
			if is_nan(value):
				if points.size() > 1:
					_draw_series(points, colors[period_index], 1.2)
				points = PackedVector2Array()
				continue
			points.append(Vector2(_left + _slot * (float(index) + 0.5), _price_y(value)))
		if points.size() > 1:
			_draw_series(points, colors[period_index], 1.2)


func _draw_vma(start: int, max_volume: float) -> void:
	if _vma_cache.is_empty():
		return
	var vma_col := Color(SmaUiTheme.INFO.r, SmaUiTheme.INFO.g, SmaUiTheme.INFO.b, 0.9)
	var points := PackedVector2Array()
	for index in _visible.size():
		var value := float(_vma_cache[start + index])
		if is_nan(value):
			if points.size() > 1:
				_draw_series(points, vma_col, 1.1)
			points = PackedVector2Array()
			continue
		var ratio := clampf(value / max_volume, 0.0, 1.0)
		points.append(Vector2(_left + _slot * (float(index) + 0.5),
			lerpf(_volume_bottom, _volume_top, ratio)))
	if points.size() > 1:
		_draw_series(points, vma_col, 1.1)


func _draw_cost_lines() -> void:
	_draw_dashed_line(long_cost, SmaUiTheme.WARNING, I18n.t("chart.costLong"), true)
	_draw_dashed_line(short_cost, SmaUiTheme.CRT_NEGATIVE, I18n.t("chart.costShort"), true)


func _draw_price_lines() -> void:
	for entry in price_lines:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var price := float(entry.get("price", 0.0))
		var label := String(entry.get("label", ""))
		var color: Color = entry.get("color", SmaUiTheme.INFO)
		var order_id := String(entry.get("orderId", ""))
		if order_id != "" and order_id == _drag_order_id:
			_draw_dashed_line(price, color.darkened(0.55), label, false, true)
			_draw_dashed_line(_drag_order_preview, SmaUiTheme.GOLD, label, false, true)
		else:
			var hovered := order_id != "" and order_id == _hover_order_id
			_draw_dashed_line(price, SmaUiTheme.GOLD if hovered else color, label,
				bool(entry.get("leftLabel", false)), order_id != "")


func _draw_dashed_line(price: float, color: Color, label: String, left_label: bool,
		badge: bool = false, highlighted: bool = false) -> void:
	if price <= 0.0:
		return
	var y := _price_y(price)
	if y < _top or y > _price_bottom:
		return
	var pixel := SmaUiTheme.is_pixel()
	if pixel:
		y = roundf(y)
	var x := _left
	while x < _right:
		if pixel:
			draw_rect(Rect2(roundf(x), y, minf(6.0, _right - x), 3.0 if highlighted else 2.0), color)
		else:
			draw_line(Vector2(x, y), Vector2(minf(x + 6.0, _right), y), color, 2.0 if highlighted else 1.0)
		x += 10.0
	var f_px := 10 if pixel else 9
	var text := "%s %s" % [label, SmaFormat.num(price, 2)]
	if left_label:
		draw_string(_font, Vector2(_left + 6, y - 4), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, f_px, color)
	else:
		var text_w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, f_px).x
		var label_x := maxf(_left + 6.0, _right - text_w - 6.0)
		if badge:
			var tag_rect := Rect2(label_x - 3.0, y - float(f_px) - 4.0, text_w + 6.0, float(f_px) + 3.0)
			draw_rect(tag_rect, Color(0.03, 0.06, 0.11, 0.88))
			draw_rect(tag_rect, Color(color.r, color.g, color.b, 0.72), false, 1.0)
		draw_string(_font, Vector2(label_x, y - 4), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, f_px, color)


func _draw_trade_markers(start: int) -> void:
	if trade_markers.is_empty():
		return
	var pixel := SmaUiTheme.is_pixel()
	var ink := Color("#04070e")
	var shown := 0
	for trade_index in range(trade_markers.size() - 1, -1, -1):
		var trade: Dictionary = trade_markers[trade_index]
		var action := String(trade.get("action", ""))
		var side := String(trade.get("side", ""))
		var is_buy := action == "openLong" or action == "closeShort" or side in ["buy","cover"]
		var is_sell := action == "openShort" or action == "closeLong" or side in ["sell","short"]
		if not is_buy and not is_sell:
			continue
		var index := _bar_index_for_trade(trade, start)
		if index < 0 or index >= _visible.size():
			continue
		shown += 1
		var bar: Dictionary = _visible[index]
		var x := _left + _slot * (float(index) + 0.5)
		var color := SmaUiTheme.CRT_POSITIVE if is_buy else SmaUiTheme.CRT_NEGATIVE
		if trade.has("signalIndex"):
			var y := _price_y(float(bar["l"])) + 3.0 if is_buy else _price_y(float(bar["h"])) - 17.0
			y = clampf(roundf(y), _top, _price_bottom - 14)
			draw_rect(Rect2(roundf(x) - 6, y, 12, 14), color)
			draw_string(_font, Vector2(roundf(x) - 6, y + 11), "B" if is_buy else "S",
				HORIZONTAL_ALIGNMENT_CENTER, 12, 10, ink)
		elif pixel:
			var cx := roundf(x / 2.0) * 2.0
			if is_buy:
				var ty := roundf((_price_y(float(bar["l"])) + 3.0) / 2.0) * 2.0
				draw_rect(Rect2(cx - 2.0, ty - 2.0, 4.0, 2.0), ink)
				draw_rect(Rect2(cx - 4.0, ty, 8.0, 2.0), ink)
				draw_rect(Rect2(cx - 6.0, ty + 2.0, 12.0, 6.0), ink)
				draw_rect(Rect2(cx - 1.0, ty, 2.0, 2.0), color)
				draw_rect(Rect2(cx - 3.0, ty + 2.0, 6.0, 2.0), color)
				draw_rect(Rect2(cx - 5.0, ty + 4.0, 10.0, 2.0), color)
			else:
				var ty := roundf((_price_y(float(bar["h"])) - 3.0) / 2.0) * 2.0
				draw_rect(Rect2(cx - 6.0, ty - 8.0, 12.0, 6.0), ink)
				draw_rect(Rect2(cx - 4.0, ty - 2.0, 8.0, 2.0), ink)
				draw_rect(Rect2(cx - 2.0, ty, 4.0, 2.0), ink)
				draw_rect(Rect2(cx - 5.0, ty - 6.0, 10.0, 2.0), color)
				draw_rect(Rect2(cx - 3.0, ty - 4.0, 6.0, 2.0), color)
				draw_rect(Rect2(cx - 1.0, ty - 2.0, 2.0, 2.0), color)
		elif is_buy:
			var y := _price_y(float(bar["l"])) + 7.0
			draw_colored_polygon(PackedVector2Array([
				Vector2(x, y - 7.0), Vector2(x - 4.0, y), Vector2(x + 4.0, y)]), color)
		else:
			var y := _price_y(float(bar["h"])) - 7.0
			draw_colored_polygon(PackedVector2Array([
				Vector2(x, y + 7.0), Vector2(x - 4.0, y), Vector2(x + 4.0, y)]), color)
		if shown == 80:
			break


func _bar_index_for_trade(trade: Dictionary, _start: int) -> int:
	if trade.has("signalIndex"):
		return int(trade["signalIndex"]) - _start
	var date := String(trade.get("date", ""))
	if date == "":
		var day_index := int(trade.get("day", -1))
		if day_index >= 0:
			date = SmaCalendar.iso_date(day_index)
	if date == "":
		return -1
	var trade_time := String(trade.get("time", ""))
	if timeframe in ["1D", "1W", "1M"]:
		if _visible.is_empty():
			return -1
		var last: Dictionary = _visible[-1]
		if date > String(last.get("end", last["d"])):
			return -1
		var fallback := -1
		for index in _visible.size():
			var bar: Dictionary = _visible[index]
			var bar_start := String(bar.get("d", ""))
			var bar_end := String(bar.get("end", bar_start))
			if date >= bar_start and date <= bar_end:
				return index
			if bar_start <= date:
				fallback = index
		return fallback
	var last_same_day := -1
	var wanted := trade_time.substr(0, 5)
	for index in _visible.size():
		var bar: Dictionary = _visible[index]
		if String(bar.get("d", "")) != date:
			continue
		last_same_day = index
		if wanted != "" and String(bar.get("time", "")) == wanted:
			return index
		if wanted != "" and String(bar.get("time", "")) <= wanted:
			last_same_day = index
	return last_same_day


func _draw_last_price() -> void:
	var last_price := float(_visible[-1]["c"])
	var y := _price_y(last_price)
	if y >= _top and y <= _price_bottom:
		var line_col := Color(SmaUiTheme.ACCENT.r, SmaUiTheme.ACCENT.g, SmaUiTheme.ACCENT.b, 0.65)
		if SmaUiTheme.is_pixel():
			var py := roundf(y)
			var x := _left
			while x < _right:
				draw_rect(Rect2(roundf(x), py, minf(4.0, _right - x), 1.0), line_col)
				x += 7.0
			_draw_axis_tag(Vector2(_right + 2, py), SmaFormat.num(last_price, 2), SmaUiTheme.ACCENT)
		else:
			draw_line(Vector2(_left, y), Vector2(_right, y), line_col, 1.0)
			_draw_axis_tag(Vector2(_right + 2, y), SmaFormat.num(last_price, 2), SmaUiTheme.ACCENT)


func _draw_legend(start: int) -> void:
	var active_vis := _hover_index if _hover_index >= 0 and _hover_index < _visible.size() \
		else _visible.size() - 1
	var bar: Dictionary = _visible[active_vis]
	var abs_index := start + active_vis
	var x := _left
	var y := 34.0
	var crt_text := Color("#f4f8fc")
	var crt_muted := Color("#b8d0eb")
	x = _draw_metric(x, y, "O ", SmaFormat.num(float(bar["o"]), 2), crt_text)
	x = _draw_metric(x, y, "H ", SmaFormat.num(float(bar["h"]), 2), crt_text)
	x = _draw_metric(x, y, "L ", SmaFormat.num(float(bar["l"]), 2), crt_text)
	x = _draw_metric(x, y, "C ", SmaFormat.num(float(bar["c"]), 2), crt_text)
	x = _draw_metric(x, y, "V ", SmaFormat.compact(float(bar.get("v", 0))), crt_muted)
	var change := _candle_change_pct(abs_index)
	x = _draw_metric(x, y, "", SmaFormat.pct(change, 2), SmaUiTheme.crt_value_color(change))
	_draw_ma_legend(abs_index, 48.0)
	if subpane_mode == "macd" and abs_index < _macd_dif.size():
		var d_val := float(_macd_dif[abs_index])
		var s_val := float(_macd_dea[abs_index])
		var h_val := float(_macd_hist[abs_index])
		var txt := "MACD(12,26,9)  DIF %s  DEA %s  HIST %s" % [
			"—" if is_nan(d_val) else SmaFormat.num(d_val, 2),
			"—" if is_nan(s_val) else SmaFormat.num(s_val, 2),
			"—" if is_nan(h_val) else SmaFormat.num(h_val, 2),
		]
		draw_string(_font, Vector2(_left, _volume_top - 4), txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#38bdf8"))
	elif subpane_mode == "rsi" and abs_index < _rsi_cache.size():
		var r_val := float(_rsi_cache[abs_index])
		var zone := ""
		var r_col := Color("#c084fc")
		if not is_nan(r_val):
			if r_val >= 70.0:
				zone = " · " + I18n.t("chart.rsiOverbought")
				r_col = SmaUiTheme.CRT_NEGATIVE
			elif r_val <= 30.0:
				zone = " · " + I18n.t("chart.rsiOversold")
				r_col = SmaUiTheme.CRT_POSITIVE
		draw_string(_font, Vector2(_left, _volume_top - 4),
			"RSI(14) %s%s" % ["—" if is_nan(r_val) else SmaFormat.num(r_val, 1), zone],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, r_col)
	elif abs_index < _vma_cache.size():
		var vma_value := float(_vma_cache[abs_index])
		if not is_nan(vma_value):
			draw_string(_font, Vector2(_left, _volume_top - 4),
				"%s · VMA%d %s" % [I18n.t("trade.volume"), VMA_PERIOD,
					SmaFormat.compact(vma_value)], HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
				SmaUiTheme.INFO)


func _draw_ma_legend(abs_index: int, y: float) -> void:
	var colors := [SmaUiTheme.ACCENT, SmaUiTheme.WARNING, SmaUiTheme.INFO, Color("#a78bfa")]
	var x := _left
	if show_vwap and timeframe in ["1m", "5m", "15m"] and abs_index < _vwap_cache.size():
		var vwap_value := _vwap_cache[abs_index]
		if not is_nan(vwap_value):
			x = _draw_metric(x, y, "VWAP ", SmaFormat.num(vwap_value, 2), VWAP_COLOR, 10)
	if show_ma:
		for index in MA_PERIODS.size():
			var period: int = MA_PERIODS[index]
			var series: Array = _ma_cache.get(period, [])
			if abs_index >= series.size():
				continue
			var value := float(series[abs_index])
			if is_nan(value):
				continue
			x = _draw_metric(x, y, "MA%d " % period, SmaFormat.num(value, 2),
				colors[index], 10)
	if show_boll and abs_index < _boll_upper.size():
		var upper := float(_boll_upper[abs_index])
		var lower := float(_boll_lower[abs_index])
		if not is_nan(upper) and not is_nan(lower):
			x = _draw_metric(x, y, "BOLL ", "%s–%s" % [
				SmaFormat.num(lower, 2), SmaFormat.num(upper, 2)], SmaUiTheme.INFO, 10)


func _draw_metric(x: float, y: float, label: String, value: String, color: Color,
		font_px: int = 10) -> float:
	var px := 10 if SmaUiTheme.is_pixel() else font_px
	if label != "":
		draw_string(_font, Vector2(x, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1,
			px, Color("#88a8cc"))
		x += _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(_font, Vector2(x, y), value, HORIZONTAL_ALIGNMENT_LEFT, -1,
		px, color)
	x += _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return x + 10.0


func _draw_time_axis() -> void:
	var labels := mini(4, _visible.size())
	var crt_dim := Color("#88a8cc")
	for step in labels:
		var ratio := float(step) / float(maxi(1, labels - 1))
		var index := int(round(ratio * float(_visible.size() - 1)))
		var bar: Dictionary = _visible[index]
		var label := _label_for(bar)
		var x := _left + _slot * (float(index) + 0.5)
		if step == 0:
			draw_string(_font, Vector2(_left, size.y - 6), label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, crt_dim)
		elif step == labels - 1:
			draw_string(_font, Vector2(_left, size.y - 6), label,
				HORIZONTAL_ALIGNMENT_RIGHT, _right - _left, 10, crt_dim)
		else:
			draw_string(_font, Vector2(x - 32, size.y - 6), label,
				HORIZONTAL_ALIGNMENT_CENTER, 64, 10, crt_dim)


func _draw_crosshair() -> void:
	var bar: Dictionary = _visible[_hover_index]
	var x := _left + _slot * (float(_hover_index) + 0.5)
	var cross_col := Color(SmaUiTheme.ACCENT.r, SmaUiTheme.ACCENT.g, SmaUiTheme.ACCENT.b, 0.62)
	var pixel := SmaUiTheme.is_pixel()
	if pixel:
		var px := roundf(x)
		var y_cur := _top
		while y_cur < _volume_bottom:
			draw_rect(Rect2(px, roundf(y_cur), 1.0, minf(3.0, _volume_bottom - y_cur)), cross_col)
			y_cur += 6.0
	else:
		draw_line(Vector2(x, _top), Vector2(x, _volume_bottom), cross_col, 1.0)
	if _hover_pos.y >= _top and _hover_pos.y <= _price_bottom:
		if pixel:
			var py := roundf(_hover_pos.y)
			var x_cur := _left
			while x_cur < _right:
				draw_rect(Rect2(roundf(x_cur), py, minf(3.0, _right - x_cur), 1.0), cross_col)
				x_cur += 6.0
		else:
			draw_line(Vector2(_left, _hover_pos.y), Vector2(_right, _hover_pos.y), cross_col, 1.0)
		var price := _price_from_y(_hover_pos.y)
		_draw_axis_tag(Vector2(_right + 2, _hover_pos.y), SmaFormat.num(price, 2),
			SmaUiTheme.ACCENT)
	var label := _bar_title(bar)
	_draw_axis_tag(Vector2(x, size.y - 3), label, SmaUiTheme.ACCENT, true)
	_draw_tooltip(bar, _visible_start + _hover_index)


func _draw_axis_tag(position: Vector2, text: String, color: Color,
		centered: bool = false) -> void:
	var font_size := _font_size
	var text_size := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var box := Rect2(position.x, position.y - text_size.y + 2.0,
		text_size.x + 8.0, text_size.y + 2.0)
	if centered:
		box.position.x -= box.size.x * 0.5
	if box.position.x + box.size.x > size.x - 2.0:
		box.position.x = size.x - box.size.x - 2.0
	if box.position.x < 2.0:
		box.position.x = 2.0
	if SmaUiTheme.is_pixel():
		box.position = Vector2(roundf(box.position.x), roundf(box.position.y))
		box.size = Vector2(roundf(box.size.x), roundf(box.size.y))
	draw_rect(box, Color("#0d1a2d"))
	draw_rect(box, color, false, 2.0)
	draw_string(_font, Vector2(box.position.x + 4.0, box.position.y + text_size.y - 2.0),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _candle_driver_line(bar: Dictionary) -> String:
	var date_key := String(bar.get("d", bar.get("date", "")))
	if candle_notes.has(date_key):
		return String(candle_notes[date_key])
	if timeframe != "1D":
		return ""
	var o_val := maxf(0.01, float(bar.get("o", 1.0)))
	var h_val := float(bar.get("h", o_val))
	var l_val := float(bar.get("l", o_val))
	var c_val := float(bar.get("c", o_val))
	var prev_c := o_val
	if _hover_index > 0 and _hover_index < _visible.size():
		prev_c = maxf(0.01, float(_visible[_hover_index - 1].get("c", o_val)))
	var chg_pct := (c_val - prev_c) / prev_c * 100.0
	if absf(chg_pct) < 0.25:
		return ""
	var vol_val := float(bar.get("v", 0.0))
	var avg_v := vol_val
	if _hover_index >= 1 and _hover_index < _visible.size():
		var v_sum := 0.0
		var v_cnt := 0
		for back in range(maxi(0, _hover_index - 5), _hover_index):
			v_sum += float(_visible[back].get("v", 0.0))
			v_cnt += 1
		if v_cnt > 0:
			avg_v = maxf(1.0, v_sum / float(v_cnt))
	var body := maxf(0.01, absf(c_val - o_val))
	if chg_pct < 0.0:
		if vol_val >= avg_v * 1.38:
			return I18n.t("attr.candle.heavyDistribution")
		if _hover_index >= 5 and _hover_index < _visible.size():
			var base5 := maxf(0.01, float(_visible[_hover_index - 5].get("c", prev_c)))
			if (prev_c / base5 - 1.0) * 100.0 >= 3.5:
				return I18n.t("attr.candle.profitTaking")
		if (h_val - maxf(o_val, c_val)) > body * 1.35:
			return I18n.t("attr.candle.upperRejection")
		return I18n.t("attr.candle.normalPullback")
	if vol_val >= avg_v * 1.38:
		return I18n.t("attr.candle.volumeBreakout")
	if (minf(o_val, c_val) - l_val) > body * 1.35:
		return I18n.t("attr.candle.dipBuying")
	return I18n.t("attr.candle.trendAdvance")


func _candle_change_pct(index: int) -> float:
	var prev_c := float(candles[index - 1]["c"] if index > 0 else candles[index]["o"])
	return (float(candles[index]["c"]) - prev_c) / prev_c * 100.0 if prev_c > 0.0 else 0.0


func _draw_tooltip(bar: Dictionary, candle_index: int) -> void:
	var chg_pct := _candle_change_pct(candle_index)
	var lines := [
		"%s  (%s)" % [_bar_title(bar), SmaFormat.pct(chg_pct, 2)],
		"O %s   H %s" % [SmaFormat.num(float(bar["o"]), 2),
			SmaFormat.num(float(bar["h"]), 2)],
		"L %s   C %s" % [SmaFormat.num(float(bar["l"]), 2),
			SmaFormat.num(float(bar["c"]), 2)],
		"V %s" % SmaFormat.compact(float(bar.get("v", 0))),
	]
	var events: Array = _events_by_date.get(bar.get("d", ""), []) if timeframe == "1D" else []
	for event in events:
		lines.append(event_description(event))
	var driver := _candle_driver_line(bar) if events.is_empty() or events.any(func(e): return e["kind"] == "earnings") else ""
	if driver != "":
		lines.append(driver)
	var width := 0.0
	for line in lines:
		width = maxf(width, _font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x)
	width += 16.0
	var height := 16.0 + float(lines.size()) * 14.0
	var box := Rect2(_hover_pos.x + 14.0, _hover_pos.y + 14.0, width, height)
	if box.position.x + box.size.x > _right:
		box.position.x = _hover_pos.x - box.size.x - 14.0
	if box.position.y + box.size.y > _price_bottom:
		box.position.y = _hover_pos.y - box.size.y - 14.0
	box.position.x = clampf(box.position.x, _left + 2.0, maxf(_left + 2.0, _right - box.size.x - 2.0))
	box.position.y = clampf(box.position.y, _top + 2.0, maxf(_top + 2.0, _price_bottom - box.size.y - 2.0))
	if SmaUiTheme.is_pixel():
		box.position = Vector2(roundf(box.position.x), roundf(box.position.y))
		box.size = Vector2(roundf(box.size.x), roundf(box.size.y))
	draw_rect(box, Color(0.05, 0.10, 0.18, 0.96))
	draw_rect(box, Color("#fbbf24"), false, 2.0)
	for index in lines.size():
		var is_driver := (driver != "" and index == lines.size() - 1)
		var color := Color("#fbbf24") if is_driver \
			else (Color("#9cb8d8") if index == 0 else Color("#f4f8fc"))
		draw_string(_font, Vector2(box.position.x + 8.0,
			box.position.y + 14.0 + float(index) * 14.0), lines[index],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)


func _price_y(price: float) -> float:
	var ratio := (price - _low) / maxf(0.000001, _high - _low)
	return lerpf(_price_bottom, _top, ratio)


func _price_from_y(y: float) -> float:
	var ratio := (_price_bottom - y) / maxf(0.000001, _price_bottom - _top)
	return lerpf(_low, _high, ratio)


func _label_for(bar: Dictionary) -> String:
	if timeframe in ["1D", "1W", "1M", "1d", "1w", "1mo", "1y"]:
		var day_text := String(bar.get("d", ""))
		return day_text.substr(5) if day_text.length() >= 10 else day_text
	return String(bar.get("time", ""))


func _bar_title(bar: Dictionary) -> String:
	var day := String(bar.get("d", ""))
	var time := String(bar.get("time", ""))
	if day != "" and time != "":
		return "%s %s" % [day, time]
	if day != "":
		var end := String(bar.get("end", ""))
		if end != "" and end != day:
			return "%s → %s" % [day, end]
		return day
	return String(bar.get("time", ""))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_screen_touch(event)
		accept_event()
		return
	if event is InputEventScreenDrag:
		_screen_drag(event)
		accept_event()
		return
	if event is InputEventMagnifyGesture and event.factor > 0.0:
		set_visible_count(roundi(float(visible_count) / event.factor))
		accept_event()
		return
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseMotion:
		if _drag_order_id != "":
			_update_order_preview(event.position)
		elif _ruler_dragging and _slot > 0.0:
			var idx := clampi(int(floor((event.position.x - _left) / _slot)), 0, maxi(0, _visible.size() - 1))
			_ruler_end_abs = _visible_start + idx
			_ruler_end_price = _price_from_y(clampf(event.position.y, _top, _price_bottom))
			_hover_pos = event.position
			_hover_index = idx
			queue_redraw()
		elif _dragging and _slot > 0.0:
			var delta_bars := int(round((event.position.x - _drag_start_x) / _slot))
			_set_pan(_drag_start_pan + delta_bars)
			_hover_pos = event.position
			queue_redraw()
		else:
			_update_hover(event.position)
		accept_event()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var order := _order_line_at(event.position, true)
				if event.double_click:
					reset_pan()
				elif not order.is_empty():
					_drag_order_id = String(order["orderId"])
					_drag_order_axis = Vector2(_low, _high)
					_drag_order_origin = event.position
					_drag_order_original_price = float(order["price"])
					_drag_order_preview = _drag_order_original_price
				elif tool_mode == "trendline" and _in_price_plot(event.position):
					_select_trend_anchor(event.position)
				elif tool_mode == "hline" and event.position.y >= _top and event.position.y <= _price_bottom \
						and event.position.x >= _left and event.position.x <= _right:
					add_user_hline(_price_from_y(event.position.y))
				elif tool_mode == "ruler" and event.position.y >= _top and event.position.y <= _price_bottom \
						and event.position.x >= _left and event.position.x <= _right and _slot > 0.0:
					var idx := clampi(int(floor((event.position.x - _left) / _slot)), 0, maxi(0, _visible.size() - 1))
					_ruler_dragging = true
					_ruler_active = true
					_ruler_start_abs = _visible_start + idx
					_ruler_end_abs = _ruler_start_abs
					_ruler_start_price = _price_from_y(event.position.y)
					_ruler_end_price = _ruler_start_price
					queue_redraw()
				else:
					_dragging = true
					_drag_start_x = event.position.x
					_drag_start_pan = pan_offset
			else:
				if _drag_order_id != "":
					_update_order_preview(event.position)
					var order_id := _drag_order_id
					_drag_order_id = ""
					if absf(event.position.y - _drag_order_origin.y) > 2.0 \
							and not is_equal_approx(_drag_order_preview, _drag_order_original_price):
						order_reprice_requested.emit(order_id, _drag_order_preview)
				_dragging = false
				_ruler_dragging = false
			accept_event()
		elif event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			if event.position.y >= _top and event.position.y <= _price_bottom \
					and event.position.x >= _left and event.position.x <= _right:
				var order := _order_line_at(event.position)
				_open_context_menu(event.position, _price_from_y(event.position.y),
					String(order.get("orderId", "")), _hit_user_drawing(event.position))
				accept_event()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_visible_count(visible_count - 10)
			accept_event()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_visible_count(visible_count + 10)
			accept_event()


func _screen_touch(event: InputEventScreenTouch) -> void:
	_touch_epoch += 1
	if not event.pressed:
		if _touch_points.size() == 1 and _touch_points.has(event.index) and not _touch_moved:
			_update_hover(event.position)
			if tool_mode == "hline" and _in_price_plot(event.position):
				add_user_hline(_price_from_y(event.position.y))
			elif tool_mode == "trendline" and _in_price_plot(event.position):
				_select_trend_anchor(event.position)
		_touch_points.erase(event.index)
		_pinch_start = 0.0
		if _touch_points.size() == 1:
			_touch_start = _touch_points.values()[0]
			_touch_pan = pan_offset
			_touch_moved = true
		return
	_touch_points[event.index] = event.position
	if _touch_points.size() == 2:
		_pinch_start = _touch_gap()
		_pinch_bars = visible_count
		_touch_moved = true
		return
	if _touch_points.size() != 1:
		return
	_touch_start = event.position
	_touch_pan = pan_offset
	_touch_moved = false
	if allow_price_actions and _in_price_plot(event.position):
		var epoch := _touch_epoch
		var drawing_revision := _drawing_revision
		var point := event.position
		var pressed_price := _price_from_y(point.y)
		var pressed_order := String(_order_line_at(point).get("orderId", ""))
		var pressed_drawing := _hit_user_drawing(point)
		get_tree().create_timer(0.45).timeout.connect(func():
			if epoch == _touch_epoch and not _touch_moved and _touch_points.size() == 1 and is_visible_in_tree():
				_reset_touch()
				_open_context_menu(point, pressed_price, pressed_order,
					pressed_drawing if drawing_revision == _drawing_revision else {}))


func _screen_drag(event: InputEventScreenDrag) -> void:
	if not _touch_points.has(event.index):
		return
	_touch_points[event.index] = event.position
	if _touch_points.size() == 2 and _pinch_start > 8.0:
		var gap := _touch_gap()
		if gap > 8.0:
			set_visible_count(roundi(_pinch_bars * _pinch_start / gap))
		return
	if _touch_points.size() == 1 and (_touch_moved or _touch_start.distance_to(event.position) >= 8.0):
		_touch_moved = true
		if _slot > 0.0:
			_set_pan(_touch_pan + roundi((event.position.x - _touch_start.x) / _slot))
		_update_hover(event.position)


func _touch_gap() -> float:
	var points := _touch_points.values()
	return Vector2(points[0]).distance_to(points[1])


func _reset_touch() -> void:
	_touch_epoch += 1
	_touch_points.clear()
	_pinch_start = 0.0


func _in_price_plot(point: Vector2) -> bool:
	return point.x >= _left and point.x <= _right and point.y >= _top and point.y <= _price_bottom \
		and _right > _left and _price_bottom > _top


func _order_line_at(point: Vector2, draggable_only: bool = false) -> Dictionary:
	if _font == null or not _plot.has_point(point):
		return {}
	var match_line := {}
	var distance := INF
	var font_size := 10 if SmaUiTheme.is_pixel() else 9
	for line in price_lines:
		if not line is Dictionary or not line.has("orderId") \
				or (draggable_only and not bool(line.get("draggable", false))):
			continue
		var price := float(line["price"])
		var y := _price_y(price)
		var top_y := y - float(font_size) - 6.0
		var bottom_y := y + 4.0
		if y < _top or y > _price_bottom or point.y < top_y or point.y > bottom_y:
			continue
		var gap := absf(point.y - (y - float(font_size) * 0.5 - 2.0))
		if gap >= distance:
			continue
		var text := "%s %s" % [line["label"], SmaFormat.num(price, 2)]
		var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if point.x >= maxf(_left, _right - width - 12.0):
			match_line = line
			distance = gap
	return match_line


func _update_order_preview(point: Vector2) -> void:
	var delta := (point.y - _drag_order_origin.y) / maxf(1.0, _price_bottom - _top)
	var price := _drag_order_original_price - delta * (_drag_order_axis.y - _drag_order_axis.x)
	_drag_order_preview = SmaFormat.round_to(
		clampf(price, maxf(0.01, _drag_order_axis.x), _drag_order_axis.y), 2)
	queue_redraw()


func _open_context_menu(point: Vector2, price: float, order_id: String, drawing: Dictionary) -> void:
	if not allow_price_actions:
		return
	_ctx_alert_price = price
	_ctx_price = SmaFormat.round_to(maxf(0.01, price), 2)
	_ctx_order_id = order_id
	_ctx_drawing = drawing
	if _ctx_menu == null or not is_instance_valid(_ctx_menu):
		_ctx_menu = PopupMenu.new()
		_ctx_menu.id_pressed.connect(_on_context_menu_id)
		add_child(_ctx_menu)
	_ctx_menu.clear()
	var p_txt := SmaFormat.money(_ctx_price)
	if not order_id.is_empty():
		_ctx_menu.add_item(I18n.t("chart.ctx.cancelOrder", {"order": order_id}), 5)
		_ctx_menu.add_separator()
	_ctx_menu.add_item(I18n.t("chart.ctx.limitBuy", {"price": p_txt}), 0)
	_ctx_menu.add_item(I18n.t("chart.ctx.limitSell", {"price": p_txt}), 1)
	_ctx_menu.add_item(I18n.t("chart.ctx.stopSell", {"price": p_txt}), 2)
	if chart_price_action.get_connections().size() > 0:
		_ctx_menu.add_item(I18n.t("chart.ctx.alert", {"price": p_txt}), CONTEXT_ALERT)
	_ctx_menu.add_separator()
	_ctx_menu.add_item(I18n.t("chart.ctx.drawHline", {"price": p_txt}), 3)
	if not _ctx_drawing.is_empty():
		var key := "chart.ctx.deleteHline" if _ctx_drawing["kind"] == "hline" else "chart.ctx.deleteTrendline"
		_ctx_menu.add_item(I18n.t(key), CONTEXT_DELETE_DRAWING)
	if not user_hlines.is_empty() or not user_trendlines.is_empty():
		_ctx_menu.add_item(I18n.t("chart.ctx.clearDrawings"), 4)
	_ctx_menu.position = Vector2i(get_global_transform() * point)
	_ctx_menu.popup()


func _on_context_menu_id(id: int) -> void:
	match id:
		0:
			chart_price_action.emit(_ctx_price, "limit_buy")
		1:
			chart_price_action.emit(_ctx_price, "limit_sell")
		2:
			chart_price_action.emit(_ctx_price, "stop_sell")
		3:
			add_user_hline(_ctx_price)
		4:
			clear_user_drawings()
		5:
			if not _ctx_order_id.is_empty():
				order_cancel_requested.emit(_ctx_order_id)
		CONTEXT_ALERT:
			chart_price_action.emit(_ctx_alert_price, "alert")
		CONTEXT_DELETE_DRAWING:
			if _ctx_drawing.get("kind") == "hline":
				remove_user_hline(_ctx_drawing["index"])
			elif _ctx_drawing.get("kind") == "trendline":
				remove_user_trendline(_ctx_drawing["index"])


func _update_hover(position: Vector2) -> void:
	_hover_pos = position
	var order := _order_line_at(position, true)
	_hover_order_id = String(order.get("orderId", ""))
	mouse_default_cursor_shape = Control.CURSOR_VSIZE if _hover_order_id != "" else Control.CURSOR_CROSS
	if position.y < _top and timeframe == "1D":
		for index in _event_hit_boxes:
			if _event_hit_boxes[index].has_point(position):
				_hover_index = index
				queue_redraw()
				return
	if _plot.size.x <= 0.0 or _slot <= 0.0 or not _plot.has_point(position):
		_hover_index = -1
		queue_redraw()
		return
	var index := int(floor((position.x - _left) / _slot))
	_hover_index = clampi(index, 0, maxi(0, _visible.size() - 1))
	queue_redraw()


func _on_mouse_exited() -> void:
	_dragging = false
	_drag_order_id = ""
	_hover_order_id = ""
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	_hover_index = -1
	_hover_pos = Vector2(-1, -1)
	queue_redraw()


func set_event_markers(markers: Array) -> void:
	event_markers = markers
	_events_by_date.clear()
	_event_hit_boxes.clear()
	for event in markers:
		var date := String(event.get("date", ""))
		if date.is_empty() or not EVENT_STYLE.has(event.get("kind")):
			continue
		if not _events_by_date.has(date):
			_events_by_date[date] = []
		_events_by_date[date].append(event)
	queue_redraw()


static func event_description(event: Dictionary) -> String:
	match event["kind"]:
		"dividend":
			return I18n.t("chart.exDividend", {"amount": SmaFormat.money(event["dps"], 4)})
		"split":
			var ratio := float(event["ratio"])
			var text := "%s:1" % str(ratio).trim_suffix(".0") if ratio >= 1.0 else "1:%s" % str(1.0 / ratio).trim_suffix(".0")
			return I18n.t("chart.split", {"ratio": text})
		_:
			return I18n.t("chart.earnings", {"period": event["period"]})


func _draw_event_markers() -> void:
	if timeframe != "1D" or _events_by_date.is_empty():
		return
	for i in _visible.size():
		var events: Array = _events_by_date.get(_visible[i].get("d", ""), [])
		if events.is_empty():
			continue
		var x := roundf(_left + _slot * (i + 0.5))
		var start := clampf(x - 7 * events.size(), _left, _right - 14 * events.size())
		_event_hit_boxes[i] = Rect2(start, _top - 19, 14 * events.size(), 19)
		draw_line(Vector2(x, _top - 5), Vector2(x, _top), Color("#b8d0eb"))
		for j in events.size():
			var style: Array = EVENT_STYLE[events[j]["kind"]]
			var left := start + j * 14
			draw_rect(Rect2(left, _top - 19, 13, 14), style[1])
			draw_string(_font, Vector2(left, _top - 8), style[0], HORIZONTAL_ALIGNMENT_CENTER,
				13, 10, Color("#04070e"))
