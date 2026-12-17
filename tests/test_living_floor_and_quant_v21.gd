extends "res://tests/test_base.gd"


func run() -> void:
	var zh: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://locales/zh_CN.json"))
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://locales/en.json"))
	for key in zh:
		if key.get_slice(".",0) not in ["chip","floor","report"]: continue
		check(en.has(key), "missing translation "+key)
		for value in [zh[key],en.get(key,"")]:
			var clean := true
			for i in value.length():
				if value.unicode_at(i)>0xffff or value.unicode_at(i) in [0xfe0f,0x26a0,0x26a1]:
					clean = false
			check(clean,"unsafe glyph "+key)
	eq(SmaFloorDirector.CAST.size(),8,"eight seats")
	for id in SmaFloorDirector.CAST:
		var palette: Array = SmaFloorDirector.CAST[id]
		check(not palette[0].is_empty() and palette.size()==4,"seat metadata")
		for color in palette.slice(1): check(color.is_valid_html_color(),"seat palette")
	for chapter in range(1,5):
		var ctx := {"chapter":chapter,"day":chapter-1,"client":chapter>=2}
		var floor_state := SmaFloorDirector.direct(ctx)
		eq(floor_state,SmaFloorDirector.direct(ctx),"deterministic cast")
		eq(floor_state.actors.size(),5 if chapter==1 else 8,"chapter presence")
	var book := {"equity":10000}
	for row in [[{"action":"buy"},"typing"],[{"realized":500},"cheer"],
			[{"realized":-40,"stopTriggered":true},"inspect"],[{"realized":-600},"sweat"]]:
		eq(SmaFloorDirector.react_to_event(row[0],book).poses.protagonist[0],row[1],"trade pose")
	var state := SmaFloorDirector.direct({"mood":"tilted","index":-2,"rivals":{
		"gu_yan":{"todayPct":2.5},"chen_xi":{"todayPct":2}}})
	eq(state.actors.gu_yan.pose,"brag","rival lead")
	eq(state.actors.protagonist.pose,"tilt","tilted desk")
	eq(state.actors.chen_xi.emote,"alpha","quant lead")
	eq(state.actors.lao_chen.emote,"tea","calm in storm")
	var gu: Dictionary = SmaFloorDirector.direct({"reflecting":true}).actors.gu_yan
	check(gu.pose=="slump" and gu.emote=="cloud","margin call reaction")
	var skit := SmaFloorDirector.select_micro_skit(state,[])
	eq(skit.beats.size(),2,"two beats")
	check(SmaFloorDirector.select_micro_skit(state,[skit.id],skit.id).is_empty(),"once per day")
	for id in SmaFloorDirector.SKITS:
		for beat in 2:
			var key := "floor.skit.%s.%d" % [id,beat]
			check(zh.has(key) and en.has(key),"two languages "+key)
	_quant(zh,en)


func _quant(zh: Dictionary,en: Dictionary) -> void:
	var ex := SmaExchange.new("living-floor")
	eq(SmaQuantBots.CHIP_META.size(),5,"five chips")
	for key in SmaQuantBots.strategy_ids():
		var meta: Dictionary = SmaQuantBots.CHIP_META[key]
		check(meta.chipColor.is_valid_html_color() and meta.bestRegime!=meta.weakRegime and zh.has("chip."+key) and en.has("chip."+key),"chip "+key)
		var picks := SmaQuant.recommend_targets(ex.state,key)
		eq(picks.size(),3,"three picks "+key)
		eq(picks,SmaQuant.recommend_targets(ex.state,key),"stable picks")
		for pick in picks:
			var firm: Dictionary = ex.state.companies[pick.ticker]
			check(not firm.get("delisted",false) and is_finite(pick.score),"valid stock")
			var peer := []
			if key=="pairs_spread":
				var pair: Dictionary = ex.state.companies[pick.pairTicker]
				check(not pair.get("delisted",false) and pair.company.sector==firm.company.sector and pick.pairTicker!=pick.ticker,"valid pair")
				peer = pair.series.daily
			var result := SmaQuant.chip_preview(firm.series.daily,peer,key,6,"long",{},ex.fee_bps)
			check(result.ok and result.score>=0 and result.score<=100,"preview "+key)
	for row in [[1.6,20,7,"S"],[1.1,9,11,"A"],[0.6,5,14,"B"],[-1,-20,34,"C"]]:
		var checkup := SmaQuant.grade_strategy_check({"sharpe":row[0],"totalReturnPct":row[1],
			"benchmarkReturnPct":8,"maxDrawdownPct":row[2],"trades":5})
		eq(checkup.grade,row[3],"grade "+row[3])
	var deploy := SmaQuantBots.deploy({},"APLA","ma_cross",10000,6,1,0)
	var bot: Dictionary = deploy.bot
	var old := bot.duplicate(true)
	for field in ["xp","level","grade","fundLinked"]: old.erase(field)
	var legacy: Dictionary = SmaQuantBots.normalize_store({"bots":[old]}).bots[0]
	check(legacy.xp==0 and legacy.level==1 and legacy.grade=="" and not legacy.fundLinked,"legacy defaults")
	check(not SmaQuantBots.qualified(legacy),"no early link")
	bot.grade = "A"
	check(SmaQuantBots.qualified(bot),"A link")
	bot.fundLinked = true
	for day in 5:
		SmaQuantBots._record_execution(bot,{"order":{"filledQty":10,"avgPrice":100}},day,"buy","entry")
		var before := int(bot.xp)
		var closing := {"order":{"filledQty":5,"avgPrice":97 if day==0 else 102}}
		var reason := "stop_loss" if day==0 else "exit"
		SmaQuantBots._record_execution(bot,closing,day,"sell",reason)
		eq(bot.xp,before,"partial stays open")
		SmaQuantBots._record_execution(bot,closing,day,"sell",reason)
		eq(bot.xp,35+day*65,"round trip XP")
		eq(bot.level,[1,2,2,2,3][day],"level threshold")
	var saved: Dictionary = JSON.parse_string(JSON.stringify({"version":1,"quantBots":deploy.store}))
	var restored: Dictionary = SmaQuantBots.normalize_store(saved.quantBots).bots[0]
	check(restored.xp==295 and restored.level==3 and restored.grade=="A" and restored.fundLinked and restored.maxBudget==60000,"level save")
	var fund: Dictionary = SmaFund.setup("Atlas Capital","longOnly","balanced",1000000.0,0.02,0.2,"index",0.0,false,"none",0,"v21",ex.market_index()).fund
	var quotes := {"APLA":ex.quote("APLA")}
	var event := {"ticker":"APLA","botId":1,"strategy":"ma_cross","action":"buy","qty":100000}
	check(SmaFund.mirror_signals(fund,quotes,[event],1,false).ok,"fund mirror")
	check(fund.account.cash>=900000 and fund.account.cash<1000000 and fund.account.trades.back().source=="quant_sleeve","bounded sleeve")
	event.action = "sell"
	check(SmaFund.mirror_signals(fund,quotes,[event],1,false).ok,"close mirror")
	event.action = "short"
	check(not SmaFund.mirror_signals(fund,quotes,[event],1,false).ok,"no shorts")
