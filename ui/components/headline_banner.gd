## Retro 16-bit Pixel Financial Broadsheet Headline Overlay ("远望财经号外").
## Strictly non-blocking: never pauses the clock or steals modal focus, slides
## smoothly at the top-center for major market shocks, rival blow-ups, mandate
## outcomes, theme wave rotations, and monthly career ratings.
class_name SmaHeadlineBanner
extends PanelContainer

signal navigate_requested(screen_id: String)

const AUTO_HIDE_SECONDS := 9.0

var _kicker: Label
var _stamp: Label
var _title: Label
var _body: Label
var _badge: Label
var _action_btn: Button
var _target_screen := ""
var _fit_width := 560.0
var _timer: Timer
var _tween: Tween


func _init() -> void:
	name = "HeadlineBanner"
	visible = false
	z_index = 85
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN


func _ready() -> void:
	var outer := SmaKit.vbox(5)
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	add_child(outer)

	var top := SmaKit.hbox(8)
	_kicker = SmaKit.label("", 10, Color("#f59e0b"))
	_kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_kicker)
	_stamp = SmaKit.label("", 10, Color("#fef08a"))
	top.add_child(_stamp)
	var close_btn := SmaKit.button("×", dismiss)
	close_btn.name = "HeadlineCloseBtn"
	close_btn.custom_minimum_size = Vector2(26, 22)
	top.add_child(close_btn)
	outer.add_child(top)

	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 2
	rule.color = Color("#b45309")
	rule.name = "HeadlineRule"
	outer.add_child(rule)

	_title = SmaKit.label("", 17, Color("#1c1208"))
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(_title)

	_body = SmaKit.label("", 12, Color("#3f2e1d"))
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(_body)

	var foot := SmaKit.hbox(8)
	_badge = SmaKit.label("", 11, Color("#0f172a"))
	_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_badge)
	_action_btn = SmaKit.button("", func():
		var dst := _target_screen
		dismiss()
		if dst != "":
			navigate_requested.emit(dst), true)
	_action_btn.name = "HeadlineActionBtn"
	foot.add_child(_action_btn)
	outer.add_child(foot)

	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(dismiss)
	add_child(_timer)


func show_headline(payload: Dictionary, viewport_width: float = 1440.0) -> void:
	if payload.is_empty():
		return
	var tone := String(payload.get("tone", "milestone"))
	var palette := _palette_for(tone)
	var style := StyleBoxFlat.new()
	style.anti_aliasing = false
	style.bg_color = palette["bg"]
	style.border_color = palette["border"]
	style.set_border_width_all(3)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	style.shadow_size = 0
	style.shadow_offset = Vector2(4, 4)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	add_theme_stylebox_override("panel", style)

	var rule := find_child("HeadlineRule", true, false) as ColorRect
	if rule != null:
		rule.color = palette["accent"]

	var params: Dictionary = payload.get("params", {})
	var kicker_key := String(payload.get("kickerKey", "headline.kicker.extra"))
	var title_key := String(payload.get("titleKey", ""))
	var body_key := String(payload.get("bodyKey", ""))
	var day_num := int(payload.get("day", 0)) + 1
	var date_str := String(payload.get("date", ""))

	_kicker.text = "▪ %s · %s" % [I18n.t("headline.masthead"), I18n.t(kicker_key)]
	_kicker.add_theme_color_override("font_color", palette["accent"])
	var custom_stamp := String(payload.get("stamp", ""))
	_stamp.text = custom_stamp if custom_stamp != "" else ("%s · %s" % [
		I18n.t("header.dayCount", {"day": "%02d" % day_num}), date_str,
	])
	_stamp.add_theme_color_override("font_color", palette["muted"])
	_title.text = I18n.t(title_key, params) if title_key != "" else String(payload.get("title", ""))
	_title.add_theme_color_override("font_color", palette["ink"])
	_body.text = I18n.t(body_key, params) if body_key != "" else String(payload.get("body", ""))
	_body.add_theme_color_override("font_color", palette["muted"])
	var badge_txt := String(payload.get("badge", ""))
	_badge.text = ("★ " + badge_txt) if badge_txt != "" else ""
	_badge.add_theme_color_override("font_color", palette["accent"])
	_target_screen = String(payload.get("target", ""))
	_action_btn.visible = _target_screen != ""
	_action_btn.text = I18n.t("headline.view")

	var target_w := clampf(viewport_width - 36.0, 290.0, 560.0)
	var inner_w := maxf(220.0, target_w - 36.0)
	_title.custom_minimum_size.x = inner_w
	_body.custom_minimum_size.x = inner_w
	_title.size.x = inner_w
	_body.size.x = inner_w
	_apply_geometry(target_w)

	if _tween != null:
		_tween.kill()
	visible = true
	modulate.a = 1.0
	_fit_width = target_w
	_fit_height(target_w)
	_fit_height.call_deferred(target_w)
	if get_tree() != null and not get_tree().process_frame.is_connected(_on_fit_frame):
		get_tree().process_frame.connect(_on_fit_frame, CONNECT_ONE_SHOT)
	if not bool(Game.settings.get("reducedMotion", false)) and DisplayServer.get_name() != "headless":
		modulate.a = 0.0
		_tween = create_tween()
		_tween.tween_property(self, "modulate:a", 1.0, 0.22)
	_timer.start(AUTO_HIDE_SECONDS)


func _apply_geometry(target_w: float) -> void:
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.0
	anchor_bottom = 0.0
	custom_minimum_size = Vector2(target_w, 0.0)
	offset_left = -target_w * 0.5
	offset_right = target_w * 0.5
	offset_top = 72.0
	offset_bottom = 72.0


func _on_fit_frame() -> void:
	_fit_height(_fit_width)


func _fit_height(target_w: float) -> void:
	if not visible:
		return
	var inner_w := maxf(220.0, target_w - 36.0)
	_title.size.x = inner_w
	_body.size.x = inner_w
	reset_size()
	var h := get_combined_minimum_size().y
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = -target_w * 0.5
	offset_right = target_w * 0.5
	offset_top = 72.0
	offset_bottom = 72.0 + h
	size = Vector2(target_w, h)


func dismiss() -> void:
	if _timer != null:
		_timer.stop()
	if _tween != null:
		_tween.kill()
	visible = false


static func _palette_for(tone: String) -> Dictionary:
	match tone:
		"crisis":
			return {
				"bg": Color("#2a0e14"), "border": Color("#ef4444"),
				"accent": Color("#fca5a5"), "ink": Color("#fef2f2"), "muted": Color("#fecaca"),
			}
		"bull":
			return {
				"bg": Color("#0b241c"), "border": Color("#22c55e"),
				"accent": Color("#86efac"), "ink": Color("#f0fdf4"), "muted": Color("#bbf7d0"),
			}
		"wave":
			return {
				"bg": Color("#0c1d2e"), "border": Color("#38bdf8"),
				"accent": Color("#7dd3fc"), "ink": Color("#f0f9ff"), "muted": Color("#bae6fd"),
			}
		_:
			return {
				"bg": Color("#f6e7c8"), "border": Color("#d97706"),
				"accent": Color("#92400e"), "ink": Color("#1c1208"), "muted": Color("#4a3723"),
			}
