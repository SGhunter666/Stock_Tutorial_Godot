extends "res://tests/test_base.gd"


func run() -> void:
	describe("market treemap")
	var exchange := SmaExchange.new("treemap-layout")
	var bounds := Rect2(13, 9, 1160, 360)
	var market := SmaTreemap.build_market_tree(exchange.state, bounds)
	eq(market["sectors"].size(), 11, "all equity sectors included")
	eq(market["stocks"].size(), 100, "all stocks included without ETFs")
	_check_partition(market["sectors"], bounds)
	var tickers := {}
	for sector: Dictionary in market["sectors"]:
		var content: Rect2 = sector["contentRect"]
		_check_partition(sector["stocks"], content)
		for stock: Dictionary in sector["stocks"]:
			check(not tickers.has(stock["ticker"]), "one tile per stock")
			tickers[stock["ticker"]] = true
			var company: Dictionary = exchange.state["companies"][stock["ticker"]]
			var cap := float(company["company"]["sharesOutstanding"]) * float(company["last"])
			approx(float(stock["marketCap"]) / cap, 1.0, 0.00001, "market cap matches the listing")
	var tied := [{"id": "B", "weight": 1.0}, {"id": "A", "weight": 1.0}]
	var before := SmaTreemap.layout(tied, bounds)
	tied.reverse()
	eq(SmaTreemap.layout(tied, bounds), before, "ties have a stable layout independent of input order")
	eq(SmaTreemap.layout(tied, Rect2()), [], "empty bounds are safe")


func _check_partition(entries: Array, bounds: Rect2) -> void:
	var total_area := 0.0
	var previous_area := INF
	for index in entries.size():
		var box: Rect2 = entries[index]["rect"]
		check(box.has_area() and bounds.grow(0.001).encloses(box), "tile has positive area inside parent")
		le(box.get_area(), previous_area + 0.05, "larger weight gets at least as much area")
		previous_area = box.get_area()
		total_area += box.get_area()
		for other in range(index):
			var intersection := box.intersection(entries[other]["rect"])
			check(minf(intersection.size.x, intersection.size.y) < 0.001, "tile interiors do not overlap")
	approx(total_area / bounds.get_area(), 1.0, 0.01, "partition conserves area")
