extends "res://tests/test_base.gd"


class EraHost:
	var preset := "standard"
	var locale := "zh_CN"

	func current_preset_id() -> String:
		return preset

	func localize(value: Variant) -> String:
		return value.get(locale,"") if value is Dictionary else str(value)


func run() -> void:
	var service := SmaStoryService.new()
	var host := EraHost.new()
	service.setup(host)
	check(service.load_content(),"story manifest")
	for name in ["ch2_old_fund_rumor","ch3_storm_gathering","black_friday","ch4_aftermath_verdict","graduation","graduation_unfunded","epilogue"]:
		var found := 0
		for node in service.stories[name].nodes.values():
			if not node.get("text_by_flag",[]).any(func(v): return v.condition.has("preset_id")): continue
			found += 1
			for lang in ["zh_CN","en"]:
				host.locale = lang
				var distinct := {}
				for id in SmaPresets.CAREER_PRESETS:
					host.preset = id
					var line := service._node_text(node)
					if id=="standard": eq(line,node.text[lang],"default "+name)
					check(not line.is_empty() and not distinct.has(line),name+" "+id+" "+lang)
					distinct[line] = true
				eq(distinct.size(),6,"era variants")
		check(found>= (2 if name=="black_friday" else 1),"era coverage "+name)
	var archive := SmaEndgame.normalize_legacy({"runs":[{"presetId":"high_rates"}],
		"hallOfFame":[{"presetId":"bootstrap"},{}],"bonds":{"completedStories":["lin_lan_partner_talk","bad"]}})
	eq(archive.unlockedEraMedals.size(),3,"migrate old runs")
	eq(archive.unlockedCharacterCgs,["lin_lan"],"retroactive CG")
	for id in SmaPresets.CAREER_PRESETS:
		eq(SmaEndgame.ERA_MEDALS[id].id,id,"medal id")
		SmaEndgame.record_run(archive,{"presetId":id})
	var restored := SmaEndgame.normalize_legacy(JSON.parse_string(JSON.stringify(archive)))
	eq(restored.unlockedEraMedals.size(),6,"all medals survive")
	eq(restored.unlockedCharacterCgs,archive.unlockedCharacterCgs,"CG preserved")
	eq(restored.eraMedals.size(),6,"unique awards")
	var ctx := {"lead":true,"index":-1.5,"client":true,"rivals":{"gu_yan":{"todayPct":8.4},"chen_xi":{"todayPct":2.4}}}
	for i in 4:
		var t := 12.0*i+4.5
		var plan := SmaFloorDirector.active_stroll(ctx,t)
		eq(plan.id,["lin_lan","gu_yan","wang","lao_chen"][i],"visit")
		eq(plan,SmaFloorDirector.active_stroll(ctx,t),"repeatable")
		check(plan.visiting and plan.progress==1.0,"destination")
		check(SmaFloorDirector.active_stroll(ctx.merged({"reducedMotion":true}),t).is_empty(),"reduced")
	var tags := SmaFloorDirector.overhead_tags(ctx)
	eq(tags.gu_yan.key,"rally","Gu rally")
	eq(tags.chen_xi.key,"alpha","Chen alpha")
	eq(tags.lao_chen.key,"tea","tea break")
	ctx.margin = true
	check(SmaFloorDirector.active_stroll(ctx,16).is_empty(),"slump")
	tags = SmaFloorDirector.overhead_tags(ctx,{"cue":"bot","pnl":131.4})
	eq(tags.gu_yan.key,"call","margin")
	eq(tags.chen_xi.key,"bot","bot profit")
	eq(SmaFloorDirector.actor_dialogue("gu_yan",ctx.merged({"presetId":"whipsaw"})),"floor.line.margin","margin priority")
