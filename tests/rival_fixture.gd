extends RefCounted


static func close_with_selloff(game: Node) -> void:
	var day: int = game.get_day()
	var tickers: Array = [SmaEarnings.OPENING_PREVIEW_TICKER] + SmaRivals.RIVALS[0]["basket"]
	for ticker: String in tickers:
		var company: Dictionary = game.exchange.state["companies"][ticker]
		var price := SmaFormat.round_to(float(company["prevClose"]) * 0.88, 2)
		company["last"] = price
		company["fairValue"] = price
		company["low"] = minf(float(company["low"]), price)
		SmaMinuteSeries.apply_trade(company["series"], {
			"date": SmaCalendar.iso_date(day), "second": SmaExchange.SESSION_SECONDS - 1,
			"price": price, "qty": 1000,
		})
		game.exchange.state["quotes"].erase(ticker)
	game.exchange.state["second"] = SmaExchange.SESSION_SECONDS - 1
	game._advance_steps(1, false)
