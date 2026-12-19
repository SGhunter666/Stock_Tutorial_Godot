## Shared by the renderer and headless integration. Capture the actual scroll
## positions and tabs needed to see each feature, including the phone ticket.
extends "res://tests/staging_fixture_v25.gd"

const RESEARCH := {
	"earnings":"EarningsCoachStrip", "macro":"MacroCoachStrip",
	"options":"OptionsCoachStrip", "history":"HistoryCoachStrip",
}
var mobile := false


func _focus(item: Control, inset := 10.0) -> void:
	if not item: return
	var parent := item.get_parent()
	while parent and parent != main:
		if parent is ScrollContainer and parent.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			parent.scroll_vertical += roundi(item.global_position.y - parent.global_position.y - inset)
			await settle()
		parent = parent.get_parent()


func _inspect(id: String, items: Array) -> void:
	var bounds := Rect2(Vector2.ZERO, main.size)
	var seen: Array[Control] = []
	for item: Control in items:
		if not item or not item.is_visible_in_tree():
			failures.append(tag + id + " missing/hidden control")
			continue
		var clip := bounds
		var parent := item.get_parent()
		while parent and parent != main:
			if parent is Control and parent.clip_contents:
				clip = clip.intersection(parent.get_global_rect())
			parent = parent.get_parent()
		var rect := item.get_global_rect()
		if not clip.grow(1).encloses(rect) or not rect.has_area():
			failures.append("%s%s clipped %s %s in %s" % [tag,id,item.name,rect,clip])
		for other in seen:
			if not other.is_ancestor_of(item) and not item.is_ancestor_of(other) and rect.intersects(other.get_global_rect()):
				failures.append("%s%s overlap %s / %s" % [tag,id,item.name,other.name])
		seen.append(item)
		if item is Label and item.get_visible_line_count() < item.get_line_count():
			failures.append(tag + id + " incomplete " + str(item.name))
		if item is TextureRect and not item.texture:
			failures.append(tag + id + " missing texture " + str(item.name))


func _capture(id: String, controls: Array) -> void:
	if not mobile and main._topbar.size.y > 68:
		failures.append(tag + id + " top bar wrapped")
	_inspect(id, controls)
	if shot.is_valid(): await shot.call("v29_" + id)


func _page(screen: String, id: String, keys: Array, focus := false) -> void:
	main.navigate(screen, true)
	await settle()
	var controls := []
	for key in keys:
		controls.append(main._screens[screen].find_child(key,true,false))
	if focus: await _focus(controls[0])
	await _capture(id, controls)


func run(root: SmaMain, prefix: String, capture := Callable()) -> void:
	main = root
	tag = prefix
	shot = capture
	mobile = prefix.begins_with("390_")
	Game.set_pixel_office_mode("auto")
	Game.new_game(Game.DEFAULT_SEED, Game.START_CASH, false, "standard", SmaChallengeModifiers.ids())
	if is_instance_valid(main._start_overlay): main._start_overlay.hide()
	for i in 4:
		if Game.is_cutscene_active(): Game.skip_cutscene()
	Craft._seek("")
	Game.set_paused(true)
	Game.intro.complete = true
	Game.career.rank = 5
	Game.exchange.state.dayIndex = 72
	if not Game.academy_is_tool_unlocked("options.trade") or Game.get_day() < SmaAcademy.MULTIASSET_UNLOCK_DAY:
		failures.append(tag + "research desk still locked")
	Game.narrative.seen.epilogue = true
	SmaSeasonTwo.advance_day(Game.career, 72, Game.get_equity(), Game.exchange.state, Game.wallet, true)
	main._sync_compact_layout()
	await settle()
	await _fund()
	await _page("career", "career_dossier", ["CareerDossierCard","Portrait_protagonist","CareerRankBar","CareerCoachStrip"])
	var career := main._screens.career as Control
	var rank_bar := career.find_child("CareerRankBar",true,false) as Control
	var coach := career.find_child("CareerCoachStrip",true,false) as Control
	if rank_bar and coach:
		var progress := Game.career_progress()
		var required: Array = progress.requirements
		var done := required.filter(func(item): return item.done).size()
		var line := I18n.t("career.coach.climb", {"done":done,"total":required.size()})
		if coach.get_child(1).get_child(1).text != line or not is_equal_approx(
				rank_bar.get_child(0).anchor_right, float(done)/required.size()):
			failures.append(tag+"career dossier inconsistent with promotion requirements")
	SmaAcademy.ensure_unit(Game.academy, "u1").completed = true
	main.navigate("academy",true)
	main._screens.academy._select_unit("u1")
	await settle()
	var academy: SmaAcademyScreen = main._screens.academy
	await _capture("academy_mentor",[academy.find_child("AcademyMentorStrip",true,false),
		academy.find_child("AcademyUnitSeal",true,false)])
	await _page("portfolio", "portfolio_risk", ["PortfolioRiskCard","PortfolioRiskBar","PortfolioRiskStrip"],true)
	await _page("market", "market_brief", ["MarketBriefStrip"])
	await _trade()
	for screen in RESEARCH:
		await _page(screen, "research_desk" + ("" if screen == "earnings" else "_" + screen), [RESEARCH[screen]])
	await _stills()
	await _apex()
	Game.set_pixel_office_mode("auto")
	await _page("settings", "settings_audio", ["AudioSettings","masterVolume","musicVolume","sfxVolume","ambientVolume","ambientVolumeValue"],true)
	var slider := main._screens.settings.find_child("ambientVolume",true,false) as HSlider
	if slider:
		var value_label := slider.get_parent().get_node("ambientVolumeValue") as Label
		if absf(slider.get_global_rect().get_center().y - value_label.get_global_rect().get_center().y) > 2:
			failures.append(tag + "ambient percentage misaligned")
		var initial := slider.value
		for value in [0.0, 1.0, initial]:
			slider.value = value
			if not is_equal_approx(float(Game.settings.ambientVolume), value):
				failures.append(tag + "ambient slider did not apply")
	main.navigate("dashboard",true)


func _fund() -> void:
	main.navigate("fund", true)
	await settle()
	var page: SmaFundScreen = main._screens.fund
	var accept := page.find_child("S2AcceptRivalDuel",true,false) as Button
	if not accept:
		failures.append(tag+"missing rival challenge")
		return
	accept.pressed.emit()
	await settle()
	var brief := page.find_child("FundPartnerBrief",true,false) as Control
	var card := page.find_child("Season2CommandCard",true,false) as Control
	if not card:
		failures.append(tag+"missing command card")
		return
	var act := card.find_child("Season2Act",true,false)
	if not act or act.get_child(0).get_line_count() != 1:
		failures.append(tag+"wrapped season badge")
	var lead := card.find_child("S2RivalLeadBar",true,false) as Control
	var pitch := card.find_children("S2PitchChoice_*","Button",true,false)
	var attack := card.find_children("S2AttackChoice_*","Button",true,false)
	if pitch.size()!=3 or attack.size()!=3:
		failures.append(tag+"missing responses")
		return
	if mobile:
		await _focus(brief)
		await _capture("fund_s2",[brief,card.get_child(0).get_child(0),lead])
		await _focus(card)
		if card.size.y > page._scroll.size.y:
			await _focus(card.get_child(0).get_child(pitch.front().get_parent().get_index()-1))
			await _capture("fund_s2_pitch",pitch)
			await _focus(card.get_child(0).get_child(attack.front().get_parent().get_index()-1))
			await _capture("fund_s2_attack",attack)
		else:
			await _capture("fund_s2_command",[card,lead]+pitch+attack)
	elif card.get_global_rect().end.y > page._scroll.get_global_rect().end.y:
		await _focus(brief)
	if not mobile:
		await _capture("fund_s2",[brief,card,lead]+pitch+attack)


func _trade() -> void:
	var state: Dictionary = Game.exchange.state
	state.news.append({"ticker":Game.selected_ticker, "day":Game.get_day(), "pct":3.2, "template":"openingEarningsPreview"})
	state.newsSeq = int(state.get("newsSeq",0)) + 1
	main.navigate("trade", true)
	var page: SmaTradeScreen = main._screens.trade
	page._select_mobile_tab("order")
	await settle()
	var toggle := page.find_child("TradeChartRulerBtn",true,false) as Button
	if not toggle:
		failures.append(tag+"missing trade ruler")
		return
	toggle.button_pressed = true
	await settle()
	var ruler := page.find_child("TradeRiskRuler",true,false) as Label
	if not ruler or ruler.text.is_empty() or page._chart.rr_plan.get("rrRatio",0) != 2.0:
		failures.append(tag+"missing 1:2 plan")
	if not mobile: _inspect("first screen",[page._submit_button])
	await _focus(page._qty.get_parent(), 4)
	_inspect("ticket",[page._qty])
	if mobile:
		await _capture("trade_order",[ruler,toggle,page._submit_button])
		page._select_mobile_tab("chart")
		await settle()
		await _focus(page._chart, 40)
		await _capture("trade_band",[page._chart])
	else:
		await _capture("trade_band",[page._chart,ruler,toggle,page._submit_button])
	page._select_mobile_tab("positions")
	await settle()
	var pulse := page.find_child("TradeCatalystPulse",true,false) as Control
	await _focus(page.find_child("TradeTickerNewsCard",true,false), 5)
	await _capture("trade_catalyst",[pulse])
	toggle.button_pressed = false
	page._select_mobile_tab("order")


func _stills() -> void:
	main.navigate("story",true)
	for spec in [["s2_rival_fund_launch","rival","s2_rival_challenge"],["s2_apex_summit","summit","s2_sovereign_summit"]]:
		if not Craft.visit(spec[0],"1"):
			failures.append(tag + spec[0] + " unreachable")
			continue
		await settle()
		var dlg := main._dialogue
		if not dlg._cg.texture or not dlg._cg.texture.resource_path.ends_with(spec[2] + ".png"):
			failures.append(tag + spec[0] + " wrong still")
		await _capture("s2_cg_" + spec[1],[dlg._cg,dlg._speaker,dlg._text,dlg._continue])
		Craft._seek("")
	SmaEndgame.restore_season2_cgs(Game.legacy, ["s2_rival_fund_launch","s2_apex_summit"])
	main.navigate("story",true)
	main._screens.story.select_tab("gallery")
	await settle()
	var album := main._screens.story.find_child("Season2Album",true,false) as Control
	await _focus(album)
	var thumbs := album.find_children("Thumbnail","TextureRect",true,false)
	if thumbs.size()!=2 or not "2 / 2" in album.get_child(0).text: failures.append(tag+"incomplete album")
	await _capture("s2_gallery",[album]+thumbs)


func _apex() -> void:
	SmaSeasonTwo.ensure_state(Game.career).apexCompleted = true
	Game.set_pixel_office_mode("expanded")
	main.navigate("dashboard",true)
	main._sync_compact_layout()
	await settle()
	if main._office_banner._tier()!=4: failures.append(tag+"expected Tier 4")
	await _capture("tier4_floor",[main._office_banner])
	# Give the certificate a non-flat sample history for the chart audit.
	var history: Array = Game.exchange.state.account.equityHistory
	var original_size := history.size()
	for day in 72:
		var equity := 98000.0 + 27.0 * day + sin(day * 0.35) * 480.0 + sin(day * 1.1) * 160.0
		history.append({"day":day, "equity":equity})
	var poster := SmaReportPoster.new()
	main.add_child(poster)
	poster.setup(Game)
	await settle()
	if not poster.report_data.seasonTwoApex or not poster.report_data.graduated:
		failures.append(tag+"missing graduation or apex")
	await _capture("poster_apex",[poster._poster_card,poster.find_child("PosterLegacyHonors",true,false),poster._status_label])
	poster.queue_free()
	history.resize(original_size)
	await settle()
