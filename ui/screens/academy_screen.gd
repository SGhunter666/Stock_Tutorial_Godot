## Academy: ported stage lessons, practice verification, quizzes, unlocks and the
## glossary. Content comes from data/academy/curriculum.json; this screen never
## marks progress unless SmaAcademy verifies it.
class_name SmaAcademyScreen
extends SmaScreen

const TOOL_KEY_MAP := {
	"order.limit": "limitOrder",
	"trade.short": "short",
	"trade.margin": "margin",
	"order.stop": "stop",
	"market.depth": "depth",
	"trade.futures": "futures",
	"options.trade": "options",
	"options.sell": "optionsSell",
}

var _selected_unit := "u1"
var _selected_section := "s1"
var _unit_list: VBoxContainer
var _content: VBoxContainer
var _header_stats: Label
var _overall_label: Label
var _drill_header_btn: Button
var _retry_unit := ""
var _show_licenses := true
var _mobile_layout := false
var _body_split: BoxContainer
var _title: Label
var _subtitle: Label
var _left_card: PanelContainer
var _reading_unit := false


func set_mobile_layout(enabled: bool) -> void:
	if enabled == _mobile_layout:
		return
	_mobile_layout = enabled
	if _body_split != null:
		_body_split.vertical = enabled
	if _left_card != null:
		_left_card.custom_minimum_size = Vector2(0, 180) if enabled else Vector2(300, 0)
		_left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL if enabled else Control.SIZE_SHRINK_BEGIN
	_sync_title_wrap()
	if built:
		if game != null and game.started:
			_render_library_page()
		SmaKit.set_touch_targets(self, enabled)
		SmaKit.set_mobile_wrap(self, enabled)


func _sync_title_wrap() -> void:
	if _title != null:
		_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if _mobile_layout else TextServer.AUTOWRAP_OFF
	if _subtitle != null:
		_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if _mobile_layout else TextServer.AUTOWRAP_OFF


func _build() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var root := SmaKit.vbox(12)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var header := SmaKit.flow(14)
	var title_box := SmaKit.vbox(2)
	_title = SmaKit.title(I18n.t("license.center"), 22)
	title_box.add_child(_title)
	_subtitle = SmaKit.muted(I18n.t("license.subtitle"), 12)
	title_box.add_child(_subtitle)
	_sync_title_wrap()
	root.add_child(title_box)
	var level_box := SmaKit.vbox(1)
	level_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	level_box.add_child(SmaKit.caption(I18n.t("academy.levelLabel")))
	_header_stats = SmaKit.label("—", 15)
	level_box.add_child(_header_stats)
	header.add_child(level_box)
	var overall_box := SmaKit.vbox(1)
	overall_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	overall_box.add_child(SmaKit.caption(I18n.t("academy.courseProgress")))
	_overall_label = SmaKit.label("—", 15)
	overall_box.add_child(_overall_label)
	header.add_child(overall_box)
	_drill_header_btn = SmaKit.arcade_button(I18n.t("drill.title"), "amber", func(): _open_drill(""))
	header.add_child(_drill_header_btn)
	header.add_child(SmaKit.button(I18n.t("academy.glossaryButton"), func(): _open_glossary("")))
	root.add_child(header)
	var tabs := SmaKit.flow(8)
	tabs.add_child(SmaKit.button(I18n.t("license.tab"), func(): _switch_library(true), true))
	tabs.add_child(SmaKit.button(I18n.t("license.library"), func(): _switch_library(false)))
	root.add_child(tabs)

	_body_split = BoxContainer.new()
	_body_split.vertical = _mobile_layout
	_body_split.add_theme_constant_override("separation", 12)
	_body_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_body_split)
	_left_card = SmaKit.card(10)
	_left_card.custom_minimum_size = Vector2(0, 180) if _mobile_layout else Vector2(300, 0)
	var left_scroll := SmaKit.scroll()
	_unit_list = SmaKit.vbox(6)
	left_scroll.add_child(_unit_list)
	_left_card.add_child(left_scroll)
	_body_split.add_child(_left_card)

	var right := SmaKit.card(14)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var right_scroll := SmaKit.scroll()
	_content = SmaKit.vbox(12)
	right_scroll.add_child(_content)
	right.add_child(right_scroll)
	_body_split.add_child(right)


func refresh(_reason: String = "") -> void:
	if game == null or not game.started:
		return
	_refresh_header()
	_refresh_unit_list()
	_render_library_page()
	SmaKit.set_touch_targets(self, _mobile_layout)
	SmaKit.set_mobile_wrap(self, _mobile_layout)


func on_tick() -> void:
	pass


func _refresh_header() -> void:
	var level := SmaAcademy.level_info(game.academy)
	var overall := SmaAcademy.overall_progress(game.academy)
	_header_stats.text = "Lv.%d · %d XP" % [int(level["level"]), int(level["xp"])]
	_overall_label.text = I18n.t("academy.overallMeta", {"done": overall["completed"],
		"total": overall["total"]})
	if _drill_header_btn != null:
		_drill_header_btn.text = I18n.t("drill.progressBtn", {
			"done": SmaScenarioDrills.completed_count(game.academy),
			"total": SmaScenarioDrills.DRILLS.size(),
		})


func _refresh_unit_list() -> void:
	SmaKit.clear_children(_unit_list)
	_unit_list.add_child(SmaKit.caption(I18n.t("academy.stages")))
	for stage in SmaAcademy.catalog().get("stages", []):
		if not bool(stage.get("ported", false)):
			continue
		_unit_list.add_child(SmaKit.caption(I18n.t(String(stage["titleKey"]))))
		for unit_id in stage.get("unitIds", []):
			var entry := SmaAcademy.unit(String(unit_id))
			if not entry.is_empty():
				_unit_list.add_child(_unit_row(entry))
	var branches: Array = SmaAcademy.branch_units()
	if not branches.is_empty():
		_unit_list.add_child(SmaKit.separator())
		_unit_list.add_child(SmaKit.caption(I18n.t("branches.title")))
		var branch_note := SmaKit.caption(I18n.t("branches.subtitle"))
		branch_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_unit_list.add_child(branch_note)
		for entry in branches:
			_unit_list.add_child(_unit_row(entry))
	var has_roadmap := false
	for stage in SmaAcademy.catalog().get("stages", []):
		if not bool(stage.get("ported", false)):
			has_roadmap = true
			break
	if not has_roadmap:
		return
	_unit_list.add_child(SmaKit.separator())
	_unit_list.add_child(SmaKit.caption(I18n.t("academy.roadmap")))
	var roadmap_note := SmaKit.caption(I18n.t("academy.roadmapSubtitle"))
	roadmap_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_unit_list.add_child(roadmap_note)
	for stage in SmaAcademy.catalog().get("stages", []):
		if bool(stage.get("ported", false)):
			continue
		var row := SmaKit.vbox(1)
		row.add_child(SmaKit.label(I18n.t(String(stage["titleKey"])), 11, SmaUiTheme.DIM))
		row.add_child(SmaKit.caption("%s · %s" % [
			I18n.t("academy.unitCount", {"count": stage.get("unitIds", []).size()}),
			I18n.t("academy.notBuilt")]))
		_unit_list.add_child(row)


func _unit_row(entry: Dictionary) -> Control:
	var unit_id := String(entry["id"])
	var progress := SmaAcademy.progress_rows(game.academy, entry)
	var unlocked := SmaAcademy.is_unit_unlocked(game.academy, unit_id)
	var panel := PanelContainer.new()
	var hi_col := SmaUiTheme.ACCENT if unit_id == _selected_unit else SmaUiTheme.BORDER
	var bg_col := SmaUiTheme.PANEL_ALT if unit_id == _selected_unit else SmaUiTheme.PANEL
	panel.add_theme_stylebox_override("panel", SmaUiTheme.panel_style(bg_col, hi_col, 8, false))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP if unlocked else Control.MOUSE_FILTER_IGNORE
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_ARROW
	if unlocked:
		panel.gui_input.connect(_on_unit_input.bind(unit_id))
	var box := SmaKit.vbox(4)
	panel.add_child(box)
	var head := SmaKit.hbox(6)
	var code := "%02d" % int(entry.get("number", 0))
	if bool(entry.get("optional", false)):
		code = "B%s" % unit_id.trim_prefix("b")
	head.add_child(SmaKit.caption(code))
	var has_drills := not SmaScenarioDrills.drills_for_unit(unit_id).is_empty()
	var title_text := I18n.t(String(entry["titleKey"]))
	if has_drills:
		title_text = "! " + title_text
	var title := SmaKit.label(title_text, 12,
		SmaUiTheme.TEXT if unlocked else SmaUiTheme.DIM)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var status := ""
	if bool(progress["completed"]):
		status = I18n.t("academy.completed")
	elif not unlocked:
		status = I18n.t("lesson.lockedTitle")
	head.add_child(SmaKit.caption(status))
	box.add_child(head)
	box.add_child(_progress_bar(float(progress["pct"])))
	box.add_child(SmaKit.caption(I18n.t("lesson.progressMeta", {"read": progress["read"],
		"total": progress["total"]})))
	return panel


func _on_unit_input(event: InputEvent, unit_id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_select_unit(unit_id)


func _select_unit(unit_id: String) -> void:
	_show_licenses = false
	_reading_unit = true
	_sync_library_layout()
	_selected_unit = unit_id
	var entry := SmaAcademy.unit(unit_id)
	_selected_section = ""
	for section in entry.get("sections", []):
		var section_id := String(section["id"])
		if not SmaAcademy.is_section_read(game.academy, unit_id, section_id):
			_selected_section = section_id
			break
	if _selected_section == "" and not entry.get("sections", []).is_empty():
		_selected_section = String(entry["sections"][0]["id"])
	_refresh_unit_list()
	_render_unit()
	(_content.get_parent() as ScrollContainer).scroll_vertical = 0
	if _mobile_layout:
		SmaKit.set_touch_targets(self, true)
		SmaKit.set_mobile_wrap(self, true)


func _switch_library(licenses: bool) -> void:
	_reading_unit = false
	_show_licenses = licenses
	refresh("section")
	(_content.get_parent() as ScrollContainer).scroll_vertical = 0


func _sync_library_layout() -> void:
	# On a phone the library tab returns from a lesson to the full unit list.
	var compact := _mobile_layout and not _show_licenses
	_title.get_parent().visible = not compact
	_left_card.visible = not _show_licenses and (not compact or not _reading_unit)
	_body_split.get_child(1).visible = not compact or _reading_unit
	_left_card.size_flags_vertical = Control.SIZE_EXPAND_FILL if compact else Control.SIZE_FILL


func _render_library_page() -> void:
	_sync_library_layout()
	if not _show_licenses:
		_render_unit()
		return
	SmaKit.clear_children(_content)
	var lic_coach := SmaKit.coach_strip("lin_lan", "focus", I18n.t("academy.coach.lin_lan.study"), 38)
	lic_coach.name = "AcademyMentorStrip"
	_content.add_child(lic_coach)
	var cards := GridContainer.new()
	cards.columns = 1 if _mobile_layout else 2
	cards.add_theme_constant_override("v_separation", 8)
	cards.add_theme_constant_override("h_separation", 8)
	_content.add_child(cards)
	for id: String in SmaAcademy.LICENSES:
		var card := SmaKit.card(12)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var box := SmaKit.vbox(5)
		card.add_child(box)
		cards.add_child(card)
		var title := SmaKit.label(I18n.t("license.%s.title" % id), 15)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(title)
		var benefit := SmaKit.muted(I18n.t("license.%s.benefit" % id), 12)
		benefit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(benefit)
		var earned := SmaAcademy.has_license(game.academy, id)
		var action := SmaKit.button(I18n.t("license.earned" if earned else "license.exam"),
			_open_license_exam.bind(id), not earned)
		action.name = "LicenseExam_" + id
		action.disabled = earned or game.sandbox_mode
		box.add_child(action)


func _open_license_exam(id: String) -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main == null:
		return
	var dialog := SmaQuizDialog.new()
	main.add_child(dialog)
	dialog.retry_requested.connect(func(_target: String): _open_license_exam.call_deferred(id))
	dialog.closed.connect(func(): refresh("license"))
	dialog.setup(game, id, SmaAcademy.build_license_exam(id), true)


func _render_unit() -> void:
	SmaKit.clear_children(_content)
	var entry := SmaAcademy.unit(_selected_unit)
	if entry.is_empty():
		return
	var progress := SmaAcademy.progress_rows(game.academy, entry)
	var unlocked := SmaAcademy.is_unit_unlocked(game.academy, _selected_unit)
	var head := SmaKit.card(12)
	var head_box := SmaKit.vbox(4)
	head.add_child(head_box)
	var meta_text := I18n.t("lesson.unitNumber", {"number": int(entry.get("number", 0))})
	if bool(entry.get("optional", false)):
		meta_text = "B%s" % String(entry["id"]).trim_prefix("b")
	var unit_num := int(entry.get("number", 1))
	var mentor_id := "chen_xi" if bool(entry.get("optional", false)) or unit_num >= 17 \
		else ("zhou_heng" if unit_num >= 13 else ("su_he" if unit_num >= 9 else ("lao_chen" if unit_num >= 5 else "lin_lan")))
	var unit_done := SmaAcademy.is_unit_complete(game.academy, _selected_unit)
	var coach_line := I18n.t("academy.coach.%s.%s" % [mentor_id, "done" if unit_done else "study"])
	var coach := SmaKit.coach_strip(mentor_id, "praise" if unit_done else "focus", coach_line, 38)
	coach.name = "AcademyMentorStrip"
	if unit_done:
		var seal := SmaKit.award_seal(I18n.t("academy.unitCleared"), SmaUiTheme.GOLD, "AcademyUnitSeal")
		seal.custom_minimum_size.x = 104
		seal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		coach.add_child(seal)
	head_box.add_child(coach)
	var track_label := I18n.t("academy.track.%s" % SmaAcademy.track_id(entry))
	head_box.add_child(SmaKit.caption("%s · %s · %s" % [
		meta_text, track_label, I18n.t("academy.minutes", {"minutes": int(entry.get("minutes", 0))})]))
	var unit_title := SmaKit.title(I18n.t(String(entry["titleKey"])), 24)
	unit_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head_box.add_child(unit_title)
	var unit_summary := SmaKit.muted(I18n.t(String(entry["summaryKey"])), 13)
	unit_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head_box.add_child(unit_summary)
	head_box.add_child(_progress_bar(float(progress["pct"])))
	_content.add_child(head)
	if bool(entry.get("optional", false)):
		_render_branch_banner(entry)

	if not unlocked:
		var lock := SmaKit.card(12)
		var lock_box := SmaKit.vbox(4)
		lock.add_child(lock_box)
		lock_box.add_child(SmaKit.label(I18n.t("lesson.lockedTitle"), 16, SmaUiTheme.WARNING))
		var prereq_names: Array[String] = []
		for prereq in entry.get("prerequisites", []):
			prereq_names.append(I18n.t("curriculum.%s.title" % prereq))
		var prereq_text := ""
		for index in prereq_names.size():
			if index > 0:
				prereq_text += " / "
			prereq_text += prereq_names[index]
		var prereq_lbl := SmaKit.muted(I18n.t("lesson.lockedPrereq", {"unit": prereq_text}))
		prereq_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lock_box.add_child(prereq_lbl)
		_content.add_child(lock)
		return

	var tabs := GridContainer.new()
	tabs.columns = 1 if _mobile_layout else 2
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 4)
	_content.add_child(SmaKit.caption(I18n.t("lesson.outline")))
	for index in entry.get("sections", []).size():
		var section: Dictionary = entry["sections"][index]
		var section_id := String(section["id"])
		var read := SmaAcademy.is_section_read(game.academy, _selected_unit, section_id)
		var full_title := I18n.t(String(section["titleKey"]))
		var text := "%d. %s%s" % [index + 1, full_title, " ◆" if read else ""]
		var button := SmaKit.button(text, _select_section.bind(section_id))
		SmaKit.set_small_font(button, 11)
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.tooltip_text = full_title
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if section_id == _selected_section:
			button.add_theme_color_override("font_color", SmaUiTheme.ACCENT)
		tabs.add_child(button)
	_content.add_child(tabs)

	_render_unit_drill(entry)
	_render_lesson(entry)
	_render_practice(entry, progress)
	_render_quiz(entry, progress)
	_render_unlocks(entry)
	_render_achievements()


func _open_drill(drill_id: String) -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main == null or not main.has_method("navigate"):
		return
	main.navigate("drill")
	if main._screens.has("drill"):
		main._screens["drill"].open_drill(drill_id, "academy")


func _render_unit_drill(entry: Dictionary) -> void:
	for drill_id in SmaScenarioDrills.drills_for_unit(String(entry.get("id", ""))):
		_render_unit_drill_card(drill_id)


func _render_unit_drill_card(drill_id: String) -> void:
	var card := PanelContainer.new()
	card.name = "AcademyUnitDrill_" + drill_id
	card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.GOLD, 12, false))
	var box := SmaKit.vbox(6)
	card.add_child(box)
	var head := SmaKit.flow(8)
	head.add_child(SmaKit.badge(I18n.t("drill.unitCardTitle"), SmaUiTheme.PANEL, SmaUiTheme.GOLD))
	head.add_child(SmaKit.label(I18n.t("drill.%s.title" % drill_id), 15))
	box.add_child(head)
	var brief := SmaKit.muted(I18n.t("drill.%s.brief" % drill_id), 12)
	brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(brief)
	var reward_note := SmaKit.caption(I18n.t("drill.unitPracticeNote", {
		"xp": SmaScenarioDrills.XP_FIRST_COMPLETE,
		"compareXp": SmaScenarioDrills.XP_COMPARE_COMPLETE,
	}))
	reward_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(reward_note)
	var attempts := SmaScenarioDrills.attempts(game.academy, drill_id)
	var row := SmaKit.flow(8)
	if not attempts.is_empty():
		var best: Dictionary = attempts[-1]
		row.add_child(SmaKit.badge(
			I18n.t("drill.unitDoneBadge", {"equity": SmaFormat.money(float(best["equity"]))}),
			SmaUiTheme.PANEL, SmaUiTheme.POSITIVE))
		row.add_child(SmaKit.badge(
			I18n.t("drill.attemptCountBadge", {"count": attempts.size()}),
			SmaUiTheme.PANEL, SmaUiTheme.ACCENT))
	var cta_key := "drill.playFirst" if attempts.is_empty() else (
		"drill.compareRetry" if attempts.size() == 1 else "drill.retry")
	var btn := SmaKit.arcade_button(I18n.t(cta_key), "amber", _open_drill.bind(drill_id))
	btn.name = "AcademyDrillBtn_" + drill_id
	row.add_child(btn)
	box.add_child(row)
	_content.add_child(card)


func _select_section(section_id: String) -> void:
	_selected_section = section_id
	_render_unit()


func _render_branch_banner(entry: Dictionary) -> void:
	var branch := SmaAcademy.branch_for_unit(String(entry["id"]))
	if branch.is_empty():
		return
	var card := SmaKit.card(10)
	var box := SmaKit.vbox(3)
	card.add_child(box)
	var row: BoxContainer = SmaKit.vbox(4) if _mobile_layout else SmaKit.hbox(8)
	row.add_child(SmaKit.label(I18n.t(String(branch["nameKey"])), 13, SmaUiTheme.ACCENT))
	row.add_child(SmaKit.hspacer())
	row.add_child(SmaKit.caption(I18n.t("branches.career")))
	row.add_child(SmaKit.label(I18n.t(String(branch["careerKey"])), 12))
	box.add_child(row)
	var outcome := SmaKit.muted("%s · %s" % [
		I18n.t("branches.outcomeLabel"), I18n.t(String(branch["outcomeKey"]))], 11)
	outcome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(outcome)
	_content.add_child(card)


func _render_lesson(entry: Dictionary) -> void:
	var sections: Array = entry.get("sections", [])
	var index := -1
	for i in sections.size():
		if String(sections[i]["id"]) == _selected_section:
			index = i
			break
	if index < 0:
		return
	var section: Dictionary = sections[index]
	var card := SmaKit.card(14)
	var box := SmaKit.vbox(10)
	card.add_child(box)
	box.add_child(SmaKit.caption(I18n.t("lesson.sectionEyebrow",
		{"index": index + 1, "total": sections.size()})))
	box.add_child(SmaKit.title(I18n.t(String(section["titleKey"])), 18))
	for block in section.get("blocks", []):
		_render_block(box, block)
	var read := SmaAcademy.is_section_read(game.academy, _selected_unit, _selected_section)
	if read:
		box.add_child(SmaKit.label(I18n.t("lesson.read"), 12, SmaUiTheme.POSITIVE))
	else:
		var button := SmaKit.button(I18n.t("lesson.completeSection"),
			_mark_section_read, true)
		button.custom_minimum_size.x = 180
		box.add_child(button)
		box.add_child(SmaKit.caption(I18n.t("lesson.xpPerSection", {"xp": 5})))
	_content.add_child(card)


func _mark_section_read() -> void:
	game.academy_mark_section_read(_selected_unit, _selected_section)


func _render_block(box: VBoxContainer, block: Dictionary) -> void:
	var block_type := String(block.get("type", ""))
	match block_type:
		"p":
			var text := SmaKit.label(I18n.t(String(block["key"])), 14)
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(text)
		"list":
			box.add_child(SmaKit.label(I18n.t(String(block["titleKey"])), 13, SmaUiTheme.ACCENT))
			var items: Array = block.get("items", [])
			for index in items.size():
				var prefix := "• "
				if String(block.get("variant", "")) == "check":
					prefix = "◆ "
				elif String(block.get("variant", "")) == "number":
					prefix = "%d. " % (index + 1)
				var item := SmaKit.label(prefix + I18n.t(String(items[index])), 13, SmaUiTheme.MUTED)
				item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				box.add_child(item)
		"callout":
			var variant := String(block.get("variant", "key"))
			var color := SmaUiTheme.ACCENT
			if variant == "warning":
				color = SmaUiTheme.WARNING
			elif variant == "myth" or variant == "danger":
				color = SmaUiTheme.NEGATIVE
			elif variant == "pro" or variant == "info":
				color = SmaUiTheme.INFO
			var panel := SmaKit.card(10)
			panel.add_theme_stylebox_override("panel", SmaUiTheme.panel_style(
				SmaUiTheme.PANEL.lerp(color, 0.14), color, 10, false))
			var inner := SmaKit.vbox(4)
			panel.add_child(inner)
			inner.add_child(SmaKit.label(I18n.t(String(block["titleKey"])), 12, color))
			var text2 := SmaKit.label(I18n.t(String(block["key"])), 13)
			text2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			inner.add_child(text2)
			box.add_child(panel)
		"formula":
			var formula := SmaKit.card(10)
			var inner2 := SmaKit.vbox(4)
			formula.add_child(inner2)
			var formula_text := SmaKit.label(I18n.t(String(block["key"])), 15, SmaUiTheme.ACCENT)
			formula_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			inner2.add_child(formula_text)
			if String(block.get("noteKey", "")) != "":
				var note := SmaKit.muted(I18n.t(String(block["noteKey"])))
				note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				inner2.add_child(note)
			box.add_child(formula)
		"example":
			var example := SmaKit.card(10)
			var inner3 := SmaKit.vbox(4)
			example.add_child(inner3)
			inner3.add_child(SmaKit.caption(I18n.t(String(block["titleKey"]))))
			for line_key in block.get("lines", []):
				var line := SmaKit.label(I18n.t(String(line_key)), 13, SmaUiTheme.MUTED)
				line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				inner3.add_child(line)
			box.add_child(example)
		"term":
			var term_id := String(block["termId"])
			var row: Container = SmaKit.vbox(4) if _mobile_layout else SmaKit.hbox(8)
			row.add_child(SmaKit.caption(I18n.t("lesson.keyTerms")))
			row.add_child(SmaKit.button(I18n.t("glossary.terms.%s.name" % term_id),
				_open_glossary.bind(term_id)))
			var definition := SmaKit.muted(I18n.t("glossary.terms.%s.def" % term_id), 12)
			definition.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			definition.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(definition)
			box.add_child(row)
		"demo":
			var demo_id := String(block.get("id", ""))
			var demo_card := SmaKit.card(10)
			var inner4 := SmaKit.vbox(4)
			demo_card.add_child(inner4)
			inner4.add_child(SmaKit.label(I18n.t("demo.%s.title" % demo_id), 13,
				SmaUiTheme.ACCENT))
			var demo_desc := SmaKit.muted(I18n.t("demo.%s.desc" % demo_id), 12)
			demo_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			inner4.add_child(demo_desc)
			if demo_id == "financials":
				inner4.add_child(SmaKit.button(I18n.t("financials.open"),
					_go_to_financials, true))
			elif SmaDemoDialog.supports(demo_id):
				inner4.add_child(SmaKit.button(I18n.t("demo.open"),
					_open_demo.bind(demo_id), true))
			else:
				inner4.add_child(SmaKit.muted(I18n.t("academy.demoUnavailable"), 11))
			box.add_child(demo_card)
		"table":
			var grid := GridContainer.new()
			grid.columns = int(block.get("headKeys", []).size())
			grid.add_theme_constant_override("h_separation", 16)
			grid.add_theme_constant_override("v_separation", 6)
			for head_key in block.get("headKeys", []):
				grid.add_child(SmaKit.label(I18n.t(String(head_key)), 11, SmaUiTheme.DIM))
			for row_values in block.get("rows", []):
				for value_key in row_values:
					var cell := SmaKit.label(I18n.t(String(value_key)), 12)
					cell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					grid.add_child(cell)
			box.add_child(grid)


func _render_practice(entry: Dictionary, progress: Dictionary) -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	var task: Dictionary = entry.get("practice", {})
	var result := SmaAcademy.evaluate_practice(game.academy, entry, game.academy_snapshot())
	box.add_child(SmaKit.label(I18n.t("practice.title"), 15))
	var p_title := SmaKit.muted(I18n.t(String(task.get("titleKey", ""))), 13)
	p_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(p_title)
	var p_req := SmaKit.muted(I18n.t(String(task.get("requirementKey", ""))), 12)
	p_req.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(p_req)
	box.add_child(SmaKit.caption(I18n.t("academy.practiceProgress",
		{"current": result.get("current", 0), "target": result.get("target", 1)})))
	if bool(progress["practiceDone"]):
		box.add_child(SmaKit.label(I18n.t("practice.done"), 12, SmaUiTheme.POSITIVE))
	else:
		var row := SmaKit.hbox(8)
		var action: Button
		var check := String(task.get("check", ""))
		var action_key := String(task.get("actionKey", "academy.practiceAction"))
		if check == "demo":
			action = SmaKit.button(I18n.t(action_key),
				_open_demo.bind(String(task.get("demoId", ""))), true)
		elif check == "advanced-inspect":
			action = SmaKit.button(I18n.t(action_key), _go_to_financials, true)
		else:
			action = SmaKit.button(I18n.t(action_key), _practice_action.bind(
				String(task.get("actionHref", "#/market"))), true)
		action.custom_minimum_size.x = 140
		row.add_child(action)
		var hint := SmaKit.muted(I18n.t(String(task.get("hintKey", ""))), 11)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(hint)
		box.add_child(row)
	_content.add_child(card)


func _open_demo(demo_id: String) -> void:
	if not SmaDemoDialog.supports(demo_id):
		game.toast(I18n.t("academy.demoUnavailable"))
		return
	var main := get_tree().get_first_node_in_group("main")
	if main == null:
		return
	var dialog := SmaDemoDialog.new()
	main.add_child(dialog)
	dialog.closed.connect(func(): refresh("demo"))
	dialog.setup(game, demo_id)


func _go_to_financials() -> void:
	game.toast(I18n.t("financials.openHint"))
	_practice_action("trade")


func _practice_action(href: String) -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main == null:
		return
	var target := "market"
	if href.contains("portfolio"):
		target = "portfolio"
	elif href.contains("options"):
		target = "options"
	elif href.contains("futures"):
		target = "futures"
	elif href.contains("trade"):
		target = "trade"
	main.navigate(target)


func _render_quiz(entry: Dictionary, progress: Dictionary) -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("quiz.cardTitle"), 15))
	var q_sub := SmaKit.muted(I18n.t("quiz.cardSubtitle", {"pass": 80}), 12)
	q_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(q_sub)
	if progress["quizBest"] == null:
		box.add_child(SmaKit.caption(I18n.t("quiz.notAttempted")))
	else:
		box.add_child(SmaKit.label(I18n.t("quiz.bestScore", {"score": progress["quizBest"]}), 13,
			SmaUiTheme.POSITIVE if bool(progress["quizPassed"]) else SmaUiTheme.WARNING))
	var quiz_actions := SmaKit.flow(8)
	var button := SmaKit.button(I18n.t("academy.quizStart"), _open_quiz_for_unit, true)
	button.custom_minimum_size.x = 160
	quiz_actions.add_child(button)
	if not bool(progress["completed"]):
		var test_out := SmaKit.button(I18n.t("academy.testOutStart", {
			"pass": SmaAcademy.TEST_OUT_SCORE}), _open_test_out_for_unit)
		test_out.tooltip_text = I18n.t("academy.testOutHint", {"pass": SmaAcademy.TEST_OUT_SCORE})
		quiz_actions.add_child(test_out)
	box.add_child(quiz_actions)
	if not bool(progress["completed"]):
		var hint := SmaKit.caption(I18n.t("academy.testOutHint", {"pass": SmaAcademy.TEST_OUT_SCORE}))
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hint)
	_content.add_child(card)


func _open_quiz_for_unit() -> void:
	_open_quiz(_selected_unit, false)


func _open_test_out_for_unit() -> void:
	_open_quiz(_selected_unit, true)


func _open_quiz(unit_id: String, test_out: bool = false) -> void:
	var progress := SmaAcademy.ensure_unit(game.academy, unit_id)
	var attempt := int(progress.get("quizAttempts", 0)) + 1
	var session := SmaAcademy.build_quiz(unit_id, attempt)
	if session.is_empty():
		game.toast(I18n.t("quiz.unavailableText"))
		return
	var dialog := SmaQuizDialog.new()
	var main := get_tree().get_first_node_in_group("main")
	if main == null:
		return
	main.add_child(dialog)
	dialog.retry_requested.connect(func(target: String): _retry_unit = target)
	dialog.closed.connect(_on_quiz_closed)
	dialog.setup(game, unit_id, session, test_out)


func _on_quiz_closed() -> void:
	if _retry_unit != "":
		var target := _retry_unit
		_retry_unit = ""
		call_deferred("_open_quiz", target)
	else:
		refresh("quiz")


func _render_unlocks(entry: Dictionary) -> void:
	var unlocks: Array = entry.get("unlocks", [])
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("lesson.unlocks"), 15))
	box.add_child(SmaKit.caption(I18n.t("academy.scholarshipHint", {
		"amount": SmaFormat.money(SmaAcademy.SCHOLARSHIP_CASH),
	})))
	if unlocks.is_empty():
		var u_note := SmaKit.muted(I18n.t("lesson.unlockNote"))
		u_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(u_note)
	else:
		for tool_id in unlocks:
			var tool_key := String(TOOL_KEY_MAP.get(String(tool_id), ""))
			if tool_key == "":
				continue
			var row := SmaKit.hbox(8)
			row.add_child(SmaKit.label(I18n.t("unlock.%s.title" % tool_key), 13))
			row.add_child(SmaKit.hspacer())
			var unlocked: bool = bool(game.academy_is_tool_unlocked(String(tool_id)))
			var auto_day := SmaAcademy.tool_unlock_day(String(tool_id))
			var lock_hint := I18n.t("academy.unlockHintDual", {"day": auto_day + 1}) \
				if auto_day > 0 else I18n.t("academy.unlockHint")
			row.add_child(SmaKit.label(I18n.t("unlock.unlockedLabel") if unlocked
				else lock_hint, 11,
				SmaUiTheme.POSITIVE if unlocked else SmaUiTheme.WARNING))
			box.add_child(row)
			var desc := SmaKit.muted(I18n.t("unlock.%s.desc" % tool_key), 11)
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(desc)
	_content.add_child(card)


func _render_achievements() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(8)
	card.add_child(box)
	var head := SmaKit.hbox(8)
	head.add_child(SmaKit.label(I18n.t("academy.achievementsTitle"), 15))
	head.add_child(SmaKit.hspacer())
	var unlocked_count := 0
	for definition in SmaAcademy.ACHIEVEMENTS:
		if game.academy["achievements"].has(String(definition["id"])):
			unlocked_count += 1
	head.add_child(SmaKit.label("%d / %d" % [unlocked_count, SmaAcademy.ACHIEVEMENTS.size()],
		11, SmaUiTheme.ACCENT))
	box.add_child(head)
	var ach_sub := SmaKit.muted(I18n.t("academy.achievementsSubtitle"), 11)
	ach_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(ach_sub)
	for category in ["career", "trading", "learning"]:
		box.add_child(SmaKit.caption(I18n.t("achievement.category.%s" % category)))
		var grid := GridContainer.new()
		grid.columns = 1 if _mobile_layout else 3
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 14)
		grid.add_theme_constant_override("v_separation", 6)
		for definition in SmaAcademy.ACHIEVEMENTS:
			if String(definition["category"]) != category:
				continue
			var achievement_id := String(definition["id"])
			var unlocked: bool = game.academy["achievements"].has(achievement_id)
			var cell := SmaKit.vbox(1)
			var ach_title := SmaKit.label(I18n.t("achievement.%s.title" % achievement_id), 12,
				SmaUiTheme.POSITIVE if unlocked else SmaUiTheme.DIM)
			ach_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cell.add_child(ach_title)
			var ach_desc := SmaKit.caption(I18n.t("achievement.%s.desc" % achievement_id))
			ach_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cell.add_child(ach_desc)
			grid.add_child(cell)
		box.add_child(grid)
	_content.add_child(card)


func _open_glossary(term_id: String) -> void:
	var dialog := SmaGlossaryDialog.new()
	var main := get_tree().get_first_node_in_group("main")
	if main == null:
		return
	main.add_child(dialog)
	dialog.closed.connect(func(): refresh("glossary"))
	dialog.setup(game, term_id)


func _progress_bar(value: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = 100
	bar.value = clampf(value, 0.0, 100.0)
	bar.show_percentage = false
	bar.custom_minimum_size.y = 8 if SmaUiTheme.is_pixel() else 6
	var background := SmaUiTheme._box(SmaUiTheme.BG_DEEP, SmaUiTheme.BORDER, 3, 0)
	var fill := SmaUiTheme._box(SmaUiTheme.POSITIVE if SmaUiTheme.is_pixel() else SmaUiTheme.ACCENT_DARK,
		SmaUiTheme.ACCENT, 3, 0)
	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", fill)
	return bar
