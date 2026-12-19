extends SceneTree

## Headless test entry point:
##   godot --headless --path godot --script res://tests/run_tests.gd

const SUITES := [
	"res://tests/test_soundscape_and_release_v29.gd",
	"res://tests/test_final_polish_v28.gd",
	"res://tests/test_season_two_and_rpg_polish_v27.gd",
	"res://tests/test_ceremony_modifiers_and_polish_v26.gd",
	"res://tests/test_climax_staging_and_art_v25.gd",
	"res://tests/test_narrative_craft_v24.gd",
	"res://tests/test_v23_eras_walking_and_char_cgs.gd",
	"res://tests/test_institutional_desk_and_presets_v22.gd",
	"res://tests/test_living_floor_and_quant_v21.gd",
	"res://tests/test_quests.gd",
	"res://tests/test_protagonist_and_cutscenes.gd",
	"res://tests/test_rng.gd",
	"res://tests/test_calendar.gd",
	"res://tests/test_catalog.gd",
	"res://tests/test_order_book.gd",
	"res://tests/test_exchange.gd",
	"res://tests/test_save.gd",
	"res://tests/test_opening_gap.gd",
	"res://tests/test_black_friday.gd",
	"res://tests/test_alerts.gd",
	"res://tests/test_narrative.gd",
	"res://tests/test_academy.gd",
	"res://tests/test_options.gd",
	"res://tests/test_futures.gd",
	"res://tests/test_multiasset.gd",
	"res://tests/test_etf.gd",
	"res://tests/test_challenges.gd",
	"res://tests/test_tax.gd",
	"res://tests/test_career.gd",
	"res://tests/test_wallet.gd",
	"res://tests/test_licenses_studio.gd",
	"res://tests/test_fund.gd",
	"res://tests/test_mandate.gd",
	"res://tests/test_themes_and_prestige.gd",
	"res://tests/test_fast_forward.gd",
	"res://tests/test_desk_intelligence.gd",
	"res://tests/test_quant.gd",
	"res://tests/test_corporate.gd",
	"res://tests/test_fundamentals.gd",
	"res://tests/test_review.gd",
	"res://tests/test_optimizer.gd",
	"res://tests/test_replay.gd",
	"res://tests/test_theme.gd",
	"res://tests/test_market_intel.gd",
	"res://tests/test_earnings.gd",
	"res://tests/test_history.gd",
	"res://tests/test_macro.gd",
	"res://tests/test_indicators.gd",
	"res://tests/test_industry.gd",
	"res://tests/test_treemap.gd",
	"res://tests/test_risk_lab.gd",
	"res://tests/test_scenario_drills.gd",
	"res://tests/test_display.gd",
	"res://tests/test_stress.gd",
	"res://tests/test_fund_events_and_audio.gd",
	"res://tests/test_endgame.gd",
	"res://tests/test_skills_bonds_tenders.gd",
	"res://tests/test_mindset_hedge_visitors.gd",
	"res://tests/test_ipo_duels_micro.gd",
	"res://tests/test_i18n.gd",
	"res://tests/test_platform.gd",
]


func _init() -> void:
	var total_checks := 0
	var failures: Array[String] = []
	for path in SUITES:
		var script: Script = load(path)
		if script == null or not script.can_instantiate():
			failures.append("%s: failed to load suite" % path)
			continue
		var suite = script.new()
		suite.run()
		total_checks += int(suite.checks)
		for failure in suite.failures:
			failures.append("%s :: %s" % [path.get_file(), failure])
	if failures.is_empty():
		print("ALL TESTS PASSED (%d checks)" % total_checks)
		quit(0)
	else:
		for failure in failures:
			printerr("FAIL: ", failure)
		print("TESTS FAILED (%d checks, %d failures)" % [total_checks, failures.size()])
		quit(1)
