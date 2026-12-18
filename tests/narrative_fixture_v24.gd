extends RefCounted

# Ordered stops on real replay paths. Advance through intervening lines and
# choices to catch unreachable nodes without applying rewards or starting films.
const STOPS := {
	"lin_lan_partner_talk": ["vision"],
	"gu_comeback": ["confess"],
	"chen_factor_lab": ["ask"],
	"lao_chen_crash_tea": ["lesson"],
	"su_he_stress_test": ["explain"],
	"zhou_heng_cycle_notes": ["2"],
	"wang_tea_and_ledger": ["2", "choice"],
	"ch3_protagonist_past": ["seat"],
	"client_trust": ["meeting"],
	"rival_margin_call": ["voice", "mercy"],
	"black_friday": ["su_he_run"],
	"epilogue": ["style_note", "recovery", "farewell_lin_lan"],
}


static func prepare() -> void:
	Game.mandate.status = "completed"
	Game.narrative.flags.merge({
		"bond_linlan_path":"flagship_titan", "bond_gu_path":"vol_scaled",
		"bond_suhe_path":"cash_buffer", "bond_chen_path":"regime_slice",
		"bond_laochen_path":"tranche_coverage", "zhou_lesson":"cycle",
		"wang_followup":"disclosed", "wang_bond_vow":"open_books",
		"bailout_choice":"grit", "income_style":"reinvest",
		"risk_response":"cut", "option_style":"covered",
	}, true)


static func visit(id: String, stop: String) -> bool:
	var story := Game.narrative
	if story.active_id != id:
		if not _seek(""):
			return false
		story.seen[id] = true
		if not story.start_replay(id):
			return false
	return _seek(stop)


static func _seek(stop: String) -> bool:
	var story := Game.narrative
	for i in 48:
		if story.node_id == stop:
			return true
		if not story.is_active():
			return false
		var view := story.current_view()
		if view.type == "choice":
			if view.choices.is_empty() or not story.choose(view.choices[0].index):
				return false
		else:
			story.advance()
	return false
