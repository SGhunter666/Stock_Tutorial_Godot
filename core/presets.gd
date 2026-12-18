class_name SmaPresets
extends RefCounted

const CAREER_PRESETS := {
	"standard": {"seed": "academy-2026", "cash": 100000.0},
	"bootstrap": {"seed": "farview-bootstrap", "cash": 30000.0},
	"whipsaw": {"seed": "farview-whipsaw", "cash": 100000.0},
	"crisis_gauntlet": {"seed": "farview-crisis-1", "cash": 80000.0, "feeBps": 1.5},
	"high_rates": {"seed": "farview-rates-99", "cash": 100000.0},
	"iron_fiduciary": {"seed": "farview-fiduciary", "cash": 60000.0, "feeBps": 1.2, "walletStart": 1000.0},
}

const DEFAULTS := {"volMult":1.0,"rateOffset":0.0,"eventFreqMult":1.0,"eventSeverityMult":1.0,
	"drawdownTightenPct":0.0,"feeIncomeMult":1.0,"trustGainMult":1.0,"xpMult":1.0,"feeBps":1.0}
const MODIFIERS := {
	"standard": {},
	"bootstrap": {"feeIncomeMult":1.25,"xpMult":1.20},
	"whipsaw": {"volMult":1.45,"eventSeverityMult":1.15},
	"high_rates": {"rateOffset":3.5},
	"crisis_gauntlet": {"eventFreqMult":1.50,"eventSeverityMult":1.30,"volMult":1.20,"xpMult":1.25},
	"iron_fiduciary": {"drawdownTightenPct":2.0,"feeIncomeMult":1.35,"trustGainMult":1.25},
}


static func rules(id: String) -> Dictionary:
	if not CAREER_PRESETS.has(id): id = "standard"
	var values := DEFAULTS.duplicate()
	values.merge(CAREER_PRESETS[id],true)
	values.merge(MODIFIERS[id],true)
	return values


static func apply_modifiers(mutators: Dictionary, active_ids: Array) -> Dictionary:
	var result := mutators.duplicate(true)
	var ids := SmaChallengeModifiers.normalize_list(active_ids)
	if ids.is_empty(): return result
	var mods := SmaChallengeModifiers.combined_mutators(ids)
	for key in mods:
		match key:
			"forbidLeverage": result[key] = mods[key] or result.get(key, false)
			"drawdownTightenPct": result[key] = result.get(key,0.0) + mods[key]
			_: result[key] = result.get(key,1.0) * mods[key]
	return result


static func modifier(state: Dictionary, key: String) -> float:
	return float(state.get("presetMutators",{}).get(key,DEFAULTS[key]))


static func drawdown_limit(book: Dictionary, base: float) -> float:
	return maxf(4.0,base-modifier(book,"drawdownTightenPct"))
