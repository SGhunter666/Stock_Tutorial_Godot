extends "res://tests/staging_fixture_v25.gd"

const Gap := SmaOpeningGap.Stage
const Mods := preload("res://core/challenge_modifiers.gd")


func run(root: SmaMain, prefix: String, capture := Callable()) -> void:
	main = root
	tag = prefix
	shot = capture
	Game.legacy = SmaEndgame.create_legacy()
	Game.set_pixel_office_mode("auto")
	for unlocked in [false,true]:
		Game.legacy.cycle = int(unlocked)
		if is_instance_valid(main._start_overlay): main._start_overlay.hide()
		main._show_start_overlay()
		main.open_start_setup()
		var form := main._start_card
		var toggle := form.find_child("ChallengeModifiersToggle",true,false) as Button
		var drawer := form.find_child("ChallengeModifiersBox",true,false) as Control
		if drawer.visible: failures.append(tag+"drawer initially expanded")
		toggle.button_pressed = true
		await settle()
		var options: Array = []
		for id in Mods.ids():
			var opt := drawer.find_child("Modifier_"+id,true,false) as Button
			if opt.disabled == unlocked: failures.append(tag+"unlock "+id)
			options.append(opt)
			if unlocked and id in ["double_gap","iron_drawdown"]: opt.button_pressed = true
		var reward := drawer.find_child("ModifierReward",true,false) as Label
		if unlocked and not "1.50" in reward.text: failures.append(tag+"reward")
		var start := form.find_child("StartNewCareer",true,false) as Button
		await settle()
		await frame("title_modifiers" if unlocked else "title_preview",[toggle,reward,start]+options)
		if unlocked: start.pressed.emit()
	if not Game.started or not Game.has_modifier("iron_drawdown") or not Game.has_modifier("double_gap"):
		failures.append(tag+"new career modifiers")
		return
	for i in 4:
		if Game.is_cutscene_active(): Game.skip_cutscene()
	Craft._seek("")
	Game.set_paused(true)
	if Game.exchange.state.presetMutators != Game.fund.presetMutators or Game.fund.presetMutators != Game.mandate.presetMutators:
		failures.append(tag+"ledger rules")
	var decoded := Game._decode_save(SmaSaveService.read(Game.save_path))
	if decoded.is_empty() or decoded.career.activeModifiers != Game.career.activeModifiers:
		failures.append(tag+"modifier save")
	Game.intro.complete = true
	Game.opening_gap = SmaOpeningGap.start("")
	main.navigate("opening_gap",true)
	var gap: SmaOpeningGapScreen = main._screens.opening_gap
	for stage in 5:
		if stage != Gap.DECIDED:
			await settle()
			var banner := gap.find_child("GapStageBanner",true,false) as TextureRect
			var cast := gap.find_child("GapCastStrip",true,false)
			var name: String = ["0920","0930","","1015","closed"][stage]
			var who: String = ["lin_lan","chen_xi","","gu_yan","lin_lan"][stage]
			var texture := "morning_commute.png" if stage == 0 else "floor_entrance.png"
			if not banner or not banner.texture or not banner.texture.resource_path.ends_with(texture) or not cast or not cast.find_child("Portrait_"+who,true,false):
				failures.append(tag+"gap cast "+name)
			var controls := [banner,cast,gap.find_child("GapDrawdownBar",true,false),gap._focus]
			if stage == Gap.CLOSED: controls.append(gap.find_child("GapSeal",true,false))
			await frame("opening_gap_"+name,controls)
		if stage < Gap.CLOSED and not Game.apply_opening_gap(0,stage,"confirm" if stage == Gap.OPEN else "advance","buy"):
			failures.append(tag+"gap action "+str(stage))
	main.navigate("dashboard",true)
	await settle()
	for spec in [["promotion","promotion",{"rank":5}],
			["fund","fund_launch",{"name":I18n.t("app.title"),"initialAum":5000000.0,"anchor":I18n.t("story.char.wang.name")}],
			["season","season_award",{"annual":true,"season":4,"rank":1,"totalPeers":12,"badges":["gold_podium","iron_shield","lp_choice"],"walletPrize":12000.0,"trustDelta":6}]]:
		var paused: bool = spec[0] != "promotion"
		Game.set_paused(paused)
		var dialog := SmaMilestoneCeremonyDialog.open_on(main,spec[1],spec[2])
		await settle()
		var panel := dialog.find_child("DialogPanel",true,false) as Control
		var accept := dialog.find_child("CeremonyAccept",true,false) as Button
		var portraits := dialog.find_children("Portrait_*","TextureRect",true,false)
		if not Game.paused or portraits.size()!=2 or not main.get_global_rect().encloses(panel.get_global_rect()):
			failures.append(tag+"ceremony "+spec[0])
		await frame("ceremony_"+spec[0],[accept,dialog.find_child("CeremonySeal",true,false)]+portraits)
		accept.pressed.emit()
		await settle()
		if is_instance_valid(dialog) or Game.paused!=paused: failures.append(tag+"pause restoration")
	Game.set_paused(true)
	main.navigate("flash_trainer",true)
	var flash: SmaFlashTrainerScreen = main._screens.flash_trainer
	flash._start_new_round()
	var ret := float(flash._round.rawReturnPct)
	flash._choose("pass" if absf(ret)<=0.35 else ("long" if ret>0 else "short"))
	if flash._phase=="animating": flash._finish_reveal_now()
	await settle()
	var coach := flash.find_child("FlashCoachStrip",true,false)
	if not coach or not coach.find_child("FlashSeal",true,false): failures.append(tag+"flash seal")
	await frame("flash_coach",[coach,flash._next_btn])
	main.navigate("drill",true)
	var drill: SmaDrillScreen = main._screens.drill
	drill.open_drill("stop_discipline")
	await settle()
	await frame("drill_coach",[drill.find_child("DrillCoachStrip",true,false)])
	drill._choose(SmaScenarioDrills.DRILLS.stop_discipline.choices[0])
	for i in 12:
		if not drill._run.done: drill._next()
	await settle()
	await frame("drill_result",[drill.find_child("DrillCoachStrip",true,false),drill.find_child("DrillSeal",true,false)])
	Game.legacy.unlockedModifierSeals = Mods.MODIFIERS.keys()+Mods.TIERS
	Game.legacy.unlockedEraMedals = SmaEndgame.ERA_MEDALS.keys()
	Game.legacy.unlockedEndings = SmaEndgame.ending_ids()
	Game.legacy.totalTrophies = 9
	Game.celebrate_day = Game.get_day()
	Game.set_pixel_office_mode("expanded")
	main.navigate("dashboard",true)
	main._sync_compact_layout()
	await settle()
	var wall := main._office_banner
	await frame("floor_trophy_wall",[wall])
	var click := InputEventMouseButton.new()
	click.position = Vector2(wall.size.x-45,12) if wall.size.x<840 else Vector2(24,80)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	wall._gui_input(click)
	await settle()
	var legacy := main.find_child("LegacyWall",true,false)
	if not legacy:
		failures.append(tag+"honors hotspot")
	else:
		await frame("honors",[legacy])
		legacy.find_child("WallCompass",true,false).pressed.emit()
		await settle()
		var seals := main._screens.story.find_child("ModifierSeals",true,false) as Control
		if not seals or not seals.is_visible_in_tree() or seals.get_child_count()!=7:
			failures.append(tag+"seals")
	Game.set_pixel_office_mode("auto")
	main.navigate("dashboard",true)


func suffix() -> String:
	return "_v26"
