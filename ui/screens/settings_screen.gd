## Settings: language, clock speed, save data, scope and the explicit
## simulation boundaries page.
class_name SmaSettingsScreen
extends SmaScreen

var _scroll: ScrollContainer
var _body: VBoxContainer
var _export_dialog: FileDialog
var _import_dialog: FileDialog


var _mobile_layout := false


func set_mobile_layout(enabled: bool) -> void:
	if enabled == _mobile_layout:
		return
	_mobile_layout = enabled
	if built and visible:
		refresh("layout")


func _build() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var root := SmaKit.vbox(10)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_scroll = SmaKit.scroll()
	root.add_child(_scroll)
	_body = SmaKit.vbox(12)
	_scroll.add_child(_body)


func capture_draft() -> Dictionary:
	return {"scroll": _scroll.scroll_vertical if _scroll != null else 0}


func restore_draft(draft: Dictionary) -> void:
	if _scroll != null and draft.has("scroll"):
		var target_y := int(draft["scroll"])
		_scroll.set_deferred("scroll_vertical", target_y)


func refresh(reason: String = "") -> void:
	_refresh_page(reason)
	SmaKit.mobile_page(self, _mobile_layout)


func _refresh_page(_reason: String) -> void:
	if not built:
		return
	SmaKit.clear_children(_body)
	if game == null:
		return
	_render_header()
	_render_language()
	_render_simulation()
	_render_audio()
	_render_shortcuts()
	_render_display()
	_render_data()
	_render_scope()
	_render_boundaries()


func _render_header() -> void:
	var header := SmaKit.vbox(2)
	header.add_child(SmaKit.label(I18n.t("settings.title"), 20))
	var subtitle := SmaKit.muted(I18n.t("settings.subtitle"), 12)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(subtitle)
	_body.add_child(header)


func _render_language() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("settings.languageTitle"), 14))
	box.add_child(SmaKit.muted(I18n.t("settings.languageSubtitle"), 11))
	var row := SmaKit.adaptive_row(_mobile_layout, 8)
	for entry in [["zh_CN", "简体中文", "settings.languageZhNote"],
			["en", "English", "settings.languageEnNote"]]:
		var button := SmaKit.button(String(entry[1]), Callable(),
			I18n.locale == String(entry[0]))
		button.custom_minimum_size.x = 180
		button.pressed.connect(func(): game.set_locale(String(entry[0])))
		row.add_child(button)
	box.add_child(row)
	box.add_child(SmaKit.muted(I18n.t("settings.languageHint"), 10))
	_body.add_child(card)


func _render_simulation() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("settings.simulationTitle"), 14))
	box.add_child(SmaKit.muted(I18n.t("settings.simulationSubtitle"), 11))
	var name_row := SmaKit.adaptive_stack(_mobile_layout, 6)
	name_row.add_child(SmaKit.label(I18n.t("settings.playerName"), 11))
	var name_edit := LineEdit.new()
	name_edit.text = String(game.settings.get("playerName", ""))
	name_edit.placeholder_text = I18n.t("start.playerNamePlaceholder")
	name_edit.max_length = 24
	name_edit.custom_minimum_size.x = 200
	name_row.add_child(name_edit)
	name_row.add_child(SmaKit.button(I18n.t("settings.playerNameSave"), func():
		game.set_player_name(name_edit.text)
		game.toast(I18n.t("toast.saved"))))
	box.add_child(name_row)
	var row := SmaKit.adaptive_row(_mobile_layout, 6)
	row.add_child(SmaKit.label(I18n.t("settings.speed"), 11))
	for speed in [1, 5, 10, 30, 60]:
		var button := SmaKit.toggle("%d×" % int(speed))
		button.button_pressed = int(game.speed) == int(speed)
		button.pressed.connect(func():
			game.set_speed(int(speed))
			game.save_game(false)
			refresh())
		row.add_child(button)
	box.add_child(row)
	var jump_row := SmaKit.adaptive_stack(_mobile_layout, 6)
	jump_row.add_child(SmaKit.label(I18n.t("jump.settings"), 11))
	var jump_select := OptionButton.new()
	jump_select.name = "JumpMoveThreshold"
	for threshold: float in SmaFastForward.MOVE_OPTIONS:
		jump_select.add_item(I18n.t("jump.off") if threshold == 0.0 else SmaFormat.pct_plain(threshold, 0))
	jump_select.select(SmaFastForward.MOVE_OPTIONS.find(float(game.settings["ffStopDailyMovePct"])))
	jump_select.item_selected.connect(func(index): game.set_jump_daily_move(SmaFastForward.MOVE_OPTIONS[index]))
	jump_row.add_child(jump_select)
	box.add_child(jump_row)
	var layout_row := SmaKit.adaptive_stack(_mobile_layout, 6)
	layout_row.add_child(SmaKit.label(I18n.t("settings.layoutTitle"), 11))
	var layout_select := OptionButton.new()
	layout_select.add_item(I18n.t("settings.beginner"))
	layout_select.add_item(I18n.t("settings.advanced"))
	layout_select.selected = 1 if String(game.settings.get("layout", "beginner")) \
		== "advanced" else 0
	layout_select.custom_minimum_size.x = 150
	layout_select.item_selected.connect(func(index):
		game.set_layout("advanced" if index == 1 else "beginner"))
	layout_row.add_child(layout_select)
	box.add_child(layout_row)
	box.add_child(SmaKit.muted(I18n.t("settings.layoutHint"), 10))
	var nav_row := SmaKit.adaptive_row(_mobile_layout, 6)
	nav_row.add_child(SmaKit.label(I18n.t("settings.navMode"), 11))
	var nav_select := OptionButton.new()
	nav_select.add_item(I18n.t("settings.navModeGuided"))
	nav_select.add_item(I18n.t("settings.navModeFull"))
	nav_select.select(1 if game.settings.get("navMode") == "full" else 0)
	nav_select.item_selected.connect(func(index):
		game.set_nav_mode("full" if index == 1 else "guided"))
	nav_row.add_child(nav_select)
	box.add_child(nav_row)
	var theme_row := SmaKit.adaptive_stack(_mobile_layout, 6)
	theme_row.add_child(SmaKit.label(I18n.t("settings.themeTitle"), 11))
	var theme_select := OptionButton.new()
	var theme_modes := ["pixel", "dark", "light"]
	theme_select.add_item(I18n.t("settings.themePixel"))
	theme_select.add_item(I18n.t("settings.themeDark"))
	theme_select.add_item(I18n.t("settings.themeLight"))
	var current_theme := String(game.settings.get("theme", "pixel"))
	theme_select.selected = maxi(0, theme_modes.find(current_theme))
	theme_select.custom_minimum_size.x = 210
	theme_select.item_selected.connect(func(index):
		game.set_theme(theme_modes[clampi(index, 0, theme_modes.size() - 1)]))
	theme_row.add_child(theme_select)
	box.add_child(theme_row)
	box.add_child(SmaKit.muted(I18n.t("settings.themeHint"), 10))
	var scheme_row := SmaKit.adaptive_stack(_mobile_layout, 6)
	scheme_row.add_child(SmaKit.label(I18n.t("settings.colorSchemeTitle"), 11))
	var scheme_select := OptionButton.new()
	var schemes := [["intl", "settings.colorSchemeIntl"], ["cn", "settings.colorSchemeCn"],
		["colorblind", "settings.colorSchemeColorblind"]]
	var current_scheme := String(game.settings.get("colorScheme", "intl"))
	for index in schemes.size():
		scheme_select.add_item(I18n.t(String(schemes[index][1])))
		if String(schemes[index][0]) == current_scheme:
			scheme_select.selected = index
	scheme_select.custom_minimum_size.x = 220
	scheme_select.item_selected.connect(func(index):
		game.set_color_scheme(String(schemes[index][0])))
	scheme_row.add_child(scheme_select)
	box.add_child(scheme_row)
	box.add_child(SmaKit.muted(I18n.t("settings.colorSchemeHint"), 10))
	var report := CheckBox.new()
	report.text = I18n.t("report.auto")
	report.button_pressed = game.settings.get("autoCloseRecap", true)
	report.toggled.connect(game.set_auto_close_recap)
	box.add_child(report)
	var motion := CheckBox.new()
	motion.text = I18n.t("settings.reducedMotion")
	motion.button_pressed = bool(game.settings.get("reducedMotion", false))
	motion.toggled.connect(game.set_reduced_motion)
	box.add_child(motion)
	box.add_child(SmaKit.muted(I18n.t("settings.reducedMotionHint"), 10))
	_body.add_child(card)


func _render_audio() -> void:
	var card := SmaKit.card(12)
	card.name = "AudioSettings"
	var box := SmaKit.vbox(6)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("settings.audioTitle"), 14))
	box.add_child(SmaKit.muted(I18n.t("settings.audioSubtitle"), 11))
	for spec in [["masterVolume", "settings.masterVolume"],
			["musicVolume", "settings.musicVolume"],
			["sfxVolume", "settings.sfxVolume"],
			["ambientVolume", "settings.ambientVolume"]]:
		var key := String(spec[0])
		var row := SmaKit.hbox(8)
		var caption := SmaKit.wrapped(I18n.t(String(spec[1])), 11)
		caption.size_flags_horizontal = Control.SIZE_FILL
		caption.custom_minimum_size.x = 108 if _mobile_layout else 148
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(caption)
		var slider := HSlider.new()
		slider.name = key
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = float(game.settings.get(key, 0.35 if key == "ambientVolume" else 0.8))
		slider.custom_minimum_size = Vector2(80, 30) if _mobile_layout else Vector2(280, 24)
		if _mobile_layout: slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value_label := SmaKit.muted("%d%%" % int(round(slider.value * 100.0)), 10)
		value_label.name = key + "Value"
		value_label.custom_minimum_size.x = 40
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var drag_state := {"dragging": false, "dirty": false}
		slider.drag_started.connect(func():
			drag_state["dragging"] = true
			drag_state["dirty"] = false)
		slider.value_changed.connect(func(value: float):
			value_label.text = "%d%%" % int(round(value * 100.0))
			var dragging := bool(drag_state["dragging"])
			if dragging:
				drag_state["dirty"] = true
			game.set_audio_volume(key, value, not dragging))
		slider.drag_ended.connect(func(changed: bool):
			var should_save: bool = changed or bool(drag_state["dirty"])
			drag_state["dragging"] = false
			drag_state["dirty"] = false
			if should_save:
				game.save_preferences([key]))
		row.add_child(slider)
		row.add_child(value_label)
		box.add_child(row)
	var mute := CheckBox.new()
	mute.text = I18n.t("settings.muted")
	if SmaUiTheme.mode == "light":
		mute.add_theme_color_override("font_pressed_color", Color.WHITE)
		mute.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	mute.button_pressed = bool(game.settings.get("muted", false))
	mute.toggled.connect(func(value): game.set_muted(value))
	box.add_child(mute)
	box.add_child(SmaKit.muted(I18n.t("settings.audioHint"), 10))
	_body.add_child(card)


func _render_shortcuts() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	var head := SmaKit.adaptive_stack(_mobile_layout, 8)
	head.add_child(SmaKit.label(I18n.t("shortcuts.title"), 14))
	if not _mobile_layout:
		head.add_child(SmaKit.hspacer())
	head.add_child(SmaKit.caption(I18n.t("shortcuts.openHint")))
	box.add_child(head)
	for key in ["shortcuts.pause", "shortcuts.day", "shortcuts.minute",
			"shortcuts.speed", "shortcuts.save", "shortcuts.tradeSide", "shortcuts.tradeCancel", "shortcuts.help"]:
		box.add_child(SmaKit.muted("• " + I18n.t(key), 11))
	if not SmaWebIo.is_web():
		box.add_child(SmaKit.muted("• " + I18n.t("shortcuts.fullscreen"), 11))
	box.add_child(SmaKit.muted(I18n.t("shortcuts.hint"), 10))
	_body.add_child(card)


func _render_display() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(6)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("settings.displayTitle"), 14))
	box.add_child(SmaKit.muted(I18n.t("settings.displaySubtitle"), 11))
	var mode_row := SmaKit.adaptive_stack(_mobile_layout, 6)
	mode_row.add_child(SmaKit.label(I18n.t("settings.displayMode"), 11))
	var mode_select := OptionButton.new()
	mode_select.add_item(I18n.t("settings.displayWindowed"))
	mode_select.add_item(I18n.t("settings.displayFullscreen"))
	mode_select.selected = 1 if String(game.settings.get("displayMode", "windowed")) \
		== "fullscreen" else 0
	mode_select.custom_minimum_size.x = 150
	mode_select.item_selected.connect(func(index):
		game.set_display_mode("fullscreen" if index == 1 else "windowed"))
	mode_row.add_child(mode_select)
	box.add_child(mode_row)
	var preset_row := SmaKit.adaptive_stack(_mobile_layout, 6)
	preset_row.add_child(SmaKit.label(I18n.t("settings.displayResolution"), 11))
	var preset_select := OptionButton.new()
	for preset in SmaDisplay.PRESETS:
		preset_select.add_item(I18n.t("settings.displayAuto") if preset == "auto"
			else preset.replace("x", " × "))
		preset_select.set_item_metadata(preset_select.item_count - 1, preset)
		if String(game.settings.get("windowPreset", "auto")) == preset:
			preset_select.select(preset_select.item_count - 1)
	preset_select.custom_minimum_size.x = 160
	preset_select.disabled = String(game.settings.get("displayMode", "windowed")) == "fullscreen" \
		or SmaWebIo.is_web()
	preset_select.item_selected.connect(func(index):
		game.set_window_preset(String(preset_select.get_item_metadata(index))))
	preset_row.add_child(preset_select)
	box.add_child(preset_row)
	var scale_row := SmaKit.adaptive_stack(_mobile_layout, 6)
	scale_row.add_child(SmaKit.label(I18n.t("settings.uiScale"), 11))
	var scale_select := OptionButton.new()
	for value in SmaDisplay.UI_SCALES:
		scale_select.add_item(I18n.t("settings.uiScaleAuto") if value == "auto"
			else "%d%%" % int(round(float(value) * 100.0)))
		scale_select.set_item_metadata(scale_select.item_count - 1, value)
		if String(game.settings.get("uiScale", "auto")) == value:
			scale_select.select(scale_select.item_count - 1)
	scale_select.custom_minimum_size.x = 150
	scale_select.item_selected.connect(func(index):
		game.set_ui_scale(String(scale_select.get_item_metadata(index))))
	scale_row.add_child(scale_select)
	box.add_child(scale_row)
	_append_font_scale_controls(box)
	var snapshot := SmaDisplay.display_snapshot()
	var current := SmaKit.muted(I18n.t("settings.displayCurrent", {
		"window": "%d×%d" % [int(snapshot["window"].x), int(snapshot["window"].y)],
		"screen": "%d×%d" % [int(snapshot["usable"].x), int(snapshot["usable"].y)],
		"auto": "%d×%d" % [int(snapshot["auto"].x), int(snapshot["auto"].y)],
	}), 10)
	current.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(current)
	var applied := SmaDisplay.resolve_ui_scale(
		String(game.settings.get("uiScale", "auto")), snapshot["window"])
	box.add_child(SmaKit.muted(I18n.t("settings.uiScaleApplied", {
		"scale": "%d%%" % int(round(applied * 100.0)),
	}), 10))
	box.add_child(SmaKit.muted(I18n.t("settings.uiScaleNote"), 10))
	box.add_child(SmaKit.muted(I18n.t("settings.displayNote"), 10))
	_body.add_child(card)


func _render_data() -> void:
	var info: Dictionary = game.save_info()
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("settings.dataTitle"), 14))
	box.add_child(SmaKit.muted(I18n.t("settings.dataSubtitle"), 11))
	var saved := int(info.get("modified", 0))
	var saved_text := I18n.t("settings.notSavedYet")
	if saved > 0:
		var stamp := Time.get_datetime_dict_from_unix_time(saved)
		saved_text = I18n.t("settings.lastSaved", {
			"time": "%02d:%02d:%02d" % [int(stamp["hour"]), int(stamp["minute"]),
				int(stamp["second"])]})
	box.add_child(SmaKit.muted(saved_text, 11))
	box.add_child(SmaKit.muted(String(info.get("path", "")), 10))
	box.add_child(SmaKit.label(I18n.t("settings.slotsTitle"), 12, SmaUiTheme.ACCENT))
	var slots_box := SmaKit.vbox(4)
	for s in game.save_slots():
		var slot_num := int(s["slot"])
		var s_row := SmaKit.adaptive_row(_mobile_layout, 8)
		var is_active: bool = slot_num == int(game.active_slot)
		var desc := I18n.t("start.slotEmpty", {"slot": slot_num})
		if bool(s.get("exists", false)):
			desc = I18n.save_slot_summary(s)
		s_row.add_child(SmaKit.cell(("● " if is_active else "○ ") + desc, 1.5,
			HORIZONTAL_ALIGNMENT_LEFT, SmaUiTheme.TEXT if is_active else SmaUiTheme.MUTED, 11))
		var use_btn := SmaKit.button(I18n.t("settings.slotActive" if is_active else "settings.slotUse"),
			func():
				game.select_save_slot(slot_num)
				refresh())
		use_btn.disabled = is_active
		SmaKit.set_small_font(use_btn, 11)
		s_row.add_child(use_btn)
		if bool(s.get("exists", false)):
			var load_btn := SmaKit.button(I18n.t("settings.slotLoad"), func():
				game.select_save_slot(slot_num)
				game.load_game()
				refresh())
			SmaKit.set_small_font(load_btn, 11)
			s_row.add_child(load_btn)
		slots_box.add_child(s_row)
	box.add_child(slots_box)
	var actions := SmaKit.adaptive_row(_mobile_layout, 8)
	actions.add_child(SmaKit.button(I18n.t("settings.saveNow"), _save_now, true))
	actions.add_child(SmaKit.button(I18n.t("settings.exportSave"), _export))
	actions.add_child(SmaKit.button(I18n.t("settings.importSave"), _import))
	actions.add_child(SmaKit.button(I18n.t("settings.resetProgress"), _reset))
	box.add_child(actions)
	box.add_child(SmaKit.muted(I18n.t("settings.dataHint"), 10))
	_body.add_child(card)


func _save_now() -> void:
	game.save_now()
	refresh()


func _export() -> void:
	if SmaWebIo.is_web():
		game.export_save_web()
		return
	if _export_dialog == null:
		_export_dialog = FileDialog.new()
		_export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_export_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_export_dialog.add_filter("*.json", "JSON")
		_export_dialog.file_selected.connect(func(path):
			game.export_save(path))
		add_child(_export_dialog)
	_export_dialog.popup_centered_ratio(0.6)


func _import() -> void:
	if SmaWebIo.is_web():
		SmaWebIo.prompt_json_upload(func(raw_json: String):
			game.import_save_json_text(raw_json)
			refresh())
		return
	if _import_dialog == null:
		_import_dialog = FileDialog.new()
		_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_import_dialog.add_filter("*.json", "JSON")
		_import_dialog.file_selected.connect(func(path):
			game.import_save(path))
		add_child(_import_dialog)
	_import_dialog.popup_centered_ratio(0.6)


func _reset() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = I18n.t("settings.resetTitle")
	dialog.dialog_text = I18n.t("settings.resetMessage")
	dialog.ok_button_text = I18n.t("settings.resetConfirm")
	dialog.canceled.connect(dialog.queue_free)
	dialog.confirmed.connect(func():
		dialog.queue_free()
		game.reset_progress()
		refresh())
	add_child(dialog)
	dialog.popup_centered()


func _render_scope() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(5)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("settings.scopeTitle"), 14))
	var scope_subtitle := SmaKit.muted(I18n.t("settings.scopeSubtitle"), 11)
	scope_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(scope_subtitle)
	var scope_text := SmaKit.muted(I18n.t("settings.scopeText"), 10)
	scope_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(scope_text)
	var columns := SmaKit.adaptive_stack(_mobile_layout, 18)
	var included := SmaKit.vbox(2)
	included.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	included.add_child(SmaKit.caption(I18n.t("settings.scopeIncluded")))
	for key in ["settings.scope.p1a", "settings.scope.p1b", "settings.scope.p1c",
			"settings.scope.p1d", "settings.scope.p1e", "settings.scope.p1f",
			"settings.scope.p1g", "settings.scope.p1h", "settings.scope.p1i",
			"settings.scope.p1j", "settings.scope.p1k"]:
		var item := SmaKit.muted("• " + I18n.t(key), 10)
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		included.add_child(item)
	columns.add_child(included)
	var planned := SmaKit.vbox(2)
	planned.custom_minimum_size.x = 0 if _mobile_layout else 300
	planned.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _mobile_layout else Control.SIZE_SHRINK_END
	planned.add_child(SmaKit.caption(I18n.t("settings.scopePlanned")))
	for key in ["settings.scope.future.a", "settings.scope.future.b",
			"settings.scope.future.c"]:
		var item := SmaKit.muted("• " + I18n.t(key), 10)
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		planned.add_child(item)
	columns.add_child(planned)
	box.add_child(columns)
	var disclaimer := SmaKit.muted(I18n.t("settings.disclaimer"), 10)
	disclaimer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(disclaimer)
	_body.add_child(card)


func _render_boundaries() -> void:
	var card := SmaKit.card(12)
	var box := SmaKit.vbox(4)
	card.add_child(box)
	box.add_child(SmaKit.label(I18n.t("settings.versionAndBoundaries"), 14))
	var version := SmaKit.caption(I18n.t("app.version", {
		"version": ProjectSettings.get_setting("application/config/version", "dev"),
	}))
	version.name = "SettingsVersion"
	box.add_child(version)
	var links := SmaKit.flow(8)
	var boundaries := SmaKit.button(I18n.t("boundaries.settingsLink"), _go_reference.bind("boundaries"))
	boundaries.name = "SettingsBoundaries"
	links.add_child(boundaries)
	var roadmap := SmaKit.button(I18n.t("roadmap.title"), _go_reference.bind("roadmap"))
	roadmap.name = "SettingsRoadmap"
	links.add_child(roadmap)
	links.add_child(SmaKit.button(I18n.t("settings.creditsLicenses"), _show_licenses))
	var main := get_tree().get_first_node_in_group("main")
	if main != null:
		var title_button := SmaKit.button(I18n.t("settings.returnToTitle"), main.return_to_title)
		title_button.name = "SettingsReturnToTitle"
		links.add_child(title_button)
		if not SmaWebIo.is_web():
			var quit_button := SmaKit.button(I18n.t("app.quit"), _confirm_quit.bind(main))
			quit_button.name = "SettingsQuitGame"
			links.add_child(quit_button)
	box.add_child(links)
	_body.add_child(card)


func _show_licenses() -> void:
	var dialog := AcceptDialog.new()
	dialog.name = "CreditsLicensesDialog"
	dialog.title = I18n.t("settings.creditsLicenses")
	dialog.ok_button_text = I18n.t("common.close")
	var box := SmaKit.vbox(8)
	box.add_child(SmaKit.caption(I18n.t("app.version", {
		"version": ProjectSettings.get_setting("application/config/version", "dev"),
	})))
	var notices := TextEdit.new()
	notices.name = "LicenseNotices"
	notices.editable = false
	notices.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	notices.size_flags_vertical = Control.SIZE_EXPAND_FILL
	notices.add_theme_color_override("font_readonly_color", SmaUiTheme.TEXT)
	notices.add_theme_stylebox_override("read_only", SmaUiTheme.panel_style(
		SmaUiTheme.PANEL, SmaUiTheme.BORDER, 8))
	var font_style := SmaUiTheme.resolve_font(13)
	notices.add_theme_font_override("font", font_style["font"])
	notices.add_theme_font_size_override("font_size", font_style["size"])
	var file := FileAccess.open("res://THIRD_PARTY_LICENSES.txt", FileAccess.READ)
	notices.text = file.get_as_text() if file != null else I18n.t("settings.creditsMissing")
	box.add_child(notices)
	dialog.add_child(box)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.close_requested.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered(Vector2i(mini(680, get_window().size.x - 40),
		mini(540, get_window().size.y - 60)))


func _confirm_quit(main: Node) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.name = "QuitGameDialog"
	dialog.title = I18n.t("app.quit")
	dialog.dialog_text = I18n.t("settings.quitConfirm")
	dialog.ok_button_text = I18n.t("app.quit")
	dialog.get_cancel_button().text = I18n.t("start.cancel")
	dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog.confirmed.connect(main.quit_game)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered(Vector2i(mini(420, get_window().size.x - 40), 0))
	dialog.get_cancel_button().grab_focus()


func _append_font_scale_controls(box: VBoxContainer) -> void:
	var font_row := SmaKit.flow(6)
	font_row.add_child(SmaKit.label(I18n.t("settings.fontScaleTitle"), 11))
	var cur_preset := SmaUiTheme.normalise_font_preset(
		String(game.settings.get("fontScale", "comfortable")))
	for preset in SmaUiTheme.FONT_PRESETS:
		var pid := String(preset)
		var btn := SmaKit.toggle(I18n.t("settings.fontScale.%s" % pid))
		btn.button_pressed = (pid == cur_preset)
		btn.pressed.connect(func():
			game.set_font_scale(pid))
		font_row.add_child(btn)
	box.add_child(font_row)
	box.add_child(SmaKit.muted(I18n.t("settings.fontScaleHint"), 10))


func _go_reference(screen_id: String) -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main != null and main.has_method("navigate"):
		main.navigate(screen_id)
