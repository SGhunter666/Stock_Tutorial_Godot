extends "res://tests/test_base.gd"


func run() -> void:
	var ex := SmaExchange.new("v22")
	var fund: Dictionary = SmaFund.setup("Atlas Capital","longOnly","balanced",1000000.0,
		0.02,0.2,"index",0.0,false,"none",0,"v22",ex.market_index()).fund
	var client := SmaMandate.create_state()
	SmaMandate.start(client,4)
	var quotes := {"TECH":{"last":100.0,"ask":100.0,"bid":100.0},"MKT":ex.quote("MKT")}
	check(SmaMandate.buy(client.duplicate(true),quotes,"TECH",10,4).ok,"general ETF")
	check(not SmaMandate.ticker_rule("tender_tech_wave","MKT").ok,"look-through sector")
	for mandate in [true,false]:
		var book: Dictionary = (client if mandate else fund).duplicate(true)
		var api = SmaMandate if mandate else SmaFund
		var limit := {"type":"limit","ticker":"TECH","qty":10,"price":90.0,"side":"buy"}
		check(api.submit_pending_order(book,quotes,limit,4).ok,"submit")
		check(api.process_pending_orders(book,quotes,4).is_empty(),"uncrossed")
		book = api.normalize_state(JSON.parse_string(JSON.stringify(book)),4)
		eq(book.pendingOrders.size(),1,"save/load working order")
		var low := {"TECH":{"last":89.0,"ask":89.0,"bid":89.0}}
		var fills: Array = api.process_pending_orders(book,low,5)
		check(fills.size()==1 and fills[0].ok and fills[0].trade.price<=90,"limit")
		var stop := {"type":"stop","ticker":"TECH","qty":10,"price":80.0,"side":"sell"}
		var order: Dictionary = api.submit_pending_order(book,quotes,stop,5)
		check(order.ok and api.cancel_pending_order(book,order.id),"cancel")
		for i in 2: check(api.submit_pending_order(book,quotes,stop,5).ok,"working stop")
		fills = api.process_pending_orders(book,{"TECH":{"last":78.0,"bid":78.0,"ask":78.0}},6)
		check(fills.size()==2 and fills[0].trade.stopTriggered and not fills[1].ok and fills[1].has("error"),"auto cancel stale stop")
		limit.qty = 100000
		check(not api.submit_pending_order(book,quotes,limit,6).ok,"reject cap")
		book.erase("pendingOrders")
		eq(api.normalize_state(book,6).pendingOrders,[],"old book")
	var order := {"type":"limit","ticker":"TECH","qty":200,"price":99.0,"side":"buy"}
	var exhausted := client.duplicate(true)
	check(SmaMandate.submit_pending_order(exhausted,quotes,order,4).ok,"initially compliant")
	exhausted.cash = 100.0
	var rejected := SmaMandate.process_pending_orders(exhausted,{"TECH":{"last":98.0,"ask":98.0}},5)
	check(rejected.size()==1 and not rejected[0].ok and exhausted.pendingOrders.is_empty(),"recheck on cross")
	var short_book := fund.duplicate(true)
	order.side = "short"
	check(SmaFund.submit_pending_order(short_book,quotes,order,1).ok,"working ETF short")
	check(SmaFund.process_pending_orders(short_book,quotes,1)[0].ok,"short filled")
	order.side = "cover"
	order.type = "stop"
	check(SmaFund.submit_pending_order(short_book,quotes,order,1).ok,"protect short")
	check(SmaFund.process_pending_orders(short_book,quotes,1)[0].ok and short_book.account.positions.is_empty(),"protective cover")
	check(SmaFund.short_sell(fund,quotes,"TECH",50,1).ok,"ETF short")
	check(SmaFund.cover(fund,quotes,"TECH",50,1).ok,"ETF cover")
	check(SmaFund.buy(fund,quotes,"TECH",1000,1).ok,"ETF long")
	eq(SmaFund.position_rows(fund.account,quotes)[0].ticker,"TECH","ETF position")
	check(SmaFund.metrics(fund,quotes,ex.market_index(),100,1).nav>990000,"ETF marked")
	for shock in [-10,-20]:
		var sim := SmaHedgeOps.simulate_fund_shock(fund,quotes,shock,0.5)
		check(sim.hedgedDropPct>sim.unhedgedDropPct and sim.savedDollars>0,"hedged stress")
		check(SmaFund.short_sell(fund.duplicate(true),quotes,"MKT",sim.suggestedMktShortShares,1).ok,"executable hedge")
	check(SmaFund.sell(fund,quotes,"TECH",1000,1).ok,"ETF exit")
	_rules(ex,client)


func _rules(ex: SmaExchange, client: Dictionary) -> void:
	var base := SmaPresets.rules("standard")
	for key in SmaPresets.DEFAULTS: eq(base[key],SmaPresets.DEFAULTS[key],key)
	eq(SmaPresets.rules("unknown"),base,"legacy preset fallback")
	eq(SmaPresets.CAREER_PRESETS.size(),6,"preset count")
	var broker := SmaProtagonist.origin_traits("broker_clerk")
	eq(broker.commissionMult*base.feeBps,0.8,"discount")
	var mindset := SmaMindset.create_state()
	mindset.composure = 40
	SmaMindset.apply_action(mindset,"breath",4,false,SmaProtagonist.origin_traits("career_switcher").recoveryMult)
	approx(mindset.composure,57.5,0.01,"recovery")
	var staff := {"staffSkills":{"cooldowns":{"research":4,"macro":4}},
		"cooldownReduction":SmaProtagonist.origin_traits("finance_grad").cooldownReduction}
	eq(SmaStaffSkills.cooldown_remaining(staff,"research",4),4,"research cooldown")
	eq(SmaStaffSkills.cooldown_remaining(staff,"macro",4),6,"macro cooldown")
	var training := SmaAcademy.create_state()
	training.academyXpMult = SmaProtagonist.origin_traits("finance_grad").academyXpMult
	training.reviewXpMult = SmaProtagonist.origin_traits("career_switcher").reviewXpMult
	eq(SmaAcademy.award_xp(training,"quiz:exam",100),115,"graduate quiz")
	eq(SmaAcademy.award_xp(training,"review:1",100),120,"switcher review")
	eq(SmaAcademy.award_xp(training,"review:1",100),0,"idempotent review")
	var rates := ex.state.duplicate()
	rates.presetMutators = SmaPresets.rules("high_rates")
	approx(SmaMacro.snapshot(1,"v22",rates.presetMutators.rateOffset).policyRate-SmaMacro.snapshot(1,"v22").policyRate,3.5,0.0001,"rate")
	check(SmaMargin.live_margin_rate(rates)>SmaMargin.live_margin_rate(ex.state),"debit")
	rates.account = ex.state.account.duplicate(true)
	SmaMargin.accrue_margin_charges(rates)
	check(rates.account.cash>ex.state.account.cash,"idle yield")
	var strict := client.duplicate(true)
	strict.presetMutators = SmaPresets.rules("iron_fiduciary")
	approx(SmaMandate.metrics(strict,{},4).maxDrawdownLimitPct,SmaMandate.metrics(client,{},4).maxDrawdownLimitPct-2,0.001,"tight cap")
	approx(SmaMandate.apply_close(strict,{},14).payout,SmaMandate.apply_close(client,{},14).payout*1.35,0.01,"premium")
	var crisis := {"presetMutators":SmaPresets.rules("crisis_gauntlet")}
	check(SmaMarketEvents.slot_for_day(13,crisis)>SmaMarketEvents.slot_for_day(13),"event rate")
	approx(SmaMarketEvents.shock_multiplier(crisis),1.56,0.001,"shock and gap")
	var bootstrap := SmaPresets.rules("bootstrap")
	eq(SmaOffice.scaled_xp(bootstrap,100),120,"bootstrap xp")
	var wide := SmaExchange.new("v22",100000,1.0,SmaPresets.rules("whipsaw"))
	ex.state.presetMutators = base
	check(wide.intraday_activity().x>ex.intraday_activity().x,"volatility")
	var normal := 0.0
	var swing := 0.0
	for i in 60:
		ex.advance_second()
		wide.advance_second()
		for tk in ["APLA","MSFY","NVDO","TSMX","GOGL"]:
			var anchor := float(ex.state.companies[tk].prevClose)
			normal += pow(ex.state.companies[tk].last/anchor-1,2)
			swing += pow(wide.state.companies[tk].last/anchor-1,2)
	check(swing>normal,"same seed dispersion %.8f vs %.8f"%[swing,normal])
	_story_lore()


class _LoreHost:
	extends RefCounted
	var origin_id := "career_switcher"
	var preset_id := "standard"
	func protagonist_origin() -> String:
		return origin_id
	func current_preset_id() -> String:
		return preset_id
	func localize(v: Variant) -> String:
		return String(v.get("zh_CN", "")) if v is Dictionary else String(v)


func _story_lore() -> void:
	var svc := SmaStoryService.new()
	var host := _LoreHost.new()
	svc.setup(host)
	check(svc.load_content(), "load stories for lore checks")
	var desk_lines := {}
	for pid in SmaPresets.CAREER_PRESETS:
		host.preset_id = pid
		host.origin_id = "career_switcher"
		svc.start_story("opening")
		svc.advance()
		desk_lines[svc.current_view().text] = true
		svc.active_id = ""
		var floor_key := SmaFloorDirector.actor_dialogue("lin_lan", {"day": 0, "presetId": pid})
		if pid == "standard":
			check(not floor_key.begins_with("floor.line.preset."), "standard keeps baseline floor dialogue")
		else:
			eq(floor_key, "floor.line.preset." + pid, "non-standard preset floor dialogue " + pid)
	eq(desk_lines.size(), SmaPresets.CAREER_PRESETS.size(), "all 6 presets have distinct opening briefings")
	var gu_lines := {}
	var reply_lines := {}
	host.preset_id = "standard"
	for oid in SmaProtagonist.ORIGINS:
		host.origin_id = oid
		svc.start_story("opening")
		svc.advance()
		svc.advance()
		gu_lines[svc.current_view().text] = true
		svc.advance()
		reply_lines[svc.current_view().text] = true
		svc.active_id = ""
	eq(gu_lines.size(), SmaProtagonist.ORIGINS.size(), "all 3 origins get distinct Gu Yan intro lines")
	eq(reply_lines.size(), SmaProtagonist.ORIGINS.size(), "all 3 origins get distinct protagonist comebacks")
	var film: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/opening_prologue.json"))
	var presets_map: Dictionary = film.shots[3].lines[1].get("presets", {})
	eq(presets_map.size(), 5, "all 5 non-standard presets customize opening prologue welcome")
