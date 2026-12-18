extends "res://tests/test_base.gd"

const Mods := preload("res://core/challenge_modifiers.gd")
const Audio := preload("res://app/audio.gd")


func run() -> void:
	describe("Challenge combinations and legacy seals")
	eq(Mods.ids().size(),4,"catalog")
	eq(Mods.normalize_list(["iron_drawdown","x","zero_leverage","iron_drawdown"]),["zero_leverage","iron_drawdown"],"canonical order")
	for bad in [1, {}, ["unknown"], ["zero_leverage","zero_leverage"], [42]]:
		check(not Mods.is_valid_list(bad),"reject invalid list")
	eq(Mods.combined_mutators([]),{"eventSeverityMult":1.0,"drawdownTightenPct":0.0,"xpMult":1.0,
		"trustPenaltyMult":1.0,"redemptionMult":1.0,"forbidLeverage":false,"scoreMult":1.0},"neutral")
	check(not Mods.is_unlocked_in_legacy(SmaEndgame.create_legacy()),"preview only")
	check(Mods.is_unlocked_in_legacy({"cycle":1}),"archived")
	check(Mods.is_unlocked_in_legacy({"unlockedEndings":["steady_apprentice"]}),"ending")
	for era in SmaPresets.CAREER_PRESETS:
		var base := SmaPresets.rules(era)
		eq(SmaPresets.apply_modifiers(base,[]),base,era)
		for mask in 16:
			var active := []
			var bonus := 1.0
			for i in 4:
				if mask & (1 << i):
					active.append(Mods.ids()[i])
					bonus += [0.20,0.25,0.25,0.30][i]
			var rules := SmaPresets.apply_modifiers(base,active)
			approx(rules.xpMult,base.xpMult*bonus,0.00001,"XP multiplier")
			approx(rules.get("scoreMult",1.0),bonus,0.00001,"honours")
			approx(rules.eventSeverityMult,base.eventSeverityMult*(1.4 if mask & 2 else 1.0),0.00001,"severity")
			approx(rules.drawdownTightenPct,base.drawdownTightenPct+(2 if mask & 4 else 0),0.001,"limits")
			eq(rules.get("forbidLeverage",false),bool(mask & 1),"leverage")
			ge(SmaPresets.drawdown_limit({"presetMutators":rules},5.0),4.0,"floor")
		eq(base,SmaPresets.rules(era),"immutable preset")
	var old := SmaCareer.create_state()
	for key in ["activeModifiers","winStreak","bestWinStreak","fundLaunched"]: old.erase(key)
	check(SmaCareer.is_valid(old),"v2.5 career")
	var career := SmaCareer.normalize_state(old)
	eq(career.activeModifiers,[],"default modifiers")
	eq(career.winStreak+career.bestWinStreak,0,"default streak")
	var legacy := SmaEndgame.normalize_legacy({})
	eq(legacy.unlockedModifierSeals,[],"default seals")
	for count in range(1,5):
		var active := Mods.ids().slice(0,count)
		legacy = SmaEndgame.create_legacy()
		SmaEndgame.record_run(legacy,{"activeModifiers":active})
		eq(legacy.unlockedModifierSeals,active + [["bronze","silver","gold","gold"][count-1]],"seal")
	for n in range(1,10):
		eq(SmaCareer.record_close(career,10),n if n in [2,3,5,6,9] else 0,"milestone")
	SmaCareer.record_close(career,0.01)
	eq(career.winStreak,9,"neutral close")
	SmaCareer.record_close(career,-3)
	eq(career.winStreak,0,"loss reset")
	eq(career.bestWinStreak,9,"best retained")
	career.activeModifiers = Mods.ids()
	legacy = SmaEndgame.normalize_legacy(legacy)
	for i in 2:
		var saved := SmaCareer.normalize_state(JSON.parse_string(JSON.stringify(career)))
		var history := SmaEndgame.normalize_legacy(JSON.parse_string(JSON.stringify(legacy)))
		check(SmaCareer.is_valid(saved),"valid reload")
		check(JSON.parse_string(JSON.stringify(saved)) == JSON.parse_string(JSON.stringify(career)),"career round trip")
		eq(history,legacy,"legacy round trip")
		career = saved
		legacy = history
	_check_orders_and_clients()
	var audio := Audio.new()
	audio._build_streams()
	var clip: AudioStreamWAV = audio._streams.streak_up
	check("streak_up" in Audio.SFX_KEYS and clip.get_length()>0 and clip.data.count(0)<clip.data.size(),"audible streak")
	check(clip.data!=audio._streams.pixel_coin.data,"distinct sound")
	audio.free()
	_check_fonts()


func _check_orders_and_clients() -> void:
	var rules := SmaPresets.apply_modifiers(SmaPresets.rules("iron_fiduciary"),Mods.ids())
	var ex := SmaExchange.new("academy-2026",100000.0,1.0,rules)
	var buy := {"ticker":"APLA","side":"buy","type":"market","qty":1}
	var ask := float(ex.player_executable_price("APLA","buy"))
	buy.qty = ceili(105000.0 / ask)
	eq(ex.submit_order(buy).get("error"),"order.err.zeroLeverage","no margin")
	buy.qty = 1
	check(ex.submit_order(buy).ok and ex.state.account.cash < 100000.0,"cash purchase")
	var resting := ex.submit_order({"ticker":"APLA","side":"buy","type":"limit","qty":10,"limitPrice":1.0})
	check(resting.ok,"cash reserved")
	eq(ex.modify_order_price(ex.state.orders.back().id,20000).get("error"),"order.err.zeroLeverage","repricing")
	var book := SmaMandate.create_state()
	book.presetMutators = rules
	SmaMandate.start(book,0)
	book.cash *= 0.965
	var trust: int = book.trust
	SmaMandate.apply_close(book,{},1)
	eq(book.trust,trust-5,"LP penalty 4 x 1.35")
	var fund := SmaFund.create_state()
	fund.presetMutators = rules
	for ledger in [fund,book]:
		approx(SmaPresets.drawdown_limit(ledger,12),8,0.01,"two stacked red lines")
		approx(Mods.redemption_pressure(ledger,0.2),0.25,0.0001,"outflows")
		approx(Mods.trust_delta(ledger,-10),-13.5,0.0001,"penalty")
		eq(Mods.trust_delta(ledger,5),5.0,"positive trust unchanged")


func _check_fonts() -> void:
	var zh: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://locales/zh_CN.json"))
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://locales/en.json"))
	eq(zh.size(),en.size(),"key counts")
	for px in [10,12]:
		var font := load("res://assets/fonts/fusion-pixel-%dpx-proportional-zh_hans.ttf" % px) as FontFile
		for key: String in zh:
			if key.get_slice(".",0) not in ["ceremony","mods","wall","streak"] and not key.begins_with("flash.coach") and not key.begins_with("gap.stage") and not key.begins_with("gap.coach") and key!="order.err.zeroLeverage" and key!="drill.settled": continue
			check(en.has(key),key)
			for c in zh[key]+en[key]:
				var code: int = c.unicode_at(0)
				check(code<65536 and code not in [0xfe0f,0x26a0,0x26a1] and font.has_char(code),key+" "+c)
