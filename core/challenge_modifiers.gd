class_name SmaChallengeModifiers
extends RefCounted

const MODIFIERS := {
	"zero_leverage": {"xpBonus":0.20, "scoreBonus":0.20, "forbidLeverage":true},
	"double_gap": {"xpBonus":0.25, "scoreBonus":0.25, "eventSeverityMult":1.40},
	"iron_drawdown": {"xpBonus":0.25, "scoreBonus":0.25, "drawdownTightenPct":2.0},
	"demanding_lps": {"xpBonus":0.30, "scoreBonus":0.30, "trustPenaltyMult":1.35, "redemptionMult":1.25}
}
const TIERS := ["bronze", "silver", "gold"]


static func ids() -> Array[String]:
	var result: Array[String] = []
	result.assign(MODIFIERS.keys())
	return result


static func normalize_list(raw: Variant) -> Array[String]:
	var result: Array[String] = []
	if raw is Array:
		for id in MODIFIERS:
			if id in raw: result.append(id)
	return result


static func is_valid_list(raw: Variant) -> bool:
	return raw is Array and raw.size() == normalize_list(raw).size()


static func combined_mutators(active_ids: Array) -> Dictionary:
	var result := {"eventSeverityMult":1.0, "drawdownTightenPct":0.0, "xpMult":1.0,
		"trustPenaltyMult":1.0, "redemptionMult":1.0, "forbidLeverage":false, "scoreMult":1.0}
	for id in normalize_list(active_ids):
		var rule: Dictionary = MODIFIERS[id]
		result.xpMult += rule.xpBonus
		result.scoreMult += rule.scoreBonus
		for key in rule:
			if result.has(key): result[key] = rule[key]
	return result


static func tier_for_count(count: int) -> String:
	return TIERS[mini(3,count)-1] if count > 0 else ""


static func is_unlocked_in_legacy(legacy: Dictionary) -> bool:
	var unlocked: Variant = legacy.get("unlockedEndings", [])
	return int(legacy.get("cycle", 0)) >= 1 or (unlocked is Array and not unlocked.is_empty())


static func trust_delta(book: Dictionary, delta: float) -> float:
	return delta * float(book.get("presetMutators",{}).get("trustPenaltyMult",1.0)) if delta < 0 else delta


static func redemption_pressure(book: Dictionary, value: float) -> float:
	return minf(1.0, value * float(book.get("presetMutators",{}).get("redemptionMult",1.0)))
