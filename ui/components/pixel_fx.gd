## Arcade floating pixel popups & coin/star particle bursts for trade fills,
## XP gains, achievements, and interactive trading-floor props.
class_name SmaPixelFx
extends Control

const INK := Color("#04070e")

var _popups: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _risk_pulse := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 35


func _is_reduced() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return false
	var g := tree.root.get_node_or_null("Game")
	if g != null:
		return bool(g.settings.get("reducedMotion", false))
	return false


func spawn_peak_fill(kind: String, realized: float) -> bool:
	if DisplayServer.get_name() == "headless" or _is_reduced():
		return false
	var profit := kind == "profit"
	var color := Color("#ffd45f") if profit else Color("#5eead4")
	# Keep the review and the primary order action clear while the reward rises.
	var anchor := Vector2(size.x * 0.5, size.y * (0.43 if size.x < 640.0 else 0.69))
	var text := I18n.t("postmortem.peak." + kind, {"pnl": SmaFormat.signed_money(realized)})
	_add_popup(anchor, text, color, SmaPixelArt.icon("equity" if profit else "stop_shield"), 1.9, 19 if profit else 15)
	spawn_burst(anchor, color, 24 if profit else 12, true)
	return true


func spawn_risk_pulse() -> void:
	if DisplayServer.get_name() == "headless" or _is_reduced() or _risk_pulse > 0.0:
		return
	_risk_pulse = 0.6
	queue_redraw()


func spawn_trade_fill(trade: Dictionary) -> void:
	if not SmaUiTheme.is_pixel() or DisplayServer.get_name() == "headless" or _is_reduced():
		return
	var ticker := String(trade.get("ticker", ""))
	var qty := float(trade.get("qty", 0.0))
	var price := float(trade.get("price", 0.0))
	var realized := float(trade.get("realized", 0.0))
	var action := String(trade.get("action", ""))
	var is_buy := action in ["openLong", "closeShort"] or String(trade.get("side", "")) in ["buy", "cover"]
	var arrow := "▲" if is_buy else "▼"
	var text := "%s %s ×%s @ %s" % [arrow, ticker, SmaFormat.quantity(qty), SmaFormat.money(price)]
	if trade.has("book"):
		text = "["+I18n.t("desk22."+trade.book)+"] "+text
	var col := SmaUiTheme.POSITIVE if is_buy else SmaUiTheme.ACCENT
	if absf(realized) >= 0.01:
		text += "  (%s)" % SmaFormat.signed_money(realized)
		col = SmaUiTheme.POSITIVE if realized >= 0.0 else SmaUiTheme.NEGATIVE
	var anchor := Vector2(maxf(340.0, size.x * 0.44), maxf(280.0, size.y * 0.58))
	_add_popup(anchor, text, col, SmaPixelArt.icon("equity" if realized > 0.0 else "trade"))
	spawn_burst(anchor, SmaUiTheme.GOLD if realized > 0.0 else col, 10)


func spawn_xp_gain(delta_xp: int) -> void:
	if delta_xp <= 0 or not SmaUiTheme.is_pixel() or DisplayServer.get_name() == "headless" or _is_reduced():
		return
	var anchor := Vector2(maxf(340.0, size.x * 0.44), maxf(240.0, size.y * 0.48))
	_add_popup(anchor, "★ +%d XP" % delta_xp, SmaUiTheme.GOLD, SmaPixelArt.icon("watchlist"))
	spawn_burst(anchor, SmaUiTheme.GOLD, 8)


static func slam(stamp: Control, grade: String, play_sound := true) -> void:
	if DisplayServer.get_name()=="headless" or Game.settings.get("reducedMotion",false): return
	# Wait until the container has measured the seal and positioned the scroll.
	await stamp.get_tree().process_frame
	if not is_instance_valid(stamp) or not stamp.is_visible_in_tree(): return
	stamp.pivot_offset = stamp.size/2
	stamp.scale = Vector2.ONE*1.45
	var tween := stamp.create_tween()
	tween.tween_property(stamp,"scale",Vector2.ONE,0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if play_sound:
		Game.sound_requested.emit({"S":"stamp_s","A":"stamp_a"}.get(grade,"stamp_warn"))
	var main := stamp.get_tree().get_first_node_in_group("main")
	if grade in ["S","A"] and main and main._pixel_fx:
		main._pixel_fx.spawn_burst(stamp.get_global_rect().get_center()-main._pixel_fx.global_position,SmaUiTheme.GOLD,16,true)


func spawn_streak(streak: int, realized: float) -> void:
	if _is_reduced() or DisplayServer.get_name() == "headless": return
	var ink := SmaUiTheme.GOLD if streak else SmaUiTheme.ACCENT
	var line := I18n.t("streak.win",{"n":streak}) if streak else I18n.t("streak.stop")
	var center := Vector2(size.x*0.5, size.y*0.39)
	_add_popup(center,line+"  "+SmaFormat.signed_money(realized),ink,null,1.9,15)
	if streak: spawn_burst(center,ink,mini(24,streak*4))


func spawn_honor(title_text: String) -> void:
	if not SmaUiTheme.is_pixel() or DisplayServer.get_name() == "headless" or _is_reduced():
		return
	var anchor := Vector2(size.x * 0.50, maxf(240.0, size.y - 132.0))
	_add_popup(anchor, "★ " + title_text, SmaUiTheme.GOLD, SmaPixelArt.icon("challenges"), 2.1)
	spawn_burst(anchor, SmaUiTheme.GOLD, 14)


func spawn_burst(origin: Vector2, color: Color, count: int = 8, peak: bool = false) -> void:
	if (not peak and not SmaUiTheme.is_pixel()) or DisplayServer.get_name() == "headless" or _is_reduced():
		return
	for i in count:
		var angle := (TAU * float(i) / float(maxi(1, count))) - PI * 0.5 + float((i * 7) % 5 - 2) * 0.12
		var spd := 68.0 + float((i * 29) % 64)
		_sparks.append({
			"pos": origin,
			"vel": Vector2(cos(angle) * spd, sin(angle) * spd - 36.0),
			"life": 0.0,
			"max_life": 0.55 + float(i % 3) * 0.12,
			"color": color if (i % 2 == 0) else color.lightened(0.35),
			"px": (8 if i % 5 == 0 else 5) if peak else (4 if i % 3 != 0 else 6),
			"star": peak and i % 4 == 0,
		})
	queue_redraw()


func _add_popup(origin: Vector2, text: String, color: Color, icon_tex: Texture2D = null,
		duration: float = 1.55, font_size: int = 12) -> void:
	var offset_y := 0.0 if font_size > 12 else float(_popups.size() * 28)
	_popups.append({
		"pos": origin + Vector2(0.0, offset_y),
		"vel_y": -34.0,
		"life": 0.0,
		"max_life": duration,
		"text": text,
		"color": color,
		"icon": icon_tex, "fontSize": font_size,
	})
	if _popups.size() > 5:
		_popups.pop_front()
	queue_redraw()


func _process(delta: float) -> void:
	if _popups.is_empty() and _sparks.is_empty() and _risk_pulse <= 0.0:
		return
	if _is_reduced():
		_popups.clear()
		_sparks.clear()
		_risk_pulse = 0.0
		queue_redraw()
		return
	_risk_pulse = maxf(0.0, _risk_pulse - delta)
	var i := _popups.size() - 1
	while i >= 0:
		var p: Dictionary = _popups[i]
		p["life"] = float(p["life"]) + delta
		if float(p["life"]) >= float(p["max_life"]):
			_popups.remove_at(i)
		else:
			var pos: Vector2 = p["pos"]
			pos.y += float(p["vel_y"]) * delta
			p["vel_y"] = lerpf(float(p["vel_y"]), -10.0, clampf(delta * 3.0, 0.0, 1.0))
			p["pos"] = pos
		i -= 1

	var j := _sparks.size() - 1
	while j >= 0:
		var s: Dictionary = _sparks[j]
		s["life"] = float(s["life"]) + delta
		if float(s["life"]) >= float(s["max_life"]):
			_sparks.remove_at(j)
		else:
			var spos: Vector2 = s["pos"]
			var svel: Vector2 = s["vel"]
			svel.y += 220.0 * delta
			spos += svel * delta
			s["pos"] = spos
			s["vel"] = svel
		j -= 1
	queue_redraw()


func _draw() -> void:
	if _risk_pulse > 0.0 and not _is_reduced():
		var alpha := 0.55 * sin(PI * _risk_pulse / 0.6)
		var edge := Color(0.67, 0.09, 0.14, alpha)
		draw_rect(Rect2(3.0, 3.0, maxf(0.0, size.x - 6.0), maxf(0.0, size.y - 6.0)), edge, false, 6.0)
	for s in _sparks:
		var ratio := clampf(1.0 - float(s["life"]) / float(s["max_life"]), 0.0, 1.0)
		var c: Color = s["color"]
		c.a = ratio
		var px_sz := float(s["px"])
		var sp: Vector2 = s["pos"]
		if s.get("star", false):
			draw_rect(Rect2(sp.x - px_sz, sp.y - 1.0, px_sz * 2.0, 2.0), c)
			draw_rect(Rect2(sp.x - 1.0, sp.y - px_sz, 2.0, px_sz * 2.0), c)
		else:
			draw_rect(Rect2(roundf(sp.x / 2.0) * 2.0, roundf(sp.y / 2.0) * 2.0, px_sz, px_sz), c)

	var font := SmaUiTheme.pixel_font_12()
	if font == null:
		return
	for p in _popups:
		var life_t := float(p["life"]) / float(p["max_life"])
		var alpha := 1.0 if life_t < 0.72 else clampf((1.0 - life_t) / 0.28, 0.0, 1.0)
		var text := String(p["text"])
		var col: Color = p["color"]
		var icon_tex: Texture2D = p["icon"]
		var font_size := int(p["fontSize"])
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var icon_pad := 22.0 if icon_tex != null else 0.0
		var bw := minf(size.x - 16.0, roundf((tw + icon_pad + 20.0) / 2.0) * 2.0)
		var bh := float(font_size + 14)
		var pos: Vector2 = p["pos"]
		var bx := clampf(roundf((pos.x - bw * 0.5) / 2.0) * 2.0, 8.0, maxf(8.0, size.x - bw - 8.0))
		var by := roundf(pos.y / 2.0) * 2.0

		var bg := Color(0.04, 0.08, 0.15, 0.95 * alpha)
		var rim := Color(col.r, col.g, col.b, alpha)
		var ink_a := Color(INK.r, INK.g, INK.b, alpha)
		draw_rect(Rect2(bx - 2.0, by - 2.0, bw + 4.0, bh + 4.0), ink_a)
		draw_rect(Rect2(bx, by, bw, bh), bg)
		draw_rect(Rect2(bx, by, bw, 2.0), rim)
		draw_rect(Rect2(bx, by + bh - 2.0, bw, 2.0), rim.darkened(0.35))
		var tx := bx + 10.0
		if icon_tex != null:
			draw_texture_rect(icon_tex, Rect2(tx, by + 5.0, 16.0, 16.0), false, Color(1, 1, 1, alpha))
			tx += 20.0
		draw_string(font, Vector2(tx, by + font_size + 6.0), text, HORIZONTAL_ALIGNMENT_LEFT,
			maxf(0.0, bw - (tx - bx) - 8.0), font_size,
			Color(col.r, col.g, col.b, alpha))
