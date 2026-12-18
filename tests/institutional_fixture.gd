extends RefCounted


static func client(game: Node) -> void:
	game.set_paused(true)
	game.exchange.state.dayIndex = 24
	game.career.rank = SmaFund.RANK_REQUIREMENT
	SmaMandate.start(game.mandate,game.get_day(),game._mandate_trust_bonus())


static func launch(game: Node) -> void:
	game.fund = SmaFund.setup("Farview I","longOnly","balanced",1000000.0,
		0.02,0.2,"index",0.0,false,"none",game.get_day(),"v22",game.exchange.market_index()).fund
	game._apply_run_rules()
