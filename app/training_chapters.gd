## Career integration for Opening Gap and Black Friday checkpoints.
class_name SmaTrainingChapters
extends RefCounted


static func opening_gap_unlocked(host: Node) -> bool:
	return host.started and not host.sandbox_mode and (bool(host.intro.get("complete", false)) \
		or (host.has_opening_desk() and not host.intro.get("review", {}).is_empty()))


static func enter_opening_gap(host: Node) -> bool:
	if not opening_gap_unlocked(host) or host._story_pause or host._fast_forward_active:
		return false
	if host.opening_gap.is_empty():
		var plan: Dictionary = host.intro["plan"]
		var next := SmaOpeningGap.start(str(plan.get("exitRule", "")))
		if next.is_empty():
			host.toast_requested.emit(I18n.t("gap.unavailable"))
			return false
		if not _save_opening_gap(host, next):
			return false
	host.opening_gap_active = true
	return true


static func leave_opening_gap(host: Node) -> void:
	host.opening_gap_active = false


static func apply_opening_gap(host: Node, index: int, stage: int, event: String, value: String = "",
		outcome: String = "unrecorded") -> bool:
	if not host.opening_gap_active:
		return false
	var next := SmaOpeningGap.transition(host.opening_gap, index, stage, event, value, outcome)
	if next.is_empty() or not _save_opening_gap(host, next):
		return false
	host.state_changed.emit("opening_gap")
	var attempt: Dictionary = next.attempts.back()
	if attempt.stage != stage:
		host.gap_advanced.emit(attempt.stage, SmaOpeningGap.snapshot(attempt).exceeded)
	return true


static func _save_opening_gap(host: Node, next: Dictionary) -> bool:
	var previous: Dictionary = host.opening_gap
	host.opening_gap = next
	if host.save_game(false):
		return true
	host.opening_gap = previous
	host.toast_requested.emit(I18n.t("toast.saveFailed"))
	return false


static func black_friday_unlocked(host: Node) -> bool:
	if not host.started or host.sandbox_mode:
		return false
	return host.is_fund_active() or host.is_unit_complete("u31") \
		or (host.narrative != null and bool(host.narrative.seen.get("black_friday", false)))


static func enter_black_friday(host: Node) -> bool:
	if not black_friday_unlocked(host) or host._story_pause or host._fast_forward_active:
		return false
	if host.black_friday.is_empty():
		var trust := String(host.narrative.flags.get("client_trust", "high")) if host.narrative != null else "high"
		var next := SmaBlackFriday.start(trust)
		if next.is_empty():
			host.toast_requested.emit(I18n.t("bf.unavailable"))
			return false
		if not _save_black_friday(host, next):
			return false
	host.black_friday_active = true
	return true


static func leave_black_friday(host: Node) -> void:
	host.black_friday_active = false


static func apply_black_friday(host: Node, index: int, stage: int, event: String, value: String = "") -> bool:
	if not host.black_friday_active:
		return false
	var was_complete := SmaBlackFriday.is_complete(host.black_friday)
	var next := SmaBlackFriday.transition(host.black_friday, index, stage, event, value)
	if next.is_empty():
		return false
	if not _save_black_friday(host, next):
		return false
	if not was_complete and SmaBlackFriday.is_complete(host.black_friday):
		var snap := SmaBlackFriday.snapshot(host.black_friday["attempts"][0])
		if host.narrative != null:
			host.narrative.flags["floorStormDay"] = host.get_day()
			host.narrative.flags["crisis_choice"] = String(snap["crisisChoice"])
			host.narrative.seen["black_friday"] = true
			host.narrative.handle_event("story_ch4_aftermath_verdict")
		SmaAcademy.award_xp(host.academy, "scenario:black_friday", 50)
		if float(snap.get("navReturnPct", 0.0)) > 0.0 and float(snap.get("unpaidCents", 0.0)) == 0.0:
			SmaAcademy.record_milestone(host.academy, "blackFridayProfit")
			host._sync_achievements()
		host.save_game(false)
		host.toast_requested.emit(I18n.t("bf.completedToast"))
		host.story_changed.emit()
		host.academy_changed.emit()
	host.state_changed.emit("black_friday")
	return true


static func _save_black_friday(host: Node, next: Dictionary) -> bool:
	var previous: Dictionary = host.black_friday
	host.black_friday = next
	if host.save_game(false):
		return true
	host.black_friday = previous
	host.toast_requested.emit(I18n.t("toast.saveFailed"))
	return false
