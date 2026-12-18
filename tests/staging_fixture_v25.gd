extends RefCounted

const Craft := preload("res://tests/narrative_fixture_v24.gd")
const BF := SmaBlackFriday.Stage
const SCENES := {
	"ch1_wang_enters":"2", "rival_margin_call":"voice",
	"ch3_protagonist_past":"phone", "ch4_aftermath_verdict":"4",
}
var failures: Array[String] = []
var main: SmaMain
var shot: Callable
var tag := ""


func settle() -> void:
	main._clear_toasts()
	for i in 6:
		await main.get_tree().process_frame


func frame(id: String, controls: Array) -> void:
	var bounds := Rect2(Vector2.ZERO,main.size)
	var prior: Array[Rect2] = []
	for item: Control in controls:
		if not item or not item.is_visible_in_tree():
			failures.append(tag+id+" hidden control")
			continue
		var rect := item.get_global_rect()
		if not bounds.grow(1).encloses(rect) or not rect.has_area():
			failures.append("%s%s clipped %s %s" % [tag,id,item.name,rect])
		for box in prior:
			if box.intersects(rect):
				failures.append("%s%s overlap %s %s" % [tag,id,box,rect])
		prior.append(rect)
	if shot.is_valid():
		await shot.call(id+suffix())


func run(root: SmaMain, prefix: String, capture := Callable()) -> void:
	main = root
	tag = prefix
	shot = capture
	main._show_start_overlay()
	await settle()
	var overlay := main._start_overlay
	var form := overlay.find_child("StartSetupView",true,false)
	var landing := overlay.find_child("StartTitleView",true,false)
	var open := overlay.find_child("StartOpenSetup",true,false)
	if form.visible or not landing.visible: failures.append(tag+"initial title")
	await frame("title_landing",[main._start_continue,open,overlay.find_child("StartSummary",true,false)])
	open.pressed.emit()
	await settle()
	if not form.visible or landing.visible: failures.append(tag+"setup entry")
	var picker := form.find_child("StartOriginPicker",true,false)
	var eras := form.find_child("StartPreset",true,false) as OptionButton
	if picker.get_child_count()!=3 or eras.item_count!=6: failures.append(tag+"setup counts")
	for i in [1,2,0]:
		var btn := picker.get_child(i) as Button
		btn.button_pressed = true
		btn.pressed.emit()
		if Game.selected_origin != SmaProtagonist.ORIGINS[i]: failures.append(tag+"origin")
	for i in [1,2,3,4,5,0]:
		eras.select(i)
		eras.item_selected.emit(i)
		if main._career_preset != Game.CAREER_PRESETS.keys()[i]: failures.append(tag+"era")
	var back := form.find_child("StartBackToTitle",true,false)
	var enter := form.find_child("StartNewCareer",true,false)
	await settle()
	await frame("title_setup",[back,enter,picker,eras,form.find_child("OriginTrait",true,false)])
	back.pressed.emit()
	if not landing.visible or form.visible: failures.append(tag+"back")
	open.pressed.emit()
	enter.pressed.emit()
	if not Game.started or overlay.visible or (not Game.is_cutscene_active() and not Game.narrative.is_active()):
		failures.append(tag+"start")
		return
	for i in 4:
		if Game.is_cutscene_active(): Game.skip_cutscene()
	Craft._seek("")
	Game.set_paused(true)
	for id in SCENES:
		if not Craft.visit(id,SCENES[id]):
			failures.append(tag+"unreachable "+id)
			continue
		await settle()
		var dlg := main._dialogue
		var still := SmaProtagonist.main_still(id)
		if not dlg._cg.texture or dlg._cg.texture.resource_path != SmaProtagonist.main_cg(still):
			failures.append(tag+"plate "+id)
		await frame("dialogue_main_cg_"+still.trim_prefix("main_"),[dlg._cg,dlg._speaker,dlg._text,dlg._continue])
	Craft._seek("")
	main.navigate("story",true)
	var page: SmaStoryScreen = main._screens.story
	page.select_tab("gallery")
	await settle()
	var sc := page.get_child(0) as ScrollContainer
	# Wrapped film descriptions above the album can reflow after a theme switch.
	for attempt in 3:
		sc.scroll_vertical = roundi(page._chronicle.position.y)
		await settle()
		if absf(sc.scroll_vertical - page._chronicle.position.y) <= 1.0:
			break
	if not sc.get_global_rect().grow(1).encloses(page._chronicle.get_global_rect()):
		failures.append("%salbum %s outside scroll viewport %s" % [tag,page._chronicle.get_global_rect(),sc.get_global_rect()])
	var thumbs := page._chronicle.find_children("Thumbnail","TextureRect",true,false)
	if thumbs.size()!=4 or Game.legacy.unlockedMainCgs.size()!=4: failures.append(tag+"album count")
	for thumb in thumbs:
		if not thumb.texture: failures.append(tag+"missing thumbnail")
	await frame("gallery_main_cgs",[page._chronicle.get_child(0)]+thumbs)
	page._chronicle.find_child("ViewCG",true,false).pressed.emit()
	await settle()
	if not page._viewer or not page._viewer.find_child("Plate",true,false).texture:
		failures.append(tag+"still viewer")
	page._close_cg()
	Game.narrative.seen.erase("ch1_wang_enters")
	page._chronicle.find_child("Replay",true,false).pressed.emit()
	if not Game.narrative.replay_mode: failures.append(tag+"cross-save replay")
	Craft._seek("")
	if Game.narrative.seen.has("ch1_wang_enters"): failures.append(tag+"replay changed history")
	if not Game.start_rival_duel("gu_yan").ok: failures.append(tag+"start duel")
	main.navigate("challenges",true)
	await settle()
	var duel := main._screens.challenges.find_child("DuelVsHeader",true,false) as Control
	if not duel or duel.find_children("Portrait_*","TextureRect",true,false).size()!=2 or not duel.find_child("LeadBar",true,false):
		failures.append(tag+"duel cast")
	await frame("duel_vs",[duel])
	Game.narrative.seen.black_friday = true
	Game.black_friday = SmaBlackFriday.start("high" if I18n.locale=="zh_CN" else "low")
	main.navigate("black_friday",true)
	var screen: SmaBlackFridayScreen = main._screens.black_friday
	var actions := ["advance","confirm_open","advance","confirm_crunch","advance"]
	for i in 6:
		if i in [BF.BRIEFING,BF.OPEN_0930,BF.CRUNCH_1100,BF.CLOSED]:
			screen.refresh("stage")
			await settle()
			var stage := screen.find_child("BfCrisisStage",true,false) as TextureRect
			var cast := screen.find_child("BfCastStrip",true,false) as Control
			if not stage or not stage.texture or not stage.texture.resource_path.ends_with("storm_crash.png"):
				failures.append(tag+"storm plate")
			if not cast or not cast.find_child("Portrait_*",true,false): failures.append(tag+"cast")
			var items := [stage,cast,screen.find_child("LiquidityPressure",true,false)]
			if i in [BF.OPEN_0930,BF.CRUNCH_1100]: items.append(screen._focus)
			await frame("black_friday_"+["0920","0930","","1100","","1500"][i],items)
		if i<5:
			Game.black_friday = SmaBlackFriday.transition(Game.black_friday,0,i,actions[i],"protect")
	main.navigate("dashboard",true)


func suffix() -> String:
	return "_v25"
