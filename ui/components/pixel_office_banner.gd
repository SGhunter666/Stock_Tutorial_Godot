## Animated 16-bit Kairosoft + PC-98 pixel trading room diorama (Style B).
## Renders crisp 2x pixel-grid architecture, Bayer-dithered twilight city skyline,
## live colored LED stock ticker tape, 1px-outlined chibi traders & analysts at
## multi-monitor desks, and a live Mentor Pixel Tip Bubble on the right.
class_name SmaPixelOfficeBanner
extends Control

const INTEL_SECONDS := 5.0
var _intel_elapsed := 0.0
var _intel: Array[Dictionary] = []
var _reaction_count := 0
var _session_light_step := -1

signal hotspot_clicked(kind: String, payload: Dictionary)
signal expand_requested

const FULL_HEIGHT := 118.0
const COMPACT_HEIGHT := 34.0
const TICKER_STRIDE := 138.0

var compact_mode := false:
	set(value):
		if compact_mode == value:
			return
		compact_mode = value
		custom_minimum_size.y = COMPACT_HEIGHT if value else FULL_HEIGHT
		_expand_button.visible = value
		_position_expand_button()
		_hover_zone = ""
		_hover_ticker = ""
		tooltip_text = ""
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		queue_redraw()

const PX := 2
const INK := Color("#090d16")
const BAYER4 := [
	[0, 8, 2, 10],
	[12, 4, 14, 6],
	[3, 11, 1, 9],
	[15, 7, 13, 5],
]

const PLANT_SPRITE := [
	"....kkkk....",
	"..kkGGGGkk..",
	".kGGggggGGk.",
	"kGGgkkkkggGk",
	".kGgkGGkggk.",
	"kkggkGGkggkk",
	"kGGggggggGGk",
	".kggggggggk.",
	"..kkeeeeekk.",
	"...keeeeek..",
	"..kkkkkkkk..",
	".kwwwwwwwwk.",
	".kssssssssk.",
	"..kwwwwwwk..",
	"..kssssssk..",
	"...kkkkkk...",
]

const ANALYST_FEMALE := [
	"....kkkkkk....",
	"..kkHHHHHHkk..",
	".kHHhHHHHhHHk.",
	"kHHhHhhhhHhHHk",
	"kHhhksssskhhHk",
	"kHhkswwwwskhHk",
	"kHhkswkkwskhHk",
	"kHhksssssskhHk",
	".kHkssmmsskhk.",
	"..kkksssskkk..",
	"..kBBBBBBBBk..",
	".kBBbwwwwbBBk.",
	".kBBbttttbBBk.",
	".kBBbttttbBBk.",
	"..ksskkkkssk..",
	"..kCCCCCCCCk..",
	"..kddddddddk..",
	"...kss..ssk...",
	"...kss..ssk...",
	"...kkk..kkk...",
]

const ANALYST_MALE := [
	"....kkkkkk....",
	"...kHHHHHHk...",
	"..kHHhHHhHHk..",
	"..kHhhhhhhHk..",
	"..kssssssssk..",
	"..kswksskwsk..",
	"..kswksskwsk..",
	"..kssssssssk..",
	"...kssmmssk...",
	"...kkkkkkkk...",
	"..kWWWWWWWWk..",
	".kWWwTTTTwWWk.",
	".kWWwTTTTwWWk.",
	".kWWssWWssWWk.",
	"..kddddddddk..",
	"..kddddddddk..",
	"...kdd..ddk...",
	"...kdd..ddk...",
	"...kkk..kkk...",
]

const TRADER_SEATED := [
	"....kkkkkk....",
	"...kHHHHHHk...",
	"..kHHhHHHHHk..",
	"..kHhhhhhhHk..",
	"..kHhhhhhhss..",
	"...khhhhhssk..",
	"....kkkksssk..",
	"..kkSSSSSSkk..",
	".kSSsSSSSsSSk.",
	".kCCCCCCCCCCk.",
	"kCCccccccccCCk",
	"kCCccccccccCCk",
	"kCCccccccccCCk",
	".kCCCCCCCCCCk.",
	"..kkkkkkkkkk..",
	"....kddddk....",
	"...kddddddk...",
	"..kkkkkkkkkk..",
]

var game: Node
var _anim_accum := 0.0
var _frame := 0
var _tape_scroll := 0.0
var _tape_items: Array[Dictionary] = []
var _portrait_cache: Dictionary = {}
var _hover_zone := ""
var _hover_ticker := ""
var _quip_text := ""
var _quip_timer := 0.0
var _quip_index := 0
var _expand_button: Button


func _init() -> void:
	custom_minimum_size = Vector2(280, FULL_HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_expand_button = SmaKit.button(I18n.t("pixelOffice.expand"), func(): expand_requested.emit())
	_expand_button.name = "ExpandOfficeBanner"
	_expand_button.tooltip_text = I18n.t("pixelOffice.mode.expanded")
	_expand_button.focus_mode = Control.FOCUS_ALL
	SmaKit.set_small_font(_expand_button, 12)
	_expand_button.hide()
	add_child(_expand_button)
	resized.connect(_position_expand_button)
	mouse_exited.connect(func():
		if _hover_zone != "":
			_hover_zone = ""
			_hover_ticker = ""
			mouse_default_cursor_shape = Control.CURSOR_ARROW
			tooltip_text = ""
			queue_redraw())


var _reaction_until := 0
var _bubble_id := ""
var _bubble_rect := Rect2()


func setup(game_ref: Node) -> void:
	game = game_ref
	if not game.trade_filled.is_connected(_on_fill):
		game.trade_filled.connect(_on_fill)
	refresh_state()


func _process(delta: float) -> void:
	if _quip_timer > 0.0:
		_quip_timer = maxf(0.0, _quip_timer - delta)
		if _quip_timer <= 0.0:
			_quip_text = ""
			queue_redraw()
	if not is_visible_in_tree() or DisplayServer.get_name() == "headless":
		return
	var ratio := _session_ratio()
	var light_step := 0 if ratio < 0.35 else 1 + int(smoothstep(0.72, 1.0, ratio) * 24.0)
	if light_step != _session_light_step:
		_session_light_step = light_step
		queue_redraw()
	if _reaction_count > 1:
		var previous_card := int(_intel_elapsed / INTEL_SECONDS)
		_intel_elapsed += delta
		if previous_card != int(_intel_elapsed / INTEL_SECONDS):
			queue_redraw()
	if _reduced_motion():
		return
	if _reaction_count == 0:
		_intel_elapsed += delta
	_anim_accum += delta
	_tape_scroll += delta * 38.0
	if _anim_accum >= 0.16:
		_anim_accum = 0.0
		_frame = (_frame + 1) % 16
		if _frame % 8 == 0:
			_refresh_tape()
			_refresh_intelligence()
		queue_redraw()


func _win_x_grid() -> int:
	var w := int(floor(size.x / float(PX)))
	return mini(168, maxi(124, int(w * 0.27)))


func _has_prop(prop_id: String) -> bool:
	if game == null or not ("office" in game):
		return false
	return SmaOffice.is_displayed(game.office, prop_id)


func _hired_staff_ids() -> Array[String]:
	var ids: Array[String] = []
	if game != null and ("fund" in game) and typeof(game.fund) == TYPE_DICTIONARY:
		for emp in game.office_staff():
			if typeof(emp) == TYPE_DICTIONARY:
				var rid := String(emp.get("id", ""))
				if rid == "":
					rid = String(emp.get("role", ""))
				if rid != "" and not ids.has(rid):
					ids.append(rid)
	return ids


func _hit_test(pos: Vector2) -> Dictionary:
	if compact_mode:
		var tape := _compact_tape_rect()
		var item := _ticker_hit(pos, tape)
		if not item.is_empty():
			return item
		var mentor := _compact_mentor_rect()
		if mentor.has_point(pos):
			var info := _mentor_tip_info(_is_alert_state())
			if info.has("page"):
				return {"zone": "intel", "page": info["page"], "rect": mentor}
			return {"zone": "mentor", "mentor": info["char"], "rect": mentor}
		return {"zone": ""}
	if _bubble_rect.has_point(pos):
		return {"zone":"quest","rect":_bubble_rect}
	var win_x := _win_x_grid()
	var w := int(floor(size.x / float(PX)))
	var win_total_w := maxi(60, w - win_x - 3)
	# 0. Top-left Kairosoft Renovation Shop Button [★ 装修]
	var shop_rect := Rect2(float(3 * PX), float(3 * PX), float(21 * PX), float(12 * PX))
	if shop_rect.has_point(pos):
		return {"zone": "shop", "rect": shop_rect}
	# 1. Right-corner Mentor Avatar + Speech Bubble
	if _show_expanded_tip():
		var avatar := _mentor_avatar_rect().grow(2)
		var bubble := _mentor_bubble_rect().grow(2)
		if avatar.has_point(pos) or bubble.has_point(pos):
			var info := _mentor_tip_info(_is_alert_state())
			if bubble.has_point(pos) and info.has("page"):
				return {"zone": "intel", "page": String(info["page"]), "rect": bubble}
			return {"zone": "mentor", "mentor": String(info["char"]), "rect": avatar}
	# 2. Top LED Stock Ticker Strip
	var led_left := float((win_x + 2) * PX)
	var led_right := float((win_x + win_total_w - 2) * PX)
	var led_rect := Rect2(led_left, float(3 * PX), maxf(20.0, led_right - led_left), float(10 * PX))
	var item := _ticker_hit(pos, led_rect)
	if not item.is_empty():
		return item
	# 3. Left Honors Zone (Bookshelf / Award Plaque / Hanging Banner)
	var honors_rect := Rect2(float(4 * PX), float(18 * PX), float((maxi(32, win_x - 76)) * PX), size.y - float(22 * PX))
	if honors_rect.has_point(pos):
		return {"zone": "honors", "rect": honors_rect}
	# 4. Trader Desk & Coffee Mug Zone
	var left_desk_x := maxi(26, win_x - 74)
	var coffee_rect := Rect2(float(left_desk_x * PX), float(22 * PX), float(58 * PX), size.y - float(26 * PX))
	if coffee_rect.has_point(pos):
		return {"zone": "coffee", "rect": coffee_rect}
	# 5. Visiting Rival Chibi Zone in front of panoramic window
	var vis_rect := Rect2(float((win_x + 2) * PX), float(24 * PX), float(17 * PX), size.y - float(26 * PX))
	if vis_rect.has_point(pos):
		return {"zone": "visitor", "rival": _current_visitor_id(), "rect": vis_rect}
	# 6. Interactive Desk Tabby Cat ("橘宝 / Mochi") cushion beside the window
	var pet_rect := Rect2(float((win_x + 19) * PX), float(34 * PX), float(11 * PX), size.y - float(36 * PX))
	if win_x + 32 < w - 20 and pet_rect.has_point(pos):
		return {"zone": "pet", "rect": pet_rect}
	# 7. Active Random Floor Visitor encounter chibi with floating "?" bubble
	var guest := _active_floor_guest()
	if not guest.is_empty():
		var gx := win_x + 102
		var right_reserve := 136 if w >= 420 else 18
		if gx + 16 < w - right_reserve:
			var guest_rect := Rect2(float((gx - 2) * PX), float(20 * PX), float(18 * PX), size.y - float(22 * PX))
			if guest_rect.has_point(pos):
				return {"zone": "guest", "guestId": String(guest.get("id", "")), "rect": guest_rect}
	return {"zone": ""}


func _ticker_hit(pos: Vector2, tape: Rect2) -> Dictionary:
	if not tape.has_point(pos) or _tape_items.is_empty():
		return {}
	var cycle := maxf(tape.size.x, _tape_items.size() * TICKER_STRIDE)
	var offset := fposmod(pos.x - tape.position.x + _tape_scroll, cycle)
	var index := mini(int(offset / TICKER_STRIDE), _tape_items.size() - 1)
	return {"zone": "ticker", "ticker": String(_tape_items[index]["sym"]), "rect": tape}


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hit := _hit_test(event.position)
		var z := String(hit.get("zone", ""))
		var sym := String(hit.get("ticker", ""))
		if z != _hover_zone or sym != _hover_ticker:
			_hover_zone = z
			_hover_ticker = sym
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if z != "" else Control.CURSOR_ARROW
			match z:
				"shop":
					tooltip_text = I18n.t("office.hoverShop")
				"mentor":
					tooltip_text = I18n.t("pixelOffice.hoverMentor")
				"intel":
					tooltip_text = I18n.t("desk.intel.click")
				"honors":
					tooltip_text = I18n.t("pixelOffice.hoverHonors")
				"coffee":
					tooltip_text = I18n.t("pixelOffice.hoverCoffee")
				"visitor":
					tooltip_text = I18n.t("pixelOffice.hoverVisitor", {
						"name": I18n.t("story.char.%s.name" % _current_visitor_id()),
					})
				"pet":
					tooltip_text = I18n.t("visitor.pet.hover")
				"guest":
					var ginfo := _active_floor_guest()
					var gid := String(ginfo.get("id", ""))
					tooltip_text = I18n.t("visitor.hoverGuest", {
						"name": I18n.t("visitor.%s.name" % gid) if gid != "" else "",
					})
				"ticker":
					tooltip_text = I18n.t("pixelOffice.hoverTicker", {"ticker": sym})
				_:
					tooltip_text = ""
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var hit := _hit_test(event.position)
		var z := String(hit.get("zone", ""))
		if z == "":
			return
		accept_event()
		if z == "quest":
			hotspot_clicked.emit("quest",{"id":_bubble_id})
		elif z == "shop":
			hotspot_clicked.emit("shop", {})
		elif z == "coffee":
			_quip_index = (_quip_index + 1) % 6
			_quip_text = I18n.t("pixelOffice.quip.%d" % (_quip_index + 1))
			_quip_timer = 4.6
			queue_redraw()
			hotspot_clicked.emit("coffee", {"pos": get_global_transform_with_canvas() * event.position, "quip": _quip_text})
		elif z == "visitor":
			var rid := String(hit.get("rival", _current_visitor_id()))
			_quip_text = _visitor_quip(rid)
			_quip_timer = 5.4
			queue_redraw()
			hotspot_clicked.emit("visitor", {
				"rival": rid,
				"pos": get_global_transform_with_canvas() * event.position,
				"quip": _quip_text,
			})
		elif z == "pet":
			_quip_text = I18n.t("visitor.pet.quip")
			_quip_timer = 4.2
			queue_redraw()
			hotspot_clicked.emit("pet", {
				"pos": get_global_transform_with_canvas() * event.position,
			})
		elif z == "guest":
			hotspot_clicked.emit("guest", {
				"guestId": String(hit.get("guestId", "")),
				"pos": get_global_transform_with_canvas() * event.position,
			})
		elif z == "mentor":
			hotspot_clicked.emit("mentor", {"mentor": String(hit.get("mentor", "lin_lan"))})
		elif z == "intel":
			hotspot_clicked.emit("intel", {"page": String(hit["page"])})
		elif z == "honors":
			hotspot_clicked.emit("honors", {})
		elif z == "ticker":
			hotspot_clicked.emit("ticker", {"ticker": String(hit.get("ticker", "APLA"))})


func refresh_state() -> void:
	_refresh_tape()
	_refresh_intelligence()
	queue_redraw()


func _refresh_intelligence() -> void:
	if game == null:
		return
	var items: Array[Dictionary] = game.desk_intelligence()
	if items != _intel:
		_intel = items
		_reaction_count = 0
		for item in _intel:
			if bool(item.get("reaction", false)):
				_reaction_count += 1
		_intel_elapsed = 0.0


func _refresh_tape() -> void:
	_tape_items.clear()
	if game == null or game.exchange == null:
		for sym in [["APLA", 182.40, 2.1], ["NVDO", 95.36, 2.4], ["MSFY", 39.20, -0.9], ["MKT", 100.8, 0.8]]:
			_tape_items.append({"sym": sym[0], "price": sym[1], "chg": sym[2]})
		return
	for symbol in ["APLA", "NVDO", "MSFY", "GOGL", "AMZN", "VISO", "MKT"]:
		if not game.exchange.state["companies"].has(symbol):
			continue
		var q: Dictionary = game.exchange.quote(symbol)
		_tape_items.append({
			"sym": symbol,
			"price": float(q.get("last", 0.0)),
			"chg": float(q.get("changePct", 0.0)),
		})


func _px(gx: int, gy: int, gw: int, gh: int, color: Color) -> void:
	draw_rect(Rect2(float(gx * PX), float(gy * PX), float(gw * PX), float(gh * PX)), color)


func _draw_sprite(gx: int, gy: int, rows: Array, pal: Dictionary) -> void:
	for r in rows.size():
		var line := String(rows[r])
		var run_ch := ""
		var run_start := 0
		for c in line.length():
			var ch := line.substr(c, 1)
			if ch != run_ch:
				if run_ch != "" and run_ch != "." and pal.has(run_ch):
					_px(gx + run_start, gy + r, c - run_start, 1, pal[run_ch])
				run_ch = ch
				run_start = c
		if run_ch != "" and run_ch != "." and pal.has(run_ch):
			_px(gx + run_start, gy + r, line.length() - run_start, 1, pal[run_ch])


func _tier() -> int:
	if game == null:
		return 1
	if game.is_fund_active() or int(game.career.get("rank", 1)) >= 5:
		return 3
	if int(game.career.get("rank", 1)) >= 3:
		return 2
	return 1


func _is_alert_state() -> bool:
	if game == null or game.exchange == null:
		return false
	if _has_personal_call():
		return true
	if game.is_fund_active() and game.get_fund_drawdown() >= 12.0:
		return true
	return false


func _has_personal_call() -> bool:
	return game != null and game.exchange != null and game.exchange.state["account"]["margin"].get("call") != null


func _reduced_motion() -> bool:
	return game != null and bool(game.settings.get("reducedMotion", false))


func _bear_pressure() -> bool:
	return game != null and game.office_bear_pressure()


func _trophy_glow() -> float:
	if game == null or not game.office_new_trophy():
		return 0.0
	if _reduced_motion():
		return 0.5
	return 0.55 + 0.40 * sin(float(_frame) * TAU / 16.0)


func _session_ratio() -> float:
	var second := int(game.exchange.state.get("second", 0)) if game != null and game.exchange != null else 0
	return clampf(float(second) / SmaExchange.SESSION_SECONDS, 0.0, 1.0)


func _sky_bands(alert: bool, ratio: float) -> Array[Color]:
	if alert and (not _bear_pressure() or _has_personal_call()):
		return [Color("#2b0912"), Color("#4c0f1d"), Color("#7f1d1d"), Color("#b91c1c"), Color("#ef4444")]
	var day: Array[Color] = [Color("#5098d1"), Color("#6fb5e4"), Color("#99d1ef"), Color("#c3e6f4"), Color("#e9eff0")]
	if ratio < 0.35:
		day = [Color("#579bc7"), Color("#78b9de"), Color("#acd8ec"), Color("#f5e3b8"), Color("#f7c981")]
	if ratio >= 0.72:
		var dusk := [Color("#35254f"), Color("#674777"), Color("#ab6684"), Color("#e28d72"), Color("#fac365")]
		var blend := smoothstep(0.72, 1.0, ratio)
		for index in day.size():
			day[index] = day[index].lerp(dusk[index], blend)
	if _storm():
		day = [Color("#293951"),Color("#445671"),Color("#65788a"),Color("#8799aa"),Color("#b9c5ce")]
	elif _sunshine():
		day = [Color("#7194c9"),Color("#f0a177"),Color("#fdbe79"),Color("#ffe191"),Color("#fff4c4")]
	if _bear_pressure():
		var red := [Color("#52354d"), Color("#794052"), Color("#a45a62"), Color("#ce7773"), Color("#e58f7f")]
		for index in day.size():
			day[index] = day[index].lerp(red[index], 0.72)
	return day


func _draw() -> void:
	if compact_mode:
		_draw_compact()
		return
	var w := int(floor(size.x / float(PX)))
	var h := int(floor(size.y / float(PX)))
	if w < 80 or h < 45:
		return
	var tier := _tier()
	var alert := _is_alert_state()
	var ratio := _session_ratio()
	var sky := _sky_bands(alert, ratio)
	var floor_y := h - 7

	# 1. Outer frame & warm studio wall (matching Reference B's warm cream & slate interior)
	var light := SmaUiTheme.mode == "light" and not alert
	var wall_col := Color("#ead8b8") if not alert else Color("#3b1c24")
	var wall_trim := Color("#d1bc97") if not alert else Color("#592633")
	if light:
		wall_col = Color("#f4e5c9")
		wall_trim = Color("#ddc49f")
	_px(0, 0, w, h, Color("#84694f") if light else INK)
	_px(1, 1, w - 2, floor_y - 1, wall_col)
	_px(1, floor_y - 4, w - 2, 4, wall_trim)
	_px(1, floor_y - 4, w - 2, 1, Color("#bfa57d") if not alert else Color("#7f1d1d"))

	# 2. Left architectural zone: Elevator / Bookshelf + Hanging Academy/Fund Banner
	var win_x := mini(168, maxi(124, int(w * 0.27)))
	_draw_left_zone(tier, win_x, floor_y, alert)

	# 3. Right panoramic zone: Recessed LED Ticker Bar + Bayer-Dithered Skyline Windows
	var win_total_w := maxi(60, w - win_x - 3)
	_draw_led_and_windows(win_x, win_total_w, floor_y, sky, alert, ratio)
	_draw_weather(win_x,win_total_w,floor_y)

	# 4. Warm wooden floor & bottom beam divider
	_px(1, floor_y, w - 2, h - floor_y - 1, Color("#6b4226"))
	_px(1, floor_y, w - 2, 1, INK)
	_px(1, floor_y + 1, w - 2, 1, Color("#9c6640"))
	_px(1, h - 2, w - 2, 1, Color("#3d2312"))
	for gx in range(8, w - 4, 22):
		_px(gx, floor_y + 2, 1, h - floor_y - 4, Color("#4a2c18"))

	# 5. Desks, monitors, plants & animated 1px-outlined chibi staff
	_draw_floor_actors(tier, win_x, w, floor_y, alert)

	# 5b. Live market-mood atmosphere (golden celebration sparkles / crisis beacon)
	_draw_mood_atmosphere(win_x, win_total_w, floor_y, alert)
	_draw_rewards(win_x,floor_y)

	# 6. Dynamic text overlays (Banner title, scrolling colored LED quotes, Mentor tip bubble)
	_draw_text_and_mentor_overlay(tier, win_x, win_total_w, alert)


func _position_expand_button() -> void:
	if not compact_mode:
		return
	var button_size := _expand_button.get_combined_minimum_size()
	_expand_button.size = Vector2(button_size.x, maxf(26.0, button_size.y))
	_expand_button.position = Vector2(size.x - _expand_button.size.x - 4.0,
		(size.y - _expand_button.size.y) * 0.5)
	queue_redraw()


func _compact_mentor_rect() -> Rect2:
	var right := size.x - _expand_button.get_combined_minimum_size().x - 9.0
	var width := minf(292.0, size.x * (0.64 if _reaction_count > 0 else 0.43))
	return Rect2(right - width, 4.0, width, size.y - 8.0)


func _compact_tape_rect() -> Rect2:
	return Rect2(6.0, 4.0, maxf(0.0, _compact_mentor_rect().position.x - 12.0), size.y - 8.0)


func _draw_compact() -> void:
	var alert := _is_alert_state()
	draw_rect(Rect2(Vector2.ZERO, size), SmaUiTheme.PANEL_ALT)
	draw_line(Vector2(0, size.y - 1), Vector2(size.x, size.y - 1), SmaUiTheme.BORDER, 2.0)
	var tape := _compact_tape_rect()
	draw_rect(tape, Color("#0b1324"))
	_draw_ticker_tape(tape.position.x + 4.0, tape.end.x - 4.0, 21.0, alert)
	var mentor := _compact_mentor_rect()
	var info := _mentor_tip_info(alert)
	var reaction := bool(info.get("reaction", false))
	var bear_tip := reaction and String(info["tipKey"]).begins_with("pixelOffice.reaction.bear.")
	draw_rect(mentor, Color("#fee2e2") if bear_tip else SmaUiTheme.PANEL)
	var border := SmaUiTheme.BORDER.lerp(SmaUiTheme.GOLD, _trophy_glow())
	draw_rect(mentor, SmaUiTheme.ACCENT if _hover_zone in ["mentor", "intel"] else border, false)
	var tex := _load_portrait(String(info["char"]))
	if tex != null:
		var side := float(tex.get_width())
		draw_texture_rect_region(tex, Rect2(mentor.position + Vector2(3, 3), Vector2(20, 20)),
			Rect2(0, 0, side, minf(side, float(tex.get_height()))))
	var font := SmaUiTheme.pixel_font_10()
	var width := maxf(0.0, mentor.size.x - 33.0)
	var tip := String(info["tip"])
	if reaction:
		var color := Color("#541e2a") if bear_tip else SmaUiTheme.TEXT
		var baseline := 11 if font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x > width else 17
		draw_multiline_string(font, mentor.position + Vector2(28, baseline), tip,
			HORIZONTAL_ALIGNMENT_LEFT, width, 10, 2, color)
	else:
		draw_string(font, mentor.position + Vector2(28, 17), tip,
			HORIZONTAL_ALIGNMENT_LEFT, width, 10, SmaUiTheme.TEXT)


func _draw_left_zone(tier: int, win_x: int, floor_y: int, alert: bool) -> void:
	# Top-left Kairosoft Renovation Shop Button [★]
	var shop_hov := _hover_zone == "shop"
	_px(3, 4, 20, 11, INK)
	_px(4, 5, 18, 9, Color("#f59e0b") if shop_hov else Color("#d97706"))
	_px(4, 5, 18, 1, Color("#fef08a"))
	_px(4, 13, 18, 1, Color("#78350f"))

	# Hanging white/cream cloth banner with pixel pins (like "FARVIEW FUND I" in Reference B)
	var bx := 26
	var bw := maxi(80, win_x - bx - 10)
	var by := 4
	var bh := 15
	# Corner pins & cords
	_px(bx - 1, by - 1, 3, 3, INK)
	_px(bx, by, 1, 1, Color("#94a3b8"))
	_px(bx + bw - 2, by - 1, 3, 3, INK)
	_px(bx + bw - 1, by, 1, 1, Color("#94a3b8"))
	# Banner body with notched outline & cloth shadow
	_px(bx, by + 1, bw, bh, INK)
	_px(bx + 1, by + 2, bw - 2, bh - 2, Color("#f8fafc") if not alert else Color("#fee2e2"))
	_px(bx + 1, by + bh - 2, bw - 2, 1, Color("#cbd5e1"))
	_px(bx + 2, by + 3, bw - 4, 1, Color("#e2e8f0"))

	# Far-left prop: Silver Elevator (Tier 2/3) or Cozy Bookshelf (Tier 1)
	if tier >= 2:
		var ex := 4
		var ey := 20
		var ew := 18
		var eh := floor_y - ey
		_px(ex, ey, ew, eh, INK)
		_px(ex + 1, ey + 1, ew - 2, eh - 1, Color("#64748b"))
		_px(ex + 2, ey + 2, ew - 4, eh - 2, Color("#94a3b8"))
		_px(ex + int(ew / 2), ey + 2, 1, eh - 2, Color("#334155"))
		_px(ex + 3, ey + 3, 2, eh - 5, Color("#cbd5e1"))
		# Elevator floor LED
		_px(ex + 7, ey - 3, 4, 2, INK)
		_px(ex + 8, ey - 2, 2, 1, Color("#4ade80") if not alert else Color("#ef4444"))
		# Framed Gold Award Plaque beside elevator
		_px(ex + ew + 4, ey + 2, 12, 10, INK)
		var glow := _trophy_glow()
		_px(ex + ew + 5, ey + 3, 10, 8, Color("#fbbf24").lerp(Color("#fff3b6"), glow))
		_px(ex + ew + 6, ey + 4, 8, 6, Color("#1e293b"))
		_px(ex + ew + 7, ey + 6, 6, 2, Color("#5eead4"))
		if glow > 0.0:
			draw_rect(Rect2((ex + ew + 3) * PX, (ey + 1) * PX, 14 * PX, 12 * PX),
				Color(1.0, 0.78, 0.30, glow * 0.48), false, 2.0)
	else:
		var sx := 4
		var sy := 23
		var sw := 18
		var sh := floor_y - sy
		_px(sx, sy, sw, sh, INK)
		_px(sx + 1, sy + 1, sw - 2, sh - 1, Color("#784421"))
		_px(sx + 2, sy + 2, sw - 4, 1, Color("#a36236"))
		for shelf_y in [sy + 4, sy + 12, sy + 20]:
			if shelf_y + 5 >= floor_y:
				break
			_px(sx + 2, shelf_y, sw - 4, 6, Color("#3d210f"))
			var book_cols := [Color("#ef4444"), Color("#3b82f6"), Color("#22c55e"), Color("#fbbf24"), Color("#a855f7")]
			for bi in 4:
				_px(sx + 3 + bi * 3, shelf_y + 1, 2, 5, book_cols[(bi + shelf_y) % book_cols.size()])


func _draw_led_and_windows(win_x: int, total_w: int, floor_y: int,
		sky: Array[Color], alert: bool, ratio: float) -> void:
	# Recessed dark LED ticker strip across the top of the windows
	var led_y := 3
	var led_h := 10
	_px(win_x, led_y, total_w, led_h, INK)
	_px(win_x + 1, led_y + 1, total_w - 2, led_h - 2, Color("#070b12"))
	_px(win_x + 1, led_y + led_h - 2, total_w - 2, 1, Color("#334155"))

	# Panoramic window frame below LED bar
	var wy := led_y + led_h
	var wh := floor_y - wy
	var light := SmaUiTheme.mode == "light" and not alert
	var frame := Color("#907354") if light else INK
	var trim := Color("#c2a582") if light else Color("#475569")
	_px(win_x, wy, total_w, wh, frame)
	_px(win_x + 1, wy + 1, total_w - 2, wh - 1, trim)

	var inner_x := win_x + 3
	var inner_y := wy + 3
	var inner_w := total_w - 6
	var inner_h := wh - 4
	if inner_w <= 8 or inner_h <= 8:
		return

	# Bayer 4x4 ordered-dithered sky gradient
	var n_bands := sky.size() - 1
	for ry in inner_h:
		var t := float(ry) / float(maxi(1, inner_h - 1)) * float(n_bands)
		var bi := mini(n_bands - 1, int(floor(t)))
		var frac := t - float(bi)
		var c_a: Color = sky[bi]
		var c_b: Color = sky[bi + 1]
		if frac < 0.15:
			_px(inner_x, inner_y + ry, inner_w, 1, c_a)
		elif frac > 0.85:
			_px(inner_x, inner_y + ry, inner_w, 1, c_b)
		else:
			var bayer_row: Array = BAYER4[ry % 4]
			var thresh := int(frac * 16.0)
			var run_col := c_b if int(bayer_row[0]) < thresh else c_a
			var run_start := 0
			for rx in inner_w:
				var c_cur := c_b if int(bayer_row[rx % 4]) < thresh else c_a
				if c_cur != run_col:
					_px(inner_x + run_start, inner_y + ry, rx - run_start, 1, run_col)
					run_col = c_cur
					run_start = rx
			_px(inner_x + run_start, inner_y + ry, inner_w - run_start, 1, run_col)

	# Distant skyline layer
	var back_col := sky[0].lerp(Color("#1a1433"), 0.55)
	var bx := inner_x + 2
	var b_idx := 0
	while bx < inner_x + inner_w - 10:
		var bw := 10 + (b_idx * 5) % 9
		var bh := 12 + (b_idx * 7 + 3) % 16
		_px(bx, inner_y + inner_h - bh, bw, bh, back_col)
		bx += bw + 2
		b_idx += 1

	# Foreground 3D skyscraper silhouettes with lit yellow/cyan pixel windows
	var front_col := Color("#23193d") if not alert else Color("#280911")
	var front_hi := Color("#3b2c5e") if not alert else Color("#4c1220")
	var evening := smoothstep(0.72, 1.0, ratio)
	if not alert:
		front_col = Color("#3b5776").lerp(front_col, evening)
		front_hi = Color("#587a96").lerp(front_hi, evening)
	var lit_windows := 16 if alert else int(lerpf(1.0, 16.0, evening))
	var window_color := Color("#82a7bd").lerp(Color("#fde047"), evening)
	if alert:
		window_color = Color("#fbbf24")
	var fx := inner_x + 6
	var f_idx := 0
	while fx < inner_x + inner_w - 12:
		var fw := 11 + (f_idx * 7) % 10
		var fh := 10 + (f_idx * 11 + 5) % 20
		var fy := inner_y + inner_h - fh
		_px(fx, fy, fw, fh, front_col)
		_px(fx, fy, 2, fh, front_hi)
		if f_idx % 3 == 0 and fy - 4 > inner_y:
			_px(fx + int(fw / 2), fy - 4, 1, 4, front_hi)
		for wy_lit in range(fy + 3, inner_y + inner_h - 2, 4):
			for wx_lit in range(fx + 3, fx + fw - 2, 3):
				var pattern := (wx_lit * 5 + wy_lit * 7 + f_idx * 3) % 24
				var glass := front_hi if pattern % 3 == 0 else front_col
				_px(wx_lit, wy_lit, 1, 2, window_color if pattern < lit_windows else glass)
		fx += fw + 6
		f_idx += 1

	# Subtle 45-degree glass sheen streaks across windowpanes
	var sheen := Color(1.0, 1.0, 1.0, 0.08)
	for s_off in range(14, inner_w - 20, 56):
		for ry in inner_h:
			var sx := inner_x + s_off - int(ry * 0.6)
			if sx >= inner_x and sx + 5 < inner_x + inner_w:
				_px(sx, inner_y + ry, 4, 1, sheen)

	# Vertical steel window mullions (3-4 panes like Reference B)
	var panes := 3 if inner_w > 180 else 2
	var pane_w := int(inner_w / panes)
	for p_i in range(1, panes):
		var mx := inner_x + p_i * pane_w
		_px(mx - 1, wy + 1, 3, wh - 1, frame)
		_px(mx, wy + 1, 1, wh - 1, trim)


func _draw_monitor(gx: int, gy: int, gw: int, gh: int, alert: bool, seed_off: int) -> void:
	_px(gx, gy, gw, gh, INK)
	_px(gx + 1, gy + 1, gw - 2, gh - 2, Color("#334155"))
	_px(gx + 2, gy + 2, gw - 4, gh - 4, Color("#061310") if not alert else Color("#24080d"))
	# Mini candlestick chart inside monitor
	var up_col := SmaUiTheme.CRT_POSITIVE
	var dn_col := SmaUiTheme.CRT_NEGATIVE
	var cols := maxi(2, gw - 5)
	for ci in cols:
		if ci % 2 == 1:
			continue
		var step := ((ci + (_frame / 2) + seed_off) % 5)
		var cy := gy + gh - 4 - mini(gh - 6, step)
		var ch := clampi(2 + (step % 2), 1, maxi(1, gh - 5))
		_px(gx + 2 + ci, clampi(cy, gy + 2, gy + gh - 4), 1,
			mini(ch, gy + gh - 3 - clampi(cy, gy + 2, gy + gh - 4)),
			up_col if ((ci + seed_off) % 4 != 0) else dn_col)


func _draw_workstation_left(gx: int, floor_y: int, quad: bool, alert: bool) -> void:
	var desk_y := floor_y - 12
	var desk_w := 56
	# Monitors on left half of desk
	if quad:
		_draw_monitor(gx + 6, desk_y - 20, 14, 10, alert, 0)
		_draw_monitor(gx + 21, desk_y - 20, 14, 10, alert, 2)
	_draw_monitor(gx + 6, desk_y - 10, 14, 10, alert, 1)
	_draw_monitor(gx + 21, desk_y - 10, 14, 10, alert, 3)
	_px(gx + 12, desk_y - 1, 3, 1, INK)
	_px(gx + 27, desk_y - 1, 3, 1, INK)

	# Steaming coffee mug OR Upgraded Pro Espresso Machine on right side of desk
	if _has_prop("espresso_bar"):
		_px(gx + 44, desk_y - 8, 9, 8, INK)
		_px(gx + 45, desk_y - 7, 7, 2, Color("#dc2626"))
		_px(gx + 45, desk_y - 5, 7, 4, Color("#cbd5e1"))
		_px(gx + 46, desk_y - 3, 2, 2, Color("#1e293b"))
		_px(gx + 49, desk_y - 3, 2, 2, Color("#f8fafc"))
		var st_e := (_frame / 2) % 3
		_px(gx + 46, desk_y - 10 - st_e, 1, 2, Color(1, 1, 1, 0.75))
		_px(gx + 50, desk_y - 9 - ((st_e + 1) % 3), 1, 2, Color(1, 1, 1, 0.75))
	else:
		_px(gx + 47, desk_y - 4, 4, 4, INK)
		_px(gx + 48, desk_y - 3, 2, 3, Color("#f8fafc"))
		var steam_shift := (_frame / 2) % 3
		_px(gx + 48 + (steam_shift % 2), desk_y - 6 - steam_shift, 1, 1, Color(1, 1, 1, 0.65))

	# Wooden desk with drawers & under-desk PC tower
	_px(gx, desk_y, desk_w, 3, INK)
	_px(gx + 1, desk_y + 1, desk_w - 2, 1, Color("#d98a4e"))
	_px(gx + 1, desk_y + 2, desk_w - 2, 1, Color("#9a582b"))
	# Legs & drawer cabinet
	_px(gx + 2, desk_y + 3, 2, 9, INK)
	_px(gx + 5, desk_y + 4, 7, 8, INK)
	_px(gx + 6, desk_y + 5, 5, 7, Color("#334155"))
	_px(gx + 7, desk_y + 6, 1, 1, Color("#4ade80") if (_frame % 4 != 0) else Color("#fbbf24"))
	_px(gx + 41, desk_y + 3, 13, 9, INK)
	_px(gx + 42, desk_y + 4, 11, 8, Color("#b8733e"))
	_px(gx + 42, desk_y + 7, 11, 1, INK)
	_px(gx + 46, desk_y + 5, 3, 1, Color("#5c3116"))
	_px(gx + 46, desk_y + 9, 3, 1, Color("#5c3116"))

	# Seated chibi trader (player) in ergonomic swivel chair
	var bob := 0 if (_frame % 8 < 4) else 1
	var t_pal := {
		"k": INK,
		"H": Color("#4a2c18"), "h": Color("#6e4326"),
		"s": Color("#fcd5b8"),
		"S": Color("#e2e8f0"),
		"C": Color("#1e293b"), "c": Color("#334155"),
		"d": Color("#0f172a"),
	}
	_draw_sprite(gx + 24, floor_y - 18 + bob, TRADER_SEATED, t_pal)


func _draw_center_analysts(gx: int, floor_y: int, include_male: bool, alert: bool) -> void:
	var desk_y := floor_y - 12
	var desk_w := 74 if include_male else 38
	# Monitors behind desk
	_draw_monitor(gx + 22, desk_y - 11, 14, 10, alert, 4)
	_px(gx + 28, desk_y - 1, 2, 1, INK)
	if include_male:
		_draw_monitor(gx + 37, desk_y - 11, 14, 10, alert, 6)
		_px(gx + 43, desk_y - 1, 2, 1, INK)

	# Desk surface & legs
	_px(gx + 12, desk_y, desk_w, 3, INK)
	_px(gx + 13, desk_y + 1, desk_w - 2, 1, Color("#d98a4e"))
	_px(gx + 13, desk_y + 2, desk_w - 2, 1, Color("#9a582b"))
	_px(gx + 14, desk_y + 3, 2, 9, INK)
	_px(gx + 12 + desk_w - 4, desk_y + 3, 2, 9, INK)
	if include_male:
		_px(gx + 46, desk_y + 3, 2, 9, INK)

	# Female analyst (Lin Lan / Research mentor) with tablet
	var blink_f := (_frame == 7)
	var f_pal := {
		"k": INK,
		"H": Color("#5c3324"), "h": Color("#824b37"),
		"s": Color("#fcd5b8"),
		"w": Color("#fcd5b8") if blink_f else Color("#ffffff"),
		"m": Color("#c26d68"),
		"B": Color("#94a3b8"), "b": Color("#cbd5e1"),
		"t": Color("#475569"),
		"C": Color("#1e3a5f"), "d": Color("#1e293b"),
	}
	_draw_sprite(gx + 2, floor_y - 20, ANALYST_FEMALE, f_pal)

	if include_male:
		var blink_m := (_frame == 13)
		var m_pal := {
			"k": INK,
			"H": Color("#1e293b"), "h": Color("#334155"),
			"s": Color("#d69e76"),
			"w": Color("#d69e76") if blink_m else Color("#ffffff"),
			"m": Color("#8c583a"),
			"W": Color("#f8fafc"),
			"T": Color("#2563eb"),
			"d": Color("#1e293b"),
		}
		_draw_sprite(gx + 54, floor_y - 19, ANALYST_MALE, m_pal)


func _draw_floor_actors(tier: int, win_x: int, w: int, floor_y: int, alert: bool) -> void:
	var plant_pal := {
		"k": INK,
		"G": Color("#86efac"), "g": Color("#22c55e"), "e": Color("#15803d"),
		"w": Color("#f8fafc"), "s": Color("#cbd5e1"),
	}
	# Optional Wall World Clocks (NYC / LDN / TKY) above left desk
	if _has_prop("world_clocks"):
		for ci in 3:
			var cx := 28 + ci * 13
			var cy := 21
			if cx + 9 < win_x - 4:
				_px(cx, cy, 8, 7, INK)
				_px(cx + 1, cy + 1, 6, 5, Color("#f8fafc"))
				_px(cx + 3, cy + 2, 1, 2, Color("#dc2626") if ci == 0 else Color("#1e293b"))
				_px(cx + 4, cy + 3, 2, 1, Color("#1e293b"))
	# Optional Research Strategy Whiteboard on left wall
	if _has_prop("research_board") and win_x > 84:
		var bx := 68
		var by := 20
		_px(bx, by, 18, 12, INK)
		_px(bx + 1, by + 1, 16, 10, Color("#f1f5f9"))
		_px(bx + 2, by + 8, 3, 2, Color("#22c55e"))
		_px(bx + 6, by + 6, 3, 4, Color("#22c55e"))
		_px(bx + 10, by + 4, 3, 6, Color("#38bdf8"))
		_px(bx + 14, by + 3, 2, 7, Color("#f59e0b"))

	# Left workstation (Player's desk — upgraded to Quad Rig if tier>=2 or bloomberg_rig owned)
	var left_desk_x := maxi(26, win_x - 74)
	_draw_workstation_left(left_desk_x, floor_y, tier >= 2 or _has_prop("bloomberg_rig"), alert)
	_draw_mindset_pip(left_desk_x + 25, floor_y - 28)

	# Rotating Visiting Rival Chibi (Gu Yan / Chen Xi / Lao Chen) in trading room!
	if win_x + 36 < w - 30:
		_draw_visiting_rival(win_x + 4, floor_y)
	# Interactive Orange Tabby Desk Cat ("橘宝 / Mochi") curled beside the window
	if win_x + 32 < w - 20:
		_draw_desk_cat(win_x + 19, floor_y)

	# Optional VIP Lounge Sofa near right floor
	if _has_prop("vip_lounge") and w > 340:
		var vx := w - 165
		var vy := floor_y - 11
		_px(vx, vy, 22, 11, INK)
		_px(vx + 1, vy + 1, 20, 5, Color("#047857"))
		_px(vx + 1, vy + 6, 20, 3, Color("#10b981"))
		_px(vx + 2, vy + 9, 2, 2, Color("#78350f"))
		_px(vx + 18, vy + 9, 2, 2, Color("#78350f"))

	# Quant Server Rack OR Potted plant separating left wall & window
	if _has_prop("server_rack") and win_x + 4 < w - 30:
		var rx := win_x - 15
		var ry := floor_y - 27
		_px(rx, ry, 13, 27, INK)
		_px(rx + 1, ry + 1, 11, 25, Color("#1e293b"))
		_px(rx + 2, ry + 2, 9, 23, Color("#0f172a"))
		for blade in 5:
			var by := ry + 3 + blade * 4
			_px(rx + 3, by, 7, 2, Color("#334155"))
			var led_on := ((_frame + blade * 3) % 4) != 0
			var led_c := Color("#4ade80") if (blade % 2 == 0) else Color("#38bdf8")
			if alert:
				led_c = Color("#ef4444")
			_px(rx + 3, by, 2, 1, led_c if led_on else Color("#fbbf24"))
	elif win_x + 4 < w - 30:
		_draw_sprite(win_x - 14, floor_y - 16, PLANT_SPRITE, plant_pal)

	# Center analyst desk in front of panoramic window (Lin Lan + Gu Yan / Hired Staff)
	var hired := _hired_staff_ids()
	var center_x := win_x + 26
	if center_x + 48 < w - 20:
		var show_second := (tier >= 2 or not hired.is_empty()) and (center_x + 92 < w - 24)
		_draw_center_analysts(center_x, floor_y, show_second, alert)
		# Golden Maneki-Neko (Lucky Cat) on center analyst desk
		if _has_prop("lucky_cat"):
			var cat_x := center_x + 15
			var cat_y := floor_y - 19
			var paw_up := (_frame % 6) < 3
			_px(cat_x, cat_y, 6, 7, INK)
			_px(cat_x + 1, cat_y + 1, 4, 5, Color("#fde047"))
			_px(cat_x + 1, cat_y + 4, 4, 1, Color("#ef4444"))
			_px(cat_x + 2, cat_y + 5, 2, 1, Color("#f59e0b"))
			if paw_up:
				_px(cat_x, cat_y - 1, 2, 2, Color("#fef08a"))

	# Right workstation on wide trading floors (Quant / Hired Fund Specialists)
	var right_reserve := 136 if w >= 420 else 18
	var third_x := center_x + 104
	if third_x + 58 < w - right_reserve:
		_draw_workstation_left(third_x, floor_y, tier >= 3 or hired.size() >= 2, alert)

	# Extra Hired Fund Specialists standing/working along panoramic window!
	var role_colors := {
		"research": Color("#38bdf8"),
		"quant": Color("#a855f7"),
		"risk": Color("#f59e0b"),
		"trader": Color("#22c55e"),
		"macro": Color("#ec4899"),
		"operations": Color("#94a3b8"),
		"compliance": Color("#14b8a6"),
	}
	var ready_skills: Array[String] = game.ready_staff_skills() if (game != null and game.started and game.has_method("ready_staff_skills")) else []
	var spec_x := third_x + 60
	var max_draw := mini(hired.size(), 5)
	var step_x := 18 if max_draw <= 3 else 15
	for s_idx in max_draw:
		var role_id := hired[s_idx]
		var draw_sx := spec_x + s_idx * step_x
		if draw_sx + 14 >= w - right_reserve - 16:
			break
		var coat_c: Color = role_colors.get(role_id, Color("#3b82f6"))
		var s_pal := {
			"k": INK,
			"H": Color("#1e293b") if (s_idx % 2 == 0) else Color("#78350f"),
			"h": Color("#475569") if (s_idx % 2 == 0) else Color("#9a582b"),
			"s": Color("#fcd5b8"),
			"w": Color("#ffffff"),
			"m": Color("#b45309"),
			"W": coat_c,
			"T": Color("#fef08a"),
			"d": Color("#0f172a"),
		}
		_draw_sprite(draw_sx, floor_y - 19, ANALYST_MALE, s_pal)
		if ready_skills.has(role_id):
			var bob := -1 if ((_frame / 3 + s_idx) % 2 == 0) else 0
			var bx := draw_sx + 1
			var by := floor_y - 29 + bob
			_px(bx, by, 9, 7, INK)
			_px(bx + 1, by + 1, 7, 5, Color("#fef9c3"))
			_px(bx + 4, by + 7, 2, 1, INK)
			_px(bx + 4, by + 6, 1, 1, Color("#fef9c3"))
			# Pulsing pixel "!" / skill indicator in role accent color
			var pulse_col := coat_c if ((_frame + s_idx) % 4 != 0) else Color("#d97706")
			_px(bx + 4, by + 2, 1, 2, pulse_col)
			_px(bx + 4, by + 5, 1, 1, pulse_col)
			_px(bx + 2, by + 3, 1, 1, Color("#fde047"))
			_px(bx + 6, by + 3, 1, 1, Color("#fde047"))

	# Random Floor Visitor Encounter Chibi (with bobbing golden "?" speech bubble)
	var guest := _active_floor_guest()
	if not guest.is_empty():
		var g_x := win_x + 102
		if g_x + 16 < w - right_reserve:
			_draw_floor_guest(g_x, floor_y, guest)

	# Charging Gold Bull Statue on Pedestal in front of panoramic skyline!
	if _has_prop("bull_statue"):
		var bull_x := w - right_reserve - 34
		if bull_x > center_x + 86:
			var by := floor_y - 14
			# Pedestal
			_px(bull_x, floor_y - 5, 16, 5, INK)
			_px(bull_x + 1, floor_y - 4, 14, 3, Color("#475569"))
			_px(bull_x + 2, floor_y - 4, 12, 1, Color("#94a3b8"))
			# Golden Bull Body & Horns
			_px(bull_x + 2, by + 2, 11, 6, INK)
			_px(bull_x + 3, by + 3, 9, 4, Color("#fbbf24"))
			_px(bull_x + 3, by + 3, 7, 1, Color("#fef08a"))
			_px(bull_x + 11, by + 1, 4, 4, INK)
			_px(bull_x + 12, by + 2, 2, 2, Color("#fbbf24"))
			_px(bull_x + 14, by, 2, 2, Color("#fef08a")) # Horn!
			_px(bull_x + 3, by + 7, 2, 2, Color("#d97706"))
			_px(bull_x + 10, by + 7, 2, 2, Color("#d97706"))

	# Far-right plant
	if w - right_reserve - 16 > center_x + 56:
		_draw_sprite(w - right_reserve - 14, floor_y - 16, PLANT_SPRITE, plant_pal)

	# Late-game Prestige Office Upgrades (WP-A sinks rendered visibly!)
	if _has_prop("private_vault") and win_x > 96:
		var vx := 90
		var vy := 20
		_px(vx, vy, 14, 12, INK)
		_px(vx + 1, vy + 1, 12, 10, Color("#475569"))
		_px(vx + 2, vy + 2, 10, 8, Color("#0f172a"))
		_px(vx + 3, vy + 6, 8, 3, Color("#fbbf24"))
		_px(vx + 4, vy + 4, 6, 2, Color("#fde047"))
		_px(vx + 6, vy + 3, 2, 1, Color("#fef9c3"))

	if _has_prop("macro_globe"):
		var gx := center_x + 84
		if gx + 12 < w - right_reserve - 18:
			var gy := floor_y - 18
			_px(gx + 3, floor_y - 4, 6, 4, INK)
			_px(gx + 4, floor_y - 3, 4, 2, Color("#d97706"))
			_px(gx + 1, gy, 10, 10, INK)
			_px(gx + 2, gy + 1, 8, 8, Color("#0284c7"))
			var shift := (_frame / 4) % 4
			_px(gx + 2 + shift, gy + 2, 3, 3, Color("#4ade80"))
			_px(gx + 6 - (shift % 3), gy + 5, 3, 2, Color("#22c55e"))
			_px(gx + 3, gy + 2, 2, 1, Color("#bae6fd"))

	if _has_prop("quant_cluster"):
		var qx := w - right_reserve - 54
		if qx > center_x + 98:
			var qy := floor_y - 29
			_px(qx, qy, 16, 29, INK)
			_px(qx + 1, qy + 1, 14, 27, Color("#0f172a"))
			_px(qx + 7, qy + 1, 2, 27, Color("#1e293b"))
			for row_i in 6:
				var ry2 := qy + 3 + row_i * 4
				var pulse := ((_frame + row_i) % 3) == 0
				_px(qx + 2, ry2, 4, 2, Color("#38bdf8") if pulse else Color("#0369a1"))
				_px(qx + 10, ry2, 4, 2, Color("#22d3ee") if not pulse else Color("#0ea5e9"))


func _draw_mood_atmosphere(win_x: int, win_total_w: int, floor_y: int, alert: bool) -> void:
	# Skyline Penthouse golden art-deco cornice & chandeliers
	if _has_prop("skyline_penthouse"):
		_px(win_x + 1, 14, win_total_w - 2, 2, Color("#f59e0b"))
		_px(win_x + 2, 14, win_total_w - 4, 1, Color("#fef08a"))
		var step := maxi(44, int(win_total_w / 4))
		var lx := win_x + 22
		while lx + 8 < win_x + win_total_w - 140:
			_px(lx + 2, 16, 2, 3, Color("#fbbf24"))
			_px(lx, 19, 6, 2, Color("#fef08a"))
			lx += step
	if game == null or not game.started:
		return
	var idx_chg: float = float(game.market_index_change()) if game.has_method("market_index_change") else 0.0
	var is_celebrate: bool = (int(game.get("celebrate_day")) == game.get_day() and game.get_day() > 0) or idx_chg >= 1.2
	var is_panic: bool = alert or idx_chg <= -1.5
	if is_panic:
		var blink_on := (_frame % 6) < 3
		var bx := win_x + 4
		_px(bx, 15, 6, 4, INK)
		_px(bx + 1, 16, 4, 2, Color("#ef4444") if blink_on else Color("#7f1d1d"))
		if blink_on:
			_px(win_x + 1, 15, win_total_w - 2, 1, Color(0.94, 0.27, 0.27, 0.45))
	elif is_celebrate and not game.office_new_trophy():
		var confetti_cols := [Color("#fde047"), Color("#4ade80"), Color("#38bdf8"), Color("#fb923c")]
		var span := maxi(24, win_total_w - 148)
		for ci in 10:
			var cx := win_x + 6 + ((ci * 37 + _frame * 2) % span)
			var cy := 16 + ((ci * 13 + _frame) % maxi(8, floor_y - 22))
			_px(cx, cy, 2, 1, confetti_cols[ci % confetti_cols.size()])


func _mentor_tip_info(alert: bool) -> Dictionary:
	if alert and _has_personal_call():
		return {"char": "su_he", "page": "portfolio", "tip": I18n.t("desk.intel.margin")}
	if _reaction_count > 0 and (not alert or _bear_pressure()):
		var reaction := _intel[int(_intel_elapsed / INTEL_SECONDS) % _reaction_count].duplicate()
		reaction["tip"] = I18n.t(reaction["tipKey"])
		return reaction
	if alert:
		return {"char": "su_he", "page": "fund", "tip": I18n.t("desk.intel.fundRisk")}
	if not _intel.is_empty():
		var index := int(_intel_elapsed / INTEL_SECONDS) % _intel.size()
		var item := _intel[index].duplicate()
		item["tip"] = "[%s] %s" % [item["prefix"], I18n.t(item["tipKey"])]
		return item
	if game != null and game.started and game.exchange != null:
		var daily_move: float = game.market_index_change()
		return {"char": "chen_xi", "page": "market",
			"tip": I18n.t("desk.intel.market", {"pct": SmaFormat.pct(daily_move)})}
	return {"char": "lin_lan", "tip": I18n.t("pixelOffice.tipDefault")}


func _load_portrait(char_id: String) -> Texture2D:
	if _portrait_cache.has(char_id):
		return _portrait_cache[char_id]
	var path := "res://assets/portraits/pixel/%s.png" % char_id
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		if tex != null:
			_portrait_cache[char_id] = tex
			return tex
	return null


func _show_expanded_tip() -> bool:
	return size.x >= 840.0 or _reaction_count > 0


func _mentor_avatar_rect() -> Rect2:
	return Rect2(size.x - 60.0, size.y - 64.0, 48.0, 48.0)


func _mentor_bubble_rect() -> Rect2:
	var avatar := _mentor_avatar_rect()
	var width := minf(250.0, size.x - 82.0)
	return Rect2(avatar.position.x - width - 8.0, avatar.position.y + 4.0, width, 40.0)


func _draw_text_and_mentor_overlay(tier: int, win_x: int, win_total_w: int, alert: bool) -> void:
	var font12 := SmaUiTheme.pixel_font_12()
	if font12 == null:
		return

	# 0. Top-left [★装修] label
	draw_string(font12, Vector2(float(4 * PX), float(12 * PX)), I18n.t("office.badgeShort"),
		HORIZONTAL_ALIGNMENT_CENTER, float(18 * PX), 12, Color("#090d16"))

	# 1. Hanging cloth banner title on left wall
	var title_str := I18n.t("pixelOffice.tier1")
	if tier == 2:
		title_str = I18n.t("pixelOffice.tier2")
	elif tier == 3:
		title_str = String(game.fund.get("name", I18n.t("fund.defaultName"))) \
			if (game != null and game.is_fund_active()) else I18n.t("pixelOffice.tier3")
	var banner_px_x := float(28 * PX)
	var banner_px_w := float(maxi(76, win_x - 38) * PX)
	draw_string(font12, Vector2(banner_px_x, float(14 * PX)), title_str,
		HORIZONTAL_ALIGNMENT_CENTER, banner_px_w, 12,
		Color("#1e293b") if not alert else Color("#991b1b"))

	# 2. Live colored scrolling LED stock ticker tape inside recessed dark LED bar
	var led_left := float((win_x + 3) * PX)
	var led_right := float((win_x + win_total_w - 3) * PX)
	_draw_ticker_tape(led_left, led_right, float(10 * PX), alert)

	# 3. Mentor Pixel Tip Bubble + Chibi Portrait Avatar in bottom-right corner (Reference B!)
	if _show_expanded_tip():
		var info := _mentor_tip_info(alert)
		var tip_text := _quip_text if _quip_text != "" and not alert and _intel.is_empty() else String(info["tip"])
		var tex := _load_portrait(String(info["char"]))
		var avatar := _mentor_avatar_rect()
		var avatar_size := avatar.size.x
		var avatar_x := avatar.position.x
		var avatar_y := avatar.position.y
		var bubble := _mentor_bubble_rect()
		var bubble_w := bubble.size.x
		var bubble_h := bubble.size.y
		var bubble_x := bubble.position.x
		var bubble_y := bubble.position.y
		var risk_tip: bool = alert or String(info.get("tipKey", "")).begins_with("pixelOffice.reaction.bear.")

		# Cream speech bubble with crisp 2px pixel outline
		var mentor_hovered := _hover_zone in ["mentor", "intel"]
		draw_rect(Rect2(bubble_x - 2, bubble_y - 2, bubble_w + 4, bubble_h + 4),
			SmaUiTheme.ACCENT if mentor_hovered else INK)
		draw_rect(Rect2(bubble_x, bubble_y, bubble_w, bubble_h),
			Color("#fee2e2") if risk_tip else Color("#fef3c7"))
		draw_rect(Rect2(bubble_x, bubble_y, bubble_w, 2), Color("#fffbeb"))
		draw_rect(Rect2(bubble_x, bubble_y + bubble_h - 2, bubble_w, 2), Color("#fcd34d"))
		# Speech pointer triangle toward mentor avatar
		draw_rect(Rect2(bubble_x + bubble_w, bubble_y + 16, 4, 6), INK)
		draw_rect(Rect2(bubble_x + bubble_w, bubble_y + 18, 2, 2),
			Color("#fee2e2") if risk_tip else Color("#fef3c7"))

		draw_multiline_string(font12,
			Vector2(bubble_x + 8, bubble_y + 15), tip_text,
			HORIZONTAL_ALIGNMENT_LEFT, bubble_w - 14.0, 12, 2, Color("#0f172a"))

		# Framed pixel mentor avatar
		draw_rect(Rect2(avatar_x - 2, avatar_y - 2, avatar_size + 4, avatar_size + 4), INK)
		draw_rect(Rect2(avatar_x, avatar_y, avatar_size, avatar_size), Color("#1e293b"))
		if tex != null:
			var src_w := float(tex.get_width())
			var src_h := minf(float(tex.get_height()), src_w)
			draw_texture_rect_region(tex,
				Rect2(avatar_x + 2, avatar_y + 2, avatar_size - 4, avatar_size - 4),
				Rect2(0, 0, src_w, src_h))
		draw_rect(Rect2(avatar_x, avatar_y, avatar_size, avatar_size),
			SmaUiTheme.ACCENT if mentor_hovered else SmaUiTheme.GOLD, false, 2.0)

	# Subtle pixel hover indicator ring on hovered interactive floor zones
	if _hover_zone in ["shop", "honors", "coffee", "visitor", "pet", "guest", "ticker"]:
		var h_info := _hit_test(get_local_mouse_position())
		if h_info.has("rect"):
			var r: Rect2 = h_info["rect"]
			draw_rect(r.grow(-1.0), Color(0.37, 0.92, 0.83, 0.65), false, 2.0)


func _draw_ticker_tape(left: float, right: float, baseline: float, alert: bool) -> void:
	if _tape_items.is_empty() or right <= left:
		return
	var font := SmaUiTheme.pixel_font_12()
	var cycle := maxf(right - left, _tape_items.size() * TICKER_STRIDE)
	var shift := fmod(_tape_scroll, cycle)
	for copy in 2:
		for index in _tape_items.size():
			var x := left + index * TICKER_STRIDE + copy * cycle - shift
			if x < left or x > right - 70.0:
				continue
			var item: Dictionary = _tape_items[index]
			var change := float(item["chg"])
			var text := "%s %s %s%s" % [String(item["sym"]),
				SmaFormat.num(float(item["price"]), 2), "▲" if change >= 0.0 else "▼",
				SmaFormat.pct_plain(absf(change), 1)]
			var color := SmaUiTheme.CRT_NEGATIVE if alert else SmaUiTheme.crt_value_color(change)
			draw_string(font, Vector2(roundf(x), baseline), text,
				HORIZONTAL_ALIGNMENT_LEFT, minf(132.0, right - x), 12, color)


func _current_visitor_id() -> String:
	var day := int(game.get_day()) if (game != null and game.started) else 0
	var roster := ["gu_yan", "chen_xi", "lao_chen"]
	return String(roster[day % roster.size()])


func _draw_visiting_rival(gx: int, floor_y: int) -> void:
	var rid := _current_visitor_id()
	var bob := -1 if ((_frame / 4) % 2 == 1) else 0
	var blink := (_frame == 11)
	if rid == "chen_xi":
		var pal := {
			"k": INK,
			"H": Color("#0f172a"), "h": Color("#1e3a8a"),
			"s": Color("#fde2cc"),
			"w": Color("#fde2cc") if blink else Color("#ffffff"),
			"m": Color("#d97777"),
			"B": Color("#38bdf8"), "b": Color("#7dd3fc"),
			"t": Color("#0284c7"),
			"C": Color("#1e293b"), "d": Color("#0f172a"),
		}
		_draw_sprite(gx, floor_y - 20 + bob, ANALYST_FEMALE, pal)
	else:
		var tie_c := Color("#ef4444") if rid == "gu_yan" else Color("#22c55e")
		var hair_c := Color("#3f2d21") if rid == "gu_yan" else Color("#94a3b8")
		var pal := {
			"k": INK,
			"H": hair_c, "h": hair_c.lightened(0.2),
			"s": Color("#f5cba7"),
			"w": Color("#f5cba7") if blink else Color("#ffffff"),
			"m": Color("#9a5b44"),
			"W": Color("#f8fafc"), "T": tie_c, "d": Color("#1e293b"),
		}
		_draw_sprite(gx, floor_y - 19 + bob, ANALYST_MALE, pal)
	# Floating golden "!" chat badge above visiting rival
	var bx := gx + 5
	var by := floor_y - 26 + bob
	_px(bx, by, 5, 5, INK)
	_px(bx + 1, by + 1, 3, 3, Color("#fbbf24"))
	_px(bx + 2, by + 1, 1, 2, INK)


func _visitor_quip(rid: String) -> String:
	if game != null and game.started:
		if rid == "gu_yan" and game.office_rival_reflecting():
			return "%s · %s" % [I18n.t("story.char.gu_yan.name"), I18n.t("pixelOffice.reaction.guQuip")]
		for entry in game.rival_leaderboard():
			if String(entry.get("id", "")) == rid:
				var qk := String(entry.get("quoteKey", ""))
				if qk != "" and I18n.has_key(qk):
					return "%s：%s" % [I18n.t("story.char.%s.name" % rid), I18n.t(qk)]
	return I18n.t("pixelOffice.visitorFallback.%s" % rid)


func _active_floor_guest() -> Dictionary:
	if game != null and game.started and game.has_method("active_floor_visitor"):
		return game.active_floor_visitor()
	return {}


func _draw_mindset_pip(px_x: int, px_y: int) -> void:
	if game == null or not game.started or not game.has_method("mindset_summary"):
		return
	var ms: Dictionary = game.mindset_summary()
	var st := String(ms.get("state", "calm"))
	if st == "calm":
		return
	var bob := -1 if ((_frame / 3) % 2 == 0) else 0
	var py := px_y + bob
	var col := Color("#5eead4") if st == "focused" else (
		Color("#fbbf24") if st == "euphoric" else Color("#f87171"))
	_px(px_x, py, 7, 6, INK)
	_px(px_x + 1, py + 1, 5, 4, Color("#0f172a"))
	if st == "focused":
		_px(px_x + 3, py + 1, 1, 4, col)
		_px(px_x + 2, py + 2, 3, 2, col)
	elif st == "euphoric":
		_px(px_x + 3, py + 1, 1, 4, col)
		_px(px_x + 1, py + 2, 5, 1, Color("#fef08a"))
		_px(px_x + 2, py + 3, 3, 1, col)
	else:
		# Pulsing tilted alert bolt
		var bolt_c := col if (_frame % 4) < 2 else Color("#fef08a")
		_px(px_x + 3, py + 1, 2, 1, bolt_c)
		_px(px_x + 2, py + 2, 3, 1, bolt_c)
		_px(px_x + 3, py + 3, 1, 2, bolt_c)


func _draw_desk_cat(cx: int, floor_y: int) -> void:
	# Cozy burgundy cushion
	_px(cx, floor_y - 3, 10, 3, INK)
	_px(cx + 1, floor_y - 2, 8, 1, Color("#9f1239"))
	# Tabby body + stripes
	_px(cx + 1, floor_y - 8, 7, 5, INK)
	_px(cx + 2, floor_y - 7, 5, 3, Color("#f59e0b"))
	_px(cx + 3, floor_y - 7, 1, 2, Color("#b45309"))
	_px(cx + 5, floor_y - 7, 1, 2, Color("#b45309"))
	# Ears
	_px(cx + 2, floor_y - 9, 1, 1, Color("#f59e0b"))
	_px(cx + 5, floor_y - 9, 1, 1, Color("#f59e0b"))
	# Eyes (blink cozy)
	var eye_c := Color("#0f172a") if (_frame % 10) != 0 else Color("#b45309")
	_px(cx + 2, floor_y - 6, 1, 1, eye_c)
	_px(cx + 4, floor_y - 6, 1, 1, eye_c)
	# Animated wagging tail
	var tail_up := (_frame / 4) % 2 == 0
	_px(cx + 8, floor_y - (7 if tail_up else 5), 1, 3, Color("#fbbf24"))
	# Tiny pink heart when ecstatic or ready for daily pet
	if game != null and game.started and game.has_method("desk_pet_summary"):
		var pv: Dictionary = game.desk_pet_summary()
		if int(pv.get("mood", 0)) >= 80 or bool(pv.get("canPet", false)):
			var hb := -1 if ((_frame / 4) % 2 == 1) else 0
			var hc := Color("#f472b6") if int(pv.get("mood", 0)) >= 80 else Color("#fde047")
			_px(cx + 3, floor_y - 13 + hb, 1, 1, hc)
			_px(cx + 5, floor_y - 13 + hb, 1, 1, hc)
			_px(cx + 3, floor_y - 12 + hb, 3, 1, hc)
			_px(cx + 4, floor_y - 11 + hb, 1, 1, hc)


func _draw_floor_guest(gx: int, floor_y: int, guest: Dictionary) -> void:
	var bob := -1 if ((_frame / 3) % 2 == 1) else 0
	var coat := Color(String(guest.get("colorHex", "#38bdf8")))
	var hair := Color(String(guest.get("hairHex", "#1e293b")))
	var is_fem := bool(guest.get("female", false))
	if is_fem:
		var pal := {
			"k": INK, "H": hair, "h": hair.lightened(0.24),
			"s": Color("#fde2cc"), "w": Color("#ffffff"), "m": Color("#d97777"),
			"B": coat, "b": coat.lightened(0.28), "t": Color("#fef08a"),
			"C": Color("#1e293b"), "d": Color("#0f172a"),
		}
		_draw_sprite(gx, floor_y - 20 + bob, ANALYST_FEMALE, pal)
	else:
		var pal := {
			"k": INK, "H": hair, "h": hair.lightened(0.22),
			"s": Color("#fcd5b8"), "w": Color("#ffffff"), "m": Color("#9a5b44"),
			"W": coat, "T": Color("#fef08a"), "d": Color("#0f172a"),
		}
		_draw_sprite(gx, floor_y - 19 + bob, ANALYST_MALE, pal)
	# Floating golden "?" pixel encounter bubble
	var bx := gx + 2
	var by := floor_y - 30 + bob
	_px(bx, by, 9, 8, INK)
	_px(bx + 1, by + 1, 7, 6, Color("#fef3c7"))
	_px(bx + 4, by + 8, 2, 1, INK)
	_px(bx + 4, by + 7, 1, 1, Color("#fef3c7"))
	var qcol := coat if (_frame % 4) != 0 else Color("#d97706")
	_px(bx + 3, by + 2, 3, 1, qcol)
	_px(bx + 5, by + 3, 1, 1, qcol)
	_px(bx + 4, by + 4, 1, 1, qcol)
	_px(bx + 4, by + 6, 1, 1, qcol)


func _on_fill(_fill:Dictionary) -> void:
	_reaction_until = Time.get_ticks_msec()+5500
	queue_redraw()


func _storm() -> bool:
	return game != null and game.started and (_bear_pressure() or game.market_index_change() <= -2.0 or
		(game.career.quests.currentChapter==4 and not SmaBlackFriday.is_complete(game.black_friday)))


func _sunshine() -> bool:
	if game == null or not game.started:
		return false
	if game.office_new_trophy():
		return true
	var account:Dictionary = game.exchange.state.account
	var eq:float = game.get_equity()
	if eq <= float(account.get("initialCash",0)):
		return false
	var hist:Array = account.get("equityHistory",[])
	if hist.is_empty() or eq < float(hist.back().equity)*1.02:
		return false
	return hist.all(func(pt): return eq>float(pt.equity))


func _draw_weather(x:int,w:int,floor_y:int) -> void:
	var rain := _storm()
	if not rain and not _sunshine():
		return
	var t:int = 0 if _reduced_motion() else _frame
	var h := maxi(5,floor_y-22)
	if rain:
		_px(x+2,14,3,2,Color("#f87171"))
		if t%83==12 and not _reduced_motion():
			_px(x+2,16,w-4,h,Color(0.85,0.91,1,0.22))
	for i in int(w/3):
		var dx := x+3+posmod(i*59-t,w-7)
		var dy := 17+posmod(i*37+t*(3 if rain else -1),h)
		if rain:
			_px(dx,dy,1,2,Color(0.75,0.87,1,0.6))
			_px(dx-1,dy+2,1,2,Color(0.75,0.87,1,0.4))
		else:
			_px(dx,dy,1,1,Color("#fff2a0"))


func _draw_rewards(x:int,floor_y:int) -> void:
	_bubble_rect = Rect2()
	if game == null or not game.started:
		return
	var cups:int = SmaEndgame.total_fund_trophies(game.fund)+game.legacy.unlockedEndings.size()
	for i in mini(7,cups):
		var cx := 27+9*i
		var gold := Color("#ffd35c") if i%3!=1 else Color("#daeaff")
		_px(cx-1,34,9,9,INK)
		_px(cx,35,7,2,gold)
		_px(cx+1,36,5,2,gold)
		_px(cx+1,35,2,1,Color.WHITE)
		_px(cx+3,38,1,2,gold)
		_px(cx+1,40,5,1,gold)
		_px(cx-1,42,9,1,Color("#986443"))
	_bubble_id = ""
	for id in game.career.quests.sideQuests:
		var cid:String = id.trim_prefix("sq_")
		if game.career.quests.sideQuests[id].status=="completed" and not SmaDeskBonds.is_story_completed(game.career.bonds,cid):
			_bubble_id = cid
			break
	if _bubble_id=="" and Time.get_ticks_msec()>_reaction_until:
		return
	var bx := x+32
	var by := maxi(15,floor_y-36) + (0 if _reduced_motion() else int(_frame%8<4))
	_bubble_rect = Rect2(bx*PX,by*PX,11*PX,12*PX)
	_px(bx,by,11,10,INK)
	_px(bx+1,by+1,9,8,Color("#ffda69"))
	_px(bx+4,by+10,3,2,INK)
	_px(bx+5,by+2,1,4,INK)
	_px(bx+5,by+7,1,1,INK)
	if _bubble_id=="":
		_px(bx+6,by+2,2,2,INK)
		_px(bx+3,by+6,3,2,INK)
