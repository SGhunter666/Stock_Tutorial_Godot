## Story archive: current chapter, spoiler-safe chapter replay, character
## gallery, readable key decisions and event history.
class_name SmaStoryScreen
extends SmaScreen

const CHAPTER_ORDER := [
	"opening", "first_trade", "day_one", "dividend", "rival_mania", "rival_margin_call",
	"diversify", "tilt_intervention", "bailout_rescue", "research", "macro_shock",
	"earnings_paradox", "short_mirror", "leverage_night", "options_expiry",
	"client_trust", "wang_letter", "crisis_eve", "black_friday",
	"graduation", "graduation_unfunded", "epilogue",
	"gu_comeback", "chen_factor_lab", "lao_chen_crash_tea",
	"su_he_stress_test", "lin_lan_partner_talk",
]
const CHARACTER_ORDER := ["lin_lan", "gu_yan", "su_he", "zhou_heng", "chen_xi", "wang", "lao_chen"]
const DECISION_FLAGS := [
	"path", "discipline", "mission_day1", "income_style", "rival_stance",
	"diversify", "tilt_response", "bailout_choice", "research", "risk_response",
	"earnings_mindset", "ethics", "leverage", "option_style",
	"client_trust", "wang_followup", "hedge", "crisis_choice", "ending_path",
]

var _active_box: VBoxContainer
var _objective_box: VBoxContainer
var _bonds_box: VBoxContainer
var _rivals_box: VBoxContainer
var _catalog_box: VBoxContainer
var _flags_box: VBoxContainer
var _characters_box: VBoxContainer
var _notes_box: VBoxContainer
var _report_box: VBoxContainer
var _history_box: VBoxContainer
var _story_columns: BoxContainer


var _mobile_layout := false


func set_mobile_layout(enabled: bool) -> void:
	if enabled == _mobile_layout:
		return
	_mobile_layout = enabled
	if is_instance_valid(_story_columns):
		_story_columns.vertical = enabled
	if built and visible:
		refresh("layout")


func _build() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := SmaKit.scroll()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scroll)
	var root := SmaKit.vbox(12)
	scroll.add_child(root)

	var heading := SmaKit.vbox(2)
	heading.add_child(SmaKit.title(I18n.t("story.title"), 22))
	heading.add_child(SmaKit.muted(I18n.t("story.subtitle")))
	heading.add_child(SmaKit.caption(I18n.t("story.event_hint")))
	root.add_child(heading)

	var active_card := SmaKit.card(14)
	_active_box = SmaKit.vbox(8)
	active_card.add_child(_active_box)
	root.add_child(active_card)

	var objective_card := SmaKit.card(12)
	_objective_box = SmaKit.vbox(6)
	objective_card.add_child(_objective_box)
	root.add_child(objective_card)

	var bonds_card := PanelContainer.new()
	bonds_card.name = "DeskBondsPanel"
	bonds_card.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.GOLD, 12, false))
	_bonds_box = SmaKit.vbox(8)
	bonds_card.add_child(_bonds_box)
	root.add_child(bonds_card)

	var rivals_card := SmaKit.card(12)
	_rivals_box = SmaKit.vbox(6)
	rivals_card.add_child(_rivals_box)
	root.add_child(rivals_card)

	var columns := BoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	_story_columns = columns
	columns.vertical = _mobile_layout
	root.add_child(columns)

	var catalog_card := SmaKit.card(12)
	var catalog := SmaKit.vbox(8)
	catalog_card.add_child(catalog)
	catalog.add_child(SmaKit.label(I18n.t("story.chapters"), 14))
	var catalog_scroll := SmaKit.scroll(260)
	_catalog_box = SmaKit.vbox(6)
	catalog_scroll.add_child(_catalog_box)
	catalog.add_child(catalog_scroll)
	columns.add_child(catalog_card)

	var flags_card := SmaKit.card(12)
	var flags := SmaKit.vbox(8)
	flags_card.add_child(flags)
	flags.add_child(SmaKit.label(I18n.t("story.decisions"), 14))
	var flags_scroll := SmaKit.scroll(260)
	_flags_box = SmaKit.vbox(5)
	flags_scroll.add_child(_flags_box)
	flags.add_child(flags_scroll)
	columns.add_child(flags_card)

	var history_card := SmaKit.card(12)
	var history := SmaKit.vbox(8)
	history_card.add_child(history)
	history.add_child(SmaKit.label(I18n.t("story.history"), 14))
	var history_scroll := SmaKit.scroll(260)
	_history_box = SmaKit.vbox(4)
	history_scroll.add_child(_history_box)
	history.add_child(history_scroll)
	columns.add_child(history_card)

	var char_card := SmaKit.card(12)
	var char_wrap := SmaKit.vbox(8)
	char_card.add_child(char_wrap)
	char_wrap.add_child(SmaKit.label(I18n.t("story.charactersTitle"), 14))
	char_wrap.add_child(SmaKit.muted(I18n.t("story.charactersSubtitle"), 11))
	_characters_box = SmaKit.vbox(8)
	char_wrap.add_child(_characters_box)
	root.add_child(char_card)

	var notes_card := SmaKit.card(12)
	var notes_wrap := SmaKit.vbox(6)
	notes_card.add_child(notes_wrap)
	notes_wrap.add_child(SmaKit.label(I18n.t("story.notesTitle"), 14))
	notes_wrap.add_child(SmaKit.muted(I18n.t("story.notesSubtitle"), 11))
	_notes_box = SmaKit.vbox(5)
	notes_wrap.add_child(_notes_box)
	root.add_child(notes_card)

	var report_card := SmaKit.card(12)
	var report_wrap := SmaKit.vbox(8)
	report_card.add_child(report_wrap)
	report_wrap.add_child(SmaKit.label(I18n.t("story.reportTitle"), 14))
	report_wrap.add_child(SmaKit.muted(I18n.t("story.reportSubtitle"), 11))
	_report_box = SmaKit.vbox(6)
	report_wrap.add_child(_report_box)
	root.add_child(report_card)


func refresh(reason: String = "") -> void:
	_refresh_page(reason)
	SmaKit.mobile_page(self, _mobile_layout)


func _refresh_page(_reason: String) -> void:
	if game == null or not game.started or game.narrative == null:
		return
	_update_active()
	_update_objective()
	_update_rivals()
	_update_catalog()
	_update_flags()
	_update_history()
	_update_characters()
	_update_notes()
	_update_report_card()
	_update_bonds()


func _update_bonds() -> void:
	if _bonds_box == null:
		return
	SmaKit.clear_children(_bonds_box)
	var rows: Array[Dictionary] = game.desk_bond_rows()
	var done_stories := 0
	for r: Dictionary in rows:
		if bool(r["storyDone"]):
			done_stories += 1
	var head := SmaKit.flow(8)
	head.add_child(SmaKit.label(I18n.t("bond.panelTitle"), 15, SmaUiTheme.GOLD))
	head.add_child(SmaKit.badge(I18n.t("bond.storyProgress", {
		"done": done_stories, "total": rows.size(),
	}), SmaUiTheme.PANEL, SmaUiTheme.ACCENT))
	_bonds_box.add_child(head)
	var sub := SmaKit.muted(I18n.t("bond.panelSubtitle"), 11)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bonds_box.add_child(sub)

	var grid := GridContainer.new()
	grid.columns = 1 if _mobile_layout else 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var story_busy: bool = game.narrative != null and game.narrative.is_active()
	for r: Dictionary in rows:
		var cid := String(r["id"])
		var col := Color(String(r["colorHex"]))
		var rank_num := int(r["rank"])
		var pts := int(r["points"])
		var cd := int(r["talkCooldown"])
		var unlocked := bool(r["storyUnlocked"])
		var s_done := bool(r["storyDone"])
		var perk_on := bool(r["perkActive"])
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL, col if (perk_on or (unlocked and not s_done)) else SmaUiTheme.BORDER, 9, false))
		var cb := SmaKit.vbox(5)
		cell.add_child(cb)

		var top := SmaKit.hbox(8)
		var portrait_path := String(r["portrait"])
		if ResourceLoader.exists(portrait_path):
			var p_frame := PanelContainer.new()
			p_frame.custom_minimum_size = Vector2(44, 44)
			p_frame.add_theme_stylebox_override("panel",
				SmaUiTheme.panel_style(Color("#091120"), col, 2, false))
			var tex := TextureRect.new()
			tex.texture = load(portrait_path)
			tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			p_frame.add_child(tex)
			top.add_child(p_frame)
		var meta := SmaKit.vbox(2)
		meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name_row := SmaKit.flow(6)
		name_row.add_child(SmaKit.label(I18n.t("story.char.%s.name" % cid), 13, col))
		name_row.add_child(SmaKit.badge("Lv.%d · %s" % [
			rank_num, I18n.t("bond.rank.%d" % rank_num),
		], SmaUiTheme.PANEL_ALT, col))
		meta.add_child(name_row)
		meta.add_child(SmaKit.caption(I18n.t("bond.pointsLabel", {
			"pts": pts, "max": SmaDeskBonds.MAX_AFFINITY,
		})))
		var bar := ProgressBar.new()
		bar.max_value = float(SmaDeskBonds.MAX_AFFINITY)
		bar.value = float(pts)
		bar.show_percentage = false
		bar.custom_minimum_size.y = 6
		meta.add_child(bar)
		top.add_child(meta)
		cb.add_child(top)

		var perk_txt := I18n.t("bond.perkActive" if perk_on else "bond.perkLocked", {
			"perk": I18n.t(String(r["perkKey"])),
		})
		var plbl := SmaKit.label(perk_txt, 10, SmaUiTheme.POSITIVE if perk_on else SmaUiTheme.MUTED)
		plbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.add_child(plbl)

		var actions := SmaKit.flow(6)
		var talk_lbl := I18n.t("bond.talkBtn", {"gain": SmaDeskBonds.TALK_GAIN}) if cd == 0 \
			else I18n.t("bond.talkCooldown", {"days": cd})
		var talk_btn := SmaKit.button(talk_lbl, func():
			var res: Dictionary = game.talk_to_character(cid)
			if bool(res.get("ok", false)):
				refresh("bonds"))
		talk_btn.name = "BondTalk_" + cid
		talk_btn.disabled = cd > 0 or story_busy
		actions.add_child(talk_btn)

		var st_lbl := I18n.t("bond.storyReplayBtn") if s_done else (
			I18n.t("bond.storyPlayBtn") if unlocked else I18n.t("bond.storyLockBtn", {
				"pts": int(r["storyMinAffinity"]),
			}))
		var st_btn := SmaKit.button(st_lbl, func():
			var res: Dictionary = game.launch_bond_story(cid)
			if bool(res.get("ok", false)):
				refresh("bonds"), unlocked and not s_done)
		st_btn.name = "BondStory_" + cid
		st_btn.disabled = story_busy or (not unlocked and not s_done)
		actions.add_child(st_btn)
		cb.add_child(actions)
		grid.add_child(cell)
	_bonds_box.add_child(grid)


func _update_objective() -> void:
	SmaKit.clear_children(_objective_box)
	var obj: Dictionary = game.current_objective()
	var head := SmaKit.adaptive_stack(_mobile_layout, 8)
	head.add_child(SmaKit.label(I18n.t(String(obj.get("actKey", "objective.act1"))),
		11, SmaUiTheme.ACCENT))
	head.add_child(SmaKit.label(String(obj.get("title", "")), 14))
	if not _mobile_layout:
		head.add_child(SmaKit.hspacer())
	var target := String(obj.get("target", "academy"))
	var ticker := String(obj.get("ticker", ""))
	var jump := SmaKit.button(String(obj.get("button", "")), func():
		var main := get_tree().get_first_node_in_group("main") as SmaMain
		if main != null:
			if ticker.is_empty():
				main.navigate(target)
			else:
				main.open_ticker(ticker, target), true)
	head.add_child(jump)
	_objective_box.add_child(head)
	var detail := SmaKit.muted(String(obj.get("detail", "")), 12)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective_box.add_child(detail)


func _update_rivals() -> void:
	SmaKit.clear_children(_rivals_box)
	var head := SmaKit.adaptive_stack(_mobile_layout, 8)
	head.add_child(SmaKit.label(I18n.t("rivals.title"), 14, SmaUiTheme.ACCENT))
	head.add_child(SmaKit.muted(I18n.t("rivals.storySubtitle"), 11))
	_rivals_box.add_child(head)
	for entry in game.rival_leaderboard():
		var is_player := bool(entry.get("isPlayer", false))
		var trader_name: String = String(game.display_player_name()) if is_player \
			else I18n.t(String(entry.get("nameKey", "")))
		var ret := float(entry.get("returnPct", 0.0))
		var qk := String(entry.get("quoteKey", ""))
		var quote := I18n.t(qk) if (qk != "" and I18n.has_key(qk)) else ""
		_rivals_box.add_child(SmaKit.data_row([
			"#%d %s" % [int(entry.get("rank", 1)), trader_name],
			"%s (%s)" % [SmaFormat.money(float(entry.get("equity", 0.0))), SmaFormat.pct(ret)],
			quote,
		], [0.85, 0.85, 1.9], [
			SmaUiTheme.ACCENT if is_player else SmaUiTheme.TEXT,
			SmaKit.value_color(ret),
			SmaUiTheme.MUTED,
		], [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT, HORIZONTAL_ALIGNMENT_LEFT]))


func _update_notes() -> void:
	SmaKit.clear_children(_notes_box)
	var notes: Array = game.side_comments()
	if notes.is_empty():
		_notes_box.add_child(SmaKit.muted(I18n.t("story.noNotes")))
		return
	for index in range(notes.size() - 1, -1, -1):
		var item: Dictionary = notes[index]
		var line := SmaKit.label("[%s] %s: %s" % [
			SmaCalendar.iso_date(int(item.get("day", 0))),
			I18n.t(String(item.get("speakerKey", ""))),
			I18n.t(String(item.get("textKey", ""))),
		], 12, SmaUiTheme.MUTED)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_notes_box.add_child(line)


func _update_report_card() -> void:
	SmaKit.clear_children(_report_box)
	var r: Dictionary = game.graduation_report()
	var status_text := I18n.t("story.reportGraduated" if bool(r["graduated"]) else "story.reportInProgress", {
		"name": String(r["playerName"]),
		"rank": I18n.t(String(r["careerRankKey"])),
		"day": int(r["day"]) + 1,
	})
	_report_box.add_child(SmaKit.label(status_text, 13,
		SmaUiTheme.POSITIVE if bool(r["graduated"]) else SmaUiTheme.ACCENT))
	var grid := GridContainer.new()
	grid.columns = 2 if _mobile_layout else 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	for metric in [
		["story.report.equity", SmaFormat.money(float(r["equity"])),
			SmaFormat.pct(float(r["netReturnPct"]))],
		["story.report.drawdown", SmaFormat.pct_plain(float(r["maxDrawdownPct"]), 1),
			I18n.t("story.report.winRate", {"pct": SmaFormat.pct_plain(float(r["winRatePct"]), 1)})],
		["story.report.academy", "%d / %d" % [int(r["unitsDone"]), int(r["unitsTotal"])],
			I18n.t("story.report.branches", {"count": int(r["branchesDone"])})],
		["story.report.honors", "%d / %d" % [int(r["achievementsCount"]), int(r["achievementsTotal"])],
			I18n.t("story.report.certs", {"count": int(r["certificatesCount"])})],
	]:
		var cell := SmaKit.vbox(2)
		cell.add_child(SmaKit.caption(I18n.t(String(metric[0]))))
		cell.add_child(SmaKit.label(String(metric[1]), 14))
		cell.add_child(SmaKit.muted(String(metric[2]), 10))
		grid.add_child(cell)
	_report_box.add_child(grid)
	var export_row := SmaKit.adaptive_row(_mobile_layout, 8)
	var export_path := "user://saves/farview_report_slot_%d.json" % int(game.active_slot)
	export_row.add_child(SmaKit.arcade_button(I18n.t("poster.openButton"), "amber", func():
		var m := get_tree().get_first_node_in_group("main")
		if m != null and m.has_method("open_poster"):
			m.open_poster()))
	export_row.add_child(SmaKit.button(I18n.t("story.exportReport"), func():
		game.export_graduation_report(export_path), true))
	export_row.add_child(SmaKit.caption(export_path))
	_report_box.add_child(export_row)


func on_tick() -> void:
	pass


func _update_active() -> void:
	SmaKit.clear_children(_active_box)
	if game.narrative.is_active():
		var view: Dictionary = game.narrative.current_view()
		var head := SmaKit.adaptive_stack(_mobile_layout, 10)
		head.add_child(SmaKit.label(I18n.t("story.active"), 13, SmaUiTheme.ACCENT))
		head.add_child(SmaKit.label(String(view.get("title", "")), 15))
		if not _mobile_layout:
			head.add_child(SmaKit.hspacer())
		var open := SmaKit.button(I18n.t("story.continue"), func(): _advance(), true)
		head.add_child(open)
		_active_box.add_child(head)
		_active_box.add_child(SmaKit.muted(String(view.get("speaker", ""))))
		var text := SmaKit.label(String(view.get("text", "")), 13)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_active_box.add_child(text)
	else:
		_active_box.add_child(SmaKit.label(I18n.t("story.none"), 13, SmaUiTheme.MUTED))
		var seen_count: int = game.narrative.seen.size()
		_active_box.add_child(SmaKit.caption(I18n.t("story.progressCount", {
			"seen": seen_count, "total": game.narrative.stories.size()})))
		var replay := SmaKit.button(I18n.t("story.replay"), _replay, true)
		replay.custom_minimum_size.x = 160
		replay.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		replay.disabled = not bool(game.narrative.seen.get("opening", false))
		_active_box.add_child(replay)


func _update_catalog() -> void:
	SmaKit.clear_children(_catalog_box)
	var ordered: Array = []
	for story_id in CHAPTER_ORDER:
		if game.narrative.stories.has(story_id):
			ordered.append(story_id)
	for story_id in game.narrative.stories.keys():
		if not ordered.has(story_id):
			ordered.append(story_id)
	for index in ordered.size():
		var story_id := String(ordered[index])
		var story: Dictionary = game.narrative.stories[story_id]
		var seen := bool(game.narrative.seen.get(story_id, false))
		var row := SmaKit.adaptive_stack(_mobile_layout, 8)
		var title := I18n.t("story.lockedChapter", {"num": index + 1})
		if seen and story.has("title"):
			title = "%02d · %s" % [index + 1, game.localize(story["title"])]
		row.add_child(SmaKit.cell(title, 1.6, HORIZONTAL_ALIGNMENT_LEFT,
			SmaUiTheme.TEXT if seen else SmaUiTheme.DIM))
		row.add_child(SmaKit.cell(I18n.t("story.seen") if seen else I18n.t("story.locked"), 0.55,
			HORIZONTAL_ALIGNMENT_RIGHT, SmaUiTheme.POSITIVE if seen else SmaUiTheme.DIM, 10))
		var open := SmaKit.button(I18n.t("story.replayShort") if seen else I18n.t("story.locked"),
			_start_replay.bind(story_id))
		open.disabled = not seen
		SmaKit.set_small_font(open, 10)
		open.custom_minimum_size.x = 58
		row.add_child(open)
		_catalog_box.add_child(row)


func _update_flags() -> void:
	SmaKit.clear_children(_flags_box)
	var flags: Dictionary = game.narrative.flags
	var shown := 0
	for key in DECISION_FLAGS:
		if not flags.has(key):
			continue
		shown += 1
		var raw_val := str(flags[key])
		var label_key := "story.decision.%s" % key
		var val_key := "story.decision.%s.%s" % [key, raw_val]
		var label_text: String = I18n.t(label_key) if I18n.has_key(label_key) else key
		var val_text: String = I18n.t(val_key) if I18n.has_key(val_key) else raw_val
		_flags_box.add_child(SmaKit.data_row([label_text, val_text],
			[1.1, 1.1], [SmaUiTheme.MUTED, SmaUiTheme.ACCENT],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT]))
	if shown == 0:
		_flags_box.add_child(SmaKit.muted(I18n.t("story.no_flags")))


func _update_characters() -> void:
	SmaKit.clear_children(_characters_box)
	var grid := GridContainer.new()
	grid.columns = 1 if _mobile_layout else 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	for char_id in CHARACTER_ORDER:
		var info: Dictionary = game.narrative.characters.get(char_id, {})
		var item := PanelContainer.new()
		item.add_theme_stylebox_override("panel", SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.BORDER, 8, false))
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hbox := SmaKit.hbox(10)
		item.add_child(hbox)
		var portrait_path := String(info.get("portrait", ""))
		if SmaUiTheme.is_pixel():
			var px_path := String(info.get("pixelPortrait", "res://assets/portraits/pixel/%s.png" % char_id))
			if ResourceLoader.exists(px_path):
				portrait_path = px_path
		if portrait_path != "" and ResourceLoader.exists(portrait_path):
			var tex := load(portrait_path) as Texture2D
			if tex != null:
				var rect := TextureRect.new()
				rect.texture = tex
				rect.custom_minimum_size = Vector2(96, 128) if SmaUiTheme.is_pixel() else Vector2(48, 64)
				rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if SmaUiTheme.is_pixel() \
					else CanvasItem.TEXTURE_FILTER_LINEAR
				hbox.add_child(rect)
		var meta := SmaKit.vbox(2)
		var accent := SmaUiTheme.ACCENT
		var hex := String(info.get("color", ""))
		if hex != "" and Color.html_is_valid(hex):
			accent = Color.html(hex)
		meta.add_child(SmaKit.label(I18n.t("story.char.%s.name" % char_id), 13, accent))
		var role := SmaKit.caption(I18n.t("story.char.%s.role" % char_id))
		meta.add_child(role)
		var bio := SmaKit.muted(I18n.t("story.char.%s.bio" % char_id), 11)
		bio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		meta.add_child(bio)
		hbox.add_child(meta)
		grid.add_child(item)
	_characters_box.add_child(grid)


func _update_history() -> void:
	SmaKit.clear_children(_history_box)
	var history: Array = game.narrative.history
	if history.is_empty():
		_history_box.add_child(SmaKit.muted(I18n.t("story.no_history")))
		return
	var start := maxi(0, history.size() - 16)
	for index in range(history.size() - 1, start - 1, -1):
		var entry: Dictionary = history[index]
		var story_id := String(entry.get("story", ""))
		var title := story_id
		if game.narrative.stories.has(story_id) and game.narrative.stories[story_id].has("title"):
			title = game.localize(game.narrative.stories[story_id]["title"])
		var kind := String(entry.get("kind", ""))
		var kind_key := "story.kind_%s" % kind
		var kind_label := I18n.t(kind_key) if I18n.has_key(kind_key) else kind
		_history_box.add_child(SmaKit.data_row([
			"T%s" % str(entry.get("day", 0)), title, kind_label,
		], [0.5, 1.8, 0.9], [SmaUiTheme.MUTED, SmaUiTheme.TEXT, SmaUiTheme.ACCENT],
			[HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT]))


func _advance() -> void:
	if game.narrative.is_active():
		game.narrative.advance()


func _start_replay(story_id: String) -> void:
	if not game.narrative.is_active():
		game.narrative.start_replay(story_id)


func _replay() -> void:
	_start_replay("opening")
