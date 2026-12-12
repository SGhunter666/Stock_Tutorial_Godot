## Interactive 16-bit Pixel CRT options payoff diagram showing expiry P&L,
## T+0 theoretical Black-Scholes value, current spot, breakevens, and hover crosshair.
class_name SmaOptionsPayoffChart
extends Control

var _data: Dictionary = {}
var _hover_index := -1


func _init() -> void:
	custom_minimum_size = Vector2(240, 178)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	mouse_exited.connect(_clear_hover)


func set_curve(curve_data: Dictionary) -> void:
	_data = curve_data
	if _data.is_empty():
		_hover_index = -1
	else:
		var count: int = _data.get("spots", []).size()
		if _hover_index >= count:
			_hover_index = -1
	queue_redraw()


func _clear_hover() -> void:
	if _hover_index != -1:
		_hover_index = -1
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _data.is_empty():
		return
	var spots: Array = _data.get("spots", [])
	if spots.size() < 2:
		return
	if event is InputEventMouseMotion:
		_update_hover(event.position.x, spots.size())
	elif event is InputEventScreenTouch:
		if event.pressed:
			_update_hover(event.position.x, spots.size())
		else:
			_clear_hover()
	elif event is InputEventScreenDrag:
		_update_hover(event.position.x, spots.size())


func _update_hover(local_x: float, count: int) -> void:
	var left := 66.0
	var right := maxf(left + 1.0, size.x - 16.0)
	var ratio := clampf((local_x - left) / (right - left), 0.0, 1.0)
	var idx := clampi(int(round(ratio * float(count - 1))), 0, count - 1)
	if idx != _hover_index:
		_hover_index = idx
		queue_redraw()


func _draw() -> void:
	# Recessed pixel CRT monitor bezel matching SmaLineChart
	draw_rect(Rect2(Vector2.ZERO, size), Color("#04070e"))
	draw_rect(Rect2(2, 2, maxf(0.0, size.x - 4.0), maxf(0.0, size.y - 4.0)), Color("#2b456b"))
	draw_rect(Rect2(4, 4, maxf(0.0, size.x - 8.0), maxf(0.0, size.y - 8.0)), SmaUiTheme.CRT_BG)
	if _data.is_empty():
		return
	var spots: Array = _data.get("spots", [])
	var expiry: Array = _data.get("expiryPnl", [])
	var now_vals: Array = _data.get("nowPnl", [])
	if spots.size() < 2 or expiry.size() != spots.size():
		return
	var font := SmaUiTheme.pixel_font_10()
	var left := 66.0
	var right := size.x - 16.0
	var top := 26.0
	var bottom := size.y - 24.0
	var width := maxf(1.0, right - left)
	var height := maxf(1.0, bottom - top)

	var min_spot := float(_data.get("minSpot", spots[0]))
	var max_spot := float(_data.get("maxSpot", spots[spots.size() - 1]))
	var spot_span := maxf(0.01, max_spot - min_spot)
	var min_y := minf(0.0, float(_data.get("minPnl", 0.0)))
	var max_y := maxf(0.0, float(_data.get("maxPnl", 0.0)))
	var pad := maxf(50.0, (max_y - min_y) * 0.12)
	min_y -= pad
	max_y += pad
	var y_span := maxf(1.0, max_y - min_y)

	var pos_col := SmaUiTheme.POSITIVE.lightened(0.14) if SmaUiTheme.mode == "light" else SmaUiTheme.POSITIVE
	var neg_col := SmaUiTheme.NEGATIVE.lightened(0.12) if SmaUiTheme.mode == "light" else SmaUiTheme.NEGATIVE
	var now_col := Color("#7dd3fc")
	var grid_col := Color("#233b5c")
	var axis_col := Color("#88a8cc")
	var zero_y := bottom - ((0.0 - min_y) / y_span) * height

	# Dotted CRT grid
	for step in 4:
		var gy := roundf(top + height * float(step) / 3.0)
		var x := left
		while x < right:
			draw_rect(Rect2(x, gy, 2, 1), grid_col)
			x += 6.0

	# Zero P&L baseline
	draw_line(Vector2(left, zero_y), Vector2(right, zero_y), Color("#50739c"), 1.5)

	# Build screen points
	var exp_pts := PackedVector2Array()
	var now_pts := PackedVector2Array()
	for i in spots.size():
		var px := left + ((float(spots[i]) - min_spot) / spot_span) * width
		var py := bottom - ((float(expiry[i]) - min_y) / y_span) * height
		exp_pts.append(Vector2(px, py))
		if i < now_vals.size():
			var ny := bottom - ((float(now_vals[i]) - min_y) / y_span) * height
			now_pts.append(Vector2(px, ny))

	# Profit/loss translucent fill between expiry curve and zero baseline
	for i in range(exp_pts.size() - 1):
		var p0 := exp_pts[i]
		var p1 := exp_pts[i + 1]
		var v0 := float(expiry[i])
		var v1 := float(expiry[i + 1])
		if is_equal_approx(p0.x, p1.x) or (is_zero_approx(v0) and is_zero_approx(v1)):
			continue
		if (v0 >= 0.0 and v1 >= 0.0) or (v0 <= 0.0 and v1 <= 0.0):
			var col := Color(pos_col.r, pos_col.g, pos_col.b, 0.16) if (v0 + v1) >= 0.0 \
				else Color(neg_col.r, neg_col.g, neg_col.b, 0.16)
			var poly := PackedVector2Array([p0, p1])
			if not is_zero_approx(v1):
				poly.append(Vector2(p1.x, zero_y))
			if not is_zero_approx(v0):
				poly.append(Vector2(p0.x, zero_y))
			draw_colored_polygon(poly, col)
		else:
			var t := -v0 / (v1 - v0)
			var mid_x := lerpf(p0.x, p1.x, t)
			var mid := Vector2(mid_x, zero_y)
			var col0 := Color(pos_col.r, pos_col.g, pos_col.b, 0.16) if v0 >= 0.0 \
				else Color(neg_col.r, neg_col.g, neg_col.b, 0.16)
			var col1 := Color(pos_col.r, pos_col.g, pos_col.b, 0.16) if v1 >= 0.0 \
				else Color(neg_col.r, neg_col.g, neg_col.b, 0.16)
			if (mid_x - p0.x) * absf(p0.y - zero_y) > 0.01:
				draw_colored_polygon(PackedVector2Array([p0, mid, Vector2(p0.x, zero_y)]), col0)
			if (p1.x - mid_x) * absf(p1.y - zero_y) > 0.01:
				draw_colored_polygon(PackedVector2Array([mid, p1, Vector2(p1.x, zero_y)]), col1)

	# Current spot vertical dashed line
	var spot := float(_data.get("spot", 0.0))
	if spot >= min_spot and spot <= max_spot:
		var sx := roundf(left + ((spot - min_spot) / spot_span) * width)
		var sy := top
		while sy < bottom:
			draw_rect(Rect2(sx, sy, 1, 4), Color("#fbbf24"))
			sy += 7.0
		if font != null:
			draw_string(font, Vector2(clampf(sx - 28.0, left, right - 64.0), bottom + 15.0),
				SmaFormat.money(spot), HORIZONTAL_ALIGNMENT_LEFT, 72, 10, Color("#fbbf24"))

	# T+0 theoretical value curve (smooth cyan)
	if now_pts.size() >= 2:
		draw_polyline(now_pts, now_col, 1.5, false)

	# Expiry payoff curve colored green above zero, red below zero
	for i in range(exp_pts.size() - 1):
		var p0 := exp_pts[i]
		var p1 := exp_pts[i + 1]
		var v0 := float(expiry[i])
		var v1 := float(expiry[i + 1])
		if (v0 >= 0.0 and v1 >= 0.0) or (v0 <= 0.0 and v1 <= 0.0):
			draw_line(p0, p1, pos_col if (v0 + v1) >= 0.0 else neg_col, 2.4, false)
		else:
			var t := -v0 / (v1 - v0)
			var mid := Vector2(lerpf(p0.x, p1.x, t), zero_y)
			draw_line(p0, mid, pos_col if v0 >= 0.0 else neg_col, 2.4, false)
			draw_line(mid, p1, pos_col if v1 >= 0.0 else neg_col, 2.4, false)

	# Breakeven markers on zero axis
	for be in _data.get("breakevens", []):
		var bx_val := float(be)
		if bx_val >= min_spot and bx_val <= max_spot:
			var bx := roundf(left + ((bx_val - min_spot) / spot_span) * width)
			draw_rect(Rect2(bx - 3.0, zero_y - 3.0, 6.0, 6.0), Color("#04070e"))
			draw_rect(Rect2(bx - 2.0, zero_y - 2.0, 4.0, 4.0), Color("#fef08a"))

	# Y-axis labels & X-axis endpoints
	if font != null:
		draw_string(font, Vector2(8, top + 9), _format_pnl(max_y),
			HORIZONTAL_ALIGNMENT_LEFT, 56, 10, pos_col)
		draw_string(font, Vector2(8, clampf(zero_y + 4.0, top + 18.0, bottom - 12.0)), "$0",
			HORIZONTAL_ALIGNMENT_LEFT, 56, 10, axis_col)
		draw_string(font, Vector2(8, bottom), _format_pnl(min_y),
			HORIZONTAL_ALIGNMENT_LEFT, 56, 10, neg_col)
		draw_string(font, Vector2(left, bottom + 15), SmaFormat.money(min_spot),
			HORIZONTAL_ALIGNMENT_LEFT, 68, 10, axis_col)
		draw_string(font, Vector2(right - 68, bottom + 15), SmaFormat.money(max_spot),
			HORIZONTAL_ALIGNMENT_RIGHT, 68, 10, axis_col)

		# Legend or interactive hover readout in top header bar
		if _hover_index >= 0 and _hover_index < spots.size():
			var hx := exp_pts[_hover_index].x
			var hy := exp_pts[_hover_index].y
			draw_line(Vector2(hx, top), Vector2(hx, bottom), Color(1, 1, 1, 0.35), 1.0)
			draw_rect(Rect2(hx - 3.0, hy - 3.0, 6.0, 6.0), Color("#fef08a"))
			var h_spot := float(spots[_hover_index])
			var h_exp := float(expiry[_hover_index])
			var h_now := float(now_vals[_hover_index]) if _hover_index < now_vals.size() else h_exp
			var readout := I18n.t("options.payoffHover", {
				"spot": SmaFormat.money(h_spot),
				"expiry": SmaFormat.signed_money(h_exp),
				"now": SmaFormat.signed_money(h_now),
			})
			draw_string(font, Vector2(left, 17), readout,
				HORIZONTAL_ALIGNMENT_LEFT, width, 10, Color("#fef08a"))
		else:
			draw_rect(Rect2(left, 11, 10, 3), pos_col)
			draw_string(font, Vector2(left + 14, 17), I18n.t("options.payoffLegendExpiry"),
				HORIZONTAL_ALIGNMENT_LEFT, 110, 10, axis_col)
			var mid_x := left + 106.0
			draw_rect(Rect2(mid_x, 11, 10, 3), now_col)
			draw_string(font, Vector2(mid_x + 14, 17), I18n.t("options.payoffLegendNow"),
				HORIZONTAL_ALIGNMENT_LEFT, 120, 10, now_col)


static func _format_pnl(value: float) -> String:
	var sign_prefix := "+" if value > 0.0 else ("-" if value < 0.0 else "")
	var mag := absf(value)
	if mag >= 10000.0:
		return "%s$%s" % [sign_prefix, SmaFormat.compact(mag)]
	return SmaFormat.signed_money(value)
