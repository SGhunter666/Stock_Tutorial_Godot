## Stop priorities shared by event jumps and their automated tests.
class_name SmaFastForward
extends RefCounted

const MAX_JUMP_DAYS := 10
const DEFAULT_MOVE_PCT := 3.0
const MOVE_OPTIONS := [2.0, 3.0, 5.0, 0.0]
const MANDATE_WARNING_PCT := 5.5

const PRIORITY := [
	"margin", "story", "mandateBreach", "fundRedemption", "fundWarning", "rivalMargin",
	"priceAlert", "orderFill", "optionExpiry", "openingPreview", "openingMandate",
	"earnings", "dividend", "marketEvent", "catalyst", "mandateComplete", "mandateWarning",
	"fundMonth", "careerReview", "promotion", "dailyMove", "dailySprint",
]


static func day_limit(requested: int) -> int:
	return clampi(requested, 1, MAX_JUMP_DAYS)


static func is_move_setting(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and MOVE_OPTIONS.has(float(value))


static func meets_daily_move(move: float, threshold: float) -> bool:
	return threshold > 0.0 and absf(move) >= threshold


static func result(events: Dictionary, days: int, equity_delta: float,
		limit: int, cancelled: bool = false) -> Dictionary:
	var reason := "cancelled" if cancelled else ""
	if reason.is_empty():
		for event: String in PRIORITY:
			if events.has(event):
				reason = event
				break
	if reason.is_empty() and days >= day_limit(limit):
		reason = "quiet"
	if reason.is_empty():
		return {}
	return {
		"daysAdvanced": days,
		"stopReasonKey": "jump.reason." + reason,
		"stopParams": events.get(reason, {}),
		"equityDelta": SmaFormat.round_to(equity_delta, 2),
	}


static func is_valid_result(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var reason: Variant = value.get("stopReasonKey")
	var params: Variant = value.get("stopParams")
	var days: Variant = value.get("daysAdvanced")
	var delta: Variant = value.get("equityDelta")
	if not reason is String or not reason.begins_with("jump.reason.") or not params is Dictionary \
			or typeof(days) not in [TYPE_INT, TYPE_FLOAT] or typeof(delta) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	var event: String = reason.trim_prefix("jump.reason.")
	return (event in PRIORITY or event in ["cancelled", "quiet"]) \
		and is_finite(float(delta)) and float(days) >= 0.0 and float(days) <= MAX_JUMP_DAYS \
		and float(days) == floorf(float(days)) \
		and params.values().all(func(param): return param is String)
