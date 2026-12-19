## Interactive 16-bit Pixel Diploma & Trader Battle Card modal + PNG exporter.
## Displays a gold-rimmed pixel certificate with Lin Lan's PC-98 portrait, wax
## seal, key metrics, and Bayer-dithered CRT equity curve, and exports a crisp
## standalone PNG to user://saves/ or the user's Desktop.
class_name SmaReportPoster
extends Control

signal closed

var game: Node
var report_data: Dictionary = {}
var daily_data: Dictionary = {}
var _poster_card: PanelContainer
var _status_label: Label
var _saved_user_path := ""
var _history_data := {}
var _compact_preview := false


class SmaPixelWaxSeal extends Control:
	var gold_edition := false

	func _init() -> void:
		custom_minimum_size = Vector2(136, 38)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var ink := Color("#090d16")
		var red_hi := Color("#f87171")
		var red_body := Color("#b91c1c")
		var red_sh := Color("#7f1d1d")
		var gold := Color("#fef08a")
		if gold_edition:
			red_hi = Color("#fde68a")
			red_body = Color("#b45309")
			red_sh = Color("#78350f")
		# Ribbon tails
		draw_rect(Rect2(12, 10, 22, 18), ink)
		draw_rect(Rect2(14, 12, 18, 14), Color("#1d4ed8"))
		draw_rect(Rect2(size.x - 34, 10, 22, 18), ink)
		draw_rect(Rect2(size.x - 32, 12, 18, 14), Color("#1d4ed8"))
		# Central notched wax seal
		var sx := roundf(size.x * 0.5 - 42.0)
		draw_rect(Rect2(sx + 2, 2, 80, 34), ink)
		draw_rect(Rect2(sx, 4, 84, 30), ink)
		draw_rect(Rect2(sx + 2, 4, 80, 28), red_body)
		draw_rect(Rect2(sx + 4, 4, 76, 2), red_hi)
		draw_rect(Rect2(sx + 4, 30, 76, 2), red_sh)
		draw_rect(Rect2(sx + 6, 8, 72, 20), gold, false, 2.0)
		var font := SmaUiTheme.pixel_font_10()
		if font != null:
			var caption := "GOLD SEAL" if gold_edition else "FARVIEW"
			draw_string(font, Vector2(sx + 8, 22), caption,
				HORIZONTAL_ALIGNMENT_CENTER, 68, 10, gold)


func setup(game_ref: Node, custom_daily: Dictionary = {}, custom_history: Dictionary = {}) -> void:
	game = game_ref
	daily_data = custom_daily
	_history_data = custom_history
	report_data = custom_history if not custom_history.is_empty() else (game.graduation_report() if game != null else {})
	_build()
	_auto_export_initial.call_deferred()


static func write_headless_png(report: Dictionary, target_path: String) -> bool:
	var w := 920
	var h := 540
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color("#091224"))
	img.fill_rect(Rect2i(0, 0, w, 6), Color("#fbbf24"))
	img.fill_rect(Rect2i(0, h - 6, w, 6), Color("#b45309"))
	img.fill_rect(Rect2i(0, 0, 6, h), Color("#fbbf24"))
	img.fill_rect(Rect2i(w - 6, 0, 6, h), Color("#b45309"))
	img.fill_rect(Rect2i(24, 96, w - 48, h - 136), Color("#060d18"))
	if report.get("goldSeal", false):
		img.fill_rect(Rect2i(w - 112, 28, 72, 46), Color("#b45309"))
		img.fill_rect(Rect2i(w - 107, 33, 62, 36), Color("#fbbf24"))
		img.fill_rect(Rect2i(w - 100, 40, 48, 22), Color("#fde68a"))
	var ret := float(report.get("netReturnPct", 0.0))
	var bar_col := SmaUiTheme.crt_value_color(ret)
	if report.has("benchmarkCurve"):
		_draw_history_export(img, report["benchmarkCurve"], bar_col, report.get("dcaCurve", {}),
			float(report.get("dcaAlphaPct", 0.0)))
	else:
		for i in 24:
			var bh := 40 + ((i * 19 + int(absf(ret) * 10.0)) % 180)
			img.fill_rect(Rect2i(52 + i * 34, h - 64 - bh, 22, bh), bar_col)
	var abs_dir := ProjectSettings.globalize_path(target_path.get_base_dir())
	DirAccess.make_dir_recursive_absolute(abs_dir)
	return img.save_png(ProjectSettings.globalize_path(target_path)) == OK


static func _draw_history_export(img: Image, data: Dictionary, line_color: Color,
		dca: Dictionary, dca_alpha: float) -> void:
	var bounds := Rect2(56, 124, img.get_width() - 112, img.get_height() - 214)
	var portfolio: Array = data.get("portfolio", [])
	var reference: Array = data.get("reference", [])
	var dca_values: Array = dca.get("dcaPct", [])
	var low := 0.0
	var high := 0.0
	for value in portfolio + reference + dca_values:
		low = minf(low, float(value))
		high = maxf(high, float(value))
	var pad := maxf(0.5, (high - low) * 0.10)
	low -= pad
	high += pad
	var zero_y := int(round(lerpf(bounds.end.y, bounds.position.y, -low / (high - low))))
	img.fill_rect(Rect2i(int(bounds.position.x), zero_y, int(bounds.size.x), 2), Color("#345480"))
	for spec in [[portfolio, line_color], [reference, Color("#fbbf24")], [dca_values, Color("#f0a1df")]]:
		var series: Array = spec[0]
		for index in range(1, series.size()):
			var before := Vector2(bounds.position.x + bounds.size.x * (index - 1.0) / (series.size() - 1),
				lerpf(bounds.end.y, bounds.position.y, (float(series[index - 1]) - low) / (high - low)))
			var after := Vector2(bounds.position.x + bounds.size.x * index / (series.size() - 1),
				lerpf(bounds.end.y, bounds.position.y, (float(series[index]) - low) / (high - low)))
			var length := maxi(1, ceili(before.distance_to(after)))
			for step in range(length + 1):
				var pixel := Vector2i(before.lerp(after, float(step) / length).round())
				img.fill_rect(Rect2i(pixel, Vector2i(2, 2)), spec[1])

	if not dca_values.is_empty():
		_draw_dca_caption(img, "vs DCA %+.2f%%" % dca_alpha)


## Small fixed glyph set for the headless chart footer, which has no canvas renderer.
static func _draw_dca_caption(img: Image, caption: String) -> void:
	var glyphs := {
		"v": [0, 0, 5, 5, 2], "s": [0, 0, 3, 2, 6], "D": [6, 5, 5, 5, 6],
		"C": [7, 4, 4, 4, 7], "A": [2, 5, 7, 5, 5], "+": [0, 2, 7, 2, 0],
		"-": [0, 0, 7, 0, 0], ".": [0, 0, 0, 0, 2], "%": [5, 1, 2, 4, 5],
		"0": [7, 5, 5, 5, 7], "1": [2, 6, 2, 2, 7], "2": [7, 1, 7, 4, 7],
		"3": [7, 1, 7, 1, 7], "4": [5, 5, 7, 1, 1], "5": [7, 4, 7, 1, 7],
		"6": [7, 4, 7, 5, 7], "7": [7, 1, 1, 1, 1], "8": [7, 5, 7, 5, 7],
		"9": [7, 5, 7, 1, 7],
	}
	for i in caption.length():
		var rows: Array = glyphs.get(caption[i], [])
		for y in rows.size():
			for x in 3:
				if (int(rows[y]) & (4 >> x)) != 0:
					img.fill_rect(Rect2i(68 + (i * 4 + x) * 3, 468 + y * 3, 3, 3), Color("#f0a1df"))


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 68

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.08, 0.86)
	dim.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_close())
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var outer := SmaKit.vbox(10)
	outer.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(outer)

	_poster_card = _build_poster_card()
	_compact_preview = get_viewport_rect().size.x < 950.0
	var preview: Control
	if _compact_preview:
		outer.custom_minimum_size.x = get_viewport_rect().size.x - 20.0
		preview = Control.new()
		preview.custom_minimum_size.y = get_viewport_rect().size.y * 0.55
		preview.add_child(_poster_card)
		outer.add_child(preview)
		preview.resized.connect(_fit_poster_preview.bind(preview))
		_fit_poster_preview.call_deferred(preview)
	else:
		outer.add_child(_poster_card)

	var ctrl_bar := SmaKit.modal_card(10)
	var ctrl_row: BoxContainer = SmaKit.vbox(6) if _compact_preview else SmaKit.hbox(10)
	ctrl_bar.add_child(ctrl_row)
	_status_label = SmaKit.label(I18n.t("poster.generating"), 12, SmaUiTheme.speaker_color(SmaUiTheme.ACCENT))
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.clip_text = true
	ctrl_row.add_child(_status_label)
	var actions := SmaKit.hbox(6)
	var dl_key := "poster.saveBrowser" if SmaWebIo.is_web() else "poster.saveDesktop"
	actions.add_child(SmaKit.arcade_button(I18n.t(dl_key), "buy", _save_to_desktop))
	actions.add_child(SmaKit.button(I18n.t("common.close"), _close))
	ctrl_row.add_child(actions)
	outer.add_child(ctrl_bar)


func _fit_poster_preview(preview: Control) -> void:
	var full_size := _poster_card.get_combined_minimum_size()
	var fit := minf(preview.size.x / full_size.x, preview.size.y / full_size.y)
	_poster_card.size = full_size
	_poster_card.scale = Vector2.ONE * fit
	_poster_card.position = (preview.size - full_size * fit) * 0.5


func _build_poster_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(900, 500)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel",
		SmaPixelArt.card_box(Color("#0d182c"), Color("#fbbf24"), Color("#78350f"), 18, true))

	var root := SmaKit.vbox(10)
	card.add_child(root)

	# 1. Crest Header (always bright-on-navy inside the gold certificate frame)
	var head := SmaKit.hbox(10)
	head.add_child(SmaKit.icon_rect("logo", Vector2(26, 26)))
	var brand := SmaKit.label(I18n.t("app.title"), 13, Color("#fbbf24"))
	head.add_child(brand)
	head.add_child(SmaKit.hspacer())
	var is_daily := not daily_data.is_empty()
	var is_history := not _history_data.is_empty()
	var ret_val := float(daily_data.get("returnPct", report_data.get("netReturnPct", 0.0)))
	var ret_col := SmaUiTheme.crt_value_color(ret_val)
	var seed_str := String(daily_data.get("seed", ""))
	if seed_str == "" and game != null and game.exchange != null:
		seed_str = String(game.exchange.state.get("seed", "academy-2026"))
	var seed_text := String(_history_data["badge"]) if is_history else I18n.t("daily.seedBadge", {"seed": seed_str})
	var seed_pill := SmaKit.label(seed_text,
		11, ret_col if is_history else Color("#5eead4"))
	head.add_child(seed_pill)
	root.add_child(head)

	var gold_line := ColorRect.new()
	gold_line.custom_minimum_size.y = 2
	gold_line.color = Color("#fbbf24")
	root.add_child(gold_line)

	# 2. Body: Left Portrait & Wax Seal + Right Stats & CRT Equity Curve
	var body := SmaKit.hbox(16)
	root.add_child(body)

	var left_col := SmaKit.vbox(8)
	left_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var p_frame := PanelContainer.new()
	p_frame.add_theme_stylebox_override("panel",
		SmaPixelArt.card_box(Color("#07101d"), Color("#5eead4"), Color("#040811"), 4, false))
	var p_rect := TextureRect.new()
	var use_hero := not is_history and not is_daily and ResourceLoader.exists("res://assets/portraits/pixel/protagonist.png")
	var portrait_id := "protagonist" if use_hero else "lin_lan"
	var px_path := "res://assets/portraits/pixel/%s.png" % portrait_id
	if ResourceLoader.exists(px_path):
		var tex := load(px_path) as Texture2D
		p_rect.texture = tex
		var anim := SmaPortraitAnimator.new()
		anim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		anim.configure(portrait_id, tex, "praise")
		p_rect.add_child(anim)
	p_rect.custom_minimum_size = Vector2(144, 192)
	p_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p_frame.add_child(p_rect)
	left_col.add_child(p_frame)
	var seal := SmaPixelWaxSeal.new()
	var is_hist_gold := is_history and String(_history_data.get("survivalGrade", "")) in ["S", "A"]
	var active_mods := SmaChallengeModifiers.normalize_list(report_data.get("activeModifiers", []))
	var mod_tier := SmaChallengeModifiers.tier_for_count(active_mods.size())
	var s2_apex := bool(report_data.get("seasonTwoApex", false))
	seal.gold_edition = bool(report_data.get("goldSeal", false)) or is_hist_gold or s2_apex or mod_tier == "gold"
	left_col.add_child(seal)
	var mentor_cap := SmaKit.label(I18n.t("poster.mentorSign"), 11, Color("#cbd5e1"))
	mentor_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left_col.add_child(mentor_cap)
	body.add_child(left_col)

	var right_col := SmaKit.vbox(8)
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right_col)

	var player_name := String(report_data.get("playerName", "Trader"))
	var banner_title := ""
	var sub_line := ""
	if is_history:
		banner_title = String(_history_data["scenarioTitle"])
		sub_line = I18n.t("history.posterSubtitle", {"date": _history_data["date"],
			"alpha": SmaFormat.pct(float(_history_data["alphaPct"]), 2)})
		if not _history_data.get("dcaCurve", {}).get("dcaPct", []).is_empty():
			sub_line += " · " + I18n.t("history.posterDca", {
				"alpha": SmaFormat.pct(float(_history_data.get("dcaAlphaPct", 0.0)), 2)})
		if not player_name.is_empty():
			sub_line = "%s · %s" % [player_name, sub_line]
	elif is_daily:
		banner_title = I18n.t("poster.dailyTitle", {
			"code": String(daily_data.get("code", "")),
			"grade": String(daily_data.get("grade", "B")),
		})
		sub_line = "%s · %s" % [player_name, I18n.t("poster.dailySub", {
			"days": int(daily_data.get("days", 0)),
			"score": int(daily_data.get("score", 0)),
		})]
	else:
		var grad := bool(report_data.get("graduated", false))
		banner_title = I18n.t("poster.gradTitle" if grad else "poster.cardTitle", {"name": player_name})
		var r_key := String(report_data.get("careerRankKey", "career.rank.retail.title"))
		sub_line = I18n.t("poster.careerSub", {
			"rank": int(report_data.get("careerRank", 1)), "title": I18n.t(r_key),
			"day": int(report_data.get("day", 0)) + 1, "date": String(report_data.get("date", "")),
		})

	var title_lbl := SmaKit.label("★ " + banner_title, 22, Color("#fef08a"))
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_col.add_child(title_lbl)
	var sub_lbl := SmaKit.label(sub_line, 12, Color("#93c5fd"))
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_col.add_child(sub_lbl)
	if is_history:
		var h_grade := String(_history_data.get("survivalGrade", "C"))
		var verd := SmaHistoryService.survival_verdict(h_grade)
		var vcol := Color(String(verd.get("colorHex", "#fbbf24")))
		var vparts: PackedStringArray = [
			"%s [%s] %s" % [String(verd["badge"]), h_grade, I18n.t(String(verd["titleKey"]))],
		]
		var badge_str := String(_history_data.get("badge", ""))
		if badge_str != "":
			vparts.append(badge_str)
		var ev_total := int(_history_data.get("eventsTotal", 0))
		if ev_total > 0:
			vparts.append(I18n.t("history.posterEvents", {
				"seen": int(_history_data.get("eventsSeen", 0)),
				"total": ev_total,
			}))
		var v_lbl := SmaKit.label(" · ".join(vparts), 11, vcol)
		v_lbl.name = "PosterCrisisVerdict"
		v_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right_col.add_child(v_lbl)
	if not is_history and not is_daily and report_data.get("ending") is Dictionary:
		var ed: Dictionary = report_data["ending"]
		var end_col := Color(String(ed.get("colorHex", "#fbbf24")))
		var end_txt := "%s [%s] %s" % [
			String(ed.get("badge", "★")),
			String(ed.get("tier", "C")),
			I18n.t(String(ed.get("titleKey", "ending.steady_apprentice.title"))),
		]
		var trophies := int(report_data.get("trophies", 0))
		if trophies > 0:
			end_txt += " · " + I18n.t("poster.trophies", {"count": trophies})
		var ng_cycle := int(report_data.get("ngCycle", 0))
		if ng_cycle > 0:
			end_txt += " · NG+%d" % ng_cycle
		var elbl := SmaKit.label(end_txt, 11, end_col)
		elbl.name = "PosterEndingLine"
		right_col.add_child(elbl)
		var honor_parts: PackedStringArray = []
		var origin_id := String(report_data.get("originId", ""))
		if origin_id != "":
			honor_parts.append(I18n.t("protagonist.origin.%s.title" % origin_id))
		var preset_id := String(report_data.get("presetId", "standard"))
		honor_parts.append(I18n.t("start.presetShort.%s" % preset_id))
		if mod_tier != "":
			honor_parts.append(I18n.t("mods." + mod_tier))
		if s2_apex:
			honor_parts.append("★ " + I18n.t("s2.apex.seal"))
		var hlbl := SmaKit.label(" · ".join(honor_parts), 11, Color("#fcd34d") if s2_apex else Color("#5eead4"))
		hlbl.name = "PosterLegacyHonors"
		hlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right_col.add_child(hlbl)

	var eq_val := float(daily_data.get("equity", report_data.get("equity", 100000.0)))
	var dd_val := float(daily_data.get("maxDrawdownPct", report_data.get("maxDrawdownPct", 0.0)))
	var tr_cnt := int(daily_data.get("trades", report_data.get("totalTrades", 0)))
	var fourth_title := I18n.t("poster.scoreLabel") if is_daily else I18n.t("story.report.honors")
	var fourth_val := "%d (%s)" % [int(daily_data.get("score", 0)), String(daily_data.get("grade", "B"))] \
		if is_daily else "%d/%d★ · %d" % [
			int(report_data.get("achievementsCount", 0)),
			int(report_data.get("achievementsTotal", SmaAcademy.ACHIEVEMENTS.size())),
			int(report_data.get("certificatesCount", 0)),
		]
	if is_history:
		fourth_title = I18n.t("history.survivalGrade")
		fourth_val = _history_data["survivalGrade"]

	var m_grid := GridContainer.new()
	m_grid.columns = 4
	m_grid.add_theme_constant_override("h_separation", 8)
	for m in [
		[I18n.t("story.report.equity"), "%s (%s)" % [SmaFormat.money(eq_val), SmaFormat.pct(ret_val, 2)], ret_col],
		[I18n.t("portfolio.maxDrawdown"), SmaFormat.pct_plain(dd_val, 2),
			SmaUiTheme.CRT_NEGATIVE if dd_val > 0.0 else SmaUiTheme.CRT_POSITIVE],
		[I18n.t("dashboard.winRate"), "%s · %d" % [SmaFormat.pct_plain(float(report_data.get("winRatePct", 0.0)), 1), tr_cnt], Color("#5eead4")],
		[fourth_title, fourth_val, Color("#fef08a")],
	]:
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel",
			SmaPixelArt.readout_box(Color("#070e1b"), ret_col if m_grid.get_child_count() == 0 else Color("#3b5d8a"), 8, 6))
		var cb := SmaKit.vbox(2)
		cell.add_child(cb)
		cb.add_child(SmaKit.label(String(m[0]), 10, Color("#88a8cc")))
		cb.add_child(SmaKit.label(String(m[1]), 12, m[2]))
		m_grid.add_child(cell)
	right_col.add_child(m_grid)

	# Embedded Bayer-dithered CRT Equity Curve
	var chart := SmaLineChart.new()
	chart.interactive = false
	chart.custom_minimum_size = Vector2(560, 158)
	var pts: Array = []
	if is_history:
		var curve: Dictionary = _history_data["benchmarkCurve"]
		chart.set_series(curve["portfolio"], ret_col, "pct", curve["startDate"], curve["endDate"])
		chart.set_overlay_series(curve["reference"], Color("#fbbf24"), curve["symbol"])
		chart.set_second_overlay_series(_history_data.get("dcaCurve", {}).get("dcaPct", []),
			Color("#f0a1df"), I18n.t("history.dcaLegend"))
		chart.set_zero_line(true)
	elif game != null and game.exchange != null:
		for entry in game.exchange.state["account"].get("equityHistory", []):
			pts.append(float(entry.get("equity", 100000.0)))
		pts.append(float(game.get_equity()))
	if not is_history:
		if pts.size() < 2:
			pts = [100000.0, eq_val]
		chart.set_series(pts, ret_col, "money", I18n.t("header.dayCount", {"day": "01"}), I18n.t("common.today"))
	right_col.add_child(chart)

	var foot := SmaKit.hbox(8)
	foot.add_child(SmaKit.label(I18n.t("poster.footerNote"), 10, Color("#88a8cc")))
	foot.add_child(SmaKit.hspacer())
	foot.add_child(SmaKit.label("%s · %s" % [I18n.t("app.title"),
		String(ProjectSettings.get_setting("application/config/version", "dev"))], 10, Color("#fbbf24")))
	right_col.add_child(foot)

	return card


func _auto_export_initial() -> void:
	var slot_num := int(game.active_slot) if game != null else 1
	var suffix := ("daily_%s" % String(daily_data.get("code", "run"))) \
		if not daily_data.is_empty() else ("slot_%d" % slot_num)
	if not _history_data.is_empty():
		suffix = "history_%s" % String(_history_data["scenarioId"])
	var directory := String(game.save_path).get_base_dir() if game != null else "user://saves"
	_saved_user_path = directory.path_join("farview_poster_%s.png" % suffix)
	var ok := await capture_to_png(_saved_user_path)
	if _status_label != null and is_instance_valid(_status_label):
		var path := _saved_user_path.get_file()
		_status_label.tooltip_text = _saved_user_path if ok else ""
		_status_label.text = I18n.t("poster.savedPath", {"path": path}) if ok \
			else I18n.t("toast.saveFailed")


func _crop_poster_image() -> Image:
	if _poster_card == null or not is_instance_valid(_poster_card):
		return null
	var vp_img := get_viewport().get_texture().get_image()
	if vp_img == null or vp_img.is_empty():
		return null
	var vp_rect := get_viewport_rect().size
	var scale_x := float(vp_img.get_width()) / maxf(1.0, vp_rect.x)
	var scale_y := float(vp_img.get_height()) / maxf(1.0, vp_rect.y)
	var grect := _poster_card.get_global_rect()
	var rx := clampi(int(round(grect.position.x * scale_x)), 0, vp_img.get_width() - 2)
	var ry := clampi(int(round(grect.position.y * scale_y)), 0, vp_img.get_height() - 2)
	var rw := clampi(int(round(grect.size.x * scale_x)), 1, vp_img.get_width() - rx)
	var rh := clampi(int(round(grect.size.y * scale_y)), 1, vp_img.get_height() - ry)
	return vp_img.get_region(Rect2i(rx, ry, rw, rh))


func capture_to_png(target_path: String) -> bool:
	if DisplayServer.get_name() == "headless":
		return write_headless_png(report_data, target_path)
	var cropped := await _render_poster_image()
	if cropped == null:
		return write_headless_png(report_data, target_path)
	var global_target := ProjectSettings.globalize_path(target_path) \
		if target_path.begins_with("user://") or target_path.begins_with("res://") else target_path
	DirAccess.make_dir_recursive_absolute(global_target.get_base_dir())
	var ok := cropped.save_png(global_target) == OK
	if ok:
		SmaWebIo.flush_idb()
	return ok


func _render_poster_image() -> Image:
	if not _compact_preview:
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		return _crop_poster_image()
	var viewport := SubViewport.new()
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var poster := _build_poster_card()
	viewport.add_child(poster)
	var dimensions := poster.get_combined_minimum_size().ceil()
	viewport.size = Vector2i(dimensions)
	poster.size = dimensions
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var result := viewport.get_texture().get_image()
	viewport.queue_free()
	return result


func _save_to_desktop() -> void:
	var tag := String(daily_data.get("code", "Slot%d" % (int(game.active_slot) if game != null else 1)))
	if not _history_data.is_empty():
		tag = "History_%s" % String(_history_data["scenarioId"])
	if SmaWebIo.is_web():
		var cropped := await _render_poster_image()
		var buf := cropped.save_png_to_buffer() if cropped != null else PackedByteArray()
		var fname := "Farview_Poster_%s.png" % tag
		var ok_web := SmaWebIo.download_bytes(buf, fname, "image/png")
		if _status_label != null and is_instance_valid(_status_label):
			_status_label.text = I18n.t("poster.savedBrowser", {"name": fname}) if ok_web \
				else I18n.t("toast.saveFailed")
		if ok_web and game != null:
			game.toast(I18n.t("poster.savedToast"))
		return
	var desktop := OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP)
	if desktop == "":
		desktop = ProjectSettings.globalize_path("user://saves")
	var target := "%s/Farview_Poster_%s.png" % [desktop, tag]
	var ok := await capture_to_png(target)
	if _status_label != null and is_instance_valid(_status_label):
		_status_label.text = I18n.t("poster.savedDesktop", {"path": target.get_file()}) if ok \
			else I18n.t("toast.saveFailed")
	if ok and game != null:
		game.toast(I18n.t("poster.savedToast"))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_close()
		get_viewport().set_input_as_handled()


func _close() -> void:
	closed.emit()
	queue_free()
