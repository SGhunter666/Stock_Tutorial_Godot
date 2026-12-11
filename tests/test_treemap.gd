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


func check_market_colors(treemap: Control) -> void:
	describe("market treemap color and emphasis")
	var old_theme := SmaUiTheme.mode
	var old_scheme := SmaUiTheme.color_scheme
	for theme in ["dark", "light"]:
		SmaUiTheme.set_theme_mode(theme)
		for scheme in ["intl", "cn", "colorblind"]:
			SmaUiTheme.set_color_scheme(scheme)
			check(treemap._tile_color(0.0).is_equal_approx(SmaUiTheme.PANEL_ALT), "flat tiles use the theme neutral")
			for direction in [1.0, -1.0]:
				var hue := SmaUiTheme.POSITIVE if direction > 0.0 else SmaUiTheme.NEGATIVE
				var neutral := SmaUiTheme.PANEL_ALT.srgb_to_linear()
				var previous := 0.0
				for change in [0.15, 0.5, 1.5, 2.5, 3.0, 4.5, 5.0]:
					var fill: Color = treemap._tile_color(change * direction)
					var linear := fill.srgb_to_linear()
					var mix := Vector3(linear.r - neutral.r, linear.g - neutral.g, linear.b - neutral.b).length()
					check(mix > previous, "progressively stronger color for %s %s" % [theme, scheme])
					previous = mix
					var luminance := linear.r * 0.2126 + linear.g * 0.7152 + linear.b * 0.0722
					var contrast := (luminance + 0.05) / 0.05 if treemap._tile_ink(fill) == Color.BLACK \
						else 1.05 / (luminance + 0.05)
					ge(contrast, 4.5, "tile label and outline contrast")
				var peak := neutral.lerp(hue.srgb_to_linear(), 0.86).linear_to_srgb()
				check(treemap._tile_color(5.0 * direction).is_equal_approx(peak), "peak uses the active semantic hue")
				check(treemap._tile_color(8.0 * direction).is_equal_approx(peak), "extreme moves saturate at five percent")
	SmaUiTheme.set_theme_mode(old_theme)
	SmaUiTheme.set_color_scheme(old_scheme)

	var seed := "wp5-treemap"
	var hot: Array = SmaMarketThemes.active(0, seed)["hot"]
	var rows := {}
	var gain := [5.0, 3.5, -4.0, -3.3, 2.9]
	for index in gain.size():
		rows[str(index)] = {"last": 100.0 + gain[index], "prevClose": 100.0,
			"company": {"name": str(index), "sector": hot[0], "sharesOutstanding": 100}}
	var state := {"openingPreview": true, "seed": seed, "dayIndex": 0, "companies": rows}
	treemap.size = Vector2(500, 360)
	treemap.set_market_state(state)
	eq(treemap._leaders, {"0": true, "2": true}, "only the sector's strongest gain and loss receive an outline")
	eq(treemap._hot_sectors, hot, "gold title marks follow the current market theme")
	state["dayIndex"] = SmaMarketThemes.DURATION
	treemap.set_market_state(state)
	eq(treemap._hot_sectors, SmaMarketThemes.active(SmaMarketThemes.DURATION, seed)["hot"],
		"title marks update when the market rotates")
	treemap.free()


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
