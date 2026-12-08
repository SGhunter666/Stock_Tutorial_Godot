## Deterministic multi-week market sector rotation waves ("市场主线浪潮").
## Produces readable, cross-cycle leadership narratives without touching RNG state
## or breaking legacy non-openingPreview deterministic seeds. Zero UI dependencies.
class_name SmaMarketThemes
extends RefCounted

const DURATION := 12

const WAVES := [
	{
		"id": "ai_boom",
		"titleKey": "theme.wave.ai_boom.title",
		"descKey": "theme.wave.ai_boom.desc",
		"headlineKey": "theme.wave.ai_boom.headline",
		"hot": ["technology", "communication"],
		"cold": ["utilities", "realestate"],
		"hotDrift": 0.0022,
		"coldDrift": -0.0012,
		"tone": "bull",
	},
	{
		"id": "rate_squeeze",
		"titleKey": "theme.wave.rate_squeeze.title",
		"descKey": "theme.wave.rate_squeeze.desc",
		"headlineKey": "theme.wave.rate_squeeze.headline",
		"hot": ["financials", "utilities"],
		"cold": ["technology", "realestate"],
		"hotDrift": 0.0016,
		"coldDrift": -0.0018,
		"tone": "crisis",
	},
	{
		"id": "energy_shock",
		"titleKey": "theme.wave.energy_shock.title",
		"descKey": "theme.wave.energy_shock.desc",
		"headlineKey": "theme.wave.energy_shock.headline",
		"hot": ["energy", "materials"],
		"cold": ["consumer", "industrials"],
		"hotDrift": 0.0024,
		"coldDrift": -0.0015,
		"tone": "wave",
	},
	{
		"id": "biotech_rush",
		"titleKey": "theme.wave.biotech_rush.title",
		"descKey": "theme.wave.biotech_rush.desc",
		"headlineKey": "theme.wave.biotech_rush.headline",
		"hot": ["healthcare"],
		"cold": ["telecom", "energy"],
		"hotDrift": 0.0023,
		"coldDrift": -0.0010,
		"tone": "bull",
	},
	{
		"id": "consumer_revival",
		"titleKey": "theme.wave.consumer_revival.title",
		"descKey": "theme.wave.consumer_revival.desc",
		"headlineKey": "theme.wave.consumer_revival.headline",
		"hot": ["consumer", "financials", "telecom"],
		"cold": ["materials"],
		"hotDrift": 0.0018,
		"coldDrift": -0.0012,
		"tone": "wave",
	},
	{
		"id": "risk_off_flight",
		"titleKey": "theme.wave.risk_off_flight.title",
		"descKey": "theme.wave.risk_off_flight.desc",
		"headlineKey": "theme.wave.risk_off_flight.headline",
		"hot": ["utilities", "healthcare", "consumer"],
		"cold": ["technology", "communication", "industrials"],
		"hotDrift": 0.0015,
		"coldDrift": -0.0017,
		"tone": "crisis",
	},
]


static func cycle_index(day: int) -> int:
	return int(maxi(0, day) / DURATION)


static func did_rotate(day: int) -> bool:
	return day > 0 and day % DURATION == 0


static func _wave_for_cycle(cycle: int, seed_str: String) -> Dictionary:
	var n := WAVES.size()
	var deck_num := int(cycle / n)
	var offset := cycle % n
	var indices: Array = []
	for i in n:
		indices.append(i)
	var shuffled := SmaRng.new("%s|theme-deck|%d" % [seed_str, deck_num]).shuffled(indices)
	if deck_num > 0:
		var prev_deck := SmaRng.new("%s|theme-deck|%d" % [seed_str, deck_num - 1]).shuffled(indices)
		if int(shuffled[0]) == int(prev_deck[n - 1]):
			var tmp: int = int(shuffled[0])
			shuffled[0] = shuffled[1]
			shuffled[1] = tmp
	return WAVES[int(shuffled[offset])]


static func active(day: int, seed_str: String) -> Dictionary:
	var safe_day := maxi(0, day)
	var cycle := cycle_index(safe_day)
	var start_day := cycle * DURATION
	var end_day := start_day + DURATION - 1
	var spec := _wave_for_cycle(cycle, seed_str)
	return {
		"id": String(spec["id"]),
		"cycle": cycle,
		"startDay": start_day,
		"endDay": end_day,
		"daysLeft": maxi(1, end_day - safe_day + 1),
		"duration": DURATION,
		"titleKey": String(spec["titleKey"]),
		"descKey": String(spec["descKey"]),
		"headlineKey": String(spec["headlineKey"]),
		"hot": (spec["hot"] as Array).duplicate(),
		"cold": (spec["cold"] as Array).duplicate(),
		"hotDrift": float(spec["hotDrift"]),
		"coldDrift": float(spec["coldDrift"]),
		"tone": String(spec["tone"]),
	}


static func sector_drift(day: int, seed_str: String, sector: String) -> float:
	var wave := active(day, seed_str)
	if (wave["hot"] as Array).has(sector):
		return float(wave["hotDrift"])
	if (wave["cold"] as Array).has(sector):
		return float(wave["coldDrift"])
	return 0.0
