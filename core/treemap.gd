class_name SmaTreemap
extends RefCounted

const SECTOR_TITLE_HEIGHT := 14.0


static func layout(items: Array, bounds: Rect2) -> Array:
	if not bounds.has_area() or not bounds.is_finite():
		return []
	var ordered: Array[Dictionary] = []
	var total := 0.0
	for item: Dictionary in items:
		var weight := float(item.get("weight", 0.0))
		if weight > 0.0 and is_finite(weight):
			ordered.append(item)
			total += weight
	if ordered.is_empty() or not is_finite(total):
		return []
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["weight"]) == float(b["weight"]):
			return String(a["id"]) < String(b["id"])
		return float(a["weight"]) > float(b["weight"]))
	var scale := bounds.get_area() / total
	var remaining := bounds
	var result: Array[Dictionary] = []
	var first := 0
	while first < ordered.size():
		var side := minf(remaining.size.x, remaining.size.y)
		var largest := float(ordered[first]["weight"]) * scale
		var area := largest
		var smallest := largest
		var end := first + 1
		while end < ordered.size():
			var next_area := float(ordered[end]["weight"]) * scale
			if _worst_ratio(largest, next_area, area + next_area, side) \
					> _worst_ratio(largest, smallest, area, side):
				break
			area += next_area
			smallest = next_area
			end += 1
		var vertical := remaining.size.x >= remaining.size.y
		var long_side := remaining.size.x if vertical else remaining.size.y
		var thickness := long_side if end == ordered.size() else minf(area / side, long_side)
		var cursor := 0.0
		for index in range(first, end):
			var item := ordered[index].duplicate()
			var edge := side if index == end - 1 else cursor + float(item["weight"]) * scale / thickness
			var tile_offset := Vector2(0.0, cursor) if vertical else Vector2(cursor, 0.0)
			var tile_size := Vector2(thickness, edge - cursor) if vertical \
				else Vector2(edge - cursor, thickness)
			item["rect"] = Rect2(remaining.position + tile_offset, tile_size)
			result.append(item)
			cursor = edge
		if vertical:
			remaining.position.x += thickness
			remaining.size.x -= thickness
		else:
			remaining.position.y += thickness
			remaining.size.y -= thickness
		first = end
	return result


static func _worst_ratio(largest: float, smallest: float, area: float, side: float) -> float:
	var length_squared := side * side
	var area_squared := area * area
	return maxf(length_squared * largest / area_squared, area_squared / (length_squared * smallest))


static func build_market_tree(state: Dictionary, bounds: Rect2) -> Dictionary:
	var groups := {}
	var companies: Dictionary = state.get("companies", {})
	for ticker: String in companies:
		var stock: Dictionary = companies[ticker]
		if bool(stock.get("isEtf", false)):
			continue
		var company: Dictionary = stock.get("company", {})
		var sector := String(company.get("sector", ""))
		var last := float(stock.get("last", 0.0))
		var cap := float(company.get("sharesOutstanding", company.get("shares", 1.0))) \
			* maxf(0.0001, float(stock.get("splitFactor", 1.0))) * last
		if sector.is_empty() or cap <= 0.0 or not is_finite(cap):
			continue
		var previous := float(stock.get("prevClose", last))
		var change := (last / previous - 1.0) * 100.0 if previous > 0.0 else 0.0
		if not groups.has(sector):
			groups[sector] = {"id": sector, "weight": 0.0, "stocks": []}
		var group: Dictionary = groups[sector]
		group["weight"] += cap
		group["stocks"].append({
			"id": ticker, "ticker": ticker, "sector": sector, "weight": cap,
			"marketCap": cap, "changePct": change, "last": last,
			"name": String(company.get("name", ticker)),
		})
	var sectors := layout(groups.values(), bounds)
	var stocks: Array = []
	for group: Dictionary in sectors:
		var area: Rect2 = group["rect"]
		var header_height := minf(SECTOR_TITLE_HEIGHT, area.size.y * 0.25)
		group["titleRect"] = Rect2(area.position, Vector2(area.size.x, header_height))
		var content := Rect2(area.position + Vector2(0.0, header_height),
			Vector2(area.size.x, area.size.y - header_height))
		group["contentRect"] = content
		group["stocks"] = layout(group["stocks"], content)
		stocks.append_array(group["stocks"])
	return {"sectors": sectors, "stocks": stocks}
